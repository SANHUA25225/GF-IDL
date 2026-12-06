;+
; Batch manager for Snowy-dove 3.0
;
; Processes a list of scene inputs (extracted directories or tar.gz archives)
; serially.  Each scene owns its directory, log, state and quality report; one
; failing scene never stops the following ones.
;
; :Arguments:
;   inputs : string array of scene directories and/or tar.gz files
;
; :Keywords:
;   DEM            : DEM raster for RPC orthorectification
;   ROOT           : output root (default <input dir>/Snowy-Dove-Output)
;   TEMPDIR        : extraction directory for tar.gz (default <input dir>/Snowy-Dove-Temp)
;   RESUME         : accepted for compatibility (resume is the default behaviour)
;   OVERWRITE      : re-run every stage even when SUCCESS
;   CLEANTEMP      : delete the extracted temp directory of tar.gz scenes
;   VERBOSE        : verbose scene inspection
;   VER      : passed to sdProcessScene output
;   PROCESS        : processor procedure name (default 'sdProcessScene')
;   DECISION_QUEUE : decision queue filename
;-
pro sdBatchManager, inputs, dem = demfn, root = rootIn, tempdir = tempdirIn, $
                    resume = RESUME, overwrite = OVERWRITE, cleantemp = CLEANTEMP, $
                    retry_awaiting = RETRY_AWAITING, allow_brovey = ALLOW_BROVEY, $
                    verbose = VERBOSE, process = processIn, decision_queue = queueIn
  compile_opt idl2, hidden
  common sdblock, e, sdstruct, logfn, py, islinux, lun

  if N_ELEMENTS(inputs) eq 0 then return

  root = ISA(rootIn) ? rootIn : FILEPATH('Snowy-Dove-Output', ROOT_DIR=FILE_DIRNAME(inputs[0]))
  sdMkdirs, root
  tempdir = ISA(tempdirIn) ? tempdirIn : FILEPATH('Snowy-Dove-Temp', ROOT_DIR=FILE_DIRNAME(inputs[0]))
  sdMkdirs, tempdir
  queueFn = ISA(queueIn) ? queueIn : FILEPATH('decision_queue.txt', ROOT_DIR=root)
  proc = ISA(processIn) ? processIn : 'sdProcessScene'

  nD = 0L & nF = 0L & nS = 0L & nQ = 0L
  foreach input, inputs do begin
    inspect = sdSceneInspect(input, tempdir = tempdir, verbose = VERBOSE)

    base = 'INVALID'
    if ISA(inspect, 'HASH') then base = inspect['scene_id_base']
    if base eq '' then base = FILE_BASENAME(input)
    info = sdSceneDir(base, input, ROOT = root, /CREATE)
    if ~ISA(info) then continue

    logfn = info['log_fn']

    st = sdSceneStateRead(info['state_fn'])
    if ~ISA(st, 'HASH') then begin
      sat = ISA(inspect, 'HASH') ? inspect['satellite'] : 'UNKNOWN'
      sen = ISA(inspect, 'HASH') ? inspect['sensor']    : 'UNKNOWN'
      acq = ISA(inspect, 'HASH') ? inspect['acquisition_date'] : '00000000'
      st  = sdSceneStateNew(info['scene_id'], FILE_EXPAND_PATH(input), sat, sen, acq)
    endif

    if KEYWORD_SET(OVERWRITE) then begin
      st['ortho_status']       = 'PENDING'
      st['calibration_status'] = 'PENDING'
      st['quac_status']        = 'PENDING'
      st['fusion_status']      = 'PENDING'
      st['ndvi_status']        = 'PENDING'
      st['export_status']      = 'PENDING'
      st['overall_status']     = 'PENDING'
      st['decision_reason']    = ''
      st['errors']             = ''
    endif

    ;---- invalid input: record and continue ----
    if ~ISA(inspect, 'HASH') or ~inspect['valid'] then begin
      st['overall_status'] = 'FAILED'
      if ISA(inspect, 'HASH') then sdSceneStateAddError, st, 'inspect: ' + inspect['errors'] $
      else                        sdSceneStateAddError, st, 'inspect: input path is not a scene directory or tar.gz'
      sdSceneStateWrite, info['state_fn'], st
      sdQualityReport, st, info
      sdLog, 'scene rejected: ' + STRTRIM(STRING(st['errors']), 2), level = 'ERROR'
      nF = nF + 1
      continue
    endif

    overall = STRUPCASE(STRTRIM(STRING(st['overall_status']), 2))

    ;---- resume: skip finished scenes only after output verification ----
    if ~KEYWORD_SET(OVERWRITE) then begin
      if overall eq 'DONE' then begin
        if sdSceneStateVerifyOutputs(st) then begin
          sdLog, 'resume: skip DONE scene (outputs verified): ' + info['scene_id']
          nS = nS + 1
          continue
        endif
      endif
      if overall eq 'AWAITING_DECISION' and ~KEYWORD_SET(RETRY_AWAITING) then begin
        sdSceneStateWrite, info['state_fn'], st
        OPENW, ql, queueFn, /APPEND, /GET_LUN
        PRINTF, ql, sdTimeStr() + '  ' + info['scene_id'] + '  ' + STRTRIM(STRING(st['decision_reason']), 2)
        FREE_LUN, ql
        sdLog, 'scene awaiting manual decision, queued: ' + info['scene_id'], level = 'WARN'
        nQ = nQ + 1
        continue
      endif
    endif

    ;---- isolated execution ----
    st['overall_status'] = 'PROCESSING'
    st['attempts'] = LONG(st['attempts']) + 1
    sdSceneStateWrite, info['state_fn'], st
    t0 = SYSTIME(1)
    tStart = sdTimeStr()

    pErr = ''
    err  = 0
    CATCH, err
    if err ne 0 then begin
      pErr = !ERROR_STATE.MSG
      CATCH, /CANCEL
    endif else begin
      CALL_PROCEDURE, proc, inspect, info, st, dem = demfn, decision_queue = queueFn, $
                      allow_brovey = KEYWORD_SET(ALLOW_BROVEY)
      CATCH, /CANCEL
    endelse

    if pErr ne '' then begin
      st['overall_status'] = 'FAILED'
      sdSceneStateAddError, st, 'process: ' + pErr
      sdLog, 'scene failed: ' + pErr, level = 'ERROR'
      CLOSE, /ALL
    endif

    sdSceneStateWrite, info['state_fn'], st
    sdQualityReport, st, info, start_time = tStart, end_time = sdTimeStr(), elapsed = SYSTIME(1) - t0
    sdLog, 'scene finished: ' + STRTRIM(STRING(st['overall_status']), 2), /HEAD

    if STRUPCASE(STRTRIM(STRING(st['overall_status']), 2)) eq 'DONE' then nD = nD + 1 $
    else if STRUPCASE(STRTRIM(STRING(st['overall_status']), 2)) eq 'AWAITING_DECISION' then nQ = nQ + 1 $
    else nF = nF + 1

    ;---- optional cleanup of extracted temp directory ----
    if KEYWORD_SET(CLEANTEMP) then begin
      if ISA(inspect, 'HASH') then begin
        if inspect['temp_extracted'] and FILE_TEST(inspect['working_dir'], /DIRECTORY) then begin
          FILE_DELETE, inspect['working_dir'], /RECURSIVE
        endif
      endif
    endif
  endforeach

  PRINTF, -1, 'batch summary: DONE=' + STRTRIM(nD, 2) + ' FAILED/PARTIAL=' + STRTRIM(nF, 2) + $
              ' SKIPPED=' + STRTRIM(nS, 2) + ' AWAITING_DECISION=' + STRTRIM(nQ, 2)
end
