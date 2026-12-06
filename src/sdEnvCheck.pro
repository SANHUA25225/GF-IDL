;+
; Environment check for Snowy-dove 3.0
;
; Verifies IDL, ENVI, required ENVI tasks and basic writability, then prints a
; report and optionally writes it to a file.
;
; :Keywords:
;   OUTFILE : text report filename
;-
pro sdEnvCheck, outfile = OUTFILE
  compile_opt idl2, hidden
  common sdblock, e, sdstruct, logfn, py, islinux, lun

  lines = !NULL
  ok    = 1B
  lines = [lines, 'IDL release : ' + !VERSION.RELEASE]
  lines = [lines, 'IDL platform: ' + !VERSION.OS + ' / ' + !VERSION.ARCH]

  eChk = ENVI(/CURRENT)
  if ~ISA(eChk) then eChk = ENVI(/HEADLESS)
  if ISA(eChk) then begin
    lines = [lines, 'ENVI        : OK']
    if ISA(eChk.ROOT_DIR) then lines = [lines, 'ENVI root   : ' + eChk.ROOT_DIR]
  endif else begin
    lines = [lines, 'ENVI        : FAILED']
    ok = 0B
  endelse

  tasks = ['RPCOrthorectification', 'ApplyGainOffset', 'QUAC', 'GramSchmidtPanSharpening']
  foreach tn, tasks do begin
    err = 0
    CATCH, err
    if err ne 0 then begin
      CATCH, /CANCEL
      lines = [lines, 'TASK ' + tn + ' : MISSING']
      ok = 0B
    endif else begin
      tmpTask = ENVITask(tn)
      CATCH, /CANCEL
      lines = [lines, 'TASK ' + tn + ' : OK']
    endelse
  endforeach

  ;python and gdal are optional in 3.0
  SPAWN, 'python --version', pmsg, perr, /HIDE
  lines = [lines, 'python      : ' + STRJOIN(STRTRIM(STRING(pmsg), 2), ' ')]

  foreach l, lines do PRINTF, -1, l
  PRINTF, -1, 'ENV CHECK: ' + (ok ? 'PASS' : 'FAIL')

  if ISA(OUTFILE) then begin
    sdWriteHeaderFile, OUTFILE, [lines, 'ENV CHECK: ' + (ok ? 'PASS' : 'FAIL')]
  endif
end
