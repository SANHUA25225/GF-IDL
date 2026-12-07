;+
; NDVI branch: compute NDVI from MSS reflectance
;
; NDVI = (NIR - Red) / (NIR + Red)
; NoData (-9999) is assigned when the denominator is close to zero.
;-
pro sdNDVIBranch, reflFn, ndviFn, redBand, nirBand, ok = ok, errmsg = errmsg, $
                  min_valid = minValid, max_valid = maxValid, clipped = CLIPPED
  compile_opt idl2, hidden
  common sdblock, e, sdstruct, logfn, py, islinux, lun

  ok = 0B & errmsg = '' & clipped = 0L & minValid = 0.0 & maxValid = 0.0
  if ~FILE_TEST(reflFn) then begin
    errmsg = 'reflectance raster missing: ' + reflFn
    return
  endif
  if redBand lt 1 or nirBand lt 1 then begin
    errmsg = 'NDVI_BAND_ORDER_UNVERIFIED: Red/NIR band indices were not confirmed (XML has no band names; confirm band order in ENVI and set red_band/nir_band in the config)'
    return
  endif
  if redBand eq nirBand then begin
    errmsg = 'NDVI_BAND_ORDER_UNVERIFIED: Red and NIR resolve to the same band'
    return
  endif

  qr = e.OpenRaster(reflFn)
  nc = LONG(qr.NCOLUMNS) & nl = LONG(qr.NROWS) & nb = LONG(qr.NBANDS)
  if redBand lt 1 or redBand gt nb or nirBand lt 1 or nirBand gt nb then begin
    qr.Close
    errmsg = 'red/nir band index out of range'
    return
  endif

  OPENW, wlun, ndviFn, /GET_LUN
  blk = 256L
  first = 1B
  for r0 = 0L, nl - 1L, blk do begin
    r1  = (r0 + blk - 1L) < (nl - 1L)
    nr  = r1 - r0 + 1L
    red = qr.GetData(BANDS = [redBand - 1], LINE_RANGE = [r0, r1], PIXEL_RANGE = [0, nc - 1])
    nir = qr.GetData(BANDS = [nirBand - 1], LINE_RANGE = [r0, r1], PIXEL_RANGE = [0, nc - 1])
    red = REFORM(red, nc, nr)
    nir = REFORM(nir, nc, nr)

    num = DOUBLE(nir) - DOUBLE(red)
    den = DOUBLE(nir) + DOUBLE(red)
    out = FLTARR(nc, nr) - 9999.0
    valid = WHERE(ABS(den) gt 1.0E-6, nv)
    if nv gt 0 then out[valid] = FLOAT(num[valid] / den[valid])

    hi = WHERE(out gt 1.0, nh)
    lo = WHERE(out lt -1.0 and out ne -9999.0, nlw)
    if nh gt 0 then out[hi] = 1.0
    if nlw gt 0 then out[lo] = -1.0
    clipped = clipped + nh + nlw

    good = WHERE(out ne -9999.0, ng)
    if ng gt 0 then begin
      if first then begin
        minValid = MIN(out[good], MAX = mx)
        maxValid = mx
        first = 0B
      endif else begin
        mn = MIN(out[good], MAX = mx)
        if mn lt minValid then minValid = mn
        if mx gt maxValid then maxValid = mx
      endelse
    endif

    WRITEU, wlun, out
  endfor
  FREE_LUN, wlun
  qr.Close

  hdr = ['ENVI', $
         'samples = ' + STRTRIM(nc, 2), $
         'lines = '   + STRTRIM(nl, 2), $
         'bands = 1', $
         'header offset = 0', $
         'file type = ENVI Standard', $
         'data type = 4', $
         'interleave = bsq', $
         'byte order = 0', $
         'data ignore value = -9999.0000']
  ;copy georeference from the reflectance header (NDVI keeps the MSS grid)
  rStem = reflFn
  if STRLEN(reflFn) gt 4 then begin
    if STRMID(STRUPCASE(reflFn), STRLEN(reflFn) - 4, 4) eq '.DAT' then rStem = STRMID(reflFn, 0, STRLEN(reflFn) - 4)
  endif
  rHdr = rStem + '.hdr'
  geo  = !NULL
  if FILE_TEST(rHdr) then begin
    OPENR, gh, rHdr, /GET_LUN
    ln = ''
    while EOF(gh) eq 0 do begin
      READF, gh, ln
      u = STRLOWCASE(STRTRIM(ln, 2))
      if STRPOS(u, 'map info') eq 0 then geo = [geo, STRTRIM(ln, 2)]
      if STRPOS(u, 'projection info') eq 0 then geo = [geo, STRTRIM(ln, 2)]
      if STRPOS(u, 'coordinate system string') eq 0 then geo = [geo, STRTRIM(ln, 2)]
    endwhile
    FREE_LUN, gh
  endif
  if N_ELEMENTS(geo) gt 0 then hdr = [hdr, geo]

  nStem = ndviFn
  if STRLEN(ndviFn) gt 4 then begin
    if STRMID(STRUPCASE(ndviFn), STRLEN(ndviFn) - 4, 4) eq '.DAT' then nStem = STRMID(ndviFn, 0, STRLEN(ndviFn) - 4)
  endif
  sdWriteHeaderFile, nStem + '.hdr', hdr

  ok = 1B
end
