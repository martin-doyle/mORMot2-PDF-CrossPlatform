# mORMot PDF Cross-Platform — Implementation Roadmap

Open work in detail, finished work as one line each ("Done", at the end).
The details of finished work are in the git history, the technical knowledge
it produced in `.claude/skills/` — this file repeats neither.

**State on 2027-01-02.** The engine is cross-platform, writes PDF 1.7, and its
tagged output passes PAC 2024 with accepted hints only (W-1, W-2) and veraPDF
`ua1`; PDF/A-3U with PDF/UA-1 is verified (R-17). Fonts are embedded and subset
on all three platforms; tables carry `THead`/`TBody`/`TFoot` row groups.
`test_runner` is green with 2970 assertions on Windows with FPC 3.3.1
(2966 with Delphi 7, 2971 with Delphi 13, 2970 with FPC 3.2.2 Win32 and
Win64; Delphi 2010 is not measured on every change), 2998 on macOS and
2955 on Linux (fork `c54648c60`). **Delphi:** layer
1, the TCanvas bridge and the `TGDIPages` core build on Delphi 7 (R-19, R-20
steps 1–6) and on Delphi 2010, a Unicode Delphi (R-25); all six console demos
and the `--export` of the two GUI demos give the same PDF as FPC (but for a
language field in the subset `cmap` of `chinese_demo`, see
`docs/REFACTORING.md`). Delphi 13
(R-27) runs `test_runner` green on Win32 and Win64 and, with layer 1 and the
backends only (no VCL), on Linux64 and Android64 (those two last run before
the golden files). The tagged files of
macOS, Debian, FPC/Win64, Delphi 7 and Delphi 2010 all pass PAC 2024
and veraPDF (V); the new `zugferd_demo` (R-26, on `TGDIPages`, its text from
the invoice XML) also veraPDF `3u` and Mustang. **Next:** R-28, the
integration into the mORMot2 trunk (Phases 0 to 5 done), under a feature freeze. Alongside it only
what stays out of `src/`: R-24 (CI) and the open checks in V. The rest of
R-26, R-20 steps 7–8, R-22, the Windows subset size, thinner table
borders, the undrawn underline and strike-out, the richer structure of
R-29 and the accessibility references of R-30 wait until R-28 is done.

---

## To Announce — the Next Forum Post

Changes a user of the library notices: API, behaviour, fixed output. Collected
here until the post is written, then the list is emptied. It is the only such
list: the CHANGELOG entry of the next release is written from it. Emptied for
v0.10.0 (2026-09-30).

- **Fixed:** `TPdfCanvas.SetFillAlpha` and `SetStrokeAlpha` wrote the
  PDF 1.4 entries `/ca` and `/CA` under a `%PDF-1.3` header; they raise
  `FileFormat` to `pdf14` now
- **Fixed:** `TPdfCanvas.SetTextRise` took a `word`: the negative rise of
  a subscript was written as `65533 Ts`, the text drawn far above the page.
  It takes a `single` now, as the other text-state setters do
- **Fixed:** `PdfA :=` on an encrypted document raised after it had set
  the level and freed the document: a caller that caught the exception
  saved an access violation. It raises now before anything changes
- **Fixed:** `DefaultLanguage` changed after the first tagged page was
  dropped without a word: the first page had written `/Lang`. The
  setter replaces it now; the catalog is written at the end
- **Fixed:** the AES-128 IVs came from `RandomBytes`, mORMot's predictable
  L'Ecuyer generator; they come from `Random128` now, as the AES-256
  handler's do
- **Fixed:** a stream of 2,147,483,616 to 2,147,483,647 bytes, grown past
  2 GiB by AES's IV and padding, wrote a negative `/Length` and raised an
  access violation; it raises `EPdfInvalidOperation` now, as an offset past
  2 GiB does
- **Fixed:** a freed RC4 or AES-128 handler left its file key, and RC4
  the key schedule of its last object, on the heap; both are erased now,
  as the AES-256 handler erases its key
- **Fixed:** `TGDIPages.DrawHeading` took a title of spaces only: a blank
  bookmark without an H element, and before `NewPage` a heading on page
  -1 that the export read past its pages; it raises `EPdfReport` now, as
  for an empty title
- **Fixed:** in the preview's zoom field, Home and End jumped to the first
  or last page instead of moving the caret; the field keeps its keys now,
  and a page or zoom key the preview handles no longer scrolls the page
  view as well
- **Fixed:** the preview's Fit Page and Fit Width could set a zoom outside
  the 25% to 400% of its buttons and field, after which zooming in (a
  small page) or out did nothing; every zoom stays in that range now
- **Fixed:** the preview and `PrintReport` rounded a zoomed font to a whole
  point size - 10 pt at 75% drawn at 7 pt - so text did not scale with
  the positions and overflowed or fell short of its cells; the font is set
  by its pixel height now. The PDF export is unchanged
- **Fixed:** the `AlternateRowColor` stripes of a `TGDIPages` table went
  out of phase at every page break: the repeated header counted as a body
  row, so the first row of the new page took the colour of the last row
  before it
- **Fixed:** a `TGDIPages` drawing call after `EndDoc` raised only with
  room left on the page: at its bottom the automatic page break reopened
  the report and recorded a stray page. `NewPage` raises after `EndDoc`
  now, called or automatic
- **Fixed:** the `/Encrypt` dictionary of RC4-40 (`/V 1`) has no `/Length`, which ISO 32000-1 Table 20 allows only for `/V 2` or 3; its 40 bits are the default
- **Fixed:** the default `/CreationDate` and `/ModDate` (and the XMP dates) are UTC, as the `Z` they are written with says; they were the local time. `Info.CreationDate`, `Info.ModDate` and the dates of `CreateFileAttachmentFrom` are documented as UTC, and the report's attachments use `NowUtc`
- **Fixed:** `TPdfCanvas.SetHorizontalScaling` outside 10..300 is no longer measured at the value `TPdfPage` clamps it to, and a following call is no longer skipped as equal to that value
- **Fixed:** a tagged `Figure`'s `/BBox` is widened by the line width `GRestore` brings back, not by one set between `GSave` and `GRestore` (layer 1)
- **Fixed:** a destination's negative `Left` or `Top` (`TPdfDestination`, `dtXYZ`, `dtFitH`/`dtFitBH`, `dtFitV`/`dtFitBV`) is written as `null`, so the viewer keeps its current coordinate (ISO 32000-1 12.3.2.2); it was written as `-1`
- **Fixed:** `UseOutlines := true` after the constructor left the
  document without an outline root: `CreateOutline` raised and a save
  would have run into nil. The setter creates the root now, as
  `AUseOutlines` of the constructor does
- **Fixed:** `TPdfDocument.SaveToFile` turned every error into `false`
  and left the file it had begun: a struct element left open, a font
  PDF/A cannot embed or read gave an empty or truncated PDF and no
  message. It raises that `ESynException` now, as `SaveToStream` does,
  and deletes the file; `false` stays for a file that cannot be written
- **Fixed:** a second `SaveToStream` of one `TPdfDocument` skipped every
  object the first had written and kept their offsets in the
  cross-reference, a broken file without an error; `SaveToFile` to the
  same name emptied the first file and returned false. Both raise
  `EPdfInvalidOperation` now; `NewDoc` starts the next document
- **Fixed:** `Tagged := false` after the first `AddPage` was accepted:
  the file kept `/MarkInfo`, an empty `/StructTreeRoot` and the open
  `BDC` of the tagged pages without their `EMC`. It raises
  `ESynException` now, as `Tagged := true` does there
- **Fixed:** with AES encryption an empty string or stream - the
  empty `/Desc` of an attachment, an empty embedded file - was written
  as nothing, without the IV and the padding block ISO 32000-1 7.6.2
  asks for; it is encrypted as 32 bytes now, as RC4 leaves it empty
