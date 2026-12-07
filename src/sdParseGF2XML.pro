;+
; Parse a GF-2 L1A product XML into a HASH
;
; Band centre wavelengths are read from the XML when the product actually
; provides them (several possible tag spellings).  The real GF-2 L1A product
; used by this project has NO wavelength tags, so WAVELENGTH is !NULL there and
; the caller must stop QUAC/NDVI until the band metadata is confirmed.
;
; :Arguments:
;   fn : XML filename
;-
function sdParseGF2XML, fn
  compile_opt idl2, hidden

  if ~FILE_TEST(fn) then return, !NULL

  OPENR, lun, fn, /GET_LUN
  line = ''
  txt  = ''
  while EOF(lun) eq 0 do begin
    READF, lun, line
    txt = txt + ' ' + line
  endwhile
  FREE_LUN, lun

  sat   = STRUPCASE(sdXMLTag(txt, 'SatelliteID'))
  sen   = STRUPCASE(sdXMLTag(txt, 'SensorID'))
  start = sdXMLTag(txt, 'StartTime')
  ctr   = sdXMLTag(txt, 'CenterTime')
  acq   = ''
  if STRLEN(start) ge 10 then acq = STRJOIN(STRSPLIT(STRMID(start, 0, 10), '-', /EXTRACT))

  coefTxt = sdXMLTag(txt, 'AbsCeof')
  coef    = !NULL
  if coefTxt ne '' then begin
    toks = STRSPLIT(coefTxt, ',', /EXTRACT)
    coef = DBLARR(N_ELEMENTS(toks))
    for i = 0, N_ELEMENTS(toks) - 1 do coef[i] = DOUBLE(STRTRIM(toks[i], 2))
  endif

  gsdS = sdXMLTag(txt, 'ImageGSD')
  widS = sdXMLTag(txt, 'WidthInPixels')
  heiS = sdXMLTag(txt, 'HeightInPixels')
  gsd = 0D  & wid = 0L & hei = 0L

  ;<Bands> may be a single band id ("5") or a list ("1,2,3,4")
  banS = sdXMLTag(txt, 'Bands')
  ban = 0L & bandIds = !NULL
  if banS ne '' then begin
    toks = STRSPLIT(banS, ',', /EXTRACT)
    ids  = LONARR(N_ELEMENTS(toks))
    okId = 1B
    for i = 0, N_ELEMENTS(toks) - 1 do begin
      s = STRTRIM(toks[i], 2)
      if STREGEX(s, '^[0-9]+$') eq -1 then okId = 0B else ids[i] = LONG(s)
    endfor
    if okId then begin
      bandIds = ids
      ban = (N_ELEMENTS(ids) eq 1) ? ids[0] : N_ELEMENTS(ids)
    endif
  endif

  ;band centre wavelengths (real GF-2 L1A XML has none)
  wTags = ['CenterWaveLength', 'CenterWavelength', 'CentralWaveLength', $
           'SpectralWavelength', 'BandWaveLength', 'BandCenterWavelength', $
           'WaveLength', 'Wavelength']
  wRaw = '' & wTag = ''
  for i = 0, N_ELEMENTS(wTags) - 1 do begin
    v = sdXMLTag(txt, wTags[i])
    if v ne '' then begin
      wRaw = v & wTag = wTags[i]
      break
    endif
  endfor

  wlen = !NULL
  if wRaw ne '' then begin
    toks = STRSPLIT(wRaw, ',', /EXTRACT)
    vals = DBLARR(N_ELEMENTS(toks))
    okW  = 1B
    for i = 0, N_ELEMENTS(toks) - 1 do begin
      s = STRTRIM(toks[i], 2)
      if STREGEX(s, '^[0-9.]+([eE][-+]?[0-9]+)?$') eq -1 then okW = 0B $
      else vals[i] = DOUBLE(s)
    endfor
    if okW and N_ELEMENTS(vals) eq 4 then begin
      ;unit is not declared in GF-2 XML; infer nanometres vs micrometres
      ;from magnitude.  This is recorded as an inferred source by the caller.
      if MAX(vals) lt 20D then vals = vals * 1000D
      wlen = vals
    endif
  endif

  if STREGEX(gsdS, '^[0-9.]+$') ne -1 then gsd = DOUBLE(gsdS)
  if STREGEX(widS, '^[0-9]+$')   ne -1 then wid = LONG(widS)
  if STREGEX(heiS, '^[0-9]+$')   ne -1 then hei = LONG(heiS)

  return, HASH('xml_fn'          , fn                        , $
               'satellite'       , sat                       , $
               'sensor'          , sen                       , $
               'start_time'      , start                     , $
               'center_time'     , ctr                       , $
               'acquisition_date', acq                       , $
               'product_id'      , sdXMLTag(txt, 'ProductID'), $
               'scene_id_xml'    , sdXMLTag(txt, 'SceneID')  , $
               'level'           , sdXMLTag(txt, 'ProductLevel'), $
               'projection'      , sdXMLTag(txt, 'MapProjection'), $
               'gsd'             , gsd                       , $
               'width'           , wid                       , $
               'height'          , hei                       , $
               'bands'           , ban                       , $
               'band_ids'        , bandIds                   , $
               'wavelength'      , wlen                      , $
               'wavelength_tag'  , wTag                      , $
               'gain_mode'       , sdXMLTag(txt, 'GainMode') , $
               'integration_time', sdXMLTag(txt, 'IntegrationTime'), $
               'absceof'         , coef)
end
