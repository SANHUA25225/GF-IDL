;+
; Snowy-dove 3.0 Alpha test suite
;
; T01-T12 use synthetic scene directories (valid tiny TIFFs + XML + RPB) and a
; stub processor, so no real GF-2 imagery is processed.
; T13 is a read-only inspection of the real first scene when it is present.
;
; Run with:  sdRunTests
;-

;-------------------------------- helpers ----------------------------------

function sdTestCaseDir, work, id
  compile_opt idl2, hidden
  root = FILEPATH(id, ROOT_DIR=work)
  if FILE_TEST(root) then FILE_DELETE, root, /RECURSIVE
  sdMkdirs, root
  return, root
end

pro sdTestTouch, fn
  compile_opt idl2, hidden
  OPENW, l, fn, /GET_LUN
  PRINTF, l, 'x'
  FREE_LUN, l
end

pro sdTestWriteFile, fn
  compile_opt idl2, hidden
  OPENW, l, fn, /GET_LUN
  PRINTF, l, 'TEST OUTPUT'
  FREE_LUN, l
  hdrFn = fn + '.hdr'
  if STRLEN(fn) gt 4 then begin
    if STRMID(STRUPCASE(fn), STRLEN(fn) - 4, 4) eq '.DAT' then hdrFn = STRMID(fn, 0, STRLEN(fn) - 4) + '.hdr'
  endif
  OPENW, l, hdrFn, /GET_LUN
  PRINTF, l, 'ENVI'
  FREE_LUN, l
end

;create a synthetic GF-2 scene directory; returns the directory
function sdTestMakeScene, root, subdir, date, sensor, scenario
  compile_opt idl2, hidden

  dir = FILEPATH(subdir, ROOT_DIR=root)
  sdMkdirs, dir

  pan = UINT(INDGEN(8, 8))
  mss = UINT(INDGEN(8, 8, 4))
  WRITE_TIFF, FILEPATH(subdir + '-PAN1.tiff', ROOT_DIR=dir), pan
  WRITE_TIFF, FILEPATH(subdir + '-MSS1.tiff', ROOT_DIR=dir), mss

  sdTestTouch, FILEPATH(subdir + '-PAN1.rpb', ROOT_DIR=dir)
  sdTestTouch, FILEPATH(subdir + '-MSS1.rpb', ROOT_DIR=dir)

  panXml = '<GF2><SatelliteID>GF2</SatelliteID><SensorID>' + sensor + '</SensorID>' + $
           '<StartTime>' + date + ' 10:00:00</StartTime><Bands>1</Bands>' + $
           '<AbsCeof>0.1884</AbsCeof></GF2>'
  msXml  = '<GF2><SatelliteID>GF2</SatelliteID><SensorID>' + sensor + '</SensorID>' + $
           '<StartTime>' + date + ' 10:00:00</StartTime><Bands>4</Bands>' + $
           '<AbsCeof>0.1374,0.1784,0.1723,0.1894</AbsCeof></GF2>'
  OPENW, l, FILEPATH(subdir + '-PAN1.xml', ROOT_DIR=dir), /GET_LUN
  PRINTF, l, panXml
  FREE_LUN, l
  OPENW, l, FILEPATH(subdir + '-MSS1.xml', ROOT_DIR=dir), /GET_LUN
  PRINTF, l, msXml
  FREE_LUN, l
  OPENW, l, FILEPATH(subdir + '.xml', ROOT_DIR=dir), /GET_LUN
  PRINTF, l, panXml
  FREE_LUN, l

  OPENW, l, FILEPATH('scenario.txt', ROOT_DIR=dir), /GET_LUN
  PRINTF, l, scenario
  FREE_LUN, l

  return, dir
end

