;+
; Generate per-scene quality.json and quality_report.md
;
; :Arguments:
;   state : scene state HASH
;   info  : sdSceneDir HASH (or a plain scene directory string)
;
; :Keywords:
;   START_TIME, END_TIME, ELAPSED
;-
pro sdQualityReport, state, info, start_time = startTime, end_time = endTime, elapsed = ELAPSED
  compile_opt idl2, hidden

  if ~ISA(state, 'HASH') then return
  if ~ISA(info) then return

  if ISA(info, 'HASH') then begin
    sceneDir = info['scene_dir']
    qcDir    = info['qc_dir']
  endif else begin
    sceneDir = info
    qcDir    = FILEPATH('06_QC', ROOT_DIR=sceneDir)
  endelse
  sdMkdirs, qcDir
  qcJson = FILEPATH('quality.json', ROOT_DIR=qcDir)
  qcMd   = FILEPATH('quality_report.md', ROOT_DIR=qcDir)

  files   = sdSceneStateOutputs(state)
  outList = !NULL
  if N_ELEMENTS(files) gt 0 then begin
    foreach f, files do begin
      if FILE_TEST(f) then begin
        fi = FILE_INFO(f)
        outList = [outList, FILE_BASENAME(f) + '|' + STRTRIM(STRING(fi.size), 2)]
      endif
    endforeach
  endif
  if N_ELEMENTS(outList) eq 0 then outList = ''

  stages = HASH('ortho'      , state['ortho_status']      , $
                'calibration', state['calibration_status'], $
                'quac'       , state['quac_status']       , $
                'fusion'     , state['fusion_status']     , $
                'ndvi'       , state['ndvi_status']       , $
                'export'     , state['export_status'])

  overall = STRUPCASE(STRTRIM(STRING(state['overall_status']), 2))
  manual  = (overall eq 'AWAITING_DECISION') or (overall eq 'PARTIAL') or (overall eq 'FAILED')

  startStr = ISA(startTime) ? STRTRIM(STRING(startTime), 2) : ''
  endStr   = ISA(endTime)   ? STRTRIM(STRING(endTime), 2)   : ''
  elapsedV = ISA(ELAPSED)   ? ELAPSED                       : -1L
  errTxt   = STRTRIM(STRING(state['errors']), 2)
  if errTxt eq '' then errTxt = 'none'

  q = HASH('scene_id'                , state['scene_id']             , $
           'input_source'            , state['input_source']         , $
           'satellite'               , state['satellite']            , $
           'sensor'                  , state['sensor']               , $
           'acquisition_date'        , state['acquisition_date']     , $
           'overall_status'          , state['overall_status']       , $
           'processing_start'        , startStr                      , $
           'processing_end'          , endStr                        , $
           'elapsed_seconds'         , elapsedV                      , $
           'stages'                  , stages                        , $
           'stage_durations'         , 'NOT_TESTED'                  , $
           'calibration_source'      , state['calibration_source']   , $
           'outputs'                 , outList                       , $
           'failure_reason'          , errTxt                        , $
           'manual_action_required'  , manual                        , $
           'geometric_accuracy'      , 'NOT_TESTED'                  , $
           'radiometric_accuracy'    , 'NOT_TESTED'                  , $
           'fusion_validation'       , 'NOT_TESTED')

  OPENW, qlun, qcJson, /GET_LUN
  PRINTF, qlun, JSON_SERIALIZE(q)
  FREE_LUN, qlun
  if ISA(info, 'HASH') then begin
    rootJson = FILEPATH('quality.json', ROOT_DIR=sceneDir)
    if STRUPCASE(rootJson) ne STRUPCASE(qcJson) then begin
      OPENW, rlun, rootJson, /GET_LUN
      PRINTF, rlun, JSON_SERIALIZE(q)
      FREE_LUN, rlun
    endif
  endif

  OPENW, mlun, qcMd, /GET_LUN
  PRINTF, mlun, '# Quality report - ' + STRTRIM(STRING(state['scene_id']), 2)
  PRINTF, mlun, ''
  PRINTF, mlun, '| Item | Value |'
  PRINTF, mlun, '|---|---|'
  PRINTF, mlun, '| Input | ' + STRTRIM(STRING(state['input_source']), 2) + ' |'
  PRINTF, mlun, '| Satellite / Sensor | ' + STRTRIM(STRING(state['satellite']), 2) + ' / ' + STRTRIM(STRING(state['sensor']), 2) + ' |'
  PRINTF, mlun, '| Acquisition date | ' + STRTRIM(STRING(state['acquisition_date']), 2) + ' |'
  PRINTF, mlun, '| Overall status | ' + STRTRIM(STRING(state['overall_status']), 2) + ' |'
  PRINTF, mlun, '| Calibration source | ' + STRTRIM(STRING(state['calibration_source']), 2) + ' |'
  PRINTF, mlun, '| Start time | ' + startStr + ' |'
  PRINTF, mlun, '| End time | ' + endStr + ' |'
  PRINTF, mlun, '| Elapsed (s) | ' + STRTRIM(STRING(elapsedV), 2) + ' |'
  manTxt = manual ? 'yes' : 'no'
  PRINTF, mlun, '| Manual action required | ' + manTxt + ' |'
  PRINTF, mlun, ''
  PRINTF, mlun, '## Stage status'
  PRINTF, mlun, ''
  PRINTF, mlun, '| Stage | Status |'
  PRINTF, mlun, '|---|---|'
  foreach k, stages.Keys() do begin
    PRINTF, mlun, '| ' + k + ' | ' + STRTRIM(STRING(stages[k]), 2) + ' |'
  endforeach
  PRINTF, mlun, ''
  PRINTF, mlun, '## Output files'
  PRINTF, mlun, ''
  PRINTF, mlun, '| File | Size (bytes) |'
  PRINTF, mlun, '|---|---|'
  if N_ELEMENTS(files) gt 0 then begin
    foreach f, files do begin
      if FILE_TEST(f) then sz = (FILE_INFO(f)).size else sz = -1L
      PRINTF, mlun, '| ' + STRTRIM(STRING(f), 2) + ' | ' + STRTRIM(STRING(sz), 2) + ' |'
    endforeach
  endif else begin
    PRINTF, mlun, '| (none) | - |'
  endelse
  PRINTF, mlun, ''
  PRINTF, mlun, '## Failure reason'
  PRINTF, mlun, ''
  PRINTF, mlun, errTxt
  PRINTF, mlun, ''
  PRINTF, mlun, '> geometric accuracy, radiometric accuracy and fusion validation are NOT_TESTED; real GF-2 data validation is required.'
  FREE_LUN, mlun
end
