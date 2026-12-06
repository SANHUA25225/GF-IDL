;+
; Inspect a GF-2 PMS scene, either an extracted directory or a tar.gz archive
;
; :Arguments:
;   inputPath : scene directory or tar.gz filename
;
; :Keywords:
;   TEMPDIR : directory used to extract a tar.gz
;   VERBOSE : print a short summary
;
; :Returns:
;   HASH with file paths, raster geometry, XML fields and validation results
;-
function sdSceneInspect, inputPath, tempdir = tempdirIn, verbose = VERBOSE
  compile_opt idl2, hidden

  if ~ISA(inputPath) then return, !NULL
  p = FILE_EXPAND_PATH(inputPath)
  if ~FILE_TEST(p) then return, !NULL

  isTgz = 0
  tmpExtracted = 0B
  if FILE_TEST(p, /DIRECTORY) then begin
    work = p
  endif else begin
    if STRPOS(STRUPCASE(p), '.TAR.GZ') eq -1 then return, !NULL
    isTgz = 1
    base   = FILE_BASENAME(p, '.tar.gz')
    tmpRoot = ISA(tempdirIn) ? tempdirIn : FILEPATH('Snowy-Dove-Temp', ROOT_DIR=FILE_DIRNAME(p))
    sdMkdirs, tmpRoot
    work = FILEPATH(base + '_SnowyDove', ROOT_DIR=tmpRoot)
    if ~FILE_TEST(work, /DIRECTORY) then begin
      sdMkdirs, work
      FILE_UNTAR, p, work
      tmpExtracted = 1B
    endif
  endelse

  ;locate the PAN and MSS products
  panRes = FILE_SEARCH(work, '*-PAN*.tiff', COUNT = nPan)
  msRes  = FILE_SEARCH(work, '*-MSS*.tiff', COUNT = nMs)
  panFn  = (nPan gt 0) ? panRes[0] : ''
  msFn   = (nMs  gt 0) ? msRes[0]  : ''

  panRpbRes = FILE_SEARCH(work, '*-PAN*.rpb', COUNT = nPanR)
  msRpbRes  = FILE_SEARCH(work, '*-MSS*.rpb', COUNT = nMsR)
  panRpb    = (nPanR gt 0) ? panRpbRes[0] : ''
  msRpb     = (nMsR  gt 0) ? msRpbRes[0]  : ''

  panXmlRes = FILE_SEARCH(work, '*-PAN*.xml', COUNT = nPanX)
  msXmlRes  = FILE_SEARCH(work, '*-MSS*.xml', COUNT = nMsX)
  panXml    = (nPanX gt 0) ? panXmlRes[0] : ''
  msXml     = (nMsX  gt 0) ? msXmlRes[0]  : ''

  rootXml = ''
  if panFn ne '' then begin
    bn = FILE_BASENAME(panFn)
    pos = STRPOS(STRUPCASE(bn), '-PAN')
    if pos gt 0 then rootXml = FILEPATH(STRMID(bn, 0, pos) + '.xml', ROOT_DIR=work)
  endif
  if rootXml eq '' or ~FILE_TEST(rootXml) then begin
    anyXml   = FILE_SEARCH(work, '*.xml', COUNT = nAny)
    rootXml  = ''
    if nAny gt 0 then begin
      for i = 0, nAny - 1 do begin
        b = STRUPCASE(FILE_BASENAME(anyXml[i]))
        if STRPOS(b, '-PAN') eq -1 and STRPOS(b, '-MSS') eq -1 and b ne 'ORDER.XML' then begin
          rootXml = anyXml[i]
          break
        endif
      endfor
    endif
  endif

  panMeta = (ISA(panXml) and panXml ne '') ? sdParseGF2XML(panXml) : !NULL
  msMeta  = (ISA(msXml)  and msXml  ne '') ? sdParseGF2XML(msXml)  : !NULL

  ;raster geometry from TIFF header only (no pixel loading)
  panNs = 0L & panNl = 0L & panNb = 0L & panDt = 0L
  msNs  = 0L & msNl  = 0L & msNb  = 0L & msDt  = 0L
  if panFn ne '' then begin
    okp = QUERY_TIFF(panFn, sp)
    if okp then begin
      panNs = LONG(sp.DIMENSIONS[0]) & panNl = LONG(sp.DIMENSIONS[1])
      panNb = LONG(sp.CHANNELS) & panDt = LONG(sp.PIXEL_TYPE)
    endif
  endif
  if msFn ne '' then begin
    okm = QUERY_TIFF(msFn, sm)
    if okm then begin
      msNs = LONG(sm.DIMENSIONS[0]) & msNl = LONG(sm.DIMENSIONS[1])
      msNb = LONG(sm.CHANNELS) & msDt = LONG(sm.PIXEL_TYPE)
    endif
  endif

  ;band-count fallback: trust the product XML when the TIFF container layout
  ;does not expose the expected sample count (pages, RGB layout, etc.)
  panBandsFromXml = 0B & msBandsFromXml = 0B
  if ISA(panMeta) then begin
    if panNb ne 1 and panMeta['bands'] ge 1 then begin
      panNb = LONG(panMeta['bands']) & panBandsFromXml = 1B
    endif
  endif
  if ISA(msMeta) then begin
    if msNb ne 4 and msMeta['bands'] ge 1 then begin
      msNb = LONG(msMeta['bands']) & msBandsFromXml = 1B
    endif
  endif

  ;scene identifiers
  sat = ISA(panMeta) ? panMeta['satellite'] : ''
  sen = ISA(panMeta) ? panMeta['sensor']    : ''
  acq = ISA(panMeta) ? panMeta['acquisition_date'] : ''
  if sat eq '' or sen eq '' or acq eq '' then begin
    tok = STRTOK(FILE_BASENAME(p), '_', /EXTRACT)
    if sat eq '' and N_ELEMENTS(tok) ge 1 then sat = STRUPCASE(tok[0])
    if sen eq '' and N_ELEMENTS(tok) ge 2 then sen = STRUPCASE(tok[1])
    if acq eq '' and N_ELEMENTS(tok) ge 5 then acq = tok[4]
  endif

  panCoef = ISA(panMeta) ? panMeta['absceof'] : !NULL
  msCoef  = ISA(msMeta)  ? msMeta['absceof']  : !NULL

  ;wavelength configuration for GF-2 PMS
  wavelength = !NULL
  redBand = 0 & nirBand = 0
  if sat eq 'GF2' and (sen eq 'PMS1' or sen eq 'PMS2') then begin
    wavelength = [492D, 555D, 665D, 821D]
    redBand = 3 & nirBand = 4
  endif

  ;validation
  errs = !NULL
  if panFn  eq '' then errs = [errs, 'PAN_TIFF_MISSING']
  if msFn   eq '' then errs = [errs, 'MSS_TIFF_MISSING']
  if panXml eq '' then errs = [errs, 'PAN_XML_MISSING']
  if msXml  eq '' then errs = [errs, 'MSS_XML_MISSING']
  if panRpb eq '' then errs = [errs, 'PAN_RPC_MISSING']
  if msRpb  eq '' then errs = [errs, 'MSS_RPC_MISSING']
  if sat ne 'GF2' then errs = [errs, 'UNSUPPORTED_SATELLITE']
  if sen ne 'PMS1' and sen ne 'PMS2' then errs = [errs, 'UNSUPPORTED_SENSOR']
  if panNb ne 1 then errs = [errs, 'PAN_BAND_COUNT_INVALID']
  if msNb  ne 4 then errs = [errs, 'MSS_BAND_COUNT_INVALID']
  if panNs le 0 or panNl le 0 then errs = [errs, 'PAN_DIMENSION_INVALID']
  if msNs  le 0 or msNl  le 0 then errs = [errs, 'MSS_DIMENSION_INVALID']
  if panDt ne 1 and panDt ne 2 and panDt ne 3 and panDt ne 12 and panDt ne 13 and panDt ne 14 and panDt ne 15 then $
    errs = [errs, 'PAN_DATA_TYPE_INVALID']
  if msDt ne 1 and msDt ne 2 and msDt ne 3 and msDt ne 12 and msDt ne 13 and msDt ne 14 and msDt ne 15 then $
    errs = [errs, 'MSS_DATA_TYPE_INVALID']
  if N_ELEMENTS(panCoef) ne 1 then errs = [errs, 'PAN_ABSCOEF_MISSING']
  if N_ELEMENTS(msCoef)  ne 4 then errs = [errs, 'MSS_ABSCOEF_MISSING']

  warn = !NULL
  if panBandsFromXml then warn = [warn, 'PAN_BANDS_FROM_XML']
  if msBandsFromXml then warn = [warn, 'MSS_BANDS_FROM_XML']
  if panDt ne 12 and panDt ne 2 then warn = [warn, 'PAN_DATA_TYPE_NOT_16BIT']
  if msDt  ne 12 and msDt  ne 2 then warn = [warn, 'MSS_DATA_TYPE_NOT_16BIT']
  if panNs gt 0 and msNs gt 0 then begin
    if ABS(DOUBLE(panNs) / DOUBLE(msNs) - 4D) gt 0.5 then warn = [warn, 'PAN_MSS_RATIO_SUSPECT']
  endif

  if KEYWORD_SET(VERBOSE) then begin
    PRINTF, -1, 'scene inspect: ' + p
    PRINTF, -1, '  satellite/sensor: ' + sat + ' / ' + sen
    PRINTF, -1, '  acquisition date: ' + acq
    PRINTF, -1, '  PAN: ' + STRTRIM(panNs, 2) + ' x ' + STRTRIM(panNl, 2) + ' x ' + STRTRIM(panNb, 2) + ' dt=' + STRTRIM(panDt, 2)
    PRINTF, -1, '  MSS: ' + STRTRIM(msNs, 2)  + ' x ' + STRTRIM(msNl, 2)  + ' x ' + STRTRIM(msNb, 2)  + ' dt=' + STRTRIM(msDt, 2)
    if N_ELEMENTS(errs) gt 0 then PRINTF, -1, '  errors: ' + STRJOIN(errs, ',')
  endif

  errTxt  = (N_ELEMENTS(errs) gt 0) ? STRJOIN(errs, '|') : ''
  warnTxt = (N_ELEMENTS(warn) gt 0) ? STRJOIN(warn, '|') : ''

  return, HASH('input_path'      , p                       , $
               'input_type'      , isTgz ? 'tgz' : 'dir' , $
               'working_dir'     , work                    , $
               'temp_extracted'  , tmpExtracted            , $
               'pan_fn'          , panFn                   , $
               'mss_fn'          , msFn                    , $
               'pan_xml'         , panXml                  , $
               'mss_xml'         , msXml                   , $
               'root_xml'        , rootXml                 , $
               'pan_rpb'         , panRpb                  , $
               'mss_rpb'         , msRpb                   , $
               'satellite'       , sat                     , $
               'sensor'          , sen                     , $
               'acquisition_date', acq                     , $
               'scene_id_base'   , sat + '_' + sen + '_' + acq, $
               'pan_ns'          , panNs                   , $
               'pan_nl'          , panNl                   , $
               'pan_nb'          , panNb                   , $
               'pan_dt'          , panDt                   , $
               'mss_ns'          , msNs                    , $
               'mss_nl'          , msNl                    , $
               'mss_nb'          , msNb                    , $
               'mss_dt'          , msDt                    , $
               'pan_abscoef'     , panCoef                 , $
               'mss_abscoef'     , msCoef                  , $
               'wavelength'      , wavelength              , $
               'red_band'        , redBand                 , $
               'nir_band'        , nirBand                 , $
               'valid'           , N_ELEMENTS(errs) eq 0   , $
               'errors'          , errTxt                  , $
               'warnings'        , warnTxt)
end