;stub processor: emulates the pipeline without ENVI
pro sdTestProcess, inspect, info, st, dem = demfn, decision_queue = queueFn, allow_brovey = ALLOW_BROVEY
  compile_opt idl2, hidden
  common sdblock, e, sdstruct, logfn, py, islinux, lun

  mode = 'OK'
  sfn  = FILEPATH('scenario.txt', ROOT_DIR=inspect['working_dir'])
  if FILE_TEST(sfn) then begin
    OPENR, l, sfn, /GET_LUN
    ml = ''
    READF, l, ml
    FREE_LUN, l
    mode = STRUPCASE(STRTRIM(ml, 2))
  endif

  if mode eq 'FAIL' then MESSAGE, 'simulated failure'

  panOrtho = FILEPATH('PAN_ORTHO.dat', ROOT_DIR=info['ortho_dir'])
  mssOrtho = FILEPATH('MSS_ORTHO.dat', ROOT_DIR=info['ortho_dir'])
  panRad   = FILEPATH('PAN_RADIANCE.dat', ROOT_DIR=info['radiance_dir'])
  mssRad   = FILEPATH('MSS_RADIANCE.dat', ROOT_DIR=info['radiance_dir'])
  quacOut  = FILEPATH('MSS_QUAC_UInt16.dat', ROOT_DIR=info['reflectance_dir'])
  reflOut  = FILEPATH('MSS_Reflectance_Float32.dat', ROOT_DIR=info['reflectance_dir'])
  fusedOut = FILEPATH('FUSED_1M.dat', ROOT_DIR=info['fusion_dir'])
  ndviOut  = FILEPATH('NDVI.dat', ROOT_DIR=info['ndvi_dir'])

  sdTestWriteFile, panOrtho
  sdTestWriteFile, mssOrtho
  sdTestWriteFile, panRad
  sdTestWriteFile, mssRad
  outs = [panOrtho, mssOrtho, panRad, mssRad]
  st['ortho_status']       = 'SUCCESS'
  st['calibration_status'] = 'SUCCESS'

  if mode ne 'QUACFAIL' then begin
    sdTestWriteFile, quacOut
    sdTestWriteFile, reflOut
    st['quac_status'] = 'SUCCESS'
    outs = [outs, quacOut, reflOut]
  endif else begin
    st['quac_status'] = 'FAILED'
    st['ndvi_status'] = 'SKIPPED'
  endelse

  if mode ne 'GSFAIL' then begin
    sdTestWriteFile, fusedOut
    st['fusion_status'] = 'SUCCESS'
    outs = [outs, fusedOut]
  endif else begin
    st['fusion_status']  = 'FAILED'
    st['overall_status'] = 'AWAITING_DECISION'
  endelse

  if mode ne 'QUACFAIL' then begin
    sdTestWriteFile, ndviOut
    st['ndvi_status'] = 'SUCCESS'
    outs = [outs, ndviOut]
  endif

  st['export_status'] = 'SUCCESS'
  if mode eq 'OK'       then st['overall_status'] = 'DONE'
  if mode eq 'QUACFAIL' then st['overall_status'] = 'PARTIAL'
  sdSceneStateSetOutputs, st, outs
end

pro sdTestLog, id, ok, msg
  compile_opt idl2, hidden
  common sdtest, resultsFn

  OPENW, l, resultsFn, /APPEND, /GET_LUN
  PRINTF, l, id + ' | ' + (ok ? 'PASS' : 'FAIL') + ' | ' + msg
  FREE_LUN, l
  PRINTF, -1, id + ' ' + (ok ? 'PASS' : 'FAIL') + ' ' + msg
end

;-------------------------------- tests ----------------------------------

pro sdTestT01, work, res
  compile_opt idl2, hidden
  root = sdTestCaseDir(work, 'T01')
  OPENW, l, FILEPATH('sentinel.txt', ROOT_DIR=root), /GET_LUN
  PRINTF, l, 'keep me'
  FREE_LUN, l
  scn = sdTestMakeScene(root, 's01', '2025-04-02', 'PMS1', 'OK')
  sdBatchManager, [scn], ROOT=root, PROCESS='sdTestProcess', /RESUME
  ok = FILE_TEST(FILEPATH('sentinel.txt', ROOT_DIR=root))
  res['ok']  = ok
  res['msg'] = ok ? 'output root not deleted' : 'output root sentinel deleted'
end

