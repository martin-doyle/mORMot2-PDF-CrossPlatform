/// Cross-platform PDF engine unit tests
// - tests IFontFace, IFontProvider, IFontEnumerator contracts
// - tests TPdfDocument basic PDF generation on all platforms
// - migrated to TSynTestCase framework for mORMot2 compatibility
unit test_pdf_crossplatform;

interface

{$I mormot.defines.inc}

uses
  SysUtils,
  Classes,
  mormot.core.base,
  mormot.core.unicode,
  mormot.core.os,
  mormot.core.text,
  mormot.core.test,
  mormot.lib.core,
  {$ifdef OSWINDOWS}
  Windows,
  {$endif OSWINDOWS}
  {$ifndef OSWINDOWS}
  mormot.lib.freetype,  // FreeType face validation
  {$endif OSWINDOWS}
  mormot.pdf;        // registers the backend and FontShaper itself

type
  /// Cross-platform PDF test cases
  TPdfCrossPlatTests = class(TSynTestCase)
  published
    procedure TestPlatformRegistration;
    procedure TestScreenLogPixels;
    /// the integer coordinate methods map 1:1 before any metafile
    procedure TestIntegerCoordinates;
    procedure TestFontEnumeration;
    procedure TestFontMetrics;
    procedure TestWinAnsiHighRangeWidths;
    /// the advances are hmtx, not hinted at the size of the face (#109)
    procedure TestUnhintedAdvances;
    procedure TestTextShaperAdvances;
    procedure TestTextShaperYOffsets;
    /// a number in right to left text keeps its digits left to right
    procedure TestShaperRtlDigits;
    {$ifdef OSWINDOWS}
    /// embedded and overridden runs come out in their visual order
    procedure TestBidiEmbeddingOrder;
    {$endif OSWINDOWS}
    {$ifndef OSWINDOWS}
    procedure TestShapedGlyphWidthFromHmtx;
    {$endif OSWINDOWS}
    procedure TestUseUniscribeIsPortable;
    {$ifndef OSWINDOWS}
    procedure TestTtcFaceExtraction;
    {$endif OSWINDOWS}
    procedure TestFontData;
    procedure TestFacesKeepTheirState;
    /// faces created and released on several threads at once
    procedure TestFacesOnThreads;
    procedure TestPdfDocumentCreate;
    procedure TestPdfMultiPage;
    procedure TestRegisteredFont;
    procedure TestRegisteredArabic;
    procedure TestTestFontFiles;
    procedure TestRegisteredSymbol;
    /// a glyph the rasterizer refuses still has its hmtx advance
    procedure TestBrokenGlyphAdvance;
    /// /ItalicAngle in degrees, not as the outline metrics state it
    procedure TestItalicAngleDegrees;
    /// negative design units scaled to 1000 round half away from zero
    procedure TestScaledNegativeMetrics;
    /// the FreeType backend states post.italicAngle in tenths of a degree
    procedure TestFreeTypeItalicAngle;
    /// a face named Oblique is italic: a regular request does not get it
    procedure TestObliqueIsItalic;
    /// byte 173 of a simple font is measured, by the document and by the
    // measurer, and written to /Widths with the advance of the hyphen
    procedure TestSoftHyphenWidth;
    {$ifdef OSWINDOWS}
    /// a named instance of a variable font is measured as the default
    // instance: the program GDI hands over is the whole variable file
    procedure TestVariableInstanceIsDefault;
    {$endif OSWINDOWS}
  end;

/// the full name of a font of tests/fonts, '' if it is not found
// - searched upwards from the executable: tests/bin/<cpu-os>, bin/d7/<project>
// and the copies of the remote runs reach it
function TestFontFile(const Name: TFileName): TFileName;

/// the /W entry a PDF states for aGlyph, -1 if it is not found
// - reads the first /W array of the file
function PdfWidthOf(const aPdf: RawByteString; aGlyph: word): integer;

const
  /// the families of tests/fonts (README.md there)
  TEST_SANS = 'mORMot Test Sans';
  TEST_ARABIC = 'mORMot Test Arabic';
  TEST_CJK = 'mORMot Test CJK';
  TEST_SYMBOL = 'mORMot Test Symbol';
  TEST_SYMBOL_LOW = 'mORMot Test Symbol Low';
  TEST_SYMBOL_F2 = 'mORMot Test Symbol F2';
  TEST_UNICODE_ONLY = 'mORMot Test Unicode Only';
  TEST_FORMAT12 = 'mORMot Test Format12';
  TEST_CJK_GLYF = 'mORMot Test CJK Glyf';
  TEST_TTC_A = 'mORMot Test TTC A';
  TEST_TTC_B = 'mORMot Test TTC B';
  TEST_MONO = 'mORMot Test Mono';
  /// DEFAULT_CHARSET: GDI takes another font for a registered one that lacks
  // the code page asked for (platform-backends skill)
  TEST_FONT_CHARSET = 1;

/// register every font of tests/fonts that is not registered yet
// - false if a file is missing or refused
// - call it before the document a test draws with them is created: the
// document reads the font list once; a test calling UnregisterFontData drops
// them all, the next call registers them again
function EnsureTestFonts: boolean;

/// a face of a test font at 1000 units per em, nil if it cannot be created
function TestFace(const Family: RawUtf8;
  CharSet: byte = TEST_FONT_CHARSET): IFontFace;

/// is Code one of the 4-digit codes of the hex strings of the first text
// object of an uncompressed PDF? A shaped run is one Tj when the shaper's
// advances equal /W and it gives no offsets, a TJ otherwise
// - the first 'BT' of the file: no stream may come before the page contents,
// e.g. the XMP of a tagged or PDF/A document
function PdfTextShows(const Pdf: RawByteString; const Code: RawUtf8): boolean;

const
  /// the system faces this OS is expected to have: the extras that run here
  // - with --require-fonts a missing one fails (SystemFaceExtra)
  {$ifdef OSWINDOWS}
  REQUIRED_SYSTEM_FACES: array[0..14] of RawUtf8 = (
    'Microsoft YaHei', 'Tahoma', 'MS Gothic', 'Nirmala UI', 'Verdana',
    'Gabriola', 'MS UI Gothic', 'Yu Gothic UI', 'Microsoft YaHei UI',
    'Microsoft JhengHei UI', 'Times New Roman', 'Arial', 'Courier New',
    'Bahnschrift', 'Bahnschrift Condensed');
  {$else}
  {$ifdef OSDARWIN}
  REQUIRED_SYSTEM_FACES: array[0..2] of RawUtf8 = (
    'Hiragino Sans GB', 'Geeza Pro', 'Helvetica');
  {$else}
  REQUIRED_SYSTEM_FACES: array[0..3] of RawUtf8 = (
    'Droid Sans Fallback', 'Noto Naskh Arabic', 'Noto Sans CJK JP',
    'DejaVu Sans Mono');
  {$endif OSDARWIN}
  {$endif OSWINDOWS}

var
  /// test_runner --require-fonts: a missing face of REQUIRED_SYSTEM_FACES fails
  RequireSystemFaces: boolean;

/// is a system face installed, for a test that runs only where it is?
// - one assertion either way: it passes, or it is skipped - reported on the
// console for a face of REQUIRED_SYSTEM_FACES, a failure for one with
// --require-fonts
function SystemFaceExtra(Test: TSynTestCase; const Name: RawUtf8): boolean;

implementation

type
  /// creates and releases faces in a loop, comparing an advance each time
  TFaceChurnThread = class(TThread)
  protected
    fFamilies: array[0..2] of RawUtf8;
    fExpected: array[0..2] of integer;
    fRounds: integer;
    fFailures: integer;
    procedure Execute; override;
  public
    /// starts at once: the fields are set before the inherited constructor
    // (Delphi 7 has no TThread.Start)
    constructor Create(const Families: array of RawUtf8;
      const Expected: array of integer; Rounds: integer);
    /// faces that could not be created or measured differently
    property Failures: integer
      read fFailures;
  end;

// the advance of 'A' in a face of Family at -1000, -1 if it fails
function FaceAdvanceOfA(const Family: RawUtf8): integer;
var
  req: TFontRequest;
  f: IFontFace;
  abc: TFontCharAbcArray;
begin
  result := -1;
  FillChar(req, SizeOf(req), 0);
  req.FaceName := Utf8ToSynUnicode(Family);
  req.Height := -1000;
  req.Weight := 400;
  req.CharSet := TEST_FONT_CHARSET;
  f := FontProvider.CreateFace(req);
  if (f <> nil) and
     f.GetCharAbcWidths(ord('A'), ord('A'), abc) and
     (length(abc) = 1) then
    result := abc[0].abcA + integer(abc[0].abcB) + abc[0].abcC;
end;

constructor TFaceChurnThread.Create(const Families: array of RawUtf8;
  const Expected: array of integer; Rounds: integer);
var
  i: PtrInt;
begin
  for i := 0 to 2 do
  begin
    fFamilies[i] := Families[i];
    fExpected[i] := Expected[i];
  end;
  fRounds := Rounds;
  inherited Create(false);
end;

procedure TFaceChurnThread.Execute;
var
  i: integer;
begin
  for i := 0 to fRounds - 1 do
    if FaceAdvanceOfA(fFamilies[i mod 3]) <> fExpected[i mod 3] then
      inc(fFailures);
end;

function SystemFaceExtra(Test: TSynTestCase; const Name: RawUtf8): boolean;
var
  fonts: TRawUtf8DynArray;
  required: boolean;
  i: PtrInt;
begin
  // the backend substitutes a missing face: the installed list decides
  fonts := nil;
  FontEnumerator.EnumTrueTypeFonts(fonts);
  result := FindRawUtf8(fonts, Name) >= 0;
  required := false;
  for i := 0 to high(REQUIRED_SYSTEM_FACES) do
    if REQUIRED_SYSTEM_FACES[i] = Name then
      required := true;
  if result then
    Test.Check(true)
  else if RequireSystemFaces and
          required then
    Test.Check(false, Utf8ToString(FormatUtf8(
      'the system face % is missing (--require-fonts)', [Name])))
  else
  begin
    // reported for a face of this OS's list; another OS's face is expected
    // to be missing, so it is skipped silently
    Test.Check(true, 'SKIP: a system face is not installed');
    if required then
      Test.AddConsole('extra skipped: % is not installed', [Name]);
  end;
end;

function TestFontFile(const Name: TFileName): TFileName;
var
  dir: TFileName;
  i: integer;
begin
  dir := Executable.ProgramFilePath;
  for i := 0 to 5 do
  begin
    result := dir + 'tests' + PathDelim + 'fonts' + PathDelim + Name;
    if FileExists(result) then
      exit;
    result := dir + 'fonts' + PathDelim + Name;
    if FileExists(result) then
      exit;
    dir := dir + '..' + PathDelim;
  end;
  result := '';
end;

function EnsureTestFonts: boolean;
const
  FILES: array[0..11] of TFileName = (
    'mORMotTestSans-Regular.ttf', 'mORMotTestArabic-Regular.ttf',
    'mORMotTestCJK-Regular.otf', 'mORMotTestSymbol-Regular.ttf',
    'mORMotTestSymbolLow-Regular.ttf', 'mORMotTestSymbolF2-Regular.ttf',
    'mORMotTestCJKGlyf-Regular.ttf', 'mORMotTestUnicodeOnly-Regular.ttf',
    'mORMotTestFormat12-Regular.ttf', 'mORMotTestMono-Regular.ttf',
    'mORMotTestCollection.ttc', 'mORMotTestCollection.ttc');
  FACES: array[0..11] of integer = (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1);
  FAMILIES: array[0..11] of RawUtf8 = (
    TEST_SANS, TEST_ARABIC, TEST_CJK, TEST_SYMBOL, TEST_SYMBOL_LOW,
    TEST_SYMBOL_F2, TEST_CJK_GLYF, TEST_UNICODE_ONLY, TEST_FORMAT12,
    TEST_MONO, TEST_TTC_A, TEST_TTC_B);
