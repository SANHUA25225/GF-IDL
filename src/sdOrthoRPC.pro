;+
; RPC orthorectification of one raster using a DEM
;-
pro sdOrthoRPC, fileIn, fileOut, demfn
  compile_opt idl2, hidden
  common sdblock, e, sdstruct, logfn, py, islinux, lun

  rasterIn               = e.OpenRaster(fileIn)
  rasterDEM              = e.OpenRaster(demfn)
  Task                   = ENVITask('RPCOrthorectification')
  Task.DEM_RASTER        = rasterDEM
  Task.INPUT_RASTER      = rasterIn
  Task.OUTPUT_RASTER_URI = fileOut
  Task.Execute
  Task.OUTPUT_RASTER.Close
  rasterIn.Close
  rasterDEM.Close
end
