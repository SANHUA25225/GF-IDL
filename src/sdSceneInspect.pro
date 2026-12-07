;+
; Inspect a GF-2 PMS scene, either an extracted directory or a tar.gz archive
;
; :Arguments:
;   inputPath : scene directory or tar.gz filename
;
; :Keywords:
;   TEMPDIR   : directory used to extract a tar.gz
;   VERBOSE   : print a short summary
;   BAND_META : user-confirmed HASH with keys wavelength (nm), red_band,
;               nir_band, confirmed (1/0), source.  Required when the XML
;               does not carry band centre wavelengths.
;
; :Returns:
;   HASH with file paths, raster geometry, XML fields and validation results
;   (band source and verification flags are included; unverified bands never
;   fall back to hard-coded values)
;-
function sdSceneInspect, inputPath, tempdir = tempdirIn, verbose = VERBOSE, band_meta = bandMeta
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

  ;band metadata: real XML first, then an explicitly user-confirmed config.
  ;Hard-coded wavelengths/band order are deliberately NOT used, because the
  ;GF-2 L1A XML of this project has no wavelength or band-name fields.
  wavelength    = !NULL
  redBand       = 0L & nirBand = 0L
  bandSource    = ''
  bandVerified  = 0B
  bandNote      = ''

  wXml = !NULL
  if ISA(msMeta) then wXml = msMeta['wavelength']
  if ~ISA(wXml) and ISA(panMeta) then wXml = panMeta['wavelength']
  if ISA(wXml) and N_ELEMENTS(wXml) eq 4 then begin
    goodW = 1B
    for i = 0, 3 do begin
      if ~FINITE(wXml[i]) or wXml[i] le 0 then goodW = 0B
    endfor
    if goodW then begin
      wavelength = DOUBLE(wXml)
      ;derive Red/NIR from the actual centre wavelengths, not from position
      dr = DBLARR(4) & dn = DBLARR(4)
      for i = 0, 3 do begin
        dr[i] = ABS(wavelength[i] - 665D)
        dn[i] = ABS(wavelength[i] - 821D)
      endfor
      ir = WHERE(dr eq MIN(dr))
      in = WHERE(dn eq MIN(dn))
      if ir[0] ne in[0] then begin
        redBand = LONG(ir[0]) + 1L
        nirBand = LONG(in[0]) + 1L
        bandVerified = 1B
        bandSource   = 'XML'
        bandNote     = 'band order derived from XML centre wavelengths (unit inferred from magnitude)'
      endif
    endif
  endif

  if ~bandVerified and ISA(bandMeta, 'HASH') then begin
    confirmed = 0B
    if bandMeta.HasKey('confirmed') and ISA(bandMeta['confirmed']) then begin
      if LONG(bandMeta['confirmed']) ne 0 then confirmed = 1B
    endif
    w = !NULL & r = 0L & n = 0L
    if bandMeta.HasKey('wavelength') then w = bandMeta['wavelength']
    if bandMeta.HasKey('red_band')   then r = LONG(bandMeta['red_band'])
    if bandMeta.HasKey('nir_band')   then n = LONG(bandMeta['nir_band'])
    if confirmed and N_ELEMENTS(w) eq 4 and r ge 1 and r le 4 and n ge 1 and n le 4 and r ne n then begin
      goodW = 1B
      for i = 0, 3 do begin
        if ~FINITE(w[i]) or w[i] le 0 then goodW = 0B
      endfor
      if goodW then begin
        wavelength   = DOUBLE(w)
        redBand      = r
        nirBand      = n
        bandVerified = 1B
        bandSource   = 'USER_CONFIRMED_CONFIG'
        if bandMeta.HasKey('source') and ISA(bandMeta['source']) then begin
          if STRTRIM(STRING(bandMeta['source']), 2) ne '' then $
            bandSource = STRTRIM(STRING(bandMeta['source']), 2)
        endif
        bandNote = 'band order and wavelengths supplied by user-confirmed configuration'
      endif
    endif
  endif

  if ~bandVerified then begin
    bandNote = 'XML has no band centre wavelength/name; Red/NIR order is not verifiable. ' + $
               'QUAC and NDVI will stop until band metadata is confirmed.'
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
  if ~bandVerified then warn = [warn, 'BAND_WAVELENGTH_UNVERIFIED', 'BAND_ORDER_UNVERIFIED']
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
    PRINTF, -1, '  band source: ' + (bandSource eq '' ? '(unverified)' : bandSource) + $
                ', verified=' + (bandVerified ? 'YES' : 'NO')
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
               'band_source'     , bandSource              , $
               'band_meta_verified', bandVerified          , $
               'band_note'       , bandNote                , $
               'valid'           , N_ELEMENTS(errs) eq 0   , $
               'errors'          , errTxt                  , $
               'warnings'        , warnTxt)
end
