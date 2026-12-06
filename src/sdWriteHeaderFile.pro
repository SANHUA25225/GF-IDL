;+
; Write a string array as an ENVI header file (one element per line)
;-
pro sdWriteHeaderFile, fn, lines
  compile_opt idl2, hidden

  OPENW, lun, fn, /GET_LUN
  for i = 0, N_ELEMENTS(lines) - 1 do PRINTF, lun, STRTRIM(STRING(lines[i]), 2)
  FREE_LUN, lun
end
