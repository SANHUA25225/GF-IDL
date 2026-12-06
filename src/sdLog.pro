;+
; Procedure for logging (Snowy-dove 3.0)
;
; :Arguments:
;   strIn: message to be written into the log file
;   IOfn : optional filename (string or string array) to append
;
; :Keywords:
;   HEAD     : kept for backward compatibility (no effect)
;   LEVEL    : 'INFO' (default), 'WARN', 'ERROR'
;   LOGFILE  : explicit log filename; default uses the common block logfn
;-
pro sdLog, strIn, IOfn, head = HEAD, level = LEVEL, logfile = LOGFILE
  compile_opt idl2, hidden
  common sdblock, e, sdstruct, logfn, py, islinux, lun
  common sdlog_ctl, sdVerbose

  lvl = ISA(LEVEL) ? STRUPCASE(STRTRIM(STRING(LEVEL), 2)) : 'INFO'

  ;message text: single-argument and two-argument calls are handled separately
  msg = STRJOIN(STRTRIM(STRING(strIn), 2), ' ')
  if N_PARAMS() ge 2 then begin
    if SIZE(IOfn, /TYPE) eq 7 then begin
      msg = msg + '  ' + STRJOIN(FILE_BASENAME(IOfn, '.tar.gz'), '  ')
    endif else begin
      msg = msg + '  ' + STRJOIN(STRTRIM(STRING(IOfn), 2), ' ')
    endelse
  endif

  ;target log file
  fn = ISA(LOGFILE) ? LOGFILE : (ISA(logfn) ? logfn : '')
  if fn ne '' then begin
    dir = FILE_DIRNAME(fn)
    if dir ne '' and dir ne '.' and FILE_TEST(dir, /DIRECTORY) eq 0 then sdMkdirs, dir

    OPENW, llun, fn, /APPEND, /GET_LUN
    PRINTF, llun, sdTimeStr() + '  ' + lvl + '  ' + msg
    FREE_LUN, llun
  endif

  ;console output
  showConsole = 0B
  if ISA(sdVerbose) then showConsole = KEYWORD_SET(sdVerbose)
  if ~showConsole and ISA(sdstruct, 'STRUCT') then begin
    tags = TAG_NAMES(sdstruct)
    w    = WHERE(tags eq 'FLAG_VERBOSE', cnt)
    if cnt gt 0 then showConsole = sdstruct.(w[0])
  endif
  if showConsole or lvl eq 'ERROR' or lvl eq 'WARN' then begin
    PRINTF, -1, sdTimeStr() + ' ' + lvl + ' ' + msg
  endif
end
