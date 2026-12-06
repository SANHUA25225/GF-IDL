;+
; Procedure to create a directory and all missing parents
;
; :Arguments:
;   dirIn: directory path
;-
pro sdMkdirs, dirIn
  compile_opt idl2, hidden

  if ~ISA(dirIn) then return
  dir = STRTRIM(dirIn, 2)
  if dir eq '' then return
  if FILE_TEST(dir, /DIRECTORY) then return

  parent = FILE_DIRNAME(dir)
  if parent ne '' and parent ne dir then sdMkdirs, parent
  FILE_MKDIR, dir
end
