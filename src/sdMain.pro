;+
; Snowy-dove 3.0 Alpha main entry
;
; :Usage:
;   sdMain, input
;       [, DEM=demfn] [, ROOT=root] [, TEMPDIR=tempdir]
;       [, /RESUME] [, /OVERWRITE] [, /CLEANTEMP] [, /VERBOSE]
;
; input can be:
;   - an extracted GF-2 scene directory
;   - a single .tar.gz archive
;   - a directory that contains one or more .tar.gz archives
;-
pro sdMain, inputIn, dem = demfn, root = ROOT, tempdir = TEMPDIR, $
            resume = RESUME, overwrite = OVERWRITE, cleantemp = CLEANTEMP, $
            retry_awaiting = RETRY_AWAITING, allow_brovey = ALLOW_BROVEY, $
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
  if ~ISA(ALLOW_BROVEY) then ALLOW_BROVEY = cfg['allow_brovey']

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
                  RETRY_AWAITING = RETRY_AWAITING, ALLOW_BROVEY = ALLOW_BROVEY, $
                  VERBOSE = VERBOSE

  sdLog, 'SNOWY DOVE end', /HEAD
  if ownsEnvi then e.Close
  PRINTF, -1, sdTimeStr() + ' THANKS FOR USING'
end
