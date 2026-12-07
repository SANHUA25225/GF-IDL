;+
; Write state.json without ever destroying the previous good state first.
;
; Sequence:
;   1. write  state.json.tmp  and verify it is non-empty
;   2. keep the previous  state.json  as  state.json.bak
;   3. move   state.json.tmp -> state.json  and verify the result
;
; If any step fails, the previous state is restored from .bak when possible.
; sdSceneStateRead falls back to .bak, so an interrupted write is recoverable.
;-
pro sdSceneStateWrite, fn, state
  compile_opt idl2, hidden

  if ~ISA(state, 'HASH') then return
  state['updated_time'] = sdTimeStr()

  json = JSON_SERIALIZE(state)
  tmp  = fn + '.tmp'
  bak  = fn + '.bak'

  err = 0
  CATCH, err
  if err ne 0 then begin
    CATCH, /CANCEL
    ;the original file is only replaced after a verified temp write, so a
    ;failure here means fn is still intact.  If it is somehow missing,
    ;restore the backup.
    if ~FILE_TEST(fn) and FILE_TEST(bak) then begin
      e2 = 0
      CATCH, e2
      if e2 eq 0 then FILE_MOVE, bak, fn
      CATCH, /CANCEL
    endif
    return
  endif

  OPENW, lun, tmp, /GET_LUN
  PRINTF, lun, json
  FREE_LUN, lun

  ti = FILE_INFO(tmp)
  if ~ISA(ti) or ti.size le 0 then begin
    CATCH, /CANCEL
    return
  endif

  ;keep the previous state as a recoverable backup
  if FILE_TEST(bak) then FILE_DELETE, bak
  if FILE_TEST(fn) then FILE_MOVE, fn, bak

  FILE_MOVE, tmp, fn

  fi = FILE_INFO(fn)
  if ~ISA(fi) or fi.size le 0 then begin
    if FILE_TEST(fn) then FILE_DELETE, fn
    if FILE_TEST(bak) then FILE_MOVE, bak, fn
    CATCH, /CANCEL
    return
  endif

  CATCH, /CANCEL
end
