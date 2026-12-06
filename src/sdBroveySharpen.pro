;+
; Brovey pan sharpening, used only after the user explicitly approves it
; following a Gram-Schmidt failure.
;
; This keeps the fallback logic of Snowy-dove 2.2 (row-block Brovey with plain
; file I/O) but uses the 3.0 ENVI BSQ layout and header conventions.
;
; Inputs are the orthorectified, calibrated radiance rasters written by
; sdApplyGainOffset (BSQ, float32).  PAN must be single band, MSS four bands and
; the PAN/MSS grid ratio must be about 4.
;
; :Returns:
;   1 on success, 0 on failure (details in ERRMSG)
;-
function sdBroveyHdrInfo, fn
  compile_opt idl2, hidden

  h = fn
  if STRLEN(fn) gt 4 then begin
    if STRMID(STRUPCASE(fn), STRLEN(fn) - 4, 4) eq '.DAT' then h = STRMID(fn, 0, STRLEN(fn) - 4) + '.hdr'
  endif
  if ~FILE_TEST(h) then h = fn + '.hdr'
  if ~FILE_TEST(h) then return, !NULL

  ns = 0L & nl = 0L & nb = 0L & mi = '' & cs = ''
  OPENR, l, h, /GET_LUN
  ln = ''
  while EOF(l) eq 0 do begin
    READF, l, ln
    u = STRLOWCASE(STRTRIM(ln, 2))
    if STRPOS(u, 'samples') eq 0 then begin
      v = STREGEX(u, '[0-9]+', /EXTRACT)
      if N_ELEMENTS(v) ge 1 then ns = LONG(v[0])
    endif
    if STRPOS(u, 'lines') eq 0 then begin
      v = STREGEX(u, '[0-9]+', /EXTRACT)
      if N_ELEMENTS(v) ge 1 then nl = LONG(v[0])
    endif
    if STRPOS(u, 'bands') eq 0 then begin
      v = STREGEX(u, '[0-9]+', /EXTRACT)
      if N_ELEMENTS(v) ge 1 then nb = LONG(v[0])
    endif
    if STRPOS(u, 'map info') eq 0 then mi = STRTRIM(ln, 2)
    if STRPOS(u, 'coordinate system string') eq 0 then cs = STRTRIM(ln, 2)
  endwhile
  FREE_LUN, l

  return, HASH('ns', ns, 'nl', nl, 'nb', nb, 'mapinfo', mi, 'csys', cs)
end

function sdBroveySharpen, panFn, msFn, outFn, errmsg = errmsg, block = blockIn
  compile_opt idl2, hidden

  errmsg = ''
  if ~FILE_TEST(panFn) then begin
    errmsg = 'PAN radiance raster missing: ' + panFn
    return, 0B
  endif
  if ~FILE_TEST(msFn) then begin
    errmsg = 'MSS radiance raster missing: ' + msFn
    return, 0B
  endif

  ph = sdBroveyHdrInfo(panFn)
  mh = sdBroveyHdrInfo(msFn)
  if ~ISA(ph, 'HASH') or ~ISA(mh, 'HASH') then begin
    errmsg = 'input header missing or unreadable'
    return, 0B
  endif
  if ph['nb'] ne 1 then begin
    errmsg = 'PAN must be single band, got ' + STRTRIM(ph['nb'], 2)
    return, 0B
  endif
  if mh['nb'] lt 3 then begin
    errmsg = 'MSS must have at least 3 bands, got ' + STRTRIM(mh['nb'], 2)
    return, 0B
  endif
  if ph['ns'] le 0 or ph['nl'] le 0 or mh['ns'] le 0 or mh['nl'] le 0 then begin
    errmsg = 'invalid raster dimensions in header'
    return, 0B
  endif

  pns = LONG(ph['ns']) & pnl = LONG(ph['nl'])
  mns = LONG(mh['ns']) & mnl = LONG(mh['nl']) & mnb = LONG(mh['nb'])
  rs = DOUBLE(pns) / DOUBLE(mns)
  rl = DOUBLE(pnl) / DOUBLE(mnl)
  if ABS(rs - 4D) gt 0.5D or ABS(rl - 4D) gt 0.5D then begin
    errmsg = 'PAN/MSS grid ratio is not about 4:1'
    return, 0B
  endif

  ;read the four MSS bands into memory as float32 (BSQ)
  msall = FLTARR(mns, mnl, mnb)
  OPENR, mu, msFn, /GET_LUN
  for k = 0, mnb - 1 do begin
    tmp = FLTARR(mns, mnl)
    READU, mu, tmp
    msall[*, *, k] = tmp
  endfor
  FREE_LUN, mu

  blk = ISA(blockIn) ? LONG(blockIn) : 256L
  if blk lt 1 then blk = 256L

  OPENR, pu, panFn, /GET_LUN
  OPENW, wu, outFn, /GET_LUN
  for r0 = 0L, pnl - 1L, blk do begin
    r1 = (r0 + blk - 1L) < (pnl - 1L)
    nr = r1 - r0 + 1L

    panblk = FLTARR(pns, nr)
    READU, pu, panblk

    m0 = LONG(FLOOR(DOUBLE(r0) / rl))
    m1 = LONG(CEIL(DOUBLE(r1 + 1L) / rl)) - 1L
    m1 = m1 < (mnl - 1L)
    if m1 lt m0 then m1 = m0
    nms = m1 - m0 + 1L

    up = FLTARR(pns, mnb, nr)
    for k = 0, mnb - 1 do begin
      up[*, k, *] = CONGRID(REFORM(msall[*, m0:m1, k], mns, nms), pns, nr, /INTERP)
    endfor
    sumb = REFORM(TOTAL(up, 2), pns, nr)
    for k = 0, mnb - 1 do begin
      up[*, k, *] = up[*, k, *] * panblk / (sumb > 1.0E-6)
    endfor
    WRITEU, wu, up
  endfor
  FREE_LUN, pu
  FREE_LUN, wu
  msall = 0

  ;ENVI header on the PAN grid
  hdr = ['ENVI', $
         'samples = ' + STRTRIM(pns, 2), $
         'lines = '   + STRTRIM(pnl, 2), $
         'bands = '   + STRTRIM(mnb, 2), $
         'header offset = 0', $
         'file type = ENVI Standard', $
         'data type = 4', $
         'interleave = bsq', $
         'byte order = 0']
  if ph['mapinfo'] ne '' then hdr = [hdr, ph['mapinfo']]
  if ph['csys']    ne '' then hdr = [hdr, ph['csys']]

  stem = outFn
  if STRLEN(outFn) gt 4 then begin
    if STRMID(STRUPCASE(outFn), STRLEN(outFn) - 4, 4) eq '.DAT' then stem = STRMID(outFn, 0, STRLEN(outFn) - 4)
  endif
  sdWriteHeaderFile, stem + '.hdr', hdr

  return, 1B
end