pro sdTestT02, work, res
  compile_opt idl2, hidden
  root = sdTestCaseDir(work, 'T02')
  s1 = sdTestMakeScene(root, 's02a', '2025-04-02', 'PMS1', 'OK')
  s2 = sdTestMakeScene(root, 's02b', '2025-04-03', 'PMS1', 'OK')
  sdBatchManager, [s1, s2], ROOT=root, PROCESS='sdTestProcess', /RESUME
  i1 = sdSceneDir('GF2_PMS1_20250402', s1, ROOT=root)
  i2 = sdSceneDir('GF2_PMS1_20250403', s2, ROOT=root)
  subs = ['00_Metadata', '01_Radiance', '02_Orthorectified', '03_Reflectance', $
          '04_Fusion', '05_NDVI', '06_QC', '07_Logs']
  ok = 1B
  foreach s, subs do begin
    if ~FILE_TEST(FILEPATH(s, ROOT_DIR=i1['scene_dir']), /DIRECTORY) then ok = 0B
    if ~FILE_TEST(FILEPATH(s, ROOT_DIR=i2['scene_dir']), /DIRECTORY) then ok = 0B
  endforeach
  ok = ok and (i1['scene_id'] ne i2['scene_id'])
  res['ok']  = ok
  res['msg'] = ok ? 'two scene trees created' : 'scene tree incomplete or id collision'
end

pro sdTestT03, work, res
  compile_opt idl2, hidden
  root = sdTestCaseDir(work, 'T03')
  a = FILEPATH('a', ROOT_DIR=root) & sdMkdirs, a
  b = FILEPATH('b', ROOT_DIR=root) & sdMkdirs, b
  s1 = sdTestMakeScene(a, 'same', '2025-04-02', 'PMS1', 'OK')
  s2 = sdTestMakeScene(b, 'same', '2025-04-02', 'PMS1', 'OK')
  outRoot = FILEPATH('out', ROOT_DIR=root) & sdMkdirs, outRoot
  sdBatchManager, [s1, s2], ROOT=outRoot, PROCESS='sdTestProcess', /RESUME
  i2 = sdSceneDir('GF2_PMS1_20250402', s2, ROOT=outRoot)
  ok = (i2['suffix'] ne '') and FILE_TEST(i2['scene_dir'], /DIRECTORY)
  res['ok']  = ok
  res['msg'] = ok ? 'naming conflict resolved with suffix ' + i2['suffix'] : 'no conflict suffix'
end

pro sdTestT04, work, res
  compile_opt idl2, hidden
  fn = FILEPATH('T04_state.json', ROOT_DIR=work)
  if FILE_TEST(fn) then FILE_DELETE, fn
  st = sdSceneStateNew('SCENE_X', 'D:\in\x', 'GF2', 'PMS1', '20250402')
  st['attempts'] = 3L
  st['fusion_status'] = 'FAILED'
  sdSceneStateWrite, fn, st
  rd = sdSceneStateRead(fn)
  ok = ISA(rd, 'HASH') and (rd['scene_id'] eq 'SCENE_X') and (rd['attempts'] eq 3) $
       and (rd['fusion_status'] eq 'FAILED')
  res['ok']  = ok
  res['msg'] = ok ? 'state.json round-trip ok' : 'state.json round-trip failed'
end

pro sdTestT05, work, res
  compile_opt idl2, hidden
  root = sdTestCaseDir(work, 'T05')
  scn  = sdTestMakeScene(root, 's05', '2025-04-02', 'PMS1', 'OK')
  sdBatchManager, [scn], ROOT=root, PROCESS='sdTestProcess', /RESUME
  info = sdSceneDir('GF2_PMS1_20250402', scn, ROOT=root)
  st1  = sdSceneStateRead(info['state_fn'])
  sdBatchManager, [scn], ROOT=root, PROCESS='sdTestProcess', /RESUME
  st2  = sdSceneStateRead(info['state_fn'])
  ok = (st1['overall_status'] eq 'DONE') and (st2['attempts'] eq st1['attempts'])
  res['ok']  = ok
  res['msg'] = ok ? 'DONE scene skipped on resume' : 'DONE scene was re-run'
end

