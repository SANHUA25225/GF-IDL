;+
; Verify that every recorded output exists, is non-empty and .dat has a header
;-
function sdSceneStateVerifyOutputs, state
  compile_opt idl2, hidden

  files = sdSceneStateOutputs(state)
  if N_ELEMENTS(files) eq 0 then return, 0B

  foreach f, files do begin
    if ~FILE_TEST(f) then return, 0B
    info = FILE_INFO(f)
    if ~ISA(info) then return, 0B
    if info.size le 0 then return, 0B
    if STRLEN(f) gt 4 then begin
      if STRMID(STRUPCASE(f), STRLEN(f) - 4, 4) eq '.DAT' then begin
        stem = STRMID(f, 0, STRLEN(f) - 4)
        hdr  = stem + '.hdr'
        if ~FILE_TEST(hdr) then hdr = stem + '.HDR'
        if ~FILE_TEST(hdr) then hdr = f + '.hdr'
        if ~FILE_TEST(hdr) then hdr = f + '.HDR'
        if ~FILE_TEST(hdr) then return, 0B
      endif
    endif
  endforeach
  return, 1B
end
