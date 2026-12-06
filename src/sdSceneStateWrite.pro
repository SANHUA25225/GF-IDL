;+
; Write state.json atomically: write a temp file first, then replace the target
;-
pro sdSceneStateWrite, fn, state
  compile_opt idl2, hidden

  if ~ISA(state, 'HASH') then return
  state['updated_time'] = sdTimeStr()

  json = JSON_SERIALIZE(state)
  tmp  = fn + '.tmp'

  OPENW, lun, tmp, /GET_LUN
  PRINTF, lun, json
  FREE_LUN, lun

  if FILE_TEST(fn) then FILE_DELETE, fn
  FILE_MOVE, tmp, fn
end
