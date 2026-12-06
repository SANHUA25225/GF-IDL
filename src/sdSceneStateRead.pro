;+
; Read state.json; return a HASH or !NULL when missing or invalid
;-
function sdSceneStateRead, fn
  compile_opt idl2, hidden

  if ~FILE_TEST(fn) then return, !NULL

  err = 0
  CATCH, err
  if err ne 0 then begin
    CATCH, /CANCEL
    return, !NULL
  endif

  OPENR, lun, fn, /GET_LUN
  line = ''
  txt  = ''
  while EOF(lun) eq 0 do begin
    READF, lun, line
    txt = txt + line
  endwhile
  FREE_LUN, lun
  CATCH, /CANCEL

  if STRTRIM(txt, 2) eq '' then return, !NULL

  err = 0
  CATCH, err
  if err ne 0 then begin
    CATCH, /CANCEL
    return, !NULL
  endif
  state = JSON_PARSE(txt)
  CATCH, /CANCEL

  if ~ISA(state, 'HASH') then return, !NULL
  return, state
end
