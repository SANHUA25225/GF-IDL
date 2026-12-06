;+
; Procedure for pan-sharpening
;
; :Arguments:
;   panfileIn: input  filename of pan
;   msfileIn : input  filename of ms
;   fileOut  : output filename of result
;-
pro sdPanSharpen, panfileIn, msfileIn, fileOut
  compile_opt idl2, hidden
  common sdblock, e, sdstruct, logfn, py, islinux

  ;if current OS have python3 and gdal(python package) environment
  ;then use python script to perform pan sharpen
  if py then begin
    sdLog, 'gdal pan sharpen [I]: ', [panfileIn, msfileIn]

    par1   = '"' + $
             FILEPATH('pysharpen.py', $
                      ROOT_DIR=FILE_DIRNAME(FILE_DIRNAME(ROUTINE_FILEPATH())), $
                      SUBDIRECTORY='external') + $
             '"'
    par2   = '"' + panfileIn + '"'
    par3   = '"' + msfileIn  + '"'
    par4   = '"' + fileOut   + '"'
    strCLI = STRJOIN([py, par1, par2, par3, par4], ' ')
    if islinux then SPAWN, strCLI, msg, err else SPAWN, strCLI, msg, err, /HIDE

    if msg eq '-1' or err eq '-1' then begin
      ;if throw error, then use IDL fusion intead
      sdLog, 'gdal pan sharpen [O]: failed'
      goto, enviSharpen
    endif else begin
      sdLog, 'gdal pan sharpen [O]: ', fileOut
    endelse
  endif else begin
    enviSharpen: begin
                 sdLog, 'pan sharpen [I]: ', [panfileIn, msfileIn]

                 ;custom Brovey fusion with plain file I/O.
                 ;ENVI Raster::GetData with ROWS/COLUMNS subset may hang
                 ;for large rasters on some systems, and ENVI_GS_SHARPEN_DOIT
                 ;and the GramSchmidt ENVITask hang as well, so neither is used.
                 ;the input rasters are ENVI BSQ files, read them sequentially
                 ;in a single pass (no huge temporary files, no POINT_LUN).
                 sdReadHeader, panfileIn, NS=nsPan, NL=nlPan
                 sdReadHeader, msfileIn , NS=nsMS , NL=nlMS , NB=nbMS
                 nsPan = LONG(nsPan) & nlPan = LONG(nlPan)
                 nsMS  = LONG(nsMS)  & nlMS  = LONG(nlMS) & nbMS = LONG(nbMS)
                 sdLog, 'fusing sizes pan ns,nl = ' + STRTRIM(nsPan, 2) + ',' + STRTRIM(nlPan, 2)
                 sdLog, 'fusing sizes ms ns,nl,nb = ' + STRTRIM(nsMS, 2) + ',' + STRTRIM(nlMS, 2) + ',' + STRTRIM(nbMS, 2)

                 ;read the multispectral image into memory as float
                 ;(bsq: band by band, ns fastest within a line)
                 GET_LUN, mlun
                 OPENR, mlun, msfileIn
                 msall = FLTARR(nsMS, nlMS, nbMS)
                 for k = 0L, nbMS-1L do begin
                   tmp = FLTARR(nsMS, nlMS)
                   READU, mlun, tmp
                   msall[*, *, k] = tmp
                 endfor
                 FREE_LUN, mlun

                 ;single-pass row-block Brovey fusion
                 GET_LUN, plung
                 OPENR, plung, panfileIn
                 GET_LUN, wlun
                 OPENW, wlun, fileOut

                 blk  = 1024L
                 fnl  = DOUBLE(nlPan)/DOUBLE(nlMS)
                 for r0 = 0L, nlPan-1L, blk do begin
                   r1   = (r0 + blk - 1L) < (nlPan - 1L)
                   nr   = r1 - r0 + 1L
                   msr0 = LONG(r0/fnl)
                   msr1 = LONG(CEIL((r1+1)/fnl)) - 1L
                   msr1 = msr1 < (nlMS-1L)
                   if msr1 lt msr0 then msr1 = msr0
                   nms  = msr1 - msr0 + 1L
                   msblk = msall[*, msr0:msr1, *]

                   upall = FLTARR(nsPan, nbMS, nr)
                   for k = 0L, nbMS-1L do begin
                     upall[*, k, *] = CONGRID(REFORM(msblk[*, *, k], nsMS, nms), $
                                              nsPan, nr, /INTERP)
                   endfor
                   sumb = REFORM(TOTAL(upall, 2), nsPan, nr)

                   panblk = FLTARR(nsPan, nr)
                   READU, plung, panblk
                   for k = 0L, nbMS-1L do begin
                     upall[*, k, *] = upall[*, k, *]*panblk/(sumb > 1.0e-6)
                   endfor
                   WRITEU, wlun, upall
                 endfor
                 FREE_LUN, plung
                 FREE_LUN, wlun
                 msall = 0

                 ;inherit georeference lines from the pan header
                 mapinfo = ''
                 csys    = ''
                 phdr = panfileIn + '.hdr'
                 if FILE_TEST(phdr) then begin
                   GET_LUN, hlun
                   OPENR, hlun, phdr
                   hline = ''
                   while ~EOF(hlun) do begin
                     READF, hlun, hline
                     hl = STRTRIM(hline, 2)
                     if STREGEX(hl, '^map info', /FOLD_CASE) eq 0 then mapinfo = hl
                     if STREGEX(hl, '^coordinate system string', /FOLD_CASE) eq 0 then csys = hl
                   endwhile
                   FREE_LUN, hlun
                 endif

                 ;ENVI header for the fused BIL float raster
                 hdr = ['ENVI', $
                        'samples = '        + STRTRIM(nsPan, 2), $
                        'lines   = '        + STRTRIM(nlPan, 2), $
                        'bands   = '        + STRTRIM(nbMS, 2), $
                        'header offset = 0', $
                        'file type = ENVI Standard', $
                        'data type = 4', $
                        'interleave = bil', $
                        'byte order = 0']
                 if mapinfo ne '' then hdr = [hdr, mapinfo]
                 if csys    ne '' then hdr = [hdr, csys]
                 sdWriteHeader, fileOut+'.hdr', hdr

                 sdLog, 'pan sharpen [O]: ', fileOut
                 end
  endelse
end
