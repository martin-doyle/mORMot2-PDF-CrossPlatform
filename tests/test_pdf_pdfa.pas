/// PDF/A-3 tests: associated files, XMP identification and extension
// schemas, the U level (roadmap R-17)
// - the output is uncompressed, so the objects stay searchable as text
unit test_pdf_pdfa;

interface

{$I mormot.defines.inc}

uses
  Classes,
  SysUtils,
  mormot.core.base,
  mormot.core.os,
  mormot.core.test,
  mormot.core.unicode,  // StringToUtf8
  mormot.pdf,
  test_pdf_crossplatform, // SystemFaceExtra
  test_pdf_subset;      // DrawUtf8Text

type
  /// PDF/A test cases
  TPdfATests = class(TSynTestCase)
  protected
    // one page with aText, as PDF/A at aLevel, optionally tagged, with an
    // attachment from aAttachment when it is not '' and aExtension as
    // PdfAMetadaExtension
    function BuildPdf(aLevel: TPdfALevel; aTagged: boolean;
      const aText: RawUtf8; const aAttachment: RawByteString = '';
      const aExtension: RawUtf8 = ''): RawByteString;
  published
    procedure TestPdfA3UIdentification;
    procedure TestPdfA3AssociatedFile;
    procedure TestAttachmentFromFile;
    /// the EmbeddedFiles name tree is sorted by its keys, whatever order the
    // files were attached in
    procedure TestAttachmentsSorted;
    /// streamed page by page: an attachment added after a page flush is in
    // the catalog's /AF array too
    procedure TestAttachmentAfterFlushInAF;
    /// with layers, the default optional-content configuration /D is
    // named (PDF/A-2 and A-3 6.9)
    procedure TestOptionalContentConfigName;
    /// DeviceCMYK is refused under PDF/A, whose output intent is RGB
    // (ISO 19005-1 6.2.3.3, -2/-3 6.2.4.3); an ordinary PDF keeps it
    procedure TestCmykUnderPdfARaises;
    procedure TestXmpExtensionSchemas;
    procedure TestFacturXMetadata;
    procedure TestPdfA3UToUnicodeForEveryFont;
    /// PDF/A and Tagged keep StandardFontsReplace off, in any order
    procedure TestPdfAEmbedsStandardFonts;
    /// a TAB, CR or LF in a text is written as the space it is measured as,
    // not as a code the font has no glyph and no Unicode value for
    procedure TestControlCharactersAsSpace;
    {$ifndef NO_USE_PDFSECURITY}
    procedure TestPdfAWithEncryptionRaises;
    {$endif NO_USE_PDFSECURITY}
  end;

implementation

function TPdfATests.BuildPdf(aLevel: TPdfALevel; aTagged: boolean;
  const aText: RawUtf8; const aAttachment: RawByteString;
  const aExtension: RawUtf8): RawByteString;
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  sans, serif, mono: string;
begin
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, 0, aLevel);
    try
      PDF.CompressionMethod := cmNone;
      PDF.Tagged := aTagged;
      PDF.EmbeddedTTF := true;
      PDF.DefaultLanguage := 'en';
      PDF.Info.Title := 'PDF/A test';
      GetPdfFonts(true, sans, serif, mono);
      PDF.AddPage;
      if aTagged then
        PDF.Canvas.BeginStructContent(psrP);
      PDF.Canvas.SetFont(StringToUtf8(sans), 12, [], PDF_DEFAULT_CHARSET);
      DrawUtf8Text(PDF, 15, 800, aText);
      PDF.Canvas.SetFont(StringToUtf8(serif), 12, [], PDF_DEFAULT_CHARSET);
      DrawUtf8Text(PDF, 15, 770, aText);
      if aTagged then
        PDF.Canvas.EndStructContent;
      if aAttachment <> '' then
        PDF.CreateFileAttachmentFrom(aAttachment, 'factur-x.xml', 'data',
          'text/xml', NowUtc, NowUtc, nil, afrData);
      PDF.PdfAMetadaExtension := aExtension;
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

procedure TPdfATests.TestPdfA3UIdentification;
var
  s: RawByteString;
  p: integer;