pro sdTestT06, work, res
  compile_opt idl2, hidden
  root = sdTestCaseDir(work, 'T06')
  scn  = sdTestMakeScene(root, 's06', '2025-04-02', 'PMS1', 'OK')
  info = sdSceneDir('GF2_PMS1_20250402', scn, ROOT=root, /CREATE)
  st = sdSceneStateNew(info['scene_id'], FILE_EXPAND_PATH(scn), 'GF2', 'PMS1', '20250402')
  st['overall_status'] = 'FAILED'
  st['attempts'] = 1L
  sdSceneStateWrite, info['state_fn'], st
  sdBatchManager, [scn], ROOT=root, PROCESS='sdTestProcess', /RESUME
  rd = sdSceneStateRead(info['state_fn'])
  ok = (rd['overall_status'] eq 'DONE') and (rd['attempts'] eq 2)
  res['ok']  = ok
  res['msg'] = ok ? 'FAILED scene resumed' : 'FAILED scene not resumed'
end

pro sdTestT07, work, res
  compile_opt idl2, hidden
  root = sdTestCaseDir(work, 'T07')
  scn  = sdTestMakeScene(root, 's07', '2025-04-02', 'PMS1', 'OK')
  info = sdSceneDir('GF2_PMS1_20250402', scn, ROOT=root, /CREATE)
  st = sdSceneStateNew(info['scene_id'], FILE_EXPAND_PATH(scn), 'GF2', 'PMS1', '20250402')
  st['overall_status'] = 'PARTIAL'
  st['quac_status'] = 'FAILED'
  st['attempts'] = 1L
  sdSceneStateWrite, info['state_fn'], st
  sdBatchManager, [scn], ROOT=root, PROCESS='sdTestProcess', /RESUME
  rd = sdSceneStateRead(info['state_fn'])
  ok = (rd['overall_status'] eq 'DONE') and (rd['quac_status'] eq 'SUCCESS') and (rd['attempts'] eq 2)
  res['ok']  = ok
  res['msg'] = ok ? 'PARTIAL scene recovered' : 'PARTIAL scene not recovered'
end

pro sdTestT08, work, res
  compile_opt idl2, hidden
  root = sdTestCaseDir(work, 'T08')
  scn  = sdTestMakeScene(root, 's08', '2025-04-02', 'PMS1', 'OK')
  info = sdSceneDir('GF2_PMS1_20250402', scn, ROOT=root, /CREATE)
  st = sdSceneStateNew(info['scene_id'], FILE_EXPAND_PATH(scn), 'GF2', 'PMS1', '20250402')
  st['overall_status'] = 'PROCESSING'
  st['attempts'] = 1L
  sdSceneStateWrite, info['state_fn'], st
  sdBatchManager, [scn], ROOT=root, PROCESS='sdTestProcess', /RESUME
  rd = sdSceneStateRead(info['state_fn'])
  ok = (rd['overall_status'] eq 'DONE') and (rd['attempts'] eq 2)
  res['ok']  = ok
  res['msg'] = ok ? 'interrupted scene recovered' : 'interrupted scene not recovered'
end

pro sdTestT09, work, res
  compile_opt idl2, hidden
  root = sdTestCaseDir(work, 'T09')
  s1 = sdTestMakeScene(root, 's09a', '2025-04-02', 'PMS1', 'FAIL')
  s2 = sdTestMakeScene(root, 's09b', '2025-04-03', 'PMS1', 'OK')
  sdBatchManager, [s1, s2], ROOT=root, PROCESS='sdTestProcess', /RESUME
  i1 = sdSceneDir('GF2_PMS1_20250402', s1, ROOT=root)
  i2 = sdSceneDir('GF2_PMS1_20250403', s2, ROOT=root)
  r1 = sdSceneStateRead(i1['state_fn'])
  r2 = sdSceneStateRead(i2['state_fn'])
  ok = (r1['overall_status'] eq 'FAILED') and (r2['overall_status'] eq 'DONE')
  res['ok']  = ok
  res['msg'] = ok ? 'failure isolated, next scene continued' : 'batch did not continue'
end

pro sdTestT10, work, res
  compile_opt idl2, hidden
  root = sdTestCaseDir(work, 'T10')
  scn  = sdTestMakeScene(root, 's10', '2025-04-02', 'PMS1', 'OK')
  sdBatchManager, [scn], ROOT=root, PROCESS='sdTestProcess', /RESUME
  info = sdSceneDir('GF2_PMS1_20250402', scn, ROOT=root)
  ok = FILE_TEST(info['log_fn']) and FILE_TEST(info['quality_json_fn']) and FILE_TEST(info['quality_md_fn']) $
       and FILE_TEST(FILEPATH('state.json', ROOT_DIR=info['scene_dir']))
  res['ok']  = ok
  res['msg'] = ok ? 'log, state and quality report generated' : 'log/state/quality missing'
