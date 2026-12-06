;+
; Resolve GF-2 calibration coefficients from the scene XML (AbsCeof)
;
; 3.0 policy: never fall back to a previous year's coefficient table.
;
; :Arguments:
;   inspect : HASH returned by sdSceneInspect
;
; :Returns:
;   HASH: ok, status, source, gain (5: PAN + 4 MSS), offset, message
;-
function sdLoadCalibCoeff, inspect
  compile_opt idl2, hidden

  fail = HASH('ok', 0B, 'status', 'CALIBRATION_METADATA_UNVERIFIED', $
              'source', '', 'gain', !NULL, 'offset', !NULL, $
              'message', 'inspect hash is invalid')
  if ~ISA(inspect, 'HASH') then return, fail

  pan = inspect['pan_abscoef']
  ms  = inspect['mss_abscoef']

  if N_ELEMENTS(pan) ne 1 then begin
    fail['status']  = 'CALIBRATION_COEFFICIENT_MISSING'
    fail['message'] = 'PAN AbsCeof is missing in the PAN XML'
    return, fail
  endif
  if N_ELEMENTS(ms) ne 4 then begin
    fail['status']  = 'CALIBRATION_COEFFICIENT_MISSING'
    fail['message'] = 'MSS AbsCeof is missing or does not contain 4 bands'
    return, fail
  endif

  gain = [DOUBLE(pan[0]), DOUBLE(ms[0]), DOUBLE(ms[1]), DOUBLE(ms[2]), DOUBLE(ms[3])]
  for i = 0, 4 do begin
    if ~FINITE(gain[i]) or gain[i] le 0 then begin
      fail['status']  = 'CALIBRATION_COEFFICIENT_MISSING'
      fail['message'] = 'invalid AbsCeof value at index ' + STRTRIM(i, 2)
      return, fail
    endif
  endfor

  return, HASH('ok', 1B, 'status', 'SUCCESS', 'source', 'XML_ABSCOEF', $
               'gain', gain, 'offset', DBLARR(5), $
               'message', 'radiance = DN * AbsCeof (offset 0), GF-2 L1A product spec')
end