begin
  s := BuildPdf(pdfa3U, false, 'Hello');
  // the byte order mark as UTF-8 bytes: Unicode Delphi encoded them twice (R-25)
  p := Pos(RawByteString('<?xpacket begin="'), s) + 17;
  Check((p > 17) and (ord(s[p]) = $EF) and (ord(s[p + 1]) = $BB) and
    (ord(s[p + 2]) = $BF) and (s[p + 3] = '"'), 'XMP packet begins with EF BB BF');
  Check(copy(s, 1, 8) = '%PDF-1.7', 'PDF/A-3 is based on PDF 1.7');
  Check(Pos(RawByteString('<pdfaid:part>3</pdfaid:part>' +
    '<pdfaid:conformance>U</pdfaid:conformance>'), s) > 0,
    'XMP identifies PDF/A-3U');
  Check(Pos(RawByteString('/OutputIntents'), s) > 0, 'sRGB output intent');
  { an untagged document claims no structure: the /MarkInfo and the empty
    StructTreeRoot PDF/A used to add were removed with the R-17 fix }
  CheckEqual(CountOccurrences('/MarkInfo', s), 0, 'no MarkInfo without Tagged');
  CheckEqual(CountOccurrences('/StructTreeRoot', s), 0, 'no StructTreeRoot without Tagged');
end;

procedure TPdfATests.TestPdfA3AssociatedFile;
const
  XML = '<?xml version="1.0"?><invoice/>';
var
  s: RawByteString;
begin
  s := BuildPdf(pdfa3U, false, 'Hello', XML);
  // '/AF' also starts '/AFRelationship': the difference is the catalog entry
  CheckEqual(CountOccurrences('/AF', s) - CountOccurrences('/AFRelationship', s), 1,
    'catalog carries one /AF array (ISO 19005-3 6.8)');
  Check(Pos(RawByteString('/AFRelationship/Data'), s) > 0,
    'the relationship given is written');
  Check(Pos(RawByteString('/EmbeddedFiles'), s) > 0, 'EmbeddedFiles name tree');
  Check(Pos(RawByteString('/Subtype/text#2Fxml'), s) > 0,
    'MIME type as a name, with the slash escaped');
  Check(Pos(RawByteString('/Params<</Size ' + IntToStr(length(XML))), s) > 0,
    'Params/Size is the length of the file');
  Check(Pos(RawByteString(XML), s) > 0, 'the file itself is embedded');
end;

procedure TPdfATests.TestAttachmentsSorted;
const
  // U+00DC 'bersicht.xml' and U+00C4 'rzte.xml': the bytes DC and C4 of
  // their literals sort after 'f', C4 first
  UEBERSICHT: RawUtf8 = {$ifdef HASCODEPAGE} #$00DC'bersicht.xml' {$else}
    #$C3#$9C'bersicht.xml' {$endif};
  AERZTE: RawUtf8 = {$ifdef HASCODEPAGE} #$00C4'rzte.xml' {$else}
    #$C3#$84'rzte.xml' {$endif};
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  s: RawByteString;
  i, a, b, c, d, e: integer;
begin
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, 0, pdfa3B);
    try
      PDF.CompressionMethod := cmNone;
      PDF.Info.Title := 'PDF/A test';
      PDF.AddPage;
      PDF.CreateFileAttachmentFrom('<e/>', Utf8ToString(UEBERSICHT), 'summary',
        'text/xml', 0, 0, nil, afrSupplement);
      PDF.CreateFileAttachmentFrom('<d/>', Utf8ToString(AERZTE), 'letter',
        'text/xml', 0, 0, nil, afrSupplement);
      PDF.CreateFileAttachmentFrom('<b/>', 'factur-x.xml', 'invoice',
        'text/xml', 0, 0, nil, afrData);
      PDF.CreateFileAttachmentFrom('<c/>', 'Zeitnachweis.xml', 'times',
        'text/xml', 0, 0, nil, afrSupplement);
      PDF.CreateFileAttachmentFrom('<a/>', 'Anlage.xml', 'annex',
        'text/xml', 0, 0, nil, afrSupplement);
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
  // ISO 32000-1 7.9.6: the keys of /Names in lexical order of their bytes
  i := PosEx('/EmbeddedFiles', s);
  a := PosEx('(Anlage.xml)', s, i);
  b := PosEx('(Zeitnachweis.xml)', s, i);
  c := PosEx('(factur-x.xml)', s, i);
  d := PosEx('rzte.xml)', s, i);
  e := PosEx('bersicht.xml)', s, i);
  Check((i > 0) and (a > i) and (b > a) and (c > b) and (d > c) and (e > d),
    'sorted by key bytes');
end;

procedure TPdfATests.TestAttachmentAfterFlushInAF;
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  s, num: RawByteString;
  i, n, e: integer;
