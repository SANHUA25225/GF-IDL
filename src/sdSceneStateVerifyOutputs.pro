;+
; Verify that every recorded output exists, is non-empty, .dat has a header,
; and the .dat size matches its ENVI header geometry and data type.
;
; The size check catches truncated or partially written rasters so that a
; failed stage can never be reported as DONE.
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
    if STRLEN(f) le 4 then continue
    if STRMID(STRUPCASE(f), STRLEN(f) - 4, 4) ne '.DAT' then continue

    stem = STRMID(f, 0, STRLEN(f) - 4)
    hdr  = stem + '.hdr'
    if ~FILE_TEST(hdr) then hdr = stem + '.HDR'
    if ~FILE_TEST(hdr) then hdr = f + '.hdr'
    if ~FILE_TEST(hdr) then hdr = f + '.HDR'
    if ~FILE_TEST(hdr) then return, 0B

    ns = 0L & nl = 0L & nb = 0L & dt = 0L & off = 0L
    err = 0
    CATCH, err
    if err ne 0 then begin
      CATCH, /CANCEL
      return, 0B
    endif
    OPENR, hl, hdr, /GET_LUN
    ln = ''
    while EOF(hl) eq 0 do begin
      READF, hl, ln
      u = STRLOWCASE(STRTRIM(ln, 2))
      if STRPOS(u, 'samples') eq 0 then begin
        v = STREGEX(u, '[0-9]+', /EXTRACT)
        if N_ELEMENTS(v) ge 1 then ns = LONG(v[0])
      endif
      if STRPOS(u, 'lines') eq 0 then begin
        v = STREGEX(u, '[0-9]+', /EXTRACT)
        if N_ELEMENTS(v) ge 1 then nl = LONG(v[0])
      endif
      if STRPOS(u, 'bands') eq 0 then begin
        v = STREGEX(u, '[0-9]+', /EXTRACT)
        if N_ELEMENTS(v) ge 1 then nb = LONG(v[0])
      endif
      if STRPOS(u, 'data type') eq 0 then begin
        v = STREGEX(u, '[0-9]+', /EXTRACT)
        if N_ELEMENTS(v) ge 1 then dt = LONG(v[0])
      endif
      if STRPOS(u, 'header offset') eq 0 then begin
        v = STREGEX(u, '[0-9]+', /EXTRACT)
        if N_ELEMENTS(v) ge 1 then off = LONG(v[0])
      endif
    endwhile
    FREE_LUN, hl
    CATCH, /CANCEL

    if ns gt 0 and nl gt 0 and nb gt 0 and dt gt 0 then begin
      CASE dt OF
        1  : bps = 1L
        2  : bps = 2L
        3  : bps = 4L
        4  : bps = 4L
        5  : bps = 8L
        6  : bps = 8L
        9  : bps = 16L
        12 : bps = 2L
        13 : bps = 4L
        14 : bps = 8L
        15 : bps = 8L
        ELSE : bps = 0L
      ENDCASE
      if bps gt 0 then begin
        expected = LONG64(off) + LONG64(ns) * LONG64(nl) * LONG64(nb) * LONG64(bps)
        if LONG64(info.size) lt expected then return, 0B
      endif
    endif
  endforeach
  return, 1B
end
