;+
; Read state.json; return a HASH or !NULL when missing or invalid.
;
; When state.json is missing or corrupt, fall back to state.json.bak written by
; sdSceneStateWrite.  This makes an interrupted update recoverable.
;-
function sdSceneStateRead, fn
  compile_opt idl2, hidden

  for k = 0, 1 do begin
    if k eq 0 then cand = fn else cand = fn + '.bak'
    if ~FILE_TEST(cand) then continue

    txt = ''
    err = 0
    CATCH, err
    if err ne 0 then begin
      CATCH, /CANCEL
      continue
    endif

    OPENR, lun, cand, /GET_LUN
    line = ''
    while EOF(lun) eq 0 do begin
      READF, lun, line
      txt = txt + line
    endwhile
    FREE_LUN, lun
    CATCH, /CANCEL

    if STRTRIM(txt, 2) eq '' then continue

    state = !NULL
    err = 0
    CATCH, err
    if err ne 0 then begin
      CATCH, /CANCEL
      continue
    endif
    state = JSON_PARSE(txt)
    CATCH, /CANCEL

    if ISA(state, 'HASH') then return, state
  endfor

  return, !NULL
end
