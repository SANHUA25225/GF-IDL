;+
; Append an error message to the state
;-
pro sdSceneStateAddError, state, msg
  compile_opt idl2, hidden

  if ~ISA(state, 'HASH') then return
  if ~state.HasKey('errors') then state['errors'] = ''
  old = STRTRIM(STRING(state['errors']), 2)
  m   = STRTRIM(STRING(msg), 2)
  if old eq '' then state['errors'] = m else state['errors'] = old + ' | ' + m
end
