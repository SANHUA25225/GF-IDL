;+
; Load the Snowy-dove 3.0 JSON configuration file, applying built-in defaults
; when the file is missing or a key is absent.
;-
function sdLoadConfig, fn
  compile_opt idl2, hidden

  cfg = HASH('output_root'     , ''          , $
             'temp_dir'        , ''          , $
             'dem'             , ''          , $
             'resume'          , 1B          , $
             'clean_temp'      , 0B          , $
             'calibration_mode', 'XML_ABSCOEF', $
             'quac_scale'      , 10000.0D    , $
             'allow_brovey'    , 0B          , $
             'red_band'        , 3L          , $
             'nir_band'        , 4L          , $
             'bigtiff_check'   , 1B)

  if ~ISA(fn) or ~FILE_TEST(fn) then return, cfg

  err = 0
  CATCH, err
  if err ne 0 then begin
    CATCH, /CANCEL
    return, cfg
  endif
  OPENR, lun, fn, /GET_LUN
  line = ''
  txt  = ''
  while EOF(lun) eq 0 do begin
    READF, lun, line
    txt = txt + line
  endwhile
  FREE_LUN, lun
  userCfg = JSON_PARSE(txt)
  CATCH, /CANCEL

  if ~ISA(userCfg, 'HASH') then return, cfg
  foreach k, userCfg.Keys() do cfg[k] = userCfg[k]
  return, cfg
end
