;+
; Store an output file list (string array) in the state
;-
pro sdSceneStateSetOutputs, state, files
  compile_opt idl2, hidden

  if ~ISA(state, 'HASH') then return
  if N_ELEMENTS(files) eq 0 then begin
    state['outputs'] = ''
    return
  endif
  state['outputs'] = STRJOIN(files, '|')
end
