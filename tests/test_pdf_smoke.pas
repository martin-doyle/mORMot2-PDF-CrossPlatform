/// PDF smoke tests: document basics and tagged output
// - migrated to TSynTestCase framework for mORMot2 compatibility
// - drawn through TPdfDocument/TPdfCanvas (layer 1), so the suite runs on
// Delphi too (R-19); the tests of the TCanvas bridge itself need
// PDF_HASVCLCANVAS (test_defines.inc), set for every compiler since R-20
unit test_pdf_smoke;

interface

{$I mormot.defines.inc}
{$I test_defines.inc}

uses
  Classes,
  SysUtils,
  mormot.core.base,
  {$ifdef PDF_HASVCLCANVAS}
  {$ifdef OSWINDOWS}
  mormot.lib.uniscribe, // GdiScreenLogPixels
  {$endif OSWINDOWS}
  Types,                // TSize
  Graphics,             // TCanvas.Font
  mormot.pdf.canvas,    // TPdfDocumentVcl, TPdfVclCanvas
  {$endif PDF_HASVCLCANVAS}
  mormot.core.os,       // FileFromString
  mormot.core.test,
  mormot.core.text,     // FormatUtf8
  mormot.core.unicode,  // StringToUtf8
  {$ifndef NO_USE_PDFSECURITY}
  mormot.crypt.core,    // TAesCbc
  {$endif NO_USE_PDFSECURITY}
  mormot.lib.core,      // FontShaper
  mormot.pdf,        // TPdfDocument, TPdfCanvas
  test_pdf_cff,         // SwapInFakeFace
  test_pdf_crossplatform, // the test fonts
  test_pdf_subset;      // DrawUtf8Text

type
  /// PDF smoke test cases
  TPdfSmokeTests = class(TSynTestCase)
  published
    procedure TestPdfCreation;
    procedure TestPdfMetadata;
    procedure TestPdfMultiplePages;
    procedure TestPdfDifferentSizes;
    {$ifdef PDF_HASVCLCANVAS}
    procedure TestVclCanvasTextMetrics;
    procedure TestVclCanvasUtf8Text;
    procedure TestVclCanvasUnknownFace;
    procedure TestVclCanvasThroughTCanvas;
    procedure TestVclCanvasScreenLogPixels;
    /// a line after text on a new page writes the pen width
    procedure TestVclCanvasPenAfterText;
    /// the bridge selects its font again after a layer 1 font change
    procedure TestVclCanvasFontAfterPdfCanvas;
    /// a change of Font.Charset alone selects the font of that charset
    procedure TestVclCanvasFontCharset;
    /// a symbol face is measured as the face it is drawn with
    procedure TestMeasurerSymbolFace;
    /// the bridge's Ellipse fills the box Rectangle fills with the same corners
    procedure TestVclCanvasEllipseBox;
    /// the bridge flips Y against the page being drawn: one made landscape
    // after AddPage, or a default changed after it
    procedure TestVclCanvasPageHeight;
    /// a hollow brush with a null pen draws nothing, a null pen no polyline
    procedure TestVclCanvasClearPenBrush;
    /// FillRect leaves the caller's pen and brush styles as they were
    procedure TestVclCanvasFillRectKeepsStyles;
    /// text in a font of negative Size (a positive Height) sits as with the positive one
    procedure TestVclCanvasNegativeFontSize;
    /// a dashed or dotted pen draws its pattern, a solid one after it none
    procedure TestVclCanvasPenStyles;
    {$ifndef NO_USE_PDFSECURITY}
    procedure TestVclCanvasEncryption;
    {$endif NO_USE_PDFSECURITY}
    {$endif PDF_HASVCLCANVAS}
    procedure TestTaggedAltTextIsPdfString;
    /// a text string with U+00A0 or U+00AD is written as UTF-16: as a
    // literal its bytes would read as other characters in PDFDocEncoding
    procedure TestTextStringNbspAsUtf16;
    /// the /URI of a link is 7-bit ASCII: a character beyond it percent
    // encoded as its UTF-8 bytes (ISO 32000-1 12.6.4.7, RFC 3986)
    procedure TestHyperLinkUriAscii;
    /// the name of a Do operator is escaped as the /XObject key it names
    procedure TestXObjectNameEscaped;
    /// an outline /Count counts the entries visible below: none of a closed
    // entry, which is negative, the number it would show opened
    procedure TestOutlineCountVisible;
    /// UseOutlines set after the constructor creates the outline root too
    procedure TestUseOutlinesAfterCreate;
    /// the parent tree of a large tagged document is built in linear time
    procedure TestParentTreeLinear;
    procedure TestTaggedImpliesEmbeddedFonts;
    procedure TestTaggedAfterAddPageRaises;
    /// DefaultLanguage changed after the first tagged page reaches the catalog
    procedure TestLanguageAfterAddPage;
    procedure TestTaggedStreamedMetadata;
    procedure TestTaggedPdfA;
    procedure TestTaggedDecorationIsArtifact;
    procedure TestTaggedArtifactMisuseRaises;
    procedure TestTaggedLink;
    /// AddPage and SetPage raise inside an open struct region, artifact or
    // layer; a struct container may stay open
    procedure TestPageChangeInOpenContentRaises;
    /// struct tags on the canvas of a form XObject raise: its MCIDs would
    // be filed under a page
    procedure TestStructInFormRaises;
    /// RoundRect keeps a corner larger than the box inside it
    procedure TestRoundRectCornerClamped;
    /// a form is drawn with the default text state its canvas assumed,
    // whatever Tc, Tw, Tz and TL the page has set
    procedure TestFormTextStateDefault;
    {$ifdef PDF_HASVCLCANVAS}
    procedure TestLineToWritesCompletePath;
    {$endif PDF_HASVCLCANVAS}
    procedure TestTaggedTableRowGroups;
    /// a Table on one page carries its /BBox layout attribute, one across
    // two pages none (ISO 32000-1 Table 344)
    procedure TestTaggedTableBBox;
    /// a Figure's /BBox is widened by the line width GRestore brings back
    procedure TestFigureBBoxAfterGRestore;
    procedure TestTaggedUnicode;
    procedure TestShapingSwitch;
    procedure TestShapedAfterFallback;
    procedure TestPlainFallback;
    /// PDF/UA without PDF/A refuses .notdef as PDF/A does
    procedure TestTaggedNotdef;
    /// a shaped glyph of /W 0 drawn with the shaper's advance through TJ
    procedure TestShapedZeroWidthGlyph;
    /// a text ending on a fallback glyph leaves the page font as it was
    procedure TestFallbackFontRestored;
    /// a page left with a Tf owed after Q owes it again after SetPage
    procedure TestSetPageReselectsFont;
    /// fallback text in a form XObject drawn before the first page
    procedure TestFormFallback;
    /// a face whose only cmap is (0,3) draws its WinAnsi text as glyphs
    procedure TestUnicodeOnlyCmap;
    /// a face whose only cmap is (3,10) format 12 is read, and drawn by glyph
    procedure TestFormat12Cmap;
    procedure TestShapedFallback;
    procedure TestShapedRunOutcomeUnset;
    procedure TestZeroRealIsWritten;
    /// ConcatToCTM writes an exact 0 as '0', whatever the compiler
    procedure TestZeroInMatrix;
    /// SetTextRise writes a negative rise, as a subscript needs
    procedure TestTextRiseNegative;
    /// SetFillAlpha and SetStrokeAlpha raise the header to PDF 1.4
    procedure TestAlphaNeedsPdf14;
    /// a backspace in a string is written as \b, the escape PDF defines
    procedure TestEscapeBackspace;
    {$ifndef NO_USE_PDFSECURITY}
    /// an encrypted text string holds its BOM and UTF-16BE, all encrypted
    procedure TestEncryptedUnicodeString;
    /// AddUnicodeHex writes the hex of a content stream: never encrypted
    procedure TestUnicodeHexNotEncrypted;
    /// elAES_256 writes the R=6 handler: both passwords unwrap the file key,
    // strings, streams and /Perms decrypt with it
    procedure TestEncryptionAES256;
    /// the AES-128 IVs do not follow SharedRandom, a predictable generator
    procedure TestAES128IVNotPredictable;
    /// a stream whose encrypted size passes 2 GiB raises EPdfInvalidOperation
    procedure TestEncryptedStreamPast2GiBRaises;
    /// a freed RC4 or AES-128 handler leaves no file key in memory
    procedure TestEncryptionKeyWiped;
    /// AES encrypts an empty string and an empty stream too: an IV and one
    // padding block, 32 bytes (ISO 32000-1 7.6.2)
    procedure TestAesEmptyStringAndStream;
    {$endif NO_USE_PDFSECURITY}
    /// the float writers write PDF numbers: no Inf or NaN, no exponent
    procedure TestWriterRealNumbers;
    /// a WinAnsi ToUnicode CMap holds at most 100 entries per bfchar block
    procedure TestWinAnsiToUnicodeBlocks;
    /// an outline entry refused before the first page leaves the document sound
    procedure TestOutlineBeforePage;
    /// the default /CreationDate and /ModDate are UTC, as their 'Z' says
    procedure TestDefaultDatesUtc;
    /// a Tz outside 10..300 is measured as written, and not skipped after
    procedure TestHorizontalScalingAsWritten;
    /// a destination's unset (negative) Left or Top is written as null
    procedure TestDestinationNull;
    /// AddTrueTypeFont keeps the fallback font it sorts past
    procedure TestAddFontKeepsFallback;
    /// AddTrueTypeFont keeps the fonts created before it usable
    procedure TestAddFontKeepsCreatedFonts;
    /// AddTrueTypeFont keeps the face a raster font was resolved to
    procedure TestAddFontKeepsRasterFont;
    /// /BaseFont is the PostScript name of the face (ISO 32000-1 9.6.3)
    procedure TestBaseFontPostScriptName;
    /// a raster font asked for as fixed-width is resolved as such
    procedure TestRasterFontFixedWidth;
    /// a raster font follows a change of the fallback font
    procedure TestRasterFontFollowsFallback;
    /// a face without an English PostScript name keeps its family name
    procedure TestPostScriptNameFallback;
    /// switching PDF/A off renews the document, its metadata stream included
    procedure TestNewDocDropsMetadata;
    /// with a glyf face, a space between two ideographs leaves the glyph
    // string: it is drawn as WinAnsi code 32, where Tw applies
    procedure TestGlyfSpaceLeavesGlyphRun;
    {$ifndef NO_USE_PDFSECURITY}
    /// an encrypted document renewed by NewDoc saves with its /Encrypt
    procedure TestNewDocKeepsEncryption;
    /// /Length appears in an RC4 /Encrypt dictionary only beside /V 2
    procedure TestRC4LengthOnlyV2;
    /// a document renewed by NewDoc encrypts with its own RC4 object keys
    procedure TestNewDocRenewsObjectKeys;
    /// Tagged refuses an encryption that keeps assistive technology out
    procedure TestTaggedEncryptionNeedsAccessibility;
    /// PdfA refused on an encrypted document leaves the document as it was
    procedure TestPdfAOnEncryptedKeepsDocument;
    {$endif NO_USE_PDFSECURITY}
    /// NewDoc ends a direct save left open
    procedure TestNewDocEndsDirectSave;
    /// a second save of one document raises: its objects carry the offsets
    // of the first, which wrote them
    procedure TestSecondSaveRaises;
    /// SaveToFile raises what SaveToStream raises and leaves no file
    procedure TestSaveToFileRaises;
    /// an offset past 2 GiB raises: the 32-bit offsets would wrap
    procedure TestOffsetPast2GiBRaises;
    /// NewDoc closes an artifact left open on the freed page
    procedure TestNewDocClosesArtifact;
    /// the catalog getters read what the setters wrote
    procedure TestCatalogGetters;
    /// a JPEG's colour space follows its components; a non-JPEG is refused
    procedure TestJpegColorSpace;
    /// a glyph that advances by 0 measures 0
    procedure TestZeroAdvanceMeasured;
    /// FileFormat never goes below what the document's features need
    procedure TestFileFormatFloor;
    /// a version needed after the header is written goes to the catalog
    procedure TestFileFormatAfterHeader;
    /// PDF/A-1 gets an xref table, whatever version the features ask for
    procedure TestPdfA1XrefTable;
    /// a PdfString of a UTF-8 document is drawn and measured as its characters
    procedure TestUtf8CodePageText;
    /// /CIDToGIDMap only beside the program it maps into
    procedure TestCidToGidMapEmbeddedOnly;
    /// a used Type0 font embeds its program: Identity-H needs it
    procedure TestType0EmbedsProgram;
    /// a fallback face only measured, never drawn, does not fail the save
    procedure TestMeasuredFallbackSaves;
    /// a standard 14 font has none of FirstChar, LastChar, Widths and
    // FontDescriptor, and is measured with its widths all the same
    procedure TestStandardFontsNoMetricKeys;
    /// MeasureText counts the bytes of the characters that fit
    procedure TestMeasureTextCount;
    /// a PdfString of any code page is measured as it is drawn
    procedure TestCodePageTextWidth;
    /// a document of a Chinese, Japanese, Korean or Thai code page draws with
    // the font asked for
    procedure TestCodePageFontKept;
    /// the default fallback font of such a document has its characters
    procedure TestFallbackOfCharset;
    /// a font is found by its name in another language
    procedure TestFontNameOtherLanguage;
    /// MultilineTextRect wraps the text of each code page
    procedure TestMultilineTextCodePage;
  private
    procedure CheckNoSimpleCmap(const aFamily, aCmap: RawUtf8);
  end;

implementation

const
  /// the TCanvas bridge maps 96 DPI pixels to PDF points
  PX = 72 / 96;
  /// default page height (A4) - PDF points count from the bottom
  PAGE_H = 842;

{ select the platform sans font, as the tagged font mode embeds it }
procedure UseSansFont(PDF: TPdfDocument; ASize: single = 12);
var
  sans, serif, mono: string;
begin
  GetPdfFonts(true, sans, serif, mono);
  PDF.Canvas.SetFont(StringToUtf8(sans), ASize, [], PDF_DEFAULT_CHARSET);
end;

{ a stroked rectangle given in bridge pixels (Y from the top), with the
  0.75 pt pen of a 1 px TCanvas pen }
procedure StrokeRectPx(PDF: TPdfDocument; X1, Y1, X2, Y2: integer);
begin
  PDF.Canvas.SetLineWidth(PX);
  PDF.Canvas.Rectangle(X1 * PX, PAGE_H - Y2 * PX, (X2 - X1) * PX, (Y2 - Y1) * PX);
  PDF.Canvas.Stroke;
end;

function StreamToRaw(Stream: TMemoryStream): RawByteString;
begin
  SetLength(result, Stream.Size);
  Stream.Position := 0;
  Stream.Read(pointer(result)^, Stream.Size);
end;

// count the ISO 32000-1 8.2 violations in an uncompressed PDF without text:
// a graphics state operator inside a path object, or an 'l' without a
// current point (ROADMAP B-12)
function PathOrderViolations(const s: RawByteString): integer;
const
  CONSTRUCT: array[0..6] of RawByteString = ('m', 're', 'l', 'c', 'v', 'y', 'h');
  PAINT: array[0..10] of RawByteString = ('S', 's', 'f', 'F', 'f*', 'B', 'B*',
    'b', 'b*', 'n', 'W n');
  STATE: array[0..12] of RawByteString = ('RG', 'rg', 'G', 'g', 'K', 'k', 'w',
    'J', 'j', 'M', 'd', 'gs', 'CS');
var
  lines: TStringList;
  i, sp: integer;
  line, op: RawByteString;
  inPath: boolean;

  function IsOp(const ops: array of RawByteString): boolean;
  var
    k: integer;
  begin
    result := true;
    for k := 0 to high(ops) do
      if op = ops[k] then
        exit;
    result := false;
  end;

begin
  result := 0;
  inPath := false;
  lines := TStringList.Create;
  try
    lines.Text := string(s);
    for i := 0 to lines.Count - 1 do
    begin
      line := RawByteString(SysUtils.Trim(lines[i]));
      sp := length(line);
      while (sp > 0) and (line[sp] <> ' ') do
        dec(sp);
      op := copy(line, sp + 1, maxInt);
      if IsOp(CONSTRUCT) then
      begin
        if (op = 'l') and not inPath then
          inc(result); // no current point: the previous path was painted
        if op <> 'h' then
          inPath := true;
      end
      else if IsOp(PAINT) then
        inPath := false
      else if inPath and IsOp(STATE) then
        inc(result);
    end;
  finally
    lines.Free;
  end;
end;

function CountMoveTo(const s: RawByteString): integer;
var
  p: integer;
