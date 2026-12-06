;+
; Return the trimmed text content of <tag>...</tag> inside an XML string
;-
function sdXMLTag, txt, tag
  compile_opt idl2, hidden

  openTag  = '<'  + tag + '>'
  closeTag = '</' + tag + '>'
  p = STRPOS(txt, openTag)
  if p lt 0 then return, ''
  q = STRPOS(txt, closeTag, p)
  if q lt 0 then return, ''
  return, STRTRIM(STRMID(txt, p + STRLEN(openTag), q - p - STRLEN(openTag)), 2)
end
