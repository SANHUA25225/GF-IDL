;+
; Parse a GF-2 L1A product XML into a HASH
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
  banS = sdXMLTag(txt, 'Bands')
  gsd = 0D  & wid = 0L & hei = 0L & ban = 0L
  if STREGEX(gsdS, '^[0-9.]+$') ne -1 then gsd = DOUBLE(gsdS)
  if STREGEX(widS, '^[0-9]+$')   ne -1 then wid = LONG(widS)
  if STREGEX(heiS, '^[0-9]+$')   ne -1 then hei = LONG(heiS)
  if STREGEX(banS, '^[0-9]+$')   ne -1 then ban = LONG(banS)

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
               'gain_mode'       , sdXMLTag(txt, 'GainMode') , $
               'integration_time', sdXMLTag(txt, 'IntegrationTime'), $
               'absceof'         , coef)
end
