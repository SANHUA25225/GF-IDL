;+
; Gram-Schmidt pan sharpening through the ENVI task
;
; Returns 1 on success, 0 on failure (error text in ERRMSG).
;-
function sdGSSharpen, panFn, msFn, outFn, sensor, errmsg = errmsg
  compile_opt idl2, hidden
  common sdblock, e, sdstruct, logfn, py, islinux, lun

  errmsg = ''
  if ~FILE_TEST(panFn) then begin
    errmsg = 'PAN radiance raster missing: ' + panFn
    return, 0B
  endif
  if ~FILE_TEST(msFn) then begin
    errmsg = 'MSS radiance raster missing: ' + msFn
    return, 0B
  endif

  panR = e.OpenRaster(panFn)
  msR  = e.OpenRaster(msFn)

  Task = ENVITask('GramSchmidtPanSharpening')
  Task.INPUT_LOW_RESOLUTION_RASTER  = msR
  Task.INPUT_HIGH_RESOLUTION_RASTER = panR
  Task.SENSOR                       = sensor
  Task.RESAMPLING                   = 'Cubic Convolution'
  Task.OUTPUT_RASTER_URI            = outFn
  Task.Execute

  Task.OUTPUT_RASTER.Close
  panR.Close
  msR.Close
  return, 1B
end
