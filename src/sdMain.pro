;+
; Snowy-dove 3.0 Alpha main entry
;
; :Usage:
;   sdMain, input
;       [, DEM=demfn] [, ROOT=root] [, TEMPDIR=tempdir]
;       [, /RESUME] [, /OVERWRITE] [, /CLEANTEMP] [, /VERBOSE]
;       [, APPROVE_BROVEY_SCENE='GF2_PMS1_20250402']
;       [, BROVEY_REASON='...']
;
; Brovey is never automatic.  A scene must be named explicitly (keyword or
; brovey_approved_scenes in the config) and the approval is written to that
; scene's state.json before Brovey starts.  /ALLOW_BROVEY is deprecated and
; deliberately ignored.
;-
pro sdMain, inputIn, dem = demfn, root = ROOT, tempdir = TEMPDIR, $
            resume = RESUME, overwrite = OVERWRITE, cleantemp = CLEANTEMP, $
            retry_awaiting = RETRY_AWAITING, allow_brovey = ALLOW_BROVEY, $
            approve_brovey_scene = approveBroveyScene, brovey_reason = broveyReasonIn, $
            verbose = VERBOSE, config = configFn, __debug = __DEBUG
  compile_opt idl2, hidden
  common sdblock, e, sdstruct, logfn, py, islinux, lun
  common sdlog_ctl, sdVerbose
  ON_ERROR, ISA(__DEBUG) ? 0 : 2

  sdVerbose = KEYWORD_SET(VERBOSE)

  __version__ = '3.0-alpha'

  if ~ISA(inputIn) then inputIn = DIALOG_PICKFILE(/DIRECTORY)
  if ~FILE_TEST(inputIn) then begin
    PRINTF, -1, '************************** INPUT NOT FOUND: ' + STRTRIM(STRING(inputIn), 2)
    return
  endif

  ;---------------- resolve input list ----------------
  isDir = FILE_TEST(inputIn, /DIRECTORY)
  tgzRes = ''
  nTgz   = 0L
  inputs = ''
  if isDir then begin
    tgzRes = FILE_SEARCH(FILEPATH('*.tar.gz', ROOT_DIR=inputIn), COUNT = nTgz)
    if nTgz gt 0 then begin
      inputs = tgzRes
    endif else begin
      panRes = FILE_SEARCH(FILEPATH('*-PAN*.tiff', ROOT_DIR=inputIn), COUNT = nPan)
      if nPan gt 0 then inputs = [inputIn] $
      else begin
        PRINTF, -1, '************************** NO SCENE DATA FOUND IN ' + STRTRIM(STRING(inputIn), 2)
        return
      endelse
    endelse
  endif else begin
    if STRPOS(STRUPCASE(inputIn), '.TAR.GZ') eq -1 then begin
      PRINTF, -1, '************************** INPUT IS NOT A DIRECTORY OR TAR.GZ'
      return
    endif
    inputs = [inputIn]
  endelse

  ;---------------- optional JSON configuration ----------------
  cfg = sdLoadConfig(ISA(configFn) ? configFn : '')
  if ~ISA(ROOT)    and cfg['output_root'] ne '' then ROOT    = cfg['output_root']
  if ~ISA(TEMPDIR) and cfg['temp_dir']    ne '' then TEMPDIR = cfg['temp_dir']
  if ~ISA(demfn)   and cfg['dem']         ne '' then demfn   = cfg['dem']
  if ~ISA(RESUME)      then RESUME    = cfg['resume']
  if ~ISA(CLEANTEMP)   then CLEANTEMP = cfg['clean_temp']

  ;old global switches are intentionally ignored: Brovey requires per-scene approval
  if KEYWORD_SET(ALLOW_BROVEY) then begin
    PRINTF, -1, sdTimeStr() + ' WARNING: /ALLOW_BROVEY is ignored. Use APPROVE_BROVEY_SCENE=<scene id> after a manual review.'
    sdLog, '/allow_brovey ignored; per-scene approval is required', level = 'WARN'
  endif
  if cfg.HasKey('allow_brovey') and ISA(cfg['allow_brovey']) then begin
    if LONG(cfg['allow_brovey']) ne 0 then begin
      PRINTF, -1, sdTimeStr() + ' WARNING: config key allow_brovey is ignored. Use brovey_approved_scenes with exact scene ids.'
      sdLog, 'config allow_brovey ignored; per-scene approval is required', level = 'WARN'
    endif
  endif

  ;per-scene Brovey approval list (keyword wins over config)
  approveList = !NULL
  if ISA(approveBroveyScene) and STRTRIM(STRING(approveBroveyScene), 2) ne '' then begin
    approveList = [STRTRIM(STRING(approveBroveyScene), 2)]
  endif else if cfg.HasKey('brovey_approved_scenes') and ISA(cfg['brovey_approved_scenes']) then begin
    v = cfg['brovey_approved_scenes']
    if N_ELEMENTS(v) gt 0 then begin
      for i = 0, N_ELEMENTS(v) - 1 do begin
        s = STRTRIM(STRING(v[i]), 2)
        if s ne '' then approveList = [approveList, s]
      endfor
    endif
  endif

  broveyReason = ''
  if ISA(broveyReasonIn) then begin
    broveyReason = STRTRIM(STRING(broveyReasonIn), 2)
  endif else begin
    if cfg.HasKey('brovey_reason') and ISA(cfg['brovey_reason']) then $
      broveyReason = STRTRIM(STRING(cfg['brovey_reason']), 2)
  endelse

  ;band metadata: only an explicitly confirmed configuration is accepted;
  ;there is no built-in wavelength/band-order fallback.
  bandMeta = !NULL
  if cfg.HasKey('band_metadata_confirmed') and ISA(cfg['band_metadata_confirmed']) then begin
    if LONG(cfg['band_metadata_confirmed']) ne 0 then begin
      w = !NULL
      if cfg.HasKey('band_wavelength_nm') then w = cfg['band_wavelength_nm']
      r = 0L & n = 0L
      if cfg.HasKey('red_band') then r = LONG(cfg['red_band'])
      if cfg.HasKey('nir_band') then n = LONG(cfg['nir_band'])
      if N_ELEMENTS(w) eq 4 then begin
        src = 'USER_CONFIRMED_CONFIG'
        if cfg.HasKey('band_metadata_source') and ISA(cfg['band_metadata_source']) then begin
          s2 = STRTRIM(STRING(cfg['band_metadata_source']), 2)
          if s2 ne '' then src = s2
        endif
        bandMeta = HASH('wavelength', w, 'red_band', r, 'nir_band', n, $
                        'confirmed', 1B, 'source', src)
        sdLog, 'band metadata supplied by user-confirmed configuration: ' + src
      endif else begin
        sdLog, 'band_metadata_confirmed is set but band_wavelength_nm does not contain 4 values', level = 'WARN'
      endelse
    endif
  endif

  ;---------------- output root (never deleted) ----------------
  parentDir = isDir ? inputIn : FILE_DIRNAME(inputIn)
  outputRoot = ISA(ROOT) ? ROOT : FILEPATH('Snowy-Dove-Output', ROOT_DIR=parentDir)
  sdMkdirs, outputRoot
  tempRoot = ISA(TEMPDIR) ? TEMPDIR : FILEPATH('Snowy-Dove-Temp', ROOT_DIR=parentDir)
  sdMkdirs, tempRoot
  logDir = FILEPATH('07_Logs', ROOT_DIR=outputRoot)
  sdMkdirs, logDir
  logfn = FILEPATH('session_' + sdTimeStr(/FILENAME) + '.log', ROOT_DIR=logDir)

  ;---------------- ENVI environment ----------------
  e = ENVI(/CURRENT)
  ownsEnvi = 0B
  if ~ISA(e) then begin
    e = ENVI(/HEADLESS)
    ownsEnvi = 1B
  endif
  defaultdem = FILEPATH('GMTED2010.jp2', ROOT_DIR=e.ROOT_DIR, SUBDIRECTORY='data')
  if ISA(demfn) then begin
    if ~FILE_TEST(demfn) then demfn = defaultdem
  endif else demfn = defaultdem

  islinux = !version.OS eq 'linux'
  GET_LUN, lun

  PRINTF, -1, sdTimeStr() + ' SNOWY DOVE ' + __version__
  PRINTF, -1, sdTimeStr() + ' OUTPUT ROOT: ' + outputRoot
  PRINTF, -1, sdTimeStr() + ' TEMP ROOT  : ' + tempRoot
  PRINTF, -1, sdTimeStr() + ' SESSION LOG: ' + logfn
  sdLog, 'SNOWY DOVE ' + __version__ + ' start', /HEAD
  sdLog, 'output root: ' + outputRoot
  sdLog, 'temp root  : ' + tempRoot
  if ISA(demfn) then sdLog, 'dem        : ' + demfn

  ;---------------- batch ----------------
  sdBatchManager, inputs, DEM = demfn, ROOT = outputRoot, TEMPDIR = tempRoot, $
                  RESUME = RESUME, OVERWRITE = OVERWRITE, CLEANTEMP = CLEANTEMP, $
                  RETRY_AWAITING = RETRY_AWAITING, $
                  BAND_META = bandMeta, $
                  APPROVE_BROVEY_SCENES = approveList, $
                  BROVEY_REASON = broveyReason, $
                  VERBOSE = VERBOSE

  sdLog, 'SNOWY DOVE end', /HEAD
  if ownsEnvi then e.Close
  PRINTF, -1, sdTimeStr() + ' THANKS FOR USING'
end