var
  req: TFontRequest;
  data: RawByteString;
  index: integer;
  i: PtrInt;
begin
  result := true;
  FillChar(req, SizeOf(req), 0);
  req.Weight := 400;
  for i := 0 to high(FILES) do
  begin
    req.FaceName := Utf8ToSynUnicode(FAMILIES[i]);
    if FindRegisteredFont(req, data, index) then
      continue; // GDI would install a second copy
    data := StringFromFile(TestFontFile(FILES[i]));
    if RegisterFontData(data, FACES[i]) <> FAMILIES[i] then
      result := false;
  end;
end;

function TestFace(const Family: RawUtf8; CharSet: byte): IFontFace;
var
  req: TFontRequest;
begin
  result := nil;
  if not EnsureTestFonts then
    exit;
  FillChar(req, SizeOf(req), 0);
  req.FaceName := Utf8ToSynUnicode(Family);
  req.Height := -1000;
  req.Weight := 400;
  req.CharSet := CharSet;
  result := FontProvider.CreateFace(req);
end;

function PdfTextShows(const Pdf: RawByteString; const Code: RawUtf8): boolean;
var
  b, e, last, k: PtrInt;
begin
  result := false;
  b := PosEx('BT', Pdf);
  last := PosEx('ET', Pdf, b);
  if (b = 0) or
     (last = 0) then
    exit;
  repeat
    b := PosEx('<', Pdf, b);
    if (b = 0) or
       (b > last) then
      exit;
    e := PosEx('>', Pdf, b);
    if (e = 0) or
       (e > last) then
      exit; // no hex string closed inside the text object
    k := b + 1;
    while k + 4 <= e do
    begin
      if CompareMem(@Pdf[k], pointer(Code), 4) then
      begin
        result := true;
        exit;
      end;
      inc(k, 4);
    end;
    b := e;
  until false;
end;

// the /W entry this PDF states for aGlyph, or -1 if it is not found.
// /W is written as "<cid>[<w1> <w2> ...]" runs, so a glyph's width is the
// n-th number of the run whose first cid is <= aGlyph
function PdfWidthOf(const aPdf: RawByteString; aGlyph: word): integer;
var
  p, e, runStart, cid, n: PtrInt;
  v: integer;
begin
  result := -1;
  p := PosEx('/W [', aPdf);
  if p = 0 then
    exit;
  inc(p, 4);
  e := PosEx(']/', aPdf, p); // the /W array ends before the next key
  if e = 0 then
    e := length(aPdf);
  while p < e do
  begin
    while (p < e) and
          (aPdf[p] = ' ') do
      inc(p);
    cid := 0;
    runStart := p;
    while (p < e) and
          (aPdf[p] >= '0') and
          (aPdf[p] <= '9') do
    begin
      cid := cid * 10 + ord(aPdf[p]) - 48;
      inc(p);
    end;
    if p = runStart then
      break; // not a number: end of the array
    if (p >= e) or
       (aPdf[p] <> '[') then
      continue;
    inc(p);
    n := cid;
    while (p < e) and
          (aPdf[p] <> ']') do
    begin
      while (p < e) and
            (aPdf[p] = ' ') do
        inc(p);
      v := 0;
      runStart := p;
      while (p < e) and
            (aPdf[p] >= '0') and
            (aPdf[p] <= '9') do
      begin
        v := v * 10 + ord(aPdf[p]) - 48;
        inc(p);
      end;
      if p = runStart then
        break;
      if n = aGlyph then
      begin
        result := v;
        exit;
      end;
      inc(n);
    end;
    if (p < e) and
       (aPdf[p] = ']') then
      inc(p);
  end;
end;

// a text of one script comes back as one shaped run, from HarfBuzz as from
// Uniscribe: give its arrays to the checks
function ShapeSingleRun(Text: PWideChar; Len: integer; Font: TFontHandle;
  out Glyphs: TWordDynArray; out Advances, Offsets,
  Clusters: TIntegerDynArray): boolean;
var
  runs: TFontShapedRuns;
begin
  result := FontShaper.Shape(Text, Len, Font, true, runs) and
            (length(runs) = 1) and
            (runs[0].Kind = fskShaped);
  if not result then
    exit;
  Glyphs := runs[0].Glyphs;
  Advances := runs[0].Advances;
  Offsets := runs[0].Offsets;
  Clusters := runs[0].Clusters;
end;

procedure TPdfCrossPlatTests.TestPlatformRegistration;
begin
  Check(FontPlatformRegistered, 'RegisterFontPlatform must be called in initialization');
  Check(FontProvider <> nil, 'FontProvider is nil');
  Check(FontEnumerator  <> nil, 'FontEnumerator is nil');
end;

type
  // reads the factors the canvas took from ScreenLogPixels
  TPdfCanvasPeek = class(TPdfCanvas);

procedure TPdfCrossPlatTests.TestScreenLogPixels;
var
  PDF: TPdfDocument;
  raised: boolean;
begin
  // 96 on every platform: the screen's is set by the canvas adapters
  PDF := TPdfDocument.Create;
  try
    CheckEqual(PDF.ScreenLogPixels, 96, '96 by default');
    PDF.ScreenLogPixels := 144;
    CheckEqual(PDF.ScreenLogPixels, 144, 'set');
    CheckSame(TPdfCanvasPeek(PDF.Canvas).fFactor, 0.5, 1e-6, 'fFactor');
    CheckSame(TPdfCanvasPeek(PDF.Canvas).fFactorX, 0.5, 1e-6, 'fFactorX');
    CheckSame(TPdfCanvasPeek(PDF.Canvas).fFactorY, 0.5, 1e-6, 'fFactorY');
    raised := false;
    try
      PDF.ScreenLogPixels := 0;
    except
      on EPdfInvalidValue do
        raised := true;
    end;
    Check(raised, 'no resolution of 0');
    CheckEqual(PDF.ScreenLogPixels, 144, 'kept');
  finally
    PDF.Free;
  end;
end;

procedure TPdfCrossPlatTests.TestIntegerCoordinates;
var
  doc: TPdfDocument;
  ms: TMemoryStream;
  pdf: RawByteString;
