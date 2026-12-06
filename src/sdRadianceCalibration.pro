;+
; Procedure to perform radiance calibration
;
; :Arguments:
;   fileIn : input  filename
;   fileOut: output filename
;-
pro sdRadianceCalibration, fileIn, fileOut
  compile_opt idl2, hidden
  common sdblock, e, sdstruct, logfn, py, islinux
  sdLog, 'radiance calibration [I]: ', fileIn

  sdReadHeader, fileIn, NB=nb
  if nb ne N_ELEMENTS(sdstruct.cali_gain) then begin
    if nb eq 1 then begin
      ;pan input
      gain = [sdstruct.cali_gain[0]]
      offs = [sdstruct.cali_offset[0]]
    endif else begin
      ;ms input
      gain = sdstruct.cali_gain[1:-1]
      offs = sdstruct.cali_offset[1:-1]
    endelse
  endif else begin
    ;wfv input
    gain = sdstruct.cali_gain
    offs = sdstruct.cali_offset
  endelse

  ;use ENVI native ApplyGainOffset task instead of the bundled
  ;sd_radcal(.exe), which crashes with an access violation
  ;on some systems, so do not rely on it
  rasterIn               = e.OpenRaster(fileIn)
  Task                   = ENVITask('ApplyGainOffset')
  Task.INPUT_RASTER      = rasterIn
  Task.GAIN              = DOUBLE(gain)
  Task.OFFSET            = DOUBLE(offs)
  Task.OUTPUT_RASTER_URI = fileOut
  Task.Execute
  Task.OUTPUT_RASTER.Close
  rasterIn.Close

  sdLog, 'radiance calibration [O]: ', fileOut
end