end

pro sdTestT11, work, res
  compile_opt idl2, hidden
  common sdblock, e, sdstruct, logfn, py, islinux, lun
  root = sdTestCaseDir(work, 'T11')
  f1 = FILEPATH('tf1', ROOT_DIR=root) & sdTestTouch, f1
  f2 = FILEPATH('tf2', ROOT_DIR=root) & sdTestTouch, f2
  tf = STRARR(20)
  for i = 0, 19 do tf[i] = FILEPATH('none_' + STRING(i, FORMAT='(I02)'), ROOT_DIR=root)
  tf[0] = f1
  tf[1] = f2
  sdstruct = {tempfiles: tf}

  r = sdValidTempFilename(/READABLE, /TWO)
  w = sdValidTempFilename(/WRITABLE, /TWO)
  ok1 = (N_ELEMENTS(r) eq 2) and (r[0] eq f1) and (r[1] eq f2)
  ok2 = (N_ELEMENTS(w) eq 2) and ~FILE_TEST(w[0]) and ~FILE_TEST(w[1])

  tb = STRARR(20)
  for i = 0, 19 do tb[i] = FILEPATH('none_' + STRING(i, FORMAT='(I02)'), ROOT_DIR=root)
  sdstruct = {tempfiles: tb}
  ok3 = 0B
  e2 = 0
  CATCH, e2
  if e2 ne 0 then begin
    CATCH, /CANCEL
    ok3 = 1B
  endif else begin
    rb = sdValidTempFilename(/READABLE, /TWO)
    CATCH, /CANCEL
    ok3 = (N_ELEMENTS(rb) eq 2) and ~FILE_TEST(rb[0])
  endelse

  ok = ok1 and ok2 and ok3
  res['ok']  = ok
  res['msg'] = ok ? 'temp filename allocation ok (zero-readable raises error, documented)' : 'temp filename allocation failed'
end

pro sdTestT12, work, res
  compile_opt idl2, hidden
  root = sdTestCaseDir(work, 'T12')
  scn  = sdTestMakeScene(root, 's12', '2025-04-02', 'PMS1', 'OK')
  sdBatchManager, [scn], ROOT=root, PROCESS='sdTestProcess', /RESUME
  info = sdSceneDir('GF2_PMS1_20250402', scn, ROOT=root)
  fused = FILEPATH('FUSED_1M.dat', ROOT_DIR=info['fusion_dir'])
  if FILE_TEST(fused) then FILE_DELETE, fused
  OPENW, l, fused, /GET_LUN
  PRINTF, l, 'OLD RESULT'
  FREE_LUN, l
  sdBatchManager, [scn], ROOT=root, PROCESS='sdTestProcess', /RESUME
  line = ''
  OPENR, l, fused, /GET_LUN
  READF, l, line
  FREE_LUN, l
  ok = STRPOS(line, 'OLD RESULT') ne -1
  res['ok']  = ok
  res['msg'] = ok ? 'old result preserved' : 'old result overwritten'
end

pro sdTestT13, work, res
  compile_opt idl2, hidden
  real = 'D:\aaaJZ\GF2_PMS1_E108.0_N21.7_20250402_L1A14547899001'
  if ~FILE_TEST(real, /DIRECTORY) then begin
    res['ok']  = 1B
    res['msg'] = 'real test scene not present, skipped'
    return
  endif
  ins = sdSceneInspect(real)
  ok = ISA(ins, 'HASH') and ins['valid'] $
       and (ins['satellite'] eq 'GF2') and (ins['sensor'] eq 'PMS1') $
       and (ins['pan_ns'] eq 29200) and (ins['pan_nl'] eq 27680) $
       and (ins['mss_ns'] eq 7300) and (ins['mss_nl'] eq 6920) $
       and (ins['mss_nb'] eq 4) and (N_ELEMENTS(ins['mss_abscoef']) eq 4)
  if ok then begin
    res['msg'] = 'real scene inspected: PAN 29200x27680, MSS 7300x6920x4, AbsCeof=4'
  endif else begin
    res['msg'] = ISA(ins, 'HASH') ? 'real scene inspect mismatch: ' + STRTRIM(STRING(ins['errors']), 2) : 'real scene inspect returned NULL'
  endelse
  res['ok'] = ok
