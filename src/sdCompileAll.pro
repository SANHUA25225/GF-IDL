;+
; Unified compile entry for Snowy-dove 3.0
;
; Compiles every .pro file in the source directory.  sdMain.pro is compiled
; first because the COMMON block layout must be defined before any other
; routine that declares the same block.
;
; Console usage:
;   CD, '<repository>\src'
;   !PATH = '<repository>\src;' + !PATH
;   .compile sdCompileAll
;   sdCompileAll
;
; :Keywords:
;   SRCDIR  : source directory (default: directory that contains sdMain.pro)
;   LOGFILE : optional compile log filename
;   QUIET   : suppress per-file output
;-
function sdCompileOneFile, f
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

  ;@include fragments do not define a routine named after the file
  if ~isFun and ~isPro then return, ''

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

pro sdCompileAll, srcdir = srcdirIn, logfile = LOGFILE, quiet = QUIET
  compile_opt idl2, hidden

  src = ISA(srcdirIn) ? srcdirIn : ''
  if src eq '' then begin
    w = FILE_WHICH('sdMain.pro')
    if w ne '' then src = FILE_DIRNAME(w)
  endif
  if src eq '' then begin
    PRINTF, -1, 'sdCompileAll: source directory not found; pass SRCDIR='
    return
  endif
  if ~FILE_TEST(src, /DIRECTORY) then begin
    PRINTF, -1, 'sdCompileAll: not a directory: ' + src
    return
  endif

  !PATH = src + ';' + !PATH

  files = FILEPATH('sdMain.pro', ROOT_DIR=src)
  more  = FILE_SEARCH(FILEPATH('*.pro', ROOT_DIR=src))
  foreach f, more do begin
    b = STRUPCASE(FILE_BASENAME(f))
    ;sdMain is compiled first; this file is already running, do not reload it
    if b ne 'SDMAIN.PRO' and b ne 'SDCOMPILEALL.PRO' then files = [files, f]
  endforeach

  lines = ['COMPILE START ' + SYSTIME()]
  nFail = 0
  foreach f, files do begin
    msg = sdCompileOneFile(f)
    if msg eq '' then begin
      lines = [lines, FILE_BASENAME(f) + ' | OK']
    endif else begin
      lines = [lines, FILE_BASENAME(f) + ' | ERROR | ' + msg]
      nFail = nFail + 1
    endelse
    if ~KEYWORD_SET(QUIET) then PRINTF, -1, lines[N_ELEMENTS(lines) - 1]
  endforeach
  lines = [lines, 'COMPILE RESULT: ' + STRTRIM(STRING(nFail), 2) + ' error(s)']
  PRINTF, -1, lines[N_ELEMENTS(lines) - 1]

  if ISA(LOGFILE) then sdWriteHeaderFile, LOGFILE, lines
end
