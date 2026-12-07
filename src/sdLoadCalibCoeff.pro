;+
; Resolve GF-2 calibration coefficients from the scene XML (AbsCeof)
;
; 3.0 policy: never fall back to a previous year's coefficient table.
;
; IMPORTANT:
;   ok=1 only means that the XML coefficients were parsed and validated as
;   positive finite numbers.  It does NOT mean that the calibration formula,
;   physical unit or zero offset have been authoritatively verified for GF-2
;   L1A products.  Those points remain UNVERIFIED (verified=0B) and must be
;   confirmed by the user / data provider before quantitative use.
;
; :Arguments:
;   inspect : HASH returned by sdSceneInspect
;
; :Returns:
;   HASH: ok, status, source, gain (5: PAN + 4 MSS), offset, formula,
;         verified, note, message
;-
function sdLoadCalibCoeff, inspect
  compile_opt idl2, hidden

  fail = HASH('ok', 0B, 'status', 'CALIBRATION_METADATA_UNVERIFIED', $
              'source', '', 'gain', !NULL, 'offset', !NULL, $
              'formula', '', 'verified', 0B, $
              'note', 'calibration metadata was not parsed', $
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

  return, HASH('ok', 1B, 'status', 'SUCCESS', $
               'source', 'XML_ABSCOEF_UNVERIFIED', $
               'gain', gain, 'offset', DBLARR(5), $
               'formula', 'L = DN * AbsCeof (offset = 0)', $
               'verified', 0B, $
               'note', 'XML AbsCeof parsed successfully, but the formula, physical unit and zero offset are NOT authoritatively verified for GF-2 L1A 2025 products.', $
               'message', 'XML coefficients parsed; formula/unit/offset remain unverified')
end