- **Fixed:** the WinAnsi `/Widths` and the advances of shaped glyphs were
  not always those of the embedded program, which PDF/A (6.2.11.5) and
  PDF/UA (7.21.5) require. On Windows they were GDI's, hinted at the size
  the engine asks for and with a synthesized bold: Verdana's i and l 272
  instead of 274, Calibri 230 instead of 229, every Gabriola bold width
  off. On Linux and macOS FreeType took the advance of a component marked
  `USE_MY_METRICS` (Verdana's glyph 380: 633 instead of 630). Both read
  the `hmtx` table of the face now, and `/W` rounds its `hmtx` advances
  as `/Widths` does, where it truncated them (#109)
- **Fixed:** the report's measurement gave a character outside WinAnsi the
  width of the space, while it is drawn with the advance of its glyph (a
  combining mark 0, a CJK glyph 1000; in a base-14 font as `?`) - text
  wrapped where the drawn line did not need it, or ran past the margin.
  And a fixed space (byte 160)
  that `ShowText` writes as a space in a WinAnsi string now lists the space
  among the font's used codes, so `/Widths` holds its width
- **Fixed:** a format 4 `cmap` segment whose codes index the glyph array
  directly (its `idRangeOffset` pointing at `glyphIndexArray[code]`) was
  mapped by `idDelta` in the Unicode font: wrong glyphs and widths in the
  PDF, though the measurement read the `cmap` right
- **Fixed:** built with FPC 3.2.2 for Win32, an embedded TrueType subset
  lost its name in `/BaseFont` and `/FontName`: only the subset tag was
  left, or for a bold face the tag followed by `,Bold`
- **Fixed:** a fixed-pitch face gave every character the width of its space
  (`/Widths`, the report's measurement) or of its `.notdef` glyph (`/W`),
  and wrote no `/W` outside PDF/A, so a viewer drew every glyph at the
  space width - wrong for a face whose glyphs are not all as wide (a
  zero-width mark, a double-width glyph). Each glyph has its own `hmtx`
  advance now, and `/W` is written for every face
- **Fixed:** PDF/A-1 files with a version of 1.5 or more - every tagged
  PDF/A-1a (1.7), `vpEnforcePrintScaling` or `FileFormat` `pdf15` under
  PDF/A-1 - were written with a cross-reference stream and object streams,
  which PDF/A-1 forbids (veraPDF 6.1.4-3). They get an xref table now
- **Fixed:** `vpEnforcePrintScaling` set after `SaveToStreamDirectBegin`
  wrote a 1.3 or 1.4 header ended the file in a cross-reference stream,
  which needs PDF 1.5. The catalog's `/Version` gives the 1.6 it needs now,
  as for a late CFF face, and the cross-reference follows the header written
- **Fixed:** `FileFormat` set after PDF/A, `Tagged`, an encryption or optional
  content wrote a header below what the file uses - `TGDIPages.ExportPdf`
  did it for every untagged PDF/A export, with its default
  `ExportPdfFileFormat` `pdf13` (`%PDF-1.3` for a PDF/A-3). A value below
  what the document needs is raised to it now, `GeneratePdf15File := false`
  too
- **Fixed:** the integer coordinate methods of `TPdfCanvas` (`MoveToI`,
  `LineToI` and the like, protected) wrote `Nan` when a descendant called
  them before any metafile: the canvas starts with the identity of
  `MM_TEXT` now (synopse/mORMot2#712)
- **Fixed (EMF):** a world transform that mirrors (`SetWorldTransform` with a
  negative scale) was not applied: shapes and text stayed where they were.
  They are mirrored now, with a positive line width; glyphs are not
  mirrored, a text under both factors negative is turned by 180 degrees.
  A world scale or move together with a viewport origin or extent placed
  everything wrong: the world transform was applied after the viewport
- **Fixed (EMF):** text under a world rotation other than 90, 180 or 270
  degrees was turned the wrong way: at 30 degrees it was drawn at 150
- **Fixed (EMF):** a world rotation or shear (`SetWorldTransform`) kept the
  scale and the move of the transform before it: text and shapes drawn
  under it were scaled and moved by that. Shapes are still drawn unturned
- **Fixed (EMF):** a bitmap at the right or bottom edge of a metafile lost
  its last two pixels, clipped to the bounds of the metafile less two; with
  `tcClipExplicit` a text under a map mode other than `MM_TEXT` was clipped
  to bounds in the wrong place and size
- **Fixed (EMF):** a rectangle, ellipse or rounded rectangle under a world
  scale (`SetWorldTransform`) was off by a fraction of a pixel, too small
  below a scale of 1 and too large above it: GDI paints one device pixel
  beyond the right and bottom edges, the renderer added one logical unit
- **Fixed (EMF):** a masked image (`SRCAND`, then `SRCPAINT` or
  `SRCINVERT`), and an icon with a mask, was drawn white or on black. When
  the two operations follow each other directly, at the same place, size and
  clip, it is now drawn as on a white page; over a coloured background it
  keeps a white box. With FPC a single `SRCAND`, `SRCPAINT` or `SRCINVERT`
  was computed on black instead of white
- **Fixed (EMF):** a bitmap drawn with `MaskBlt` was missing. The VCL draws
  a transparent `TBitmap` this way at its own size (`Canvas.Draw`). The
  pixels the mask leaves out are transparent, over a coloured background
  too. A mirrored `MaskBlt` (a negative width or height) is still not drawn
- **Fixed (EMF):** a part of a bitmap drawn with `BitBlt`, `StretchBlt`,
  `TransparentBlt` or `AlphaBlend` was shifted by a row or two of the bitmap,
  and taken from the wrong place when the source had a scaled map mode
- **Fixed (EMF):** text in a stock font (`SelectObject` of
  `GetStockObject(SYSTEM_FONT)` and the like) after a font of the metafile
  was drawn in the size, face and position of that font, and text before
  any font selection had size 0
- **Fixed (EMF):** `IntersectClipRect` clipped nothing, and text after a
  `SelectClipRgn` was clipped away. `IntersectClipRect` now clips all
  output to the current clip within its rectangle, as GDI does: shapes,
  text and bitmaps. The clip rectangles of `IntersectClipRect` and of
  `ExtTextOut` with `ETO_CLIPPED` were one logical unit too narrow, and the
  region of `SelectClipRgn`, in device pixels, was mapped as logical units:
  wrong in place and size under any map mode but `MM_TEXT`
- **Fixed (EMF):** text between `BeginPath` and `EndPath` was drawn at
  once, in the text colour, whatever became of the path. GDI adds it to
  the path: it is now painted with it, filled in the brush colour
  (`FillPath`), outlined with the pen (`StrokePath`) or both, and dropped
  with `AbortPath` or `SelectClipPath`. An underline, a strike-out and an
  opaque background are figures of the path, and clipped text
  (`ETO_CLIPPED`) adds nothing, as in GDI. The text stays text, painted
  after the other figures of the path
- **Fixed (EMF):** lines were lost or painted wrong. A `PolylineTo` outside
  a GDI path was never stroked. A line after a record of a null pen, such
  as a `Polyline` with `NULL_PEN`, lost its stroke, and without a `MoveTo`
  its start too; only a later shape painted it, with that shape's fill. `LineTo` and
  `ArcTo` of a null pen left their geometry open, so the next shape
  stroked them in the colour of before, and `Arc` of a null pen was
  stroked at once. A `LineTo` of a pen made the next shape write a lone
  `S`
- **Changed (tagged and encrypted):** `Tagged := true` raises
  `EPdfInvalidOperation` when the encryption does not allow content
  extraction for accessibility (`epContentExtraction`, `/P` bit 10), which
  PDF/UA-1 requires; `PDF_PERMISSION_NOCOPY` and
  `PDF_PERMISSION_NOCOPYNORPRINT` lack it. Such a file was written as
  PDF/UA, against veraPDF's rule 7.16-1.
  Use `PDF_PERMISSION_NOCOPY + [epContentExtraction]`: copying stays
  refused. `elRC4_40` (revision 2) has no bit 10 - the copy bit 5 covers
  extraction for accessibility there (ISO 32000-1 table 22) - so with it
  `Tagged` needs `epContentCopy`
- **New (encryption):** `elAES_256` - AES-256 with the security handler of
  ISO 32000-2 (revision 6), written as PDF 1.7 with the Adobe extension
  level 8, as current readers expect. `TPdfEncryption.New` returned nil for
  it, so the document was written unencrypted. Passwords are UTF-8, cut at
  127 bytes, without SASLprep normalization. Ported from synopse/mORMot2#690
  by koxo, without its PDF 2.0 output
- **Fixed (encryption):** a text string beyond WinAnsi (`/Title`, `/Author`
  and the other `TPdfInfo` entries) was written unreadable in an encrypted
  document - the bytes swapped after encrypting, the byte order mark in
  clear - and an `/Alt` text beyond WinAnsi was encrypted twice. A
  backspace in a string was written `\B` instead of `\b`, which also
  corrupted encrypted strings now and then. `TPdfWrite.AddUnicodeHex`
  never encrypts now; `AddUnicodeHexString` writes an object's text string
- **Fixed (malformed fonts):** the format 4 `cmap` of a face was read past
  its table - a directory of more records than the table holds, a subtable
  header or `segCountX2` arrays past its end, an `idRangeOffset` outside
  the glyph array - and a segment ending before its start made the code
  count negative (an `ERangeError`, or a write past the arrays). Such a
  `cmap` is not read now, such a glyph is 0 and such a segment holds no
  code (trunk #673, row 14)
- **Changed (`TPdfImage`):** `CreateJpeg` takes the colour space from the
  JPEG - a grayscale one is `DeviceGray` now, not `DeviceRGB` - and raises
  `EPdfInvalidValue` for a CMYK JPEG; `CreateJpegDirect` raises for data
  that is no JPEG or a CMYK one, where it returned an image without data
  or colour space
- **Fixed (fonts):** a combining mark (any glyph that advances by 0) was
  measured with the default width or in the fallback font; a face without
  an English PostScript name and a family name beyond ASCII got an empty
  `/BaseFont`; `AddTrueTypeFont` made the fallback font and the font name
  cache point at another face, and a font name the system lacks, resolved
  before it, drew another face; such a name also kept its face after a
  change of `FontFallBackName`, and when asked for fixed-width (Courier
  New) after a proportional call; a tagged or PDF/A WinAnsi font of more than
  100 characters wrote a `/ToUnicode` block over the CMap limit of 100
- **Fixed (`TPdfDocument`):** `CreateOutline` with a position before the
  first page raised and then freed the entry twice; setting `PdfA` or
  `UseOptionalContent`, which renews the document, kept the freed metadata
  stream, outline root and font files of the old one, and an encrypted
  document raised an access violation there; after `NewDoc` an RC4 document
  encrypted its `/Info` with the key of the old one, a
  `SaveToStreamDirectBegin` left open made the next save raise, and an
  artifact left open made the next `BeginArtifact` raise;
  `TPdfDictionaryWrapper.HasData` was inverted and
  `TPdfCatalog.NonFullScreenPageMode` always read `pmUseNone`
- **Fixed (EMF, Windows):** `EMR_RESTOREDC` kept the clip of
  `EMR_EXTSELECTCLIPRGN` (`SelectClipRgn`): what was drawn after the
  restore stayed clipped by the inner region, and a clip selected after
  `SaveDC` left its `q` open - the content stream of such a metafile had
  more `q` than `Q`, as had one that `SetMetaRgn` made part of the meta
  region. The restored state's clip and meta region apply now, and every
  clip is closed at the end. After a new clip the pen's colour, width and dash
  are set again: the `Q` before it had reset them in the PDF, so a line
  drawn with the same pen took those of before the old clip. A path
  between `BeginPath` and its painting is written at the painting record
  now, after the clip and the pen then selected, as GDI paints it: a clip
  changed meanwhile wrote its `q` or `Q` inside the path, the pen's `w`,
  `RG` and `d` came between the last segment and the painting operator,
  and a `RestoreDC` there stroked the path drawn so far, leaving the next
  segment without a start. Text or a bitmap drawn between `BeginPath` and
  `EndPath`, and an `Arc` there, stroked the path drawn so far; a
  rectangle, ellipse, pie, chord, polygon or polyline there was painted at
  once, and the painting record painted it again. `FillPath` fills by the
  polygon fill mode (`f*` for `ALTERNATE`), `StrokeAndFillPath` closes each
  figure as GDI does, and a polygon recorded with a null pen and brush stays
  in the path. The `Q` after a clipped text forgets the pen too, which its
  underline or strike-out set: a line of the pen of before kept its width
  and dash in the cache while the PDF had those of before the `q`. A path
  ended
  by `SelectClipPath` (whose clip is still not applied), aborted or never
  painted is dropped
- **Fixed (EMF, Windows):** a world transform that only scales, alike on
  both axes, drew the text of a metafile turned by 180 degrees
  (`TPdfDocumentGdi`, `RenderMetaFile`) - the trunk's fix of 2026-10-08,
  which the cross-platform copy lacked
- **Fixed (`TGDIPages`):** the row fonts of `TTableLayout` inherit as
  documented - an empty `FontName` the current font, a `FontSize` of 0 the
  current size, each alone - and the `FontStyle` field applies beside a
  name, and a body row is as high as its font. Before, a name with size 0
  drew at 0 pt and dropped the style, a size without a name was ignored,
  and a body row kept the height of the page font. Layouts that leave the font names and
  sizes empty, as every demo does, draw as before
- **Fixed (`TGDIPages`, tagged):** the legacy table API (`BeginTable` with
  column widths, `AddTableRow`) writes each row as a `TR`, its cells `TH` in
  `THead` or `TD` in `TBody`; it put the cells as `P` straight into the
  `Table`. Its `BeginTable` now saves the layout its `EndTable` restores -
  `EndTable` popped a layout the caller had saved
- **Fixed (`TGDIPages`):** `ExportPdfStream` closes a list left open, as
  `EndDoc` does; a tagged export without `EndDoc` failed with "struct
  element(s) left open"
- **Fixed (TCanvas bridge):** a line drawn with the default pen after text
  on a new page was 1 pt wide instead of the pen's 0.75 pt (1 px); lines
  after text now carry their stroke colour and width - the PDF of such a
  drawing gains those operators
- **Fixed (`TGDIPages`):** a table header row that does not fit on the page
  starts the table on the next page, as body and footer rows already did;
  a heading's outline destination uses the bottom margin of its own page,
  not the one current at export
- **New: `docs/MIGRATION.md`** for programs on the trunk's `mormot.ui.pdf`
  and `mormot.ui.report`, which go at the 2.5 merge: which unit each name
  is in now, the calls that change (`CreateOrGetBitmapImage`,
  `CreateGraphicImage`), the behaviour and output that differ, and the
  port of a `TGdiPages` report to this `TGDIPages`. Not for programs on
  v0.10.0 of this project, whose units had the same names: for them the
  `uses` change and the calls this list names (the entries on
  `mormot.ui.pdfcanvas`, `mormot.ui.report` and the images below)
- **New, opt-in (`TGDIPages`):** `TTableLayout.FooterRowHeader` makes the
  first cell of a footer row a row header (`TH` with `/Scope /Row`), so a
  screen reader announces "Gesamtbetrag: 226,00"; `ExportPdfPageMode`
  (e.g. `pmUseAttachments`, new in `TPdfPageMode`, PDF 1.6) decides how a
  viewer opens the file. Layer 1: the role `psrTHRow`. Both off by default,
  the output of existing code is unchanged; `zugferd_demo` uses both
- **Fixed (Windows, `mormot.lib.uniscribe`):** a font subset that kept
  eight tables or more had a wrong `head.checkSumAdjustment` - strict font
  checkers report it, viewers mostly ignore it; text with bidi override
  controls (LRO, RLO) could be shaped in the wrong visual order. Needs
  `pdf-font-layer` at `15fb2328a` or later
- **Fixed (Windows, `mormot.lib.uniscribe`):** `ReduceTtf` read a broken
  FontSub subset past its end - a directory longer than the subset, a table
  past it - and could write past its result when entries shared one table;
  such a subset is now embedded as FontSub gave it. The table directory of
  a subset of eight or nine tables had a wrong `rangeShift`
  (font checkers report it, viewers ignore it). Needs `pdf-font-layer` at
  `964874b88` or later
- **Fixed (EMF, Windows):** `PT_BEZIERTO` in `EMR_POLYDRAW`/`EMR_POLYDRAW16`
  took the points i+1..i+3 instead of i..i+2, so a metafile curve drawn
  with `PolyDraw` came out distorted (trunk d76f5d793, SynPDF #84);
  `EMR_ALPHABLEND` records are rendered again under FPC (trunk b2b130b58)
- **Fixed (EMF, Windows):** `EMR_ALPHABLEND` took its `BLENDFUNCTION` for a
  colour key - with the usual values every pure blue pixel became
  transparent; it is drawn opaque now (constant and per-pixel alpha are
  still not supported). `EMR_POLYPOLYLINE`(16) closed each polyline;
  `EMR_RESTOREDC` restored one state whatever depth it named, and more than
  32 saved states overran the stack; a world transform that scales and
  rotates drew 180-degree text upright (FPC) or raised (Delphi);
  `EMR_EXTTEXTOUTA` read its bytes as UTF-16 - they are taken in the code
  page of the font's charset now; `EMR_STRETCHDIBITS` under a flipped
  transform wrote into the record; a printer resolution of 0 divided by 0
  in `MM_ISOTROPIC`, and `CurrentPrinterRes` and `CurrentPrinterPaperSize`
  passed `GetProfileString` a size in bytes, twice the buffer on Unicode
  compilers
- **Fixed (EMF, Windows):** the shapes of a metafile were too small - GDI
  records the right and bottom of `Rectangle`, `Ellipse` and `RoundRect` one
  device pixel inside, which was not added back, and a `Rectangle` and an
  `Ellipse` lost one more unit; a `FillRect` lost one unit too. The corners of a `RoundRect` ignored the
  window/viewport mapping. With `ForceJPEGCompression`, a bitmap with a
  colour key (`EMR_TRANSPARENTBLT`, or `TransparentMode = tmFixed`) became
  a JPEG and lost its transparency; it stays lossless now (trunk #686). With
  FPC 3.2.2 on Win64, every brush and extended pen of a metafile was drawn
  black: the `windows` unit declares their records in another layout
- **Builds on Windows aarch64 (FPC):** the fork's copy of
  `mormot.lib.uniscribe` is gone - the `mormot2` package ships the unit and
  hid the copy; `mormot.ui.core` and `mormot.ui.gdiplus` are the trunk
  units again (R-28, refactoring Phase 0 step 5)
- **`mormot_demo` with sample data of its own:** a fresh clone printed one
  page with "No orders available" - the database is not versioned, and
  `TDemoServer` declared a constructor `TRestClientDB` never calls, so not even
  the tables were created. The server now overrides the virtual constructor
  and fills an empty database with 10 invented customers and 200 orders of
  Q1/2026, computed, not random; a downloaded `Project10.db` is kept as it is
- **`zugferd_demo` with new invoice data:** the KoSIT test case (Apache-2.0,
  which does not fit the GPL option of mORMot's licence) is replaced by the
  sample `Gesamtbeispiel` of XRechnung for Delphi, contributed by Landrix
  under this project's licence, with real umlauts. The demo now reads every
  VAT rate, the billing period, the due date and every bank account of the
  invoice, shows amounts with every decimal of the XML and refuses a file
  that is not UTF-8
- **Needs the mORMot2 trunk:** the trunk commits ported to `mormot.ui.pdf`
  use functions the release 2.4-stable lacks (`TTemp512`, `UINT_999`,
  `bswap16array`, `StrIEqual`, `SameTextS`, `SameExt`). v0.10.0 is the last
  version that builds with 2.4-stable
- **Fixed (Linux/macOS, HarfBuzz < 10.0):** hb-subset returns an empty font
  instead of failing for a face without glyphs; the engine now takes that as
  a failure and embeds the whole face, as with HarfBuzz 10.0 and later
  (issue #4, Ubuntu 24.04). The README now says which distributions ship a
  HarfBuzz older than 2.9 and do not subset at all: Debian 11, Ubuntu 22.04,
  RHEL 8/9
- **`mormot.pdf.fpimage` is gone (R-28, refactoring Phase 5):** the FPImage
  adapter (`IPdfBitmapAdapter`, `TPdfFPImageAdapter`, `CreatePdfBitmapAdapter`,
  `TPdfPixelFormat`; POSIX, FPC only) had no caller - the engine never used
  it. A program with the LCL loads the picture into a `TBitmap` (`TPicture`
  reads PNG and JPEG) and passes it to `CreateOrGetBitmapImage` of
  `mormot.pdf.canvas`. Without the LCL: load it with FPImage, pack
  `Colors[x, y]` (16 bits per channel) into 8-bit RGB rows, as the
  adapter's `GetRawRGB` did, and hand them to `Doc.CreateOrGetImage` as a
  `TPdfImagePixels` (`ipfRgb24`, stride, no re-encoding); a JPEG file goes
  in unchanged through `TPdfImage.CreateJpegDirect`, then `RegisterImage`
  and `DrawImage`. Alpha is dropped either way, as before
- **`src/core` is gone (R-28, refactoring Phase 5):** `mormot.ui.core` and
  `mormot.ui.gdiplus`, which `mormot.pdf.canvas` needs on Windows, come
  from mORMot2's `src/ui` now - the copies here differed only by the path
  of the defines include. A project of your own puts mORMot2's `src/ui` on
  its search path instead of this repository's `src/core`; the projects of
  this repository do (`$PkgDir(mormot2)/../../src/ui` in the `.lpi`). The
  PDF output is unchanged
- **`mormot.pdf.types` is gone (R-28, refactoring Phase 5):** its PDF
  types - `TPdfFileFormat`, `TPdfStructRole`, `PDF_FONT_STD_*`,
  `PDF_FONT_TTF_*`, `GetPdfFonts` - are declared in `mormot.pdf`, which
  re-exported them already: drop `mormot.pdf.types` from the `uses`. Gone
  with it: the former names of the font types (`TPdfTextMetrics`,
  `TPdfLogFont`, `IPdfPlatformFont`... - use `TFontMetrics`, `TFontRequest`,
  `IFontProvider`... of `mormot.lib.core`) and the unused
  `TPdfFontEnumCallback`. The PDF output is unchanged
- **Font interfaces renamed (R-28, refactoring Phase 1):** the platform
  interfaces and their records moved from `mormot.pdf.types` to
  `mormot.lib.core` of mORMot2 and lost the `Pdf` prefix -
  `IFontProvider`, `IFontEnumerator`, `IFontDC`, `TFontRequest`,
  `TFontMetrics`... The former names have no alias (`mormot.pdf.types`
  kept them for a while and is gone, see above). Removed as well, so code that
  registers or calls a backend of its own no longer compiles:
  `PdfPlatformFont`, `PdfSystemFonts`, `PdfPlatformDCProvider`,
  `PdfTextShaper`, `PdfFontSubsetter`, `RegisterPdfPlatform`,
  `PdfPlatformRegistered` (now `FontProvider`, `FontEnumerator`, `FontDC`,
  `FontShaper`, `FontSubsetter`, `RegisterFontPlatform`,
  `FontPlatformRegistered`), and `IPdfTextShaper` and `IPdfFontSubsetter`,
  whose signatures changed (`IFontShaper.Shape` returns a boolean and the
  shaped parts through `out Runs: TFontShapedRuns`, `IFontSubsetter.Subset`
  takes the font handle). The PDF output is unchanged
- **POSIX backends moved to mORMot2 (R-28, refactoring Phase 1):**
  `mormot.pdf.freetype`, `mormot.pdf.harfbuzz` and `mormot.pdf.hbsubset` are
  gone; `mormot.lib.freetype` and `mormot.lib.harfbuzz` of mORMot2 replace
  them (`src/lib`, during the refactoring the `pdf-font-layer` branch of
  `landrix/mORMot2`). A program that names one of the old units uses the new
  one instead (`ExtractSfntFromTtc`, `LoadFreeType`, `HbSubsetFlags` keep
  their names); the `src/platform/unix` search path is no longer needed.
  The PDF output is unchanged
- **Windows backend moved to mORMot2 (R-28, refactoring Phase 1):**
  `mormot.pdf.gdi` is gone; its GDI services are in `mormot.lib.uniscribe`
  of mORMot2, beside the Uniscribe and FontSub bindings (`TGdiFontProvider`,
  `TGdiFontEnumerator`, `TGdiFontDC`). The `src/platform/windows` search path
  is no longer needed, and `src/platform` is gone. The PDF output is
  unchanged
- **Fixed (Windows, `UseUniscribe`):** a run mixing a script the font lacks
  with one it shapes, e.g. Devanagari then Arabic in Tahoma, drew the shaped
  part in the fallback font with the glyph numbers of the main font - wrong
  characters on the page, and in the fallback font's subset and widths. The
  shaped part is now drawn in the font it was shaped with
- **Fixed (shaped text, all platforms):** two shaped glyphs without a
  character of their own whose numbers differ by a multiple of 4096 (fonts
  with more glyphs than that), or such a glyph and a character of the
  Private Use Area, overwrote each other: one of them lost its width, its
  `/ToUnicode` entry and its place in the font subset. On Linux/macOS the
  subset no longer gets their stand-in code points either, which may change
  the embedded subset of such documents
- **Shaping contract completed (R-28, `mormot.lib.core`):** a
  `TFontShapedRun` carries `YOffsets` (vertical glyph offsets, positive
  upwards) and `Outcome` (`fsoUnknown`, `fsoDone`, `fsoNotNeeded`,
  `fsoFailed`) beside
  `Kind`; `mormot.lib.harfbuzz` fills both. A shaper of your own sets them;
  the PDF output is unchanged - the engine does not draw vertical offsets yet.
  The zero values are the safe ones: `TFontShapeKind` starts with `fskPlain`,
  `TFontShapeOutcome` with `fsoUnknown`, which the engine draws unshaped - a
  shaper of your own sets both fields on every run
- **Windows shaping and subsetting through the font interfaces (R-28,
  refactoring Phase 1):** `mormot.lib.uniscribe` registers a Uniscribe
  `FontShaper` and a FontSub `FontSubsetter`, and the engine shapes and
  subsets through them on every platform - one code path instead of two.
  The PDF output is unchanged, but for these cases:
  - **Fixed:** a face of a `.ttc` collection other than face 0 is subset
    from the right face - the index used to come from a list of family
    names, wrong on Windows 11 for 14 of 30 collections (e.g. `MS UI
    Gothic`, `Yu Gothic UI`, `Microsoft YaHei UI`)
  - **Fixed:** Uniscribe no longer drops real text that shared its last item
    with the terminating `#0`, and frees its glyph cache after each call
  - `ShowText(..., NextLine = true)` with shaped text on Linux/macOS writes
    the line feed (`T*`) before the font switch instead of after it - the
    same page
  - code that reads `FontShaper = nil` or `FontSubsetter = nil` as "on
    Windows" no longer can; `NO_USE_UNISCRIBE`, set for the whole project,
    still turns both off
- **Fixed: the whole face of a `.ttc` collection on Windows (R-28):** with
  `EmbeddedWholeTtf`, for PDF/A-1 and without a subsetter, a font from a
  `.ttc` (`MS Gothic`, `Microsoft YaHei`, `Cambria`...) embedded the whole
  collection - megabytes, and no valid font program for a PDF reader or
  validator. Now only its face is embedded, as on Linux/macOS; a face that
  cannot be found in its collection fails the save (see below). A font backend of your
  own implements the new `IFontFace.GetFaceFile`; `IFontProvider` and
  `IFontSubsetter` have new GUIDs
- **One font path on every platform (R-28, refactoring Phase 1, step W3):**
  `TPdfDocument` and `TPdfFontTrueType` create, measure and read fonts
  through the `mormot.lib.core` interfaces on Windows too - but for the
  `TLogFontW` constructor, which still creates its font from the whole
  LOGFONT; the PDF output is
  unchanged. For code of your own: `IFontProvider` has a new
  `GetGlyphAdvance` (glyph advance by glyph index); `TPdfFontTrueType` keeps
  its request and metrics as `TFontRequest`, `TFontMetrics` and
  `TFontOutlineMetrics` on Windows as well; the `TLogFontW` overloads stay
  and behave as before. On
  Linux/macOS, `TPdfCanvas.ShowGlyph` now gives a glyph no character maps
  to its width in `/W`, as Windows did
- **No device context in the font layer (R-28, refactoring Phase 1b):**
  `IFontProvider.CreateFace` returns an `IFontFace`, reference counted,
  which reads metrics, widths, glyph advances, tables and the face file
  itself - no selection into a DC. Gone without an alias: `IFontDC`,
  `TFontDC`, the `FontDC` global, `IFontProvider.CreateFont`, `DeleteFont`,
  `SelectFont` and `FontDataError` (now the constant `FONT_DATA_ERROR`), the
  DC parameter of `RegisterFontPlatform` and `EnumTrueTypeFonts`, and
  `TPdfPlatformDC`/`IPdfPlatformDC` of `mormot.pdf.types`. `IFontProvider`
  and `IFontEnumerator` have new GUIDs; a shaper or subsetter of your own
  gets `IFontFace.Handle` as before the handle. On Windows
  `mormot.lib.uniscribe` adds `GdiCreateFace(TLogFontW)` and
  `GdiScreenLogPixels`. The PDF output is unchanged
- **Fixed: a font asked to be embedded is never left out silently:** when
  embedding is on (`EmbeddedTtf`, `Tagged`, PDF/A) and neither a subset nor
  the whole face of a font can be read, saving raises `EPdfInvalidOperation`
  naming the font, its style and the cause. With plain `EmbeddedTtf` the
  message names the way out: put the font in `EmbeddedTtfIgnore` to write
  it without embedding (PDF/A and `Tagged` ignore that list, there is none
  there). Before, the font was written without a font file - a
  PDF/A or PDF/UA file that fails validation, without a word. And `Tagged`
  embeds every font now even when `EmbeddedTtf` is switched off or the font
  is put in `EmbeddedTtfIgnore` afterwards, as PDF/A always did
- **Fixed (Win32): malformed `.ttc` collections:** `ExtractSfntFromTtc`
  (`mormot.lib.core`) checked offsets and lengths with sums that could wrap
  around on 32-bit, reading outside the collection; and it patched the
  checksum of a `head` table shorter than 12 bytes past its end. Only
  system fonts are read, so the risk was low
- **Demos: the print date of `SOURCE_DATE_EPOCH`:** `report_demo` and
  `mormot_demo` print the day of `SOURCE_DATE_EPOCH` (UTC, ISO 8601) when it
  is set, as reproducible builds do, and today's date otherwise.
  `pdfcheck run` sets it, so unchanged demo PDFs of two days compare equal,
  and `pdfcheck compare` (as the golden-file tests) names up to ten changed,
  added or removed objects, paired by number and also inside object streams,
  and counts the rest - instead of only the first differing byte
- **New (`TGDIPages`, R-29):** `BeginFrame(X, Y, Width)`/`EndFrame` let
  headings, paragraphs, tables and lists flow inside a rectangle, e.g. a
  window address with an info block beside it; `BeginArtifact`/`EndArtifact`
  mark text, graphics and images as an artifact in tagged output, e.g. the
  return address line; `PaperX`/`PaperY` place them from the paper edge,
  margins included (fold marks); `DrawBitmap` draws an image, a `Figure`
  with its alternate text; `SetHeaderColumns`/`SetFooterColumns` give
  running texts in columns of several lines, in a font of their own, page 1
  apart if wanted. Opt-in, the output of existing code is unchanged
- **New, opt-in (`TGDIPages`, R-29):** `TTableLayout.CellPadding` sets the
  space between cell border and text (default 2 mm, as before), e.g. 0.5 mm
  for a label/value table without grid
- **New (tagged links, R-29):** `DrawLink` writes a clickable link, in
  tagged output a `Link` element with its annotation; layer 1: `psrLink`,
  and `CreateHyperLink` inside it is tagged as PDF/UA-1 7.18 asks
  (`OBJR`, `/StructParent`, `/Contents`, `/Tabs /S`). Before, `DrawLink`
  dropped its URL and `CreateHyperLink` failed veraPDF `ua1` in tagged output
- **Changed API: images from a `TBitmap`/`TGraphic`** (R-28 Phase 2, so that
  the engine needs no VCL/LCL): `Doc.CreateOrGetImage(Bitmap, ..)` becomes
  `CreateOrGetBitmapImage(Doc, Bitmap, ..)`, `TPdfImage.Create(Doc, Graphic,
  ..)` becomes `CreateGraphicImage(Doc, Graphic, ..)` - same output. New,
  without VCL/LCL: `TPdfImagePixels` with `Doc.CreateOrGetImage(Pixels, ..)`
  (RGB, BGR, BGRx, indexed with palette; stride, color key) and
  `TPdfImage.CreateJpeg`, `Doc.RegisterImage`, `Doc.DrawImage`
- **`mormot.ui.pdf` is now `mormot.pdf`, without VCL/LCL** (R-28 Phase 2):
  change the `uses` (no compatibility unit - the trunk has a different
  `mormot.ui.pdf`); the file is `src/pdf/mormot.pdf.pas`, so add
  `src/pdf` to the search path. The
  engine unit builds in a console program with no GUI framework, on every
  compiler; the VCL/LCL
  parts are in `mormot.pdf.canvas` (`TBitmap`/`TGraphic` images,
  `TPdfDocumentGdi`, `RenderMetaFile`, the `GdiComment*` procedures and
  `CurrentPrinterPaperSize`/`CurrentPrinterRes` - add it to the `uses` of a
  program that calls them). One consequence on Linux and macOS (FPC): a
  system color (`clBtnFace` ...) given to the engine directly is resolved
  from fixed Windows defaults, no longer from the LCL theme - as Delphi on
  Linux did already; `TPdfVclCanvas` resolves its colors with `ColorToRGB`
  first, as before. An empty `TBitmap` gives no image (`''`) and
  `CreateGraphicImage` raises `EPdfInvalidValue` for an empty graphic, where
  a 0 x 0 image was written before
- **Fixed (EMF, Windows): `TPdfForm.Create(DocGdi, MetaFile)`** raised an
  access violation in every version; it gives a form XObject now, with the
  metafile's bitmaps and fonts (its outline, bookmark and link comments are
  left out). `TPdfFormWithCanvas` can draw images and transparency now - its
  `/Resources` gain an `/XObject` and an `/ExtGState` dictionary
- **Fixed (Linux, macOS): the pixels of a `TBitmap`** - the adapter read
  every LCL bitmap as Windows' B,G,R, where GTK2 and Cocoa hold 32 bits per
  pixel in other orders: images drawn through `TPdfVclCanvas` or
  `TGDIPages.DrawBitmap` came out with wrong colors. And a pf1bit, pf4bit or
  pf8bit bitmap - gray in the LCL - raised `EPdfInvalidValue`; it is written
  indexed with a gray ramp now, on Windows (FPC) too
- **Fixed: text in a CFF face** (the CFF series of R-28; the CJK faces of
  macOS and Linux, installed OTF fonts on Windows) -
  the codes of a CID-keyed CFF face (the CJK faces of macOS and Linux) are
  its CIDs, not its glyph indexes: Hiragino Sans GB drew another glyph for
  92 BMP characters, e.g. U+9FA6. All text of a CFF face now goes through
  its Type0 font (the Latin text went through a simple `/Type1` font, which
  a CID-keyed CFF may not be); a CID-keyed face is embedded as its bare CFF
  (`/CIDFontType0C`, PDF 1.3, so also PDF/A-1) with its ROS and its own
  font name, a name-keyed one as an OpenType font file - which needs PDF
  1.6: `FileFormat` is raised before the header is written, or the catalog
  gets `/Version /1.6` (`TPdfDocumentGdi`, `TGDIPages`), and PDF/A-1 refuses
  it with `EPdfInvalidOperation`. An unembedded name-keyed face keeps its
  Latin text in the simple font. Word spacing reaches such text as `TJ`
  adjustments
- **Fixed: font fallback in the middle of a run** wrote the fallback face's
  codes without an opening `<`, breaking the content stream (also in the
  original `mormot.ui.pdf`)
- **Fixed: Type0 fonts** - the `/ToUnicode` codespace could be an inverted
  range (it is `<0000> <FFFF>` now), `/W` and `/ToUnicode` are sorted by
  code, one entry per code - of two characters drawn with one glyph, text
  extraction now gives the smaller one (it gave the last listed); `TextWidth` after Unicode text measured with the default width;
  `GRestore` did not restore the font, size, spacing, scaling and leading
  the canvas tracks, so a `Tf`, `Tw`, `Tc`, `Tz` or `TL` could be skipped
  after `Q`; a space in a PDF name is
  written `#20`
- **`mormot.ui.pdfcanvas` is now part of `mormot.pdf.canvas`** (R-28 Phase
  3): `TPdfDocumentVcl` and `TPdfVclCanvas` are unchanged, change the `uses`
  (no compatibility unit). The PDF/A levels, page modes, `/AFRelationship`
  values and `PdfMetadataFacturX` come from `mormot.pdf` (layer 2) or
  `mormot.pdf.report` (layer 3), no longer from the canvas unit
- **`mormot.ui.report` is now `mormot.pdf.report`, `mormot.ui.reportpreview`
  is `mormot.pdf.report.preview`** (R-28 Phase 4): `TGDIPages`,
  `ShowReportPreview` and `PrintReport` are unchanged, change the `uses` (no
  compatibility unit). The trunk's own `mormot.ui.report` (the Windows-only
  `TGdiPages` with its built-in preview) goes when this work is merged after
  mORMot 2.5; it has a different API, not a predecessor of this one
- **Fixed: symbol fonts on Linux and macOS** (`mormot.lib.freetype`): a
  font whose only cmap is a symbol one (Wingdings and the like) was
  measured with the widths of other glyphs - FreeType selected no charmap
  and read the codes as glyph indexes. Its `/Widths` are now those of the
  glyphs drawn. On every platform, a symbol font whose cmap holds the bytes
  at U+F1xx or U+F2xx, not F0xx, drew its text with the fallback font once
  a character out of WinAnsi had been drawn in it. Such a character itself
  is now drawn by the fallback font on every platform; on Windows it was
  drawn as the symbol font's glyph for '?'
- **Fixed: characters the font lacks** (`mormot.pdf`): a WinAnsi
  character (Latin, digits, punctuation) missing from the font - Latin text
  in an Arabic or CJK font - was written in the font's simple encoding and
  shown as a box; it is drawn from the fallback font now, as the other
  characters were, and measured there. Only where a fallback font is on
- **Fixed: mixed text with `UseUniscribe`** (`mormot.pdf`, the shapers of
  `mormot.lib`): a part of a shaped line the font has no glyphs for - Latin
  in an Arabic font, Devanagari in a Latin one - is shaped again in the
  fallback font and drawn from it; Uniscribe drew it as boxes. On Linux and
  macOS HarfBuzz now shapes a mixed line script by script: `Ab` followed by
  Arabic left the Arabic unjoined, and `RightToLeftText` turned Latin around
  as well - it is the base direction of the line now, as on Windows
- **Changed: `TGDIPages` raises `EPdfReport`** (`ESynException`'s
  descendant, new in `mormot.pdf.report`) for every error of its own:
  drawing before `NewPage` or after `EndDoc`, a heading level outside 1..6
  or an empty heading, a table call out of order (were `Exception`), and
  `ExportPdfTagged` after the first page, `Protect`/`Encrypt` or no page at
  export (were `ESynException`). The messages start with the class name,
  as in the trunk: `TGDIPages.EndTable: BeginTable not called`. A handler
  `on ESynException` or `on Exception` still catches them; one that
  compares the class exactly does not. `zugferd_demo` now reports the
  export's own error (`ExportPdfStream(Stream, true)`) instead of "PDF
  export failed"
- **Fixed: fallback text in a form XObject** (`TPdfFormWithCanvas`)
  drawn before the first `AddPage` raised an access violation: the fallback
  font was chosen through the document's canvas, which has no page yet
- **Fixed: the width of a glyph past the last advance of `hmtx`** in `/W`
  and in `TextWidth`: the first such glyph had a bearing as its width, the
  others the width of `.notdef`, where OpenType gives the last advance.
  It shows only for such a glyph the cmap maps: the first one in many faces
  with a short `hmtx`, the others where the last advance differs from that
  of `.notdef`. A face whose `hmtx` is shorter than its `hhea` states gets
  the width of `.notdef` past its end, instead of 0
- **Fixed: faces whose only cmap is format 12** were read as having no
  characters, so all their text came from the fallback font: on macOS
  Hiragino Sans (Hiragino Kaku Gothic, every weight), STHeiti, Geneva, Big
  Caslon and Apple Symbols. The engine reads format 12 now, the BMP part;
  characters beyond the BMP stay unsupported in plain text (R-32). Faces
  with a format 4 cmap - every face of Windows and Linux measured - are
  unchanged
- **Fixed: the WinAnsi text of a face without a (3,1) cmap** (R-31): macOS
  Geeza Pro has only a (0,3) cmap, which a viewer does not use for a simple
  TrueType font - the space of an Arabic line came out as `.notdef`. Such
  a face, embedded, draws all its text by glyph through its Type0 font now,
  as a CFF face does; faces with a (3,1) or (3,0) cmap - every face GDI
  can load - are unchanged
- **Changed under PDF/A:** a character neither the font nor the fallback
  font has raises `EPdfInvalidOperation` (was `Exception`, and only when no
  fallback font was registered at all): PDF/A forbids the box glyph
  (ISO 19005-2 6.2.11.8), so such a file was not conformant
- **New: fonts from memory** (`mormot.lib.core`): `RegisterFontData(Bytes,
  FaceIndex)` makes a TrueType/OpenType font, or a face of a collection,
  available by its family name - on Linux and macOS through
  `FT_New_Memory_Face`, before the system fonts; on Windows installed for the
  process (`AddFontMemResourceEx`), give it a name no installed font has.
  Register before the document is created. The
  tests get fonts of their own this way, so that they stop depending on the
  fonts a machine has installed - a first test now, the font tests to follow
- **Changed: `TGDIPages.ExportPDF` raises** (R-28 Phase 4 bug fixes) when
  the export fails, and `EPdfReport` when there is no page and when
  `Protect` or `Encrypt` is true - both were ignored, the file came out
  unprotected; encryption comes after R-28 with the trunk's
  `ExportPdfEncryption*` properties. It builds the PDF in memory and writes
  the file only then, so a failed export no longer leaves an empty or
  partial PDF in place of the old one. `ExportPdfStream` still returns
  false on error; its new `aRaiseException` parameter (as in the trunk)
  raises instead
- **Changed: `TPdfDocument.ScreenLogPixels` is 96** on every platform
  (R-28 Phase 3); `TPdfDocumentVcl` and `TPdfDocumentGdi` set the screen's
  resolution on Windows, as the engine did for every document before. Only a
  program that uses a plain `TPdfDocument` in a DPI-aware Windows process
  and reads the value, draws with the pixel methods (`MoveToI` ...) or calls
  `RenderMetaFile` on it, sees 96 instead of 120 or 144. Set it before the first page; a value of 0 or
  less raises `EPdfInvalidValue` - also when Windows gives no screen
  resolution, where a division by zero followed before
- **Fixed:** a paragraph, heading, caption or quote of `TGDIPages` that
  wraps lost the space at each line break in its text: a tagged export read
  the last word of a line and the first of the next as one word. Each
  wrapped line keeps its space now (invisible in the PDF, nothing moves; an
  underlined paragraph underlines one more space at each line end in the
  preview and in print)
- **Fixed:** a PDF/A export without tagging still drew Arial, Times New
  Roman and Courier New as the unembedded base-14 faces when
  `StandardFontsReplace` (`ExportPdfStandardFonts`, true by default in the
  report) was set, which PDF/A forbids; `StandardFontsReplace` set after
  `Tagged` did the same under PDF/UA. The flag stays off under PDF/A and
  Tagged now, in any order. `ExportPdfLevel` raises `EPdfReport` when set
  after the first page where it changes the font flags, as `ExportPdfTagged`
  does
- **Fixed:** on Linux and macOS, where a document's code page is UTF-8 by
  default, `TextOut`, `TextRect` and `MultilineTextRect` drew a character
  beyond ASCII of a `PdfString` as its UTF-8 bytes in WinAnsi - an e acute
  as two glyphs - and `TextWidth` and `MeasureText` measured those bytes.
  Such text is drawn and measured as its characters now; a string that is
  no valid UTF-8 takes the path it took before (`MultilineTextRect` decides
  per word and per line). `UnicodeTextWidth`
  measures a base-14 font as `TextOutW` draws it: WinAnsi, `?` for the rest
  (it converted to the document code page)
- **Fixed:** `MeasureText` returned the index after the last character that
  fits, one more than the byte count of those characters, so
  `MultilineTextRect` drew one character past its rectangle - in UTF-8 the
  first byte of the next character. It returns the byte count now:
  `copy(Text, 1, MeasureText(Text, Width))` is the text that fits, measured
  as `TextWidth` measures it. `MultilineTextRect` wraps where that clip
  would cut, so a word is wrapped, not dropped
- **Fixed:** `TextWidth` left out the character spacing (`Tc`) after a
  glyph of no advance, such as a combining accent, which the PDF applies
  after every glyph, and summed rounded widths, so a long line that fits
  exactly measured a little wider
- **Fixed:** the bridge's `Ellipse` drew half its size, in the upper right
  quarter of its box: it passed the centre and the radii where
  `TPdfCanvas.Ellipse` takes the corner and the size. It fills the box now,
  as `Rectangle` with the same corners does
- **Fixed:** the palette of an 8-bit palette image (`/Indexed`: a palette
  `TBitmap`, a gray LCL bitmap, `ipfIndexed8`) was written in clear in an
  encrypted document, beside its encrypted pixels, though the file's
  strings are decrypted before use (ISO 32000-1 7.6.2). It is encrypted
  with the document now
- **Fixed:** `BeginTable` with fewer alignments than column widths - none
  at all, or a `TTableLayout` without `ColumnAligns` - wrote past the end
  of its alignment array; the columns without one are left-aligned now, as
  documented
- **Fixed:** EMF text clipped to its box under a clip region
  (`IntersectClipRect`, `SelectClipRgn`) ended with `q ... re W Q n`, a
  clip path closed by `Q` instead of its painting operator (ISO 32000-1
  8.5.4), with no effect on the clip; it is no longer written
- **Fixed:** a coordinate or matrix value of infinity or NaN was written
  as `+Inf` or `Nan`, which is no PDF number; a very large value, or
  `ConcatToCTM` with many decimals, could write past the writer's buffer,
  or, on Delphi Win32, be written with an exponent. Infinity and NaN are
  written as 0 now, a finite value at most as 1e35, with at most 64
  decimals
- **Fixed:** an EMF in `MM_ISOTROPIC` was mapped with the printer
  resolution instead of its recorded window and viewport extents: its
  shapes came out at the wrong size, always mirrored, often off the page.
  It maps as the playback of GDI does on a reference device of square
  pixels, which `MetaFileIsotropic` compares with: the recorded extents,
  the viewport extent of the larger ratio shrunk and kept so for the
  extents that follow, a zero extent refused, and without extents those of
  `MM_LOMETRIC` on the reference device. The units are square in device
  pixels, as the renderer draws a pixel; GDI makes them square by the
  header's `szlMicrometers`, which the test sets with the reference device
- **Fixed:** `PrintReport` without the LCL's printer backend - the
  `osprinters` unit of the package `Printer4Lazarus`, which neither GUI
  demo linked - ended in an access violation on a nil `Printer`. It raises
  `EPdfReport` with that hint now, and both demos link the backend
- **Fixed:** `PrintReport` ended the print job as complete (`EndDoc`)
  when a page raised. It calls `Printer.Abort` instead now and passes the
  exception on
- **Fixed:** `PrintReport` stretched each page onto the printable area of
  the printer, each axis on its own, while the fonts follow the height:
  a page of another aspect than the paper came out distorted. One scale
  fits the page now, from the top left; its geometry keeps its aspect on
  paper also where the printer's resolution differs across and down
- **Fixed (Linux, macOS):** with `UseUniscribe` and `RightToLeftText`, a
  number came out reversed - `123` as `321`, alone or inside Arabic text.
  HarfBuzz shapes a number in right-to-left text as a left-to-right run of
  its own now, ordered by its bidi level
- **Fixed (Linux, macOS):** an italic face got `/ItalicAngle 0`: the
  FreeType backend reads `post.italicAngle` now
- **Fixed (Linux, macOS):** the FreeType backend scaled a negative
  metric one unit toward zero - `/Descent` and the lower left corner of
  `/FontBBox` (Test Sans: descender -293 written as -292), and the text
  metrics built from the descender
- **Fixed:** a Unicode font whose program is not embedded had
  `/CIDToGIDMap /Identity`, which ISO 32000-1 allows only beside an
  embedded program
- **Fixed:** on Delphi, the image reuse key of a pf15bit `TBitmap` read its
  rows as 15 bits per pixel, though the DIB holds 16: two bitmaps that
  differed only near the right edge became one image; it reads 16 now
- **Fixed (docs):** the bridge's unit header and `VclCanvas` said only
  Delphi loses calls through a plain `TCanvas` reference; on FPC `FillRect`,
  `Polyline`, `Polygon` and `StretchDraw` are reintroduced as well, which
  `API_REFERENCE.md` now says too
- **Fixed:** the TCanvas bridge's `FillRect` left `Brush.Style` at `bsSolid`
  and `Pen.Style` at `psSolid`, so the next shape or line was drawn with
  styles the caller had not set; it restores them now
- **Fixed:** the TCanvas bridge stroked a shape with `Pen.Style = psClear`
  when the brush was `bsClear`, and drew a `Polyline` under `psClear`; it
  draws nothing then, as `LineTo` already did
- **Fixed:** `rtl_demo` and `chinese_demo` laid out their lines in 96-dpi
  pixels but took the screen's dpi: on a scaled Windows display (150%) the
  lines were drawn into each other; both pin `ScreenLogPixels := 96` now
- **Fixed:** `tests\build_delphi7.bat` stopped on a fresh clone at the
  `{$R *.res}` of a demo that carries one (`chinese_demo`, run) - the file
  lazbuild makes, not versioned. It compiles an empty resource file in its
  place now when the project folder has none; `build_delphi2010.bat` does
  the same, not yet run on Delphi 2010
- **Fixed:** a `TTableLayout` background left at 0 filled its cells black
  under the black cell text (header, data rows, a footer setting only some
  `Footer*` fields), and `BeginTable(ColWidths, ColAligns)` kept the layout
  of the table before; 0 is a default now - header light grey, data rows
  white, footer the header's
- **Fixed:** the TCanvas bridge flipped Y against `DefaultPageHeight`, not
  the page drawn on: on a page made landscape after `AddPage` (or resized,
  or with the default changed after it) the content was shifted vertically,
  partly off the page; it takes the page's own height now
- **Fixed:** a format 4 cmap with its segments out of order was read as
  it stood: the binary search of the drawn codes missed characters the
  face maps, drawing them as `.notdef`; such a table is no cmap now, as a
  format 12 one out of order
- **Fixed:** a cmap glyph past `maxp.numGlyphs` was drawn and measured as
  a glyph of the face; it is missing now, drawn by the fallback font or
  refused under PDF/A
- **Fixed:** in a CID-keyed CFF face with fewer charstrings than glyphs, a
  cmap glyph past them was drawn as CID 0, `.notdef`, also under PDF/A; it
  is missing now
- **Fixed:** a `CFF ` table of several fonts (a FontSet) was read as its
  first font, its program written as a CFF font of one; the CFF reader
  refuses it now, so the face is handled as any CFF face it refuses
  (fonts.md, "Not conforming")
- **Fixed:** a PostScript or CFF name longer than 127 bytes went into
  `/FontName` and `/BaseFont` whole; it is cut at 127 bytes with its tag
- **Fixed:** a face with a (3,1) cmap record pointing outside its cmap
  table and a format 12 cmap was written as a simple TrueType font with
  no (3,0) or (3,1) cmap in its program (ISO 32000-1 9.6.6.4 maps a simple
  font's codes through (3,1) or (3,0), else (1,0)); the broken record no
  longer counts as a simple cmap
- **Fixed:** an offset past 2 GiB - a file grown that large, or a stream
  already past it - wrapped in the 32-bit offsets of the cross-reference
  table: zero offsets, a negative `startxref`, objects written twice, no
  error. The save raises `EPdfInvalidOperation` now when an offset it
  records would pass 2 GiB; only the trailer after the last offset may end
  beyond. Larger files are not supported
- **Fixed:** saving a tagged document took time quadratic in its size: the
  `/ParentTree` searched every struct element for each marked-content slot,
  and each array of the struct tree searched itself before every append.
  320 pages of 100 paragraphs took 3.5 s to save here, 0.15 s now; the
  output is the same
- **Fixed:** on Unicode Delphi an AES-256 password with an unpaired UTF-16
  surrogate was cut there or changed in its UTF-8 form, a lone one down to
  an empty password; `TPdfEncryption.New` raises `EPdfInvalidOperation`
  for it now, at every level
- **Fixed:** a tagged `TGDIPages` export with a table left open (no
  `EndTable`) failed with the engine's error about an open struct
  element; it raises `EPdfReport` naming the table now
- **Fixed:** `/BaseFont` and `/FontName` of a TrueType face with an ASCII
  family name were the family name without its spaces (`mORMotTestSans`,
  `Calibri,Bold`); they are its PostScript name now, name ID 6 of the
  English (3,1) record, as ISO 32000-1 9.6.3 asks
  (`mORMotTestSans-Regular`, `Calibri-Bold`); such a name at an odd
  offset at the end of the `name` table lost its last character
  (`CorbelLigh`)
- **Fixed:** a tagged `TGDIPages` export with neither a `Title` nor a
  level 1 heading wrote `pdfuaid:part` 1 with an empty `dc:title` (PDF/UA
  7.1); it is refused now (`EPdfReport` with `aRaiseException`, false
  otherwise)
- **Fixed:** a family name beyond ASCII drawn bold or italic took the
  PostScript name of the styled face and added the style again
  (`MicrosoftYaHei-Bold,Bold`); the suffix now names only a style the face
  lacks
- **Fixed:** a TrueType family name beyond ASCII without an English
  PostScript name got a `/BaseFont` suffix that changed with the CPU and,
  with AES-NI, from run to run; it is the name's CRC-32C now
- **Fixed (Windows):** the PDF export of `TGDIPages` took the screen DPI
  of a DPI-aware program for its canvas: at 150 % scaling body text
  sat a quarter of its size higher and the rules were thinner than at
  100 %; the export draws at 96 dpi now
- **Fixed (Windows):** the measurer of the TCanvas bridge and `TGDIPages`
  asked GDI for `ANSI_CHARSET`, which can map a face of `SYMBOL_CHARSET` only
  (Wingdings, Webdings) to another face: text in it was measured with
  other widths than drawn
- **Fixed:** `TextWidth` and `MeasureText` added `Tc` and `Tw` unscaled by
  the horizontal scaling (`Tz`), which scales them as the glyphs, and an
  empty text measured `-Tc`; `MultilineTextRect` drew the CRLF that ends
  the whole text as two characters of the last line
- **Fixed (EMF):** an `n` with no path object open, which the content
  grammar of ISO 32000-1 (8.2, figure 9) does not allow: after the `q` or
  `Q` of a clip pushed or popped and of clipped text, before a path
  bracket, a fill of a brush (`PATCOPY`, `ETO_OPAQUE`), a gradient or a
  polypolygon, and after a painted path (`FillPath`, `StrokePath`,
  `StrokeAndFillPath`)
- **Fixed (EMF):** a pixel set with `SetPixelV` (`Canvas.Pixels[]`) after
  a pen change took the colour or width of the line drawn before it, as
  it compared with the pen selected, not with what was written last
- **Fixed (EMF):** the background of upright text in the `OPAQUE` mode
  without a clip rectangle was filled at the reference point, beside text
  aligned `TA_RIGHT`, `TA_CENTER` or `TA_BOTTOM`, and the height of the font
  only, short by its internal leading for a font of negative height (every
  VCL font); it fills the cell where the text is drawn now. Text at a font
  angle, under a world rotation or shear, or mirrored on one axis keeps the
  box at the reference point
- **Fixed (Delphi):** a pf8bit bitmap given a palette of fewer than 256
  entries in code raised "no 256-color palette" when drawn or exported; it
  is written indexed now, the missing entries black
- **Fixed (TCanvas bridge):** `Draw` and `StretchDraw` of a `TJpegImage`
  decoded it and stored the pixels - for a photograph several times the size
  of its JPEG; the JPEG is embedded as `CreateGraphicImage` embeds it now:
  its own bytes, or under `ForceJPEGCompression` encoded at that quality
  (set on the `TJpegImage`), and drawn twice it is one image; a CMYK JPEG
  is still decoded. The golden file `images_bridge` gets the JPEG as
  `/DCTDecode`
- **Fixed (TCanvas bridge):** `Draw` and `StretchDraw` of a graphic that is
  no `TBitmap` left their bitmap of its own behind when the graphic raised
  while drawn on it
- **Fixed (TCanvas bridge):** text in a font of negative `Size` - set so,
  or from a positive `Font.Height` - was drawn with its baseline the size
  above the requested top instead of below it, twice the size too high.
  The golden file `canvas_bridge_shapes` moves its three texts down
- **Fixed (TCanvas bridge):** a pen of style `psDash`, `psDot`,
  `psDashDot` or `psDashDotDot` drew a solid line; it draws the dash
  pattern the EMF path uses for these styles now. Drawings with solid pens
  only are written as before, unless they change the page with `SetPage`:
  the first stroke after it writes the solid pattern again
- **Fixed (EMF):** the line join of a pen was never written, so every
  corner was mitred; the join of `ExtCreatePen` is written now, round for
  a `CreatePen` pen. The golden files `emf_canvas`, `emf_render` and
  `emf_form` gain the `1 j` of their pens. With it, selecting `BLACK_PEN`
  or `WHITE_PEN` now sets a solid pen one pixel wide; they kept the width
  and style of the pen selected before them
- **Fixed (EMF):** a bitmap drawn with `SetDIBitsToDevice` was missing
  from the page; it is drawn now when the record holds the whole bitmap.
  `PlgBlt` is still not drawn
- **Fixed (EMF):** `ScaleWindowExtEx` and `ScaleViewportExtEx` were
  ignored, so what followed them was drawn at the extent before; they
  scale the extent now under `MM_ISOTROPIC` and `MM_ANISOTROPIC`, as the
  matching `Set...ExtEx` would
- **Fixed (EMF):** `ExcludeClipRect`, `OffsetClipRgn` and
  `ExtSelectClipRgn` with `RGN_AND` were ignored, so
  what GDI clips away was drawn; they change the clip now. `RGN_OR`,
  `RGN_DIFF` and `RGN_XOR` still leave it as it was
- **Fixed (EMF):** a mono or DIB pattern brush was not registered, so its
  shapes were filled with the brush selected before it; it fills nothing
  now. With it: a pie or chord under an empty brush was filled, and
  `FillRgn` left its own brush selected for the shapes after it. Hatched
  brushes still fill as a solid area in their colour, and patterns are
  not drawn (a tiling pattern: after the freeze)
- **Fixed (EMF):** the private comments of a metafile from outside were
  trusted: `pgcJpegDirect` read and embedded any file it named, and
  `pgcBeginMarkContent` followed the object address it held; a file name
  is read now only when `GdiCommentJpegDirect` recorded it in the running
  process, and a group only when it is one of the document's `/OCGs`
- **Fixed (EMF):** an `ExtTextOut` record of a metafile from outside whose
  characters (`nChars`, `offString`) do not fit the record read past it,
  up to an access violation out of `RenderMetaFile`, or put the bytes after
  it into the page text; such a record is skipped now (its advances were
  checked with the `ETO_PDY` fix)
- **Fixed (EMF):** an `ExtSelectClipRgn` record of a metafile from outside
  read its region's rectangles by their count, unchecked: a count beyond
  the record raised out of `RenderMetaFile` or wrote garbage clip
  rectangles; a `FillRgn` record read its region's bounds even when the
  record held no region. Both are skipped now when the region data does
  not fit the record
- **Fixed (EMF):** the bitmap records (`BitBlt`, `StretchBlt`,
  `StretchDIBits`, `TransparentBlt`, `AlphaBlend`) of a metafile from outside
  used their bitmap header and bits unchecked: an offset beyond the record
  raised an access violation out of `RenderMetaFile`, a header asking for
  more bits than the record holds put bytes from after it into the image;
  such a record draws no image now
- **Fixed (EMF):** a poly record (`Polygon`, `Polyline`, `PolyBezier`,
  `PolyPolygon`, `PolyDraw` and their 16-bit and `To` forms) of a metafile
  from outside whose point counts do not fit its size read past the record,
  up to an access violation out of `RenderMetaFile`; such a record, and a
  bezier record without whole curves, is skipped now
- **Fixed (EMF):** `StretchDIBits` with a raster operation that needs no
  source, as `PATCOPY`, drew an image read from past its record instead of
  the fill; the record's source is used only when it lies within the
  record, and `PATCOPY` fills the destination with the brush, as `BitBlt`
  and `StretchBlt` do
- **Fixed (EMF):** the `ETO_OPAQUE` rectangle of `ExtTextOut` was filled in
  the brush colour, and not at all with a white or null brush or with no
  characters; its rectangle also clipped the text without `ETO_CLIPPED`.
  It is filled in the background colour now, with no characters too -
  except white, the start value, which still fills nothing - and only
  `ETO_CLIPPED` clips the text
- **Fixed (EMF):** text written by `ExtTextOut` with `ETO_PDY`, whose
  advances are x,y pairs, was measured and placed as if every value were an
  x advance: shifted, scaled or stretched. The x advances alone give its
  width now, and with `tpExactTextCharacterPositining` the position of each
  character (a run of glyph indices is placed as a whole, as before); with
  a y advance other than 0 the text is drawn on one line, as with
  `tpSetTextJustification`
- **Fixed (EMF):** `RenderMetaFile` with a negative `ScaleX` wrote a
  negative line width (`-1.5 w`), which ISO 32000-1 does not allow; the
  width is taken from the size of the scale now
- **Fixed (EMF):** after a `SetPixelV`, the lines of a pen of width 0 were
  stroked at `0 w`, the thinnest line the device can draw; they get the
  width written for that pen without the pixel again
- **Fixed (EMF):** `PolyDraw` from the current position, outside a path,
  began with `l` or `c` and no `m`; it starts with its own `m` now. A
  closed figure is closed with `h`, to the start of its subpath, and a
  bezier triple cut short by the end of the record ends the drawing instead
  of reading past it
- **Fixed (EMF):** `Polyline`, `Polygon`, `PolyBezier`, `PolyPolyline`,
  `PolyPolygon` and `SetPixelV` moved the current position to their last
  point, so a `LineTo` after them started there; outside a path they keep
  the current position now
- **Fixed (EMF):** a `LineTo` or `ArcTo` between `EndPath` and the painting
  record, with no `MoveTo` after the path, was written as `l` with no `m`
  before it - the `m` of the path had gone with the path; it starts with
  its own `m` at the current position now
- **Fixed:** a form XObject (`TPdfFormWithCanvas`, `TPdfForm`) drawn on a
  page that had set `SetCharSpace`, `SetWordSpace`, `SetHorizontalScaling`
  or `SetLeading` took that spacing for its own text, which its canvas had
  measured with the defaults; `DrawXObject` draws a form with the default
  character and word spacing, horizontal scaling and leading now (text rise
  and rendering mode are still inherited)
- **Fixed (Delphi 7):** an export of `TGDIPages` wrote its title, author,
  subject, creator, outline entries and attachment names through the ANSI
  `string`, so a character outside the code page arrived as `?` in `/Info`,
  the XMP, the outline and the file spec; they go through as UTF-8 now. New
  beside the `string` calls: `TPdfDocument.CreateOutlineUtf8`,
  `CreateFileAttachmentFromUtf8` and `TPdfOutlineEntry.TitleUtf8`; the XMP
  reads the UTF-8 value of `/Info`
- **Fixed:** `AddPage` or `SetPage` inside an open struct region,
  `BeginArtifact` or layer split its BDC/BMC and EMC over two content
  streams, both unbalanced; they raise `EPdfInvalidOperation` now (a struct
  container may stay open, a suspended region too)
- **Fixed:** struct tags on the canvas of a form XObject
  (`TPdfFormWithCanvas`) were filed under page 0, their MCIDs clashing with
  the page's; in a tagged document they raise `EPdfInvalidOperation` now
  (tagged forms: after R-28)
- **Fixed:** `SetCMYKFillColor`/`SetCMYKStrokeColor` wrote DeviceCMYK into
  PDF/A files, whose only output intent is RGB (ISO 19005-1 6.2.3.3,
  -2/-3 6.2.4.3); under PDF/A
  they raise `EPdfInvalidOperation` now
- **Fixed:** `TPdfCanvas.RoundRect` with a corner larger than its box (also
  through the TCanvas bridge and EMF) drew a self-intersecting path reaching
  outside the box; the corner is clamped to the box now
- **Fixed:** a tagged `Table` that lies on one page had no `/BBox` layout
  attribute, which ISO 32000-1 Table 344 asks of tables as of figures; it
  gets the box of what was drawn inside it now, as a `Figure` does - when
  that is the page it was opened on (`pdf-engine.md`, Tagged PDF)
- **Fixed:** with `UseOptionalContent`, the default optional-content
  configuration `/D` had no `/Name`, which PDF/A-2 and A-3 require (6.9);
  it is named `Default` now
- **Fixed:** streamed page by page (`SaveToStreamDirectBegin`), a file
  attached after a page flush was missing from the catalog's `/AF` array
  (PDF/A-3 6.8) when an earlier file had been attached before that flush:
  the array was written at the flush; it is written at the end now
- **Fixed:** the `/EmbeddedFiles` name tree kept the attachments in the
  order they were added; ISO 32000-1 7.9.6 wants its keys sorted, and a
  reader may look a file up by them. It is sorted by the bytes of the keys
  now
- **Fixed:** the outline `/Count` counted every descendant, those under
  a closed entry too: the root of `markdown_demo` said 26 for two closed
  entries. It counts the entries a reader shows now (ISO 32000-1 Table
  152, 153), a closed entry minus the number it would show opened, and
  the root none while no entry is open
- **Fixed:** an XObject name with a space, a delimiter or another
  character a name escapes - `AddXObject('Company Logo', ...)` - was
  escaped in the `/XObject` resources but written bare in the `Do`
  operator, so `Do` could not resolve the intended XObject; both are
  escaped alike now
- **Fixed:** `CreateHyperLink` wrote a URL with a character beyond ASCII
  as a Latin-1 or UTF-16 string, where `/URI` is 7-bit ASCII (ISO 32000-1
  12.6.4.7); such a character, a control and a space are percent encoded
  as UTF-8 now
- **Fixed:** a text string - `/Title`, `/Alt`, an outline title - with
  U+00A0 or U+00AD was written as a literal of the WinAnsi bytes A0 and AD,
  which PDFDocEncoding reads as the euro sign and an undefined code (ISO
  32000-1 D.2); such a string is UTF-16 now
- **Fixed:** a TAB, CR or LF in a text was written as its byte into a
  WinAnsi string, a code the font has no glyph and no `/ToUnicode` value
  for (ISO 19005-2/-3 6.2.11.4, 6.2.11.7), or drawn as its own glyph by a
  face drawn by glyphs only; both draw it as a space now, and measure it
  as one, word spacing included - a standard 14 font measured it as 0.
  A shaped run is left as it was
- **Fixed:** the `/W` array of a Unicode font could have more than 8191
  elements - a long CJK text of more than 4095 runs of glyph IDs, or 8192
  consecutive ones - which PDF/A-1 does not allow (ISO 19005-1 6.1.12);
  the smallest gaps between runs are now bridged at `/DW`, and a run is
  split at 8191 widths
- **Fixed:** of two characters of one glyph (a Latin and a Cyrillic
  letter alike), the smaller gave the glyph's `/ToUnicode` value even when it was
  only measured - a word `MultilineTextRect` measured and did not draw -
  and the other one drawn. A character drawn unshaped wins now; a shaped
  run or glyph-index text marks every character registered for its glyph
  so far as drawn, so there the smaller still gives the value
- **Fixed:** a byte order mark (U+FEFF) inside a text was drawn by a face
  that maps it and written as its `/ToUnicode` value, which PDF/A-2/3
  forbids; in unshaped text it is neither drawn nor written now. A
  default-ignorable character beyond WinAnsi the face lacks is measured as
  nothing, as it is drawn - by the canvas, the measurer of the TCanvas
  bridge and `TGDIPages`, and without a character spacing
- **Fixed:** a soft hyphen (U+00AD) in a simple TrueType font is byte 173,
  which WinAnsiEncoding names `hyphen`, and ISO 32000-1 has it drawn by
  the glyph of U+002D. A subset of a text without `-` lost that glyph
  (HarfBuzz), and a face whose U+00AD has another advance than `-` got
  that advance in `/Widths` and in the layout
- **Fixed:** a standard 14 font (`StandardFontsReplace`) had `/FirstChar`
  and `/LastChar` without `/Widths` and `/FontDescriptor`, which ISO
  32000-1 wants all or none; it has none of them now
- **Fixed:** with `EmbeddedTtf` off, text beyond WinAnsi was written
  through `/Identity-H` as glyph indexes of a face that was not in the
  file, which ISO 32000-1 forbids. A Type0 font selected on a page embeds
  its face now, as `EmbeddedTtf` would (a subset unless `EmbeddedWholeTtf`),
  unless `EmbeddedTtfIgnore` names it; a face whose file cannot be read
  stays unembedded. A face without a (3,1) or (3,0) cmap draws all its
  text through the Type0 font then
- **Fixed (Windows):** `/ItalicAngle` of an italic TrueType face was
  written in tenths of a degree, as GDI states it - Times New Roman
  Italic as -164 instead of -16.4
- **Fixed:** a simple TrueType font was symbolic in its `/Flags` only when
  `SYMBOL_CHARSET` was asked for, and a symbolic one still had
  `/Encoding /WinAnsiEncoding`, which PDF/A-2/3 and PDF/UA-1 forbid. A
  face whose (3,1)-less cmap the engine reads at (3,0) is symbolic now
  whatever the charset, without `/Encoding`; a readable cmap without
  (3,0) is nonsymbolic, also under `SYMBOL_CHARSET`. On Linux and macOS a
  symbol face asked for without `SYMBOL_CHARSET` is now embedded whole, as
  symbolic fonts are there (R-15b)
- **Fixed (Linux, macOS):** a symbol font with a Unicode platform cmap
  beside its (3,0) one, holding the symbol codes U+F0xx only, got the
  `.notdef` width in `/Widths` for its bytes: the FreeType backend looked
  them up in that cmap. It reads the (3,0) cmap now where the engine
  takes its glyphs from it: format 4, no (3,1) beside it
- **Fixed (Linux, macOS):** a glyph whose outline FreeType refuses was
  measured 0 by the FreeType backend - the width `/Widths` is built from -
  and got no advance by glyph index, though its `hmtx` states the advance
  the embedded font has
- **Fixed (Windows):** a symbol font whose (3,0) cmap maps the bytes at
  U+0020-00FF got the `.notdef` width in `/Widths`, not the advance of
  the glyph its cmap maps the byte to
- **Fixed (Linux, macOS):** a shaped glyph out of the cmap whose `hmtx`
  advance is 0 got the shaper's positioned advance in `/W` instead, a
  negative one as 65496 - a width that disagrees with the embedded font;
  `/W` says 0 now, and the `TJ` array moves the pen by the shaper's advance
- **Fixed:** a change of the font's charset alone kept the font
  registered for the other charset - its `/Flags`, and the charset the
  font backend was asked for - in the
  TCanvas bridge (`Font.Charset`) and in metafiles (`lfCharSet`)
- **Fixed:** the TCanvas bridge kept its font after a change through
  `TPdfCanvas` (`GRestore`, `SetFont`, `SetPage`, `TPdfDocument.AddPage`):
  its next text came out in the wrong font, or raised an access violation
  on a page with no font selected. At layer 1, `SetPage` dropped the `Tf`
  a page owed after `Q`: text on a page returned to could have no font
- **Fixed:** after a text that ended on a character of the fallback font,
  the next text with the same font was drawn in the fallback font - at
  layer 1 and through the TCanvas bridge and `TGDIPages`, whose unchanged
  font is not selected again; characters the fallback font lacks came out
  as `.notdef`. The caller's font is selected again after each text
- **Fixed:** a tagged document (`Tagged`, which claims PDF/UA-1) without a
  PDF/A level drew `.notdef` for a character neither the font nor the
  fallback font has; ISO 14289-1 7.21.8 forbids it as PDF/A does. It raises
  `EPdfInvalidOperation` now, as under PDF/A - **a new error** for tagged
  callers: `TGDIPages.ExportPDF` raises it, `ExportPdfStream` returns
  false unless `aRaiseException`; at layers 1-2, `UseFontFallBack` with a
  `FontFallBackName` that has the character avoids it, in a report only
  another font
- **Fixed:** in a document of a Chinese, Japanese, Korean or Thai code page -
  the default on such a Windows - `TPdfCanvas.SetFont` replaced a font without
  that code page by the one Windows selects for it (Arial became SimSun), and
  the default fallback font had none of its characters. Found by zen010101 in
  the trunk's `mormot.ui.pdf`, as the next three
- **Fixed:** text in a `PdfString` of another code page than 1252 (Greek,
  Cyrillic, Chinese) was measured as if it were 1252, so `TextWidth`,
  `MeasureText`, the alignment of `TextRect` and the lines of
  `MultilineTextRect` were wrong; on a Chinese or Japanese Windows that of a
  1252 document too
- **Fixed (Windows):** a font is found by its name in another language: on a
  Chinese Windows 'Microsoft YaHei' was replaced by the fallback font
- **Fixed:** built with FPC, `MultilineTextRect` could draw wrong characters
  where it joined the words of a line of non-ASCII text
- **Fixed (EMF):** built with FPC, every bitmap of a metafile
  (`StretchDIBits`, `BitBlt` and the like) was drawn black in the PDF; its
  pixels are written now, as with Delphi
- **Coming with R-20** (announce when done): the preview and the GUI demos
  on Delphi

---

## Working Method

**One fix at a time.** Implement, verify, accept, then start the next. Changes
to `BeginStructContent` and the structure tree are unattributable when bundled —
a PAC error like "unbalanced marked content" then names no culprit.

| Role | System |
|---|---|
| Development, build, fast iteration | **Linux** |
| PAC 2024 + tag-tree inspection | **Windows** (only platform; mandatory) |
| Third-platform verification per change | macOS |
| Delphi build and Win32 run (R-19, R-20, R-25) | **Windows** VM with Delphi 7 and Delphi 2010 (`dcc32`) |
| Delphi 13: Win32, Win64 (R-27) | **Windows**, in every check session |
| Delphi 13: Linux64, Android64 (R-27) | none of ours — the community; a change is not re-run there unless a contributor does it |
| `veraPDF` (`ua1`, `3b`, `3u`, `3a`) | scripted in the Linux CI job (`ua1` on the tagged demos, `3u` on `zugferd_demo`, with Mustang: `docs/CI.md`); by hand on macOS since 2026-09-22 for the check sessions, the Windows and Linux files copied there |

**PAC caveat.** The traffic-light status is not enough: a flat tree of
individually valid `Table`/`TR`/`TD` elements passes while the nesting is
broken. Always open the *Logical Structure* view as well.

**Toolchain.** The paths of the individual development machines are not part of
this repository; record them in `CLAUDE.local.md` (not versioned,
`CLAUDE.local.md.example` shows the format). A Lazarus installed outside the
distribution packages usually leaves `lazbuild` off `PATH` — use the full path
then. What holds regardless of the machine:

**Linux.** Linking the demos needs the GTK2 development symlinks, which
distributions do not always install: symlink `libgtk-x11-2.0.so`,
`libgdk-x11-2.0.so` and `libatk-1.0.so` to their `.so.0` files in a scratch
directory and build with `lazbuild --opt=-Fl<dir>`.

**Windows.** Target **x86_64-win64** or **aarch64-win64**. mORMot2 ships no
static libraries for aarch64-win64, so `mormot.defines.inc` takes the pure
pascal fallbacks there, and the ORM parts (`mormot_demo`) need an aarch64
`sqlite3-64.dll`. Build every project with `-B`: stale
`.ppu` files in `examples/*/lib/` outlive a unit-path change and will hide it.
Where `pdftotext` has no `-bbox`, use `-layout` for column and line
alignment. Without `pdffonts`,
`/BaseFont` survives as plain text in an uncompressed file, so
`grep -a -oE "/BaseFont[ ]*/[A-Za-z0-9+,#_-]+"` tells a subset (six-letter
prefix) from a whole face well enough.

**macOS.** Target **aarch64-darwin**. Linking prints a wall of `ld: warning:
object file ... built for newer macOS version (11.0) than being linked
(10.15)` — noise from the prebuilt mORMot2 units, not an error. HarfBuzz from
Homebrew (`/opt/homebrew/lib`) is on one of the paths `mormot.lib.harfbuzz`
probes, so no linker flag is needed; `hb-info` ships with it and is the
quickest way to tell a CFF face from a `glyf` one. Where the poppler tools are
missing, output is checked by file size and by reading the font dictionaries
with `python3` — inflating the object streams first, since the tagged demos
deflate `/BaseFont` out of reach of the grep.

**`--export` needs no display on macOS.** The Cocoa widgetset runs both GUI
demos headless; the `xvfb-run` advice is Linux/GTK2 only.

**Checking a change.** First the golden files: `test_runner --golden-record`
on the commit before the change, then `test_runner` on the change - a change
meant to be invisible leaves every golden case green (CLAUDE.md, Build
Commands). Then the demo PDFs against the previous run with `pdfcheck
compare`, normalized. While R-28 runs this is the whole check
(`docs/REFACTORING.md`, rule 1, "A Check Session"). Where the poppler tools
are installed, `pdffonts`, `pdftotext` and the pages rendered with
`pdftoppm -r 110 -png` add a pixel comparison - valid **within** one
platform only, see V below.

---

## Open

### R-28 — Integration Into the mORMot2 Trunk — in progress, priority 1

**Why.** Arnaud proposed taking the project into the trunk as `src/pdf`;
Sven (landrix) offered to do the integration in small PRs, reviewed and
tested here. Proposed in the forum: a feature freeze until it is done.

**Reference:** Arnaud's proposal for units, dependencies and phases —
https://gist.github.com/synopse/9e31d8808ed2575ad5ad23da6fe41e4f

**Plan:** [REFACTORING.md](REFACTORING.md) — phases, steps, checks.

**Alongside it** only work outside `src/`, where the refactoring PRs of this
repository land (the `mormot.lib.*` units of Phase 1 are written in the
`pdf-font-layer` branch of `landrix/mORMot2`): R-24, the checks in V, the
documentation, and preparing the open decisions in REFACTORING.md. The
feature freeze holds back R-26 (the other demos), R-22, R-20 steps 7-8,
the Windows font subsets, thinner table borders and R-29; R-30 builds on
R-29.

### R-26 — The Other Demos in Plain ASCII — after R-28

`zugferd_demo` is done: a report on `TGDIPages` that reads its page from the
`factur-x.xml` it embeds, its source pure ASCII ("Done"; the extension it
needed, `AddExportPdfAttachment` and `ExportPdfMetadataExtension`, is in
`report-engine.md`).

**Kept out on purpose:** an event `OnExportPdfDocument(Sender, Doc)` instead of
the export options - it would hand out the document in the middle of the
stream (an `AddPage` there breaks the file), and `of object` needs a helper
class in a console program.

**Open, demo by demo:** the other demos lose their code-point constants
(`{$ifdef HASCODEPAGE} #$00E4 {$else} #$C3#$A4 {$endif}`) the same way -
ASCII labels, non-ASCII data from a UTF-8 file or a literal straight into a
`RawUtf8`. Then the literal rule in `CLAUDE.md` (Coding Conventions) applies
to `src/` and `tests/` only.

### R-20 — Delphi: the TCanvas Bridge and `TGDIPages` — steps 7–8 after R-28

**The obstacle.** `TPdfVclCanvas = class(TCanvas)` overrides drawing methods
that are virtual in the LCL but static in Delphi 7's `Graphics.pas`. A call
through a plain `TCanvas` reference binds to the VCL method, draws through GDI
onto the measuring DC, and the PDF stays empty. FPC shows the same for the
methods the bridge reintroduces there (`FillRect`, `Polyline`, `Polygon`,
`StretchDraw`) — which is why `RenderPageToCanvas` uses `Rectangle`.

**Approach — option B.** Under Delphi the caller holds the concrete type:
`VclCanvas` returns `TPdfVclCanvas`, the methods are reintroduced
(`PDF_CANVASVIRTUAL` off, `platform-backends.md`), `RenderPageToCanvas` casts.
The preview keeps drawing on a real VCL canvas. **Strings:** `RawUtf8` inside
`TGDIPages`, file names `TFileName`, conversion only where the GUI draws; the
bridge keeps `string` where `TCanvas` dictates it, read per compiler, beside
`TextOutUtf8`/`TextWidthUtf8` (`pdf-engine.md`). No `string` overloads — under
FPC the call would be ambiguous.

**Rejected — option C**, the EMF route of the original `TPdfDocumentGdi`: EMF
carries no structure, so there is no tagged output, and the original in
`mORMot2/src/ui` already does this on Delphi 7.

**The reference is `layer1_demo`** (R-23). A page drawn through the bridge
under Delphi has to give the same text and structure as the same page through
layer 1.

Steps 1-6 are done ("Done"). Not checked since the split of the preview:
the FPC GUI itself (preview, print, export dialog).

**Remaining, in this order:**
7. **`mormot.pdf.report.preview` on the VCL.**
8. **The GUI demos with their forms on Delphi** — built in code or a `.dfm`
   beside the `.lfm`, to be decided.

Optional, for consistency down to layer 1: a `TPdfCanvas.TextOutUtf8`, so
callers need not go through `Utf8ToSynUnicode` + `TextOutW` as `layer1_demo`
does.

### R-25 — Unicode Delphi: Delphi 2010 — leftovers

Delphi 2010 builds and runs everything Delphi 7 does ("Done"). **Open:** the
W1057/W1058 warnings (implicit string casts) in the tests - 24 when last
counted; `tests/build_delphi2010.bat` keeps warnings on to show them.

### R-27 — Delphi 13: Win32, Win64, Linux64, Android64 — leftovers

`tests/delphi13/test_runner.dproj` builds the suites for Win32, Win64,
Linux64 and Android64, `tests/delphi13/android` is the FMX host for Android
("Done"). Linux64 needs `fonts-liberation` and `fonts-noto-core`.

**Open:**
- **Checks by the community.** Win32 and Win64 run in every check session
  (`docs/REFACTORING.md`); Linux64 and Android64 after a change, and the
  demos with Delphi 13 (none built yet), have to come from contributors
- the TCanvas bridge and `TGDIPages` on Delphi for Linux/Android: no VCL
  there — an FMX adapter would be the way, feeding `TPdfImagePixels`
- HarfBuzz and hb-subset on Android: not packaged, their tests skip;
  an NDK build as for FreeType would add shaping and subsetting
- the test fonts on Android: `tests/delphi13/android` deploys the runner,
  `libfreetype.so` and the manifest files, no font, and `TestFontFile`
  looks for `tests/fonts` above the executable, so the suites on the test
  fonts find none there;
  deploy them (e.g. as assets) and look them up there - not checked on an
  emulator yet
- Delphi for macOS (OSX64/OSXARM64) untried

### R-22 — Source Comments Back to the Why — after R-28

**The rule** (`CLAUDE.md`, Coding Conventions, since 2026-09-26): a source
comment says in a line or two why the code is as it is. Findings may sit in the
source while a fix is in progress; once it is accepted they move to the skill
(what future work needs) or the commit message (how it was found), and the
comment shrinks to the rule it protects.

**The state.** The older code carries the investigations themselves —
measurements, validator runs, spec clauses argued out — above all
`mormot.pdf.pas` (`PrepareForSaving`, `PrepareFontSubsets`, the text
rendering chains), also `mormot.pdf.report.pas`, the backends and the test
units. Part of it repeats the skills, part of it is found nowhere else.

**Work.** Unit by unit, one commit each; `mormot.pdf.pas` by section. For
every long comment: is the knowledge in a skill? If not, move it there first,
then cut the comment. Comments only — `test_runner` gives the same assertion
count, and the demo PDFs are byte-identical apart from date and `/ID`.
The `///` API documentation inherited from the original mORMot2 units stays.

### Windows Font Subsets Are Larger — after R-28

Harmless — the subsets are valid and pass veraPDF — but the Windows demo PDFs
are 2–5 times the size of the POSIX ones (`markdown_demo` 230 KB against
46/51 KB, `report_demo` 79 KB against 14 KB), and the embedded fonts are
nearly all of it. Measured on `report_demo` (Calibri, 2026-09-26), sfnt tables
of one subset, uncompressed:

| Table | Windows (`CreateFontPackage`) | Linux (`hb-subset`) |
|---|---|---|
| `glyf` | 61,902 | 4,044 |
| `hmtx` / `loca` | 27,240 / 14,098 — every glyph ID | 384 / 194 |
| `fpgm` + `prep` + `cvt ` | 14,304 | — |
| total | 120,016 | 5,628 |

Both keep the glyph IDs; `hb-subset` still cuts `hmtx`/`loca` after the
highest kept ID and drops the hinting. Where to start: why `glyf` stays 15
times larger (the keep list, or composite glyphs pulled in), then whether
dropping the hinting tables is allowed after `CreateFontPackage`.

### Thinner Table Borders — after R-28

Asked for on 2026-09-29, after `GridColor` (grey borders, accepted). The cell
borders of `TGDIPages` tables are `LineWidth = 1` — screen pixels at 96 dpi,
clamped to at least 1 in `RenderPageToCanvas` (`Max(1, Cmd.LineWidth)`) — so
0.75 pt is the thinnest border. A thinner one (0.25–0.5 pt) needs a width
below one pixel on the way through the TCanvas bridge: `Pen.Width` is an
integer. Where to start: whether `TPdfVclCanvas` can take a fractional pen
width beside `Pen.Width` (as `TextOutFrac` does for text positions), then a
`TTableLayout.GridWidth` in 1/100 mm, 0 = today's pixel. Delphi 7 draws
through the bridge reference too (R-20), so both paths need it.

### Preview: Close and Zoom by Keyboard — after R-28

`mormot.pdf.report.preview` has keys for the pages (Page Up/Down, Home, End)
and the zoom (Ctrl with +, - and 0), but none to close the window or to fit
the page. To add:

- Esc closes: `Cancel := true` on the Close button
- Access keys in the captions: `Fit &Page`, `Fit &Width`, `< &Back`,
  `&Next >`, `&Close`. macOS has no access keys: only Esc is new there

To check: Esc and the access keys while the zoom field has the focus.

### Review Findings Not Fixed Yet — bugs, after R-28

A review of `src/pdf` and the `mormot.lib.*` units on 2026-10-20 (Sonnet
agents, each claim verified again by Codex) found 28 bugs; the ones fixed
then are in "To Announce" - in `mormot.pdf`, in the report and the bridge,
and in the Uniscribe backend (`ReduceTtf`, the bidi levels) - and `{#}` and
`{total}` in body text are documented behaviour. These wait, each with a
test that fails before its fix. Item 1 is also in the trunk's
`mormot.ui.pdf`.

1. **Malformed fonts** (`mormot.pdf`): `TtfFontPostcriptName` reads the
   `name` records unchecked, `TPdfTtf.Create` and `GlyphHmtxWidth` the
   `head` and `hhea` fields (`UnitsPerEm`, `numOfLongHorMetrics`) without a
   length check - a corrupt face reads past its table. The format 4 `cmap`
   is checked since 2026-10-26 (To Announce)
2. **Preview** (`mormot.pdf.report.preview`): the window takes its size
   from page 0 and the report's current margins, for every page
3. **`Columns2` over a page break** (`mormot.pdf.report`): when the first
   column breaks onto a new page, the second one is recorded there, at the
   Y of the first page. Recording it on the first page instead splits the
   first column's paragraph in the tagged reading order (the renderer
   continues a block only from the command before): it needs the structure
   elements kept by block, decided with the tagging

Left as it is (decided 2026-12-22, review of 2026-12): a cross-reference
stream (PDF 1.5 and later, PDF/A-2 and A-3) gives the free object 0
generation 255, the largest value of its one-byte field; ISO 32000-1
7.5.4 asks 65535 of a cross-reference table, 7.5.8.3 names no value for a
stream. Object 0 is never reused, so the field has no effect.
### Underline and Strike-Out Are Not Drawn — bug, fix after R-28

Found on 2026-10-10 in `invoice_demo` (branch `feature/invoice-demo`), whose
mail link shows two font objects of one face in `pdffonts`. **No layer draws
underline or strike-out into the PDF**: after the text the content stream
has no line, only `BT … Tj ET`. Measured on Linux with small test programs,
on that branch and on `main` (`ad6c632`) alike:

| Layer | Call | Line drawn | Font objects |
|---|---|---|---|
| 1 `TPdfCanvas` | `SetFont(…, [pfsUnderline])` / `[pfsStrikeOut]` | none | 3 (plain, underline, strike-out) |
| 1, `StandardFontsReplace` | the same | none | 1 (Helvetica) |
| 2 `TPdfVclCanvas` | `Font.Style := [fsUnderline]` / `[fsStrikeOut]` | none | 3 |
| 2, `StandardFontsReplace` | the same | none | 1 |
| 3 `TGDIPages` | `FontStyle := [fsUnderline]` / `[fsStrikeOut]`, `DrawLink` | none | 2 |

So the style only costs a second font dictionary, descriptor and
`/ToUnicode` (about 1 KB; the `/FontFile2` is shared, the subset tag the
same), and with the base-14 fonts it is lost without a trace. Text set
struck through reads as plain text (a cancelled price), and a link is told
from its sentence by its colour alone (WCAG 1.4.1) — in a tagged
`invoice_demo`, of all files. The preview probably shows the line, the
widgetset draws it there: not checked, nor Windows and macOS (same path,
same result expected; the macOS `invoice_demo` has the same two font
objects).

**Why.** The original never drew it in `TPdfCanvas` either: only the EMF
path did, `TPdfEnum.TextOut` drawing a line after the text for
`lfUnderline`/`lfStrikeOut` (the trunk's `mormot.ui.pdf.pas` at
[63d06371a, line 12462](https://github.com/synopse/mORMot2/blob/63d06371ad6a75948398ebc1d90cb64af39ca474/src/ui/mormot.ui.pdf.pas#L12462)). The Windows report went through a metafile then; the cross-platform
engine draws through `TPdfVclCanvas` straight onto `TPdfCanvas`, and the
line was lost on the way. The second font object: in the original the font
lookup by name (`GetRegisteredTrueTypeFont`, [line 7577](https://github.com/synopse/mORMot2/blob/63d06371ad6a75948398ebc1d90cb64af39ca474/src/ui/mormot.ui.pdf.pas#L7577)) compares the
whole `TPdfFontStyles`, `pfsUnderline` included — where the lookup by
`TLogFontW` (`CompareLogFontW`) ignores underline and strike-out on purpose,
"internal to PDF graphics state". The measurements fit that; `src/` was not
read for this entry.

**The fix.** In `TPdfCanvas`, so that all three layers and the base-14 fonts
get it: after the text a line in the text colour, position and thickness
from the face (`post` underline position and thickness, `OS/2` strike-out
position and size; for the base-14 fonts from their AFM values), over the
advance of the run, shaped runs included. Compare `pfsBold`/`pfsItalic`
only in the font lookup, so one face is one font object again.

In tagged output the line is decoration and the meaning goes into the
structure, as for table grids and frames:
- the line as an artifact, drawn **after** the `EMC` of the text's marked
  content: drawn while the element is open it would be real content of it
  (`pdf-engine.md`, Artifacts), and an artifact inside tagged content is
  not allowed - `BeginArtifact` inside a region raises, veraPDF `ua1`
  checks it
- the meaning as a layout attribute of the text's element (`Span`, `Link`,
  `P`): `/A <</O /Layout /TextDecorationType /Underline>>`, or
  `/LineThrough` for strike-out (ISO 32000-1, inline-level layout
  attributes; `TextDecorationColor`, `TextDecorationThickness` optional).
  The engine writes `/A` attributes already (`/O /Table /Scope` on `TH`,
  `/O /Layout /BBox` on `Figure`). On a `Link` the role says enough, the
  attribute does no harm

Where a strike-out carries meaning, a cancelled price, it belongs in the
text ("statt 50,00") or an `/ActualText` - the caller's part, not the
engine's; what screen readers announce of `TextDecorationType` is not
tested here.

Tests: the line in the content stream for both styles, on layer 1 and
through `TGDIPages`; in tagged output the line inside `/Artifact BMC … EMC`
and outside every MCID sequence, the attribute on the element. The golden
files of every demo that underlines change (`invoice_demo`'s link at
least); veraPDF `ua1` and PAC 2024 on them. Leaves `src/` alone until R-28
is done.

### R-29 — Richer Logical Structure — after R-28

**Why.** `zugferd_demo` passes veraPDF and PAC, yet its structure tree is an
`H1`, a `Table` and a run of `P`: a screen reader user gets two jump targets.
`examples/invoice_demo` (2026-10-04, for review, not in the learning path
yet) lays out the same invoice with one `H2` per section, so the headings
list and the bookmarks lead to invoice data, parties, items and payment.
Label/value data is in tables, the accounts are an `L`, and letterhead and
footer are artifacts. PAC 2024 shows it well structured. It uses the API as it
is; building it found the gaps below. Its README holds the questions for the
accessibility review, whose answers may change this list.
Reviewed 2026-10-06: tables, blocks, artifacts and IBAN groups accepted; the
customer, read twice and once without context, is now tagged under "Kunde"
only, the address field an artifact (README "Review"). No new engine gap.

**Open decision — label/value data** ("Rechnungsnummer: R2020-0815" and
seven more). Today: two tables of one header row and one data row each,
the labels as column headers (`TH /Scope /Column`), drawn without grid. That
is compact, but it is two tables in the structure tree. Two ways to get one:

| | Row headers | Wrapped columns |
|---|---|---|
| Layout | label left of value, 2 columns × 8 rows | as today: 8 columns wrapped into two bands of 4 |
| Structure | one `Table`, each label `TH /Scope /Row` | one `Table` of 8 columns, header row and data row |
| API | `TTableLayout.RowHeader`: the first cell of a body row is a `TH`, as `FooterRowHeader` does for footer rows | `TTableLayout.WrapColumns`: cells recorded in logical order, each placed in its band |
| Effort, rough | under a day | 1–2 days, the table on one page only |
| Caveat | twice the height | visual order (band by band) differs from the logical one (row by row): PDF/UA asks only for the logical one, open for magnification and reflow users |

**The other gaps**, each its own fix:

1. ~~**Frames**~~ done 2026-10-05: `BeginFrame`/`EndFrame` (skill
   report-engine.md, "Frames and Artifacts"); `invoice_demo` sets customer
   and seller side by side
2. ~~**Text artifacts at a free position**~~ done 2026-10-05:
   `BeginArtifact`/`EndArtifact`, the address field in `invoice_demo`
3. **Multi-line table cells**: wrap a cell's text to its column width, the
   row as tall as its tallest cell, one `TD` per cell (the `BlockId` of
   wrapped paragraphs). Today a cell is one line and long text runs into the
   next cell. Not R-10: a row that does not fit still moves to the next page
   as a whole. Rough effort 1–2 days
4. **The spacing of the formats is not applied as defined.** `DrawHeading`
   ignores `SpaceBefore`/`SpaceAfter` of the `Hx` format: it adds a third of
   the font size after the heading and nothing before (`invoice_demo` adds
   the space itself). And the `SpaceBefore` of `P`, `Quote`, `Caption` and
   `LI` does not move the text: it is added to `CurrentY`, but the text is
   drawn at the Y passed, and `DrawListItem` keeps it below the item.
   The third is smaller than meant: `PT_TO_100MM` (3528, divided by 1000)
   gives 1/10 mm, so an H1 of 28 pt is followed by 0.33 mm.
   **Decided** (2026-10-20, with Sven, after Codex and Fable, three
   alternatives): one fix of all formats, headings included, after R-28 -
   neither a part now (P, Quote, Caption and LI alone would move
   `markdown_demo` twice) nor an opt-in switch (two layout paths, and the
   trunk would inherit the wrong default). The rules:
   - **additive:** the space between two elements is the `SpaceAfter` of
     the first plus the `SpaceBefore` of the second, as LibreOffice does by
     default. Word, ReportLab, CSS and LaTeX take the larger of the two;
     that would need a pending space every drawing call honours - tables,
     `DrawText`, `NewPage` - and layouts that set only `SpaceAfter` come
     out the same under both
   - **`Y` of a positioned overload is the top of the element:** its text
     starts at `Y + SpaceBefore`, `CurrentY` follows from the last line
     plus `SpaceAfter`; the flow overloads pass `CurrentY`
   - **no `SpaceBefore` at the top of a page:** an element whose `Y` is 0
     (after `NewPage`) starts its text at 0; an automatic break moves the
     line that does not fit to 0 on the next page, positioned and flow
     overloads alike, and adds no `SpaceBefore` there
   - **`DrawHeading`** takes `SpaceBefore` before its page-fit check and
     `SpaceAfter` instead of the third, which goes with `PT_TO_100MM`; the
     bookmark points at the heading's first line, after the space
   - keep that `MoveToNextLine` ends the inline run (`fInlineBlockId`)
   Output: every report demo with headings (`report_demo`, `mormot_demo`,
   `markdown_demo`, `zugferd_demo`, `invoice_demo`) and both report golden
   cases (`report_tagged`, `report_pdfa3u`) move - one accepted difference,
   new baselines on every machine, the demos' heading formats tuned again
   (`invoice_demo` adds heading space itself). Tests: a positioned `Y`
   other than `CurrentY`, the page top, a wrapped heading and its bookmark,
   the advance after a list item. Not part of it: a heading that wraps can
   still split across pages (no keep-with-next), and `DrawListItem` has no
   page-fit check (item 6)
5. ~~**Running header and footer**~~ done 2026-10-05:
   `SetHeaderColumns`/`SetFooterColumns` (columns, lines, own font, page 1
   apart). Left open: centre or right alignment of a column
6. **List items**: `DrawListItem` writes the bullet into `LBody` (no `Lbl`)
   and does not wrap, so a long item runs past the margin; nor does it
   check the page: an item at the bottom is drawn below the margin
7. ~~**Tagged links**~~ (was R-18) done 2026-10-05: `psrLink` with the
   annotation as `OBJR`, `/StructParent`, `/Contents`, `/Tabs /S`;
   `DrawLink` writes a real link; `invoice_demo` links its e-mail
   addresses (veraPDF `ua1` and `3u` pass). Clears W-2 for `invoice_demo`
8. **Keep a heading with what follows**: `DrawHeading` only checks that the
   heading itself fits, so "Zahlung" can end page 1 and its table start
   page 2. Wanted: the heading moves to the next page unless at least one
   line of the following block fits below it. Layout only, PDF/UA does not
   mind
9. ~~**Images**~~ done 2026-10-05: `DrawBitmap` with an alternate text; a
   decorative logo inside `BeginArtifact`. Found on the way: a `TBitmap`
   came out as stripes on macOS (fixed, see To Announce)
10. ~~**Drawing in the margin**~~ done 2026-10-05: `PaperX`/`PaperY`, frames
   and coordinates anywhere on the paper (fold and hole marks)
11. ~~**Cell padding**~~ done 2026-10-06: `TTableLayout.CellPadding`, the
   fixed 2 mm made the label/value table under "Zahlung" look loose

**Not for the engine — a payment QR code** (GiroCode / EPC QR), common on
German invoices. For the engine it is an image in a `Figure` with an
alternate text ("QR code for the transfer of 226,00 EUR to …"); the code
itself would come from a library. The same case as Charts: an example only
on request.

### R-24 — Tests on GitHub Actions — priority 2, alongside R-28

**Why.** A push should build and test by itself. The Linux job runs
(`ubuntu-26.04`, Lazarus 4.4: build, `test_runner`, `no_hbsubset.sh`,
veraPDF and Mustang, `docs/CI.md`); Windows and macOS later.

**How:** `docs/CI.md` — the rule against unmaintained actions
(`gcarreno/setup-lazarus` rejected 2026-09-26), the three ways to install
FPC/Lazarus (chosen: package managers, an own script as fallback), the jobs
in order, what is still to check and what stays manual. Settled:
`RunAsConsole` sets `ExitCode := 1` on a failed test.

### V — Verification Outstanding

All three platforms build and pass `test_runner` (the counts: `CLAUDE.md`,
tests). The last full check session (#69) ran on the files of Windows (FPC,
Delphi 7, Delphi 2010), Debian and macOS: veraPDF `ua1` passes all 35 tagged
files, `3u` the five `zugferd_demo` files, PAC 2024 is green; Mustang last
passed the `zugferd_demo` files of all five with R-26. `chinese_demo` and
`rtl_demo` are untagged (not applicable).

| Open | Why it matters |
|---|---|
| HarfBuzz older than 2.9 | loads, but lacks `hb_subset_or_fail`. The **missing** library is covered by `tests/no_hbsubset.sh`; an old one is still the default on Ubuntu 22.04 LTS and RHEL 9 (2.7.4) — untested here. HarfBuzz 8.3.0 (< 10.0) was tested this way: an `ubuntu:24.04` container running the Debian-built `test_runner`, with `libgtk2.0-0t64`, `xvfb` and the README fonts |
| veraPDF in the routine runs | scripted for the Linux files in the Linux CI job (`ua1`, `3u`, and Mustang). Not automated: veraPDF on the macOS and Windows files, with the fixed calls and expected result of `docs/REFACTORING.md`, "A Check Session"; PAC; the comparison across platforms |
| Delphi GUI | the preview and the demo windows — R-20 steps 7 and 8 |

**Comparing the platforms — but not pixel by pixel.** The demos resolve
different families (Calibri/Cambria/Consolas, Liberation, Trebuchet MS/Georgia/
Andale Mono), so different advance widths, line breaks and page counts are
correct behaviour, not a defect. The measurement is platform-independent
*for one face* (B-5), not the faces themselves. What must match: `pdftotext` output,
the structure tree (roles and their counts), `pdffonts` (embedded, subset,
`uni`), page count and the PAC result. A true cross-platform render diff would
need a demo that forces one face on all three systems — worth building only if
this comparison is to be automated.

**The two checkers do not overlap.** veraPDF found U-1, which PAC had passed,
and PAC checks the tag tree, which veraPDF cannot judge. A PDF/UA claim needs
both.

### PDF/A — What R-17 Left Open — unprioritised

R-17 reached its goal on 2026-09-24: PDF/A-3U with PDF/UA-1, and A-3A and
A-3B with it, verified on all three platforms with veraPDF, Mustang and PAC.
What is left:

- **A-1B**, the commonest level overall, was to be pulled along and is not
  verified; nor are A-1A, A-2A and A-2B. Object streams and xref streams
  (R-2, R-3) are no longer written under A-1 (2026-11-13: a tagged A-1a
  and a 1b with print scaling pass veraPDF); transparency (R-7) and
  optional content are forbidden there and not refused yet — the next to
  check.
- **The CJK peer with a `glyf` face** on Linux or Windows — see the peer entry
  below.
- **`CreateFileAttachment` accepts any file at any level**, although A-1
  forbids embedded files and A-2 allows only PDF/A ones. The caller has to
  know.
- **The engine does not enforce `Tagged` for the A levels**; untagged `pdfa3A`
  fails `3a` on 6.7.2.2 and 6.7.3.3. The documentation says so.

**Do not remove the unverified levels.** `PdfA` is public API and the
constructor takes `APdfA`; dropping enum members breaks callers of a library
whose point is to make the Windows unit available elsewhere. A-1 is not
obsolete — an archive demanding A-1 rejects A-3 precisely because A-3 permits
arbitrary attachments. Say in the documentation which levels are verified
instead.

### W-1 — "Possibly Inappropriate Use of Figure" — accepted

PAC 2024 passes, but keeps the hint "Possibly inappropriate use of figure
structure element" on every `Figure` this engine writes — `pdf_demo` and
`layer1_demo` alike. Not caused by text in the figure (`pdf_demo` keeps it
without), nor by drawing it as vector paths.

**Measured 2026-09-26 (PAC 2024, Windows),** one tagged page each, same `/Alt`:

| Variant | Hint | Error |
|---|---|---|
| no Figure | — | — |
| one filled rectangle as a path, with `/BBox` | yes | — |
| the same rectangle as an image XObject, with `/BBox` | yes | — |
| the path under a CTM, so no `/BBox` | yes | "no bounding box" (B-13) |

So the hint comes with any Figure, path or image, with or without `/BBox`.
Accepted; not investigated further.

### W-2 — E-Mail Addresses Without a Link Element (`zugferd_demo`) — accepted

PAC 2024 passes the demo but keeps one quality hint: "Link in text does not
have a Link element". It points at `seller@email.de` and `buyer@info.de`,
which the invoice data carries and the page draws as plain text. Not a
PDF/UA failure — veraPDF `ua1` passes 106/106 and PAC is green. The engine
can write tagged links since R-29 item 7 (branch `feature/invoice-demo`,
where `invoice_demo` uses them); `zugferd_demo` gets them when the branch
is merged and the demo is touched again.

### CFF Faces the Reader Refuses — unprioritised

A CFF face `PdfCffParse` refuses (`pcInvalid`: malformed, a ROS of CFF
standard strings, CFF2) is embedded as an OpenType font file with
glyph-index codes, as before the CFF series - not conforming (table 126 has
no CFF2, and the codes of a CID-keyed program are CIDs). A policy is open:
refuse before measuring, or substitute a face. No such face was found on
the test machines.

### Word Spacing in Shaped Runs — unprioritised

`Tw` does not reach two-byte codes; the unshaped Type0 path writes a `TJ`
adjustment after each space (the CFF series), `AddShapedRun` none. HarfBuzz
gives the source cluster of each glyph, the Uniscribe adapter discards
`logclust`; `ShowGlyph` has no source text at all. Matters for justified
text in a CFF or complex-script face.

### Shaped Text: Real `/ToUnicode` and Vertical Offsets — after R-28

Two gaps of shaped text, each a change of its own:
- **Text extraction:** a shaped glyph without a code point of its own maps to
  a PUA value (`$E000` + glyph mod 4096) in `/ToUnicode`, so copy/paste and
  screen readers get no Arabic for it (PDF/UA relevant). Needs the source
  text per glyph from the shaper's `Clusters`, and `/ActualText` where one
  glyph stands for different text in different places (`fonts.md` §8)
- **Vertical offsets:** `TFontShapedRun.YOffsets` (since `0da9d7adc`) are not
  drawn; `TJ` moves horizontally only. Needs a text rise (`Ts`) per glyph,
  and on Windows Uniscribe `ScriptPlace` first (`platform-backends.md`)

### The Unused WinAnsi Peer Beside a CJK or Arabic Font — unprioritised

The engine creates a WinAnsi peer beside every Identity-H font and emits a `Tf`
for it, but for a face that draws only CJK or Arabic that instance shows
nothing — `SetFont` selects the WinAnsi instance and writes `Tf` at once, and
the text output switches to the CID font right after (`/F1 18 Tf /F2 18 Tf`).

**Not cosmetic.** A simple TrueType font needs `/FirstChar`, `/LastChar` and
`/Widths` (ISO 32000-1 table 111), and PAC 2024 stops on a peer without them.
Today an unused peer gets `/FirstChar 32 /LastChar 32` and the width of the
space, so the dictionary is valid; `TestTaggedUnicode` asserts that no simple
TrueType font lacks `/FirstChar`.

**The fix still open for glyf faces:** stop emitting the peer — write `Tf`
only when text is shown, and leave an unused peer out of the page resources
and the file. That touches the font lifecycle on every platform — see
`fonts.md` §4 on the dual-instance model. **Done for CFF faces** (the CFF
series of R-28): their WinAnsi font is internal, never selected and not
written - a CID-keyed CFF may not be a simple `/Type1` at all.

### R-15b — Symbolic Fonts Are Not Subset on POSIX — unprioritised

**Effort:** 0.5 day | **Files:** `src/pdf/mormot.pdf.pas`,
`mormot.lib.freetype` (mORMot2)

The one remaining difference between the platforms that is **not** a property of
the platform. `PrepareFontSubsets` skips a symbolic font when
`FontSubsetter <> nil`: such a font reaches its glyphs through the `(3,0)`
cmap under the `F0xx` convention, and `AddToSubsetRequest` knows neither those
code points nor the glyph IDs behind them, so hb-subset would drop every glyph
the WinAnsi instance draws. Keeping the whole face is the safe answer there.

Windows does not need the exclusion since R-15a: FontSub resolves the
characters to glyph indices through the face itself (`GetGlyphIndicesW`),
which works whatever cmap the lookup goes through. Aligning the two therefore means **improving POSIX**,
not restricting Windows — give `IFontProvider` a character-to-glyph lookup
(FreeType has `FT_Get_Char_Index`) and let `AddToSubsetRequest` fill the glyph
list on both platforms, then drop the exclusion.

`TestSubsetSymbolFont` covers both sides with `mORMot Test Symbol`
(Windows: subset by FontSub; Linux and macOS: embedded whole); no demo uses
a symbolic face.

Related: `TestSubsetAcceptsCff` checks that FontSub refuses the CFF test
face (Test CJK) on Windows, so the whole face is embedded (golden case
`cjk_subset`); a CFF system face on Windows is untested.
The CFF series of R-28 tests the CFF programs, the PDF/A-1 refusal of a
name-keyed face and the routing with a synthetic face (`test_pdf_cff`, not
tagged); veraPDF and PAC on real CFF output (macOS) are still to run.

### `TGDIPages.ExportPDF`: `Protect` and `Encrypt` — refused, the feature after R-28

`ExportPDF(FileName, Protect, Encrypt, ..)` raises `EPdfReport` when either
is true: neither is implemented. Open, after R-28: the
trunk's `TGdiPages` properties `ExportPdfEncryptionLevel`,
`ExportPdfEncryptionUserPassword`, `ExportPdfEncryptionOwnerPassword` and
`ExportPdfEncryptionPermissions`, passed as `TPdfEncryption.New(..)` to the
`TPdfDocumentVcl` that `ExportPdfStream` creates (its constructor takes
one). Needs a password and permission policy; PDF/A
refuses encryption (the engine raises), PDF/UA needs `epContentExtraction`
(`Tagged` raises without it; RC4-40, whose revision 2 has no bit 10,
needs `epContentCopy`).

### R-10 — Table Row Pagination — unprioritised

**Effort:** 2–3 days | **File:** `src/pdf/mormot.pdf.report.pas`

A table row taller than the remaining page space forces a page break before the
row. Let the row split: partial cell content on the current page, the rest on
the next. The split row's cells have to stay inside **one** `TR` element
referencing both pages — `TPdfDocumentVcl.ResumeStructContent` does this for
text blocks (B-2) and is the model to follow.

### R-32 — Supplementary-Plane Text — after R-28

**Effort:** several PRs | **File:** `src/pdf/mormot.pdf.pas`

The used characters are keyed by code point (step 1, "Done"), but the text
paths still look up one UTF-16 unit, so a character beyond the BMP - emoji,
CJK Extension B, mathematical alphanumerics - is never found in the plain
path, on any face: each surrogate is looked up alone, then in the fallback
font the same way, then `.notdef` (a raise under PDF/A or PDF/UA). The format 12
reader keeps only the BMP part of a cmap for this reason. Shaped text may
draw such glyphs, without a real `/ToUnicode` ("Shaped Text: Real
/ToUnicode").

**Open, after R-28:**
2. **Step 2:** the supplementary groups of format 12 into the Unicode instance's table
   (the BMP still from format 4, never "prefer format 12" for it), surrogate
   pairs combined in `AddUnicodeHexTextNoUniScribe` and `UnicodeTextWidth`,
   the fallback and the PDF/A message by code point, `/ToUnicode`
   destinations as UTF-16BE pairs. Byte-equal for today's output. Watch:
   the `/ToUnicode` destination must not go through `AddHex4`, which indexes
   its hex table unmasked with a value above $FFFF; FontSub skips
   supplementary code points in the request, keeping their glyphs only by the
   glyph keep list; hb-subset takes them. `FindOrAddUsedCodePoint` is
   protected until this step and may become public with it
3. **Step 3:** shaped source text - new output

PDFBox and iText read format 12 and encode by code point the same way.

### R-11 — TTC Face Index — unprioritised

**Effort:** 1 day | **Files:** `mormot.lib.freetype`, `mormot.lib.core`
(mORMot2)

Only face index 0 of a `.ttc` is reachable, because `TFontFileMap` carries no
face index. Add one so the remaining faces can be selected by name. The
FreeType backend already extracts a single face as a standalone sfnt
(`ExtractSfntFromTtc`), so the embedding side needs no change.

### Named Instances of Variable Fonts (Windows) — unprioritised

GDI offers a named instance of a variable font as a family of its own
(`Bahnschrift Condensed`) and reports the instance's advances for it, but
`GetFontData` returns the whole variable file (with `fvar`), whose `hmtx`
holds the advances of the default instance. The engine measures with
those: the widths are those of the default instance, not of the one asked
for - GDI reports the condensed `A` narrower than the engine measures it
(`TestVariableInstanceIsDefault`). What the embedded program shows is not
measured. A fix needs a static instance of the
font - a feature, not before R-28. The POSIX backend was not measured.

### R-30 — Rebuild the Published Accessibility References — after R-28 and the merge of R-29

**Why.** The tagged output is checked by validators, not against examples
others published as correct. `docs/ACCESSIBILITY_REFERENCES.md` maps the PDF Association's
Techniques for Accessible PDF, its PDF/UA-1 Reference Suite (both CC BY
4.0) and the BITV-PDF-Test onto the engine. It lists each case as tested,
shown in a demo only, solved by R-29, a gap, or to be checked.

**Work, in this order:**

1. After the merge of R-29: update the R-29 rows of that file, measure the
   rows marked "Check" (columns, multiline heading, image as heading,
   nested lists, lists across pages, internal links in tagged output)
2. Tests for the rows marked "Demo": one test per Technique rebuilt from its
   PASS file, the Technique's ID and the licence in the test; veraPDF `ua1`
   and PAC on the files. Golden files recorded before the first new test
3. `invoice_demo`: its README gets the test steps of the BITV-PDF-Test that
   concern a PDF engine, each marked as met by the engine, the content's part,
   or not applicable
4. Engine gaps, each its own fix: lists — `Lbl`, `/ListNumbering`, nested
   lists, a list `Caption` (extends R-29 item 6); `Caption` and `BlockQuote`
   from `DrawCaption` and `DrawQuote`, which write `P` today; `/Lang` on a
   structure element (BITV-PDF-Test 3.1.2, reported by no validator);
   `/Summary` on a table; `/ActualText` on a structure element; a `/RoleMap`
   for `Title` and heading levels beyond 6 (lowest priority)
5. A demo after the Reference Suite where a file shows a real gap in the
   demos: file 05 (German book chapter: English parts, row headers, spans),
   file 02 (invoice) against `invoice_demo`. CC BY 4.0: structure and texts
   may be taken over with the source named; the files stay outside the
   repository. Forms and scans stay out of scope

### Charts — out of scope; an example only on explicit request

The project has no chart engine and will not get one, as it generates no
invoice XML. A chart is an image from a chart library, drawn into a `Figure`
with an alternate text; a chart that carries data gets its values as a real
table besides (README, "Tagged PDF"). For the engine that image is an image
like any other, so a demo would show nothing new, and it would bring a
third-party dependency (licence, per-platform build). A layer 2 example with a
chart library's bitmap is to be built only when someone asks for it.

### EMF/MetaFile and GDI+ Gradients — no work planned

Windows-only (`TPdfDocumentGdi`), not portable. A known bug: a world
rotation turns the text only, every shape is drawn unturned
(`.claude/skills/pdf-engine.md`, text in a GDI path).

---

## Done

One line per finished ID, so that every citation resolves; the details are
in git, the knowledge in the skills.

- **B-1** - nested structure tags for tables and lists, not a flat tree (a7687b9)
- **B-2** - one tag per paragraph, not per wrapped line (2a36b30)
- **B-3** - one tag per sentence, `Span` for styled inline runs (b55d3d7, 65497b5)
- **B-4** - wrong text bounding boxes in graphics on Linux/macOS: text metrics from the PDF font engine (eeea21b)
- **B-5** - line and inline spacing differed across platforms: layout measured with the PDF font engine, not the LCL (026137d)
- **B-6** - `/Alt` written as a bare token instead of a string (eeea21b)
- **B-7** - PAC: `DisplayDocTitle` not set (64337cd)
- **B-8** - PAC: PDF/UA identifier missing, the XMP stream was written empty (64337cd)
- **B-9** - PAC: path objects not tagged (64337cd)
- **B-10** - PAC: title missing in the XMP metadata (64337cd)
- **B-11** - PAC: table header cells without associated cells, no `/Scope` (64337cd)
- **B-12** - PAC: `RG` inside a path object, `LineTo` writes a complete path object (ed38f2f)
- **B-13** - PAC: `Figure` on one page without a `/BBox` layout attribute (ae6194a)
- **R-1** - AES-128 encryption (in the initial commit c9d92f3)
- **R-2** - cross-reference streams, PDF 1.5+ (in the initial commit c9d92f3)
- **R-3** - object streams, PDF 1.5+ (in the initial commit c9d92f3)
- **R-4** - XMP metadata stream (in the initial commit c9d92f3)
- **R-5** - table structure tags (in the initial commit c9d92f3)
- **R-6** - `Figure` tags with `/Alt` (in the initial commit c9d92f3)
- **R-7** - transparency, `/ExtGState` `/ca` `/CA` (in the initial commit c9d92f3)
- **R-8** - configurable line height, `LineHeightFactor` (in the initial commit c9d92f3)
- **R-9** - table header repeated on a page break (in the initial commit c9d92f3)
- **R-12** - font subsetting on POSIX with hb-subset (4ef4bc3)
- **R-14** - table row groups `THead`/`TBody`/`TFoot`, `DrawTableFooter` (e28c2a6)
- **R-15** - Windows subsets by glyph ID, `CreateFontPackage` with `TTFCFP_FLAGS_GLYPHLIST` (14436d9)
- **R-15a** - both platforms subset once per face, through `PrepareFontSubsets` (14436d9)
- **R-15c** - macOS CJK demo embedded two whole faces: CFF faces embedded as `/FontFile3` and subset (392de2f); continued by the CFF series (#33)
- **R-16** - Uniscribe produced no contextual forms on Windows: callers can set `UseUniscribe` (cd38116)
- **R-17** - PDF/A-3A verified, level U added, `zugferd_demo` (821aae3, 5003394); its leftovers are "PDF/A - What R-17 Left Open"
- **R-18** - tagged link annotations; moved to R-29, item 7
- **R-19** - Delphi 7: the core engine builds and `test_runner` passes (787e6e1 to 53aad0b)
- **R-20, steps 1-6** - the bridge reads `string` per compiler, `TGDIPages` on `RawUtf8` and a non-visual `TComponent` with the preview apart, the bridge, the report core and every demo (GUI demos as `--export`) build on Delphi 7 (e06c736, c644e17, e9d63fb, cb39c6c, 3d0ab39, 049a9b2); steps 7-8 stay open
- **R-21** - compiler switches from `mormot.defines.inc`, not a bare `{$mode delphi}` (6e503a9 to 92dcadf)
- **R-23** - `layer1_demo`, a layer 1 demo for Delphi (613ccf9)
- **R-25** - Unicode Delphi checked with Delphi 2010 (9f6633b); its leftovers stay open
- **R-26** - `zugferd_demo` on `TGDIPages`, its text from the XML; PDF/A-3 attachments and XMP extension on export (7b49304, 8de33da); the other demos stay open
- **R-27** - Delphi 13 on Win32, Win64, Linux64 and Android64 (#1); its leftovers stay open
- **R-31** - WinAnsi text in a face without a (3,1) or (3,0) cmap draws by glyph through the Type0 font (#59)
- **R-32, step 1** - the used characters keyed by code point, not UTF-16 unit (#65); steps 2-3 stay open
- **U-1** - glyph widths disagreed with the embedded font program on POSIX (315be6f)
- **U-2** - a shaped Arabic glyph carried the shaper's advance in `/W`, not the `hmtx` one (7224b26)
