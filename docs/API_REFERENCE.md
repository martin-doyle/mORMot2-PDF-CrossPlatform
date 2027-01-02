# API Reference

## TPdfDocumentVcl — TCanvas Methods

Coordinates in pixels, origin top-left. Requires the LCL (FPC) or the VCL
(Delphi).

`C` is `Doc.VclCanvas`, of type `TPdfVclCanvas`: keep that type. Through a
plain `TCanvas` reference the methods reintroduced by the bridge - all of
them on Delphi; `FillRect`, `Polyline`, `Polygon` and `StretchDraw` on FPC -
bypass the bridge: nothing reaches the PDF.

### Text

| Method | Description |
|---|---|
| `C.TextOut(X, Y, S)` | Output text (Unicode supported) |
| `C.TextWidth(S)` | Measure text width in pixels |
| `C.TextHeight(S)` | Measure text height in pixels |

### Font Properties

| Property | Values |
|---|---|
| `C.Font.Name` | e.g. `'Helvetica'`, `'Times New Roman'`, `'Calibri'` |
| `C.Font.Size` | Point size (10, 12, 24, ...) |
| `C.Font.Style` | `[]`, `[fsBold]`, `[fsItalic]`, `[fsBold, fsItalic]`, `[fsUnderline]`, `[fsStrikeOut]` |
| `C.Font.Color` | `clBlack`, `clRed`, `$800000`, ... |

### Shapes

| Method | Description |
|---|---|
| `C.Rectangle(X1, Y1, X2, Y2)` | Rectangle with pen and brush |
| `C.Ellipse(X1, Y1, X2, Y2)` | Ellipse with pen and brush |
| `C.RoundRect(X1, Y1, X2, Y2, X3, Y3)` | Rounded rectangle; X3, Y3 are the width and height of the corner ellipse (twice the radius) |
| `C.FillRect(Rect)` | Fill rectangle only (no border) |

### Lines & Polygons

| Method | Description |
|---|---|
| `C.MoveTo(X, Y)` | Set cursor position |
| `C.LineTo(X, Y)` | Line from cursor to (X,Y) |
| `C.Polyline(Points)` | Open polyline |
| `C.Polygon(Points)` | Closed, filled polygon |

### Bitmaps

| Method | Description |
|---|---|
| `C.Draw(X, Y, Graphic)` | Bitmap at original size |
| `C.StretchDraw(Rect, Graphic)` | Bitmap scaled to target rectangle |

### Pen & Brush

| Property | Values |
|---|---|
| `C.Pen.Color` | TColor value |
| `C.Pen.Width` | Line width in pixels (1, 2, 3, ...) |
| `C.Pen.Style` | `psSolid`, `psClear`, `psDash`, `psDot`, `psDashDot`, `psDashDotDot` (other styles draw solid) |
| `C.Brush.Color` | TColor value |
| `C.Brush.Style` | `bsSolid`, `bsClear` |

---

## TPdfDocumentVcl — Tagged PDF and Transparency

Available on `TPdfDocumentVcl` (delegates to `TPdfCanvas`):

```pascal
// Tagged PDF accessibility marks — no-op when Tagged = false
Doc.BeginStructContent(psrH1);           // open a structure element
Doc.EndStructContent;                    // close it
Doc.BeginStructContent(psrFigure, 'Company logo');  // /Alt text for figures
// draw the logo
Doc.EndStructContent;                    // every element is closed

// Transparency (PDF 1.4+)
Doc.SetFillAlpha(0.5);    // fill opacity 0..1
Doc.SetStrokeAlpha(0.8);  // stroke opacity 0..1
```

---

## TPdfDocument — Key Properties