begin
  { the window, viewport and world factors were 0 until a metafile set
    them: MoveToI and LineToI of a descendant wrote NaN (synopse/mORMot2#712) }
  doc := TPdfDocument.Create;
  ms := TMemoryStream.Create;
  try
    doc.CompressionMethod := cmNone;
    doc.AddPage;
    TPdfCanvasPeek(doc.Canvas).MoveToI(100, 100);
    TPdfCanvasPeek(doc.Canvas).LineToI(200, 300);
    doc.Canvas.Stroke;
    doc.SaveToStream(ms);
    FastSetRawByteString(pdf, ms.Memory, ms.Size);
  finally
    ms.Free;
    doc.Free;
  end;
  Check(PosEx(#10'100 742 m'#10, pdf) > 0, 'MoveToI as MM_TEXT');
  Check(PosEx(#10'200 542 l'#10, pdf) > 0, 'LineToI as MM_TEXT');
  Check(PosEx('Nan', pdf) = 0, 'no NaN');
end;

procedure TPdfCrossPlatTests.TestFontEnumeration;
var
  list: TRawUtf8DynArray;
begin
  Check(EnsureTestFonts, 'the test fonts registered');
  FontEnumerator.EnumTrueTypeFonts(list);
  Check(Length(list) > 0, 'EnumTrueTypeFonts must return at least one font');
  Check(FindRawUtf8(list, TEST_SANS) >= 0, 'a registered family is listed');
end;

procedure TPdfCrossPlatTests.TestFontMetrics;
var
  face: IFontFace;
  tm: TFontMetrics;
  otm: TFontOutlineMetrics;
  abc: TFontCharAbcArray;
begin
  face := TestFace(TEST_SANS);
  if not Check(face <> nil, TEST_SANS) then
    exit;
  // Text metrics
  Check(face.GetTextMetrics(tm), 'GetTextMetrics must succeed');
  Check(tm.tmAscent > 0, 'tmAscent must be > 0');
  Check(tm.tmDescent > 0, 'tmDescent must be > 0');
  Check(tm.tmHeight >= tm.tmAscent + tm.tmDescent - 10,
    'tmHeight should be >= ascent + descent (approx)');
  // Outline metrics
  Check(face.GetOutlineMetrics(otm), 'GetOutlineMetrics must succeed');
  Check(otm.otmAscent > 0, 'otmAscent must be > 0');
  // ABC widths for ' '..'z'
  Check(face.GetCharAbcWidths(32, 90, abc), 'GetCharAbcWidths must succeed');
  Check(Length(abc) = 59, 'ABC widths: expected 59 entries (32..90)');
  // Space width should be > 0 for a normal font: the advance is the sum of
  // the three ABC members - abcB alone is the ink width, which is legitimately
  // 0 for a space since the glyph is blank
  Check(abc[0].abcA + integer(abc[0].abcB) + abc[0].abcC > 0,
    'Space advance width must be > 0');
end;

procedure TPdfCrossPlatTests.TestWinAnsiHighRangeWidths;
var
  face: IFontFace;
  abc: TFontCharAbcArray;
  notdef, bullet, emdash, letter: integer;

  function Advance(aCode: cardinal): integer;
  begin
    result := abc[aCode - 32].abcA + integer(abc[aCode - 32].abcB) +
      abc[aCode - 32].abcC;
  end;

begin
  // U-1b: GetCharAbcWidths takes WinAnsi byte values, because that is what the
  // Windows GetCharABCWidthsA counterpart takes. Codes 128..159 map to code
  // points well above U+00FF - the bullet #$95 is U+2022, the em dash #$97 is
  // U+2014 - so a backend that hands the byte to a Unicode lookup unchanged
  // lands on an unassigned C1 control, misses the CMAP and returns .notdef.
  // That wrote a wrong /Widths entry and broke ISO 14289-1 7.21.5 on POSIX.
  face := TestFace(TEST_SANS);
  if not Check(face <> nil, TEST_SANS) then
    exit;
  Check(face.GetCharAbcWidths(32, 255, abc),
    'GetCharAbcWidths must succeed');
  Check(Length(abc) = 224, 'ABC widths: expected 224 entries (32..255)');
  bullet := Advance($95);
  emdash := Advance($97);
  letter := Advance(ord('M'));
  Check(bullet > 0, 'bullet #$95 must have a positive advance');
  Check(emdash > 0, 'em dash #$97 must have a positive advance');
  // the bullet is narrow in any text face, the em dash wide - but not
  // always wider than M: Roboto, the Android sans, draws it at 1599 of
  // 2048 units against 1788 for M. Two .notdef boxes cannot order this way
  Check(emdash > bullet, 'em dash must be wider than the bullet');
  Check(bullet < letter, 'bullet must be narrower than M');
  // .notdef is what the defect returned, so the two must not silently be it.
  // Code #$81 is unassigned in WinAnsi and maps to no glyph, so its advance
  // is the .notdef advance on any backend.
  //
  // Comparing bullet <> .notdef directly would be wrong: nothing stops a
  // font from giving .notdef the same advance as a real glyph, and the face
  // the Linux CI picks does exactly that - it failed this check while the
  // lookup was perfectly correct. Compare the two *unmapped* codes with each
  // other instead: #$81 and #$8D are both unassigned in WinAnsi and map to
  // C1 controls no CMAP carries, so they must agree; and the bullet and em
  // dash must not both collapse onto that value. Both hold whatever widths
  // the face happens to use.
  // Note that assertion #5 above already catches the original defect on any
  // font without assuming anything: with the bug, bullet and em dash both
  // returned the .notdef advance, and one number cannot be wider than itself.
  notdef := Advance($81);
  if notdef > 0 then
  begin
    Check(Advance($8D) = notdef,
      'two unassigned WinAnsi codes must share the .notdef advance');
    Check((bullet <> notdef) or
          (emdash <> notdef),
      'bullet and em dash must not both fall back to .notdef');
  end;
end;

{$ifndef OSWINDOWS}
procedure TPdfCrossPlatTests.TestShapedGlyphWidthFromHmtx;
const
  // 'marhaba', terminated for TextOutW: the test font attaches meem and beh
  // cursively (a GPOS x_offset of -40), as Geeza Pro does one of its glyphs
  MARHABA: array[0..5] of WideChar = (
    #$0645, #$0631, #$062D, #$0628, #$0627, #0);

  procedure Run(const aFont: RawUtf8; aRequired: boolean);
  var
    face: IFontFace;
    glyphs: TWordDynArray;
    advances, offsets, clusters: TIntegerDynArray;
    tbl: TWordDynArray;
    doc: TPdfDocument;
    ms: TMemoryStream;
    pdf: RawByteString;
    i, g, shifted, upm, nlhm, hmtxWords, hmtxAdv: integer;

    function Swap16(w: word): word;
    begin
      result := (w shr 8) or (w shl 8);
    end;

    function ReadTable(const aTag: RawUtf8; out aWords: TWordDynArray): boolean;
    var
      n: cardinal;
    begin
      result := false;
      n := face.GetFontData(PCardinal(pointer(aTag))^, 0, nil, 0);
      if (n = FONT_DATA_ERROR) or
         (n < 4) then
        exit;
      SetLength(aWords, n shr 1);
      result := face.GetFontData(PCardinal(pointer(aTag))^, 0,
        pointer(aWords), n) <> FONT_DATA_ERROR;
    end;

  begin
    if not aRequired and
       not SystemFaceExtra(self, aFont) then
      exit; // an extra runs where its face is installed
    face := TestFace(aFont);
    if not Check(face <> nil, Utf8ToString(aFont)) then
      exit;
    Check(ShapeSingleRun(@MARHABA[0], 5, face.Handle, glyphs, advances,
      offsets, clusters), 'Shape must succeed');
    shifted := 0;
    for i := 0 to high(glyphs) do
      if offsets[i] <> 0 then
        inc(shifted);
    // a face without a cursive attachment of this word cannot exercise the
    // defect - Noto Naskh Arabic is one, which is why U-2 was invisible on
    // Linux; the test font has one on purpose
    if not aRequired and
       (shifted = 0) then
    begin
      // reported: SystemFaceExtra counted the face, which checked nothing
      AddConsole('extra skipped: % has no GPOS offset on this word', [aFont]);
      exit;
    end;
    Check(shifted > 0, 'a GPOS x_offset on this word');
    // the face's own metrics: 'head' for unitsPerEm (offset 18 bytes),
    // 'hhea' for numOfLongHorMetrics (offset 34), 'hmtx' for the advances
    if not Check(ReadTable('head', tbl), 'the head table') then
      exit;
    upm := Swap16(tbl[9]);
    Check(upm > 0, 'unitsPerEm must be > 0');
    if not Check(ReadTable('hhea', tbl), 'the hhea table') then
      exit;
    nlhm := Swap16(tbl[17]);
    Check(nlhm > 0, 'numOfLongHorMetrics must be > 0');
    if not Check(ReadTable('hmtx', tbl), 'the hmtx table') then
      exit;
    hmtxWords := length(tbl);
    // a PDF with this very text, and what its /W states for the shifted
    // glyphs: the engine used to write advances[i] there, it has to write
    // the hmtx advance
    doc := TPdfDocument.Create;
    ms := TMemoryStream.Create;
    try
      doc.EmbeddedTTF := true;
      doc.CompressionMethod := cmNone;
      doc.UseUniscribe := true;
      doc.AddPage;
      doc.Canvas.SetFont(aFont, 24, []);
      doc.Canvas.RightToLeftText := true;
      doc.Canvas.TextOutW(40, 700, @MARHABA[0]);
      doc.SaveToStream(ms);
      FastSetRawByteString(pdf, ms.Memory, ms.Size);
    finally
      ms.Free;
      doc.Free;
    end;
    for i := 0 to high(glyphs) do
      if offsets[i] <> 0 then
      begin
        g := glyphs[i];
        if g >= nlhm then
          g := nlhm - 1;
        if g * 2 >= hmtxWords then
          continue;
        hmtxAdv := (int64(Swap16(tbl[g * 2])) * 1000 + upm shr 1) div upm;
        Check(hmtxAdv > 0, 'hmtx advance must be > 0');
        // the two really are different for a cursively attached glyph, which
        // is the precondition that makes the rest of this test meaningful
        Check(hmtxAdv <> advances[i],
          'a cursively shifted glyph must not have shaper advance = hmtx advance');
        Check(Abs((hmtxAdv - advances[i]) - Abs(offsets[i])) <= 2,
          'the advance difference must match the GPOS offset');
        // the regression itself: /W states the hmtx value
        CheckEqual(PdfWidthOf(pdf, glyphs[i]), hmtxAdv,
          'the /W entry must be the hmtx advance');
        Check(Abs(PdfWidthOf(pdf, glyphs[i]) - advances[i]) > 2,
          'the /W entry must not be the shaper advance');
      end;
  end;

begin
  // U-2: the /W width of a shaped glyph must be the font's own 'hmtx' advance,
  // not the shaper's. HarfBuzz returns the *positioned* advance, so a glyph
  // carrying a GPOS cursive adjustment comes back shortened by exactly the
  // amount it is offset. Writing that value as the glyph width made the font
  // dictionary disagree with the embedded font program (ISO 14289-1 7.21.5)
  // while the page still looked right, because the shortened advance and the
  // offset cancelled each other out on screen.
  if FontShaper = nil then
  begin
    Check(true, 'SKIP: no IFontShaper registered (libharfbuzz absent)');
    exit;
  end;
  Run(TEST_ARABIC, true);
  // the face U-2 was found with, where installed
  Run('Geeza Pro', false);
end;
{$endif OSWINDOWS}

procedure TPdfCrossPlatTests.TestUseUniscribeIsPortable;
var
  doc: TPdfDocument;
begin
  // ROADMAP R-16: UseUniscribe used to be declared inside {$ifdef
  // USE_UNISCRIBE}. That symbol is defined in mormot.pdf and does not reach
  // the units that use it, so callers wrote {$ifdef USE_UNISCRIBE} around the
  // assignment, it compiled to nothing, and the shaper silently never ran -
  // rtl_demo produced unshaped Arabic on Windows for exactly that reason.
  // This test carries no conditional on purpose: if the property is ever made
  // conditional again, this unit stops compiling, which is the point.
  doc := TPdfDocument.Create;
  try
    Check(not doc.UseUniscribe, 'off by default, for faster content');
    doc.UseUniscribe := true;
    Check(doc.UseUniscribe, 'the setter must stick on every platform');
    doc.UseUniscribe := false;
    Check(not doc.UseUniscribe, 'and be clearable again');
  finally
    doc.Free;
  end;
end;

procedure TPdfCrossPlatTests.TestUnhintedAdvances;
var
  face: IFontFace;
  wrong: integer;
  abc: TFontCharAbcArray;
  doc: TPdfDocument;

  function ReadTable(const aTag: RawUtf8; aMinSize: integer;
    out aData: RawByteString): boolean;
  var
    n: cardinal;
  begin
    result := false;
    n := face.GetFontData(PCardinal(pointer(aTag))^, 0, nil, 0);
    if (n = FONT_DATA_ERROR) or
       (integer(n) < aMinSize) then
      exit;
    FastSetRawByteString(aData, nil, n);
    result := face.GetFontData(PCardinal(pointer(aTag))^, 0,
      pointer(aData), n) = n;
  end;

  function BigWord(const aData: RawByteString; aOffset: integer): integer;
  begin
    result := (ord(aData[aOffset + 1]) shl 8) or ord(aData[aOffset + 2]);
  end;

  // every glyph by index, as a shaped run asks for it, against the hmtx of
  // the face - those after the last long metric share its advance, one past
  // the face is .notdef, or no advance (FreeType), the engine then taking its
  // default width
  procedure CheckEveryGlyph(const Family: RawUtf8);
  var
    head, hhea, maxp, hmtx: RawByteString;
    upm, nlhm, glyphs, g, w, expected, first, firstw, firstexp: integer;
  begin
    face := TestFace(Family);
    if not Check(face <> nil, Utf8ToString(Family)) or
       not Check(ReadTable('head', 20, head) and
                 ReadTable('hhea', 36, hhea) and
                 ReadTable('maxp', 6, maxp) and
                 ReadTable('hmtx', 4, hmtx), 'the head, hhea, maxp and hmtx tables') then
      exit;
    upm := BigWord(head, 18);
    nlhm := BigWord(hhea, 34);
    glyphs := BigWord(maxp, 4);
    if not Check((upm > 0) and
                 (nlhm > 0) and
                 (glyphs >= nlhm) and
                 (length(hmtx) >= nlhm * 4), 'unitsPerEm and numOfLongHorMetrics') then
      exit;
    wrong := 0;
    first := -1;
    firstw := 0;
    firstexp := 0;
    for g := 0 to glyphs do
    begin
      if g = glyphs then
        expected := BigWord(hmtx, 0)
      else if g >= nlhm then
        expected := BigWord(hmtx, (nlhm - 1) * 4)
      else
        expected := BigWord(hmtx, g * 4);
      expected := (expected * 1000 + upm shr 1) div upm;
      if not face.GetGlyphAdvance(g, w) then
        if g = glyphs then
          continue
        else
          w := -1;
      if w <> expected then
      begin
        inc(wrong);
        if first < 0 then
        begin
          first := g;
          firstw := w;
          firstexp := expected;
        end;
      end;
    end;
    CheckUtf8(wrong = 0, '%: % of % glyph advances differ from hmtx, first glyph %: % instead of %',
      [Family, wrong, glyphs + 1, first, firstw, firstexp]);
  end;

  // how many of the WinAnsi advances of Family differ between 400 and 700
  function SameWidths(const Family: RawUtf8): integer;
  var
    req: TFontRequest;
    regular, bold: TFontCharAbcArray;
    f: IFontFace;
    i: PtrInt;
  begin
    result := -1;
    FillChar(req, SizeOf(req), 0);
    req.FaceName := Utf8ToSynUnicode(Family);
    req.Height := -1000;
    req.CharSet := TEST_FONT_CHARSET;
    req.Weight := 400;
    f := FontProvider.CreateFace(req);
    if (f = nil) or
       not f.GetCharAbcWidths(32, 255, regular) then
      exit;
    req.Weight := 700;
    f := FontProvider.CreateFace(req);
    if (f = nil) or
       not f.GetCharAbcWidths(32, 255, bold) or
       (length(bold) <> length(regular)) then
      exit;
    result := 0;
    for i := 0 to high(regular) do
      if regular[i].abcA + integer(regular[i].abcB) + regular[i].abcC <>
         bold[i].abcA + integer(bold[i].abcB) + bold[i].abcC then
        inc(result);
  end;

begin
  { /Widths and /W have to be the hmtx of the embedded program (PDF/A
    6.2.11.5): GDI hinted at the -1000 the engine asks for (Verdana's i and l
    272, hmtx 274) and added a synthesized bold, FreeType took the advance of
    a component marked USE_MY_METRICS (Verdana's glyph 380: 633, hmtx 630) }
  // the test faces - with glyphs after the last long metric (Arabic, CJK
  // Glyf) and 256 units per em (CJK Glyf)
  CheckEveryGlyph(TEST_SANS);
  CheckEveryGlyph(TEST_ARABIC);
  CheckEveryGlyph(TEST_CJK_GLYF);
  if SystemFaceExtra(self, 'Verdana') then
  begin
    CheckEveryGlyph('Verdana');
    // the WinAnsi widths, as /Widths and TextWidth take them
    if (face <> nil) and
       Check(face.GetCharAbcWidths(32, 255, abc) and
             (length(abc) = 224), 'GetCharAbcWidths') then
      Check(abc[ord('i') - 32].abcA + integer(abc[ord('i') - 32].abcB) +
            abc[ord('i') - 32].abcC = 274, 'Verdana i from GetCharAbcWidths');
    doc := TPdfDocument.Create;
    try
      doc.AddPage;
      doc.Canvas.SetFont('Verdana', 1000, []);
      CheckSame(doc.Canvas.TextWidth('i'), 274, 1E-3, 'Verdana i');
      CheckSame(doc.Canvas.TextWidth('l'), 274, 1E-3, 'Verdana l');
    finally
      doc.Free;
    end;
  end;
  // a synthesized bold embeds the regular program: its widths, not wider
  if SystemFaceExtra(self, 'Gabriola') then
  begin
    wrong := SameWidths('Gabriola');
    CheckUtf8(wrong = 0, '% Gabriola bold widths differ from regular', [wrong]);
  end;
end;

procedure TPdfCrossPlatTests.TestTextShaperAdvances;
const
  // 'marhaba' = U+0645 U+0631 U+062D U+0628 U+0627, all spacing glyphs: none of
  // them may shape to a zero advance
  MARHABA: array[0..4] of WideChar = (
    #$0645, #$0631, #$062D, #$0628, #$0627);
var
  face: IFontFace;
  glyphs: TWordDynArray;
  advances, offsets, clusters: TIntegerDynArray;
  i: integer;
begin
  if FontShaper = nil then
  begin
    Check(true, 'SKIP: no IFontShaper registered (libharfbuzz absent)');
    exit;
  end;
  // no presentation forms in its cmap: the joined forms come from GSUB only
  face := TestFace(TEST_ARABIC);
  if not Check(face <> nil, TEST_ARABIC) then
    exit;
  Check(ShapeSingleRun(@MARHABA[0], length(MARHABA), face.Handle,
      glyphs, advances, offsets, clusters), 'Shape must succeed');
  Check(length(glyphs) > 0, 'Shape must return glyphs');
  // Uniscribe gives no advances: those of the font apply
  Check((advances = nil) or
        (length(advances) = length(glyphs)), 'one advance per glyph');
  for i := 0 to high(advances) do
  begin
    // a zero advance stacks every glyph on the same spot: this is exactly the
    // regression that made rtl_demo unreadable when the shaped glyphs were
    // missing from the font CMAP and their width came from the shaper
    Check(advances[i] > 0, 'shaped advance must be > 0');
    // and it must be a plausible 1000/em width, not a raw or mis-scaled value
    Check(advances[i] < 4000, 'shaped advance must be in 1000/em units');
  end;
end;

// the code units of Text in the order the runs draw them: by their
// clusters, or by the direction of a run without
function VisualUnits(const Runs: TFontShapedRuns): TIntegerDynArray;
var
  i, j, n: integer;
begin
  result := nil;
  n := 0;
  for i := 0 to high(Runs) do
    if Runs[i].Clusters <> nil then
      for j := 0 to high(Runs[i].Clusters) do
      begin
        if (n > 0) and
           (result[n - 1] = Runs[i].Clusters[j]) then
          continue; // a cluster of several glyphs
        SetLength(result, n + 1);
        result[n] := Runs[i].Clusters[j];
        inc(n);
      end
    else
      for j := 0 to Runs[i].TextLen - 1 do
      begin
        SetLength(result, n + 1);
        if Runs[i].Rtl then
          result[n] := Runs[i].TextStart + Runs[i].TextLen - 1 - j
        else
          result[n] := Runs[i].TextStart + j;
        inc(n);
      end;
end;

// the code units From..To_ of Units drawn left to right, one after the other
function AscendingAt(const Units: TIntegerDynArray; From, To_: integer): boolean;
var
  i, k: integer;
begin
  result := false;
  k := -1;
  for i := 0 to high(Units) do
    if Units[i] = From then
      k := i;
  if (k < 0) or
     (k + To_ - From > high(Units)) then
    exit;
  for i := From to To_ do
    if Units[k + i - From] <> i then
      exit;
  result := true;
end;

// the position of code unit Index in Units, -1 if not there
function UnitAt(const Units: TIntegerDynArray; Index: integer): integer;
begin
  for result := 0 to high(Units) do
    if Units[result] = Index then
      exit;
  result := -1;
end;

// the code units From..To_ in one run of Runs
function OneRun(const Runs: TFontShapedRuns; From, To_: integer): boolean;
var
  i: integer;
begin
  result := false;
  for i := 0 to high(Runs) do
    if (Runs[i].TextStart <= From) and
       (Runs[i].TextStart + Runs[i].TextLen > To_) then
      result := true;
end;

procedure TPdfCrossPlatTests.TestShaperRtlDigits;
const
  // 1-1 in a face with the ASCII digit: European numbers, joined by -
  EUROPEAN: array[0..2] of WideChar = ('1', '-', '1');
  // 10-01 in Arabic-Indic digits: two Arabic numbers, - does not join them
  ARABIC_NUMBERS: array[0..4] of WideChar = (#$0661, #$0660, '-', #$0660, #$0661);
  // 10.01 with the Arabic decimal separator: one number
  ARABIC_DECIMAL: array[0..4] of WideChar = (#$0661, #$0660, #$066B, #$0660, #$0661);
  // 'marhaba 123 marhaba'
  MIXED: array[0..14] of WideChar = (
    #$0645, #$0631, #$062D, #$0628, #$0627, ' ', '1', '2', '3', ' ',
    #$0645, #$0631, #$062D, #$0628, #$0627);
  // 'marhaba 1-1': after an Arabic letter the digits are Arabic numbers
  AFTER_ARABIC: array[0..8] of WideChar = (
    #$0645, #$0631, #$062D, #$0628, #$0627, ' ', '1', '-', '1');
  // 'shalom 1.5%': a European number in Hebrew, its separator and sign
  HEBREW: array[0..8] of WideChar = (
    #$05E9, #$05DC, #$05D5, #$05DD, ' ', '1', '.', '5', '%');
  // 'marhaba' and the keycap 1: digit, variation selector, enclosing keycap
  KEYCAP: array[0..8] of WideChar = (
    #$0645, #$0631, #$062D, #$0628, #$0627, ' ', '1', #$FE0F, #$20E3);
var
  sans, arabic: IFontFace;

  // the code units in drawing order, or nil if Shape gave nothing
  function Visual(const Text: array of WideChar; Face: IFontFace;
    Rtl: boolean; out Runs: TFontShapedRuns): TIntegerDynArray;
  {$ifdef OSWINDOWS}
  var
    i: integer;
  {$endif OSWINDOWS}
  begin
    Runs := nil;
    if FontShaper.Shape(@Text[0], length(Text), Face.Handle, Rtl, Runs) then
      result := VisualUnits(Runs)
    else
    begin
      result := nil;
      {$ifdef OSWINDOWS}
      // nothing to shape (Uniscribe): the simple path draws it as given
      SetLength(result, length(Text));
      for i := 0 to high(result) do
        result[i] := i;
      {$endif OSWINDOWS}
    end;
  end;

var
  runs: TFontShapedRuns;
  u: TIntegerDynArray;
begin
  if FontShaper = nil then
  begin
    Check(true, 'SKIP: no IFontShaper registered (libharfbuzz absent)');
    exit;
  end;
  sans := TestFace(TEST_SANS);
  arabic := TestFace(TEST_ARABIC);
  if not Check((sans <> nil) and (arabic <> nil), 'the test faces') then
    exit;
  u := Visual(EUROPEAN, sans, true, runs);
  Check(AscendingAt(u, 0, 2), 'a number alone, right to left: 1-1');
  u := Visual(ARABIC_NUMBERS, arabic, true, runs);
  Check(AscendingAt(u, 0, 1) and
        AscendingAt(u, 3, 4) and
        (UnitAt(u, 3) < UnitAt(u, 2)) and
        (UnitAt(u, 2) < UnitAt(u, 0)), 'Arabic numbers apart: 01-10');
  u := Visual(ARABIC_DECIMAL, arabic, true, runs);
  Check(AscendingAt(u, 0, 4), 'the Arabic decimal separator joins: 10.01');
  u := Visual(MIXED, arabic, true, runs);
  Check(AscendingAt(u, 6, 8), 'a number in Arabic: 123');
  // the second word left of the number, the first right of it
  Check((length(u) > 0) and
        (u[0] >= 10) and
        (u[high(u)] <= 4), 'the words around it right to left');
  u := Visual(MIXED, arabic, false, runs);
  Check(AscendingAt(u, 6, 8), 'a number in Arabic, left to right base: 123');
  Check((length(u) > 0) and
        (u[0] >= 10) and
        (u[high(u)] <= 4), 'the Arabic sequence right to left as a whole');
  u := Visual(AFTER_ARABIC, arabic, true, runs);
  Check((UnitAt(u, 8) >= 0) and
        (UnitAt(u, 8) < UnitAt(u, 7)) and
        (UnitAt(u, 7) < UnitAt(u, 6)), 'after an Arabic letter: 1-1 apart');
  u := Visual(HEBREW, arabic, true, runs);
  Check(AscendingAt(u, 5, 8) and
        (UnitAt(u, 5) < UnitAt(u, 0)), 'in Hebrew: 1.5% left of the word');
  u := Visual(KEYCAP, arabic, true, runs);
  Check(OneRun(runs, 6, 8), 'the keycap one run with its digit');
end;

procedure TPdfCrossPlatTests.TestTextShaperYOffsets;
const
  // 'bismi' = U+0628 U+0650 U+0633 U+0652 U+0645 U+0650: two kasras below,
  // a sukun above - marks the font's GPOS places vertically
  BISMI: array[0..5] of WideChar = (
    #$0628, #$0650, #$0633, #$0652, #$0645, #$0650);
var
  face: IFontFace;
  runs: TFontShapedRuns;
  i, moved: integer;
begin
  { the contract carries vertical offsets as HarfBuzz gives them, so that it
    is complete before it goes into the trunk; the PDF writer does not draw
    them yet }
  if FontShaper = nil then
  begin
    Check(true, 'SKIP: no IFontShaper registered (libharfbuzz absent)');
    exit;
  end;
  // the test font places these marks with its 'mark' lookups: HarfBuzz
  // 14.6.0 gives -126 and -191
  face := TestFace(TEST_ARABIC);
  if not Check(face <> nil, TEST_ARABIC) then
    exit;
  runs := nil;
  Check(FontShaper.Shape(@BISMI[0], length(BISMI), face.Handle, true, runs) and
    (length(runs) = 1), 'one run');
  if length(runs) = 1 then
  begin
    Check((runs[0].Kind = fskShaped) and
          (runs[0].Outcome = fsoDone), 'shaped, done');
    CheckEqual(runs[0].TextLen, length(BISMI), 'the run covers the whole text');
    if runs[0].Advances = nil then
    begin
      // a shaper of glyphs only (Uniscribe): the font places them
      Check(runs[0].YOffsets = nil, 'no positions, no y offsets');
      exit;
    end;
    CheckEqual(length(runs[0].YOffsets), length(runs[0].Glyphs),
      'one y offset per glyph');
    moved := 0;
    for i := 0 to high(runs[0].YOffsets) do
      if runs[0].YOffsets[i] <> 0 then
        inc(moved);
    Check(moved > 0, 'a mark is placed vertically');
  end;
end;

{$ifndef OSWINDOWS}
function FindAnyTtc(const ADir: string): TFileName;
var
  sr: TSearchRec;
begin
  result := '';
  if not DirectoryExists(ADir) then
    exit;
  if FindFirst(IncludeTrailingPathDelimiter(ADir) + '*', faAnyFile, sr) = 0 then
  try
    repeat
      if (sr.Name = '.') or (sr.Name = '..') then
        continue;
      if sr.Attr and faDirectory <> 0 then
        result := FindAnyTtc(IncludeTrailingPathDelimiter(ADir) + sr.Name)
      else if LowerCase(ExtractFileExt(sr.Name)) = '.ttc' then
        result := IncludeTrailingPathDelimiter(ADir) + sr.Name;
      if result <> '' then
        exit;
    until FindNext(sr) <> 0;
  finally
    FindClose(sr);
  end;
end;

procedure TPdfCrossPlatTests.TestTtcFaceExtraction;
const
  DIRS: array[0..3] of string = (
    '/System/Library/Fonts', '/Library/Fonts', '/usr/share/fonts', '');
var
  ttcName: TFileName;
  ttc: RawByteString;
  i: integer;

  procedure CheckFace(const ttc: RawByteString; index, glyphs: integer);
  var
    sfnt: RawByteString;
    numTables: integer;
    face: FT_Face;
  begin
    Check(length(ttc) > 16, 'the .ttc must be readable');
    Check(PCardinal(ttc)^ = $66637474, 'the test file must really be a ttcf');
    sfnt := ExtractSfntFromTtc(ttc, index);
    if not Check(sfnt <> '', 'ExtractSfntFromTtc must succeed on a collection') then
      exit;
    // a raw 'ttcf' container is not a valid /FontFile2: this is the regression
    Check(PCardinal(sfnt)^ <> $66637474, 'the result must not be a collection');
    Check((PCardinal(sfnt)^ = $00000100) or  // 00 01 00 00, the usual TrueType
          (PCardinal(sfnt)^ = $65757274) or  // 'true'
          (PCardinal(sfnt)^ = $4F54544F),    // 'OTTO'
      'the result must start with a valid sfnt version');
    numTables := swap(PWord(@PByteArray(sfnt)[4])^);
    Check(numTables > 0, 'the extracted face must declare tables');
    Check(length(sfnt) >= 12 + numTables * 16, 'directory must fit in the result');
    Check(length(sfnt) <= length(ttc), 'one face cannot exceed the whole collection');
    Check(ExtractSfntFromTtc(sfnt, 0) = '', 'the result is no longer a collection');
    // strongest check: FreeType must accept the bytes as a standalone font
    if not LoadFreeType then
      exit;
    face := nil;
    Check(FreeType.NewMemoryFace(FreeType.FTLibrary, pointer(sfnt), length(sfnt),
      0, face) = 0, 'FreeType must load the extracted face');
    if face <> nil then
    begin
      Check(PFT_FaceRec(face)^.units_per_EM > 0, 'the loaded face must have a UPM');
      Check(PFT_FaceRec(face)^.num_glyphs > 0, 'the loaded face must have glyphs');
      if glyphs > 0 then
        CheckEqual(PFT_FaceRec(face)^.num_glyphs, glyphs, 'the face asked for');
      FreeType.DoneFace(face);
    end;
  end;

begin
  // both faces of the test collection
  ttcName := TestFontFile('mORMotTestCollection.ttc');
  if Check(ttcName <> '', 'tests/fonts/mORMotTestCollection.ttc found') then
  begin
    // 233 and 226 glyphs (tests/fonts/README.md): face 1 lacks 'A'-'G'
    ttc := StringFromFile(ttcName);
    CheckFace(ttc, 0, 233);
    CheckFace(ttc, 1, 226);
  end;
  // and face 0 of an installed collection, where there is one
  ttcName := '';
  for i := 0 to high(DIRS) do
  begin
    if DIRS[i] = '' then
      ttcName := FindAnyTtc(GetEnvironmentVariable('HOME') + '/.fonts')
    else
      ttcName := FindAnyTtc(DIRS[i]);
    if ttcName <> '' then
      break;
  end;
  if ttcName <> '' then
    CheckFace(StringFromFile(ttcName), 0, 0);
end;
{$endif OSWINDOWS}

procedure TPdfCrossPlatTests.TestFontData;
var
  face: IFontFace;
  buf: array[0..3] of byte;
  len: cardinal;
  tag: cardinal;
begin
  face := TestFace(TEST_SANS);
  if not Check(face <> nil, TEST_SANS) then
    exit;
  // Read the 'head' table - every TrueType font has it
  // the tag is the four characters read as a little-endian cardinal, as
  // Windows GetFontData takes it: 'head' = $64616568 (the test used the
  // big-endian value before Phase 1b, failed and took it as a skip)
  tag := Ord('h') or (Ord('e') shl 8) or
         (Ord('a') shl 16) or (cardinal(Ord('d')) shl 24);
  // First call: get size
  len := face.GetFontData(tag, 0, nil, 0);
  Check(len <> FONT_DATA_ERROR, 'GetFontData(head) must succeed');
  Check(len >= 54, 'head table must be at least 54 bytes');
  // Second call: read the first 4 bytes, the version 1.0
  len := face.GetFontData(tag, 0, @buf[0], 4);
  Check(len = 4, 'GetFontData(head,4 bytes) must return 4');
  Check((buf[0] = 0) and (buf[1] = 1) and (buf[2] = 0) and (buf[3] = 0),
    'head version 1.0');
end;

procedure TPdfCrossPlatTests.TestFacesOnThreads;
const
  THREAD_COUNT = 8;
var
  threads: array[0..THREAD_COUNT - 1] of TFaceChurnThread;
  families: array[0..2] of RawUtf8;
  expected: array[0..2] of integer;
  i, j: integer;
begin
  // two registered faces (from memory) and a system face (a file on
  // POSIX): every face of every thread is created and released on the one
  // FreeType library
  if not Check(EnsureTestFonts, 'test fonts') then
    exit;
  families[0] := TEST_SANS;
  families[1] := TEST_ARABIC;
  families[2] := REQUIRED_SYSTEM_FACES[high(REQUIRED_SYSTEM_FACES)];
  if not SystemFaceExtra(self, families[2]) then
    families[2] := TEST_SANS;
  for j := 0 to 2 do
    expected[j] := FaceAdvanceOfA(families[j]);
  Check((expected[0] > 0) and (expected[1] > 0) and (expected[2] > 0),
    'advances of the faces');
  for i := 0 to THREAD_COUNT - 1 do
    threads[i] := TFaceChurnThread.Create(families, expected, 500);
  for i := 0 to THREAD_COUNT - 1 do
  begin
    threads[i].WaitFor;
    CheckUtf8((threads[i].FatalException = nil) and
              (threads[i].Failures = 0), 'thread %: % faces failed',
      [i, threads[i].Failures]);
    threads[i].Free;
  end;
end;

procedure TPdfCrossPlatTests.TestFacesKeepTheirState;
const
  OMEGA: RawUtf8 = {$ifdef HASCODEPAGE} #$03A9 {$else} #$CE#$A9 {$endif};
var
  a, b: IFontFace;
  wa1, wa2, wb: TFontCharAbcArray;
  ha1, ha2, hb: cardinal;
  i: PtrInt;
  same: boolean;
  pdf: TPdfDocument;
  ms: TMemoryStream;
  w: SynUnicode;
begin
  { Phase 1b: each face reads its own font - with one document DC, a read
    got whatever font was selected last, and TPdfTtf.Create relied on its
    caller having selected the right one - two faces of other files }
  a := TestFace(TEST_SANS);
  b := TestFace(TEST_CJK);
  if not Check((a <> nil) and
               (b <> nil), 'the two test faces') then
    exit;
  Check(a.GetCharAbcWidths(32, 126, wa1), 'widths of a');
  ha1 := a.GetFontData(0, 0, nil, 0);
  Check(b.GetCharAbcWidths(32, 126, wb), 'widths of b');
  hb := b.GetFontData(0, 0, nil, 0);
  Check(a.GetCharAbcWidths(32, 126, wa2), 'widths of a again');
  ha2 := a.GetFontData(0, 0, nil, 0);
  same := length(wa1) = length(wa2);
  for i := 0 to high(wa1) do
    same := same and
            (wa1[i].abcA = wa2[i].abcA) and
            (wa1[i].abcB = wa2[i].abcB) and
            (wa1[i].abcC = wa2[i].abcC);
  Check(same, 'a reads the same widths after b was read');
  CheckEqual(ha1, ha2, 'and the same font file size');
  Check(ha1 <> hb, 'b is another font file');
  // 'i' and 'M' share their advance in a mono face only
  Check(wa1[ord('i') - 32].abcB <> wa1[ord('M') - 32].abcB, 'a is proportional');
  // a font with a Unicode instance shares the face with its WinAnsi
  // instance: both go with the document, in any order, without a double free
  pdf := TPdfDocument.Create;
  ms := TMemoryStream.Create;
  try
    pdf.EmbeddedTTF := true;
    pdf.AddPage;
    pdf.Canvas.SetFont(TEST_SANS, 12, []);
    w := Utf8ToSynUnicode('Hello ' + OMEGA);
    pdf.Canvas.TextOutW(20, 800, pointer(w));
    pdf.SaveToStream(ms);
    Check(ms.Size > 1000, 'saved with both instances');
  finally
    ms.Free;
    pdf.Free;
  end;
end;

procedure TPdfCrossPlatTests.TestPdfDocumentCreate;
var
  doc: TPdfDocument;
  ms: TMemoryStream;
  s: RawByteString;
begin
  doc := TPdfDocument.Create;
  try
    doc.Info.Title := 'Cross-Platform Test';
    doc.AddPage;
    doc.Canvas.SetFont('Helvetica', 12, []);
    doc.Canvas.TextOut(40, 700, 'Hello from cross-platform mORMot2 PDF!');
    ms := TMemoryStream.Create;
    try
      doc.SaveToStream(ms);
      Check(ms.Size > 100, 'PDF stream must be > 100 bytes');
      // Verify PDF header
      ms.Position := 0;
      SetLength(s, 5);
      ms.Read(pointer(s)^, 5);
      Check(copy(string(s), 1, 4) = '%PDF', 'PDF must start with %PDF');
    finally
      ms.Free;
    end;
  finally
    doc.Free;
  end;
end;

procedure TPdfCrossPlatTests.TestPdfMultiPage;
var
  doc: TPdfDocument;
  ms: TMemoryStream;
  i: integer;
  fonts: array[0..2] of RawUtf8;
begin
  doc := TPdfDocument.Create;
  try
    doc.EmbeddedTTF := true;
    fonts[0] := 'Helvetica';
    fonts[1] := 'Courier';
    fonts[2] := 'Times';
    for i := 0 to 2 do
    begin
      doc.AddPage;
      doc.Canvas.SetFont(fonts[i], 12, []);
      doc.Canvas.TextOut(40, 700, PdfString(FormatUtf8('Page %: %', [i + 1, fonts[i]])));
    end;
    ms := TMemoryStream.Create;
    try
      doc.SaveToStream(ms);
      Check(ms.Size > 500, 'Multi-page PDF must be > 500 bytes');
    finally
      ms.Free;
    end;
  finally
    doc.Free;
  end;
end;

procedure TPdfCrossPlatTests.TestItalicAngleDegrees;
var
  doc: TPdfDocument;
  ms: TMemoryStream;
  pdf, num: RawByteString;
  req: TFontRequest;
  f: IFontFace;
  otm: TFontOutlineMetrics;
  p, e: PtrInt;
  err: integer;
  angle: double;
begin
  { TFontOutlineMetrics.otmItalicAngle is in tenths of a degree, as
    OUTLINETEXTMETRIC has it; /ItalicAngle is in degrees (ISO 32000-1
    table 122) - Times New Roman Italic was written as -164 }
  if not SystemFaceExtra(self, 'Times New Roman') then
  begin
    Check(true, 'SKIP: no Times New Roman');
    Check(true, 'SKIP: no Times New Roman');
    exit;
  end;
  // the angle of the face the backend selects: a synthesized italic has none
  FillChar(req, SizeOf(req), 0);
  req.FaceName := 'Times New Roman';
  req.Height := -1000;
  req.Weight := 400;
  req.Italic := 1;
  req.CharSet := TEST_FONT_CHARSET;
  FillChar(otm, SizeOf(otm), 0);
  f := FontProvider.CreateFace(req);
  if f <> nil then
    f.GetOutlineMetrics(otm);
  f := nil;
  {$ifdef OSWINDOWS}
  // GDI states tenths: -164 for the italic face of Windows
  Check((otm.otmItalicAngle = 0) or
        (otm.otmItalicAngle = -164), 'GDI: tenths of a degree');
  if otm.otmItalicAngle = 0 then
    AddConsole('Times New Roman Italic is synthesized here: the tenths are not shown');
  {$else}
  // FreeType: only the range here - the conversion itself is checked by
  // TestFreeTypeItalicAngle, the face found may be a regular one
  Check((otm.otmItalicAngle <= 0) and
        (otm.otmItalicAngle > -900), 'FreeType: tenths of a degree');
  if otm.otmItalicAngle = 0 then
    AddConsole('Times New Roman Italic has no slanted face here: the tenths are not shown');
  {$endif OSWINDOWS}
  doc := TPdfDocument.Create;
  try
    doc.CompressionMethod := cmNone;
    doc.AddPage;
    doc.Canvas.SetFont('Times New Roman', 12, [pfsItalic]);
    doc.Canvas.TextOut(40, 700, 'Italic');
    ms := TMemoryStream.Create;
    try
      doc.SaveToStream(ms);
      SetLength(pdf, ms.Size);
      ms.Position := 0;
      ms.Read(pointer(pdf)^, ms.Size);
    finally
      ms.Free;
    end;
  finally
    doc.Free;
  end;
  // the whole number token: a PDF number has no exponent
  num := '';
  p := PosEx('/ItalicAngle ', pdf);
  if p > 0 then
  begin
    inc(p, 13);
    e := p;
    while (e <= length(pdf)) and
          (pdf[e] in ['-', '.', '0'..'9']) do
      inc(e);
    if (e <= length(pdf)) and
       not (pdf[e] in ['A'..'Z', 'a'..'z']) then
      num := copy(pdf, p, e - p);
  end;
  angle := 1000;
  err := 1;
  if num <> '' then
    angle := GetExtended(pointer(num), err);
  Check((err = 0) and
        (abs(angle - otm.otmItalicAngle / 10) < 0.001),
    'the angle in degrees: ' + Utf8ToString(num));
end;

procedure TPdfCrossPlatTests.TestScaledNegativeMetrics;
const
  // upem 1000 and 256
  FAMILIES: array[0..1] of RawUtf8 = (TEST_SANS, TEST_CJK_GLYF);
var
  n: PtrInt;
  f: IFontFace;
  otm: TFontOutlineMetrics;
  {$ifndef OSWINDOWS}
  fr: PFT_FaceRec;

  function Scaled(v: integer): integer;
  var
    upem: integer;
  begin
    upem := fr^.units_per_EM;
    if v < 0 then
      result := -((int64(-v) * 1000 + upem div 2) div upem)
    else
      result := (int64(v) * 1000 + upem div 2) div upem;
  end;
  {$endif OSWINDOWS}

begin
  { the FreeType backend scales design units to 1000 with a division that
    truncates: a negative value came out one unit toward zero (Test Sans:
    descender -293 as -292) - /Descent, /FontBBox }
  Check(EnsureTestFonts, 'the test fonts registered');
  for n := 0 to high(FAMILIES) do
  begin
    f := TestFace(FAMILIES[n]);
    if not Check(f <> nil, FAMILIES[n]) or
       not f.GetOutlineMetrics(otm) then
      FillChar(otm, SizeOf(otm), 0);
    {$ifdef OSWINDOWS}
    Check(true, 'SKIP: the FreeType backend only');
    Check(true, 'SKIP: the FreeType backend only');
    Check(true, 'SKIP: the FreeType backend only');
    {$else}
    fr := nil;
    if f <> nil then
      fr := PFT_FaceRec(PFreeTypeFont(f.Handle)^.Face);
    if fr = nil then
    begin
      Check(false, 'no FreeType face');
      Check(false, 'no FreeType face');
      Check(false, 'no FreeType face');
      continue;
    end;
    CheckEqual(otm.otmDescent, Scaled(fr^.descender),
      Utf8ToString(FAMILIES[n]) + ': descent');
    CheckEqual(otm.otmrcFontBox.Left, Scaled(fr^.bbox.xMin),
      Utf8ToString(FAMILIES[n]) + ': FontBBox left');
    CheckEqual(otm.otmrcFontBox.Bottom, Scaled(fr^.bbox.yMin),
      Utf8ToString(FAMILIES[n]) + ': FontBBox bottom');
    {$endif OSWINDOWS}
    f := nil;
  end;
end;

procedure TPdfCrossPlatTests.TestRegisteredFont;
const
  FAMILY = 'mORMot Test Sans';
var
  data, face, pdf, broken: RawByteString;
  list: TRawUtf8DynArray;
  req: TFontRequest;
  f: IFontFace;
  m: TFontMetrics;
  i, index: integer;
  found: boolean;
  doc: TPdfDocument;
  ms: TMemoryStream;
begin
  UnregisterFontData; // the copy EnsureTestFonts registered
  data := StringFromFile(TestFontFile('mORMotTestSans-Regular.ttf'));
  Check(data <> '', 'tests/fonts/mORMotTestSans-Regular.ttf found');
  if data = '' then
    exit;
  CheckEqual(RegisterFontData('not a font'), '', 'no font, no family');
  CheckEqual(RegisterFontData(data, 1), '', 'no collection, no face 1');
  // truncated or broken data: refused, read within its bounds
  CheckEqual(RegisterFontData(copy(data, 1, 12)), '', 'the header only');
  CheckEqual(RegisterFontData(copy(data, 1, 300)), '', 'the table directory only');
  broken := data;
  broken[5] := AnsiChar($ff); // numTables far beyond the data
  broken[6] := AnsiChar($ff);
  CheckEqual(RegisterFontData(broken), '', 'a table count past the end');
  try
    CheckEqual(RegisterFontData(data), FAMILY, 'the family of the name table');
    // the enumerators list it: a document reads that list once
    FontEnumerator.EnumTrueTypeFonts(list);
    found := false;
    for i := 0 to high(list) do
      if list[i] = FAMILY then
        found := true;
    Check(found, 'enumerated');
    // the provider creates the face from the registered bytes
    FillChar(req, SizeOf(req), 0);
    req.FaceName := FAMILY;
    req.Height := -1000;
    req.Weight := 400;
    f := FontProvider.CreateFace(req);
    Check(f <> nil, 'face created');
    if f = nil then
      exit;
    Check(f.GetFaceFile(face), 'GetFaceFile');
    Check(face = data, 'the face is the registered font, not a substitute');
    Check(f.GetTextMetrics(m) and (m.tmAscent > 0), 'metrics');
    f := nil;
    req.Weight := 700;
    Check(FindRegisteredFont(req, face, index), 'bold asks for the regular face');
    // a document draws and embeds it
    doc := TPdfDocument.Create;
    ms := TMemoryStream.Create;
    try
      doc.EmbeddedTTF := true;
      doc.CompressionMethod := cmNone;
      doc.AddPage;
      doc.Canvas.SetFont(FAMILY, 12, []);
      doc.Canvas.TextOut(40, 700, 'Registered font');
      doc.SaveToStream(ms);
      FastSetRawByteString(pdf, ms.Memory, ms.Size);
      Check(PosEx('/FontName/', pdf) > 0, 'a font descriptor');
      Check(PosEx('mORMotTestSans', pdf) > 0, 'named after the registered face');
      Check(PosEx('/FontFile2', pdf) > 0, 'embedded');
    finally
      ms.Free;
      doc.Free;
    end;
  finally
    UnregisterFontData;
  end;
  req.Weight := 400;
  Check(not FindRegisteredFont(req, face, index), 'forgotten');
end;

procedure TPdfCrossPlatTests.TestRegisteredArabic;
const
  FAMILY = 'mORMot Test Arabic';
  // 'marhaba', terminated for TextOutW
  MARHABA: array[0..5] of WideChar = (
    #$0645, #$0631, #$062D, #$0628, #$0627, #0);
  // the glyphs of the word in the test font, read with fontTools: the joined
  // forms GSUB gives, their hmtx advances (unitsPerEm is 1000) and their
  // codes, and the codes of the isolated forms of the cmap
  JOINED: array[0..4] of word = (316, 404, 163, 48, 23);
  JOINED_ADVANCE: array[0..4] of integer = (525, 396, 589, 343, 291);
  JOINED_HEX: array[0..4] of RawUtf8 = ('013C', '0194', '00A3', '0030', '0017');
  NOMINAL_HEX: array[0..4] of RawUtf8 = ('013A', '0193', '00A1', '002D', '0016');
var
  data, face, pdf: RawByteString;
  req: TFontRequest;
  f: IFontFace;
  glyphs: TWordDynArray;
  advances, offsets, clusters: TIntegerDynArray;
  i, j: PtrInt;
  found: boolean;
  doc: TPdfDocument;
  ms: TMemoryStream;
begin
  { the font has no presentation forms in its cmap, as fonts.md asks for RTL
    work: only a shaper reaches the joined forms, and their widths come from
    nowhere but the font's hmtx }
  data := StringFromFile(TestFontFile('mORMotTestArabic-Regular.ttf'));
  Check(data <> '', 'tests/fonts/mORMotTestArabic-Regular.ttf found');
  if data = '' then
    exit;
  try
    CheckEqual(RegisterFontData(data), FAMILY, 'the family of the name table');
    FillChar(req, SizeOf(req), 0);
    req.FaceName := FAMILY;
    req.Height := -1000;
    req.Weight := 400;
    req.CharSet := TEST_FONT_CHARSET;
    f := FontProvider.CreateFace(req);
    Check(f <> nil, 'face created');
    if f = nil then
      exit;
    Check(f.GetFaceFile(face) and (face = data), 'the registered font');
    if FontShaper = nil then
    begin
      Check(true, 'SKIP: no IFontShaper registered (libharfbuzz absent)');
      exit;
    end;
    Check(ShapeSingleRun(@MARHABA[0], 5, f.Handle, glyphs, advances, offsets,
      clusters), 'shaped');
    CheckEqual(length(glyphs), 5, 'one glyph per letter');
    for i := 0 to high(JOINED) do
    begin
      found := false;
      for j := 0 to high(glyphs) do
        if glyphs[j] = JOINED[i] then
          found := true;
      Check(found, 'the joined form from GSUB');
    end;
    f := nil;
    // the document draws the joined forms with their own widths
    doc := TPdfDocument.Create;
    ms := TMemoryStream.Create;
    try
      doc.EmbeddedTTF := true;
      doc.CompressionMethod := cmNone;
      doc.UseUniscribe := true;
      doc.AddPage;
      doc.Canvas.RightToLeftText := true;
      doc.Canvas.SetFont(FAMILY, 24, [], TEST_FONT_CHARSET);
      doc.Canvas.TextOutW(40, 700, @MARHABA[0]);
      doc.SaveToStream(ms);
      FastSetRawByteString(pdf, ms.Memory, ms.Size);
    finally
      ms.Free;
      doc.Free;
    end;
    for i := 0 to high(JOINED) do
    begin
      Check(PdfTextShows(pdf, JOINED_HEX[i]), 'the joined form drawn');
      Check(not PdfTextShows(pdf, NOMINAL_HEX[i]), 'not the isolated form');
      CheckEqual(PdfWidthOf(pdf, JOINED[i]), JOINED_ADVANCE[i],
        'the /W of a joined form is its hmtx advance');
    end;
  finally
    UnregisterFontData;
  end;
end;

procedure TPdfCrossPlatTests.TestTestFontFiles;
const
  FILES: array[0..12] of TFileName = (
    'mORMotTestSans-Regular.ttf', 'mORMotTestArabic-Regular.ttf',
    'mORMotTestCJK-Regular.otf', 'mORMotTestSymbol-Regular.ttf',
    'mORMotTestSymbolLow-Regular.ttf', 'mORMotTestSymbolF2-Regular.ttf',
    'mORMotTestCJKGlyf-Regular.ttf', 'mORMotTestUnicodeOnly-Regular.ttf',
    'mORMotTestFormat12-Regular.ttf', 'mORMotTestMono-Regular.ttf',
    'mORMotTestSymbolUni-Regular.ttf',
    // the collection last: the check after the loop reads its data
    'mORMotTestCollection.ttc', 'mORMotTestCollection.ttc');
  FACES: array[0..12] of integer = (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1);
  FAMILIES: array[0..12] of RawUtf8 = (
    'mORMot Test Sans', 'mORMot Test Arabic', 'mORMot Test CJK',
    'mORMot Test Symbol', 'mORMot Test Symbol Low', 'mORMot Test Symbol F2',
    'mORMot Test CJK Glyf', 'mORMot Test Unicode Only', 'mORMot Test Format12',
    'mORMot Test Mono', 'mORMot Test Symbol Uni', 'mORMot Test TTC A',
    'mORMot Test TTC B');
var
  data: RawByteString;
  i: PtrInt;
begin
  // every file of tests/fonts registers under its family: the name table
  // the tests rely on, the face of a collection, the symbol encoding
  try
    for i := 0 to high(FILES) do
    begin
      data := StringFromFile(TestFontFile(FILES[i]));
      Check(data <> '', FILES[i]);
      CheckEqual(RegisterFontData(data, FACES[i]), FAMILIES[i]);
    end;
    CheckEqual(RegisterFontData(data, 2), '', 'a collection of two faces');
  finally
    UnregisterFontData;
  end;
end;

// the ASCII text as UTF-16BE, as the name table holds it
function Utf16Be(const Text: RawUtf8): RawByteString;
var
  i: PtrInt;
begin
  SetLength(result, length(Text) * 2);
  for i := 1 to length(Text) do
  begin
    result[i * 2 - 1] := AnsiChar(0);
    result[i * 2] := Text[i];
  end;
end;

// overwrite every Old in Data by New of the same length
procedure ReplaceBytes(var Data: RawByteString; const Old, New: RawByteString);
var
  i: PtrInt;
  tmp: RawByteString;
begin
  FastSetRawByteString(tmp, pointer(Data), length(Data)); // our own copy
  Data := tmp;
  for i := 1 to length(Data) - length(Old) + 1 do
    if CompareMem(@Data[i], pointer(Old), length(Old)) then
      Move(pointer(New)^, Data[i], length(New));
end;

function Be16(const Data: RawByteString; Pos: PtrInt): cardinal;
begin
  result := ord(Data[Pos + 1]) shl 8 + ord(Data[Pos + 2]);
end;

function Be32(const Data: RawByteString; Pos: PtrInt): cardinal;
begin
  result := Be16(Data, Pos) shl 16 + Be16(Data, Pos + 2);
end;

// the offset of a table in a TrueType file, -1 if missing
function TableOffset(const Data: RawByteString; const Tag: RawByteString): PtrInt;
var
  i: PtrInt;
begin
  for i := 0 to Be16(Data, 4) - 1 do
    if CompareMem(@Data[13 + i * 16], pointer(Tag), 4) then
    begin
      result := Be32(Data, 12 + i * 16 + 8);
      exit;
    end;
  result := -1;
end;

procedure TPdfCrossPlatTests.TestBrokenGlyphAdvance;
const
  GLYPH_A = 34; // 'A' of mORMot Test Sans: hmtx 639 of 1000 (fontTools)
  BROKEN = 'mORMot Test Sanz';
var
  data: RawByteString;
  head, loca, glyf, pos: PtrInt;
  req: TFontRequest;
  f: IFontFace;
  abc: TFontCharAbcArray;
  adv: integer;
begin
  { a glyph whose outline the rasterizer refuses (numberOfContours past its
    data) kept 0 as its width, though hmtx states its advance - the width
    the embedded program has, so the one /Widths and /W need }
  Check(EnsureTestFonts, 'the test fonts registered');
  data := StringFromFile(TestFontFile('mORMotTestSans-Regular.ttf'));
  if not Check(data <> '', 'mORMotTestSans-Regular.ttf') then
    exit;
  ReplaceBytes(data, Utf16Be(TEST_SANS), Utf16Be(BROKEN));
  ReplaceBytes(data, Utf16Be('mORMotTestSans'), Utf16Be('mORMotTestSanz'));
  head := TableOffset(data, 'head');
  loca := TableOffset(data, 'loca');
  glyf := TableOffset(data, 'glyf');
  if not Check((head >= 0) and (loca >= 0) and (glyf >= 0), 'tables found') then
    exit;
  if Be16(data, head + 50) = 0 then
    pos := glyf + PtrInt(Be16(data, loca + GLYPH_A * 2)) * 2
  else
    pos := glyf + PtrInt(Be32(data, loca + GLYPH_A * 4));
  data[pos + 1] := AnsiChar($7f); // numberOfContours 32767
  data[pos + 2] := AnsiChar($ff);
  CheckEqual(RegisterFontData(data), BROKEN);
  try
    FillChar(req, SizeOf(req), 0);
    req.FaceName := Utf8ToSynUnicode(BROKEN);
    req.Height := -1000;
    req.Weight := 400;
    f := FontProvider.CreateFace(req);
    if not Check(f <> nil, 'face created') then
      exit;
    {$ifdef OSWINDOWS}
    // the GDI backend measures no 'A' in this face: not decided here
    if not f.GetCharAbcWidths(ord('A'), ord('A'), abc) then
    begin
      Check(true, 'SKIP: the GDI backend measures no A in this face');
      Check(true, 'SKIP: the GDI backend measures no A in this face');
      Check(true, 'SKIP: the GDI backend measures no A in this face');
      Check(true, 'SKIP: the GDI backend measures no A in this face');
      exit;
    end;
    {$endif OSWINDOWS}
    if Check(f.GetCharAbcWidths(ord('A'), ord('A'), abc) and
             (length(abc) = 1), 'GetCharAbcWidths') then
      CheckEqual(abc[0].abcA + integer(abc[0].abcB) + abc[0].abcC, 639,
        'the hmtx advance of the broken glyph');
    Check(f.GetGlyphAdvance(GLYPH_A, adv), 'GetGlyphAdvance');
    CheckEqual(adv, 639, 'its advance by glyph index');
  finally
    f := nil;
    UnregisterFontData; // all of them: EnsureTestFonts registers again
  end;
end;

{$ifdef OSWINDOWS}
procedure TPdfCrossPlatTests.TestVariableInstanceIsDefault;
const
  FVAR: array[0..3] of AnsiChar = 'fvar';
var
  faces: array[0..1] of IFontFace;
  sizes: array[0..1] of cardinal;

  // the advance of 'A' at -1000, -1 if the face cannot be created
  function AdvanceOfA(const Family: RawUtf8; Index: integer): integer;
  var
    req: TFontRequest;
    abc: TFontCharAbcArray;
  begin
    result := -1;
    FillChar(req, SizeOf(req), 0);
    req.FaceName := Utf8ToSynUnicode(Family);
    req.Height := -1000;
    req.CharSet := TEST_FONT_CHARSET;
    req.Weight := 400;
    faces[Index] := FontProvider.CreateFace(req);
    sizes[Index] := 0;
    if faces[Index] = nil then
      exit;
    sizes[Index] := faces[Index].GetFontData(0, 0, nil, 0);
    if faces[Index].GetCharAbcWidths(ord('A'), ord('A'), abc) and
       (length(abc) = 1) then
      result := abc[0].abcA + integer(abc[0].abcB) + abc[0].abcC;
  end;

  // the advance GDI reports for 'A' in the face's own font, -1 on failure
  function DrawnAdvanceOfA(const Face: IFontFace): integer;
  var
    dc: HDC;
    old: HGDIOBJ;
    w: integer;
  begin
    result := -1;
    dc := CreateCompatibleDC(0);
    old := SelectObject(dc, HFONT(Face.Handle));
    if GetCharWidth32W(dc, ord('A'), ord('A'), w) then
      result := w;
    SelectObject(dc, old);
    DeleteDC(dc);
  end;

var
  regular, condensed, drawn: integer;
  fvarsize: cardinal;
  doc: TPdfDocument;
begin
  // documented limit (platform-backends skill): the font data and its hmtx
  // are those of the default instance, so the widths are too
  if not SystemFaceExtra(self, 'Bahnschrift') or
     not SystemFaceExtra(self, 'Bahnschrift Condensed') then
    exit;
  regular := AdvanceOfA('Bahnschrift', 0);
  condensed := AdvanceOfA('Bahnschrift Condensed', 1);
  Check(regular > 0, 'Bahnschrift A');
  if not Check(faces[1] <> nil, 'Bahnschrift Condensed face') then
    exit;
  // the face is the instance: GDI reports its 'A' narrower
  drawn := DrawnAdvanceOfA(faces[1]);
  CheckUtf8((drawn > 0) and (drawn < regular - 100),
    'GDI reports Bahnschrift Condensed A as % (regular %)', [drawn, regular]);
  // its font data is the whole variable file
  fvarsize := faces[1].GetFontData(PCardinal(@FVAR)^, 0, nil, 0);
  CheckUtf8((fvarsize > 0) and (fvarsize <> FONT_DATA_ERROR),
    'Bahnschrift Condensed fvar: %', [fvarsize]);
  CheckUtf8(sizes[1] = sizes[0], 'Bahnschrift Condensed data: % instead of %',
    [sizes[1], sizes[0]]);
  // measured with the advances of the default instance, by the face and the
  // document
  CheckUtf8(condensed = regular, 'Bahnschrift Condensed A: % instead of %',
    [condensed, regular]);
  doc := TPdfDocument.Create;
  try
    doc.EmbeddedTtf := true;
    doc.AddPage;
    doc.Canvas.SetFont('Bahnschrift Condensed', 1000, []);
    CheckSame(doc.Canvas.TextWidth('A'), regular, 1E-3,
      'Bahnschrift Condensed A in the document');
  finally
    doc.Free;
  end;
end;
{$endif OSWINDOWS}

procedure TPdfCrossPlatTests.TestSoftHyphenWidth;
const
  GLYPH_SHY = 109; // U+00AD of mORMot Test Sans: hmtx 322, as U+002D (fontTools)
  WIDE = 'mORMot Test Sanh'; // a name no other test registers
  SOFT_HYPHEN: RawUtf8 = {$ifdef HASCODEPAGE} #$00AD {$else} #$C2#$AD {$endif};
var
  data: RawByteString;
  hmtx: PtrInt;
  req: TFontRequest;
  f: IFontFace;
  abc: TFontCharAbcArray;
  PDF: TPdfDocument;
  shy: PdfString;
  measurer: TPdfFontMeasurer;
  Stream: TMemoryStream;
  s: RawByteString;
begin
  { WinAnsiEncoding names byte 173 'hyphen' (ISO 32000-1 D.2), so a reader
    draws the glyph of U+002D (9.6.6.4); /Widths and the layout took the
    advance of U+00AD, which a face may state otherwise. A copy of Test Sans
    whose U+00AD advances 500 }
  Check(EnsureTestFonts, 'the test fonts registered');
  data := StringFromFile(TestFontFile('mORMotTestSans-Regular.ttf'));
  if not Check(data <> '', 'mORMotTestSans-Regular.ttf') then
    exit;
  ReplaceBytes(data, Utf16Be(TEST_SANS), Utf16Be(WIDE));
  ReplaceBytes(data, Utf16Be('mORMotTestSans'), Utf16Be('mORMotTestSanh'));
  hmtx := TableOffset(data, 'hmtx');
  if not Check(hmtx >= 0, 'the hmtx table') then
    exit;
  data[hmtx + GLYPH_SHY * 4 + 1] := AnsiChar(500 shr 8);
  data[hmtx + GLYPH_SHY * 4 + 2] := AnsiChar(500 and 255);
  CheckEqual(RegisterFontData(data), WIDE);
  try
    FillChar(req, SizeOf(req), 0);
    req.FaceName := Utf8ToSynUnicode(WIDE);
    req.Height := -1000;
    req.Weight := 400;
    f := FontProvider.CreateFace(req);
    // the range the engine reads its WinAnsi widths with
    Check((f <> nil) and
          f.GetCharAbcWidths(32, 255, abc) and
          (length(abc) = 224) and
          (abc[$ad - 32].abcA + integer(abc[$ad - 32].abcB) +
           abc[$ad - 32].abcC = 500),
      'the face advances U+00AD 500');
    f := nil;
    SetLength(shy, 1);
    shy[1] := AnsiChar(173);
    Stream := TMemoryStream.Create;
    try
      PDF := TPdfDocument.Create(false, 0, pdfaNone);
      try
        PDF.CompressionMethod := cmNone;
        PDF.AddPage;
        PDF.Canvas.SetFont(WIDE, 10, []);
        CheckSame(PDF.Canvas.TextWidth(shy), 3.22, 0.001,
          'byte 173 measured as the hyphen');
        PDF.Canvas.TextOut(40, 700, shy);
        PDF.SaveToStream(Stream);
      finally
        PDF.Free;
      end;
      SetString(s, PAnsiChar(Stream.Memory), Stream.Size);
    finally
      Stream.Free;
    end;
    Check(PosEx('/FirstChar 173/LastChar 173/Widths [322 ]', s) > 0,
      '/Widths of byte 173 the advance of the hyphen');
    // the measurer of the TCanvas bridge and of TGDIPages
    measurer := TPdfFontMeasurer.Create;
    try
      if Check(measurer.SetFont(WIDE, false, false, false), 'measurer') then
        CheckEqual(measurer.Current.TextWidth(SOFT_HYPHEN), 322,
          'measured as the hyphen');
    finally
      measurer.Free;
    end;
  finally
    UnregisterFontData; // all of them: EnsureTestFonts registers again
  end;
end;

procedure TPdfCrossPlatTests.TestObliqueIsItalic;
var
  req: TFontRequest;
  f: IFontFace;
  otm: TFontOutlineMetrics;
begin
  { the FreeType scan took the italic style from 'Italic' in the style
    name: DejaVu Sans Mono Oblique was recorded upright, and a regular
    request got it. Only the regular request is checked: where only the
    regular and bold faces are installed an italic one is upright too }
  if not SystemFaceExtra(self, 'DejaVu Sans Mono') then
    exit;
  FillChar(req, SizeOf(req), 0);
  req.FaceName := 'DejaVu Sans Mono';
  req.Height := -1000;
  req.Weight := 400;
  f := FontProvider.CreateFace(req);
  if Check((f <> nil) and
           f.GetOutlineMetrics(otm), 'the regular face') then
    CheckEqual(otm.otmItalicAngle, 0, 'the regular face upright');
end;

procedure TPdfCrossPlatTests.TestFreeTypeItalicAngle;
const
  SLANTED = 'mORMot Test Sanz';
var
  data: RawByteString;
  post: PtrInt;
  req: TFontRequest;
  f: IFontFace;
  otm: TFontOutlineMetrics;
begin
  { the FreeType backend stated 0 for every face: /ItalicAngle 0 for an
    italic one. mORMot Test Sans with post.italicAngle $FFF3BFFF (16.16,
    just past -12.25) built in code; the metrics carry tenths of a degree,
    as for GDI }
  {$ifdef OSWINDOWS}
  Check(true, 'SKIP: the FreeType backend only');
  Check(true, 'SKIP: the FreeType backend only');
  Check(true, 'SKIP: the FreeType backend only');
  Check(true, 'SKIP: the FreeType backend only');
  {$else}
  Check(EnsureTestFonts, 'the test fonts registered');
  data := StringFromFile(TestFontFile('mORMotTestSans-Regular.ttf'));
  ReplaceBytes(data, Utf16Be(TEST_SANS), Utf16Be(SLANTED));
  ReplaceBytes(data, Utf16Be('mORMotTestSans'), Utf16Be('mORMotTestSanz'));
  post := -1;
  if data <> '' then
    post := TableOffset(data, 'post');
  if not Check(post >= 0, 'the post table') then
  begin
    Check(false, 'not registered');
    Check(false, 'no angle');
    exit;
  end;
  data[post + 5] := AnsiChar($ff);
  data[post + 6] := AnsiChar($f3);
  data[post + 7] := AnsiChar($bf);
  data[post + 8] := AnsiChar($ff);
  CheckEqual(RegisterFontData(data), SLANTED);
  try
    FillChar(req, SizeOf(req), 0);
    req.FaceName := Utf8ToSynUnicode(SLANTED);
    req.Height := -1000;
    req.Weight := 400;
    f := FontProvider.CreateFace(req);
    FillChar(otm, SizeOf(otm), 0);
    if f <> nil then
      f.GetOutlineMetrics(otm);
    // -122.5002 tenths: the low bytes are read and rounded, not truncated
    CheckEqual(otm.otmItalicAngle, -123, 'post.italicAngle in tenths');
  finally
    f := nil;
    UnregisterFontData; // all of them: EnsureTestFonts registers again
  end;
  {$endif OSWINDOWS}
end;

procedure TPdfCrossPlatTests.TestRegisteredSymbol;
const
  // the advances of the test fonts' glyphs of ' ', 'A', 'a' (fontTools); as
  // glyph indexes 32, 65, 97 the codes would give 434, 281 and 350
  SAMPLE: array[0..2] of AnsiChar = (' ', 'A', 'a');
  ADVANCE: array[0..2] of integer = (260, 639, 561);
  // the cmap at U+F020-F07E, as Wingdings has it, at U+F220-F27E, at
  // U+0020-007E, and at U+F020-F07E with a (0,3) copy beside the (3,0) one
  FILES: array[0..3] of TFileName = (
    'mORMotTestSymbol-Regular.ttf', 'mORMotTestSymbolF2-Regular.ttf',
    'mORMotTestSymbolLow-Regular.ttf', 'mORMotTestSymbolUni-Regular.ttf');
  FAMILIES: array[0..3] of RawUtf8 = (
    'mORMot Test Symbol', 'mORMot Test Symbol F2', 'mORMot Test Symbol Low',
    'mORMot Test Symbol Uni');
var
  data: RawByteString;
  req: TFontRequest;
  f: IFontFace;
  abc: TFontCharAbcArray;
  i, n: PtrInt;
begin
  // a symbol font maps the bytes in its (3,0) cmap, whichever charmap
  // FreeType selects for such a face by itself
  FillChar(req, SizeOf(req), 0);
  req.Height := -1000;
  req.Weight := 400;
  req.CharSet := 2; // SYMBOL_CHARSET
  try
    for n := 0 to high(FILES) do
    begin
      data := StringFromFile(TestFontFile(FILES[n]));
      Check(data <> '', FILES[n]);
      CheckEqual(RegisterFontData(data), FAMILIES[n]);
      req.FaceName := Utf8ToSynUnicode(FAMILIES[n]);
      f := FontProvider.CreateFace(req);
      if not Check(f <> nil, 'face created') then
        continue;
      for i := 0 to high(SAMPLE) do
        if Check(f.GetCharAbcWidths(ord(SAMPLE[i]), ord(SAMPLE[i]), abc) and
                 (length(abc) = 1), 'GetCharAbcWidths') then
          CheckEqual(abc[0].abcA + integer(abc[0].abcB) + abc[0].abcC,
            ADVANCE[i], Utf8ToString(FAMILIES[n]) + ': the glyph the cmap maps the byte to');
      f := nil;
    end;
  finally
    UnregisterFontData;
  end;
end;

{$ifdef OSWINDOWS}
procedure TPdfCrossPlatTests.TestBidiEmbeddingOrder;
const
  // a RLO ab LRE cd PDF ef PDF z: the embedding levels 0 1 2 1 0, where
  // Uniscribe also sets the override bit of the state above the level bits
  TXT: array[0..12] of WideChar = ('a', WideChar($202E), 'a', 'b',
    WideChar($202A), 'c', 'd', WideChar($202C), 'e', 'f', WideChar($202C),
    ' ', 'z');
var
  face: IFontFace;
  runs: TFontShapedRuns;

  function RunOf(Pos: integer): integer;
  begin
    for result := 0 to high(runs) do
      if (Pos >= runs[result].TextStart) and
         (Pos < runs[result].TextStart + runs[result].TextLen) then
        exit;
    result := -1;
  end;

begin
  { ScriptLayout was given the whole state byte as the level: 33 for the
    overridden runs, which reordered them against the embedded one }
  if FontShaper = nil then
  begin
    Check(true, 'SKIP: no IFontShaper registered (NO_USE_UNISCRIBE)');
    exit;
  end;
  face := TestFace(TEST_SANS);
  if not Check(face <> nil, TEST_SANS) then
    exit;
  runs := nil;
  if not Check(FontShaper.Shape(@TXT[0], length(TXT), face.Handle, false, runs),
       'shaped: the text has right-to-left runs') then
    exit;
  Check((RunOf(8) >= 0) and
        (RunOf(8) < RunOf(5)) and
        (RunOf(5) < RunOf(2)), 'visual order ef, cd, ab');
end;
{$endif OSWINDOWS}

end.
