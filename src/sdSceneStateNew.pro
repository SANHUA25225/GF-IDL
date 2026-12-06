;+
; Create a new per-scene state HASH (Snowy-dove 3.0)
;-
function sdSceneStateNew, sceneId, inputSource, satellite, sensor, acquisitionDate
  compile_opt idl2, hidden

  return, HASH('scene_id'            , sceneId          , $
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
               'decision_reason'     , ''               , $
               'attempts'            , 0L               , $
               'errors'              , ''               , $
               'outputs'             , ''               , $
               'updated_time'        , sdTimeStr())
end