| Property | Type | Description |
|---|---|---|
| `DefaultPaperSize` | `TPdfPaperSize` | psA4, psA5, psA3, psA2, psA1, psA0, psLetter, psLegal, psUserDefined |
| `DefaultPageLandscape` | boolean | Landscape orientation |
| `EmbeddedTtf` | boolean | Embed TrueType fonts |
| `StandardFontsReplace` | boolean | Use Type1 fonts instead of TTF |
| `PdfA` | `TPdfALevel` | pdfaNone, pdfa1A, pdfa1B, pdfa2A, pdfa2B, pdfa3A, pdfa3B, pdfa3U — pass it to the constructor: the setter calls `NewDoc` |
| `FileFormat` | `TPdfFileFormat` | pdf13 (default) … pdf17; auto-raised by PdfA / Tagged / encryption / optional content, and never set below what they need |
| `Tagged` | boolean | Enable Tagged PDF (ISO 32000-1 §14); auto-raises `FileFormat` to pdf17; a character no font has raises `EPdfInvalidOperation` |
| `DefaultLanguage` | `RawUtf8` | BCP-47 language tag for `/Lang` (default `'en'`); when tagged, a change after the first page still reaches the catalog |
| `Info.Title` | string | PDF metadata |
| `Info.Author` | string | PDF metadata |
| `Info.Subject` | string | PDF metadata |
| `Info.Keywords` | string | PDF metadata |

---

## PDF Encryption

Requires compile-time flag `USE_PDFSECURITY` (enabled by default).

```pascal
uses mormot.pdf;

var Enc: TPdfEncryption;
Enc := TPdfEncryption.New(
  elAES_128,              // elRC4_40 / elRC4_128 / elAES_128 / elAES_256
  '',                     // user password ('' = no open-doc password)
  'owner-secret',         // owner password (must be non-empty)
  PDF_PERMISSION_NOMODIF  // permissions set
);
Doc := TPdfDocument.Create(false, 0, pdfaNone, Enc);
// — or via TPdfDocumentVcl:
Doc := TPdfDocumentVcl.Create(false, 0, pdfaNone, Enc);
```

| Level | PDF version | Algorithm |
|---|---|---|
| `elRC4_40` | 1.3+ | RC4-40 + MD5 |
| `elRC4_128` | 1.4+ | RC4-128 + MD5 |
| `elAES_128` | 1.6+ | AES-128-CBC + MD5; 16-byte random IV per object |
| `elAES_256` | 1.7 + Adobe extension level 8 | AES-256-CBC, ISO 32000-2 revision 6; UTF-8 passwords up to 127 bytes, not SASLprep-prepared: beyond ASCII, give a password already prepared by SASLprep (RFC 4013) for readers that apply it |

A tagged document (PDF/UA) needs `/P` bit 10, `epContentExtraction`:
`Tagged := true` raises `EPdfInvalidOperation` without it.
`PDF_PERMISSION_NOCOPY + [epContentExtraction]` keeps copying refused.
`elRC4_40` (revision 2) has no bit 10: there the copy bit 5 covers
accessibility, and `Tagged` needs `epContentCopy`.

Predefined permission sets:

| Constant | Meaning |
|---|---|
| `PDF_PERMISSION_ALL` | All permissions granted |
| `PDF_PERMISSION_NOMODIF` | No modification, no annotation |
| `PDF_PERSMISSION_NOPRINT` | No printing |
| `PDF_PERMISSION_NOCOPY` | No content copy |
| `PDF_PERMISSION_NOCOPYNORPRINT` | No copy and no print |

---

## Tagged PDF (ISO 32000-1 §14 — Accessibility)

Structure roles defined in `mormot.pdf.pas`:

```pascal
TPdfStructRole = (
  psrDocument,                                    // root (implicit)
  psrH1, psrH2, psrH3, psrH4, psrH5, psrH6,       // headings
  psrP,                                           // paragraph
  psrSpan,                                        // inline span
  psrFigure,                                      // image / graphic
  psrTable, psrTR, psrTH, psrTD,                  // table structure
  psrL, psrLI, psrLbl, psrLBody,                  // list, item, label, body
  psrTHead, psrTBody, psrTFoot,                   // table row groups
  psrTHRow);                                      // a TH heading its row (/Scope /Row)
```

Low-level usage via `TPdfCanvas` or `TPdfDocumentVcl`:

```pascal
Doc.Tagged := True;                // must be set before AddPage
Doc.DefaultLanguage := 'en-US';   // BCP-47

Doc.AddPage;

Doc.BeginStructContent(psrH1);
C.TextOut(40, 40, 'Main Title');
Doc.EndStructContent;

Doc.BeginStructContent(psrFigure, 'Chart: Q1 revenue');  // /Alt for screen readers
C.StretchDraw(Rect(...), Bitmap);
Doc.EndStructContent;

Doc.BeginStructContent(psrTable);
  Doc.BeginStructContent(psrTHead);
    Doc.BeginStructContent(psrTR);
      Doc.BeginStructContent(psrTH); C.TextOut(..., 'Date');   Doc.EndStructContent;
      Doc.BeginStructContent(psrTH); C.TextOut(..., 'Amount'); Doc.EndStructContent;
    Doc.EndStructContent;
  Doc.EndStructContent;
  Doc.BeginStructContent(psrTBody);
    Doc.BeginStructContent(psrTR);
      Doc.BeginStructContent(psrTD); C.TextOut(..., '2026-01'); Doc.EndStructContent;
      Doc.BeginStructContent(psrTD); C.TextOut(..., '1,500');   Doc.EndStructContent;
    Doc.EndStructContent;
  Doc.EndStructContent;
Doc.EndStructContent;
```

High-level via `TGDIPages` (automatic tagging):

```pascal
Report.ExportPdfTagged   := True;   // before the first page: wraps all drawing commands
Report.ExportPdfLanguage := 'en';
Report.Title := 'Annual Report';    // PDF/UA needs a title: Title or a first H1
Report.NewPage;
Report.DrawHeading(1, 'Annual Report');
Report.DrawText('...');
Report.EndDoc;
Report.ExportPdfStream(Stream, {aRaiseException=}true);
```

`RenderPageToCanvas` wraps each command: headings → `psrH1..H6`, paragraphs → `psrP`, bitmaps → `psrFigure`, table structure → `psrTable / psrTR / psrTH / psrTD`.

---

## TGDIPages — Format System

`TGDIPages` takes all text as `RawUtf8` and file names as `TFileName`. Under
FPC a `string` holds UTF-8 and passes as it is; under Delphi convert it with
`StringToUtf8`.

### TReportFormat Record

```pascal
TReportFormat = record
  FontName:         RawUtf8;    // face name, used as given
  FontSize:         Integer;   // points, used as given (Code: 0 = 90% of the current size)
  FontStyle:        TFontStyles;
  Color:            TColor;
  SpaceBefore:      Integer;   // space before element (1/100mm)
  SpaceAfter:       Integer;   // space after element (1/100mm)
end;
```

Table colours are fields of `TTableLayout`, not of a format.

### Predefined Format Names

| Name | Usage | Default size | Default spacing |
|---|---|---|---|
| `H1` | Main heading | 28pt, bold | 600 before, 800 after |
| `H2` | Section heading | 75% of H1 | 400 before, 600 after |
| `H3` | Sub-heading | 57% of H1 | 300 before, 400 after |
| `H4` | Detail heading | 46% of H1 | 200 before, 200 after |
| `H5` | Minor heading | 39% of H1 | 100 before, 200 after |
| `H6` | Smallest heading | 36% of H1 | 100 before, 100 after |
| `P` | Paragraph | body font | 0 before, 300 after |
| `Strong` | defined, read by nothing: `DrawStrong` adds bold to the current font | body font, bold | 0 before/after |
| `Em` | defined, read by nothing: `DrawEm` adds italic to the current font | body font, italic | 0 before/after |
| `Code` | Monospace inline | 90% mono font, dark red | 0 before/after |
| `Quote` | Block quote | body font, italic, grey | 200 before, 300 after |
| `LI` | List item | body font | 0 before, 100 after |
| `Caption` | Image caption | 80% body font | 100 before, 200 after |

**Not applied yet (ROADMAP R-29, item 4):** `DrawHeading` ignores the
`SpaceBefore` and `SpaceAfter` of the `Hx` formats, and the `SpaceBefore` of
`P`, `Quote`, `Caption` and `LI` does not move the text.

---

## TGDIPages — Additional Properties