begin
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, 0, pdfa3B);
    try
      PDF.CompressionMethod := cmNone;
      PDF.Info.Title := 'PDF/A test';
      PDF.SaveToStreamDirectBegin(Stream);
      PDF.AddPage;
      PDF.CreateFileAttachmentFrom('<a/>', 'a.xml', 'first', 'text/xml',
        0, 0, nil, afrData);
      PDF.SaveToStreamDirectPageFlush;
      PDF.AddPage;
      PDF.CreateFileAttachmentFrom('<b/>', 'b.xml', 'second', 'text/xml',
        0, 0, nil, afrSupplement);
      PDF.SaveToStreamDirectEnd;
    finally
      PDF.Free;
    end;
    SetLength(s, Stream.Size);
    Stream.Position := 0;
    Stream.Read(pointer(s)^, Stream.Size);
  finally
    Stream.Free;
  end;
  // the catalog's '/AF n 0 R', then the references of that array
  num := '';
  i := PosEx('/AF ', s);
  if i > 0 then
  begin
    n := i + 4;
    while s[n] in ['0'..'9'] do
      inc(n);
    num := copy(s, i + 4, n - i - 4);
  end;
  i := 0;
  if num <> '' then
    i := PosEx(#10 + num + ' 0 obj', s);
  e := PosEx(']', s, i + 1);
  Check((i > 0) and (e > i), 'the /AF array');
  CheckEqual(CountOccurrences(' R', copy(s, i, e - i)), 2,
    'both files associated');
end;

procedure TPdfATests.TestAttachmentFromFile;
const
  XML = '<?xml version="1.0"?><from-file/>';
var
  fn: TFileName;
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  s: RawByteString;
begin
  { the file overload read the content through a stream and took /Size from
    the empty buffer, so it always wrote 0; it also had no relationship }
  fn := TemporaryFileName;
  FileFromString(XML, fn);
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, 0, pdfa3U);
    try
      PDF.CompressionMethod := cmNone;
      PDF.AddPage;
      Check(PDF.CreateFileAttachment(fn, 'from a file', 'text/xml',
        afrSource) <> nil, 'attached');
      PDF.SaveToStream(Stream);
    finally
      PDF.Free;
    end;
    SetLength(s, Stream.Size);
    Stream.Position := 0;
    Stream.Read(pointer(s)^, Stream.Size);
  finally
    Stream.Free;
    DeleteFile(fn);
  end;
  Check(Pos(RawByteString('/Params<</Size ' + IntToStr(length(XML))), s) > 0,
    'Params/Size counts the bytes read from the file');
  Check(Pos(RawByteString('/AFRelationship/Source'), s) > 0,
    'the file overload takes a relationship');
end;

procedure TPdfATests.TestOptionalContentConfigName;
var
  level: TPdfALevel;
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  s: RawByteString;
  i, b, e: integer;
begin
  for level := pdfa2B to pdfa3B do
    if level in [pdfa2B, pdfa3B] then
    begin
      Stream := TMemoryStream.Create;
      try
        PDF := TPdfDocument.Create(false, 0, level);
        try
          PDF.CompressionMethod := cmNone;
          PDF.UseOptionalContent := true;
          PDF.Info.Title := 'PDF/A test';
          PDF.AddPage;
          PDF.CreateOptionalContentGroup(nil, 'Layer', true);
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
      // the /D dictionary of /OCProperties: from its '<<' to its '>>'
      i := PosEx('/BaseState', s);
      b := i;
      while (b > 1) and not ((s[b] = '<') and (s[b - 1] = '<')) do
        dec(b);
      e := PosEx('>>', s, i + 1);
      Check((i > 0) and (b > 1) and (e > i), 'the /D dictionary');
      Check(PosEx('/Name', copy(s, b, e - b)) > 0,
        'the default configuration is named (PDF/A-2 and A-3 6.9)');
    end;
end;

procedure TPdfATests.TestCmykUnderPdfARaises;
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  s: RawByteString;
  stroke: boolean;
  raised: boolean;
