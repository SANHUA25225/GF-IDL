;+
; Export an ENVI raster to GeoTIFF and verify the result
;
; The ENVI source raster is never deleted.
; When the raw raster exceeds 4 GB the output must be BigTIFF; this is checked
; so that a silent export failure is never reported as success.
;-
pro sdExportTIFF, fileIn, tiffOut, ok = ok, errmsg = errmsg, $
                  bigtiff_required = bigtiffRequired, bigtiff_detected = bigtiffDetected
  compile_opt idl2, hidden
  common sdblock, e, sdstruct, logfn, py, islinux, lun

  ok = 0B & errmsg = '' & bigtiffRequired = 0B & bigtiffDetected = 0B
  if ~FILE_TEST(fileIn) then begin
    errmsg = 'input raster missing: ' + fileIn
    return
  endif

  raster = e.OpenRaster(fileIn)
  nc = LONG(raster.NCOLUMNS)
  nl = LONG(raster.NROWS)
  nb = LONG(raster.NBANDS)
  dt = LONG(raster.DATA_TYPE)

  case dt of
    1 : bps = 1L
    2 : bps = 2L
    3 : bps = 4L
    4 : bps = 4L
    5 : bps = 8L
    12: bps = 2L
    13: bps = 4L
    14: bps = 8L
    15: bps = 8L
    else: bps = 4L
  endcase
  rawBytes = DOUBLE(nc) * DOUBLE(nl) * DOUBLE(nb) * DOUBLE(bps)
  if rawBytes gt 4.0D9 then bigtiffRequired = 1B

  raster.Export, tiffOut, 'TIFF'
  raster.Close

  if ~FILE_TEST(tiffOut) then begin
    errmsg = 'TIFF export produced no file'
    return
  endif
  info = FILE_INFO(tiffOut)
  if ~ISA(info) or info.size le 0 then begin
    errmsg = 'TIFF export produced an empty file'
    return
  endif

  ;BigTIFF magic is 43 instead of 42
  b = BYTARR(4)
  OPENR, hl, tiffOut, /GET_LUN
  READU, hl, b
  FREE_LUN, hl
  ver = LONG(b[2]) + 256L * LONG(b[3])
  bigtiffDetected = (ver eq 43L)

  if bigtiffRequired and ~bigtiffDetected then begin
    errmsg = 'raster exceeds 4 GB but exported TIFF is not BigTIFF'
    return
  endif

  ok = 1B
end