| Property | Type | Default | Description |
|---|---|---|---|
| `LineHeightFactor` | `single` | `1.1` | Line-height multiplier applied to `FontTextHeight`; raise to e.g. `1.3` for more open layouts |
| `ExportPdfTagged` | boolean | `false` | Wrap all drawing commands in Tagged PDF struct elements on export; the export needs a `Title` or a level 1 heading |
| `ExportPdfLanguage` | RawUtf8 | `'en'` | BCP-47 language tag written to `/Lang` when `ExportPdfTagged = true` |
| `ExportPdfCreator` | RawUtf8 | `''` | `/Creator`; empty = executable name. A GUI application passes `StringToUtf8(Application.Title)` |
| `ExportPdfLevel` | `TPdfALevel` | `pdfaNone` | PDF/A level of the export, `pdfaNone` … `pdfa3U`; another level than `pdfaNone` embeds every font (`ExportPdfStandardFonts` off), so set it before the first page |
| `ExportPdfMetadataExtension` | RawUtf8 | `''` | Raw XMP for a PDF/A export, e.g. `PdfMetadataFacturX('EN 16931')` |

### PDF/A-3 Attachments

```pascal
Report.ExportPdfLevel := pdfa3U;
Report.ExportPdfTagged := True;
// ... draw the report ...
Report.AddExportPdfAttachment(Xml, 'factur-x.xml', 'Factur-X invoice data',
  'text/xml', afrAlternative);
Report.ExportPdfMetadataExtension := PdfMetadataFacturX('EN 16931', 'factur-x.xml');
Report.ExportPdfPageMode := pmUseAttachments; // optional: open the attachments panel
Report.ExportPdfStream(Stream);
```

`AddExportPdfAttachment(Content, Title, Description, MimeType, Relationship = afrAlternative)`
embeds `Content` as an associated file (`/AF` in the catalog). The attachments
stay for every later export until `ClearExportPdfAttachments`.

All of this needs `mormot.pdf.report` only: it re-exports the PDF/A levels,
`TPdfFileFormat`, the `afr*` values, `TPdfPageMode` with the `pm*` values and
`PdfMetadataFacturX`. `ExportPdfPageMode` (default `pmUseNone`, which writes
nothing) decides how a viewer opens the file; `pmUseAttachments` needs PDF 1.6
and is refused with PDF/A-1. Do not add
`mormot.pdf` to a report program — its `psA4` and `TRect` hide the
report's, depending on the order of the uses clause.

---

## TTableLayout Record

```pascal
TTableLayout = record
  ColumnWidths:      array of Integer;           // 1/100mm per column
  ColumnAligns:      array of TTableColumnAlign;  // tcaLeft, tcaCenter, tcaRight
  HeaderFontName:    RawUtf8;   // '' = current document font
  HeaderFontSize:    Integer;  // 0 = current font size
  HeaderFontStyle:   TFontStyles;
  HeaderBkColor:     TColor;   // 0 = light grey $E0E0E0
  BodyFontName:      RawUtf8;
  BodyFontSize:      Integer;
  BodyFontStyle:     TFontStyles;
  BodyBkColor:       TColor;   // 0 = clWhite
  AlternateRowColor: TColor;   // 0 = no alternation
  FooterFontName:    RawUtf8;   // closing row (DrawTableFooter); leave all
  FooterFontSize:    Integer;  // four Footer* fields at their default to
  FooterFontStyle:   TFontStyles; // make the footer look like the header
  FooterBkColor:     TColor;   // 0 = the header's background
  GridColor:         TColor;   // cell borders; 0 = clBlack (the default)
  FooterRowHeader:   boolean;  // first footer cell = row header (TH /Scope /Row)
  CellPadding:       Integer;  // 1/100 mm above and beside the text; 0 = 200 (2 mm)
end;
```

Empty `FontName` and `FontSize = 0` inherit the current document font. The table automatically picks up the font set by `Report.SetFont()`.

**Backgrounds left at 0** are a default, never black under the black cell text: the header light grey (`$E0E0E0`), the data rows white, the footer the header's background; `$000001` gives a near-black fill. `BeginTable(ColWidths, ColAligns)` uses this default layout too, nothing of a table before.

