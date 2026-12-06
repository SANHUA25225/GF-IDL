;+
; Return the output file list stored in the state
;-
function sdSceneStateOutputs, state
  compile_opt idl2, hidden

  if ~ISA(state, 'HASH') then return, !NULL
  if ~state.HasKey('outputs') then return, !NULL
  txt = STRTRIM(STRING(state['outputs']), 2)
  if txt eq '' then return, !NULL
  return, STRSPLIT(txt, '|', /EXTRACT)
end