end

pro sdTestT14, work, res
  compile_opt idl2, hidden
  root = sdTestCaseDir(work, 'T14')

  pns = 8L & pnl = 8L
  mns = 2L & mnl = 2L & mnb = 4L

  panFn = FILEPATH('PAN_RADIANCE.dat', ROOT_DIR=root)
  pan   = FLTARR(pns, pnl) + 10.0
  OPENW, l, panFn, /GET_LUN
  WRITEU, l, pan
  FREE_LUN, l
  sdWriteHeaderFile, FILEPATH('PAN_RADIANCE.hdr', ROOT_DIR=root), $
                     ['ENVI', 'samples = 8', 'lines = 8', 'bands = 1', 'header offset = 0', $
                      'file type = ENVI Standard', 'data type = 4', 'interleave = bsq', 'byte order = 0']

  msFn = FILEPATH('MSS_RADIANCE.dat', ROOT_DIR=root)
  mss  = FLTARR(mns, mnl, mnb) + 1.0
  OPENW, l, msFn, /GET_LUN
  WRITEU, l, mss
  FREE_LUN, l
  sdWriteHeaderFile, FILEPATH('MSS_RADIANCE.hdr', ROOT_DIR=root), $
                     ['ENVI', 'samples = 2', 'lines = 2', 'bands = 4', 'header offset = 0', $
                      'file type = ENVI Standard', 'data type = 4', 'interleave = bsq', 'byte order = 0']

  outFn = FILEPATH('FUSED_1M.dat', ROOT_DIR=root)
  eMsg  = ''
  okB   = sdBroveySharpen(panFn, msFn, outFn, errmsg = eMsg)
  ok    = okB
  if ok then begin
    fi = FILE_INFO(outFn)
    ok = ISA(fi) and (fi.size eq LONG(pns) * LONG(pnl) * LONG(mnb) * 4L)
    if ok then begin
      OPENR, l, outFn, /GET_LUN
      v = 0.0
      READU, l, v
      FREE_LUN, l
      ok = ABS(v - 2.5) lt 1.0E-4
    endif
  endif
  res['ok']  = ok
  res['msg'] = ok ? 'synthetic Brovey fusion produced 8x8x4 float (value 2.5)' : 'Brovey fusion failed: ' + eMsg
end

;-------------------------------- runner ----------------------------------

pro sdRunTests
  compile_opt idl2, hidden
  common sdblock, e, sdstruct, logfn, py, islinux, lun
  common sdtest, resultsFn

  logfn   = ''
  py      = ''
  islinux = !version.OS eq 'linux'

  here = FILE_DIRNAME(ROUTINE_FILEPATH('sdRunTests'))
  work = FILEPATH('_work', ROOT_DIR=here)
  if FILE_TEST(work) then FILE_DELETE, work, /RECURSIVE
  sdMkdirs, work
  resultsFn = FILEPATH('test_results.txt', ROOT_DIR=here)
  if FILE_TEST(resultsFn) then FILE_DELETE, resultsFn

  ids = ['T01', 'T02', 'T03', 'T04', 'T05', 'T06', 'T07', 'T08', 'T09', 'T10', 'T11', 'T12', 'T13', 'T14']
  nPass = 0
  foreach id, ids do begin
    res = HASH('ok', 0B, 'msg', '')
    err = 0
    CATCH, err
    if err ne 0 then begin
      m = !ERROR_STATE.MSG
      CATCH, /CANCEL
      res['ok']  = 0B
      res['msg'] = 'unexpected error: ' + m
    endif else begin
      CALL_PROCEDURE, 'sdTest' + id, work, res
      CATCH, /CANCEL
    endelse
    sdTestLog, id, res['ok'], res['msg']
    if res['ok'] then nPass = nPass + 1
  endforeach

  PRINTF, -1, 'TOTAL: ' + STRTRIM(nPass, 2) + '/' + STRTRIM(N_ELEMENTS(ids), 2)
end