**Cell borders:** `GridColor` colours the borders of every cell — header, data and footer rows. They are one pixel wide at 96 dpi (0.75 pt), the thinnest the canvas bridge draws; a light grey such as `clSilver` makes them recede.

**Cell padding:** `CellPadding` is the space between a cell's border and its text, above it and on the left and right, in 1/100 mm; 0 keeps the default of 2 mm. A row is as tall as a line of text plus this padding. A table without grid or fill, used to set labels above values, reads tighter with 50 (0.5 mm).

**Automatic header repetition (R-9):** `DrawTableHeader` saves the column headers. When `DrawTableRow` triggers a page break, the headers are automatically re-drawn at the top of the continuation page. `EndTable` clears the saved headers.

**Closing row and row groups (R-14):** `DrawTableFooter(Cells)` draws the last row of a table, e.g. a totals line, styled by the `Footer*` fields. In a tagged export the rows are grouped as `Table > THead | TBody | TFoot > TR > TH|TD` (ISO 32000-1 14.8.4.3.4), which tells a totals row apart from the data rows for assistive technology. The grouping follows from the row kind; no extra call is needed. With `FooterRowHeader` the first cell of each footer row is a row header (`TH` with `/Scope /Row`), so a screen reader announces the label with the value; off by default.

---

## Spacing Units

All spacing and position values in `TGDIPages` use **1/100 millimetre**,
except `AddVerticalSpace(mm)`, which takes whole millimetres
(`MoveToNextLine` takes 1/100 mm):

| Value | Equals |
|---|---|
| 100 | 1 mm |
| 500 | 5 mm |
| 1000 | 10 mm = 1 cm |
| 1500 | 15 mm |
| 2000 | 20 mm = 2 cm |
| 2540 | 25.4 mm = 1 inch |

---

## Font Selection Helper

### GetReportFonts (free procedure)

```pascal
procedure GetReportFonts(Embedded: boolean;
  out SansFont, SerifFont, MonoFont: RawUtf8);
```

`Embedded = True` → platform-specific TTF fonts:

| Platform | SansFont | SerifFont | MonoFont |
|---|---|---|---|
| Windows | Calibri | Cambria | Consolas |
| macOS | Trebuchet MS | Georgia | Andale Mono |
| Linux | Liberation Sans | Liberation Serif | Liberation Mono |

On Android, where `TGDIPages` is not built (layer 1 only), `GetPdfFonts`
of `mormot.pdf` gives Roboto, Noto Serif and Droid Sans Mono.

`Embedded = False` → PDF standard fonts (all platforms): Helvetica, Times, Courier

### TGDIPages.GetExportFonts (wrapper)

```pascal
procedure TGDIPages.GetExportFonts(out SansFont, SerifFont, MonoFont: RawUtf8);
```

Reads `ExportPdfEmbeddedTTF` internally and delegates to `GetReportFonts`. No parameter needed.

### GetPdfFonts (`mormot.pdf`)

The same names as `string`, for code that draws through `TPdfDocumentVcl` or
`TPdfDocument` and does not use `TGDIPages`:

```pascal
procedure GetPdfFonts(Embedded: boolean;
  out SansFont, SerifFont, MonoFont: string);
```

---

## Standard Font Constants

Defined in `mormot.pdf.pas`:

```pascal
PDF_FONT_STD_SANS  = 'Helvetica';
PDF_FONT_STD_SERIF = 'Times';
PDF_FONT_STD_MONO  = 'Courier';
```

Platform-specific TTF constants in `mormot.pdf.report.pas`:

```pascal
REPORT_FONT_SANS  = 'Calibri';        // Windows
                  = 'Trebuchet MS';   // macOS
                  = 'Liberation Sans'; // Linux

REPORT_FONT_SERIF = 'Cambria';        // Windows
                  = 'Georgia';        // macOS
                  = 'Liberation Serif'; // Linux

REPORT_FONT_MONO  = 'Consolas';       // Windows
                  = 'Andale Mono';    // macOS
                  = 'Liberation Mono'; // Linux
```
