;+
; Apply gain/offset to an ENVI raster (radiance calibration)
;-
pro sdApplyGainOffset, fileIn, fileOut, gain, offset
  compile_opt idl2, hidden
  common sdblock, e, sdstruct, logfn, py, islinux, lun

  rasterIn               = e.OpenRaster(fileIn)
  Task                   = ENVITask('ApplyGainOffset')
  Task.INPUT_RASTER      = rasterIn
  Task.GAIN              = DOUBLE(gain)
  Task.OFFSET            = DOUBLE(offset)
  Task.OUTPUT_RASTER_URI = fileOut

  ;radiance must be floating point; ignore the keyword if an older task
  ;definition does not expose OUTPUT_DATA_TYPE
  kErr = 0
  CATCH, kErr
  if kErr ne 0 then CATCH, /CANCEL else begin
    Task.OUTPUT_DATA_TYPE = 'float'
    CATCH, /CANCEL
  endelse

  Task.Execute
  Task.OUTPUT_RASTER.Close
  rasterIn.Close
end
