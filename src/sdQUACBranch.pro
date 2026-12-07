;+
; MSS QUAC branch: run QUAC and produce a normalized Float32 reflectance raster
;
; :Arguments:
;   inFn      : calibrated MSS radiance raster (ENVI)
;   quacFn    : QUAC uint16 output (.dat)
;   reflFn    : normalized float32 reflectance output (.dat)
;   wavelength: band centre wavelengths in nanometres
;
; :Keywords:
;   ok, errmsg, scale_factor
;-
pro sdQUACBranch, inFn, quacFn, reflFn, wavelength, ok = ok, errmsg = errmsg, scale_factor = scaleFactor
  compile_opt idl2, hidden
  common sdblock, e, sdstruct, logfn, py, islinux, lun

  ok = 0B & errmsg = '' & scaleFactor = 10000.0

  if ~FILE_TEST(inFn) then begin
    errmsg = 'MSS radiance raster missing: ' + inFn
    return
  endif

  ;never guess band wavelengths for QUAC
  if N_ELEMENTS(wavelength) ne 4 then begin
    errmsg = 'QUAC_WAVELENGTH_UNVERIFIED: four band centre wavelengths are required but were not confirmed (XML has no wavelength fields; confirm band metadata in ENVI and set band_wavelength_nm/red_band/nir_band in the config)'
    return
  endif
  for i = 0, 3 do begin
    if ~FINITE(wavelength[i]) or wavelength[i] le 0 then begin
      errmsg = 'QUAC_WAVELENGTH_UNVERIFIED: invalid band centre wavelength at index ' + STRTRIM(i, 2)
      return
    endif
  endfor

  ;QUAC requires wavelength metadata; resolve the real ENVI header first
  inStem = inFn
  if STRLEN(inFn) gt 4 then begin
    if STRMID(STRUPCASE(inFn), STRLEN(inFn) - 4, 4) eq '.DAT' then inStem = STRMID(inFn, 0, STRLEN(inFn) - 4)
  endif
  hIn = inStem + '.hdr'
  if ~FILE_TEST(hIn) then begin
    alt = inFn + '.hdr'
    if FILE_TEST(alt) then hIn = alt
  endif

  keep = !NULL
  if FILE_TEST(hIn) then begin
    OPENR, rh, hIn, /GET_LUN
    ln = ''
    while EOF(rh) eq 0 do begin
      READF, rh, ln
      u = STRLOWCASE(STRTRIM(ln, 2))
      if STRPOS(u, 'wavelength') ne 0 then keep = [keep, STRTRIM(ln, 2)]
    endwhile
    FREE_LUN, rh
  endif
  keep = [keep, 'wavelength = {' + STRJOIN(STRING(wavelength, FORMAT='(I3)'), ',') + '}', $
                  'wavelength units = Nanometers']
  sdWriteHeaderFile, hIn, keep

  raster                 = e.OpenRaster(inFn)
  Task                   = ENVITask('QUAC')
  Task.INPUT_RASTER      = raster
  Task.OUTPUT_RASTER_URI = quacFn
  Task.Execute
  Task.OUTPUT_RASTER.Close
  raster.Close

  ;scale QUAC output to physical reflectance
  qr = e.OpenRaster(quacFn)
  nc = LONG(qr.NCOLUMNS) & nl = LONG(qr.NROWS)
  nb = LONG(qr.NBANDS)   & dt = LONG(qr.DATA_TYPE)

  OPENW, wlun, reflFn, /GET_LUN
  blk = 256L
  for k = 0, nb - 1 do begin
    for r0 = 0L, nl - 1L, blk do begin
      r1 = (r0 + blk - 1L) < (nl - 1L)
      d  = qr.GetData(BANDS = [k], LINE_RANGE = [r0, r1], PIXEL_RANGE = [0, nc - 1])
      d  = REFORM(d, nc, r1 - r0 + 1L)
      if dt eq 12 then out = FLOAT(d) / FLOAT(scaleFactor) else out = FLOAT(d)
      WRITEU, wlun, out
    endfor
  endfor
  FREE_LUN, wlun
  qr.Close

  ;copy georeference lines from the QUAC header
  geo = !NULL
  qStem = quacFn
  if STRLEN(quacFn) gt 4 then begin
    if STRMID(STRUPCASE(quacFn), STRLEN(quacFn) - 4, 4) eq '.DAT' then qStem = STRMID(quacFn, 0, STRLEN(quacFn) - 4)
  endif
  hfn = qStem + '.hdr'
  if ~FILE_TEST(hfn) then hfn = quacFn + '.hdr'
  if FILE_TEST(hfn) then begin
    OPENR, gh, hfn, /GET_LUN
    ln = ''
    while EOF(gh) eq 0 do begin
      READF, gh, ln
      l = STRTRIM(ln, 2)
      u = STRLOWCASE(l)
      if STRPOS(u, 'map info') eq 0 then geo = [geo, l]
      if STRPOS(u, 'coordinate system string') eq 0 then geo = [geo, l]
    endwhile
    FREE_LUN, gh
  endif

  hdr = ['ENVI', $
         'samples = ' + STRTRIM(nc, 2), $
         'lines = '   + STRTRIM(nl, 2), $
         'bands = '   + STRTRIM(nb, 2), $
         'header offset = 0', $
         'file type = ENVI Standard', $
         'data type = 4', $
         'interleave = bsq', $
         'byte order = 0']
  if N_ELEMENTS(geo) gt 0 then hdr = [hdr, geo]
  rStem = reflFn
  if STRLEN(reflFn) gt 4 then begin
    if STRMID(STRUPCASE(reflFn), STRLEN(reflFn) - 4, 4) eq '.DAT' then rStem = STRMID(reflFn, 0, STRLEN(reflFn) - 4)
  endif
  sdWriteHeaderFile, rStem + '.hdr', hdr

  ok = 1B
end
