;+
; Compile every Snowy-dove 3.0 source and run the test suite.
;
; Console usage:  !PATH='H:\GF-IDL\src;H:\GF-IDL\tests;'+!PATH & compile_run
;
; Each .pro file must define a routine whose name equals the file basename
; (standard IDL convention); @include fragments are skipped.
;-
function sd_compile_one, f
  compile_opt idl2, hidden

  name  = FILE_BASENAME(f, '.pro')
  uname = STRUPCASE(name)
  isFun = 0B
  isPro = 0B

  OPENR, lun, f, /GET_LUN
  line = ''
  while EOF(lun) eq 0 do begin
    READF, lun, line
    u = STRUPCASE(STRTRIM(line, 2))
    if STRPOS(u, 'FUNCTION ' + uname) eq 0 then isFun = 1B
    if STRPOS(u, 'PRO ' + uname) eq 0 then isPro = 1B
  endwhile
  FREE_LUN, lun

  if ~isFun and ~isPro then return, ''   ;include fragment, nothing to resolve

  err = 0
  CATCH, err
  if err ne 0 then begin
    CATCH, /CANCEL
    return, !ERROR_STATE.MSG
  endif
  if isFun then RESOLVE_ROUTINE, name, /COMPILE_FULL_FILE, /IS_FUNCTION $
  else         RESOLVE_ROUTINE, name, /COMPILE_FULL_FILE
  CATCH, /CANCEL
  return, ''
end

pro compile_run
  compile_opt idl2, hidden

  logfn = 'H:\GF-IDL\tests\compile_log.txt'
  if FILE_TEST(logfn) then FILE_DELETE, logfn

  !PATH = 'H:\GF-IDL\src;H:\GF-IDL\tests;' + FILEPATH('lib', ROOT_DIR=!DIR) + ';' + !PATH

  files = ['H:\GF-IDL\src\sdMain.pro']
  more  = FILE_SEARCH('H:\GF-IDL\src\*.pro')
  foreach f, more do begin
    if STRUPCASE(FILE_BASENAME(f)) ne 'SDMAIN.PRO' then files = [files, f]
  endforeach
  files = [files, 'H:\GF-IDL\tests\sdRunTests.pro']

  OPENW, lun, logfn, /GET_LUN
  PRINTF, lun, 'COMPILE START ' + SYSTIME()
  nFail = 0
  foreach f, files do begin
    msg = sd_compile_one(f)
    if msg eq '' then begin
      PRINTF, lun, FILE_BASENAME(f) + ' | OK'
    endif else begin
      PRINTF, lun, FILE_BASENAME(f) + ' | ERROR | ' + msg
      nFail = nFail + 1
    endelse
  endforeach
  PRINTF, lun, 'COMPILE RESULT: ' + STRTRIM(STRING(nFail), 2) + ' error(s)'
  FREE_LUN, lun

  PRINTF, -1, 'COMPILE RESULT: ' + STRTRIM(STRING(nFail), 2) + ' error(s)'
  if nFail eq 0 then begin
    sdRunTests
  endif else begin
    PRINTF, -1, 'TESTS SKIPPED DUE TO COMPILE ERRORS'
  endelse
  PRINTF, -1, 'COMPILE_RUN_DONE'
end