begin
  result := 0;
  p := Pos(RawByteString(' m'#10), s);
  while p > 0 do
  begin
    inc(result);
    p := PosEx(RawByteString(' m'#10), s, p + 1);
  end;
end;

{$ifdef PDF_HASVCLCANVAS}
// a face no backend resolves: the bridge measures through its own DC - a
// provider without the face, as a name alone may be substituted
procedure TPdfSmokeTests.TestVclCanvasUnknownFace;
var
  PDF: TPdfDocumentVcl;
  previous: IFontProvider;
  e: TSize;
begin
  previous := SwapInFakeFace(nil);
  PDF := nil;
  try
    PDF := TPdfDocumentVcl.Create(false, 0, pdfaNone);
    PDF.EmbeddedTTF := true;
    PDF.AddPage;
    PDF.VclCanvas.Font.Name := FAKE_FACE;
    PDF.VclCanvas.Font.Size := 12;
    e := PDF.VclCanvas.TextExtent('Hello');
    Check(e.cx > 0, 'a width');
    Check(e.cy > 0, 'a height');
    CheckEqual(PDF.VclCanvas.TextWidth('Hello'), e.cx, 'TextWidth');
    CheckEqual(PDF.VclCanvas.TextHeight('Hello'), e.cy, 'TextHeight');
  finally
    PDF.Free;
    FontProvider := previous;
  end;
end;

// the bridge stands for the screen: its resolution on Windows, 96 elsewhere
procedure TPdfSmokeTests.TestVclCanvasScreenLogPixels;
var
  PDF: TPdfDocumentVcl;
begin
  PDF := TPdfDocumentVcl.Create(false, 0, pdfaNone);
  try
    {$ifdef OSWINDOWS}
    CheckEqual(PDF.ScreenLogPixels, GdiScreenLogPixels, 'the screen');
    {$else}
    CheckEqual(PDF.ScreenLogPixels, 96, '96');
    {$endif OSWINDOWS}
  finally
    PDF.Free;
  end;
end;

// FPC's TCanvas has virtual drawing methods, which the bridge overrides;
// Delphi's are static or reintroduced: a TCanvas reference writes nothing.
// FillRect is reintroduced on FPC as well: the rectangle count stays 1
procedure TPdfSmokeTests.TestVclCanvasThroughTCanvas;
var
  PDF: TPdfDocumentVcl;
  c: TCanvas;
  Stream: TMemoryStream;
  s: RawByteString;
begin
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocumentVcl.Create(false, 0, pdfaNone);
    try
      PDF.CompressionMethod := cmNone;
      PDF.StandardFontsReplace := true;
      PDF.AddPage;
      c := PDF.VclCanvas;
      PDF.VclCanvas.Font.Name := 'Helvetica';
      c.TextOut(40, 40, 'Through TCanvas');
      c.Rectangle(40, 80, 140, 120);
      // reintroduced on every compiler: not the bridge's - Windows only, on
      // GTK2 the call prints a Gdk-CRITICAL warning in the test run
      {$ifdef MSWINDOWS}
      c.FillRect(c.ClipRect);
      {$endif MSWINDOWS}
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    s := StreamToRaw(Stream);
    {$ifdef FPC}
    Check(PosEx('(Through TCanvas) Tj', s) > 0, 'the text');
    CheckEqual(CountOccurrences(' re'#10, s), 1, 'the rectangle');
    {$else}
    Check(PosEx('Through TCanvas', s) = 0, 'no text: the bridge was bypassed');
    CheckEqual(CountOccurrences(' re'#10, s), 0, 'no rectangle');
    {$endif FPC}
  finally
    Stream.Free;
  end;
end;
{$endif PDF_HASVCLCANVAS}

{$ifdef PDF_HASVCLCANVAS}
{$ifndef NO_USE_PDFSECURITY}
// TPdfDocumentVcl.Create has the AEncryption of TPdfDocument.Create: the bridge
// sees USE_PDFSECURITY through mormot.pdf.defines.inc
procedure TPdfSmokeTests.TestVclCanvasEncryption;

  function Build(Encryption: TPdfEncryption): RawByteString;
  var
    PDF: TPdfDocumentVcl;
    Stream: TMemoryStream;
  begin
    Stream := TMemoryStream.Create;
    try
      PDF := TPdfDocumentVcl.Create(false, 0, pdfaNone, Encryption);
      try
        PDF.CompressionMethod := cmNone;
        PDF.StandardFontsReplace := true;
        PDF.AddPage;
        PDF.VclCanvas.Font.Name := 'Helvetica';
        PDF.VclCanvas.TextOut(40, 40, 'Plain words');
        PDF.SaveToStream(Stream);
      finally
        PDF.Free;
      end;
      result := StreamToRaw(Stream);
    finally
      Stream.Free;
    end;
  end;

var
  s: RawByteString;
begin
  // the control: without encryption the text is there to hide
  s := Build(nil);
  Check(PosEx('(Plain words) Tj', s) > 0, 'the text drawn');
  s := Build(TPdfEncryption.New(elRC4_128, '', 'owner', PDF_PERMISSION_ALL));
  Check(PosEx('/Encrypt', s) > 0, 'an /Encrypt dictionary');
  Check(PosEx('Plain words', s) = 0, 'the text is encrypted');
end;
{$endif NO_USE_PDFSECURITY}
{$endif PDF_HASVCLCANVAS}

procedure TPdfSmokeTests.TestPageChangeInOpenContentRaises;
var
  PDF: TPdfDocument;
  grp: TPdfOptionalContentGroup;
  step: integer;
  raised: boolean;
begin
  for step := 0 to 3 do
  begin
    PDF := TPdfDocument.Create(false, 0, pdfaNone);
    try
      PDF.UseOptionalContent := true;
      PDF.Tagged := true;
      PDF.AddPage;
      grp := PDF.CreateOptionalContentGroup(nil, 'Layer', true);
      case step of
        0, 3:
          PDF.Canvas.BeginStructContent(psrP);
        1:
          PDF.Canvas.BeginArtifact;
      else
        PDF.Canvas.BeginMarkedContent(grp);
      end;
      raised := false;
      try
        if step = 3 then
          PDF.Canvas.SetPage(TPdfPage(PDF.RawPages.List[0]))
        else
          PDF.AddPage;
      except
        on EPdfInvalidOperation do
          raised := true;
      end;
      Check(raised, 'a page change inside an open region raises');
      CheckEqual(PDF.RawPages.Count, 1, 'and adds no page');
      case step of
        0, 3:
          PDF.Canvas.EndStructContent;
        1:
          PDF.Canvas.EndArtifact;
      else
        PDF.Canvas.EndMarkedContent;
      end;
      PDF.AddPage; // closed: the page change goes through
      CheckEqual(PDF.RawPages.Count, 2, 'once the region is closed');
    finally
      PDF.Free;
    end;
  end;
  { NewDoc after a refused page change starts with nothing open }
  PDF := TPdfDocument.Create(false, 0, pdfaNone);
  try
    PDF.UseOptionalContent := true;
    PDF.AddPage;
    PDF.Canvas.BeginMarkedContent(nil);
    try
      PDF.AddPage;
    except
      on EPdfInvalidOperation do ;
    end;
    PDF.NewDoc;
    PDF.AddPage;
    PDF.AddPage;
    CheckEqual(PDF.RawPages.Count, 2, 'two pages after NewDoc');
  finally
    PDF.Free;
  end;
  { a struct container owns no region: it may stay open across pages, and
    so may a suspended region, continued on the next page }
  PDF := TPdfDocument.Create(false, 0, pdfaNone);
  try
    PDF.Tagged := true;
    PDF.AddPage;
    PDF.Canvas.BeginStructContent(psrTable);
    PDF.AddPage;
    PDF.Canvas.EndStructContent;
    CheckEqual(PDF.RawPages.Count, 2, 'a container across a page break');
    PDF.Canvas.BeginStructContent(psrP);
    PDF.Canvas.SuspendStructContent;
    PDF.AddPage;
    PDF.Canvas.ContinueStructContent;
    PDF.Canvas.EndStructContent;
    CheckEqual(PDF.RawPages.Count, 3, 'a suspended region across a page break');
  finally
    PDF.Free;
  end;
end;

procedure TPdfSmokeTests.TestStructInFormRaises;
var
  PDF: TPdfDocument;
  form: TPdfFormWithCanvas;
  step: integer;
  raised: boolean;
begin
  PDF := TPdfDocument.Create(false, 0, pdfaNone);
  try
    PDF.Tagged := true;
    PDF.AddPage;
    { the page canvas tags as before: element 0 }
    PDF.Canvas.BeginStructContent(psrP);
    PDF.Canvas.EndStructContent;
    Check(true, 'struct content on the page canvas');
    form := TPdfFormWithCanvas.Create(PDF, 200, 100);
    PDF.AddXObject('FormT', form); // owned by the document from here
    for step := 0 to 3 do
    begin
      raised := false;
      try
        case step of
          0:
            form.Canvas.BeginStructContent(psrP);
          1:
            form.Canvas.BeginStructGroup(psrP);
          2:
            form.Canvas.ContinueStructContent;
        else
          form.Canvas.ResumeStructContent(0, true);
        end;
      except
        on EPdfInvalidOperation do
          raised := true;
      end;
      Check(raised, 'struct content refused on a form canvas');
    end;
  finally
    PDF.Free;
  end;
end;

// the uncompressed bytes of a page that draws a form - Spacing 0: at the
// defaults, 1: after Tc 2, Tw 10, Tz 80 and TL 12, 2: after Tz 80 alone -
// through DrawXObjectEx when Clipped; Tc 2 and Tc 0 are set after it
function FormOnPage(Spacing: integer; Clipped: boolean): RawByteString;
var
  PDF: TPdfDocument;
  form: TPdfFormWithCanvas;
  Stream: TMemoryStream;
begin
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, 0, pdfaNone);
    try
      PDF.CompressionMethod := cmNone;
      PDF.AddPage;
      form := TPdfFormWithCanvas.Create(PDF, 200, 100);
      form.Canvas.Rectangle(10, 10, 50, 20);
      form.Canvas.Fill;
      form.CloseCanvas;
      PDF.AddXObject('F', form);
      if Spacing = 1 then
      begin
        PDF.Canvas.SetCharSpace(2);
        PDF.Canvas.SetWordSpace(10);
        PDF.Canvas.SetLeading(12);
      end;
      if Spacing <> 0 then
        PDF.Canvas.SetHorizontalScaling(80);
      if Clipped then
        PDF.Canvas.DrawXObjectEx(40, 600, 1, 1, 40, 600, 1, 1, 'F')
      else
        PDF.Canvas.DrawXObject(40, 600, 1, 1, 'F');
      // after Q the cache holds the page's own values again
      PDF.Canvas.SetCharSpace(2);
      PDF.Canvas.SetCharSpace(0);
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    result := StreamToRaw(Stream);
  finally
    Stream.Free;
  end;
end;

procedure TPdfSmokeTests.TestFormTextStateDefault;
const
  ALL = '0 Tc'#10'0 Tw'#10'100 Tz'#10'0 TL'#10;
var
  s: RawByteString;
  p: integer;
  clipped: boolean;
begin
  for clipped := false to true do
  begin
    s := FormOnPage(1, clipped);
    p := PosEx(ALL, s);
    Check(p > 0, 'the four defaults before the form');
    Check(PosEx(' cm'#10'/F Do'#10'Q'#10, s, p) > p, 'then cm, Do and Q');
    CheckEqual(CountOccurrences('2 Tc'#10, s), 1,
      'Tc 2 after Q: already the cached value');
    Check(PosEx('Q'#10'0 Tc'#10, s) > 0, 'Tc 0 after Q: written');
    s := FormOnPage(2, clipped);
    Check(PosEx('100 Tz'#10, s) > 0, 'Tz alone reset');
    Check((PosEx('0 Tw'#10, s) = 0) and
          (PosEx('0 TL'#10, s) = 0), 'and nothing else');
    s := FormOnPage(0, clipped);
    Check(PosEx('Tw'#10, s) = 0, 'nothing at the defaults: Tw');
    Check(PosEx('Tz'#10, s) = 0, 'Tz');
    Check(PosEx('TL'#10, s) = 0, 'TL');
    CheckEqual(CountOccurrences('0 Tc'#10, s), 1,
      'Tc: only the one set back after the form');
  end;
end;

procedure TPdfSmokeTests.TestRoundRectCornerClamped;
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  s, line: RawByteString;
  p, e, q, code, ops, outside: integer;
  v: double;
begin
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, 0, pdfaNone);
    try
      PDF.CompressionMethod := cmNone;
      PDF.AddPage;
      { a 10 pt box with a 40 pt corner: as layer 1 and the bridge pass it,
        and with y reversed and a negative cy, as EMF does }
      PDF.Canvas.RoundRect(100, 100, 110, 110, 40, 40);
      PDF.Canvas.Stroke;
      PDF.Canvas.RoundRect(100, 110, 110, 100, 40, -40);
      PDF.Canvas.Stroke;
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    s := StreamToRaw(Stream);
  finally
    Stream.Free;
  end;
  { every operand of the m, l and c operators lies inside the box }
  ops := 0;
  outside := 0;
  p := 1;
  while p <= length(s) do
  begin
    e := PosEx(#10, s, p);
    if e = 0 then
      e := length(s) + 1;
    line := copy(s, p, e - p);
    p := e + 1;
    if (length(line) > 2) and
       (line[length(line) - 1] = ' ') and
       (line[length(line)] in ['m', 'l', 'c']) then
    begin
      inc(ops);
      line := copy(line, 1, length(line) - 1);
      q := 1;
      while q < length(line) do
      begin
        e := PosEx(' ', line, q);
        Val(string(copy(line, q, e - q)), v, code);
        if (code = 0) and
           ((v < 99.999) or (v > 110.001)) then
          inc(outside);
        q := e + 1;
      end;
    end;
  end;
  Check(ops >= 10, 'both paths written');
  CheckEqual(outside, 0, 'every point of the corners inside the box');
end;

{$ifdef PDF_HASVCLCANVAS} // SyncPen of the TCanvas bridge (R-20)
procedure TPdfSmokeTests.TestLineToWritesCompletePath;
var
  PDF: TPdfDocumentVcl;
  Stream: TMemoryStream;
  s: RawByteString;
  tagged: boolean;
begin
  for tagged := false to true do
  begin
    Stream := TMemoryStream.Create;
    try
      PDF := TPdfDocumentVcl.Create(false, 0, pdfaNone);
      try
        PDF.CompressionMethod := cmNone;
        PDF.Tagged := tagged;
        PDF.AddPage;
        { the pdf_demo pattern: pen set, then MoveTo + LineTo - SyncPen used
          to write RG/w between the m and the l (PAC: "Operator 'RG' not
          allowed in this current state") }
        PDF.VclCanvas.Pen.Color := clNavy;
        PDF.VclCanvas.Pen.Width := 2;
        PDF.VclCanvas.MoveTo(10, 10);
        PDF.VclCanvas.LineTo(200, 10);
        { a connected line whose pen changes half way: each segment needs
          its own m, the old code wrote a bare l after the first S }
        PDF.VclCanvas.MoveTo(10, 50);
        PDF.VclCanvas.LineTo(200, 50);
        PDF.VclCanvas.Pen.Width := 4;
        PDF.VclCanvas.LineTo(200, 150);
        { with psClear nothing is drawn, and no path is left open }
        PDF.VclCanvas.Pen.Style := psClear;
        PDF.VclCanvas.MoveTo(10, 200);
        PDF.VclCanvas.LineTo(200, 200);
        PDF.SaveToStream(Stream);
      finally
        PDF.Free;
      end;
      s := StreamToRaw(Stream);
      CheckEqual(0, PathOrderViolations(s),
        'no state operator inside a path, no l without a current point');
      CheckEqual(3, CountMoveTo(s),
        'one m per drawn segment, none for the psClear line');
    finally
      Stream.Free;
    end;
  end;
end;
{$endif PDF_HASVCLCANVAS}

procedure TPdfSmokeTests.TestTaggedStreamedMetadata;
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  s: RawByteString;
begin
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, 0, pdfaNone);
    try
      PDF.CompressionMethod := cmNone;
      PDF.Tagged := true;
      PDF.Info.Title := 'R&D <Plan>';
      { streamed page by page, as TGDIPages.ExportPdfStream does: the metadata
        stream only comes to exist on the first AddPage, after the Begin call
        which used to fill it - PAC: "PDF/UA identifier missing" (B-8) }
      PDF.SaveToStreamDirectBegin(Stream);
      PDF.AddPage;
      PDF.Canvas.BeginStructContent(psrP);
      UseSansFont(PDF);
      DrawUtf8Text(PDF, 20 * PX, PAGE_H - 20 * PX, 'Hello');
      PDF.Canvas.EndStructContent;
      PDF.SaveToStreamDirectPageFlush;
      PDF.SaveToStreamDirectEnd;
    finally
      PDF.Free;
    end;
    s := StreamToRaw(Stream);
    Check(Pos(RawByteString('<pdfuaid:part>1</pdfuaid:part>'), s) > 0,
      'XMP carries the PDF/UA identifier');
    Check(Pos(RawByteString('<rdf:li xml:lang="x-default">R&amp;D &lt;Plan&gt;</rdf:li>'), s) > 0,
      'XMP carries the title as escaped dc:title (B-10)');
    Check(Pos(RawByteString('/DisplayDocTitle true'), s) > 0,
      'viewer shows the title, not the file name (B-7)');
  finally
    Stream.Free;
  end;
end;

procedure TPdfSmokeTests.TestTaggedPdfA;
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  s: RawByteString;
begin
  Stream := TMemoryStream.Create;
  try
    { PDF/A used to set up its own direct StructTreeRoot and MarkInfo in
      NewDoc: the Tagged setup then skipped /Lang and DisplayDocTitle, and
      SerializeStructTree referenced the direct object from a second
      dictionary, so Free released it twice (R-17) }
    PDF := TPdfDocument.Create(false, 0, pdfa3B);
    try
      PDF.CompressionMethod := cmNone;
      PDF.Tagged := true;
      PDF.DefaultLanguage := 'en';
      PDF.Info.Title := 'Tagged PDF/A';
      PDF.AddPage;
      PDF.Canvas.BeginStructContent(psrP);
      UseSansFont(PDF);
      DrawUtf8Text(PDF, 20 * PX, PAGE_H - 20 * PX, 'Hello');
      PDF.Canvas.EndStructContent;
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    s := StreamToRaw(Stream);
    CheckEqual(CountOccurrences('/MarkInfo', s), 1, 'one MarkInfo in the catalog');
    CheckEqual(CountOccurrences('/Type/StructTreeRoot', s) +
      CountOccurrences('/Type /StructTreeRoot', s), 1, 'one StructTreeRoot');
    Check(Pos(RawByteString('/Lang'), s) > 0,
      'catalog carries the document language (PDF/UA-1 7.2)');
    Check(Pos(RawByteString('/DisplayDocTitle true'), s) > 0,
      'viewer shows the title (PDF/UA-1 7.1)');
    Check(Pos(RawByteString('<pdfaid:part>3</pdfaid:part>'), s) > 0,
      'XMP carries the PDF/A identifier');
    Check(Pos(RawByteString('<pdfuaid:part>1</pdfuaid:part>'), s) > 0,
      'XMP carries the PDF/UA identifier');
  finally
    Stream.Free;
  end;
end;

procedure TPdfSmokeTests.TestTaggedDecorationIsArtifact;
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  s: RawByteString;
  fig, emc, art, bb, code: integer;
  left: double;
begin
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, 0, pdfaNone);
    try
      PDF.CompressionMethod := cmNone;
      PDF.Tagged := true;
      PDF.AddPage;
      { a cell border drawn between two struct regions (B-9) }
      StrokeRectPx(PDF, 10, 10, 100, 30);
      PDF.Canvas.BeginStructContent(psrTable);
      PDF.Canvas.BeginStructContent(psrTR);
      PDF.Canvas.BeginStructContent(psrTH);
      UseSansFont(PDF);
      DrawUtf8Text(PDF, 12 * PX, PAGE_H - 12 * PX, 'Date');
      PDF.Canvas.EndStructContent;
      PDF.Canvas.EndStructContent;
      PDF.Canvas.EndStructContent;
      { a drawing inside a Figure is real content, not decoration }
      PDF.Canvas.BeginStructContent(psrFigure, 'Chart');
      StrokeRectPx(PDF, 10, 50, 100, 100);
      PDF.Canvas.EndStructContent;
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    s := StreamToRaw(Stream);
    Check(Pos(RawByteString('/Artifact BMC'), s) > 0,
      'a path outside any struct region is an artifact');
    fig := Pos(RawByteString('/Figure <<'), s);
    emc := PosEx(RawByteString('EMC'), s, fig);
    art := PosEx(RawByteString('/Artifact'), s, fig);
    Check((fig > 0) and (emc > fig) and
      ((art = 0) or (art > emc)),
      'a path inside a Figure region stays real content');
    Check(Pos(RawByteString('/A <</O/Table/Scope/Column>>'), s) > 0,
      'a TH names the column it heads (B-11)');
    { Rectangle(10, 50, 100, 100) px = 7.5..75 pt wide, widened by half the
      0.75 pt pen: PAC wants the bounding box of a one-page Figure (B-13) }
    Check(Pos(RawByteString('/O/Layout/BBox['), s) > 0,
      'the Figure carries its /BBox layout attribute');
    // the Figure's box: the one-page Table carries its own
    bb := PosEx(RawByteString('/BBox['), s, Pos(RawByteString('/S/Figure'), s));
    Val(string(copy(s, bb + 6, PosEx(RawByteString(' '), s, bb) - bb - 6)),
      left, code);
    Check((bb > 0) and (code = 0) and (abs(left - 7.125) < 0.01),
      'the /BBox starts at the left edge of the drawing minus half the pen');
  finally
    Stream.Free;
  end;
end;

procedure TPdfSmokeTests.TestTaggedLink;
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  s: RawByteString;
begin
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, 0, pdfaNone);
    try
      PDF.CompressionMethod := cmNone;
      PDF.Tagged := true;
      PDF.AddPage;
      UseSansFont(PDF);
      { P > Link: the text in the Link, the annotation created while it is
        open becomes its object reference (PDF/UA-1 7.18.5) }
      PDF.Canvas.BeginStructGroup(psrP);
      PDF.Canvas.BeginStructContent(psrLink);
      DrawUtf8Text(PDF, 72, PAGE_H - 72, 'info@example.com');
      PDF.CreateHyperLink(PdfRect(72, PAGE_H - 60, 180, PAGE_H - 75),
        'mailto:info@example.com');
      PDF.Canvas.EndStructContent;
      PDF.Canvas.EndStructContent;
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    s := StreamToRaw(Stream);
    Check(Pos(RawByteString('/S/Link'), s) > 0, 'a Link element');
    Check(Pos(RawByteString('/Type/OBJR'), s) > 0, 'with an object reference');
    Check(Pos(RawByteString('/StructParent 1'), s) > 0,
      'the annotation has the key after the page');
    Check(Pos(RawByteString('/ParentTreeNextKey 2'), s) > 0,
      'and the parent tree counts it');
    Check(Pos(RawByteString('/Tabs/S'), s) > 0, 'the page orders by structure');
    Check(Pos(RawByteString('/Contents(mailto:info@example.com)'), s) > 0,
      'the url is the description when none is given');
  finally
    Stream.Free;
  end;
end;

procedure TPdfSmokeTests.TestTaggedArtifactMisuseRaises;
var
  PDF: TPdfDocument;
  Raised: boolean;
begin
  PDF := TPdfDocument.Create(false, 0, pdfaNone);
  try
    PDF.Tagged := true;
    PDF.AddPage;
    Raised := false;
    try
      PDF.Canvas.EndArtifact;
    except
      on EPdfInvalidOperation do
        Raised := true;
    end;
    Check(Raised, 'EndArtifact without BeginArtifact');
    PDF.Canvas.BeginStructContent(psrP);
    Raised := false;
    try
      PDF.Canvas.BeginArtifact;
    except
      on EPdfInvalidOperation do
        Raised := true;
    end;
    Check(Raised, 'an artifact cannot open inside a struct region');
    PDF.Canvas.EndStructContent;
  finally
    PDF.Free;
  end;
end;

procedure TPdfSmokeTests.TestTaggedImpliesEmbeddedFonts;
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  s: RawByteString;
begin
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, 0, pdfaNone);
    try
      PDF.CompressionMethod := cmNone; // so the objects stay readable
      { PDF/UA needs embedded fonts with a Unicode round-trip, so Tagged picks
        the font mode itself - the caller must not have to (ROADMAP P-6) }
      PDF.Tagged := true;
      Check(PDF.EmbeddedTTF, 'Tagged turns embedding on');
      Check(not PDF.StandardFontsReplace, 'Tagged drops the base-14 Type1 mode');
      // a retain-GID subset keeps the round-trip, so Tagged may subset:
      // through FontSubsetter on POSIX (R-12), through CreateFontPackage
      // with a glyph keep list on Windows (R-15) - only a platform offering
      // neither falls back to the whole face
      Check(PDF.EmbeddedWholeTtf = not PdfCanSubsetRetainingGids,
        'Tagged embeds the whole face only without a retain-GID subsetter');
      PDF.AddPage;
      PDF.Canvas.BeginStructContent(psrP);
      UseSansFont(PDF, 12);
      DrawUtf8Text(PDF, 20 * PX, PAGE_H - 20 * PX, 'Hello');
      PDF.Canvas.EndStructContent;
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    SetLength(s, Stream.Size);
    Stream.Position := 0;
    Stream.Read(pointer(s)^, Stream.Size);
    Check(Pos(RawByteString('/FontFile2'), s) > 0,
      'the face is embedded (pdffonts: emb=yes)');
    { the Latin text above runs through the WinAnsi instance, whose ToUnicode
      CMap used to be written for PDF/A only - without it pdffonts says uni=no }
    Check(Pos(RawByteString('/ToUnicode'), s) > 0,
      'WinAnsi ToUnicode CMap (pdffonts: uni=yes)');
  finally
    Stream.Free;
  end;
end;

procedure TPdfSmokeTests.TestLanguageAfterAddPage;
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  s: RawByteString;
  pass: integer;
begin
  Check(EnsureTestFonts, 'the test fonts registered');
  for pass := 0 to 1 do
  begin
    Stream := TMemoryStream.Create;
    try
      PDF := TPdfDocument.Create(false, 0, pdfaNone);
      try
        PDF.CompressionMethod := cmNone;
        PDF.Tagged := true;
        PDF.DefaultLanguage := 'fr';
        PDF.AddPage; // writes /Lang (fr)
        if pass = 0 then
          PDF.DefaultLanguage := 'de'
        else
          PDF.DefaultLanguage := '';
        PDF.Canvas.BeginStructContent(psrP);
        PDF.Canvas.SetFont(TEST_SANS, 12, [], TEST_FONT_CHARSET);
        DrawUtf8Text(PDF, 40, 700, 'Sprache');
        PDF.Canvas.EndStructContent;
        PDF.SaveToStream(Stream);
      finally
        PDF.Free;
      end;
      s := StreamToRaw(Stream);
      if pass = 0 then
        Check(PosEx('/Lang(de)', s) + PosEx('/Lang (de)', s) > 0,
          'the last language in the catalog')
      else
        Check(PosEx('/Lang', s) = 0, 'an empty language: no /Lang');
      Check(PosEx('(fr)', s) = 0, 'not the one of the first page');
    finally
      Stream.Free;
    end;
  end;
end;

procedure TPdfSmokeTests.TestTaggedAfterAddPageRaises;
var
  PDF: TPdfDocument;
  Raised, whole: boolean;
begin
  PDF := TPdfDocument.Create(false, 0, pdfaNone);
  try
    PDF.AddPage;
    Raised := false;
    try
      { too late: the page was measured with the other font mode }
      PDF.Tagged := true;
    except
      on E: Exception do
        Raised := true;
    end;
    Check(Raised, 'Tagged after AddPage is refused');
    Check(not PDF.Tagged, 'and leaves the document untagged');
  finally
    PDF.Free;
  end;
  { switched off, the tagged page kept /MarkInfo and an open BDC without
    the structure tree }
  PDF := TPdfDocument.Create(false, 0, pdfaNone);
  try
    PDF.Tagged := true;
    PDF.AddPage;
    PDF.Canvas.BeginStructContent(psrP);
    Raised := false;
    try
      PDF.Tagged := false;
    except
      on E: Exception do
        Raised := true;
    end;
    Check(Raised, 'untagging after AddPage is refused');
    Check(PDF.Tagged, 'and leaves the document tagged');
    PDF.Tagged := true; // the same value again is allowed
    PDF.Canvas.EndStructContent;
  finally
    PDF.Free;
  end;
  { the same value again after AddPage changed the font flags set since }
  PDF := TPdfDocument.Create(false, 0, pdfaNone);
  try
    PDF.Tagged := true;
    // the opposite of what Tagged chose, whether a subsetter is loaded or not
    whole := not PDF.EmbeddedWholeTtf;
    PDF.EmbeddedWholeTtf := whole;
    PDF.AddPage;
    PDF.Tagged := true;
    Check(PDF.EmbeddedWholeTtf = whole, 'EmbeddedWholeTtf kept');
  finally
    PDF.Free;
  end;
end;

procedure TPdfSmokeTests.TestTaggedAltTextIsPdfString;
const
  // the characters a PDF string literal has to escape
  ALT = 'Chart (2026): 50% \ up';
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  s: RawByteString;
begin
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, 0, pdfaNone);
    try
      PDF.CompressionMethod := cmNone; // so the content stream stays readable
      PDF.Tagged := true;
      PDF.DefaultLanguage := 'en';
      PDF.AddPage;
      PDF.Canvas.BeginStructContent(psrFigure, ALT);
      StrokeRectPx(PDF, 10, 10, 100, 100);
      PDF.Canvas.EndStructContent;
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    SetLength(s, Stream.Size);
    Stream.Position := 0;
    Stream.Read(pointer(s)^, Stream.Size);
    { /Alt holds a PDF string: written as a literal one, it needs its
      parenthesis and escaping (ISO 32000-1 7.3.4.2), or the marked-content
      dictionary is not valid (ROADMAP B-6) }
    Check(Pos(RawByteString('/Alt (Chart \(2026\): 50% \\ up)'), s) > 0,
      'escaped /Alt string in the content stream');
    Check(Pos(RawByteString('/Alt ' + ALT), s) = 0, 'no bare /Alt text');
  finally
    Stream.Free;
  end;
end;

procedure TPdfSmokeTests.TestTextStringNbspAsUtf16;
const
  // 'Rechnung', U+00A0, '1' - and 'Bild', U+00AD, '2'
  TITLE: RawUtf8 = {$ifdef HASCODEPAGE}
    'Rechnung'#$00A0'1' {$else} 'Rechnung'#$C2#$A0'1' {$endif};
  ALT: RawUtf8 = {$ifdef HASCODEPAGE}
    'Bild'#$00AD'2' {$else} 'Bild'#$C2#$AD'2' {$endif};
  TITLE_HEX = '0052006500630068006E0075006E006700A00031';
  ALT_HEX = '00420069006C006400AD0032';
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  s: RawByteString;
begin
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, 0, pdfaNone);
    try
      PDF.CompressionMethod := cmNone;
      PDF.Tagged := true;
      PDF.DefaultLanguage := 'de';
      PDF.Info.Title := Utf8ToString(TITLE);
      PDF.AddPage;
      PDF.Canvas.BeginStructContent(psrFigure, ALT);
      StrokeRectPx(PDF, 10, 10, 100, 100);
      PDF.Canvas.EndStructContent;
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    SetLength(s, Stream.Size);
    Stream.Position := 0;
    Stream.Read(pointer(s)^, Stream.Size);
  finally
    Stream.Free;
  end;
  { PDFDocEncoding reads byte A0 as the euro sign and leaves AD undefined
    (ISO 32000-1 D.2): /Title, the /Alt of the StructElem and the /Alt of
    the marked content are written as UTF-16 }
  CheckEqual(CountOccurrences(TITLE_HEX, s), 1, 'U+00A0: /Title as UTF-16');
  CheckEqual(CountOccurrences(ALT_HEX, s), 2, 'U+00AD: both /Alt as UTF-16');
end;

procedure TPdfSmokeTests.TestHyperLinkUriAscii;
const
  // https://example.org/, U+00FC 'ber', U+4E2D, ' x'
  URL: RawUtf8 = {$ifdef HASCODEPAGE}
    'https://example.org/'#$00FC'ber'#$4E2D' x' {$else}
    'https://example.org/'#$C3#$BC'ber'#$E4#$B8#$AD' x' {$endif};
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  s: RawByteString;
begin
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create;
    try
      PDF.CompressionMethod := cmNone;
      PDF.AddPage;
      PDF.CreateHyperLink(PdfRect(10, 10, 100, 30), URL);
      PDF.CreateHyperLink(PdfRect(10, 40, 100, 60), 'https://example.org/a?b=1');
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    SetLength(s, Stream.Size);
    Stream.Position := 0;
    Stream.Read(pointer(s)^, Stream.Size);
  finally
    Stream.Free;
  end;
  Check(PosEx('/URI(https://example.org/%C3%BCber%E4%B8%AD%20x)', s) > 0,
    'percent encoded UTF-8');
  Check(PosEx('/URI(https://example.org/a?b=1)', s) > 0, 'ASCII as it was');
end;

{$ifdef PDF_HASVCLCANVAS} // measuring through TPdfVclCanvas (R-20)
procedure TPdfSmokeTests.TestVclCanvasTextMetrics;
const
  // Adobe AFM advance widths of Helvetica, in 1000-per-em units
  W_HELLO = 722 + 556 + 222 + 222 + 556; // 'Hello'
  W_L     = 222;                         // 'l'
var
  PDF: TPdfDocumentVcl;
  C: TPdfVclCanvas;
  w10, w20, wl, h10, h20: single;
begin
  PDF := TPdfDocumentVcl.Create(false, 0, pdfaNone);
  try
    PDF.EmbeddedTTF := false;
    PDF.StandardFontsReplace := true;
    PDF.AddPage;
    C := PDF.VclCanvas as TPdfVclCanvas;
    C.Font.Name  := 'Helvetica';
    C.Font.Style := [];
    C.Font.Size  := 10;
    w10 := C.TextWidthFrac('Hello');
    wl  := C.TextWidthFrac('l');
    h10 := C.TextHeightFrac('Hello');
    { widths are exact, not quantised to whole screen pixels }
    CheckSame(C.TextWidthFrac('HelloHello'), 2 * w10, 1e-3, 'fractional width');
    { the integer TCanvas API now rounds that exact value }
    Check(C.TextWidth('Hello') = round(w10), 'integer TextWidth');
    Check(C.TextHeight('Hello') = round(h10), 'integer TextHeight');
    C.Font.Size := 20;
    w20 := C.TextWidthFrac('Hello');
    h20 := C.TextHeightFrac('Hello');
    { the text is measured with the base-14 AFM tables the PDF viewer will draw
      with, not with the widgetset's own resolution of 'Helvetica' (ROADMAP
      B-4) - the ratio cancels the pixels-per-point factor, so it holds on any
      screen DPI and on every platform }
    CheckSame(w10 / wl, W_HELLO / W_L, 1e-3, 'AFM width ratio');
    CheckSame(w20, 2 * w10, 1e-3, 'width scales with the font size');
    CheckSame(h20, 2 * h10, 1e-3, 'height scales with the font size');
  finally
    PDF.Free;
  end;
end;

procedure TPdfSmokeTests.TestVclCanvasUtf8Text;
const
  // 'Größe' as UTF-8 bytes, and its Helvetica AFM advance widths
  GROESSE: RawUtf8 = {$ifdef HASCODEPAGE}
    'Gr'#$00F6#$00DF'e' {$else}
    'Gr'#$C3#$B6#$C3#$9F'e' {$endif};
  W_GROESSE = 778 + 333 + 556 + 611 + 556;
  W_L       = 222; // 'l'
var
  s: string;
  sTextOut, sUtf8: RawByteString;

  function NewCanvas(PDF: TPdfDocumentVcl): TPdfVclCanvas;
  begin
    PDF.CompressionMethod := cmNone;
    PDF.EmbeddedTTF := false;
    PDF.StandardFontsReplace := true;
    PDF.AddPage;
    result := PDF.VclCanvas as TPdfVclCanvas;
    result.Font.Name := 'Helvetica';
    result.Font.Size := 10;
  end;

  // the text object of the page, from BT to ET
  function DrawnText(Utf8: boolean): RawByteString;
  var
    PDF: TPdfDocumentVcl;
    Stream: TMemoryStream;
    i, j: integer;
  begin
    Stream := TMemoryStream.Create;
    try
      PDF := TPdfDocumentVcl.Create(false, 0, pdfaNone);
      try
        if Utf8 then
          NewCanvas(PDF).TextOutUtf8(10, 10, GROESSE)
        else
          NewCanvas(PDF).TextOutFrac(10, 10, s);
        PDF.SaveToStream(Stream);
      finally
        PDF.Free;
      end;
      result := StreamToRaw(Stream);
    finally
      Stream.Free;
    end;
    i := Pos(RawByteString('BT'), result);
    j := PosEx(RawByteString('ET'), result, i);
    if (i = 0) or (j = 0) then
      result := ''
    else
      result := copy(result, i, j - i + 2);
  end;

var
  PDF: TPdfDocumentVcl;
  C: TPdfVclCanvas;
begin
  { s is built from code points, not from GROESSE: the string path and the
    RawUtf8 path must meet from independent sources }
  s := SynUnicodeToString('Gr' + WideChar($F6) + WideChar($DF) + 'e');
  PDF := TPdfDocumentVcl.Create(false, 0, pdfaNone);
  try
    C := NewCanvas(PDF);
    CheckSame(C.TextWidthUtf8(GROESSE) / C.TextWidthUtf8('l'),
      W_GROESSE / W_L, 1e-3, 'UTF-8 decoded for measuring');
    CheckSame(C.TextWidthFrac(s), C.TextWidthUtf8(GROESSE), 1e-3,
      'string and RawUtf8 measure alike');
  finally
    PDF.Free;
  end;
  sTextOut := DrawnText(false);
  sUtf8 := DrawnText(true);
  Check(Pos(RawByteString('Tj'), sUtf8) > 0, 'TextOutUtf8 shows text');
  Check(sUtf8 = sTextOut, 'TextOutUtf8 draws as TextOutFrac');
end;
{$endif PDF_HASVCLCANVAS}

procedure TPdfSmokeTests.TestPdfCreation;
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  Size: Integer;
  Header: AnsiString;
begin
  Stream := TMemoryStream.Create;
  try
    // Create PDF with default options (no PDF/A)
    PDF := TPdfDocument.Create(false, 0, pdfaNone);  // Use Outlines=false, CodePage=0, pdfaNone
    try
      // Set metadata
      PDF.Info.Title := 'Test Document';
      PDF.Info.Author := 'mORMot2 Test Suite';
      PDF.Info.Subject := 'PDF Export Smoke Test';
      PDF.Info.Creator := 'mormot.pdf';

      // Create empty PDF (minimum valid structure)
      PDF.DefaultPageWidth  := 595;   // A4 width in points (210 mm)
      PDF.DefaultPageHeight := 842;   // A4 height in points (297 mm)
      PDF.AddPage;

      // Export to stream
      PDF.SaveToStream(Stream);

      // Verify stream has content
      Size := Stream.Size;
      Check(Size > 100, Format('PDF size too small: %d bytes (expected > 100)', [Size]));

      // Verify PDF header
      Stream.Position := 0;
      SetLength(Header, 4);
      Stream.Read(pointer(Header)^, 4);
      Check(copy(string(Header), 1, 1) = '%', 'Invalid PDF header (should start with %)');
    finally
      PDF.Free;
    end;
  finally
    Stream.Free;
  end;
end;

procedure TPdfSmokeTests.TestPdfMetadata;
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
begin
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, 0, pdfaNone);
    try
      // Verify we can set metadata without errors
      PDF.Info.Title := 'Metadata Test';
      PDF.Info.Author := 'Test Author';
      PDF.Info.Subject := 'Test Subject';
      PDF.Info.Keywords := 'test, pdf, export';
      PDF.Info.Creator := 'mORMot2';
      PDF.DefaultPageWidth  := 595;
      PDF.DefaultPageHeight := 842;
      PDF.AddPage;
      PDF.SaveToStream(Stream);
      Check(Stream.Size > 100, 'PDF with metadata too small');
    finally
      PDF.Free;
    end;
  finally
    Stream.Free;
  end;
end;

procedure TPdfSmokeTests.TestPdfMultiplePages;
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  i: Integer;
begin
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, 0, pdfaNone);
    try
      PDF.Info.Title := 'Multi-Page Test';
      PDF.DefaultPageWidth  := 595;
      PDF.DefaultPageHeight := 842;
      // Create multiple pages
      for i := 1 to 5 do
        PDF.AddPage;
      PDF.SaveToStream(Stream);
      Check(Stream.Size > 500, Format('Multi-page PDF too small: %d bytes', [Stream.Size]));
    finally
      PDF.Free;
    end;
  finally
    Stream.Free;
  end;
end;

procedure TPdfSmokeTests.TestPdfDifferentSizes;
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
begin
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, 0, pdfaNone);
    try
      PDF.Info.Title := 'Different Sizes';
      // A4: 210mm x 297mm = 595 x 842 points
      PDF.DefaultPageWidth  := 595;
      PDF.DefaultPageHeight := 842;
      PDF.AddPage;
      // US Letter: 216mm x 279mm = 612 x 792 points
      PDF.DefaultPageWidth  := 612;
      PDF.DefaultPageHeight := 792;
      PDF.AddPage;
      // A3: 297mm x 420mm = 842 x 1191 points
      PDF.DefaultPageWidth  := 842;
      PDF.DefaultPageHeight := 1191;
      PDF.AddPage;
      PDF.SaveToStream(Stream);
      Check(Stream.Size > 300, 'Variable-size PDF too small');
    finally
      PDF.Free;
    end;
  finally
    Stream.Free;
  end;
end;


{ read the integer starting at Pdf[p], advancing p past it }
function ReadInt(const Pdf: RawByteString; var p: PtrInt): integer;
begin
  result := 0;
  while (p <= length(Pdf)) and
        (Pdf[p] = ' ') do
    inc(p);
  while (p <= length(Pdf)) and
        (Pdf[p] in ['0'..'9']) do
  begin
    result := result * 10 + ord(Pdf[p]) - 48;
    inc(p);
  end;
end;

{ text of object number ANum in an uncompressed PDF, '' if absent
  - pdf15+ keeps most dictionaries in an /ObjStm object stream, where the
    objects are concatenated behind an index of (number, offset) pairs
    instead of carrying their own "N 0 obj" header }
function ObjectText(const Pdf: RawByteString; ANum: integer): RawByteString;
var
  p, e, q, data, first, n, i, num, ofs, nextofs: PtrInt;
begin
  result := '';
  p := Pos(RawByteString(IntToStr(ANum) + ' 0 obj'), Pdf);
  if p > 0 then
  begin
    e := PosEx(RawByteString('endobj'), Pdf, p);
    if e > p then
      result := copy(Pdf, p, e - p);
    exit;
  end;
  q := Pos(RawByteString('/Type/ObjStm'), Pdf);
  while q > 0 do
  begin
    p := PosEx(RawByteString('/N '), Pdf, q) + 3;
    n := ReadInt(Pdf, p);
    p := PosEx(RawByteString('/First '), Pdf, q) + 7;
    first := ReadInt(Pdf, p);
    data := PosEx(RawByteString('stream'), Pdf, q) + 7; // 'stream' + #10
    p := data;
    for i := 1 to n do
    begin
      num := ReadInt(Pdf, p);
      ofs := ReadInt(Pdf, p);
      if num <> ANum then
        continue;
      if i < n then
      begin
        e := p;
        ReadInt(Pdf, e);          // number of the next object
        nextofs := ReadInt(Pdf, e);
      end
      else
        nextofs := PosEx(RawByteString('endstream'), Pdf, data) - 1 -
                   (data + first);
      result := copy(Pdf, data + first + ofs, nextofs - ofs);
      exit;
    end;
    q := PosEx(RawByteString('/Type/ObjStm'), Pdf, q + 12);
  end;
end;

{ text of the object whose /S role is ARole, '' if absent }
function ObjectTextOfRole(const Pdf, ARole: RawByteString): RawByteString;
var
  p, n, b, last, e, depth: PtrInt;
begin
  result := '';
  p := Pos(RawByteString('/S/') + ARole, Pdf);
  if p = 0 then
    exit;
  { inside an object stream there is no object header to walk back to: the
    element ends at the next '>>' that closes its dictionary }
  e := PosEx(RawByteString('endobj'), Pdf, p);
  { the '>>' that closes the element, past an inline /A dictionary }
  n := p;
  depth := 1;
  while (n < length(Pdf)) and
        (depth > 0) do
    if (Pdf[n] = '<') and
       (Pdf[n + 1] = '<') then
    begin
      inc(depth);
      inc(n, 2);
    end
    else if (Pdf[n] = '>') and
            (Pdf[n + 1] = '>') then
    begin
      dec(depth);
      if depth > 0 then
        inc(n, 2);
    end
    else
      inc(n);
  if depth > 0 then
    n := 0;
  if (n > 0) and
     ((e = 0) or (n < e)) then
  begin
    b := p;
    while (b > 1) and
          (Pdf[b] <> '<') do
      dec(b);
    result := copy(Pdf, b, n + 2 - b);
    exit;
  end;
  last := 0;
  b := 1;
  repeat // the object header closest before the role name
    n := PosEx(RawByteString(' 0 obj'), Pdf, b);
    if (n = 0) or
       (n > p) then
      break;
    last := n;
    b := n + 6;
  until false;
  if last = 0 then
    exit;
  while (last > 1) and
        (Pdf[last - 1] in ['0'..'9']) do
    dec(last); // back to the start of the object number
  e := PosEx(RawByteString('endobj'), Pdf, p);
  if e > last then
    result := copy(Pdf, last, e - last);
end;

{ the /S role names of the objects listed in the /K array of AObj, in order }
function KidRoles(const Pdf, AObj: RawByteString): RawUtf8;
var
  p, n, q, g: PtrInt;
  kids, kid: RawByteString;
begin
  result := '';
  p := Pos(RawByteString('/K['), AObj);
  if p = 0 then
    exit;
  kids := copy(AObj, p + 3, PosEx(RawByteString(']'), AObj, p) - p - 3);
  p := 1;
  while p <= length(kids) do
    if kids[p] in ['0'..'9'] then
    begin
      n := 0;
      while (p <= length(kids)) and
            (kids[p] in ['0'..'9']) do
      begin
        n := n * 10 + ord(kids[p]) - 48;
        inc(p);
      end;
      { "n g R" is a reference; a bare integer is a marked-content id, listed
        as MCID - never a hang on a /K this parser does not expect }
      q := p;
      while (q <= length(kids)) and
            (kids[q] = ' ') do
        inc(q);
      g := q;
      while (q <= length(kids)) and
            (kids[q] in ['0'..'9']) do
        inc(q);
      if q = g then
      begin
        result := result + 'MCID ';
        continue;
      end;
      while (q <= length(kids)) and
            (kids[q] = ' ') do
        inc(q);
      if (q > length(kids)) or
         (kids[q] <> 'R') then
      begin
        result := result + 'MCID ';
        continue;
      end;
      p := q + 1;
      kid := ObjectText(Pdf, n);
      if Pos(RawByteString('/S/'), kid) > 0 then
      begin
        kid := copy(kid, Pos(RawByteString('/S/'), kid) + 3, 20);
        n := 1;
        while (n <= length(kid)) and
              (kid[n] in ['A'..'Z', 'a'..'z', '0'..'9']) do
          inc(n);
        result := result + copy(kid, 1, n - 1) + ' ';
      end;
    end
    else
      inc(p);
end;

procedure TPdfSmokeTests.TestTaggedTableRowGroups;

  procedure Cell(PDF: TPdfDocument; ARole: TPdfStructRole;
    Y: integer; const S: RawUtf8);
  begin
    PDF.Canvas.BeginStructContent(psrTR);
    PDF.Canvas.BeginStructContent(ARole);
    DrawUtf8Text(PDF, 20 * PX, PAGE_H - Y * PX, S);
    PDF.Canvas.EndStructContent;
    PDF.Canvas.EndStructContent;
  end;

var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  s: RawByteString;
  tbl: RawByteString;
begin
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, 0, pdfaNone);
    try
      PDF.CompressionMethod := cmNone; // so the struct tree stays readable
      PDF.Tagged := true;
      PDF.AddPage;
      UseSansFont(PDF, 12);
      { Table > THead|TBody|TFoot > TR > TH|TD, ISO 32000-1 14.8.4.3.4 }
      PDF.Canvas.BeginStructContent(psrTable);
      PDF.Canvas.BeginStructContent(psrTHead);
      Cell(PDF, psrTH, 20, 'Item');
      PDF.Canvas.EndStructContent;
      PDF.Canvas.BeginStructContent(psrTBody);
      Cell(PDF, psrTD, 40, 'Row 1');
      Cell(PDF, psrTD, 60, 'Row 2');
      PDF.Canvas.EndStructContent;
      PDF.Canvas.BeginStructContent(psrTFoot);
      Cell(PDF, psrTD, 80, 'Total');
      PDF.Canvas.EndStructContent;
      PDF.Canvas.EndStructContent;
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    SetLength(s, Stream.Size);
    Stream.Position := 0;
    Stream.Read(pointer(s)^, Stream.Size);
    Check(Pos(RawByteString('/S/THead'), s) > 0, 'THead written');
    Check(Pos(RawByteString('/S/TBody'), s) > 0, 'TBody written');
    Check(Pos(RawByteString('/S/TFoot'), s) > 0, 'TFoot written');
    { the three groups are the kids of Table, in reading order - a row group
      is a container, so it must own no marked-content region of its own }
    tbl := ObjectTextOfRole(s, 'Table');
    Check(tbl <> '', 'the Table element is in the struct tree');
    CheckEqual(KidRoles(s, tbl), 'THead TBody TFoot ', 'row groups of the table');
    { the parser ends on a /K it does not expect: an MCID after the
      references, a reference cut short }
    CheckEqual(KidRoles('', '/K[12 0 R 0]'), 'MCID ', 'a trailing MCID');
    CheckEqual(KidRoles('', '/K[12 0 R 13 0]'), 'MCID MCID ',
      'a truncated reference');
  finally
    Stream.Free;
  end;
end;

// the left edge of the /BBox of a Figure that sets Outer, then Inner between
// GSave and GRestore, and strokes Rectangle(100, 100, 50, 50) after it
function FigureBBoxLeftAfterGRestore(Outer, Inner: single): double;
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  s: RawByteString;
  bb, code: integer;
begin
  result := -1;
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, 0, pdfaNone);
    try
      PDF.CompressionMethod := cmNone;
      PDF.Tagged := true;
      PDF.AddPage;
      PDF.Canvas.BeginStructContent(psrFigure, 'Box');
      PDF.Canvas.SetLineWidth(Outer);
      PDF.Canvas.GSave;
      PDF.Canvas.SetLineWidth(Inner);
      PDF.Canvas.GRestore;
      PDF.Canvas.Rectangle(100, 100, 50, 50);
      PDF.Canvas.Stroke;
      PDF.Canvas.EndStructContent;
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    s := StreamToRaw(Stream);
  finally
    Stream.Free;
  end;
  bb := PosEx(RawByteString('/BBox['), s);
  if bb = 0 then
    exit;
  Val(string(copy(s, bb + 6, PosEx(RawByteString(' '), s, bb) - bb - 6)),
    result, code);
  if code <> 0 then
    result := -1;
end;

procedure TPdfSmokeTests.TestFigureBBoxAfterGRestore;
var
  left: double;
begin
  // Q brings the outer width back: the box is widened by half of it
  left := FigureBBoxLeftAfterGRestore(20, 1);
  CheckSame(left, 90, 0.01, 'a thin inner width');
  left := FigureBBoxLeftAfterGRestore(1, 20);
  CheckSame(left, 99.5, 0.01, 'a thick inner width');
end;

procedure TPdfSmokeTests.TestTaggedTableBBox;

  { Layout 0: on one page; 1: rows on two pages; 2: opened on page 1, all
    rows on page 2; 3: rows on page 1, a border drawn on page 2 before the
    table is closed }
  function TablePdf(Layout: integer): RawByteString;
  var
    PDF: TPdfDocument;
    Stream: TMemoryStream;
    r: integer;
  begin
    Stream := TMemoryStream.Create;
    try
      PDF := TPdfDocument.Create(false, 0, pdfaNone);
      try
        PDF.CompressionMethod := cmNone;
        PDF.Tagged := true;
        PDF.AddPage;
        UseSansFont(PDF, 12);
        PDF.Canvas.BeginStructContent(psrTable);
        if Layout = 2 then
        begin
          PDF.AddPage;
          UseSansFont(PDF, 12);
        end;
        PDF.Canvas.BeginStructContent(psrTBody);
        for r := 1 to 2 do
        begin
          if (Layout = 1) and
             (r = 2) then
          begin
            PDF.AddPage;
            UseSansFont(PDF, 12);
          end;
          PDF.Canvas.BeginStructContent(psrTR);
          PDF.Canvas.BeginStructContent(psrTD);
          DrawUtf8Text(PDF, 20 * PX, PAGE_H - (20 * r) * PX, 'Cell');
          PDF.Canvas.EndStructContent;
          PDF.Canvas.EndStructContent;
        end;
        PDF.Canvas.EndStructContent;
        if Layout = 3 then
        begin
          PDF.AddPage;
          StrokeRectPx(PDF, 10, 10, 100, 30);
        end;
        PDF.Canvas.EndStructContent;
        PDF.SaveToStream(Stream);
      finally
        PDF.Free;
      end;
      SetLength(result, Stream.Size);
      Stream.Position := 0;
      Stream.Read(pointer(result)^, Stream.Size);
    finally
      Stream.Free;
    end;
  end;

var
  tbl: RawByteString;
  bb, code: integer;
  left: double;
begin
  tbl := ObjectTextOfRole(TablePdf(0), 'Table');
  Check(tbl <> '', 'the Table element is in the struct tree');
  Check(PosEx('/O/Layout', tbl) > 0, 'a table on one page has a layout attribute');
  bb := PosEx('/BBox[', tbl);
  Check(bb > 0, 'a table on one page has its bounding box');
  left := 0;
  code := 1;
  if bb > 0 then
    Val(string(copy(tbl, bb + 6, PosEx(' ', tbl, bb) - bb - 6)), left, code);
  Check((code = 0) and (abs(left - 20 * PX) < 0.01),
    'the box starts where the cell text does');
  tbl := ObjectTextOfRole(TablePdf(1), 'Table');
  Check(tbl <> '', 'the split Table element is in the struct tree');
  Check(PosEx('/BBox', tbl) = 0, 'a table across two pages has none');
  tbl := ObjectTextOfRole(TablePdf(2), 'Table');
  Check((tbl <> '') and (PosEx('/BBox', tbl) = 0),
    'none for a table opened on the page before its rows');
  tbl := ObjectTextOfRole(TablePdf(3), 'Table');
  Check((tbl <> '') and (PosEx('/BBox', tbl) = 0),
    'none for a table drawn on the page after its rows');
end;

const
  // the test fonts: a CID-keyed CFF face, an Arabic face without
  // presentation forms - the same faces on every platform
  CJK_FONT    = TEST_CJK;
  ARABIC_FONT = TEST_ARABIC;
  /// 字体嵌入测试 - "font embedding test"
  CJK_TEXT = {$ifdef HASCODEPAGE}
    #$5B57#$4F53#$5D4C#$5165#$6D4B#$8BD5 {$else}
    #$E5#$AD#$97#$E4#$BD#$93#$E5#$B5#$8C#$E5#$85#$A5#$E6#$B5#$8B#$E8#$AF#$95 {$endif};
  /// مرحبا - "hello", joining letters: needs the shaper
  ARABIC_TEXT = {$ifdef HASCODEPAGE}
    #$0645#$0631#$062D#$0628#$0627 {$else}
    #$D9#$85#$D8#$B1#$D8#$AD#$D8#$A8#$D8#$A7 {$endif};

{ the file PAC 2024 and veraPDF are run on (R-19 step 4), named after the
  build, e.g. tagged_unicode_windows_x86_delphi-7.pdf: the files of every
  platform and compiler can then be checked from one folder.
  COMPILER_VERSION ends with ' 32 bit' or ' 64 bit', which CPU_ARCH_TEXT
  already says }
function UnicodePdfName: TFileName;
var
  compiler: RawUtf8;
begin
  compiler := StringReplaceAll(COMPILER_VERSION, [' 32 bit', '', ' 64 bit', '']);
  result := Utf8ToString(LowerCase('tagged_unicode_' +
    ShortStringToAnsi7String(OS_NAME[OS_KIND]) + '_' + CPU_ARCH_TEXT + '_' +
    StringReplaceAll(compiler, ' ', '-') + '.pdf'));
end;

{ font dictionaries of ASubtype (e.g. '/Subtype/TrueType') lacking AKey
  - the dictionary is taken from the '<<' before the subtype to the first
    '>>' after it, which holds for the font dictionaries this engine writes }
function FontsWithout(const s, ASubtype, AKey: RawByteString): integer;
var
  p, b, e: PtrInt;
begin
  result := 0;
  p := PosEx(ASubtype, s);
  while p > 0 do
  begin
    b := p;
    while (b > 1) and
          not ((s[b] = '<') and (s[b - 1] = '<')) do
      dec(b);
    e := PosEx(RawByteString('>>'), s, p);
    if PosEx(AKey, copy(s, b, e - b)) = 0 then
      inc(result);
    p := PosEx(ASubtype, s, p + 1);
  end;
end;

{ streams whose data starts with ASignature (e.g. 'OTTO') and whose
  dictionary - from the '<<' before 'stream' - lacks AKey }
function StreamsWithout(const s, ASignature, AKey: RawByteString): integer;
var
  p, b: PtrInt;
begin
  result := 0;
  p := PosEx('stream'#10 + ASignature, s);
  while p > 0 do
  begin
    b := p;
    while (b > 1) and
          not ((s[b] = '<') and (s[b - 1] = '<')) do
      dec(b);
    if PosEx(AKey, copy(s, b, p - b)) = 0 then
      inc(result);
    p := PosEx('stream'#10 + ASignature, s, p + 1);
  end;
end;

procedure TPdfSmokeTests.TestTaggedUnicode;
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  s: RawByteString;
begin
  { tagged Latin, CJK and shaped Arabic through layer 1 alone - the output
    Delphi and FPC have to agree on (R-19); the file is kept in WorkDir,
    next to the executable }
  Check(EnsureTestFonts, 'the test fonts registered');
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, 0, pdfaNone);
    try
      PDF.CompressionMethod := cmNone; // so the objects stay readable
      PDF.Tagged := true;
      PDF.DefaultLanguage := 'en';
      PDF.Info.Title := 'Tagged Unicode through TPdfCanvas';
      PDF.AddPage;
      PDF.Canvas.BeginStructContent(psrH1);
      UseSansFont(PDF, 18);
      DrawUtf8Text(PDF, 40, 780, 'Tagged Unicode through TPdfCanvas');
      PDF.Canvas.EndStructContent;
      PDF.Canvas.BeginStructContent(psrP);
      UseSansFont(PDF, 12);
      DrawUtf8Text(PDF, 40, 740, 'Latin, CJK and Arabic on one page.');
      PDF.Canvas.EndStructContent;
      PDF.Canvas.BeginStructContent(psrP);
      PDF.Canvas.SetFont(CJK_FONT, 18, [], PDF_DEFAULT_CHARSET);
      DrawUtf8Text(PDF, 40, 700, CJK_TEXT);
      PDF.Canvas.EndStructContent;
      PDF.Canvas.BeginStructContent(psrP);
      // as rtl_demo: UseUniscribe shapes, RightToLeftText is the direction
      PDF.UseUniscribe := true;
      PDF.Canvas.RightToLeftText := true;
      PDF.Canvas.SetFont(ARABIC_FONT, 24, [], PDF_DEFAULT_CHARSET);
      DrawUtf8Text(PDF, 40, 650, ARABIC_TEXT);
      PDF.Canvas.RightToLeftText := false;
      PDF.UseUniscribe := false;
      PDF.Canvas.EndStructContent;
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    s := StreamToRaw(Stream);
    FileFromString(s, WorkDir + UnicodePdfName);
    CheckEqual(CountOccurrences('/S/H1', s), 1, 'one H1');
    CheckEqual(CountOccurrences('/S/P', s), 3, 'three P');
    Check(CountOccurrences('/FontFile', s) >= 3, 'Latin, CJK and Arabic faces embedded');
    Check(Pos(RawByteString('5B57'), s) > 0, 'ToUnicode maps the CJK text (U+5B57)');
    { joined Arabic letters are presentation forms (U+FExx) or, in a face
      without them as the test font, PUA slots (U+Exxx); unshaped text maps
      to U+06xx only (R-13): only with a shaper - none on POSIX without
      libharfbuzz, none on Windows under NO_USE_UNISCRIBE }
    if FontShaper <> nil then
      Check((Pos(RawByteString('> <FE'), s) > 0) or
            (Pos(RawByteString('> <E'), s) > 0), 'the Arabic text is shaped')
    else
      Check(true, 'SKIP: no text shaper, the Arabic text not checked');
    { the WinAnsi peers of the CJK and Arabic faces show no character, and
      were written without /FirstChar, /LastChar and /Widths - PAC 2024
      stopped on them ("'FirstChar' not defined in TrueType font") - the
      counts below are of dictionaries found, so these must be there }
    Check(CountOccurrences('/Subtype/TrueType', s) > 0, 'a simple TrueType font');
    Check(CountOccurrences('/Subtype/CIDFontType2', s) > 0, 'a CIDFontType2');
    CheckEqual(FontsWithout(s, '/Subtype/TrueType', '/FirstChar'), 0,
      'every simple TrueType font has FirstChar, LastChar and Widths');
    { PDF/UA-1 7.21.3.2 wants the map written even though Identity is the
      default - it was, for PDF/A only: PAC 2024 "An invalid CIDToGIDMap
      entry in a Type 2 CID font" }
    CheckEqual(FontsWithout(s, '/Subtype/CIDFontType2', '/CIDToGIDMap/Identity'), 0,
      'every CIDFontType2 has CIDToGIDMap Identity');
    { a .ttc face is embedded alone, an OpenType font file with its subtype
      (fonts.md 3); the defect behind this depended on the heap, so it may
      not show }
    CheckEqual(CountOccurrences('stream'#10'ttcf', s), 0,
      'no whole .ttc collection embedded');
    CheckEqual(StreamsWithout(s, 'OTTO', '/Subtype/OpenType'), 0,
      'every OpenType font file has Subtype OpenType');
  finally
    Stream.Free;
  end;
end;

{ one line in aFont, uncompressed, with the two shaping switches as given }
function ShapedPdf(const aFont, aText: RawUtf8; aShape, aRtl: boolean): RawByteString;
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
begin
  EnsureTestFonts; // before the document reads its font list
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, 0, pdfaNone);
    try
      PDF.CompressionMethod := cmNone;
      PDF.EmbeddedTTF := true;
      PDF.AddPage;
      PDF.UseUniscribe := aShape;
      PDF.Canvas.RightToLeftText := aRtl;
      PDF.Canvas.SetFont(aFont, 24, [], PDF_DEFAULT_CHARSET);
      DrawUtf8Text(PDF, 40, 650, aText);
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    result := StreamToRaw(Stream);
  finally
    Stream.Free;
  end;
end;

function OmegaPdf(aEmbedded: boolean; aIgnored: boolean = false;
  const aText: RawUtf8 = ''): RawByteString;
const
  OMEGA: RawUtf8 = {$ifdef HASCODEPAGE} #$03A9 {$else} #$CE#$A9 {$endif};
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
begin
  EnsureTestFonts; // before the document reads its font list
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, 0, pdfaNone);
    try
      PDF.CompressionMethod := cmNone;
      PDF.EmbeddedTTF := aEmbedded;
      if aIgnored then
        PDF.EmbeddedTtfIgnore.Add(StringToUtf8(TEST_SANS));
      PDF.AddPage;
      PDF.Canvas.SetFont(TEST_SANS, 24, [], PDF_DEFAULT_CHARSET);
      if aText = '' then
        DrawUtf8Text(PDF, 40, 650, OMEGA)
      else
        DrawUtf8Text(PDF, 40, 650, aText);
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    result := StreamToRaw(Stream);
  finally
    Stream.Free;
  end;
end;

procedure TPdfSmokeTests.TestCidToGidMapEmbeddedOnly;
var
  s: RawByteString;
begin
  { ISO 32000-1 table 117: /CIDToGIDMap "if the CIDFont program is
    embedded" - it was written for every CIDFontType2; a used Type0 font
    is embedded unless EmbeddedTtfIgnore names its face }
  s := OmegaPdf(true, true);
  Check(PosEx('/Subtype/CIDFontType2', s) > 0, 'not embedded: a CIDFontType2');
  Check(PosEx('/FontFile2', s) = 0, 'not embedded: no program');
  Check(PosEx('/CIDToGIDMap', s) = 0, 'not embedded: no CIDToGIDMap');
  s := OmegaPdf(true);
  Check(PosEx('/FontFile2', s) > 0, 'embedded: the program');
  Check(PosEx('/CIDToGIDMap/Identity', s) > 0, 'embedded: CIDToGIDMap Identity');
end;

procedure TPdfSmokeTests.TestStandardFontsNoMetricKeys;
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  s: RawByteString;
begin
  { ISO 32000-1 table 111: "For the standard 14 fonts, the entries FirstChar,
    LastChar, Widths, and FontDescriptor shall either all be present or all
    be absent" - every standard font had /FirstChar and /LastChar alone (its
    /Widths was an internal item, never written) }
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, 0, pdfaNone);
    try
      PDF.CompressionMethod := cmNone;
      PDF.StandardFontsReplace := true;
      PDF.AddPage;
      PDF.Canvas.SetFont('Helvetica', 10, [], PDF_DEFAULT_CHARSET);
      // the AFM widths of Helvetica: A 667, i 222, W 944
      CheckSame(PDF.Canvas.TextWidth('AiW'), (667 + 222 + 944) / 100, 0.001,
        'Helvetica measured with its widths');
      PDF.Canvas.TextOut(40, 700, 'Helvetica');
      PDF.Canvas.SetFont('Courier New', 10, [], PDF_DEFAULT_CHARSET);
      CheckSame(PDF.Canvas.TextWidth('AiW'), 3 * 6, 0.001,
        'Courier measured fixed-pitch');
      PDF.Canvas.TextOut(40, 680, 'Courier');
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    s := StreamToRaw(Stream);
  finally
    Stream.Free;
  end;
  CheckEqual(CountOccurrences('/Subtype/Type1', s), 2, 'two standard fonts');
  Check(PosEx('/FirstChar', s) = 0, 'no FirstChar');
  Check(PosEx('/LastChar', s) = 0, 'no LastChar');
  Check(PosEx('/Widths', s) = 0, 'no Widths');
  Check(PosEx('/FontDescriptor', s) = 0, 'no FontDescriptor');
end;

procedure TPdfSmokeTests.TestMeasuredFallbackSaves;
const
  CJK: RawUtf8 = {$ifdef HASCODEPAGE} #$4E00 {$else} #$E4#$B8#$80 {$endif};
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  raised: boolean;
  w: SynUnicode;
begin
  { a fallback face without a (3,1) or (3,0) cmap draws through its Type0
    font only; measured alone, its font was created but never selected -
    with EmbeddedTtf off the save raised as if embedding had been switched
    off after drawing (GDI loads another face for it: no such font there) }
  Check(EnsureTestFonts, 'the test fonts registered');
  raised := false;
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, 0, pdfaNone);
    try
      PDF.FontFallBackName := TEST_UNICODE_ONLY;
      PDF.AddPage;
      PDF.Canvas.SetFont(TEST_SANS, 24, [], PDF_DEFAULT_CHARSET);
      w := Utf8ToSynUnicode(CJK);
      PDF.Canvas.UnicodeTextWidth(pointer(w));
      try
        PDF.SaveToStream(Stream);
      except
        on EPdfInvalidOperation do
          raised := true;
      end;
    finally
      PDF.Free;
    end;
  finally
    Stream.Free;
  end;
  Check(not raised, 'measured only: the save succeeds');
end;

procedure TPdfSmokeTests.TestType0EmbedsProgram;
var
  s: RawByteString;
begin
  { ISO 32000-1 9.7.5.2: "The Identity-H and Identity-V CMaps shall not be
    used with a non-embedded font" - with EmbeddedTtf off, text beyond
    WinAnsi was written as glyph indexes of a face not in the file }
  s := OmegaPdf(false);
  Check(PosEx('/Encoding/Identity-H', s) > 0, 'drawn through the Type0 font');
  Check(PosEx('/FontFile2', s) > 0, 'its program embedded');
  Check(PosEx('/CIDToGIDMap/Identity', s) > 0, 'and its CIDToGIDMap');
  // WinAnsi text alone keeps the simple font unembedded, as before
  s := OmegaPdf(false, false, 'Abc');
  Check(PosEx('/Identity-H', s) = 0, 'no Type0 font');
  Check(PosEx('/FontFile2', s) = 0, 'no program');
end;

{ joined Arabic letters are presentation forms (U+FExx) or PUA slots (U+Exxx)
  in /ToUnicode; unshaped text maps to U+06xx only }
function IsShaped(const s: RawByteString): boolean;
begin
  result := (Pos(RawByteString('> <FE'), s) > 0) or
            (Pos(RawByteString('> <E'), s) > 0);
end;

procedure TPdfSmokeTests.TestShapingSwitch;
var
  sans, serif, mono: string;
begin
  { UseUniscribe is the one shaping switch on every platform, RightToLeftText
    only the direction: HarfBuzz used to run on RightToLeftText alone and to
    force LTR otherwise, which shaped Arabic in the wrong order }
  // no shaper without libharfbuzz, nor on Windows under NO_USE_UNISCRIBE
  if FontShaper = nil then
  begin
    Check(true, 'SKIP: no text shaper');
    exit;
  end;
  Check(IsShaped(ShapedPdf(ARABIC_FONT, ARABIC_TEXT, true, false)),
    'UseUniscribe alone shapes, the direction taken from the script');
  Check(not IsShaped(ShapedPdf(ARABIC_FONT, ARABIC_TEXT, false, true)),
    'RightToLeftText alone does not shape');
  // Uniscribe leaves a run without a complex script in the simple font, and
  // HarfBuzz has to do the same, or every Latin line changes font
  GetPdfFonts(true, sans, serif, mono);
  CheckEqual(CountOccurrences('/Type0', ShapedPdf(StringToUtf8(sans), 'Hello, World', true, false)), 0,
    'Latin text with UseUniscribe stays in the simple font');
end;

// Arabic and ' Ab' in the Arabic test font, Test Sans the fallback font
const
  /// U+200C ZERO WIDTH NON-JOINER
  ZWNJ: RawUtf8 = {$ifdef HASCODEPAGE} #$200C {$else} #$E2#$80#$8C {$endif};

function PlainFallbackPdf(aFallBack, aPdfString: boolean;
  aPdfA: TPdfALevel = pdfaNone; aTagged: boolean = false): RawByteString;
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
begin
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, 0, aPdfA);
    try
      PDF.CompressionMethod := cmNone;
      PDF.EmbeddedTTF := true;
      PDF.FontFallBackName := TEST_SANS;
      PDF.UseFontFallBack := aFallBack;
      PDF.Tagged := aTagged;
      PDF.AddPage;
      PDF.Canvas.SetFont(ARABIC_FONT, 24, [], PDF_DEFAULT_CHARSET);
      if aPdfString then
        PDF.Canvas.TextOut(40, 650, 'Ab')
      else
        DrawUtf8Text(PDF, 40, 650, ARABIC_TEXT + ' Ab');
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    result := StreamToRaw(Stream);
  finally
    Stream.Free;
  end;
end;

// PlainFallbackPdf(false, PdfString, pdfaNone, true) raises the PDF/UA
// error for the Latin A the Arabic face lacks
function TaggedNotdefRaises(PdfString: boolean): boolean;
begin
  result := false;
  try
    PlainFallbackPdf(false, PdfString, pdfaNone, true);
  except
    on E: EPdfInvalidOperation do
      result := (Pos('PDF/UA', E.Message) = 1) and
                (Pos('U+0041', E.Message) > 0);
  end;
end;

procedure TPdfSmokeTests.TestSetPageReselectsFont;
var
  PDF: TPdfDocument;
  first: TPdfPage;
  Stream: TMemoryStream;
  s: RawByteString;
begin
  { a q saved before any font: after the Q the page still names Courier, its
    stream no font - SetPage cleared the Tf owed, and the next Courier text
    on that page was written without one }
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create;
    try
      PDF.CompressionMethod := cmNone;
      PDF.StandardFontsReplace := true;
      first := PDF.AddPage;
      PDF.Canvas.GSave;
      PDF.Canvas.SetFont('Courier', 12, []);
      PDF.Canvas.TextOut(40, 700, 'inside q');
      PDF.Canvas.GRestore;
      PDF.AddPage;
      PDF.Canvas.SetPage(first);
      PDF.Canvas.SetFont('Courier', 12, []);
      PDF.Canvas.TextOut(40, 650, 'after Q');
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    s := StreamToRaw(Stream);
    CheckEqual(CountOccurrences(' 12 Tf', s), 2, 'a Tf before each text');
  finally
    Stream.Free;
  end;
end;

procedure TPdfSmokeTests.TestFallbackFontRestored;
var
  PDF: TPdfDocument;
  main: TPdfFontTrueType;

  // the page font is still the one SetFont chose (or its Unicode twin)
  function MainSelected: boolean;
  var
    f: TPdfFont;
  begin
    f := PDF.Canvas.Page.Font;
    result := (f is TPdfFontTrueType) and
              (TPdfFontTrueType(f).WinAnsiFont = main);
  end;

begin
  // the Latin A is not in the Arabic face: drawn by the fallback font, which
  // must not stay selected for the next text
  Check(EnsureTestFonts, 'the test fonts registered');
  PDF := TPdfDocument.Create;
  try
    PDF.EmbeddedTTF := true;
    PDF.FontFallBackName := TEST_SANS;
    PDF.UseFontFallBack := true;
    PDF.AddPage;
    PDF.Canvas.SetFont(ARABIC_FONT, 24, [], PDF_DEFAULT_CHARSET);
    main := TPdfFontTrueType(PDF.Canvas.Page.Font).WinAnsiFont;
    DrawUtf8Text(PDF, 40, 650, ARABIC_TEXT + ' A');
    Check(MainSelected, 'the main font is selected again after the fallback');
    if FontShaper = nil then
      Check(true, 'SKIP: no IFontShaper registered (libharfbuzz absent)')
    else
    begin
      PDF.UseUniscribe := true;
      DrawUtf8Text(PDF, 40, 600, ARABIC_TEXT + ' A');
      Check(MainSelected, 'and after shaped text ending on the fallback');
    end;
  finally
    PDF.Free;
  end;
end;

procedure TPdfSmokeTests.TestPlainFallback;
var
  s: RawByteString;
  raised: boolean;
  PDF: TPdfDocument;
  arabic, sans, space: single;
  tm: PdfString;
  tmw: array[0..1] of WideChar;
begin
  { a WinAnsi character the main face lacks went out in its simple font as
    .notdef: it is drawn by glyph now, where it falls back - read from the
    face's own cmap, no Unicode font added for a face that has them all }
  Check(EnsureTestFonts, 'the test fonts registered');
  s := PlainFallbackPdf(true, false);
  Check(Pos(RawByteString('mORMotTestSans'), s) > 0, 'the fallback font drew Ab');
  Check(Pos(RawByteString('Ab) Tj'), s) = 0, 'not in the simple Arabic font');
  s := PlainFallbackPdf(true, true);
  Check(Pos(RawByteString('mORMotTestSans'), s) > 0, 'TextOut of a PdfString too');
  Check(Pos(RawByteString('(Ab) Tj'), s) = 0, 'TextOut: not in the simple font');
  // no fallback: the simple font draws it, as before
  s := PlainFallbackPdf(false, false);
  Check(Pos(RawByteString('mORMotTestSans'), s) = 0, 'fallback off: no Test Sans');
  Check(Pos(RawByteString('Ab) Tj'), s) > 0, 'fallback off: the simple font');
  // PDF/A forbids .notdef (ISO 19005-2 6.2.11.8): no way out raises
  raised := false;
  try
    PlainFallbackPdf(false, false, pdfa3U);
  except
    on E: EPdfInvalidOperation do
      raised := Pos('U+0041', E.Message) > 0; // ours, not another rule's
  end;
  Check(raised, 'PDF/A without a fallback raises');
  // a format control no font has draws nothing - no PDF/A error (Test Sans
  // has no ZWNJ; both shapers drop it too)
  raised := false;
  try
    PDF := TPdfDocument.Create(false, 0, pdfa3U);
    try
      PDF.FontFallBackName := TEST_SANS;
      PDF.AddPage;
      PDF.Canvas.SetFont(TEST_SANS, 24, [], PDF_DEFAULT_CHARSET);
      DrawUtf8Text(PDF, 40, 650, 'a' + ZWNJ + 'b');
    finally
      PDF.Free;
    end;
  except
    on EPdfInvalidOperation do
      raised := true;
  end;
  Check(not raised, 'a ZWNJ no font has is no PDF/A error');
  // measured where it is drawn, by both APIs
  PDF := TPdfDocument.Create;
  try
    PDF.FontFallBackName := TEST_SANS;
    PDF.AddPage;
    PDF.Canvas.SetFont(TEST_SANS, 24, [], PDF_DEFAULT_CHARSET);
    sans := PDF.Canvas.UnicodeTextWidth('Ab');
    space := PDF.Canvas.UnicodeTextWidth(' '); // the /DW of Test Sans
    PDF.Canvas.SetFont(ARABIC_FONT, 24, [], PDF_DEFAULT_CHARSET);
    arabic := PDF.Canvas.UnicodeTextWidth('Ab');
    Check((sans > 0) and
          (abs(arabic - sans) < 0.01), 'measured with the fallback font');
    arabic := PDF.Canvas.TextWidth('Ab');
    Check(abs(arabic - sans) < 0.01, 'TextWidth of a PdfString too');
    // TRADE MARK SIGN, WinAnsi $99, which neither font has: drawn as glyph 0
    // of the fallback font, which advances its /DW - measured so by both
    // APIs; TextWidth gave 0 (Martin, #53), UnicodeTextWidth 600 (Fable)
    tm := AnsiChar($99);
    tmw[0] := WideChar($2122);
    tmw[1] := #0;
    sans := PDF.Canvas.UnicodeTextWidth(@tmw);
    arabic := PDF.Canvas.TextWidth(tm);
    Check((space > 0) and
          (abs(sans - space) < 0.01) and
          (abs(arabic - space) < 0.01), 'a character no font has: the /DW');
  finally
    PDF.Free;
  end;
end;

// a shaped line of the Arabic test font with Test Sans as its fallback font
function ShapedFallbackPdf(const aText: RawUtf8; aRtl: boolean;
  aFallBack: boolean = true; aPdfA: TPdfALevel = pdfaNone): RawByteString;
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
begin
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, 0, aPdfA);
    try
      PDF.CompressionMethod := cmNone;
      PDF.EmbeddedTTF := true;
      PDF.FontFallBackName := TEST_SANS;
      PDF.UseFontFallBack := aFallBack;
      PDF.UseUniscribe := true;
      PDF.AddPage;
      PDF.Canvas.RightToLeftText := aRtl;
      PDF.Canvas.SetFont(ARABIC_FONT, 24, [], PDF_DEFAULT_CHARSET);
      DrawUtf8Text(PDF, 40, 650, aText);
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    result := StreamToRaw(Stream);
  finally
    Stream.Free;
  end;
end;

// where the Type0 font of Test Sans is selected in the first text object,
// relative to its first glyph string: -1 before it, 1 after it, 0 not at all
function SansSelected(const s: RawByteString): integer;
var
  p, e, b, t, h: PtrInt;
  name: RawByteString;
begin
  result := 0;
  p := PosEx('mORMotTestSans-Regular/Subtype/Type0/Encoding/Identity-H/Name/', s);
  if p = 0 then
    exit;
  inc(p, length('mORMotTestSans-Regular/Subtype/Type0/Encoding/Identity-H/Name/'));
  e := p;
  while (e <= length(s)) and
        (s[e] <> '/') do
    inc(e);
  // no '+': FPC 3.2.2 i386 drops a RawByteString operand of a concatenation
  SetLength(name, e - p + 2);
  name[1] := '/';
  Move(s[p], name[2], e - p);
  name[e - p + 2] := ' ';
  b := PosEx('BT', s);
  t := PosEx(name, s, b);
  h := PosEx('<', s, b);
  if (t = 0) or
     (h = 0) then
    exit;
  if t < h then
    result := -1
  else
    result := 1;
end;

procedure TPdfSmokeTests.TestFormFallback;
var
  PDF: TPdfDocument;
  form: TPdfFormWithCanvas;
  W: SynUnicode;
  s: RawByteString;
  ok: boolean;
  Stream: TMemoryStream;
  i: PtrInt;
  xobj: RawByteString;
begin
  { the fallback font was chosen through the document's page canvas, which
    has no page before the first AddPage: the form's own canvas draws it }
  Check(EnsureTestFonts, 'the test fonts registered');
  ok := true;
  s := '';
  PDF := TPdfDocument.Create;
  try
    PDF.CompressionMethod := cmNone;
    PDF.EmbeddedTTF := true;
    PDF.FontFallBackName := TEST_SANS;
    PDF.UseFontFallBack := true;
    try
      form := TPdfFormWithCanvas.Create(PDF, 200, 100);
      form.Canvas.SetFont(ARABIC_FONT, 24, [], PDF_DEFAULT_CHARSET);
      W := 'Ab';
      form.Canvas.TextOutW(10, 50, pointer(W));
      form.CloseCanvas;
      PDF.AddXObject('FormF', form);
      PDF.AddPage;
      PDF.Canvas.DrawXObject(40, 600, 1, 1, 'FormF');
      Stream := TMemoryStream.Create;
      try
        PDF.SaveToStream(Stream);
        s := StreamToRaw(Stream);
      finally
        Stream.Free;
      end;
    except
      ok := false;
    end;
  finally
    PDF.Free;
  end;
  Check(ok, 'a form drawn before the first page');
  Check(Pos(RawByteString('mORMotTestSans'), s) > 0, 'the fallback font drew Ab');
  // drawn in the form, with the fallback font in the form's own resources
  i := Pos(RawByteString('/Subtype/Form'), s);
  xobj := Copy(s, i, PosEx('endstream', s, i + 1) - i);
  Check((i > 0) and
        (PosEx('> Tj', xobj) > 0), 'the glyphs in the form stream');
  CheckEqual(CountOccurrences(' 24 Tf', xobj), 3,
    'its font, the fallback font and its font again selected there');
  // the page object, up to its endobj, lists no font
  i := Pos(RawByteString('/Type/Page/'), s);
  Check((i > 0) and
        (PosEx('/Font<<>>', Copy(s, i, PosEx('endobj', s, i) - i)) > 0),
    'no font on the page');
end;

// Text in a test face without a (3,1) or (3,0) cmap, by both text APIs
function NoSimpleCmapPdf(const aFamily: RawUtf8; aEmbedded: boolean;
  aPdfA: TPdfALevel = pdfaNone; aWordSpace: single = 0;
  aIgnored: boolean = false): RawByteString;
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
begin
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, 0, aPdfA);
    try
      PDF.CompressionMethod := cmNone;
      PDF.EmbeddedTTF := aEmbedded;
      if aIgnored then
        PDF.EmbeddedTtfIgnore.Add(aFamily);
      PDF.AddPage;
      PDF.Canvas.SetFont(aFamily, 24, [], TEST_FONT_CHARSET);
      PDF.Canvas.SetWordSpace(aWordSpace);
      PDF.Canvas.TextOut(40, 650, 'Ab c');
      DrawUtf8Text(PDF, 40, 600, 'Ab c');
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    result := StreamToRaw(Stream);
  finally
    Stream.Free;
  end;
end;

procedure TPdfSmokeTests.TestUnicodeOnlyCmap;
begin
  CheckNoSimpleCmap(TEST_UNICODE_ONLY, '(0,3)');
end;

procedure TPdfSmokeTests.TestFormat12Cmap;
begin
  CheckNoSimpleCmap(TEST_FORMAT12, '(3,10) format 12');
end;

// a face whose cmap is no (3,1) or (3,0) one: its WinAnsi text goes by
// glyph, as a simple TrueType font reaches its glyphs through those only
procedure TPdfSmokeTests.CheckNoSimpleCmap(const aFamily, aCmap: RawUtf8);
var
  face: IFontFace;
  cmap: RawByteString;
  n: cardinal;
  i, plat, enc: integer;
  loaded: boolean;
  s: RawByteString;
  raised: boolean;
  PDF: TPdfDocument;
begin
  Check(EnsureTestFonts, 'the test fonts registered');
  // GDI loads no face without a Microsoft cmap: it gives another font, one
  // with (3,1), whose text stays in the simple font
  face := TestFace(aFamily, TEST_FONT_CHARSET);
  loaded := false;
  if Check(face <> nil, 'the face') then
  begin
    n := face.GetFontData(PCardinal(PAnsiChar('cmap'))^, 0, nil, 0);
    if (n <> FONT_DATA_ERROR) and
       (n >= 12) then
    begin
      SetLength(cmap, n);
      face.GetFontData(PCardinal(PAnsiChar('cmap'))^, 0, pointer(cmap), n);
      loaded := true;
      for i := 0 to (ord(cmap[3]) shl 8 + ord(cmap[4])) - 1 do
        if 4 + i * 8 + 4 <= integer(n) then
        begin
          plat := ord(cmap[5 + i * 8]) shl 8 + ord(cmap[6 + i * 8]);
          enc := ord(cmap[7 + i * 8]) shl 8 + ord(cmap[8 + i * 8]);
          if (plat = 1) or
             ((plat = 3) and (enc <= 1)) then
            loaded := false; // a (1,x), (3,0) or (3,1): not the test face
        end;
    end;
  end;
  s := NoSimpleCmapPdf(aFamily, true);
  {$ifdef OSWINDOWS}
  if not loaded then
  begin
    Check(true, 'SKIP: GDI replaced the face by one with a Microsoft cmap');
    Check(PosEx('(Ab c) Tj', s) > 0, 'the replacement in the simple font');
    exit;
  end;
  {$else}
  Check(loaded, 'the test face, ' + aCmap + ' only');
  {$endif OSWINDOWS}
  Check(PosEx('(Ab c) Tj', s) = 0, 'not in the simple font');
  Check(PosEx('/Subtype/TrueType', s) = 0, 'no simple font written');
  Check(PosEx('/Subtype/Type0', s) > 0, 'the Type0 font');
  // the glyf flavour: CIDFontType2 by glyph index, no CFF program or version
  Check(PosEx('/Subtype/CIDFontType2', s) > 0, 'a CIDFontType2');
  Check(PosEx('/CIDToGIDMap/Identity', s) > 0, 'its codes the glyph indexes');
  Check((PosEx('/FontFile2', s) > 0) and
        (PosEx('/FontFile3', s) = 0), 'the glyf program in /FontFile2');
  Check(Copy(s, 1, 8) = '%PDF-1.3', 'no version raised');
  // A b space c of the face, not .notdef
  CheckEqual(CountOccurrences('<0022004300010044> Tj', s), 2,
    'both APIs by glyph');
  Check(PosEx('/ToUnicode', s) > 0, 'the text extractable');
  // measured with the advances of the face: 639 + 615 + 260 + 480 units
  PDF := TPdfDocument.Create;
  try
    PDF.EmbeddedTTF := true; // the Type0 path: the widths of the cmap read
    PDF.AddPage;
    PDF.Canvas.SetFont(aFamily, 24, [], TEST_FONT_CHARSET);
    CheckSame(PDF.Canvas.UnicodeTextWidth('Ab c'), 1994 * 24 / 1000, 0.01,
      'the widths of the face');
  finally
    PDF.Free;
  end;
  // word spacing on 2-byte codes: a TJ adjustment after the space
  s := NoSimpleCmapPdf(aFamily, true, pdfaNone, 5);
  CheckEqual(CountOccurrences('] TJ', s), 2, 'word spacing in a TJ array');
  // EmbeddedTtf off: by glyph as well, the used Type0 font embeds the
  // program - a simple font could not use it
  s := NoSimpleCmapPdf(aFamily, false);
  Check((PosEx('(Ab c) Tj', s) = 0) and
        (PosEx('/FontFile2', s) > 0), 'EmbeddedTtf off: by glyph, embedded');
  // named in EmbeddedTtfIgnore: glyph indexes would mean nothing without
  // the program - the simple font, unembedded
  s := NoSimpleCmapPdf(aFamily, false, pdfaNone, 0, true);
  CheckEqual(CountOccurrences('(Ab c) Tj', s), 2, 'ignored: simple font');
  Check(PosEx('/FontFile2', s) = 0, 'ignored: no program');
  // PDF/A embeds: no simple font left for a rule to fail
  raised := false;
  try
    s := NoSimpleCmapPdf(aFamily, false, pdfa3U);
  except
    raised := true;
  end;
  Check(not raised, 'PDF/A-3U saves');
  Check(PosEx('/Subtype/TrueType', s) = 0, 'PDF/A: no simple font');
end;

procedure TPdfSmokeTests.TestShapedFallback;
var
  arabicFirst, latinFirst: RawUtf8;
  s: RawByteString;
  rtl: boolean;
  raised: boolean;
begin
  { a part of a shaped line the main font lacks glyphs for - the Latin of a
    line in the Arabic test font - is shaped again in the fallback face and
    drawn from it (IFontRunShaper), the Arabic still joined: Uniscribe gave
    .notdef for it, HarfBuzz one run of the whole line }
  // no shaper without libharfbuzz, nor on Windows under NO_USE_UNISCRIBE
  if FontShaper = nil then
  begin
    Check(true, 'SKIP: no text shaper');
    exit;
  end;
  Check(EnsureTestFonts, 'the test fonts registered');
  arabicFirst := ARABIC_TEXT + ' Ab';
  latinFirst := 'Ab ' + ARABIC_TEXT;
  for rtl := false to true do
  begin
    s := ShapedFallbackPdf(arabicFirst, rtl);
    Check(IsShaped(s), 'Arabic first: the Arabic joined');
    Check(not PdfTextShows(s, '0000'), 'Arabic first: no .notdef');
    // the visual order: the Arabic run left of 'Ab' on a left-to-right line,
    // right of it on a right-to-left one
    if rtl then
      CheckEqual(SansSelected(s), -1, 'Arabic first, RTL: Ab drawn first')
    else
      CheckEqual(SansSelected(s), 1, 'Arabic first, LTR: Ab drawn after');
    s := ShapedFallbackPdf(latinFirst, rtl);
    Check(IsShaped(s), 'Latin first: the Arabic joined');
    Check(not PdfTextShows(s, '0000'), 'Latin first: no .notdef');
    if rtl then
      CheckEqual(SansSelected(s), 1, 'Latin first, RTL: Ab drawn after')
    else
      CheckEqual(SansSelected(s), -1, 'Latin first, LTR: Ab drawn first');
  end;
  // no fallback: the part keeps the main font, as before
  s := ShapedFallbackPdf(arabicFirst, false, false);
  CheckEqual(SansSelected(s), 0, 'fallback off: no Test Sans');
  // PDF/A forbids .notdef: no way out raises
  raised := false;
  try
    ShapedFallbackPdf(arabicFirst, false, false, pdfa3U);
  except
    on E: EPdfInvalidOperation do
      raised := Pos('PDF/A', E.Message) > 0;
  end;
  Check(raised, 'PDF/A without a fallback raises');
end;

procedure TPdfSmokeTests.TestShapedAfterFallback;
const
  /// देव then عربي: Devanagari, which the main font lacks, then Arabic
  MIXED_TEXT = {$ifdef HASCODEPAGE}
    #$0926#$0947#$0935#$0639#$0631#$0628#$064A {$else}
    #$E0#$A4#$A6#$E0#$A5#$87#$E0#$A4#$B5#$D8#$B9#$D8#$B1#$D8#$A8#$D9#$8A {$endif};
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  s: RawByteString;
begin
  { Uniscribe draws an item it cannot shape in the main font unshaped, and its
    characters then come from the fallback font; the shaped item after it drew
    the main font's glyph IDs in the fallback font, which was still active -
    a measured face: it runs where Nirmala UI is the fallback taken, on
    Windows, and adds nothing elsewhere. Since the fallback step the
    Devanagari item is shaped again in the fallback face (TestShapedFallback
    covers that on every platform) }
  Check(EnsureTestFonts, 'the test fonts registered');
  {$ifdef OSWINDOWS}
  if not SystemFaceExtra(self, 'Nirmala UI') or
     (FontShaper = nil) then // NO_USE_UNISCRIBE: nothing is shaped
    exit;
  {$endif OSWINDOWS}
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, 0, pdfaNone);
    try
      PDF.CompressionMethod := cmNone;
      PDF.EmbeddedTTF := true;
      PDF.FontFallBackName := 'Nirmala UI';
      PDF.AddPage;
      PDF.UseUniscribe := true;
      PDF.Canvas.SetFont(ARABIC_FONT, 24, [], PDF_DEFAULT_CHARSET);
      DrawUtf8Text(PDF, 40, 650, MIXED_TEXT);
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    s := StreamToRaw(Stream);
  finally
    Stream.Free;
  end;
  // on Windows the face is there: a fallback not taken is the regression
  {$ifdef OSWINDOWS}
  if not Check(Pos(RawByteString('NirmalaUI'), s) > 0,
       'the Nirmala UI fallback is taken') then
    exit;
  {$else}
  if Pos(RawByteString('NirmalaUI'), s) = 0 then
    exit; // no Nirmala UI here
  {$endif OSWINDOWS}
  Check(IsShaped(s), 'the Arabic item is shaped');
  CheckEqual(CountOccurrences('> Tj'#10'<', s), 0,
    'the shaped item switches back to the main font after the fallback');
end;

type
  // a shaper giving one shaped run of glyph $0024 with the outcome asked for
  TFixedRunShaper = class(TInterfacedObject, IFontShaper)
  public
    Outcome: TFontShapeOutcome;
    // leaves Kind at its zero value, fskPlain
    KindUnset: boolean;
    // adds a second, plain run of no code unit - which the contract excludes
    EmptyRun: boolean;
    // the glyph and advance of the run, if not 0: else $0024 and 500
    GlyphId: word;
    Advance: integer;
    // a .notdef of advance 600 before that glyph
    NotdefFirst: boolean;
    function Shape(Text: PWideChar; Len: integer; Font: TFontHandle;
      RightToLeft: boolean; out Runs: TFontShapedRuns): boolean;
  end;

function TFixedRunShaper.Shape(Text: PWideChar; Len: integer; Font: TFontHandle;
  RightToLeft: boolean; out Runs: TFontShapedRuns): boolean;
begin
  SetLength(Runs, 1);
  if not KindUnset then
    Runs[0].Kind := fskShaped;
  Runs[0].Outcome := Outcome;
  Runs[0].TextStart := 0;
  Runs[0].TextLen := Len;
  SetLength(Runs[0].Glyphs, 1);
  Runs[0].Glyphs[0] := $24;
  if GlyphId <> 0 then
    Runs[0].Glyphs[0] := GlyphId;
  SetLength(Runs[0].Advances, 1);
  Runs[0].Advances[0] := 500;
  if Advance <> 0 then
    Runs[0].Advances[0] := Advance;
  SetLength(Runs[0].Offsets, 1);
  if NotdefFirst then
  begin
    SetLength(Runs[0].Glyphs, 2);
    Runs[0].Glyphs[1] := Runs[0].Glyphs[0];
    Runs[0].Glyphs[0] := 0;
    SetLength(Runs[0].Advances, 2);
    Runs[0].Advances[1] := Runs[0].Advances[0];
    Runs[0].Advances[0] := 600;
    SetLength(Runs[0].Offsets, 2);
  end;
  if EmptyRun then
  begin
    SetLength(Runs, 2);
    Runs[1].Kind := fskPlain;
    Runs[1].Outcome := fsoDone;
    Runs[1].TextStart := Len;
    Runs[1].TextLen := 0;
  end;
  result := true;
end;

procedure TPdfSmokeTests.TestTaggedNotdef;
var
  saved: IFontShaper;
  fixed: TFixedRunShaper;

  // the Arabic line, tagged without a fallback font: '' if nothing raised
  function ShapedError(aOutcome: TFontShapeOutcome): string;
  var
    PDF: TPdfDocument;
  begin
    result := '';
    fixed.Outcome := aOutcome;
    try
      PDF := TPdfDocument.Create;
      try
        PDF.EmbeddedTTF := true;
        PDF.UseFontFallBack := false;
        PDF.Tagged := true;
        PDF.AddPage;
        PDF.UseUniscribe := true;
        PDF.Canvas.SetFont(ARABIC_FONT, 24, [], PDF_DEFAULT_CHARSET);
        DrawUtf8Text(PDF, 40, 650, ARABIC_TEXT);
      finally
        PDF.Free;
      end;
    except
      on E: EPdfInvalidOperation do
        result := E.Message;
    end;
  end;

begin
  // a tagged document claims PDF/UA-1, which forbids .notdef as PDF/A does
  // (ISO 14289-1 7.21.8)
  Check(EnsureTestFonts, 'the test fonts registered');
  Check(TaggedNotdefRaises(false), 'tagged, no fallback: DrawUtf8Text raises');
  Check(TaggedNotdefRaises(true), 'tagged, no fallback: TextOut raises');
  { the shaped path: a run the shaper reports with missing glyphs, in a face
    that has every character - only the guard of shaped runs can raise }
  saved := FontShaper;
  fixed := TFixedRunShaper.Create;
  FontShaper := fixed;
  try
    Check(ShapedError(fsoDone) = '', 'tagged, shaped, all glyphs: no raise');
    Check(Pos('PDF/UA: ', ShapedError(fsoMissingGlyphs)) = 1,
      'tagged, shaped, a glyph missing: raises');
  finally
    FontShaper := saved;
  end;
end;

procedure TPdfSmokeTests.TestShapedZeroWidthGlyph;
var
  saved: IFontShaper;
  fixed: TFixedRunShaper;
  s: RawByteString;
begin
  { mORMot Test Arabic glyph 177: out of the cmap, hmtx advance 0 - /W says
    0, so the shaper's advance of 120 has to come from the TJ array; a
    width of 0 was taken for 'unknown', and the glyph drawn in a plain Tj }
  Check(EnsureTestFonts, 'the test fonts registered');
  saved := FontShaper;
  fixed := TFixedRunShaper.Create;
  FontShaper := fixed;
  try
    fixed.Outcome := fsoDone;
    fixed.GlyphId := 177;
    fixed.Advance := 120;
    s := ShapedPdf(ARABIC_FONT, ARABIC_TEXT, true, false);
  finally
    FontShaper := saved;
  end;
  Check(Pos(RawByteString('> -120] TJ'), s) > 0, 'the advance through TJ');
  { a .notdef is not in /W: the viewer takes /DW, as the measure does - no
    correction to the shaper's advance after it }
  saved := FontShaper;
  fixed := TFixedRunShaper.Create;
  FontShaper := fixed;
  try
    fixed.Outcome := fsoMissingGlyphs;
    fixed.NotdefFirst := true;
    s := ShapedPdf(ARABIC_FONT, ARABIC_TEXT, true, false);
  finally
    FontShaper := saved;
  end;
  Check(Pos(RawByteString('<0000><'), s) > 0, 'the .notdef moves by /DW');
end;

procedure TPdfSmokeTests.TestShapedRunOutcomeUnset;
var
  saved: IFontShaper;
  fixed: TFixedRunShaper;
  plain: RawByteString;

  // the text object of the page: the one line ShapedPdf() draws
  function TextObject(const aPdf: RawByteString): RawByteString;
  var
    b: integer;
  begin
    b := Pos(RawByteString('BT'#10), aPdf);
    result := Copy(aPdf, b, PosEx('ET'#10, aPdf, b) - b);
  end;

  function Drawn(aOutcome: TFontShapeOutcome): RawByteString;
  begin
    fixed.Outcome := aOutcome;
    result := TextObject(ShapedPdf(ARABIC_FONT, ARABIC_TEXT, true, false));
  end;

begin
  { fsoUnknown is the zero value of TFontShapeOutcome, fskPlain that of
    TFontShapeKind: a run whose shaper never set either is drawn unshaped,
    whatever the other says }
  saved := FontShaper;
  fixed := TFixedRunShaper.Create;
  FontShaper := fixed;
  try
    plain := TextObject(ShapedPdf(ARABIC_FONT, ARABIC_TEXT, false, false));
    Check(plain <> '', 'the unshaped line is drawn');
    // shaped: the run's one glyph, in Tj or TJ
    Check(Pos(RawByteString('<0024>'), Drawn(fsoDone)) > 0,
      'a run with fsoDone is drawn as shaped');
    Check(Drawn(fsoUnknown) = plain,
      'a run left at fsoUnknown is drawn as without shaping');
    // and the same for Kind: fskPlain wins over fsoDone
    fixed.KindUnset := true;
    Check(Drawn(fsoDone) = plain,
      'a run left at fskPlain is drawn as without shaping');
    fixed.KindUnset := false;
    // a run of no code unit breaks the contract: the whole text goes the
    // simple path (it used to write a #0 through a nil buffer)
    fixed.EmptyRun := true;
    Check(Drawn(fsoDone) = plain, 'an empty run leaves the text unshaped');
  finally
    FontShaper := saved;
  end;
end;

procedure TPdfSmokeTests.TestZeroRealIsWritten;
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  s: RawByteString;
begin
  { a TPdfReal of 0 came out empty under FPC, whose Grisu conversion writes
    '0' where Str() writes '0.00': the outline zoom and alpha 0 lost their
    operand, e.g. /XYZ 0 700 ] (found by layer1_demo, R-23) }
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create({AUseOutlines=}true);
    try
      PDF.CompressionMethod := cmNone;
      PDF.AddPage;
      PDF.CreateOutline('Top', 1, 700);
      PDF.Canvas.SetFillAlpha(0);
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    s := StreamToRaw(Stream);
    Check(Pos(RawByteString('/XYZ 0 700 0]'), s) > 0, 'outline zoom 0 written');
    Check(Pos(RawByteString('/ca 0'), s) > 0, 'fill alpha 0 written');
  finally
    Stream.Free;
  end;
end;

procedure TPdfSmokeTests.TestZeroInMatrix;
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  s: RawByteString;
begin
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create;
    try
      PDF.CompressionMethod := cmNone;
      PDF.AddPage;
      PDF.Canvas.GSave;
      PDF.Canvas.ConcatToCTM(57, 0, 0, -57, 0.5, 0);
      PDF.Canvas.GRestore;
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    s := StreamToRaw(Stream);
    Check(PosEx('57.000000 0 0 -57.000000 0.500000 0 cm', s) > 0,
      'a 0 of the matrix is written as 0');
  finally
    Stream.Free;
  end;
end;

// the header of a plain document drawn with SetFillAlpha (Stroke false) or
// SetStrokeAlpha (Stroke true)
function AlphaHeader(Stroke: boolean): RawByteString;
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
begin
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create;
    try
      PDF.AddPage;
      if Stroke then
        PDF.Canvas.SetStrokeAlpha(0.5)
      else
        PDF.Canvas.SetFillAlpha(0.5);
      PDF.Canvas.Rectangle(10, 10, 100, 100);
      PDF.Canvas.FillStroke;
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    result := copy(StreamToRaw(Stream), 1, 8);
  finally
    Stream.Free;
  end;
end;

procedure TPdfSmokeTests.TestAlphaNeedsPdf14;
begin
  { /ca and /CA are PDF 1.4 entries: a plain document wrote them under a
    %PDF-1.3 header }
  CheckEqual(AlphaHeader(false), '%PDF-1.4', 'fill alpha');
  CheckEqual(AlphaHeader(true), '%PDF-1.4', 'stroke alpha');
end;

procedure TPdfSmokeTests.TestTextRiseNegative;
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  s: RawByteString;
  rise: integer;
begin
  { the rise was a word: a subscript's -3 came out as 65533 Ts, the text
    drawn far above the page }
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create;
    try
      PDF.CompressionMethod := cmNone;
      PDF.AddPage;
      PDF.Canvas.BeginText;
      rise := -3;
      PDF.Canvas.SetTextRise(rise);
      PDF.Canvas.SetTextRise(2.5);
      PDF.Canvas.EndText;
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    s := StreamToRaw(Stream);
    Check(Pos(RawByteString(#10'-3 Ts'#10), s) > 0, 'a negative rise');
    Check(Pos(RawByteString(#10'2.5 Ts'#10), s) > 0, 'a fraction');
  finally
    Stream.Free;
  end;
end;

function Nibble(c: AnsiChar): integer;
begin
  case c of
    '0'..'9':
      result := ord(c) - ord('0');
    'A'..'F':
      result := ord(c) - ord('A') + 10;
    'a'..'f':
      result := ord(c) - ord('a') + 10;
  else
    result := 0;
  end;
end;

{ the literal or hex string after Key in s, as bytes: (..) unescaped, <..>
  decoded - '' if not found }
function PdfStringAfter(const s, Key: RawByteString): RawByteString;
var
  p, n, v: integer;
begin
  result := '';
  p := PosEx(Key, s);
  if p = 0 then
    exit;
  inc(p, length(Key));
  while (p <= length(s)) and
        (s[p] = ' ') do
    inc(p);
  if p > length(s) then
    exit;
  if s[p] = '<' then
  begin
    inc(p);
    while (p + 1 <= length(s)) and
          (s[p] <> '>') do
    begin
      result := result + AnsiChar(Nibble(s[p]) shl 4 + Nibble(s[p + 1]));
      inc(p, 2);
    end;
    exit;
  end;
  if s[p] <> '(' then
    exit;
  inc(p);
  while (p <= length(s)) and
        (s[p] <> ')') do
  begin
    if s[p] = '\' then
    begin
      inc(p);
      case s[p] of
        'n':
          result := result + #10;
        'r':
          result := result + #13;
        't':
          result := result + #9;
        'b':
          result := result + #8;
        'f':
          result := result + #12;
        '0'..'7':
          begin
            v := 0;
            n := 0;
            while (n < 3) and
                  (s[p] in ['0'..'7']) do
            begin
              v := v * 8 + ord(s[p]) - ord('0');
              inc(p);
              inc(n);
            end;
            result := result + AnsiChar(v);
            continue;
          end;
      else
        result := result + s[p]; // \( \) \\
      end;
    end
    else
      result := result + s[p];
    inc(p);
  end;
end;

{ the literal string after Key followed by '(': inside a literal AddEscape
  writes '(' as \(, so the random bytes of an earlier string are no match }
function PdfLiteralAfter(const s, Key: RawByteString): RawByteString;
var
  p: integer;
begin
  // no Key + '(': FPC 3.2.2 Win32 may drop a RawByteString operand of a +
  p := PosEx(Key, s);
  while (p > 0) and
        (copy(s, p + length(Key), 1) <> '(') do
    p := PosEx(Key, s, p + 1);
  if p = 0 then
    result := ''
  else
    result := PdfStringAfter(copy(s, p, maxInt), Key);
end;

procedure TPdfSmokeTests.TestEscapeBackspace;
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  s: RawByteString;
begin
  { ISO 32000-1 7.3.4.2 defines \b; a reader takes \B as a plain B }
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, 0, pdfaNone);
    try
      PDF.CompressionMethod := cmNone;
      PDF.Info.Data.AddItemText('Subject', 'a'#8'b');
      PDF.AddPage;
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    s := StreamToRaw(Stream);
    Check(PosEx('(a\bb)', s) > 0, 'a backspace written as \b');
    CheckEqual(PdfStringAfter(s, '/Subject'), 'a'#8'b', 'and read back');
  finally
    Stream.Free;
  end;
end;

{$ifndef NO_USE_PDFSECURITY}

procedure TPdfSmokeTests.TestEncryptedUnicodeString;
const
  // omega alpha beta: no WinAnsi character, so a <FEFF...> text string
  GREEK: RawUtf8 = {$ifdef HASCODEPAGE} #$03C9#$03B1#$03B2
    {$else} #$CF#$89#$CE#$B1#$CE#$B2 {$endif};
  PLAIN: array[0..7] of byte = ($FE, $FF, $03, $C9, $03, $B1, $03, $B2);
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  s, title, author: RawByteString;
  i: integer;
  ok: boolean;
begin
  { RC4 restarts its key stream for each string of an object: the plain
    ASCII Author of the same Info dictionary gives the key stream, which
    must decrypt the Title to its BOM and big-endian UTF-16 }
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, 0, pdfaNone,
      TPdfEncryption.New(elRC4_128, '', 'owner', PDF_PERMISSION_ALL));
    try
      PDF.CompressionMethod := cmNone;
      PDF.Info.Data.AddItemTextUtf8('Title', GREEK);
      PDF.Info.Data.AddItemText('Author', 'AAAAAAAA');
      PDF.AddPage;
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    s := StreamToRaw(Stream);
    title := PdfStringAfter(s, '/Title');
    author := PdfStringAfter(s, '/Author');
    CheckEqual(length(title), 8, 'BOM and three characters, encrypted');
    CheckEqual(length(author), 8, 'the author, encrypted');
    ok := (length(title) = 8) and
          (length(author) = 8);
    if ok then
      for i := 1 to 8 do
        if ord(title[i]) xor ord(author[i]) xor ord('A') <> PLAIN[i - 1] then
          ok := false;
    Check(ok, 'the title decrypts to FEFF and UTF-16BE');
  finally
    Stream.Free;
  end;
end;

type
  // the file key and the password hash of the AES-256 handler
  TPdfEncryptionAES256Key = class(TPdfEncryptionAES256);

// the file key that Pwd unwraps from Wrapped (/UE or /OE) by the key salt of
// Key (/U or /O), all zero when Pwd does not match its validation salt
function UnwrapAES256Key(const Pwd, Key, Wrapped, UserKey: RawByteString): THash256;
var
  h: THash256;
  aes: TAesCbc;
begin
  FillZero(result);
  if (length(Key) <> 48) or
     (length(Wrapped) <> 32) then
    exit;
  TPdfEncryptionAES256Key.Hash2B(pointer(Pwd), length(Pwd), @Key[33],
    pointer(UserKey), length(UserKey), h);
  if not CompareMem(@h, pointer(Key), 32) then
    exit;
  TPdfEncryptionAES256Key.Hash2B(pointer(Pwd), length(Pwd), @Key[41],
    pointer(UserKey), length(UserKey), h);
  aes := TAesCbc.Create(h, 256); // IV = 0, no padding
  try
    aes.Decrypt(pointer(Wrapped), @result, 32);
  finally
    aes.Free;
  end;
end;

const
  AES256_SUBJECT = 'Hello AES-256 !'; // 15 bytes: one block once padded

// a page of text encrypted with elAES_256, and its file key
function SavedAES256(const User: string; out Key: THash256): RawByteString;
var
  PDF: TPdfDocument;
  Enc: TPdfEncryption;
  Stream: TMemoryStream;
begin
  FillZero(Key);
  result := '';
  Enc := TPdfEncryption.New(elAES_256, User, 'owner', PDF_PERMISSION_NOMODIF);
  if Enc = nil then
    exit;
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, 0, pdfaNone, Enc);
    try
      PDF.CompressionMethod := cmNone;
      PDF.Info.Subject := AES256_SUBJECT;
      PDF.AddPage;
      UseSansFont(PDF, 12);
      DrawUtf8Text(PDF, 40, 740, 'Encrypted words');
      PDF.SaveToStream(Stream);
      Key := TPdfEncryptionAES256Key(Enc).fFileKey; // freed with PDF
    finally
      PDF.Free;
    end;
    result := StreamToRaw(Stream);
  finally
    Stream.Free;
  end;
end;

procedure TPdfSmokeTests.TestAesEmptyStringAndStream;
var
  level: TPdfEncryptionLevel;
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  s, dict: RawByteString;
  p, b, e: integer;
begin
  for level := elAES_128 to elAES_256 do
  begin
    Stream := TMemoryStream.Create;
    try
      PDF := TPdfDocument.Create(false, 0, pdfaNone,
        TPdfEncryption.New(level, '', 'owner', PDF_PERMISSION_ALL));
      try
        PDF.CompressionMethod := cmNone;
        PDF.AddPage;
        PDF.CreateFileAttachmentFrom('', 'empty.txt', '', 'text/plain', 0, 0);
        PDF.SaveToStream(Stream);
      finally
        PDF.Free;
      end;
      s := StreamToRaw(Stream);
    finally
      Stream.Free;
    end;
    // the empty /Desc: '(' then encrypted bytes, not ')' at once
    p := PosEx('/Desc', s);
    if p > 0 then
    begin
      inc(p, 5);
      while (p < length(s)) and
            (s[p] = ' ') do
        inc(p);
    end;
    Check((p > 0) and
          (s[p] = '(') and
          (s[p + 1] <> ')'), 'the empty /Desc is encrypted');
    // the dictionary of the embedded file stream
    p := PosEx('/Type/EmbeddedFile', s);
    b := p;
    while (b > 1) and
          not ((s[b] = '<') and (s[b - 1] = '<')) do
      dec(b);
    e := PosEx('stream', s, p);
    dict := '';
    if (p > 0) and
       (e > p) then
      dict := copy(s, b, e - b);
    Check(PosEx('/Length 32', dict) > 0, 'the empty file is an IV and a block');
  end;
end;

{$ifdef UNICODE}
// true if TPdfEncryption.New refuses the passwords
function AES256PasswordRaises(const User, Owner: string): boolean;
begin
  result := false;
  try
    TPdfEncryption.New(elAES_256, User, Owner, PDF_PERMISSION_NOMODIF).Free;
  except
    on EPdfInvalidOperation do
      result := true;
  end;
end;
{$endif UNICODE}

// the 16 bytes that begin the first stream of an encrypted document: its IV
function FirstStreamIV(const Pdf: RawByteString): RawByteString;
var
  p: PtrInt;
begin
  result := '';
  p := PosEx('stream'#10, Pdf);
  if p > 0 then
    result := copy(Pdf, p + 7, 16);
end;

procedure TPdfSmokeTests.TestAES128IVNotPredictable;
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  iv: array[0..1] of RawByteString;
  i: integer;
begin
  for i := 0 to 1 do
  begin
    // the same seed: a generator with nothing unpredictable repeats its IVs
    SharedRandom.Generator.SeedGenerator(QWord(20261222));
    Stream := TMemoryStream.Create;
    try
      PDF := TPdfDocument.Create(false, 0, pdfaNone,
        TPdfEncryption.New(elAES_128, '', 'owner', PDF_PERMISSION_ALL));
      try
        PDF.StandardFontsReplace := true;
        PDF.Info.CreationDate := 46000.5;
        PDF.AddPage;
        PDF.Canvas.SetFont('Helvetica', 12, []);
        PDF.Canvas.TextOut(40, 700, 'Same');
        PDF.SaveToStream(Stream, 46000.5);
      finally
        PDF.Free;
      end;
      iv[i] := FirstStreamIV(StreamToRaw(Stream));
    finally
      Stream.Free;
    end;
  end;
  SharedRandom.Seed(nil, 0); // back to an unpredictable state
  CheckEqual(length(iv[0]), 16, 'an IV read');
  Check(iv[0] <> iv[1], 'the IVs differ under the same SharedRandom seed');
end;

type
  // reports the size of a stream of 2,147,483,616 bytes once encrypted:
  // one past High(integer) - no such buffer is allocated
  TPdfEncryptionHugeAES = class(TPdfEncryptionAES128)
  public
    function GetEncryptedSize(InSize: cardinal): cardinal; override;
  end;

function TPdfEncryptionHugeAES.GetEncryptedSize(InSize: cardinal): cardinal;
begin
  if InSize >= 1000 then // the content stream, not a string
    result := $80000000
  else
    result := inherited GetEncryptedSize(InSize);
end;

procedure TPdfSmokeTests.TestEncryptedStreamPast2GiBRaises;
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  i: integer;
  raised: boolean;
begin
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, 0, pdfaNone,
      TPdfEncryptionHugeAES.Create(elAES_128, PDF_PERMISSION_ALL, '', 'owner'));
    try
      PDF.CompressionMethod := cmNone;
      PDF.StandardFontsReplace := true;
      PDF.AddPage;
      PDF.Canvas.SetFont('Helvetica', 12, []);
      for i := 1 to 60 do
        PDF.Canvas.TextOut(40, 800 - i * 12, 'A line of the content stream');
      raised := false;
      try
        PDF.SaveToStream(Stream);
      except
        on EPdfInvalidOperation do
          raised := true;
      end;
      Check(raised, 'EPdfInvalidOperation, not an access violation');
    finally
      PDF.Free;
    end;
    Check(PosEx('/Length -', StreamToRaw(Stream)) = 0, 'no negative /Length written');
  finally
    Stream.Free;
  end;
end;

type
  // FreeInstance runs after the destructors, before the memory is released:
  // what the fields hold then is what a heap read would find
  TPdfEncryptionWipeRC4 = class(TPdfEncryptionRC4MD5)
  public
    procedure FreeInstance; override;
  end;
  TPdfEncryptionWipeAES = class(TPdfEncryptionAES128)
  public
    procedure FreeInstance; override;
  end;

var
  WipeKeyLen: integer;     // the key length seen, -1 before a free
  WipeKeyZero: boolean;    // the file key all zero
  WipeStateZero: boolean;  // the RC4 state all zero

procedure TPdfEncryptionWipeRC4.FreeInstance;
begin
  WipeKeyLen := length(fInternalKey);
  WipeKeyZero := (fInternalKey <> nil) and
    IsZero(pointer(fInternalKey), length(fInternalKey));
  WipeStateZero := IsZero(@fLastRC4Key, SizeOf(fLastRC4Key));
  inherited FreeInstance;
end;

procedure TPdfEncryptionWipeAES.FreeInstance;
begin
  WipeKeyLen := length(fInternalKey);
  WipeKeyZero := (fInternalKey <> nil) and
    IsZero(pointer(fInternalKey), length(fInternalKey));
  WipeStateZero := true;
  inherited FreeInstance;
end;

procedure TPdfSmokeTests.TestEncryptionKeyWiped;
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  enc: TPdfEncryption;
  kind: integer;
begin
  for kind := 0 to 1 do
  begin
    if kind = 0 then
      enc := TPdfEncryptionWipeRC4.Create(elRC4_128, PDF_PERMISSION_ALL, '', 'owner')
    else
      enc := TPdfEncryptionWipeAES.Create(elAES_128, PDF_PERMISSION_ALL, '', 'owner');
    WipeKeyLen := -1;
    Stream := TMemoryStream.Create;
    try
      PDF := TPdfDocument.Create(false, 0, pdfaNone, enc);
      try
        PDF.StandardFontsReplace := true;
        PDF.AddPage;
        PDF.Canvas.SetFont('Helvetica', 12, []);
        PDF.Canvas.TextOut(40, 700, 'Secret');
        PDF.SaveToStream(Stream);
      finally
        PDF.Free; // frees enc
      end;
    finally
      Stream.Free;
    end;
    CheckEqual(WipeKeyLen, 16, 'the handler freed with its 16-byte key');
    Check(WipeKeyZero, 'the file key erased');
    Check(WipeStateZero, 'the RC4 state erased');
  end;
end;

procedure TPdfSmokeTests.TestEncryptionAES256;
const
  // Algorithm 2.B (ISO 32000-2 7.6.4.3.4) for salt 1..8:
  // 'user' alone, 'owner' with the user key 100..147
  USERHASH: THash256 = (
    $17, $42, $4B, $40, $EA, $D3, $66, $F7, $DD, $EF, $0F, $F0, $73, $60, $8A,
    $A6, $8B, $A7, $01, $71, $4B, $5C, $EF, $34, $09, $B9, $4C, $4F, $FA, $76,
    $37, $26);
  OWNERHASH: THash256 = (
    $67, $08, $55, $51, $E2, $B2, $FD, $E5, $A1, $CB, $25, $70, $AD, $DB, $AD,
    $32, $45, $9F, $E3, $7C, $0F, $55, $3D, $1A, $34, $35, $7F, $24, $DA, $2E,
    $C6, $8F);
var
  s, d, sub, perms, body, u, o: RawByteString;
  long: RawUtf8;
  salt: array[0..7] of byte;
  ukey: array[0..47] of byte;
  key, h: THash256;
  aes: TAesAbstract;
  i, p, e, text: integer;
begin
  for i := 0 to high(salt) do
    salt[i] := i + 1;
  for i := 0 to high(ukey) do
    ukey[i] := i + 100;
  TPdfEncryptionAES256Key.Hash2B(PAnsiChar('user'), 4, @salt, nil, 0, h);
  Check(CompareMem(@h, @USERHASH, 32), 'Algorithm 2.B, user');
  TPdfEncryptionAES256Key.Hash2B(PAnsiChar('owner'), 5, @salt, @ukey,
    SizeOf(ukey), h);
  Check(CompareMem(@h, @OWNERHASH, 32), 'Algorithm 2.B, owner');
  s := SavedAES256('user', key);
  if CheckFailed(s <> '', 'elAES_256 is implemented') then
    exit;
  // the R=6 handler, as PDF 1.7 with the Adobe extension level 8
  Check(copy(s, 1, 8) = '%PDF-1.7', 'header');
  Check(PosEx('/V 5', s) > 0, 'V');
  Check(PosEx('/AESV3', s) > 0, 'crypt filter');
  Check(PosEx('/ExtensionLevel 8', s) > 0, 'Adobe extension');
  // a key's bytes inside an earlier random literal are no match
  CheckEqual(PdfLiteralAfter('/O(ab/UEcd)/UE(xyz)', '/UE'), 'xyz', 'skips /O');
  // the encryption dictionary from /R on: no match within encrypted bytes
  d := copy(s, PosEx('/R 6', s), maxInt);
  Check(length(d) < length(s), 'R');
  // both passwords unwrap the file key, another one does not
  u := PdfLiteralAfter(d, '/U');
  o := PdfLiteralAfter(d, '/O');
  h := UnwrapAES256Key('user', u, PdfLiteralAfter(d, '/UE'), '');
  Check(CompareMem(@h, @key, 32), 'the user password');
  h := UnwrapAES256Key('owner', o, PdfLiteralAfter(d, '/OE'), u);
  Check(CompareMem(@h, @key, 32), 'the owner password');
  h := UnwrapAES256Key('owner', u, PdfLiteralAfter(d, '/UE'), '');
  Check(IsZero(h), 'the owner password is no user password');
  FillZero(h);
  // the xref stream stays in clear, no object stream
  Check(PosEx('/XRef', s) > 0, 'xref stream');
  Check(PosEx('/ObjStm', s) = 0, 'no object stream');
  // /Perms: P little-endian, FFFFFFFF, 'T', 'adb'
  perms := PdfLiteralAfter(d, '/Perms');
  if CheckEqual(length(perms), 16, 'Perms') then
  begin
    aes := TAesEcb.Create(key, 256);
    try
      aes.Decrypt(pointer(perms), pointer(perms), 16);
    finally
      aes.Free;
    end;
    Check(copy(perms, 9, 4) = 'Tadb', 'Perms marker');
    p := PosEx('/P ', d);
    Check((p > 0) and
          (PInteger(perms)^ = GetInteger(@d[p + 3])), 'Perms holds P');
  end;
  // each string: a random IV, AES-256-CBC with the file key, PKCS#7 padding
  sub := PdfStringAfter(s, '/Subject');
  CheckEqual(length(sub), 16 + 16, 'IV and one padded block');
  aes := TAesCbc.Create(key, 256);
  try
    Check(aes.DecryptPkcs7(sub, true, false) = AES256_SUBJECT,
      'the string decrypts');
    // the page content: the stream that decrypts to a text object
    text := 0;
    p := PosEx('stream'#10, s);
    while p > 0 do
    begin
      inc(p, 7);
      e := PosEx(#10'endstream', s, p);
      if e = 0 then
        break;
      body := aes.DecryptPkcs7(copy(s, p, e - p), true, false);
      if PosEx('BT', body) > 0 then
        inc(text);
      p := PosEx('stream'#10, s, e + 10);
    end;
    CheckEqual(text, 1, 'the content stream decrypts');
  finally
    aes.Free;
  end;
  // a password is cut at 127 bytes: those unwrap the key, all 130 hashed
  // uncut do not
  SetLength(long, 130);
  FillCharFast(pointer(long)^, 130, ord('L'));
  s := SavedAES256(Utf8ToString(long), key);
  d := copy(s, PosEx('/R 6', s), maxInt);
  u := PdfLiteralAfter(d, '/U');
  h := UnwrapAES256Key(copy(long, 1, 127), u, PdfLiteralAfter(d, '/UE'), '');
  Check(CompareMem(@h, @key, 32), 'the first 127 bytes of a password');
  h := UnwrapAES256Key(long, u, PdfLiteralAfter(d, '/UE'), '');
  Check(IsZero(h), 'not all 130 bytes, uncut');
  FillZero(h);
  FillZero(key);
  {$ifdef UNICODE}
  // a surrogate without its pair would be cut or changed in UTF-8, down to an
  // empty password: refused; a pair is one character
  Check(AES256PasswordRaises(WideChar($D800), 'owner'), 'user: high alone');
  Check(AES256PasswordRaises('user', WideChar($D800)), 'owner: high alone');
  Check(AES256PasswordRaises('abc' + WideChar($DC00) + 'def', 'owner'),
    'user: low alone');
  Check(AES256PasswordRaises('user', 'abc' + WideChar($D800) + 'defgh'),
    'owner: high before a letter');
  Check(not AES256PasswordRaises('user',
    'abc' + WideChar($D83D) + WideChar($DE00)), 'a pair accepted');
  {$endif UNICODE}
end;

type
  // the object number an encryption key is computed from
  TPdfDocumentObjectNumber = class(TPdfDocument);

procedure TPdfSmokeTests.TestUnicodeHexNotEncrypted;
const
  AB: array[0..1] of WideChar = ('A', 'B');
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  W: TPdfWrite;
begin
  { a content stream is encrypted as a whole: a string in it, such as an
    /Alt text, must not be encrypted a second time }
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, 0, pdfaNone,
      TPdfEncryption.New(elRC4_128, '', 'owner', PDF_PERMISSION_ALL));
    try
      // object 0 is never written, and its RC4 key never computed
      TPdfDocumentObjectNumber(PDF).fCurrentObjectNumber := 5;
      W := TPdfWrite.Create(PDF, Stream);
      try
        W.AddUnicodeHex(@AB, 2);
        W.Save;
      finally
        W.Free;
      end;
    finally
      PDF.Free;
    end;
    CheckEqual(StreamToRaw(Stream), '00410042', 'plain big-endian hex');
  finally
    Stream.Free;
  end;
end;

{$endif NO_USE_PDFSECURITY}

procedure TPdfSmokeTests.TestWriterRealNumbers;
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  W: TPdfWrite;
  inf, nan: double;
  s, up, fill: RawByteString;
  words: array of RawByteString;
  i, j, n, digits: integer;
  zero, plain: boolean;
  {$ifndef DOUBLETOSHORT_USEGRISU}
  str35, str38: ShortString;
  {$endif DOUBLETOSHORT_USEGRISU}
begin
  {$ifndef DOUBLETOSHORT_USEGRISU}
  // why the writers clamp to 1E35: Str() of Delphi writes an exponent above
  str35 := '';
  str38 := '';
  Str(1E35:0:2, str35);
  Str(3.4E38:0:2, str38);
  Check(Pos('E', str35) = 0, 'Str: 1E35 in fixed notation');
  Check(Pos('E', str38) > 0, 'Str: 3.4E38 with an exponent');
  {$endif DOUBLETOSHORT_USEGRISU}
  // from their bits: no FPU operation, whatever the exception mask
  PInt64(@inf)^ := $7FF0000000000000;
  PInt64(@nan)^ := $7FF8000000000000;
  // 41 bytes left after 470: the first number needs 49, where the writers
  // checked for 33 before they formatted it
  SetLength(fill, 470);
  FillChar(pointer(fill)^, 470, ord(' '));
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create;
    try
      W := TPdfWrite.Create(PDF, Stream);
      try
        W.Add(fill);
        W.AddWithSpace(-1E30, 15);
        W.AddWithSpace(inf).AddWithSpace(-inf).AddWithSpace(nan);
        W.Add(inf).Add(' ').Add(nan).Add(' ');
        W.AddWithSpace(inf, 6).AddWithSpace(nan, 6);
        W.AddWithSpace(1, 100).AddWithSpace(1E-16, 16);
        W.AddWithSpace(1E300).AddWithSpace(-1E300, 6);
        W.AddWithSpace(3.4E38, 2).Add(1E300);
        W.Save;
      finally
        W.Free;
      end;
    finally
      PDF.Free;
    end;
    s := StreamToRaw(Stream);
  finally
    Stream.Free;
  end;
  up := UpperCase(s);
  Check((PosEx('INF', up) = 0) and
        (PosEx('NAN', up) = 0), 'no Inf or NaN: ' + string(s));
  // the numbers, split at the spaces
  n := 0;
  SetLength(words, 20);
  for i := 1 to length(s) do
    if n >= length(words) then
      break
    else if s[i] <> ' ' then
      words[n] := words[n] + s[i]
    else if words[n] <> '' then
      inc(n);
  if (n < length(words)) and
     (words[n] <> '') then
    inc(n);
  if CheckFailed(n = 14, 'fourteen numbers: ' + string(s)) then
    exit;
  // a PDF number is a sign, digits and a point (7.3.3): no exponent
  for i := 0 to n - 1 do
  begin
    plain := words[i] <> '';
    for j := 1 to length(words[i]) do
      if not (words[i][j] in ['0'..'9', '.', '-']) then
        plain := false;
    Check(plain, 'a PDF number: ' + string(words[i]));
  end;
  // its digits differ by compiler: the length is the same
  Check((copy(words[0], 1, 2) = '-1') and
        (PosEx('.', words[0]) = 33) and
        (length(words[0]) = 33 + 15), 'the long number, whole');
  for i := 1 to 7 do
  begin
    zero := true;
    for j := 1 to length(words[i]) do
      if not (words[i][j] in ['0', '.', '-']) then
        zero := false;
    Check(zero, 'Inf and NaN written as 0: ' + string(words[i]));
  end;
  CheckEqual(length(words[8]), 2 + 64, 'at most 64 decimals');
  CheckEqual(words[9], '0.0000000000000001', 'the decimals asked for');
  // at most 1E35: 36 digits before the point
  for i := 10 to 13 do
  begin
    digits := 0;
    for j := 1 to length(words[i]) do
      if words[i][j] = '.' then
        break
      else if words[i][j] in ['0'..'9'] then
        inc(digits);
    Check(digits <= 36, 'clamped: ' + string(words[i]));
  end;
end;

procedure TPdfSmokeTests.TestWinAnsiToUnicodeBlocks;
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  s, ansi: RawByteString;
  p, q, n, most: integer;
begin
  { a CMap bfchar block holds at most 100 entries (Adobe CMap specification
    5014, 7.4); a tagged WinAnsi font of more characters wrote one block }
  Check(EnsureTestFonts, 'the test fonts registered');
  ansi := '';
  for n := 33 to 126 do
    ansi := ansi + AnsiChar(n);
  for n := 161 to 255 do
    ansi := ansi + AnsiChar(n);
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, 0, pdfaNone);
    try
      PDF.CompressionMethod := cmNone;
      PDF.Tagged := true;
      PDF.AddPage;
      PDF.Canvas.BeginStructContent(psrP);
      PDF.Canvas.SetFont(TEST_SANS, 8, [], TEST_FONT_CHARSET);
      DrawUtf8Text(PDF, 20, 700, WinAnsiToUtf8(ansi));
      PDF.Canvas.EndStructContent;
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    s := StreamToRaw(Stream);
    most := 0;
    p := PosEx(' beginbfchar', s);
    while p > 0 do
    begin
      q := p - 1;
      while (q > 0) and
            (s[q] in ['0'..'9']) do
        dec(q);
      n := GetInteger(pointer(copy(s, q + 1, p - q - 1)));
      if n > most then
        most := n;
      p := PosEx(' beginbfchar', s, p + 1);
    end;
    Check(most > 0, 'a ToUnicode CMap written');
    Check(most <= 100, 'at most 100 entries per bfchar block');
    Check(PosEx('<FF> <00FF>', s) > 0, 'the last WinAnsi character mapped');
  finally
    Stream.Free;
  end;
end;

{ the /Count entry of the /Type/Outlines dictionary of s, '' if none }
function OutlinesDictionary(const s: RawByteString): RawByteString;
var
  p, b, e, c: integer;
begin
  result := '';
  p := PosEx('/Type/Outlines', s);
  if p = 0 then
    exit;
  b := p;
  while (b > 1) and
        (copy(s, b, 2) <> '<<') do
    dec(b);
  e := PosEx('>>', s, p);
  c := PosEx('/Count ', s, b);
  if (c = 0) or
     (c > e) then
    exit;
  e := c + 7;
  while (e <= length(s)) and
        (s[e] in ['0'..'9']) do
    inc(e);
  result := copy(s, c, e - c);
end;

procedure TPdfSmokeTests.TestDefaultDatesUtc;
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  utc: TDateTime;
begin
  { DateTimeToPdfDate and the XMP packet end the dates with 'Z' (ISO 32000-1
    7.9.4: local time equals UT), but the defaults came from the local Now;
    a zone east of UTC wrote a time hours ahead. On a machine in UTC this
    passes either way }
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create;
    try
      utc := NowUtc;
      CheckSame(PDF.Info.CreationDate, utc, 1 / 1440, 'CreationDate');
      PDF.AddPage;
      utc := NowUtc;
      PDF.SaveToStream(Stream);
      CheckSame(PDF.Info.ModDate, utc, 1 / 1440, 'ModDate');
    finally
      PDF.Free;
    end;
  finally
    Stream.Free;
  end;
end;

procedure TPdfSmokeTests.TestOutlineBeforePage;
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  s: RawByteString;
  raised: boolean;
begin
  { the refused entry was already in the object list: freed by the failed
    constructor and again by the document, and counted by its parent }
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create({AUseOutlines=}true);
    try
      PDF.CompressionMethod := cmNone;
      raised := false;
      try
        PDF.CreateOutline('Early', 1, 700);
      except
        on EPdfInvalidOperation do
          raised := true;
      end;
      Check(raised, 'an outline position before the first page is refused');
      PDF.AddPage;
      PDF.CreateOutline('Top', 1, 700).Opened := true;
      PDF.CreateOutline('Sub', 2, 600);
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    s := StreamToRaw(Stream);
    CheckEqual(OutlinesDictionary(s), '/Count 2',
      'the outlines count Top and Sub, not the refused one');
  finally
    Stream.Free;
  end;
end;

procedure TPdfSmokeTests.TestHorizontalScalingAsWritten;
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  s: RawByteString;
  p500, p300: PtrInt;
  plain, wide: single;
begin
  { the cache held the value TPdfPage clamps to 10..300, the stream the
    caller's: text was measured at 300% while drawn at 500%, and a following
    SetHorizontalScaling(300) found the cache equal and wrote no Tz }
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create;
    try
      PDF.CompressionMethod := cmNone;
      PDF.AddPage;
      UseSansFont(PDF);
      plain := PDF.Canvas.TextWidth('ABC');
      PDF.Canvas.SetHorizontalScaling(500);
      wide := PDF.Canvas.TextWidth('ABC');
      PDF.Canvas.SetHorizontalScaling(300);
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    s := StreamToRaw(Stream);
  finally
    Stream.Free;
  end;
  CheckSame(wide, plain * 5, 0.01, 'measured at the 500% written');
  p500 := PosEx(RawByteString('500 Tz'), s);
  p300 := 0;
  if p500 > 0 then
    p300 := PosEx(RawByteString('300 Tz'), s, p500);
  Check(p300 > 0, 'the 300 Tz after the 500 Tz is written');
end;

// the content of the /OpenAction array of a destination of type Kind with
// the given Left and Top
function OpenActionOf(Kind: TPdfDestinationType; Left, Top: integer): RawUtf8;
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  s: RawByteString;
  dest: TPdfDestination;
  p, e: PtrInt;
begin
  result := '';
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create;
    try
      PDF.CompressionMethod := cmNone;
      PDF.AddPage;
      dest := PDF.CreateDestination;
      dest.DestinationType := Kind;
      dest.Left := Left;
      dest.Top := Top;
      PDF.Root.OpenAction := dest;
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    s := StreamToRaw(Stream);
  finally
    Stream.Free;
  end;
  p := PosEx('/OpenAction[', s);
  if p = 0 then
    exit;
  p := PosEx(' R', s, p); // after the page reference
  if p = 0 then
    exit;
  inc(p, 2);
  e := PosEx(']', s, p);
  if e > p then
    result := copy(s, p, e - p);
end;

procedure TPdfSmokeTests.TestDestinationNull;
begin
  { SetElement stores a negative value as -1, but GetValue tested it
    against -100: the null branches never ran, so an unset Left or Top was
    written as -1 instead of null, which keeps the viewer's value
    (ISO 32000-1 12.3.2.2) }
  CheckEqual(OpenActionOf(dtXYZ, -1, 500), '/XYZ null 500 1', 'XYZ left');
  CheckEqual(OpenActionOf(dtXYZ, 0, -1), '/XYZ 0 null 1', 'XYZ top');
  CheckEqual(OpenActionOf(dtFitH, 0, -1), '/FitH null', 'FitH');
  CheckEqual(OpenActionOf(dtFitV, -1, 0), '/FitV null', 'FitV');
  CheckEqual(OpenActionOf(dtXYZ, 0, 700), '/XYZ 0 700 1', 'set values');
end;

// Top > Sub > SubSub and Next, all closed but Top when TopOpened
function OutlineTreePdf(TopOpened: boolean): RawByteString;
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
begin
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create({AUseOutlines=}true);
    try
      PDF.CompressionMethod := cmNone;
      PDF.AddPage;
      PDF.CreateOutline('Top', 1, 700).Opened := TopOpened;
      PDF.CreateOutline('Sub', 2, 600);
      PDF.CreateOutline('SubSub', 3, 500);
      PDF.CreateOutline('Next', 1, 400);
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    result := StreamToRaw(Stream);
  finally
    Stream.Free;
  end;
end;

procedure TPdfSmokeTests.TestOutlineCountVisible;
var
  s: RawByteString;
begin
  // ISO 32000-1 Table 152 and 153
  s := OutlineTreePdf(false);
  CheckEqual(OutlinesDictionary(s), '', 'none open: no /Count in the root');
  Check(PosEx('/Count -1/Title(Top)', s) > 0, 'Top would show Sub');
  Check(PosEx('/Count -1/Title(Sub)', s) > 0, 'Sub would show SubSub');
  Check(PosEx('/Count 0/Title(SubSub)', s) > 0, 'no descendant');
  s := OutlineTreePdf(true);
  CheckEqual(OutlinesDictionary(s), '/Count 3', 'Top open: Sub shown too');
  Check(PosEx('/Count 1/Title(Top)', s) > 0, 'Top shows Sub');
  Check(PosEx('/Count -1/Title(Sub)', s) > 0, 'Sub still closed');
end;

procedure TPdfSmokeTests.TestAddFontKeepsFallback;
var
  PDF: TPdfDocument;
begin
  { AddTrueTypeFont sorts the font list: the fallback index and the name
    cache pointed at the font that moved into their place }
  Check(EnsureTestFonts, 'the test fonts registered');
  PDF := TPdfDocument.Create(false, 0, pdfaNone);
  try
    PDF.FontFallBackName := TEST_SANS;
    CheckEqual(StringToUtf8(PDF.FontFallBackName), TEST_SANS, 'set');
    Check(PDF.AddTrueTypeFont('!sorts first'), 'a new name added');
    CheckEqual(StringToUtf8(PDF.FontFallBackName), TEST_SANS, 'kept');
  finally
    PDF.Free;
  end;
end;

procedure TPdfSmokeTests.TestAddFontKeepsCreatedFonts;
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  s: RawByteString;
begin
  { a font created before AddTrueTypeFont kept the index the sort moved: the
    next SetFont of its face did not find it and created a second one }
  Check(EnsureTestFonts, 'the test fonts registered');
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, 0, pdfaNone);
    try
      PDF.CompressionMethod := cmNone;
      PDF.AddPage;
      PDF.Canvas.SetFont(TEST_SANS, 12, [], TEST_FONT_CHARSET);
      PDF.Canvas.TextOut(40, 700, 'Before');
      PDF.AddTrueTypeFont('!sorts first');
      PDF.Canvas.SetFont(TEST_SANS, 12, [], TEST_FONT_CHARSET);
      PDF.Canvas.TextOut(40, 680, 'After');
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    s := StreamToRaw(Stream);
    CheckEqual(CountOccurrences('/BaseFont/mORMotTestSans', s), 1,
      'one font object for the face');
  finally
    Stream.Free;
  end;
end;

procedure TPdfSmokeTests.TestBaseFontPostScriptName;

  function Draw(const Family: RawUtf8; Embedded: boolean;
    Style: TPdfFontStyles): RawByteString;
  var
    PDF: TPdfDocument;
    Stream: TMemoryStream;
  begin
    Stream := TMemoryStream.Create;
    try
      PDF := TPdfDocument.Create(false, 0, pdfaNone);
      try
        PDF.CompressionMethod := cmNone;
        PDF.EmbeddedTtf := Embedded;
        PDF.AddPage;
        PDF.Canvas.SetFont(Family, 12, Style, TEST_FONT_CHARSET);
        PDF.Canvas.TextOut(40, 700, 'Name');
        PDF.SaveToStream(Stream);
      finally
        PDF.Free;
      end;
      result := StreamToRaw(Stream);
    finally
      Stream.Free;
    end;
  end;

var
  s: RawByteString;
begin
  // name ID 6, not the family name without its spaces (mORMotTestSans)
  Check(EnsureTestFonts, 'the test fonts registered');
  s := Draw(TEST_SANS, false, []);
  Check(PosEx('/BaseFont/mORMotTestSans-Regular/', s) > 0, 'not embedded');
  s := Draw(TEST_SANS, true, []);
  // behind a subset tag where a subsetter takes the font
  Check((PosEx('/BaseFont/mORMotTestSans-Regular/', s) > 0) or
        (PosEx('+mORMotTestSans-Regular/', s) > 0), 'embedded');
  // a real bold face names its style itself: no second one
  if SystemFaceExtra(self, 'Arial') then
  begin
    s := Draw('Arial', false, [pfsBold]);
    Check(PosEx('/BaseFont/Arial-BoldMT/', s) > 0, 'Arial bold');
    Check(PosEx(',Bold', s) = 0, 'no suffix for a real bold face');
  end;
  // a name ending at an odd offset at the end of the name table
  if SystemFaceExtra(self, 'Corbel Light') then
    Check(PosEx('/BaseFont/CorbelLight/', Draw('Corbel Light', false, [])) > 0,
      'Corbel Light');
end;

procedure TPdfSmokeTests.TestAddFontKeepsRasterFont;
const
  UNKNOWN = 'No Such mORMot Font';
var
  PDF: TPdfDocument;
  form: TPdfFormWithCanvas;
begin
  { the index an unknown (raster) font name was resolved to is cached: after
    the sort of AddTrueTypeFont it named the face before it - through the
    canvas of a form as well }
  Check(EnsureTestFonts, 'the test fonts registered');
  PDF := TPdfDocument.Create(false, 0, pdfaNone);
  try
    PDF.FontFallBackName := TEST_SANS;
    form := TPdfFormWithCanvas.Create(PDF, 200, 100);
    PDF.AddXObject('FormR', form); // owned by the document from here
    form.Canvas.SetFont(UNKNOWN, 12, [], TEST_FONT_CHARSET); // resolved, cached
    PDF.AddPage;
    PDF.Canvas.SetFont(UNKNOWN, 12, [], TEST_FONT_CHARSET);
    Check(PDF.AddTrueTypeFont('!sorts first'), 'a new name added');
    // a style not created yet: made from the cached index
    Check(PDF.Canvas.SetFont(UNKNOWN, 12, [pfsBold], TEST_FONT_CHARSET) =
          PDF.Canvas.SetFont(TEST_SANS, 12, [pfsBold], TEST_FONT_CHARSET),
      'the raster font is still the fallback face');
    Check(form.Canvas.SetFont(UNKNOWN, 12, [pfsItalic], TEST_FONT_CHARSET) =
          PDF.Canvas.SetFont(TEST_SANS, 12, [pfsItalic], TEST_FONT_CHARSET),
      'on the canvas of a form too');
    form.CloseCanvas;
  finally
    PDF.Free;
  end;
end;

procedure TPdfSmokeTests.TestRasterFontFixedWidth;
const
  UNKNOWN = 'No Such mORMot Font';
var
  PDF: TPdfDocument;
  proportional: TPdfFont;
begin
  { the cache of a resolved raster font name ignored AIsFixedWidth: a name
    resolved to the proportional fallback stayed it when asked for as fixed
    width, which takes Courier New - where Courier New is missing, both are
    the fallback and nothing can be told apart: skipped there }
  Check(EnsureTestFonts, 'the test fonts registered');
  if not SystemFaceExtra(self, 'Courier New') then
    exit;
  PDF := TPdfDocument.Create(false, 0, pdfaNone);
  try
    PDF.FontFallBackName := TEST_SANS;
    PDF.AddPage;
    // resolved, cached
    proportional := PDF.Canvas.SetFont(UNKNOWN, 12, [], TEST_FONT_CHARSET);
    Check(PDF.Canvas.SetFont(UNKNOWN, 12, [], TEST_FONT_CHARSET, -1, true) =
          PDF.Canvas.SetFont('Courier New', 12, [], TEST_FONT_CHARSET),
      'fixed width: Courier New');
    Check(PDF.Canvas.SetFont(UNKNOWN, 12, [], TEST_FONT_CHARSET, -1, true) <>
          proportional, 'not the cached proportional fallback');
  finally
    PDF.Free;
  end;
end;

procedure TPdfSmokeTests.TestRasterFontFollowsFallback;
const
  UNKNOWN = 'No Such mORMot Font';
var
  PDF: TPdfDocument;
begin
  { the cache of a resolved raster font name kept the fallback font it was
    resolved to after FontFallBackName named another one }
  Check(EnsureTestFonts, 'the test fonts registered');
  PDF := TPdfDocument.Create(false, 0, pdfaNone);
  try
    PDF.FontFallBackName := TEST_SANS;
    PDF.AddPage;
    PDF.Canvas.SetFont(UNKNOWN, 12, [], TEST_FONT_CHARSET); // resolved, cached
    PDF.FontFallBackName := TEST_ARABIC;
    Check(PDF.Canvas.SetFont(UNKNOWN, 12, [], TEST_FONT_CHARSET) =
          PDF.Canvas.SetFont(TEST_ARABIC, 12, [], TEST_FONT_CHARSET),
      'the new fallback font');
  finally
    PDF.Free;
  end;
end;

procedure TPdfSmokeTests.TestPostScriptNameFallback;
const
  // a family name beyond ASCII, so TtfFontPostcriptName reads the name table
  FAKE_NAME: RawUtf8 = {$ifdef HASCODEPAGE} 'Fak'#$00E9' Face'
    {$else} 'Fak'#$C3#$A9' Face' {$endif};
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  previous: IFontProvider;
  s: RawByteString;
begin
  { a face without an English (3,1) PostScript name gave an empty /BaseFont }
  Stream := TMemoryStream.Create;
  previous := SwapInNamelessFace(FAKE_NAME);
  try
    PDF := TPdfDocument.Create(false, 0, pdfaNone);
    try
      PDF.CompressionMethod := cmNone;
      PDF.AddTrueTypeFont(FAKE_NAME);
      PDF.AddPage;
      PDF.Canvas.SetFont(FAKE_NAME, 12, [], PDF_DEFAULT_CHARSET);
      PDF.Canvas.TextOut(40, 700, 'Wi');
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    s := StreamToRaw(Stream);
    Check(PosEx('/BaseFont/Fak', s) > 0, 'the family name as /BaseFont');
  finally
    FontProvider := previous;
    Stream.Free;
  end;
end;

procedure TPdfSmokeTests.TestGlyfSpaceLeavesGlyphRun;
const
  // U+5B57 U+0020 U+4F53: two ideographs and a space
  TEXT: RawUtf8 = {$ifdef HASCODEPAGE} #$5B57' '#$4F53 {$else}
    #$E5#$AD#$97' '#$E4#$BD#$93 {$endif};
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  s: RawByteString;
begin
  Check(EnsureTestFonts, 'the test fonts registered');
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create;
    try
      PDF.CompressionMethod := cmNone;
      PDF.EmbeddedTTF := true;
      PDF.AddPage;
      PDF.Canvas.SetFont(TEST_CJK_GLYF, 24, [], PDF_DEFAULT_CHARSET);
      PDF.Canvas.SetWordSpace(5);
      DrawUtf8Text(PDF, 56, 760, TEXT);
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    s := StreamToRaw(Stream);
    Check(PosEx('( ) Tj', s) > 0, 'the space drawn as WinAnsi code 32');
    CheckEqual(CountOccurrences('> Tj', s), 2, 'one glyph string each side');
    Check(PosEx('5 Tw', s) > 0, 'the word spacing set for it');
  finally
    Stream.Free;
  end;
end;

procedure TPdfSmokeTests.TestNewDocDropsMetadata;
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  s: RawByteString;
begin
  { NewDoc frees every object: the metadata stream of PDF/A stayed in
    fMetaData, so the tagged setup took it as written and saved a freed one }
  Check(EnsureTestFonts, 'the test fonts registered');
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, 0, pdfa3U);
    try
      PDF.CompressionMethod := cmNone;
      PDF.PdfA := pdfaNone; // NewDoc
      PDF.Tagged := true;
      PDF.AddPage;
      PDF.Canvas.BeginStructContent(psrP);
      PDF.Canvas.SetFont(TEST_SANS, 12, [], TEST_FONT_CHARSET);
      DrawUtf8Text(PDF, 40, 700, 'Renewed');
      PDF.Canvas.EndStructContent;
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    s := StreamToRaw(Stream);
    Check(PosEx('/Metadata', s) > 0, 'a metadata stream');
    Check(PosEx('pdfuaid:part', s) > 0, 'written by the tagged setup');
    Check(PosEx('pdfaid:part', s) = 0, 'no PDF/A packet left');
  finally
    Stream.Free;
  end;
end;

{$ifndef NO_USE_PDFSECURITY}

procedure TPdfSmokeTests.TestPdfAOnEncryptedKeepsDocument;
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  raised: boolean;
  s: RawByteString;
begin
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, 0, pdfaNone,
      TPdfEncryption.New(elRC4_128, '', 'owner', PDF_PERMISSION_ALL));
    try
      PDF.StandardFontsReplace := true;
      raised := false;
      try
        PDF.PdfA := pdfa3U;
      except
        on EPdfInvalidOperation do
          raised := true;
      end;
      Check(raised, 'PDF/A refused with encryption');
      Check(PDF.PdfA = pdfaNone, 'the level left as it was');
      Check(PDF.StandardFontsReplace, 'the font mode left as it was');
      PDF.AddPage;
      PDF.Canvas.SetFont('Helvetica', 12, []);
      PDF.Canvas.TextOut(40, 700, 'Kept');
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    s := StreamToRaw(Stream);
    Check(PosEx('/Encrypt', s) > 0, 'saved encrypted');
    Check(PosEx('pdfaid:part', s) = 0, 'no PDF/A packet');
  finally
    Stream.Free;
  end;
end;

procedure TPdfSmokeTests.TestTaggedEncryptionNeedsAccessibility;
var
  level: TPdfEncryptionLevel;
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  s: RawByteString;
  p, flags: integer;

  function TaggedRaises(Permissions: TPdfEncryptionPermissions): boolean;
  var
    doc: TPdfDocument;
  begin
    result := false;
    doc := TPdfDocument.Create(false, 0, pdfaNone,
      TPdfEncryption.New(level, '', 'owner', Permissions));
    try
      try
        doc.Tagged := true;
      except
        on EPdfInvalidOperation do
          result := true;
      end;
      Check(doc.Tagged <> result, 'left untagged');
    finally
      doc.Free;
    end;
  end;

begin
  { PDF/UA-1 7.16: an encrypted tagged file lets assistive technology
    extract its content - P bit 10, apart from the copy bit 5 }
  for level := elRC4_40 to high(level) do
  begin
    Check(TaggedRaises(PDF_PERMISSION_NOCOPY), 'no accessibility, no Tagged');
    if level = elRC4_40 then
    begin
      // R=2 has no bit 10: the copy bit 5 allows extraction for accessibility
      Check(TaggedRaises(PDF_PERMISSION_NOCOPY + [epContentExtraction]),
        'bit 10 means nothing to R=2');
      Check(not TaggedRaises(PDF_PERMISSION_NOCOPY + [epContentCopy]),
        'bit 5 allows it');
      continue;
    end;
    Stream := TMemoryStream.Create;
    try
      PDF := TPdfDocument.Create(false, 0, pdfaNone, TPdfEncryption.New(
        level, '', 'owner', PDF_PERMISSION_NOCOPY + [epContentExtraction]));
      try
        PDF.CompressionMethod := cmNone;
        PDF.Tagged := true;
        PDF.AddPage;
        PDF.SaveToStream(Stream);
      finally
        PDF.Free;
      end;
      s := StreamToRaw(Stream);
    finally
      Stream.Free;
    end;
    flags := 0;
    p := PosEx('/Standard', s);
    if p > 0 then
      p := PosEx('/P ', s, p);
    if p > 0 then
      flags := GetInteger(@s[p + 3]);
    Check(flags and $200 <> 0, 'accessibility allowed');
    Check(flags and $10 = 0, 'copying still refused');
  end;
end;

// the /Encrypt dictionary of an empty page saved with RC4 at Level
function Rc4EncryptDict(Level: TPdfEncryptionLevel): RawUtf8;
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  s: RawByteString;
  p, e: PtrInt;
begin
  result := '';
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, 0, pdfaNone,
      TPdfEncryption.New(Level, '', 'owner', PDF_PERMISSION_ALL));
    try
      PDF.CompressionMethod := cmNone;
      PDF.AddPage;
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    s := StreamToRaw(Stream);
  finally
    Stream.Free;
  end;
  p := PosEx('/Filter/Standard', s);
  if p = 0 then
    exit;
  e := PosEx('/O', s, p); // the keys before the binary /O and /U strings
  if e > p then
    result := copy(s, p, e - p);
end;

procedure TPdfSmokeTests.TestRC4LengthOnlyV2;
var
  d: RawUtf8;
begin
  { ISO 32000-1 Table 20 allows /Length only when V is 2 or 3: RC4-40 is
    V 1, its 40 bits the default }
  d := Rc4EncryptDict(elRC4_40);
  Check((PosEx('/V 1', d) > 0) and (PosEx('/Length', d) = 0),
    'RC4-40: ' + Utf8ToString(d));
  d := Rc4EncryptDict(elRC4_128);
  Check((PosEx('/V 2', d) > 0) and (PosEx('/Length 128', d) > 0),
    'RC4-128: ' + Utf8ToString(d));
end;

procedure TPdfSmokeTests.TestNewDocKeepsEncryption;
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
begin
  { NewDoc freed the /Encrypt dictionary with the old trailer but kept the
    reference: attaching the encryption again wrote into the freed object }
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, 0, pdfaNone,
      TPdfEncryption.New(elRC4_40, '', 'owner', PDF_PERMISSION_ALL));
    try
      PDF.CompressionMethod := cmNone;
      PDF.AddPage;
      PDF.NewDoc;
      PDF.AddPage;
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    Check(PosEx('/Encrypt', StreamToRaw(Stream)) > 0, 'still encrypted');
  finally
    Stream.Free;
  end;
end;

procedure TPdfSmokeTests.TestNewDocRenewsObjectKeys;
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  first, second: RawByteString;
begin
  { RC4 caches the key of the last object it encrypted: with empty pages the
    Info dictionary is the last object one save encrypts and the first the
    next does, under the same number, so the document renewed by NewDoc kept
    the key of the old file ID }
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, 0, pdfaNone,
      TPdfEncryption.New(elRC4_128, '', 'owner', PDF_PERMISSION_ALL));
    try
      PDF.CompressionMethod := cmNone;
      PDF.Info.Data.AddItemText('Author', 'AAAAAAAA');
      PDF.AddPage;
      PDF.SaveToStream(Stream);
      first := PdfStringAfter(StreamToRaw(Stream), '/Author');
      PDF.NewDoc; // a new file ID, so a new key
      PDF.Info.Data.AddItemText('Author', 'AAAAAAAA');
      PDF.AddPage;
      Stream.Clear;
      PDF.SaveToStream(Stream);
      second := PdfStringAfter(StreamToRaw(Stream), '/Author');
    finally
      PDF.Free;
    end;
    CheckEqual(length(second), 8, 'the author, encrypted');
    Check(second <> first, 'encrypted with the key of the new document');
  finally
    Stream.Free;
  end;
end;

{$endif NO_USE_PDFSECURITY}

procedure TPdfSmokeTests.TestNewDocEndsDirectSave;
var
  PDF: TPdfDocument;
  left, Stream: TMemoryStream;
begin
  { the writer of a SaveToStreamDirectBegin never ended stayed after NewDoc:
    the next save raised "called twice" }
  left := TMemoryStream.Create;
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, 0, pdfaNone);
    try
      PDF.CompressionMethod := cmNone;
      PDF.AddPage;
      PDF.SaveToStreamDirectBegin(left);
      PDF.NewDoc;
      PDF.AddPage;
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    Check(PosEx('%%EOF', StreamToRaw(Stream)) > 0, 'saved after NewDoc');
  finally
    Stream.Free;
    left.Free;
  end;
end;

type
  // a stream whose position begins at Start, keeping what is written to it:
  // the offsets of a file past 2 GiB without writing 2 GiB
  TOffsetStream = class(TStream)
  protected
    fStart, fPos: Int64;
    fData: RawByteString;
  public
    constructor Create(Start: Int64);
    function Read(var Buffer; Count: Longint): Longint; override;
    function Write(const Buffer; Count: Longint): Longint; override;
    function Seek(const Offset: Int64; Origin: TSeekOrigin): Int64; override;
  end;

constructor TOffsetStream.Create(Start: Int64);
begin
  inherited Create;
  fStart := Start;
  fPos := Start;
end;

function TOffsetStream.Read(var Buffer; Count: Longint): Longint;
begin
  result := 0;
end;

function TOffsetStream.Write(const Buffer; Count: Longint): Longint;
var
  n: PtrInt;
begin
  n := length(fData);
  SetLength(fData, n + Count);
  MoveFast(Buffer, PByteArray(fData)[n], Count);
  inc(fPos, Count);
  result := Count;
end;

function TOffsetStream.Seek(const Offset: Int64; Origin: TSeekOrigin): Int64;
begin
  case Origin of
    soBeginning:
      fPos := Offset;
    soCurrent:
      inc(fPos, Offset);
    soEnd:
      fPos := fStart + length(fData) + Offset;
  end;
  result := fPos;
end;

// save a page of text into a stream whose position begins at Start
function SaveAt(Start: Int64; out Data: RawByteString): boolean;
var
  pdf: TPdfDocument;
  stream: TOffsetStream;
begin
  stream := TOffsetStream.Create(Start);
  try
    pdf := TPdfDocument.Create(false, 0, pdfaNone);
    try
      pdf.AddPage;
      pdf.Canvas.SetFont('Helvetica', 12, []);
      pdf.Canvas.TextOut(40, 700, 'past 2 GiB');
      result := true;
      try
        pdf.SaveToStream(stream);
      except
        on EPdfInvalidOperation do
          result := false;
      end;
    finally
      pdf.Free;
    end;
    Data := stream.fData;
  finally
    stream.Free;
  end;
end;

procedure TPdfSmokeTests.TestOffsetPast2GiBRaises;
var
  data: RawByteString;
  p: PtrInt;
begin
  // below 2 GiB: the offsets as they are, startxref past the start
  Check(SaveAt($7FFF0000, data), 'saved below 2 GiB');
  p := PosEx('startxref'#10, data);
  Check((p > 0) and
        (GetInt64(PUtf8Char(@data[p + 10])) > $7FFF0000), 'startxref');
  Check(PosEx('0000000000 00000 n', data) = 0, 'no object at offset 0');
  // past 2 GiB: refused, where the offsets wrapped into a broken file
  Check(not SaveAt($7FFFFF00, data), 'refused past 2 GiB');
end;

procedure TPdfSmokeTests.TestSecondSaveRaises;
var
  PDF: TPdfDocument;
  first, second: TMemoryStream;
  raised: boolean;
  fn: TFileName;
  size: Int64;
begin
  { the second save wrote header, xref and trailer only, with the offsets
    of the first file, and raised nothing }
  first := TMemoryStream.Create;
  second := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, 0, pdfaNone);
    try
      PDF.CompressionMethod := cmNone;
      PDF.AddPage;
      PDF.Canvas.SetFont('Helvetica', 12, []);
      PDF.Canvas.TextOut(100, 700, 'one');
      PDF.SaveToStream(first);
      raised := false;
      try
        PDF.SaveToStream(second);
      except
        on EPdfInvalidOperation do
          raised := true;
      end;
      Check(raised, 'a second save raises');
      Check(second.Size = 0, 'and writes nothing');
      PDF.NewDoc;
      PDF.AddPage;
      PDF.SaveToStream(second);
    finally
      PDF.Free;
    end;
    Check(PosEx('%%EOF', StreamToRaw(second)) > 0, 'NewDoc allows it again');
  finally
    second.Free;
    first.Free;
  end;
  { a save refused for an element left open is no save: once it is closed,
    the document saves }
  first := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, 0, pdfaNone);
    try
      PDF.Tagged := true;
      PDF.AddPage;
      PDF.Canvas.BeginStructContent(psrP);
      raised := false;
      try
        PDF.SaveToStream(first);
      except
        on EPdfInvalidOperation do
          raised := true;
      end;
      Check(raised, 'an element left open raises');
      PDF.Canvas.EndStructContent;
      PDF.SaveToStream(first);
    finally
      PDF.Free;
    end;
    Check(PosEx('%%EOF', StreamToRaw(first)) > 0, 'then the save succeeds');
  finally
    first.Free;
  end;
  { SaveToFile emptied the file of the first save before it failed }
  fn := TemporaryFileName;
  PDF := TPdfDocument.Create(false, 0, pdfaNone);
  try
    PDF.AddPage;
    Check(PDF.SaveToFile(fn), 'saved to the file');
    size := FileSize(fn);
    raised := false;
    try
      PDF.SaveToFile(fn);
    except
      on EPdfInvalidOperation do
        raised := true;
    end;
    Check(raised, 'a second SaveToFile raises');
    Check((size > 0) and (FileSize(fn) = size), 'and keeps the first file');
  finally
    PDF.Free;
    DeleteFile(fn);
  end;
end;

procedure TPdfSmokeTests.TestSaveToFileRaises;
var
  PDF: TPdfDocument;
  fn: TFileName;
  raised: boolean;
begin
  { SaveToFile returned false without the message and left an empty file }
  fn := TemporaryFileName;
  PDF := TPdfDocument.Create(false, 0, pdfaNone);
  try
    PDF.Tagged := true;
    PDF.AddPage;
    PDF.Canvas.BeginStructContent(psrP);
    raised := false;
    try
      PDF.SaveToFile(fn);
    except
      on EPdfInvalidOperation do
        raised := true;
    end;
    Check(raised, 'the struct element left open is reported');
    Check(not FileExists(fn), 'and no truncated file is left');
    // the failed save did not consume the document
    PDF.Canvas.EndStructContent;
    Check(PDF.SaveToFile(fn), 'closed, the document saves');
    Check(FileExists(fn), 'to the file');
  finally
    PDF.Free;
    DeleteFile(fn);
  end;
end;

// microseconds SaveToStream takes for Pages pages of 100 paragraphs, each a
// small filled box, tagged or not; the fastest of Runs runs
function SaveTime(Pages: integer; Tagged: boolean; Runs: integer): Int64;
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  run, p, i: integer;
  start, stop: Int64;
begin
  result := high(Int64);
  for run := 1 to Runs do
  begin
    Stream := TMemoryStream.Create;
    try
      PDF := TPdfDocument.Create(false, 0, pdfaNone);
      try
        PDF.Tagged := Tagged;
        for p := 1 to Pages do
        begin
          PDF.AddPage;
          for i := 1 to 100 do
          begin
            if Tagged then
              PDF.Canvas.BeginStructContent(psrP);
            PDF.Canvas.Rectangle(10, i * 7, 5, 5);
            PDF.Canvas.Fill;
            if Tagged then
              PDF.Canvas.EndStructContent;
          end;
        end;
        QueryPerformanceMicroSeconds(start);
        PDF.SaveToStream(Stream);
        QueryPerformanceMicroSeconds(stop);
      finally
        PDF.Free;
      end;
    finally
      Stream.Free;
    end;
    if stop - start < result then
      result := stop - start;
  end;
  if result <= 0 then
    result := 1;
end;

procedure TPdfSmokeTests.TestParentTreeLinear;
var
  round: integer;
  ts, us, tl, ul: Int64;
  growth, best: double;
begin
  { the /ParentTree searched every element for each (page, MCID) slot, and
    each array of the tree searched itself before every append: the save of
    a tagged document grew with the square of its size. Its time is taken
    against the same document untagged, measured beside it in each round,
    and the least growth of five rounds counts: a load that slows one save
    of a round does not decide. For 32 times the pages the tagged save grows
    as the untagged one does (measured 1.1 to 1.3); the square made it 13 }
  best := 1E9;
  for round := 1 to 5 do
  begin
    tl := SaveTime(320, true, 1);
    ul := SaveTime(320, false, 3);
    ts := SaveTime(10, true, 3);
    us := SaveTime(10, false, 3);
    growth := (tl / ul) / (ts / us);
    if growth < best then
      best := growth;
  end;
  CheckUtf8(best < 4, 'tagged save grows as the untagged one (%)', [best]);
end;

procedure TPdfSmokeTests.TestUseOutlinesAfterCreate;
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  s: RawByteString;
begin
  { only NewDoc created the root: CreateOutline and the save ran into nil }
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, 0, pdfaNone);
    try
      PDF.CompressionMethod := cmNone;
      PDF.UseOutlines := true;
      PDF.AddPage;
      Check(PDF.CreateOutline('Chapter', 1, 700) <> nil, 'outline created');
      Check(PDF.Root.Data.ValueByName('Outlines') = PDF.OutlineRoot.Data,
        'the catalog names the root');
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    s := StreamToRaw(Stream);
  finally
    Stream.Free;
  end;
  Check(PosEx('(Chapter)', s) > 0, 'with its entry');
end;

procedure TPdfSmokeTests.TestNewDocClosesArtifact;
var
  PDF: TPdfDocument;
begin
  { an artifact open on the page NewDoc freed made the next BeginArtifact
    raise: the canvas still took it as open }
  PDF := TPdfDocument.Create(false, 0, pdfaNone);
  try
    PDF.Tagged := true;
    PDF.AddPage;
    PDF.Canvas.BeginArtifact;
    PDF.NewDoc;
    PDF.Tagged := true;
    PDF.AddPage;
    PDF.Canvas.BeginArtifact;
    PDF.Canvas.EndArtifact;
    Check(true, 'an artifact opened and closed after NewDoc');
  finally
    PDF.Free;
  end;
end;

procedure TPdfSmokeTests.TestCatalogGetters;
var
  PDF: TPdfDocument;
begin
  PDF := TPdfDocument.Create(false, 0, pdfaNone);
  try
    Check(PDF.Root.HasData, 'the catalog has its dictionary');
    PDF.Root.NonFullScreenPageMode := pmUseOutlines;
    Check(PDF.Root.NonFullScreenPageMode = pmUseOutlines,
      'NonFullScreenPageMode read where it is written');
  finally
    PDF.Free;
  end;
end;

{ the header of a JPEG of Components (1 gray, 3 RGB, 4 CMYK), long enough
  for GetJpegSize - the scan data does not matter to the writer; built from
  numbers, as binary data must be }
function FakeJpeg(Components: integer): RawByteString;
const
  // SOI, APP0 of 90 bytes (its 88 data bytes follow as zeros)
  HEAD: array[0..5] of byte = ($ff, $d8, $ff, $e0, $00, $5a);
  // SOF0 of 17 bytes: 8 bits, 16 x 32, then the component count
  SOF: array[0..8] of byte = ($ff, $c0, $00, $11, $08, $00, $10, $00, $20);
var
  p: PByteArray;
  i, n: integer;
begin
  n := length(HEAD) + 88 + length(SOF) + 1 + Components * 3 + 2 + 8;
  SetLength(result, n);
  FillCharFast(pointer(result)^, n, 0);
  p := pointer(result);
  MoveFast(HEAD, p[0], length(HEAD));
  i := length(HEAD) + 88;
  MoveFast(SOF, p[i], length(SOF));
  inc(i, length(SOF));
  p[i] := Components;
  inc(i);
  FillCharFast(p[i], Components * 3, 1);
  inc(i, Components * 3);
  p[i] := $ff; // EOI
  p[i + 1] := $d9;
end;

function JpegPdf(Components: integer; Direct: boolean;
  const Name: PdfString = 'img'): RawByteString;
var
  PDF: TPdfDocument;
  Stream, jpg: TMemoryStream;
  img: TPdfImage;
  data: RawByteString;
begin
  data := FakeJpeg(Components);
  Stream := TMemoryStream.Create;
  jpg := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, 0, pdfaNone);
    try
      PDF.CompressionMethod := cmNone;
      PDF.AddPage;
      if Direct then
      begin
        jpg.WriteBuffer(pointer(data)^, length(data));
        img := TPdfImage.CreateJpegDirect(PDF, jpg, true);
      end
      else
        img := TPdfImage.CreateJpeg(PDF, pointer(data), length(data), 32, 16, true);
      PDF.AddXObject(Name, img);
      PDF.Canvas.DrawXObject(0, 0, 32, 16, Name);
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    result := StreamToRaw(Stream);
  finally
    jpg.Free;
    Stream.Free;
  end;
end;

procedure TPdfSmokeTests.TestXObjectNameEscaped;
const
  KEY = '/Company#20Logo ';
var
  s: RawByteString;
  i: integer;
begin
  s := JpegPdf(3, false, 'Company Logo');
  // the /XObject key: the name, a space and its reference
  i := PosEx(KEY, s);
  while (i > 0) and
        not (s[i + length(KEY)] in ['0'..'9']) do
    i := PosEx(KEY, s, i + 1);
  Check(i > 0, 'the resource key escaped');
  Check(PosEx('/Company#20Logo Do', s) > 0, 'the Do operand escaped alike');
  Check(PosEx('/Company Logo', s) = 0, 'no bare name');
end;

procedure TPdfSmokeTests.TestJpegColorSpace;
var
  PDF: TPdfDocument;
  jpg: TMemoryStream;
  data: RawByteString;
  raised: boolean;
begin
  Check(PosEx('/ColorSpace/DeviceGray', JpegPdf(1, false)) > 0,
    'CreateJpeg: a gray JPEG is DeviceGray');
  Check(PosEx('/ColorSpace/DeviceRGB', JpegPdf(3, false)) > 0,
    'CreateJpeg: an RGB JPEG is DeviceRGB');
  Check(PosEx('/ColorSpace/DeviceGray', JpegPdf(1, true)) > 0,
    'CreateJpegDirect: gray');
  { not a JPEG, or one of four components: CreateJpegDirect left an image
    without data or colour space; both raise now }
  data := 'not a JPEG at all';
  jpg := TMemoryStream.Create;
  try
    jpg.WriteBuffer(pointer(data)^, length(data));
    PDF := TPdfDocument.Create(false, 0, pdfaNone);
    try
      raised := false;
      try
        TPdfImage.CreateJpegDirect(PDF, jpg, true).Free;
      except
        on EPdfInvalidValue do
          raised := true;
      end;
      Check(raised, 'CreateJpegDirect refuses what is no JPEG');
      data := FakeJpeg(4);
      jpg.Clear;
      jpg.WriteBuffer(pointer(data)^, length(data));
      raised := false;
      try
        TPdfImage.CreateJpegDirect(PDF, jpg, true).Free;
      except
        on EPdfInvalidValue do
          raised := true;
      end;
      Check(raised, 'CreateJpegDirect refuses a CMYK JPEG');
      raised := false;
      try
        TPdfImage.CreateJpeg(PDF, pointer(data), length(data), 32, 16, true).Free;
      except
        on EPdfInvalidValue do
          raised := true;
      end;
      Check(raised, 'CreateJpeg refuses a CMYK JPEG');
    finally
      PDF.Free;
    end;
  finally
    jpg.Free;
  end;
end;

procedure TPdfSmokeTests.TestZeroAdvanceMeasured;
const
  FATHA: array[0..1] of WideChar = (WideChar($064E), #0);
var
  PDF: TPdfDocument;
begin
  { a combining mark advances by 0 (hmtx of the test font); it was taken
    for a character the face lacks and measured by /DW or the fallback }
  Check(EnsureTestFonts, 'the test fonts registered');
  PDF := TPdfDocument.Create(false, 0, pdfaNone);
  try
    PDF.EmbeddedTtf := true;
    PDF.AddPage;
    PDF.Canvas.SetFont(TEST_ARABIC, 12, [], TEST_FONT_CHARSET);
    CheckSame(PDF.Canvas.UnicodeTextWidth(@FATHA), 0, 1E-6, 'fatha measures 0');
  finally
    PDF.Free;
  end;
  // a face without the mark: measured in the fallback font, also at 0
  PDF := TPdfDocument.Create(false, 0, pdfaNone);
  try
    PDF.EmbeddedTtf := true;
    PDF.UseFontFallBack := true;
    PDF.FontFallBackName := TEST_ARABIC;
    PDF.AddPage;
    PDF.Canvas.SetFont(TEST_SANS, 12, [], TEST_FONT_CHARSET);
    CheckSame(PDF.Canvas.UnicodeTextWidth(@FATHA), 0, 1E-6,
      'fatha measures 0 in the fallback font');
  finally
    PDF.Free;
  end;
end;

// the header of PDF saved, after FileFormat was set to Lower
function SavedHeader(PDF: TPdfDocument; Lower: TPdfFileFormat): RawUtf8;
var
  Stream: TMemoryStream;
begin
  Stream := TMemoryStream.Create;
  try
    PDF.FileFormat := Lower;
    PDF.AddPage;
    PDF.SaveToStream(Stream);
    result := copy(StreamToRaw(Stream), 1, 8);
  finally
    Stream.Free;
  end;
end;

procedure TPdfSmokeTests.TestFileFormatFloor;
var
  PDF: TPdfDocument;
  {$ifndef NO_USE_PDFSECURITY}
  Enc: TPdfEncryption;
  {$endif NO_USE_PDFSECURITY}
begin
  { FileFormat was a plain field: a value set after PDF/A, Tagged or an
    encryption wrote a header below what the file uses - TGDIPages.ExportPdf
    set its default pdf13 after creating a PDF/A-3 document }
  PDF := TPdfDocument.Create(false, 0, pdfa3U);
  try
    CheckEqual(SavedHeader(PDF, pdf13), '%PDF-1.7', 'PDF/A-3');
    Check(PDF.FileFormat = pdf17, 'PDF/A-3: FileFormat reads the raised value');
  finally
    PDF.Free;
  end;
  PDF := TPdfDocument.Create;
  try
    PDF.Tagged := true;
    CheckEqual(SavedHeader(PDF, pdf14), '%PDF-1.7', 'Tagged');
  finally
    PDF.Free;
  end;
  PDF := TPdfDocument.Create;
  try
    PDF.UseOptionalContent := true;
    PDF.GeneratePdf15File := false;
    Check(PDF.FileFormat = pdf15, 'optional content: GeneratePdf15File off');
  finally
    PDF.Free;
  end;
  // NewDoc rebuilds the floor: a level removed frees it, Tagged keeps it
  PDF := TPdfDocument.Create(false, 0, pdfa3U);
  try
    PDF.PdfA := pdfaNone; // calls NewDoc
    CheckEqual(SavedHeader(PDF, pdf14), '%PDF-1.4', 'PDF/A removed');
  finally
    PDF.Free;
  end;
  PDF := TPdfDocument.Create;
  try
    PDF.Tagged := true;
    PDF.NewDoc;
    CheckEqual(SavedHeader(PDF, pdf14), '%PDF-1.7', 'Tagged after NewDoc');
  finally
    PDF.Free;
  end;
  // a floor, not a freeze: a value the caller raised can be lowered again
  PDF := TPdfDocument.Create;
  try
    PDF.FileFormat := pdf17;
    CheckEqual(SavedHeader(PDF, pdf14), '%PDF-1.4', 'a plain document');
  finally
    PDF.Free;
  end;
  {$ifndef NO_USE_PDFSECURITY}
  Enc := TPdfEncryption.New(elAES_256, 'user', 'owner', PDF_PERMISSION_NOMODIF);
  PDF := TPdfDocument.Create(false, 0, pdfaNone, Enc);
  try
    CheckEqual(SavedHeader(PDF, pdf14), '%PDF-1.7', 'AES-256');
  finally
    PDF.Free;
  end;
  {$else}
  Check(true, 'SKIP: no encryption');
  {$endif NO_USE_PDFSECURITY}
end;

// a document streamed from a Header, a page flushed: then on page 2 either
// vpEnforcePrintScaling, or FileFormat set to pdf15
function StreamedAfterHeader(Header: TPdfFileFormat; PrintScaling: boolean;
  Level: TPdfALevel = pdfaNone): RawUtf8;
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
begin
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, 0, Level);
    try
      PDF.CompressionMethod := cmNone;
      PDF.FileFormat := Header;
      PDF.SaveToStreamDirectBegin(Stream);
      PDF.AddPage;
      PDF.SaveToStreamDirectPageFlush;
      PDF.AddPage;
      if PrintScaling then
        PDF.Root.ViewerPreference := [vpEnforcePrintScaling]
      else
        PDF.FileFormat := pdf15;
      PDF.SaveToStreamDirectPageFlush;
      PDF.SaveToStreamDirectEnd;
    finally
      PDF.Free;
    end;
    result := StreamToRaw(Stream);
  finally
    Stream.Free;
  end;
end;

procedure TPdfSmokeTests.TestFileFormatAfterHeader;
var
  s: RawUtf8;
begin
  { vpEnforcePrintScaling set once the header was written raised FileFormat
    to 1.6: the file ended with a cross-reference stream (PDF 1.5) under a
    1.4 header; the catalog's /Version says 1.6 now, as for a late CFF face,
    the catalog being written last - after a page flushed too }
  s := StreamedAfterHeader(pdf14, true);
  CheckEqual(copy(s, 1, 8), '%PDF-1.4', 'print scaling: the header written');
  Check(PosEx('/Enforce', s) > 0, 'print scaling: /Enforce');
  Check(PosEx('/Version/1.6', s) > 0, 'print scaling: the catalog /Version');
  Check((PosEx('/XRef', s) = 0) and
        (PosEx(#10'xref'#10, s) > 0), 'print scaling: an xref table');
  // a 1.5 header keeps its cross-reference stream
  s := StreamedAfterHeader(pdf15, true);
  Check((PosEx('/Version/1.6', s) > 0) and
        (PosEx('/XRef', s) > 0), 'print scaling: 1.5, an xref stream');
  // FileFormat set after the header: the file follows the header written
  s := StreamedAfterHeader(pdf14, false);
  Check((copy(s, 1, 8) = '%PDF-1.4') and
        (PosEx('/Version', s) = 0), 'FileFormat late: no version changed');
  Check((PosEx('/XRef', s) = 0) and
        (PosEx(#10'xref'#10, s) > 0), 'FileFormat late: an xref table');
end;

// one empty page saved at Level: Tagged, with vpEnforcePrintScaling, or
// with FileFormat pdf15 - each asks for a version above 1.4
function SavedAtLevel(Level: TPdfALevel; Tagged, PrintScaling: boolean): RawUtf8;
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
begin
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, 0, Level);
    try
      PDF.CompressionMethod := cmNone;
      PDF.Tagged := Tagged;
      if PrintScaling then
        PDF.Root.ViewerPreference := [vpEnforcePrintScaling]
      else if not Tagged then
        PDF.FileFormat := pdf15;
      PDF.AddPage;
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    result := StreamToRaw(Stream);
  finally
    Stream.Free;
  end;
end;

function HasXrefTable(const s: RawUtf8): boolean;
begin
  result := (PosEx('/XRef', s) = 0) and
            (PosEx('/ObjStm', s) = 0) and
            (PosEx(#10'xref'#10, s) > 0) and
            (PosEx('trailer', s) > 0);
end;

procedure TPdfSmokeTests.TestPdfA1XrefTable;
var
  s: RawUtf8;
begin
  // PDF/A-1 forbids an xref stream (veraPDF 6.1.4-3), whatever the header
  s := SavedAtLevel(pdfa1A, true, false);
  Check((copy(s, 1, 8) = '%PDF-1.7') and
        HasXrefTable(s), 'PDF/A-1a tagged: an xref table');
  s := SavedAtLevel(pdfa1B, false, true);
  Check((copy(s, 1, 8) = '%PDF-1.6') and
        (PosEx('/Enforce', s) > 0) and
        HasXrefTable(s), 'PDF/A-1b print scaling: an xref table');
  s := SavedAtLevel(pdfa1B, false, false);
  Check((copy(s, 1, 8) = '%PDF-1.5') and
        HasXrefTable(s), 'PDF/A-1b FileFormat pdf15: an xref table');
  s := StreamedAfterHeader(pdf14, true, pdfa1B);
  Check((copy(s, 1, 8) = '%PDF-1.4') and
        (PosEx('/Version/1.6', s) > 0) and
        HasXrefTable(s), 'PDF/A-1b streamed print scaling: an xref table');
  // the other levels keep their streams
  s := SavedAtLevel(pdfa3U, true, false);
  Check(PosEx('/XRef', s) > 0, 'PDF/A-3u tagged: an xref stream');
  s := SavedAtLevel(pdfaNone, false, false);
  Check(PosEx('/XRef', s) > 0, 'pdf15: an xref stream');
end;

const
  /// 'Cafe' with an e acute, and a Cyrillic A outside WinAnsi
  CAFE_UTF8: RawUtf8 = 'Caf' + {$ifdef HASCODEPAGE} #$00E9 {$else} #$C3#$A9 {$endif};
  CYRILLIC_A: RawUtf8 = {$ifdef HASCODEPAGE} #$0410 {$else} #$D0#$90 {$endif};

// draws Text through the PdfString API of a document of CodePage, in Helvetica
// (base-14) or the test font, on a page and on a form: returns the saved file
// with the widths measured on both and what MeasureText fits into Limit -
// Text is converted by ToPdfString, or taken as it is with Raw
function PdfStringText(CodePage: integer; Standard: boolean;
  const Text: RawByteString; Limit: single;
  out Width, FormWidth: single; out Fit: integer;
  Raw: boolean = false): RawByteString;
var
  PDF: TPdfDocument;
  form: TPdfFormWithCanvas;
  Stream: TMemoryStream;
  s: PdfString;
begin
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, CodePage, pdfaNone);
    try
      PDF.CompressionMethod := cmNone;
      PDF.StandardFontsReplace := Standard;
      form := TPdfFormWithCanvas.Create(PDF, 200, 100);
      PDF.AddXObject('FormC', form); // owned by the document from here
      PDF.AddPage;
      if Standard then
      begin
        PDF.Canvas.SetFont('Helvetica', 10, []);
        form.Canvas.SetFont('Helvetica', 10, []);
      end
      else
      begin
        PDF.Canvas.SetFont(TEST_SANS, 10, [], TEST_FONT_CHARSET);
        form.Canvas.SetFont(TEST_SANS, 10, [], TEST_FONT_CHARSET);
      end;
      if Raw then
        s := Text
      else
        s := PDF.ToPdfString(Text);
      Width := PDF.Canvas.TextWidth(s);
      FormWidth := form.Canvas.TextWidth(s);
      Fit := PDF.Canvas.MeasureText(s, Limit);
      PDF.Canvas.TextOut(50, 700, s);
      form.CloseCanvas;
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    result := StreamToRaw(Stream);
  finally
    Stream.Free;
  end;
end;

procedure TPdfSmokeTests.TestUtf8CodePageText;
const
  E_ACUTE: array[0..1] of WideChar = (WideChar($00E9), #0);
  CYR_A: array[0..1] of WideChar = (WideChar($0410), #0);
var
  s, winansi: RawByteString;
  smile: RawUtf8;
  i, fit: integer;
  w, wForm, w1252, wForm1252, wQuestion: single;
  standard: boolean;
  PDF: TPdfDocument;
begin
  { CodePageToCharSet gives ANSI_CHARSET for CP_UTF8, the document code page
    of POSIX: a PdfString in it was written as WinAnsi codes, so an e acute
    became two glyphs, and it was measured byte by byte }
  Check(EnsureTestFonts, 'the test fonts registered');
  for standard := false to true do
  begin
    // the WinAnsi document draws it right: the reference
    PdfStringText(CP_WINANSI, standard, CAFE_UTF8, 1000, w1252, wForm1252, fit);
    s := PdfStringText(CP_UTF8, standard, CAFE_UTF8, w1252 + 0.01, w, wForm, fit);
    i := PosEx('(Caf', s);
    Check((i > 0) and
          (ord(s[i + 4]) = $E9) and
          (s[i + 5] = ')'), 'the e acute drawn as WinAnsi E9');
    Check(PosEx(CAFE_UTF8, s) = 0, 'not as its two UTF-8 bytes');
    CheckSame(w, w1252, 1E-4, 'measured as one character');
    CheckSame(wForm, w1252, 1E-4, 'on the canvas of a form too');
    CheckEqual(fit, length(CAFE_UTF8), 'MeasureText: the whole text fits');
  end;
  // outside WinAnsi, a base-14 font draws '?': measured as such
  PdfStringText(CP_UTF8, true, '?', 1000, wQuestion, wForm, fit);
  s := PdfStringText(CP_UTF8, true, CYRILLIC_A, 1000, w, wForm, fit);
  Check(PosEx('(?) Tj', s) > 0, 'U+0410 drawn as ?');
  CheckSame(w, wQuestion, 1E-4, 'U+0410 measured as ?');
  // above U+FFFF: two UTF-16 units, two ? drawn and measured
  SetLength(smile, 4);
  SetLength(smile, Ucs4ToUtf8($1F600, pointer(smile)));
  s := PdfStringText(CP_UTF8, true, smile, 1000, w, wForm, fit);
  Check(PosEx('(??) Tj', s) > 0, 'U+1F600 drawn as ??');
  CheckSame(w, 2 * wQuestion, 1E-4, 'U+1F600 measured as ??');
  // bytes that are no valid UTF-8 stay WinAnsi codes, as callers on POSIX
  // pass them
  winansi := 'Cafe';
  winansi[4] := AnsiChar($E9);
  PdfStringText(CP_WINANSI, true, winansi, 1000, w1252, wForm1252, fit, true);
  s := PdfStringText(CP_UTF8, true, winansi, 1000, w, wForm, fit, true);
  i := PosEx('(Caf', s);
  Check((i > 0) and
        (ord(s[i + 4]) = $E9) and
        (s[i + 5] = ')'), 'WinAnsi E9 drawn as such');
  CheckSame(w, w1252, 1E-4, 'WinAnsi E9 measured as such');
  // UnicodeTextWidth measures a base-14 font as TextOutW writes it: WinAnsi
  PDF := TPdfDocument.Create(false, CP_UTF8, pdfaNone);
  try
    PDF.StandardFontsReplace := true;
    PDF.AddPage;
    PDF.Canvas.SetFont('Courier', 10, []);
    CheckSame(PDF.Canvas.UnicodeTextWidth(@E_ACUTE), 6, 1E-4, 'Courier e acute');
    CheckSame(PDF.Canvas.UnicodeTextWidth(@CYR_A), 6, 1E-4, 'Courier U+0410 as ?');
    PDF.Canvas.SetFont('Helvetica', 10, []);
    CheckSame(PDF.Canvas.UnicodeTextWidth(@E_ACUTE), 5.56, 1E-4,
      'Helvetica e acute');
    CheckSame(PDF.Canvas.UnicodeTextWidth(@CYR_A), 5.56, 1E-4,
      'Helvetica U+0410 as ?');
  finally
    PDF.Free;
  end;
end;

// MeasureText of Text in Courier 10 (6 pt a character), and what
// MultilineTextRect draws into a box Width wide, in a document of CodePage
function MeasureClip(CodePage: integer; const Text: RawUtf8; Width: single;
  out Drawn: RawByteString; FontSize: single = 10): integer;
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  s: PdfString;
  i: integer;
begin
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, CodePage, pdfaNone);
    try
      PDF.CompressionMethod := cmNone;
      PDF.StandardFontsReplace := true;
      PDF.AddPage;
      PDF.Canvas.SetFont('Courier', FontSize, []);
      s := PDF.ToPdfString(Text);
      result := PDF.Canvas.MeasureText(s, Width);
      PDF.Canvas.MultilineTextRect(PdfRect(0, 100, Width, 0), s, false);
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    Drawn := StreamToRaw(Stream);
    // the text operand: from '(' to ') Tj'
    i := PosEx(') Tj', Drawn);
    if i = 0 then
      Drawn := ''
    else
    begin
      Drawn := copy(Drawn, 1, i);
      while (i > 0) and
            (Drawn[i] <> '(') do
        dec(i);
      Drawn := copy(Drawn, i, maxInt);
    end;
  finally
    Stream.Free;
  end;
end;

procedure TPdfSmokeTests.TestMeasureTextCount;
const
  TWO_E_ACUTE: RawUtf8 =
    {$ifdef HASCODEPAGE} #$00E9#$00E9 {$else} #$C3#$A9#$C3#$A9 {$endif};
  CAFE_DECOMPOSED: RawUtf8 =
    'Cafe' + {$ifdef HASCODEPAGE} #$0301 {$else} #$CC#$81 {$endif} + 's';
  COMBINING_ACUTE: RawUtf8 =
    {$ifdef HASCODEPAGE} #$0301 {$else} #$CC#$81 {$endif};
  CRLF_BOXES: array[0..1] of integer = (84, 76);
var
  drawn, e9: RawByteString;
  row, smile: RawUtf8;
  i, box: integer;
  PDF: TPdfDocument;
  Stream: TMemoryStream;
begin
  Check(EnsureTestFonts, 'the test fonts registered');
  { MeasureText returned the index after the last character that fits, and
    MultilineTextRect copied that many bytes: one character more than the
    box holds - in UTF-8, the first byte of the next character }
  CheckEqual(MeasureClip(CP_WINANSI, 'ABC', 12, drawn), 2, 'two fit in 12 pt');
  CheckEqual(drawn, '(AB)', 'two drawn');
  CheckEqual(MeasureClip(CP_WINANSI, 'ABC', 7, drawn), 1, 'one fits in 7 pt');
  CheckEqual(drawn, '(A)', 'one drawn');
  CheckEqual(MeasureClip(CP_WINANSI, 'ABC', 100, drawn), 3, 'all fit');
  CheckEqual(drawn, '(ABC)', 'all drawn');
  CheckEqual(MeasureClip(CP_WINANSI, 'ABC', 5, drawn), 0, 'none fits');
  // UTF-8: the bytes of the characters that fit, never a part of one
  e9 := '(?)';
  e9[2] := AnsiChar($E9);
  CheckEqual(MeasureClip(CP_UTF8, TWO_E_ACUTE, 7, drawn), 2, 'one e acute fits');
  Check(drawn = e9, 'one e acute drawn');
  CheckEqual(MeasureClip(CP_UTF8, TWO_E_ACUTE, 100, drawn), 4, 'both fit');
  // as TextWidth, without the character spacing after the last character
  PDF := TPdfDocument.Create(false, CP_WINANSI, pdfaNone);
  try
    PDF.StandardFontsReplace := true;
    PDF.AddPage;
    PDF.Canvas.SetFont('Courier', 10, []);
    PDF.Canvas.SetCharSpace(1);
    CheckSame(PDF.Canvas.TextWidth('AB'), 13, 1E-4, 'AB with Tc 1');
    CheckEqual(PDF.Canvas.MeasureText('AB', 13), 2, 'AB fits its TextWidth');
    CheckEqual(PDF.Canvas.MeasureText('AB', 12.9), 1, 'A fits a bit less');
    PDF.Canvas.SetCharSpace(-0.1);
    CheckSame(PDF.Canvas.TextWidth('A'), 6, 1E-4, 'A with Tc -0.1');
    CheckEqual(PDF.Canvas.MeasureText('A', PDF.Canvas.TextWidth('A')), 1,
      'A fits its TextWidth with Tc -0.1');
    // nor the word spacing after a space that ends the prefix
    PDF.Canvas.SetCharSpace(0);
    PDF.Canvas.SetWordSpace(2);
    CheckSame(PDF.Canvas.TextWidth('A '), 12, 1E-4, 'A space with Tw 2');
    CheckEqual(PDF.Canvas.MeasureText('A B', 12), 2, 'A space fits');
    // an empty text is no width, whatever Tc is
    PDF.Canvas.SetWordSpace(0);
    PDF.Canvas.SetCharSpace(2);
    CheckSame(PDF.Canvas.TextWidth(''), 0, 1E-4, 'empty with Tc 2');
    // Tz scales Tc and Tw as the glyphs: (6 + 6 + 2) * 2 and (18 + 2) * 2
    PDF.Canvas.SetHorizontalScaling(200);
    CheckSame(PDF.Canvas.TextWidth('AB'), 28, 1E-4, 'AB with Tc 2, Tz 200');
    CheckEqual(PDF.Canvas.MeasureText('AB', 27.9), 1, 'AB not in 27.9 pt');
    PDF.Canvas.SetCharSpace(0);
    PDF.Canvas.SetWordSpace(2);
    CheckSame(PDF.Canvas.TextWidth('A B'), 40, 1E-4, 'A B with Tw 2, Tz 200');
  finally
    PDF.Free;
  end;
  // a CRLF that ends the text is not drawn
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, CP_WINANSI, pdfaNone);
    try
      PDF.CompressionMethod := cmNone;
      PDF.StandardFontsReplace := true;
      PDF.AddPage;
      PDF.Canvas.SetFont('Courier', 10, []);
      PDF.Canvas.SetLeading(12);
      PDF.Canvas.MultilineTextRect(PdfRect(0, 100, 200, 0),
        'AB'#13#10'CD'#13#10, true);
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    drawn := StreamToRaw(Stream);
    Check(PosEx('(CD) Tj', drawn) > 0, 'the last line without its CRLF');
  finally
    Stream.Free;
  end;
  // MultilineTextRect wraps with the Tc after each word: 'A B' is 20 pt
  // wide with Tc 1, so B goes to the next line of a 19 pt box, not lost
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, CP_WINANSI, pdfaNone);
    try
      PDF.CompressionMethod := cmNone;
      PDF.StandardFontsReplace := true;
      PDF.AddPage;
      PDF.Canvas.SetFont('Courier', 10, []);
      PDF.Canvas.SetCharSpace(1);
      PDF.Canvas.SetLeading(12);
      PDF.Canvas.MultilineTextRect(PdfRect(0, 100, 19, 0), 'A B', true);
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    drawn := StreamToRaw(Stream);
    Check(PosEx('(B) Tj', drawn) > 0, 'B wrapped, not dropped');
  finally
    Stream.Free;
  end;
  // 'A BC' is 21 pt: a sum of word widths rounded below the box while the
  // clip, character by character, came above it and dropped BC - the wrap
  // uses MeasureText now, which takes an exact fit
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, CP_WINANSI, pdfaNone);
    try
      PDF.CompressionMethod := cmNone;
      PDF.StandardFontsReplace := true;
      PDF.AddPage;
      PDF.Canvas.SetFont('Courier', 9, []);
      PDF.Canvas.SetCharSpace(-0.2);
      PDF.Canvas.SetLeading(12);
      PDF.Canvas.MultilineTextRect(PdfRect(0, 100, 21, 0), 'A BC', true);
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    drawn := StreamToRaw(Stream);
    Check(PosEx('(A BC) Tj', drawn) > 0, 'A BC on one line, BC not dropped');
  finally
    Stream.Free;
  end;
  // the CRLF that ends a word is not drawn, so not measured for the wrap:
  // 84 pt is the width of the ten bytes with it (sums 8.4 pt exactly),
  // 76 pt holds only the eight without it
  for box := 0 to high(CRLF_BOXES) do
  begin
    Stream := TMemoryStream.Create;
    try
      PDF := TPdfDocument.Create(false, CP_WINANSI, pdfaNone);
      try
        PDF.CompressionMethod := cmNone;
        PDF.StandardFontsReplace := true;
        PDF.AddPage;
        PDF.Canvas.SetFont('Courier', 14, []);
        PDF.Canvas.SetLeading(16);
        PDF.Canvas.MultilineTextRect(PdfRect(72, 32, 72 + CRLF_BOXES[box], 0),
          'A BCDEFG'#13#10'Z', true);
        PDF.SaveToStream(Stream);
      finally
        PDF.Free;
      end;
      drawn := StreamToRaw(Stream);
      Check(PosEx('(A BCDEFG) Tj', drawn) > 0, 'the first line whole');
      Check(PosEx('(Z) Tj', drawn) > 0, 'the second line');
    finally
      Stream.Free;
    end;
  end;
  // nor the space that ends a word: 'A B' fits 26 pt with Tc 1, 'A B ' not
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, CP_WINANSI, pdfaNone);
    try
      PDF.CompressionMethod := cmNone;
      PDF.StandardFontsReplace := true;
      PDF.AddPage;
      PDF.Canvas.SetFont('Courier', 10, []);
      PDF.Canvas.SetCharSpace(1);
      PDF.Canvas.SetLeading(12);
      PDF.Canvas.MultilineTextRect(PdfRect(0, 24, 26, 0), 'A B C D', true);
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    drawn := StreamToRaw(Stream);
    Check(PosEx('(A B) Tj', drawn) > 0, 'A B on the first line');
    Check(PosEx('(C D) Tj', drawn) > 0, 'C D on the second line');
  finally
    Stream.Free;
  end;
  // nor the space before a CRLF, a word of its own: one break, not two
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, CP_WINANSI, pdfaNone);
    try
      PDF.CompressionMethod := cmNone;
      PDF.StandardFontsReplace := true;
      PDF.AddPage;
      PDF.Canvas.SetFont('Helvetica', 10, []);
      PDF.Canvas.SetCharSpace(0.5);
      PDF.Canvas.SetLeading(12);
      PDF.Canvas.MultilineTextRect(PdfRect(0, 24, 41, 0),
        'Item No '#13#10'1234', true);
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    drawn := StreamToRaw(Stream);
    Check(PosEx('(Item No) Tj', drawn) > 0, 'Item No on the first line');
    Check(PosEx('(1234) Tj', drawn) > 0, '1234 on the second line');
  finally
    Stream.Free;
  end;
  // a text exactly as wide as the box fits, whatever the rounding of the sum
  CheckEqual(MeasureClip(CP_WINANSI, '1234567890', 54, drawn, 9), 10,
    'ten in 54 pt');
  CheckEqual(drawn, '(1234567890)', 'ten drawn');
  // a long row too: 160 Courier 7 characters are 672 pt
  row := '';
  for i := 1 to 19 do
    row := row + '1234.56 ';
  row := row + '23456.64';
  CheckEqual(MeasureClip(CP_WINANSI, row, 672, drawn, 7), 160, '160 in 672 pt');
  CheckEqual(drawn, '(' + row + ')', 'the whole row drawn');
  // a character above U+FFFF is drawn as two glyphs, each with its Tc
  smile := '';
  SetLength(smile, 4);
  SetLength(smile, Ucs4ToUtf8($1F600, pointer(smile)));
  PDF := TPdfDocument.Create(false, CP_UTF8, pdfaNone);
  try
    PDF.StandardFontsReplace := true;
    PDF.AddPage;
    PDF.Canvas.SetFont('Courier', 10, []);
    PDF.Canvas.SetCharSpace(1);
    CheckSame(PDF.Canvas.TextWidth(smile), 13, 1E-4, 'U+1F600: ?? with Tc 1');
    CheckEqual(PDF.Canvas.MeasureText(smile, 12), 0, 'U+1F600 not in 12 pt');
    CheckEqual(PDF.Canvas.MeasureText(smile, 13), 4, 'U+1F600 in 13 pt');
    // a glyph of no advance gets its Tc too: Cafe, U+0301, s - six glyphs
    // of 6, 6, 6, 6, 0 and 6 pt with Tc -0.2 are 29 pt
    PDF.Canvas.SetFont(TEST_MONO, 10, [], TEST_FONT_CHARSET);
    PDF.Canvas.SetCharSpace(-0.2);
    CheckSame(PDF.Canvas.TextWidth(CAFE_DECOMPOSED), 29, 1E-4,
      'decomposed e acute with Tc -0.2');
    CheckEqual(PDF.Canvas.MeasureText(CAFE_DECOMPOSED, 29),
      length(CAFE_DECOMPOSED), 'decomposed e acute fits 29 pt');
    // and may make a prefix fit that the shorter one did not: Cafe is
    // 23.25 pt with Tc -0.25, Cafe and U+0301 23 pt
    PDF.Canvas.SetCharSpace(-0.25);
    CheckEqual(PDF.Canvas.MeasureText(CAFE_DECOMPOSED, 23),
      length(CAFE_DECOMPOSED) - 1, 'Cafe and the accent fit 23 pt');
  finally
    PDF.Free;
  end;
  // measuring registers a character for /ToUnicode: with no negative Tc,
  // nothing after the first character that does not fit is measured
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, CP_UTF8, pdfaNone);
    try
      PDF.CompressionMethod := cmNone;
      PDF.AddPage;
      PDF.Canvas.SetFont(TEST_MONO, 10, [], TEST_FONT_CHARSET);
      PDF.Canvas.MultilineTextRect(PdfRect(0, 100, 6, 0),
        'AB' + COMBINING_ACUTE, true);
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    drawn := StreamToRaw(Stream);
    Check(PosEx('(A) Tj', drawn) > 0, 'A drawn');
    Check(PosEx('<0301>', drawn) = 0, 'U+0301 not measured, not mapped');
  finally
    Stream.Free;
  end;
end;

// the PdfString of Chars in the code page of PDF, by its own converter
function CodePagePdfString(PDF: TPdfDocument; const Chars: array of word): PdfString;
begin
  PDF.Engine.UnicodeBufferToAnsiVar(@Chars[0], length(Chars),
    RawByteString(result));
end;

// on Linux and macOS mORMot converts the code pages with ICU, or else through
// the RTL (iconv): false, and reported, where neither knows code page 936
function CodePagesConverted(Test: TSynTestCase): boolean;
var
  w: SynUnicode;
  engine: TSynAnsiConvert;
begin
  SetLength(w, 1);
  w[1] := WideChar($4e2d);
  engine := TSynAnsiConvert.Engine(936);
  result := engine.AnsiToUnicodeString(engine.UnicodeStringToAnsi(w)) = w;
  {$ifdef OSWINDOWS}
  Test.Check(result, 'code page 936');
  {$else}
  Test.Check(true);
  if not result then
    Test.AddConsole('skipped: neither ICU nor iconv converts code page 936');
  {$endif OSWINDOWS}
end;

procedure TPdfSmokeTests.TestCodePageTextWidth;

  // Last = the bytes of the last character
  procedure SameWidth(CodePage: integer; const Font: RawUtf8;
    const Chars: array of word; Last: integer);
  var
    PDF: TPdfDocument;
    u: SynUnicode;
    s: PdfString;
    w: single;
    i: integer;
  begin
    SetString(u, PWideChar(@Chars[0]), length(Chars));
    PDF := TPdfDocument.Create(false, CodePage, pdfaNone);
    try
      PDF.AddPage;
      PDF.Canvas.SetFont(Font, 10, [], TEST_FONT_CHARSET);
      s := CodePagePdfString(PDF, Chars);
      Check(PDF.Engine.AnsiToUnicodeString(s) = u, 'converted both ways');
      for i := 1 to 2 do
      begin
        w := PDF.Canvas.UnicodeTextWidth(pointer(u));
        CheckSame(PDF.Canvas.TextWidth(s), w, 1E-4, 'measured as drawn');
        CheckEqual(PDF.Canvas.MeasureText(s, w), length(s), 'all fit');
        CheckEqual(PDF.Canvas.MeasureText(s, w - 0.1), length(s) - Last,
          'not the last character');
        PDF.Canvas.TextOut(20, 700, s); // now with the Unicode font
      end;
    finally
      PDF.Free;
    end;
  end;

begin
  { the bytes of a document of another code page than 1252 were measured as
    WinAnsi, and counted by the lead bytes of the system's code page }
  Check(EnsureTestFonts, 'the test fonts registered');
  if not CodePagesConverted(self) then
    exit;
  SameWidth(1252, TEST_SANS, [$e9, ord('t'), $e9], 1);
  SameWidth(1253, TEST_SANS, [ord('i'), $3a9, $3bc], 1);
  SameWidth(932, TEST_CJK, [ord('i'), $65e5, $672c], 2);
  SameWidth(936, TEST_CJK, [ord('i'), $4e2d, $6587], 2);
  SameWidth(949, TEST_CJK, [ord('i'), $4e2d, $6587], 2);
  SameWidth(950, TEST_CJK, [ord('i'), $4e2d, $6587], 2);
end;

procedure TPdfSmokeTests.TestCodePageFontKept;
const
  CODEPAGES: array[0..5] of integer = (1252, 874, 932, 936, 949, 950);
var
  PDF: TPdfDocument;
  expected, name: PdfString;
  i: integer;
begin
  { GDI ignores the face name of a font without the charset asked for, and
    the charset of the document was asked for }
  Check(EnsureTestFonts, 'the test fonts registered');
  for i := 0 to high(CODEPAGES) do
  begin
    PDF := TPdfDocument.Create(false, CODEPAGES[i], pdfaNone);
    try
      PDF.AddPage;
      expected := PDF.Canvas.SetFont(TEST_SANS, 10, [], TEST_FONT_CHARSET).Name;
      name := PDF.Canvas.SetFont(TEST_SANS, 10, []).Name;
      CheckEqual(name, expected, 'the font asked for');
    finally
      PDF.Free;
    end;
  end;
end;

procedure TPdfSmokeTests.TestFallbackOfCharset;
const
  CODEPAGES: array[0..4] of integer = (874, 932, 936, 949, 950);
  // a font with each code page, if Windows has it in its list
  FONTS: array[0..4] of RawUtf8 = ('Leelawadee UI', 'MS PGothic', 'SimSun',
    'Malgun Gothic', 'Microsoft JhengHei');
  // a Thai letter, and an ideograph of the four others
  CHARS: array[0..4] of word = ($0e01, $4e2d, $4e2d, $4e2d, $4e2d);
var
  PDF: TPdfDocument;
  names: IFontNameResolver;
  listed: TRawUtf8DynArray;
  w: array[0..1] of WideChar;
  name: RawUtf8;
  ok: boolean;
  i: integer;
begin
  { the default fallback font of a Chinese, Japanese or Korean document had
    no ideograph: Lucida Sans Unicode }
  Check(EnsureTestFonts, 'the test fonts registered');
  listed := nil;
  FontEnumerator.EnumTrueTypeFonts(listed);
  for i := 0 to high(CODEPAGES) do
  begin
    PDF := TPdfDocument.Create(false, CODEPAGES[i], pdfaNone);
    try
      PDF.AddPage;
      PDF.Canvas.SetFont(TEST_SANS, 10, [], TEST_FONT_CHARSET);
      w[0] := WideChar(CHARS[i]);
      w[1] := #0;
      PDF.Canvas.TextOutW(20, 700, @w);
      ok := true; // only Windows names a font for the charset, if it has one
      if Supports(FontEnumerator, IFontNameResolver, names) then
      begin
        name := names.CharSetFontName(PDF.CharSet);
        if name = '' then
          ok := FindRawUtf8(listed, FONTS[i]) < 0
        else
          ok := PosEx('<0000> Tj', PDF.Canvas.Contents.Writer.ToPdfString) = 0;
      end;
      Check(ok, Utf8ToString(FormatUtf8('fallback % in %',
        [StringToUtf8(PDF.FontFallBackName), CODEPAGES[i]])));
    finally
      PDF.Free;
    end;
  end;
end;

procedure TPdfSmokeTests.TestFontNameOtherLanguage;
const
  // 'MS Gothic' in Japanese
  GOTHIC: array[0..6] of WideChar = (
    WideChar($ff2d), WideChar($ff33), ' ', WideChar($30b4), WideChar($30b7),
    WideChar($30c3), WideChar($30af));
var
  PDF: TPdfDocument;
  fnt: TPdfFont;
  other: RawUtf8;
  listed: TRawUtf8DynArray;
  same: boolean;
begin
  { Windows lists a font with one name, in its own language; asked for by
    another one it was replaced by the fallback font }
  RawUnicodeToUtf8(@GOTHIC, length(GOTHIC), other);
  listed := nil;
  FontEnumerator.EnumTrueTypeFonts(listed);
  // listed as such on a Japanese Windows; FreeType knows no other name
  if not Supports(FontEnumerator, IFontNameResolver) then
    Check(true)
  else if (FindRawUtf8(listed, other) >= 0) or
          SystemFaceExtra(self, 'MS Gothic') then
  begin
    PDF := TPdfDocument.Create(false, 1252, pdfaNone);
    try
      PDF.AddPage;
      fnt := PDF.Canvas.SetFont('MS Gothic', 10, []);
      same := PDF.Canvas.SetFont(other, 10, []) = fnt;
    finally
      PDF.Free;
    end;
    Check(same, 'the same font by its Japanese name');
  end
  else
    Check(true);
end;

procedure TPdfSmokeTests.TestMultilineTextCodePage;

  // the characters drawn in each line, as literal or as glyphs
  function Lines(CodePage: integer; const Font: RawUtf8;
    const Chars: array of word; Fit: integer; Delta, CharSpace: single): RawUtf8;
  var
    PDF: TPdfDocument;
    txt: PdfString;
    s: RawUtf8;
    w: single;
    i, j: PtrInt;
  begin
    result := '';
    PDF := TPdfDocument.Create(false, CodePage, pdfaNone);
    try
      PDF.AddPage;
      PDF.Canvas.SetFont(Font, 10, [], TEST_FONT_CHARSET);
      PDF.Canvas.SetLeading(12);
      PDF.Canvas.SetCharSpace(CharSpace);
      txt := CodePagePdfString(PDF, Chars);
      w := PDF.Canvas.TextWidth(copy(txt, 1, Fit)) + Delta;
      PDF.Canvas.MultilineTextRect(PdfRect(20, 700, 20 + w, 600), txt, true);
      s := PDF.Canvas.Contents.Writer.ToPdfString;
    finally
      PDF.Free;
    end;
    i := 1;
    while i <= length(s) do
    begin
      if s[i] in ['(', '<'] then
      begin
        j := i + 1;
        while not (s[j] in [')', '>']) do
          inc(j);
        if s[i] = '(' then
          i := j - i - 1
        else
          i := (j - i) shr 2;
        result := FormatUtf8('%% ', [result, i]);
        i := j;
      end;
      inc(i);
    end;
  end;

const
  WIDE: array[0..3] of integer = (932, 936, 949, 950);
var
  i: integer;
begin
  Check(EnsureTestFonts, 'the test fonts registered');
  if not CodePagesConverted(self) then
    exit;
  // accents drawn and measured as such, whatever joins the words; the space
  // that ends a line is cut where it does not fit
  CheckEqual(Lines(1252, TEST_SANS, [$e9, $e9, $e9, $e9, 32, $e9, $e9, $e9,
    $e9, 32, $e9, $e9, $e9, $e9], 4, 1, 0), '4 4 4 ', 'accents');
  CheckEqual(Lines(1253, TEST_SANS, [$3a9, $3a9, 32, $3a9, $3a9], 2, 1, 0),
    '2 2 ', 'Greek wraps at its space');
  // joined by a sum of two strings, a part of the line was lost with FPC
  for i := 0 to high(WIDE) do
    CheckEqual(Lines(WIDE[i], TEST_CJK, [$4e2d, $6587, 32, $4e2d, $6587, 13, 10,
      $4e2d, 32, $6587], 9, 1, 0), '5 3 ', 'words joined');
end;

{$ifdef PDF_HASVCLCANVAS}
procedure TPdfSmokeTests.TestVclCanvasPenAfterText;
var
  PDF: TPdfDocumentVcl;
  Stream: TMemoryStream;
  s: RawByteString;
begin
  { SyncFont marked the whole state valid: a line drawn with the default pen
    after text on a new page wrote no line width, so it was 1 pt, not 0.75 }
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocumentVcl.Create(false, 0, pdfaNone);
    try
      PDF.CompressionMethod := cmNone;
      PDF.StandardFontsReplace := true;
      PDF.ScreenLogPixels := 96; // a 1 px pen is 0.75 pt, whatever the screen
      PDF.AddPage;
      PDF.VclCanvas.Font.Name := 'Helvetica';
      PDF.VclCanvas.TextOut(40, 40, 'Text first');
      PDF.VclCanvas.MoveTo(40, 100);
      PDF.VclCanvas.LineTo(200, 100);
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    s := StreamToRaw(Stream);
    Check(PosEx('0.75 w', s) > 0, 'the 1 px pen written as 0.75 pt');
  finally
    Stream.Free;
  end;
end;

procedure TPdfSmokeTests.TestVclCanvasFontAfterPdfCanvas;
var
  PDF: TPdfDocumentVcl;
  first: TPdfPage;
  courier: TPdfFont;
  ok: boolean;
begin
  { SyncFont skipped SetFont while Font was unchanged, though the page font
    had changed below it: GRestore, a direct SetFont, SetPage, the AddPage
    of the base class - wrong font, or no font at all on the page }
  PDF := TPdfDocumentVcl.Create(false, 0, pdfaNone);
  try
    PDF.CompressionMethod := cmNone;
    PDF.StandardFontsReplace := true;
    first := PDF.AddPage;
    PDF.AddPage;
    PDF.VclCanvas.Font.Name := 'Helvetica';
    PDF.VclCanvas.Font.Size := 12;
    PDF.VclCanvas.TextOut(40, 40, 'Helvetica');
    PDF.Canvas.GSave;
    PDF.VclCanvas.Font.Name := 'Courier';
    PDF.VclCanvas.Font.Size := 20;
    PDF.VclCanvas.TextOut(40, 80, 'Courier');
    courier := PDF.Canvas.Page.Font;
    PDF.Canvas.GRestore;
    PDF.VclCanvas.TextOut(40, 120, 'Courier');
    Check(PDF.Canvas.Page.Font = courier, 'after GRestore');
    PDF.Canvas.SetFont('Times', 9, []);
    PDF.VclCanvas.TextOut(40, 160, 'Courier');
    Check(PDF.Canvas.Page.Font = courier, 'after a direct SetFont');
    PDF.Canvas.SetFont('Courier', 9, []);
    PDF.VclCanvas.TextOut(40, 170, 'Courier');
    Check((PDF.Canvas.Page.Font = courier) and
          (PDF.Canvas.Page.FontSize = 20), 'after a SetFont of another size');
    ok := true;
    try
      PDF.Canvas.SetPage(first); // no font selected on it yet
      PDF.VclCanvas.TextOut(40, 200, 'Courier');
    except
      ok := false;
    end;
    Check(ok and
          (PDF.Canvas.Page.Font = courier), 'after SetPage');
    TPdfDocument(PDF).AddPage;
    PDF.VclCanvas.TextOut(40, 40, 'Courier');
    Check(PDF.Canvas.Page.Font = courier, 'after the AddPage of TPdfDocument');
  finally
    PDF.Free;
  end;
end;

procedure TPdfSmokeTests.TestVclCanvasFontCharset;
var
  PDF: TPdfDocumentVcl;
  Stream: TMemoryStream;
  s: RawByteString;
begin
  { SyncFont compared name, size and style: a change of the charset alone
    kept the font registered for the other one (its /Flags; on Windows the
    face GDI resolves for it) }
  Check(EnsureTestFonts, 'the test fonts registered');
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocumentVcl.Create(false, 0, pdfaNone);
    try
      PDF.CompressionMethod := cmNone;
      PDF.EmbeddedTTF := true;
      PDF.AddPage;
      PDF.VclCanvas.Font.Name := TEST_SYMBOL;
      PDF.VclCanvas.Font.Charset := DEFAULT_CHARSET;
      PDF.VclCanvas.TextOut(40, 40, 'AB');
      PDF.VclCanvas.Font.Charset := SYMBOL_CHARSET;
      PDF.VclCanvas.TextOut(40, 80, 'AB');
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    s := StreamToRaw(Stream);
    CheckEqual(CountOccurrences('/Type/FontDescriptor', s), 2,
      'one font for each charset');
  finally
    Stream.Free;
  end;
end;

procedure TPdfSmokeTests.TestMeasurerSymbolFace;
var
  PDF: TPdfDocument;
  measurer: TPdfFontMeasurer;
  drawn: single;
begin
  { the measurer of the bridge and TGDIPages asked GDI for ANSI_CHARSET,
    which maps a face of SYMBOL_CHARSET only (Wingdings) to another face;
    the bridge draws with Font.Charset, DEFAULT_CHARSET unless set }
  Check(EnsureTestFonts, 'the test fonts registered');
  PDF := TPdfDocument.Create(false, 0, pdfaNone);
  try
    PDF.AddPage;
    PDF.Canvas.SetFont(TEST_SYMBOL, 10, [], DEFAULT_CHARSET);
    drawn := PDF.Canvas.TextWidth('AB');
  finally
    PDF.Free;
  end;
  measurer := TPdfFontMeasurer.Create;
  try
    if Check(measurer.SetFont(TEST_SYMBOL, false, false, false), 'measurer') then
      CheckSame(measurer.TextWidth('AB', 10), drawn, 0.01,
        'measured with the face it is drawn with');
  finally
    measurer.Free;
  end;
end;

procedure TPdfSmokeTests.TestVclCanvasEllipseBox;
var
  PDF: TPdfDocumentVcl;
  Stream: TMemoryStream;
  s: RawByteString;
begin
  // pixels 220..380 x 120..200 at 96 dpi on A4 (842 pt): x 165..285, y 692..752
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocumentVcl.Create(false, 0, pdfaNone);
    try
      PDF.CompressionMethod := cmNone;
      PDF.StandardFontsReplace := true;
      PDF.ScreenLogPixels := 96;
      PDF.AddPage;
      PDF.VclCanvas.Rectangle(220, 120, 380, 200);
      PDF.VclCanvas.Ellipse(220, 120, 380, 200);
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    s := StreamToRaw(Stream);
    Check(PosEx('165 692 120 60 re', s) > 0, 'the rectangle');
    Check(PosEx('165 722 m', s) > 0, 'the ellipse starts at the left middle');
    Check(PosEx(' 225 692 c', s) > 0, 'its bottom');
    Check(PosEx(' 285 722 c', s) > 0, 'its right');
    Check(PosEx(' 225 752 c', s) > 0, 'its top');
  finally
    Stream.Free;
  end;
end;

procedure TPdfSmokeTests.TestVclCanvasPageHeight;
var
  PDF: TPdfDocumentVcl;
  Stream: TMemoryStream;
  s: RawByteString;
begin
  // pixels 120..200 at 96 dpi: 90..150 pt from the top - 445 on a landscape
  // A4 page (595 pt high), 692 on a portrait one (842 pt)
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocumentVcl.Create(false, 0, pdfaNone);
    try
      PDF.CompressionMethod := cmNone;
      PDF.StandardFontsReplace := true;
      PDF.ScreenLogPixels := 96;
      PDF.AddPage.PageLandscape := true;
      PDF.VclCanvas.Rectangle(220, 120, 380, 200);
      PDF.VclCanvas.Font.Name := 'Helvetica';
      PDF.VclCanvas.Font.Size := 12;
      PDF.VclCanvas.TextOut(40, 40, 'Landscape');
      PDF.AddPage;
      PDF.DefaultPageHeight := 792;
      PDF.VclCanvas.Rectangle(220, 120, 380, 200);
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    s := StreamToRaw(Stream);
    Check(PosEx('165 445 120 60 re', s) > 0, 'the rectangle on the landscape page');
    Check(PosEx(' 556 Td', s) > 0, 'the text on the landscape page');
    // 642 = 792 - 150: the new default, which the page does not have;
    // 692 = 842 - 150: the A4 height the page was added with
    Check((PosEx('165 642 120 60 re', s) = 0) and
          (PosEx('165 692 120 60 re', s) > 0),
      'the page added before the default changed keeps its height');
  finally
    Stream.Free;
  end;
end;

procedure TPdfSmokeTests.TestVclCanvasClearPenBrush;
var
  PDF: TPdfDocumentVcl;
  Stream: TMemoryStream;
  s: RawByteString;
begin
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocumentVcl.Create(false, 0, pdfaNone);
    try
      PDF.CompressionMethod := cmNone;
      PDF.StandardFontsReplace := true;
      PDF.AddPage;
      PDF.VclCanvas.Brush.Style := bsClear;
      PDF.VclCanvas.Pen.Style := psClear;
      PDF.VclCanvas.Rectangle(10, 10, 100, 50);
      PDF.VclCanvas.Ellipse(10, 60, 100, 100);
      PDF.VclCanvas.RoundRect(10, 110, 100, 150, 10, 10);
      PDF.VclCanvas.Polygon([Point(10, 160), Point(100, 160), Point(50, 200)]);
      PDF.VclCanvas.Brush.Style := bsSolid;
      PDF.VclCanvas.Polyline([Point(10, 210), Point(100, 210), Point(50, 250)]);
      // the control: the same rectangle with a pen is stroked
      PDF.VclCanvas.Brush.Style := bsClear;
      PDF.VclCanvas.Pen.Style := psSolid;
      PDF.VclCanvas.Rectangle(10, 10, 100, 50);
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    s := StreamToRaw(Stream);
    CheckEqual(CountOccurrences(' re'#10, s), 1, 'only the control rectangle');
    CheckEqual(CountOccurrences(#10'S'#10, s), 1, 'only the control is stroked');
    CheckEqual(CountOccurrences(' c'#10, s), 0, 'no ellipse, no rounded corners');
    CheckEqual(CountOccurrences(' l'#10, s), 0, 'no polygon, no polyline');
  finally
    Stream.Free;
  end;
end;

procedure TPdfSmokeTests.TestVclCanvasNegativeFontSize;

  function TextPos(Size: integer): RawUtf8;
  var
    PDF: TPdfDocumentVcl;
    Stream: TMemoryStream;
    raw: RawByteString;
    i: PtrInt;
  begin
    result := '';
    Stream := TMemoryStream.Create;
    try
      PDF := TPdfDocumentVcl.Create(false, 0, pdfaNone);
      try
        PDF.CompressionMethod := cmNone;
        PDF.StandardFontsReplace := true;
        PDF.ScreenLogPixels := 96; // 0.75 pt a pixel, whatever the screen
        PDF.AddPage;
        PDF.VclCanvas.Font.Name := 'Helvetica';
        PDF.VclCanvas.Font.Size := Size;
        PDF.VclCanvas.TextOut(40, 320, 'Text');
        PDF.SaveToStream(Stream);
      finally
        PDF.Free;
      end;
      raw := StreamToRaw(Stream);
      i := PosEx(' Td', raw);
      if i = 0 then
        exit;
      result := copy(raw, i - 20, 23);
    finally
      Stream.Free;
    end;
  end;

var
  pos: RawUtf8;
begin
  pos := TextPos(12);
  Check(PosEx(' 593 Td', pos) > 0, 'baseline 842 - (320 + 12) * 0.75');
  CheckEqual(TextPos(-12), pos, 'Size -12 as 12');
end;

procedure TPdfSmokeTests.TestVclCanvasPenStyles;
var
  PDF: TPdfDocumentVcl;
  first: TPdfPage;
  Stream: TMemoryStream;
  raw: RawByteString;
  s, seq: RawUtf8;
  p, b: PtrInt;

  procedure Line(Style: TPenStyle; Y: integer);
  begin
    PDF.VclCanvas.Pen.Style := Style;
    PDF.VclCanvas.MoveTo(10, Y);
    PDF.VclCanvas.LineTo(200, Y);
  end;

begin
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocumentVcl.Create(false, 0, pdfaNone);
    try
      PDF.CompressionMethod := cmNone;
      PDF.StandardFontsReplace := true;
      first := PDF.AddPage;
      Line(psSolid, 10);
      Line(psDash, 20);
      Line(psDot, 30);
      Line(psSolid, 40);
      Line(psSolid, 50);
      Line(psDashDot, 60);
      // a Q below the bridge brings the dashes back
      PDF.Canvas.GSave;
      Line(psSolid, 70);
      PDF.Canvas.GRestore;
      PDF.Canvas.GSave; // the depth of before, but not its pattern
      Line(psSolid, 80);
      PDF.Canvas.GRestore;
      Line(psDashDotDot, 90);
      // psClear strokes nothing and keeps the pattern
      Line(psClear, 95);
      PDF.AddPage; // no stroke on it
      PDF.VclCanvas.TextOut(10, 10, 'text');
      PDF.Canvas.SetPage(first); // its stream ends dashed
      Line(psSolid, 100);
      PDF.AddPage; // a new content stream starts solid
      Line(psSolid, 10);
      PDF.Canvas.GSave; // as an image's q/Q: undoes no pattern of the bridge
      PDF.Canvas.GRestore;
      Line(psSolid, 20);
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    raw := StreamToRaw(Stream);
    FastSetString(s, pointer(raw), length(raw)); // joined below: code page
    // the patterns in file order: the first page's stream, then the others
    seq := '';
    p := 0;
    repeat
      p := PosEx('] 0 d'#10, s, p + 1);
      if p = 0 then
        break;
      b := p;
      while (b > 1) and (s[b] <> '[') do
        dec(b);
      seq := seq + copy(s, b, p - b + 1) + '|';
    until false;
    CheckEqual(seq, '[4 4 ]|[1 1 ]|[]|[4 1 1 1 ]|[]|[]|[4 1 1 1 1 1 ]|[]|',
      'dash, dot, solid once, dash-dot, solid in q and after Q q, ' +
      'dash-dot-dot, solid after SetPage');
    CheckEqual(CountOccurrences(#10'S'#10, s), 12, 'every line stroked, none under psClear');
  finally
    Stream.Free;
  end;
end;

procedure TPdfSmokeTests.TestVclCanvasFillRectKeepsStyles;
var
  PDF: TPdfDocumentVcl;
  c: TPdfVclCanvas;
  Stream: TMemoryStream;
  s: RawByteString;
begin
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocumentVcl.Create(false, 0, pdfaNone);
    try
      PDF.CompressionMethod := cmNone;
      PDF.StandardFontsReplace := true;
      PDF.AddPage;
      c := PDF.VclCanvas;
      c.Pen.Style := psClear;
      c.Brush.Style := bsClear;
      c.FillRect(Rect(10, 10, 100, 50));
      Check(c.Pen.Style = psClear, 'the pen style');
      Check(c.Brush.Style = bsClear, 'the brush style');
      // so a line after it draws nothing
      c.MoveTo(10, 60);
      c.LineTo(100, 60);
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    s := StreamToRaw(Stream);
    CheckEqual(CountOccurrences(' l'#10, s), 0, 'no line under psClear');
  finally
    Stream.Free;
  end;
end;
{$endif PDF_HASVCLCANVAS}

end.