begin
  for stroke := false to true do
  begin
    PDF := TPdfDocument.Create(false, 0, pdfa3B);
    try
      PDF.AddPage;
      raised := false;
      try
        if stroke then
          PDF.Canvas.SetCMYKStrokeColor(25, 0, 76, 0)
        else
          PDF.Canvas.SetCMYKFillColor(25, 0, 76, 0);
      except
        on EPdfInvalidOperation do
          raised := true;
      end;
      Check(raised, 'DeviceCMYK refused under PDF/A');
    finally
      PDF.Free;
    end;
  end;
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, 0, pdfaNone);
    try
      PDF.CompressionMethod := cmNone;
      PDF.AddPage;
      PDF.Canvas.SetCMYKFillColor(25, 0, 76, 0); // no raise outside PDF/A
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
  Check(PosEx(' k'#10, s) > 0, 'DeviceCMYK kept in an ordinary PDF');
end;

procedure TPdfATests.TestXmpExtensionSchemas;
var
  s: RawByteString;
begin
  { pdfuaid is no schema PDF/A predefines (ISO 19005-3 6.6.2.3.1), so tagged
    PDF/A has to describe it - veraPDF failed every tagged PDF/A without it }
  s := BuildPdf(pdfa3U, true, 'Hello');
  CheckEqual(CountOccurrences('<pdfaExtension:schemas>', s), 1, 'one list of schemas');
  CheckEqual(CountOccurrences('<pdfaSchema:prefix>pdfuaid</pdfaSchema:prefix>', s), 1,
    'pdfuaid is described');
  // a caller's list is extended rather than doubled: two pdfaExtension:schemas
  // on the same resource would not be valid XMP
  s := BuildPdf(pdfa3U, true, 'Hello', '', PdfMetadataFacturX('EN 16931'));
  CheckEqual(CountOccurrences('<pdfaExtension:schemas>', s), 1,
    'still one list, with the fx: schema of the caller');
  CheckEqual(CountOccurrences('<pdfaSchema:prefix>pdfuaid</pdfaSchema:prefix>', s), 1,
    'pdfuaid added to it');
  CheckEqual(CountOccurrences('<pdfaSchema:prefix>fx</pdfaSchema:prefix>', s), 1,
    'fx kept in it');
  // without Tagged there is no pdfuaid property, so nothing to describe
  s := BuildPdf(pdfa3U, false, 'Hello');
  CheckEqual(CountOccurrences('pdfuaid', s), 0, 'untagged: no pdfuaid at all');
end;

procedure TPdfATests.TestFacturXMetadata;
var
  x: RawUtf8;
begin
  x := PdfMetadataFacturX('EN 16931');
  Check(PosEx('<fx:ConformanceLevel>EN 16931</fx:ConformanceLevel>', x) > 0,
    'profile');
  Check(PosEx('<fx:DocumentFileName>factur-x.xml</fx:DocumentFileName>', x) > 0,
    'default file name');
  Check(PosEx('<fx:Version>1.0</fx:Version>', x) > 0, 'default version');
  Check(PosEx('<fx:DocumentType>INVOICE</fx:DocumentType>', x) > 0,
    'default document type');
  CheckEqual(CountOccurrences('<pdfaProperty:name>', x), 4,
    'all four properties described');
  x := PdfMetadataFacturX('A&B', 'x<y>.xml');
  Check(PosEx('<fx:ConformanceLevel>A&amp;B</fx:ConformanceLevel>', x) > 0,
    'values are XML-escaped');
  Check(PosEx('<fx:DocumentFileName>x&lt;y&gt;.xml</fx:DocumentFileName>', x) > 0,
    'file name too');
end;

procedure TPdfATests.TestPdfA3UToUnicodeForEveryFont;
var
  s: RawByteString;
  fonts: integer;
begin
  { U means every text maps to Unicode: each font dictionary needs its
    /ToUnicode - two faces here, a sans and a serif, both WinAnsi
    - a CJK face beside them is the known open case: its unused WinAnsi peer
    has no used characters and so no /ToUnicode (see ROADMAP) }
  s := BuildPdf(pdfa3U, true, 'Hello ' + {$ifdef HASCODEPAGE}
    #$00C4#$00D6#$00DC' '#$20AC' '#$2014 {$else}
    #$C3#$84#$C3#$96#$C3#$9C' '#$E2#$82#$AC' '#$E2#$80#$94 {$endif});
  fonts := CountOccurrences('/Subtype/TrueType', s) + CountOccurrences('/Subtype/Type0', s);
  Check(fonts >= 2, 'both faces are in the file');
  CheckEqual(CountOccurrences('/ToUnicode', s), fonts, 'one ToUnicode per font');
end;

procedure TPdfATests.TestPdfAEmbedsStandardFonts;
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  s: RawByteString;
begin
  // PDF/A forbids the unembedded base-14 faces (ISO 19005-3 6.2.11.4.1),
  // PDF/UA too (ISO 14289-1 7.21.4.1): the flag stays off with either
  PDF := TPdfDocument.Create(false, 0, pdfa3B);
  try
    PDF.StandardFontsReplace := true;
    Check(not PDF.StandardFontsReplace, 'set under PDF/A');
  finally
    PDF.Free;
  end;
  PDF := TPdfDocument.Create(false, 0, pdfaNone);
  try
    PDF.StandardFontsReplace := true;
    Check(PDF.StandardFontsReplace, 'allowed without PDF/A');
    PDF.PdfA := pdfa3B;
    Check(not PDF.StandardFontsReplace, 'cleared by a later PDF/A level');
  finally
    PDF.Free;
  end;
  PDF := TPdfDocument.Create(false, 0, pdfaNone);
  try
    PDF.Tagged := true;
    PDF.StandardFontsReplace := true;
    Check(not PDF.StandardFontsReplace, 'set after Tagged');
  finally
    PDF.Free;
  end;
  // the written file: Arial embedded, no Helvetica Type1 - where installed
  if not SystemFaceExtra(self, 'Arial') then
  begin
    Check(true, 'SKIP: Arial is not installed');
    Check(true);
    exit;
  end;
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, 0, pdfa3B);
    try
      PDF.CompressionMethod := cmNone;
      PDF.StandardFontsReplace := true;
      PDF.AddPage;
      PDF.Canvas.SetFont('Arial', 12, [], PDF_DEFAULT_CHARSET);
      PDF.Canvas.TextOut(15, 800, 'Hello');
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
  CheckEqual(CountOccurrences('/Subtype/Type1', s), 0, 'no base-14 face');
  Check(CountOccurrences('/FontFile2', s) > 0, 'Arial embedded');
end;

procedure TPdfATests.TestControlCharactersAsSpace;
var
  PDF: TPdfDocument;
  Stream: TMemoryStream;
  sans, serif, mono: string;
  s: RawByteString;
  spaced, controls: single;
  w, ws: SynUnicode;
begin
  Stream := TMemoryStream.Create;
  try
    PDF := TPdfDocument.Create(false, 0, pdfa3U);
    try
      PDF.CompressionMethod := cmNone;
      PDF.EmbeddedTTF := true;
      PDF.Info.Title := 'PDF/A test';
      GetPdfFonts(true, sans, serif, mono);
      PDF.AddPage;
      PDF.Canvas.SetFont(StringToUtf8(sans), 12, [], PDF_DEFAULT_CHARSET);
      DrawUtf8Text(PDF, 15, 800, 'Line1'#13#10'Line2'#9'X');
      PDF.Canvas.TextOut(15, 770, 'A'#13#10'B'#9'C');
      spaced := PDF.Canvas.TextWidth('A  B C');
      controls := PDF.Canvas.TextWidth('A'#13#10'B'#9'C');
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
  Check(PosEx('(Line1  Line2 X)', s) > 0, 'TextOutW: the controls as spaces');
  Check(PosEx('(A  B C)', s) > 0, 'TextOut: the controls as spaces');
  Check(PosEx('Line1'#13, s) = 0, 'no CR written');
  Check(PosEx('Line2'#9, s) = 0, 'no TAB written');
  CheckSame(controls, spaced, 1E-6, 'measured as spaces');
  // a standard 14 font measures them as its space too
  PDF := TPdfDocument.Create;
  try
    PDF.StandardFontsReplace := true;
    PDF.AddPage;
    PDF.Canvas.SetFont('Helvetica', 12, []);
    CheckSame(PDF.Canvas.TextWidth('A'#13#10'B'#9'C'),
      PDF.Canvas.TextWidth('A  B C'), 1E-6, 'Helvetica: measured as spaces');
    w := Utf8ToSynUnicode('A'#13#10'B'#9'C');
    ws := Utf8ToSynUnicode('A  B C');
    CheckSame(PDF.Canvas.UnicodeTextWidth(pointer(w)),
      PDF.Canvas.UnicodeTextWidth(pointer(ws)), 1E-6,
      'Helvetica: measured as spaces from UTF-16');
    // and given the word spacing of the spaces they are drawn as
    PDF.Canvas.SetWordSpace(2);
    CheckSame(PDF.Canvas.TextWidth('A'#13#10'B'#9'C'),
      PDF.Canvas.TextWidth('A  B C'), 1E-6, 'with Tw');
    CheckEqual(PDF.Canvas.Page.MeasureText('A'#9'B',
      PDF.Canvas.TextWidth('A B') - 1), 2, 'MeasureText: with Tw, B does not fit');
  finally
    PDF.Free;
  end;
end;

{$ifndef NO_USE_PDFSECURITY}
procedure TPdfATests.TestPdfAWithEncryptionRaises;
var
  raised: boolean;
begin
  // ISO 19005 forbids encryption at every level
  raised := false;
  try
    TPdfDocument.Create(false, 0, pdfa3U,
      TPdfEncryption.New(elRC4_128, '', 'owner', PDF_PERMISSION_ALL)).Free;
  except
    on EPdfInvalidOperation do
      raised := true;
  end;
  Check(raised, 'PDF/A with encryption raises EPdfInvalidOperation');
end;
{$endif NO_USE_PDFSECURITY}

end.
