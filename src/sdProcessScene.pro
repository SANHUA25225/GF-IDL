;+
; Process one GF-2 PMS scene through the Snowy-dove 3.0 pipeline
;
;   RPC orthorectification (PAN, MSS)
;   -> mandatory radiance calibration (XML AbsCeof)
;   -> MSS QUAC branch (QUAC + Float32 reflectance)
;   -> Gram-Schmidt fusion (PAN + MSS)
;   -> NDVI from MSS reflectance
;   -> GeoTIFF export (ENVI rasters are preserved)
;
; Stages whose status is already SUCCESS and whose outputs exist are skipped,
; which implements resume from state.json checkpoints.
;-
pro sdProcessScene, inspect, info, state, dem = demfn, decision_queue = queueFn, $
                    brovey_approved = BROVEY_APPROVED, brovey_reason = BROVEY_REASON
  compile_opt idl2, hidden
  common sdblock, e, sdstruct, logfn, py, islinux, lun

  logfn = info['log_fn']
  st    = state
  if ~ISA(st, 'HASH') then return
  if ~ISA(inspect, 'HASH') then return

  ;---------------- metadata snapshot ----------------
  metaDir   = info['metadata_dir']
  metaFiles = [inspect['pan_xml'], inspect['mss_xml'], inspect['root_xml'], $
               inspect['pan_rpb'], inspect['mss_rpb']]
  foreach mf, metaFiles do begin
    if mf ne '' and FILE_TEST(mf) then begin
      dst = FILEPATH(FILE_BASENAME(mf), ROOT_DIR=metaDir)
      if ~FILE_TEST(dst) then FILE_COPY, mf, metaDir, /OVERWRITE
    endif
  endforeach
  meta = HASH('scene_id'        , st['scene_id']              , $
              'satellite'       , inspect['satellite']        , $
              'sensor'          , inspect['sensor']           , $
              'acquisition_date', inspect['acquisition_date'] , $
              'pan_ns'          , inspect['pan_ns']           , $
              'pan_nl'          , inspect['pan_nl']           , $
              'mss_ns'          , inspect['mss_ns']           , $
              'mss_nl'          , inspect['mss_nl']           , $
              'pan_abscoef'     , inspect['pan_abscoef']      , $
              'mss_abscoef'     , inspect['mss_abscoef']      , $
              'band_source'     , inspect['band_source']      , $
              'band_meta_verified', inspect['band_meta_verified'], $
              'band_note'       , inspect['band_note'])
  OPENW, ml, FILEPATH('scene_meta.json', ROOT_DIR=metaDir), /GET_LUN
  PRINTF, ml, JSON_SERIALIZE(meta)
  FREE_LUN, ml

  ;---------------- output paths ----------------
  panOrtho = FILEPATH('PAN_ORTHO.dat', ROOT_DIR=info['ortho_dir'])
  mssOrtho = FILEPATH('MSS_ORTHO.dat', ROOT_DIR=info['ortho_dir'])
  panRad   = FILEPATH('PAN_RADIANCE.dat', ROOT_DIR=info['radiance_dir'])
  mssRad   = FILEPATH('MSS_RADIANCE.dat', ROOT_DIR=info['radiance_dir'])
  quacOut  = FILEPATH('MSS_QUAC_UInt16.dat', ROOT_DIR=info['reflectance_dir'])
  reflOut  = FILEPATH('MSS_Reflectance_Float32.dat', ROOT_DIR=info['reflectance_dir'])
  reflTif  = FILEPATH('MSS_Reflectance_Float32.tif', ROOT_DIR=info['reflectance_dir'])
  fusedOut = FILEPATH('FUSED_1M.dat', ROOT_DIR=info['fusion_dir'])
  fusedTif = FILEPATH('FUSED_1M.tif', ROOT_DIR=info['fusion_dir'])
  ndviOut  = FILEPATH('NDVI.dat', ROOT_DIR=info['ndvi_dir'])
  ndviTif  = FILEPATH('NDVI.tif', ROOT_DIR=info['ndvi_dir'])

  st['overall_status'] = 'PROCESSING'
  sdSceneStateWrite, info['state_fn'], st
  sdLog, 'scene processing start: ' + st['scene_id'], /HEAD

  ;================ orthorectification ================
  if STRUPCASE(STRTRIM(STRING(st['ortho_status']), 2)) eq 'SUCCESS' and $
     FILE_TEST(panOrtho) and FILE_TEST(mssOrtho) then begin
    sdLog, 'resume: skip orthorectification'
  endif else begin
    st['ortho_status'] = 'PROCESSING'
    sdSceneStateWrite, info['state_fn'], st
    oErr = ''
    err  = 0
    CATCH, err
    if err ne 0 then begin
      oErr = !ERROR_STATE.MSG
      CATCH, /CANCEL
    endif else begin
      sdOrthoRPC, inspect['pan_fn'], panOrtho, demfn
      sdOrthoRPC, inspect['mss_fn'], mssOrtho, demfn
      CATCH, /CANCEL
    endelse
    if oErr ne '' then begin
      st['ortho_status']   = 'FAILED'
      st['overall_status'] = 'FAILED'
      sdSceneStateAddError, st, 'ortho: ' + oErr
      sdSceneStateWrite, info['state_fn'], st
      sdLog, 'orthorectification failed: ' + oErr, level = 'ERROR'
      CLOSE, /ALL
      return
    endif
    st['ortho_status']         = 'SUCCESS'
    st['last_completed_stage'] = 'ortho'
    sdSceneStateWrite, info['state_fn'], st
    sdLog, 'orthorectification done'
  endelse

  ;================ mandatory radiance calibration ================
  if STRUPCASE(STRTRIM(STRING(st['calibration_status']), 2)) eq 'SUCCESS' and $
     FILE_TEST(panRad) and FILE_TEST(mssRad) then begin
    sdLog, 'resume: skip radiance calibration'
  endif else begin
    st['calibration_status'] = 'PROCESSING'
    sdSceneStateWrite, info['state_fn'], st
    coeff = sdLoadCalibCoeff(inspect)
    st['calibration_source']   = coeff['source']
    st['calibration_verified'] = coeff['verified']
    st['calibration_formula']  = coeff['formula']
    st['calibration_note']     = coeff['note']
    if coeff['ok'] and ~coeff['verified'] then $
      sdLog, 'calibration coefficients parsed, but formula/unit/offset are NOT authoritatively verified', level = 'WARN'
    if ~coeff['ok'] then begin
      st['calibration_status'] = coeff['status']
      st['overall_status']     = 'FAILED'
      sdSceneStateAddError, st, 'calibration: ' + coeff['message']
      sdSceneStateWrite, info['state_fn'], st
      sdLog, 'calibration stopped: ' + coeff['status'] + ' ' + coeff['message'], level = 'ERROR'
      return
    endif

    cErr = ''
    err  = 0
    CATCH, err
    if err ne 0 then begin
      cErr = !ERROR_STATE.MSG
      CATCH, /CANCEL
    endif else begin
      g = coeff['gain']
      sdApplyGainOffset, panOrtho, panRad, [g[0]], [0D]
      sdApplyGainOffset, mssOrtho, mssRad, g[1:4], [0D, 0D, 0D, 0D]
      CATCH, /CANCEL
    endelse
    if cErr ne '' then begin
      st['calibration_status'] = 'FAILED'
      st['overall_status']     = 'FAILED'
      sdSceneStateAddError, st, 'calibration: ' + cErr
      sdSceneStateWrite, info['state_fn'], st
      sdLog, 'calibration failed: ' + cErr, level = 'ERROR'
      CLOSE, /ALL
      return
    endif
    st['calibration_status']   = 'SUCCESS'
    st['last_completed_stage'] = 'calibration'
    sdSceneStateWrite, info['state_fn'], st
    sdLog, 'radiance calibration done (gains ' + STRJOIN(STRING(g, FORMAT='(F6.4)'), ',') + ')'
  endelse

  ;================ MSS QUAC branch ================
  if STRUPCASE(STRTRIM(STRING(st['quac_status']), 2)) eq 'SUCCESS' and $
     FILE_TEST(quacOut) and FILE_TEST(reflOut) then begin
    sdLog, 'resume: skip MSS QUAC'
  endif else begin
    st['quac_status'] = 'PROCESSING'
    sdSceneStateWrite, info['state_fn'], st
    qOk  = 0B
    qErr = ''
    err  = 0
    CATCH, err
    if err ne 0 then begin
      qErr = !ERROR_STATE.MSG
      CATCH, /CANCEL
    endif else begin
      sdQUACBranch, mssRad, quacOut, reflOut, inspect['wavelength'], ok = qOk, errmsg = qErr
      CATCH, /CANCEL
    endelse
    if qOk then begin
      st['quac_status'] = 'SUCCESS'
      sdLog, 'MSS QUAC done'
    endif else begin
      st['quac_status'] = 'FAILED'
      sdSceneStateAddError, st, 'quac: ' + qErr
      sdLog, 'MSS QUAC failed: ' + qErr, level = 'ERROR'
    endelse
    sdSceneStateWrite, info['state_fn'], st
  endelse

  ;================ GS fusion branch ================
  fus = STRUPCASE(STRTRIM(STRING(st['fusion_status']), 2))
  if (fus eq 'SUCCESS' or fus eq 'BROVEY_SUCCESS') and FILE_TEST(fusedOut) then begin
    sdLog, 'resume: skip fusion (' + STRTRIM(STRING(st['fusion_status']), 2) + ')'
  endif else begin
    st['fusion_status'] = 'PROCESSING'
    sdSceneStateWrite, info['state_fn'], st
    fOk  = 0B
    fErr = ''
    sensorTag = 'gf2-' + STRLOWCASE(inspect['sensor'])
    err  = 0
    CATCH, err
    if err ne 0 then begin
      fErr = !ERROR_STATE.MSG
      CATCH, /CANCEL
    endif else begin
      fOk = sdGSSharpen(panRad, mssRad, fusedOut, sensorTag, errmsg = fErr)
      CATCH, /CANCEL
    endelse
    if fOk then begin
      st['fusion_status']    = 'SUCCESS'
      st['fusion_algorithm'] = 'GS'
      sdLog, 'GS fusion done'
    endif else if KEYWORD_SET(BROVEY_APPROVED) then begin
      ;record the human approval in state BEFORE any Brovey execution
      broveyNote = ISA(BROVEY_REASON) ? STRTRIM(STRING(BROVEY_REASON), 2) : ''
      if broveyNote eq '' then broveyNote = 'user approved fallback after GS failure'
      st['brovey_approved']      = 1B
      st['brovey_approved_time'] = sdTimeStr()
      st['brovey_scene']         = st['scene_id']
      st['brovey_algorithm']     = 'BROVEY'
      st['brovey_reason']        = broveyNote
      st['fusion_status']        = 'BROVEY_APPROVED'
      sdSceneStateWrite, info['state_fn'], st
      sdLog, 'Brovey approval recorded in state before execution: ' + broveyNote, level = 'WARN'

      bOk  = 0B
      bErr = ''
      err  = 0
      CATCH, err
      if err ne 0 then begin
        bErr = !ERROR_STATE.MSG
        CATCH, /CANCEL
      endif else begin
        bOk = sdBroveySharpen(panRad, mssRad, fusedOut, errmsg = bErr)
        CATCH, /CANCEL
      endelse
      if bOk then begin
        st['fusion_status']    = 'BROVEY_SUCCESS'
        st['fusion_algorithm'] = 'BROVEY'
        st['decision_reason']  = 'GS_FAILED_BROVEY_APPROVED_USED'
        sdLog, 'GS failed; Brovey completed after recorded user approval: ' + fErr, level = 'WARN'
      endif else begin
        st['fusion_status']   = 'BROVEY_FAILED'
        st['overall_status']  = 'AWAITING_DECISION'
        st['decision_reason'] = 'GS_FAILED_BROVEY_FAILED'
        sdSceneStateAddError, st, 'fusion: GS ' + fErr + '; Brovey ' + bErr
        if ISA(queueFn) and queueFn ne '' then begin
          OPENW, ql, queueFn, /APPEND, /GET_LUN
          PRINTF, ql, sdTimeStr() + '  ' + st['scene_id'] + '  GS_FAILED_BROVEY_FAILED  ' + bErr
          FREE_LUN, ql
        endif
        sdLog, 'GS and Brovey both failed, queued for manual decision: ' + bErr, level = 'WARN'
      endelse
    endif else begin
      ;no approval: never switch to Brovey automatically
      st['fusion_status']   = 'GS_FAILED'
      st['overall_status']  = 'AWAITING_DECISION'
      st['decision_reason'] = 'GS_FAILED'
      sdSceneStateAddError, st, 'fusion: ' + fErr
      if ISA(queueFn) and queueFn ne '' then begin
        OPENW, ql, queueFn, /APPEND, /GET_LUN
        PRINTF, ql, sdTimeStr() + '  ' + st['scene_id'] + '  GS_FAILED  ' + fErr
        FREE_LUN, ql
      endif
      sdLog, 'GS fusion failed, queued for manual decision: ' + fErr, level = 'WARN'
    endelse
    sdSceneStateWrite, info['state_fn'], st
  endelse

  ;================ NDVI branch ================
  if STRUPCASE(STRTRIM(STRING(st['ndvi_status']), 2)) eq 'SUCCESS' and FILE_TEST(ndviOut) then begin
    sdLog, 'resume: skip NDVI'
  endif else if st['quac_status'] eq 'SUCCESS' and FILE_TEST(reflOut) then begin
    st['ndvi_status'] = 'PROCESSING'
    sdSceneStateWrite, info['state_fn'], st
    nOk  = 0B
    nErr = ''
    mn = 0.0 & mx = 0.0 & cl = 0L
    err = 0
    CATCH, err
    if err ne 0 then begin
      nErr = !ERROR_STATE.MSG
      CATCH, /CANCEL
    endif else begin
      sdNDVIBranch, reflOut, ndviOut, inspect['red_band'], inspect['nir_band'], $
                    ok = nOk, errmsg = nErr, min_valid = mn, max_valid = mx, clipped = cl
      CATCH, /CANCEL
    endelse
    if nOk then begin
      st['ndvi_status'] = 'SUCCESS'
      sdLog, 'NDVI done, valid range [' + STRTRIM(STRING(mn, FORMAT='(F7.4)'), 2) + ', ' + $
             STRTRIM(STRING(mx, FORMAT='(F7.4)'), 2) + '], clipped=' + STRTRIM(cl, 2)
    endif else begin
      st['ndvi_status'] = 'FAILED'
      sdSceneStateAddError, st, 'ndvi: ' + nErr
      sdLog, 'NDVI failed: ' + nErr, level = 'ERROR'
    endelse
    sdSceneStateWrite, info['state_fn'], st
  endif else begin
    st['ndvi_status'] = 'SKIPPED'
    sdLog, 'NDVI skipped (reflectance not available)', level = 'WARN'
    sdSceneStateWrite, info['state_fn'], st
  endelse

  ;================ GeoTIFF export ================
  if STRUPCASE(STRTRIM(STRING(st['export_status']), 2)) eq 'SUCCESS' and $
     FILE_TEST(reflTif) and FILE_TEST(fusedTif) and FILE_TEST(ndviTif) then begin
    sdLog, 'resume: skip GeoTIFF export'
  endif else begin
    st['export_status'] = 'PROCESSING'
    sdSceneStateWrite, info['state_fn'], st
    expOk = 1B
    pairs = [[reflOut, reflTif], [fusedOut, fusedTif], [ndviOut, ndviTif]]
    for i = 0, 2 do begin
      src = pairs[0, i]
      dst = pairs[1, i]
      if FILE_TEST(src) then begin
        eOk  = 0B
        eErr = ''
        err  = 0
        CATCH, err
        if err ne 0 then begin
          eErr = !ERROR_STATE.MSG
          CATCH, /CANCEL
        endif else begin
          sdExportTIFF, src, dst, ok = eOk, errmsg = eErr
          CATCH, /CANCEL
        endelse
        if ~eOk then begin
          expOk = 0B
          sdSceneStateAddError, st, 'export(' + FILE_BASENAME(src) + '): ' + eErr
          sdLog, 'TIFF export failed: ' + FILE_BASENAME(src) + ' ' + eErr, level = 'ERROR'
        endif
      endif
    endfor
    st['export_status'] = expOk ? 'SUCCESS' : 'FAILED'
    sdSceneStateWrite, info['state_fn'], st
  endelse

  ;================ overall status ================
  required = [panOrtho, mssOrtho, panRad, mssRad, quacOut, reflOut, reflTif, $
              fusedOut, fusedTif, ndviOut, ndviTif]
  allOk = 1B
  foreach rf, required do begin
    if ~FILE_TEST(rf) then allOk = 0B
  endforeach

  outs = !NULL
  allc = [panOrtho, mssOrtho, panRad, mssRad, quacOut, reflOut, reflTif, $
          fusedOut, fusedTif, ndviOut, ndviTif]
  foreach ofn, allc do begin
    if FILE_TEST(ofn) then outs = [outs, ofn]
  endforeach
  sdSceneStateSetOutputs, st, outs

  ;DONE also requires non-empty outputs and a header for every .dat
  if allOk then allOk = sdSceneStateVerifyOutputs(st)

  fusEnd = STRUPCASE(STRTRIM(STRING(st['fusion_status']), 2))
  fusionOk = (fusEnd eq 'SUCCESS') or (fusEnd eq 'BROVEY_SUCCESS')
  if fusionOk then begin
    if st['quac_status'] eq 'FAILED' or st['ndvi_status'] eq 'FAILED' $
       or st['export_status'] eq 'FAILED' then begin
      st['overall_status'] = 'PARTIAL'
    endif else if allOk then begin
      st['overall_status'] = 'DONE'
    endif else begin
      st['overall_status'] = 'PARTIAL'
    endelse
  endif else begin
    if fusEnd eq 'GS_FAILED' or fusEnd eq 'BROVEY_FAILED' $
       or fusEnd eq 'FAILED' or fusEnd eq 'AWAITING_DECISION' then begin
      st['overall_status'] = 'AWAITING_DECISION'
    endif else begin
      st['overall_status'] = 'PARTIAL'
    endelse
  endelse

  sdSceneStateWrite, info['state_fn'], st
  sdLog, 'scene processing end: ' + st['overall_status'], /HEAD
end
