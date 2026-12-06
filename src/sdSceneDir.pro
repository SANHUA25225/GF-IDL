;+
; Build the per-scene directory layout for Snowy-dove 3.0
;
; Layout:
;   <root>/<scene_id>/
;       00_Metadata/  01_Radiance/  02_Orthorectified/  03_Reflectance/
;       04_Fusion/    05_NDVI/      06_QC/              07_Logs/
;       state.json    quality.json
;
; :Arguments:
;   sceneBase : scene id base, e.g. 'GF2_PMS1_20250402'
;   inputPath : absolute input path (directory or tar.gz) used for ownership
;
; :Keywords:
;   ROOT   : output root directory
;   CREATE : create the directory tree
;   SUFFIX : forced suffix used for conflict resolution
;-
function sdSceneDir, sceneBase, inputPath, root = rootIn, create = CREATE, suffix = SUFFIX
  compile_opt idl2, hidden

  base = STRUPCASE(STRTRIM(STRING(sceneBase), 2))
  if base eq '' then return, !NULL
  inp = STRUPCASE(FILE_EXPAND_PATH(inputPath))

  root = ISA(rootIn) ? rootIn : FILEPATH('Snowy-Dove-Output', ROOT_DIR=FILE_DIRNAME(inputPath))
  sdMkdirs, root

  ;ownership test is inlined to keep one routine per file (IDL auto-compile)
  if ISA(SUFFIX) then begin
    suffixStr = STRTRIM(SUFFIX, 2)
    sceneId   = base + '_' + suffixStr
  endif else begin
    sceneId   = base
    suffixStr = ''
    cand      = FILEPATH(base, ROOT_DIR=root)
    owned     = 0B
    exists    = FILE_TEST(cand, /DIRECTORY)
    if exists then begin
      stFn = FILEPATH('state.json', ROOT_DIR=cand)
      old  = sdSceneStateRead(stFn)
      if ISA(old, 'HASH') then begin
        if old.HasKey('input_source') then begin
          if STRUPCASE(FILE_EXPAND_PATH(STRING(old['input_source']))) eq inp then owned = 1B
        endif
      endif
    endif
    if exists and ~owned then begin
      found = 0B
      for i = 2, 99 do begin
        s2    = STRING(i, FORMAT='(I02)')
        cand2 = FILEPATH(base + '_' + s2, ROOT_DIR=root)
        if ~FILE_TEST(cand2, /DIRECTORY) then begin
          sceneId = base + '_' + s2 & suffixStr = s2 & found = 1B & break
        endif
        stFn2 = FILEPATH('state.json', ROOT_DIR=cand2)
        old2  = sdSceneStateRead(stFn2)
        if ISA(old2, 'HASH') then begin
          if old2.HasKey('input_source') then begin
            if STRUPCASE(FILE_EXPAND_PATH(STRING(old2['input_source']))) eq inp then begin
              sceneId = base + '_' + s2 & suffixStr = s2 & found = 1B & break
            endif
          endif
        endif
      endfor
      if ~found then begin
        sceneId = base + '_99' & suffixStr = '99'
      endif
    endif
  endelse

  sceneDir       = FILEPATH(sceneId, ROOT_DIR=root)
  metadataDir    = FILEPATH('00_Metadata'     , ROOT_DIR=sceneDir)
  radianceDir    = FILEPATH('01_Radiance'     , ROOT_DIR=sceneDir)
  orthoDir       = FILEPATH('02_Orthorectified', ROOT_DIR=sceneDir)
  reflectanceDir = FILEPATH('03_Reflectance'  , ROOT_DIR=sceneDir)
  fusionDir      = FILEPATH('04_Fusion'       , ROOT_DIR=sceneDir)
  ndviDir        = FILEPATH('05_NDVI'         , ROOT_DIR=sceneDir)
  qcDir          = FILEPATH('06_QC'           , ROOT_DIR=sceneDir)
  logsDir        = FILEPATH('07_Logs'         , ROOT_DIR=sceneDir)

  if ISA(CREATE) then begin
    sdMkdirs, sceneDir
    sdMkdirs, metadataDir
    sdMkdirs, radianceDir
    sdMkdirs, orthoDir
    sdMkdirs, reflectanceDir
    sdMkdirs, fusionDir
    sdMkdirs, ndviDir
    sdMkdirs, qcDir
    sdMkdirs, logsDir
  endif

  return, HASH('scene_id'        , sceneId       , $
               'scene_dir'       , sceneDir      , $
               'metadata_dir'    , metadataDir   , $
               'radiance_dir'    , radianceDir   , $
               'ortho_dir'       , orthoDir      , $
               'reflectance_dir' , reflectanceDir, $
               'fusion_dir'      , fusionDir     , $
               'ndvi_dir'        , ndviDir       , $
               'qc_dir'          , qcDir         , $
               'logs_dir'        , logsDir       , $
               'state_fn'        , FILEPATH('state.json', ROOT_DIR=sceneDir)     , $
               'quality_json_fn' , FILEPATH('quality.json', ROOT_DIR=qcDir)      , $
               'quality_md_fn'   , FILEPATH('quality_report.md', ROOT_DIR=qcDir) , $
               'log_fn'          , FILEPATH(sceneId + '.log', ROOT_DIR=logsDir)  , $
               'input_archive'   , FILE_EXPAND_PATH(inputPath)                   , $
               'suffix'          , suffixStr)
end
