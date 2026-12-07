;+
; Create a new per-scene state HASH (Snowy-dove 3.0)
;-
function sdSceneStateNew, sceneId, inputSource, satellite, sensor, acquisitionDate
  compile_opt idl2, hidden

  return, HASH('state_version'         , 1L               , $
               'scene_id'            , sceneId          , $
               'input_source'        , inputSource      , $
               'satellite'           , satellite        , $
               'sensor'              , sensor           , $
               'acquisition_date'    , acquisitionDate  , $
               'overall_status'      , 'PENDING'        , $
               'calibration_status'  , 'PENDING'        , $
               'ortho_status'        , 'PENDING'        , $
               'fusion_status'       , 'PENDING'        , $
               'quac_status'         , 'PENDING'        , $
               'ndvi_status'         , 'PENDING'        , $
               'export_status'       , 'PENDING'        , $
               'last_completed_stage', ''               , $
               'calibration_source'  , ''               , $
               'calibration_verified', 0B               , $
               'calibration_formula' , ''               , $
               'calibration_note'    , ''               , $
               'band_source'         , ''               , $
               'band_meta_verified'  , 0B               , $
               'fusion_algorithm'    , ''               , $
               'brovey_approved'     , 0B               , $
               'brovey_approved_time', ''               , $
               'brovey_scene'        , ''               , $
               'brovey_algorithm'    , ''               , $
               'brovey_reason'       , ''               , $
               'decision_reason'     , ''               , $
               'attempts'            , 0L               , $
               'errors'              , ''               , $
               'outputs'             , ''               , $
               'updated_time'        , sdTimeStr())
end
