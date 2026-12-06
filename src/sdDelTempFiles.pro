;+
; Procedure to clean temporary files and the unzipped L1 directory
;
; 3.0 policy: keep intermediate data by default.
; Pass /DELETETEMP and/or /DELETEL1 to delete explicitly.
;
; :Keywords:
;   DELETETEMP : delete temporary ENVI files of the current scene
;   DELETEL1   : delete the unzipped L1 directory
;-
pro sdDelTempFiles, deletetemp = DELETETEMP, deletel1 = DELETEL1
  compile_opt idl2, hidden
  common sdblock, e, sdstruct

  if ISA(DELETETEMP) then begin
    id = WHERE(FILE_TEST(sdstruct.tempfiles) eq 1)
    foreach i, id do sdDelImageFile, sdstruct.tempfiles[i]
    sdLog, 'delete temp files'
  endif else begin
    sdLog, 'keep temp files (default policy)'
  endelse

  if ISA(DELETEL1) then begin
    if FILE_TEST(sdstruct.L1imagesdir, /DIRECTORY) then $
      FILE_DELETE, sdstruct.L1imagesdir, /RECURSIVE
    sdLog, 'delete unzip directory'
  endif else begin
    sdLog, 'keep unzip directory (default policy)'
  endelse
end
