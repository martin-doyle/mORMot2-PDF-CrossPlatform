/// golden files of the image and metafile paths of the engine
// - raw pixels and JPEG through TPdfImagePixels, on every compiler
// - TBitmap in every pixel format, reuse, color key, both JPEG ways and
// TPdfDocumentGdi/RenderMetaFile, as they are before they leave the engine
// for an adapter: the baseline recorded on the commit before the move proves
// the move changed nothing
// - assertions do not depend on the platform; the metafile cases are Windows
// only and count as skips elsewhere
unit test_pdf_images;

interface

{$I mormot.defines.inc}
{$I test_defines.inc}

uses
  {$ifdef PDF_HASVCLCANVAS}
  {$ifdef OSWINDOWS}
  Windows,
  {$endif OSWINDOWS}
  Types,                // Point, Rect of the canvas, not the engine's
  Graphics,             // TBitmap, TPixelFormat
  {$ifdef FPC}
  intfgraphics,         // TLazIntfImage: what the LCL says the pixels are
  {$endif FPC}
  {$ifdef OSWINDOWS}
  {$ifdef FPC}
  mormot.ui.core,       // TMetaFile, TMetaFileCanvas for FPC
  {$endif FPC}
  mormot.ui.gdiplus,    // TJpegImage, as the engine uses it on Windows
  mormot.lib.uniscribe, // GdiScreenLogPixels
  {$endif OSWINDOWS}
  {$endif PDF_HASVCLCANVAS}
  Classes,
  SysUtils,
  mormot.core.base,
  mormot.core.os,
  mormot.core.test,
  mormot.core.text,
  mormot.core.unicode,
  mormot.lib.core,      // FontProvider
  mormot.pdf,
  test_pdf_cff,         // the synthetic CFF face
  {$ifdef PDF_HASVCLCANVAS}
  mormot.pdf.canvas,
  {$endif PDF_HASVCLCANVAS}
  pdf_inspect,
  test_pdf_crossplatform, // the test fonts
  test_pdf_golden;

type
  /// raw pixels and JPEG data through TPdfImagePixels and TPdfImage
  TPdfImageRawTests = class(TPdfGoldenTestCase)
  published
    procedure PixelFormats;
    procedure PixelReuse;
    {$ifndef NO_USE_PDFSECURITY}
    /// the palette of an /Indexed image is encrypted with the document
    procedure PaletteEncrypted;
    {$endif NO_USE_PDFSECURITY}
    procedure PixelChecks;
    procedure JpegData;
    procedure FormFonts;
    procedure FormWithCanvasImage;
  end;

{$ifdef PDF_HASVCLCANVAS}

  /// images and metafiles through the engine, recorded as golden files
  TPdfImageGoldenTests = class(TPdfGoldenTestCase)
  protected
    function SaveDoc(Doc: TPdfDocument): RawByteString;
  published
    procedure BitmapFormats;
    procedure BitmapReuse;
    procedure BitmapKeys;
    procedure BitmapJpeg;
    /// a bitmap with a colour key stays lossless under ForceJPEGCompression
    procedure BitmapJpegKey;
    procedure BitmapBridge;
    /// a graphic that raises in Draw or StretchDraw leaves no bitmap behind
    procedure BitmapBridgeRaising;
    /// a CMYK JPEG, which /DCTDecode here does not take, is drawn decoded
    procedure BitmapBridgeCmykJpeg;
    /// a pf8bit bitmap given a palette of 16 entries in code (the VCL keeps it)
    procedure BitmapShortPalette;
    procedure MetaFileCanvas;
    procedure MetaFileRender;
    procedure MetaFileForm;
    procedure MetaFileFormState;
    procedure MetaFileWorldTransform;
    /// EMR_ALPHABLEND draws its bitmap opaque: no colour key
    procedure MetaFileAlphaBlend;
    /// the polylines of EMR_POLYPOLYLINE/16 stay open
    procedure MetaFilePolyPolyline;
    /// EMR_RESTOREDC restores the state it names, however deep
    procedure MetaFileRestoreDC;
    /// EMR_RESTOREDC restores the clip of EMR_EXTSELECTCLIPRGN and of
    // EMR_SETMETARGN, q and Q balanced
    procedure MetaFileClipRestoreDC;
    /// the pen after the Q of a clipped text with an underline is set again
    procedure MetaFileUnderlineClipped;
    /// lines of a null pen outside a path paint nothing and leave no path
    // open, a line of a pen leaves no pending stroke
    procedure MetaFileNullPenLines;
    /// a line after a record that ended its path with n is drawn: the n
    // left the renderer as if inside a path
    procedure MetaFileLineAfterEndedPath;
    /// a line right after EndPath starts with its own m: the m of the path
    // went with the path, not to the page
    procedure MetaFileLineAfterPathBracket;
    /// Polyline, Polygon, PolyBezier, PolyPolyline, PolyPolygon and SetPixelV
    // keep the current position: a LineTo after them starts at the MoveTo
    procedure MetaFileCurrentPositionAfterPoly;
    /// PolyDraw from the current position starts with an m outside a path,
    // also before a leading PT_BEZIERTO, in the 16-bit and the 32-bit record;
    // PT_CLOSEFIGURE closes the figure with h
    procedure MetaFilePolyDraw;
    /// after SetPixelV, a line of a pen of width 0 is stroked one pixel wide,
    // not 0 w
    procedure MetaFileSetPixelWidth0Pen;
    /// a metafile rendered with a negative scale writes a positive line width
    procedure MetaFileNegativeScalePen;
    /// ExtTextOut with ETO_PDY: its dx holds x,y pairs, the x advances alone
    // place the glyphs and give the text's width
    procedure MetaFileTextPdy;
    /// ExtTextOut with ETO_OPAQUE fills its rectangle in the background
    // colour, also with no characters; only ETO_CLIPPED clips the text to it
    procedure MetaFileOpaqueBackground;
    /// StretchDIBits with PATCOPY, which needs no source, fills the
    // destination with the brush instead of drawing an image
    procedure MetaFileStretchDIBitsPatCopy;
    /// the pixels of a StretchDIBits and a BitBlt record reach the image of
    // the PDF: a golden file alone accepts a black image it was recorded with
    procedure MetaFileBitmapPixels;
    /// raster operations that read the destination, masked images and icons
    // among them, and a part of a bitmap give the pixels GDI draws on white
    procedure MetaFileBitmapRasterOps;
    /// MaskBlt, by which the VCL draws a transparent bitmap: over a coloured
    // page the image gives the pixels GDI draws
    procedure MetaFileMaskBlt;
    /// poly records whose point counts do not fit their size are skipped,
    // never read past the record
    procedure MetaFileMalformedPolyCounts;
    /// a bitmap record whose header or bits lie outside the record draws
    // no image, and raises nothing
    procedure MetaFileBitmapOutsideRecord;
    /// a region record whose rectangles do not fit it is skipped
    procedure MetaFileMalformedRegion;
    /// a text record whose characters lie outside it draws no text
    procedure MetaFileMalformedText;
    /// the private comments of a metafile from elsewhere: no file read, no
    // group of another document followed
    procedure MetaFileForeignComments;
    /// a mono or DIB pattern brush fills nothing: the brush selected before
    // it never fills its shape
    procedure MetaFilePatternBrush;
    /// ExcludeClipRect, ExtSelectClipRgn with RGN_AND and OffsetClipRgn
    // change the clip as GDI does
    procedure MetaFileClipRecords;
    /// ScaleWindowExtEx and ScaleViewportExtEx draw as the extents they make
    procedure MetaFileScaleExtents;
    /// SetDIBitsToDevice draws its bitmap as StretchDIBits at the same size
    procedure MetaFileSetDIBitsToDevice;
    /// the line join of a pen: ExtCreatePen's join, round for CreatePen
    procedure MetaFilePenJoin;
    /// SetPixelV (Canvas.Pixels[]) draws in its own colour and one pixel wide
    // whatever was written before it
    procedure MetaFileSetPixel;
    /// text in a path is painted by the painting record, in the brush or the
    // pen of it, or dropped with the path
    procedure MetaFileTextInPath;
    procedure MetaFileMarkedContentInPath;
    procedure MetaFileTransformAfterPath;
    /// a scaled rotation is drawn, without ArcSin/ArcCos of a value past 1
    procedure MetaFileScaledRotation;
    /// EMR_EXTTEXTOUTA reads bytes in the code page of the font
    procedure MetaFileAnsiText;
    /// EMR_EXTTEXTOUTA after a stock font reads bytes in the system code page
    procedure MetaFileAnsiStockFont;
    procedure MetaFileStockFontMetrics;
    /// the OPAQUE background of unclipped text sits where its alignment puts
    // the text, not at the reference point
    procedure MetaFileBackgroundAligned;
    /// a stock font reads its bytes in the code page of its own charset
    procedure MetaFileStockCodePages;
    /// EMR_STRETCHDIBITS under a flipped transform flips a copy of its header
    procedure MetaFileDIBitsKept;
    /// a printer resolution of 0 is asked again, not divided by
    procedure MetaFilePrinterRes;
    /// the boxes as GDI records them: one device pixel inside for the shapes,
    // exclusive for the fills, the corners of EMR_ROUNDRECT mapped
    procedure MetaFileBoxes;
    procedure MetaFileClipBoxes;
    /// an 'n' only ends a path object: none after q, Q, a painting or a
    // color, where no path is open - only after a path left unpainted
    procedure MetaFileNoStrayN;
    /// MM_ISOTROPIC maps as GDI plays it on square pixels: the recorded
    // extents, the larger ratio shrunk to the smaller, each sign kept - in
    // square device pixels, as the renderer draws them, whatever the header
    procedure MetaFileIsotropic;
    /// two fonts that differ in lfCharSet alone are two fonts
    procedure MetaFileFontCharset;
    procedure MetaFileWorldBoxes;
    procedure MetaFileBitmapBounds;
    /// a bitmap after an empty clip region is clipped by a valid empty path
    procedure MetaFileEmptyClip;
    procedure MetaFileWorldRotation;
    procedure MetaFileWorldReflection;
    /// brushes and extended pens read in the layout of the EMF records
    procedure MetaFileRecordLayout;
  end;

{$endif PDF_HASVCLCANVAS}


implementation

{$ifdef FPC}
  // ScanLine[] is the pixel access of TBitmap on the VCL and the LCL alike
  {$WARN 5044 off : Symbol "$1" is not portable }
{$endif FPC}

type
  // reads the text states GSave keeps
  TPdfCanvasPeek = class(TPdfCanvas);

  {$ifdef PDF_HASVCLCANVAS}
  // a PNG that fails to draw, as a damaged one may - drawn on a bitmap first,
  // where a JPEG goes as it is
  TRaisingPng = class({$ifdef OSWINDOWS}TPngImage{$else}TPortableNetworkGraphic{$endif})
  protected
    procedure Draw(ACanvas: TCanvas; const Rect: Types.TRect); override;
  end;
  {$endif PDF_HASVCLCANVAS}

function Box(L, B, W, H: single): TPdfBox;
begin
  result.Left := L;
  result.Top := B;
  result.Width := W;
  result.Height := H;
end;


function SaveToString(Doc: TPdfDocument): RawByteString;
var
  ms: TMemoryStream;
begin
  ms := TMemoryStream.Create;
  try
    Doc.SaveToStream(ms, GOLDEN_DATE);
    FastSetRawByteString(result, ms.Memory, ms.Size);
  finally
    ms.Free;
  end;
end;

// the data of the uncompressed image named Name in a normalized PDF
function ImageData(const Txt, Name: RawUtf8): RawUtf8;
var
  i, j: PtrInt;
begin
  result := '';
  i := PosEx('/Name/' + Name + '/', Txt);
  if i = 0 then
    i := PosEx('/Name/' + Name + '>>', Txt);
  if i = 0 then
    exit;
  i := PosEx('stream'#10, Txt, i);
  j := PosEx(#10'endstream', Txt, i);
  if (i > 0) and
     (j > i) then
    result := copy(Txt, i + 7, j - i - 7);
end;

const
  RAW_W = 4;
  RAW_H = 3;

// RAW_W x RAW_H pixels of Format, top row first, rows of Pad extra bytes;
// Data points at the buffer, which holds them all
function RawPixels(Format: TPdfImagePixelFormat; var Buf: RawByteString;
  Pad: integer = 0; BottomUp: boolean = false): TPdfImagePixels;
const
  BYTES: array[TPdfImagePixelFormat] of integer = (3, 3, 4, 1);
var
  x, y, row, n: integer;
  r, g, b: byte;
  p: PAnsiChar;
begin
  FillCharFast(result, SizeOf(result), 0);
  result.Width := RAW_W;
  result.Height := RAW_H;
  result.Format := Format;
  n := BYTES[Format];
  row := RAW_W * n + Pad;
  SetLength(Buf, row * RAW_H);
  FillCharFast(pointer(Buf)^, length(Buf), $AA); // the padding
  for y := 0 to RAW_H - 1 do
  begin
    p := pointer(Buf);
    if BottomUp then
      inc(p, (RAW_H - 1 - y) * row)
    else
      inc(p, y * row);
    for x := 0 to RAW_W - 1 do
    begin
      r := 10 + x * 60;
      g := 20 + y * 70;
      b := 200 - x * 30 - y * 10;
      case Format of
        ipfRgb24:
          begin
            p[0] := AnsiChar(r);
            p[1] := AnsiChar(g);
            p[2] := AnsiChar(b);
          end;
        ipfBgr24, ipfBgrx32:
          begin
            p[0] := AnsiChar(b);
            p[1] := AnsiChar(g);
            p[2] := AnsiChar(r);
            if Format = ipfBgrx32 then
              p[3] := #$EE; // skipped, not alpha
          end;
        ipfIndexed8:
          p[0] := AnsiChar(x + y * RAW_W);
      end;
      inc(p, n);
    end;
  end;
  result.Size := length(Buf);
  if BottomUp then
  begin
    result.Data := PAnsiChar(pointer(Buf)) + (RAW_H - 1) * row;
    result.Stride := -row;
  end
  else
  begin
    result.Data := pointer(Buf);
    result.Stride := row;
  end;
  if Format = ipfIndexed8 then
  begin
    SetLength(result.Palette, 768);
    for x := 0 to 767 do
      result.Palette[x + 1] := AnsiChar((x * 7) and 255);
  end;
end;


{ TPdfImageRawTests }

procedure TPdfImageRawTests.PixelFormats;
var
  doc: TPdfDocument;
  buf: array[0..5] of RawByteString;
  px: TPdfImagePixels;
  names: array[0..5] of PdfString;
  b: TPdfBox;
  i: integer;
  pdf: RawByteString;
  txt, err, rgb: RawUtf8;
begin
  doc := TPdfDocument.Create;
  try
    doc.Info.CreationDate := GOLDEN_DATE;
    doc.CompressionMethod := cmNone;
    doc.StandardFontsReplace := true;
    doc.AddPage;
    for i := 0 to 5 do
    begin
      case i of
        0: px := RawPixels(ipfRgb24, buf[i]);
        1: px := RawPixels(ipfBgr24, buf[i], 2); // padded rows
        2: px := RawPixels(ipfBgrx32, buf[i]);
        3: px := RawPixels(ipfIndexed8, buf[i], 1);
        4: px := RawPixels(ipfBgr24, buf[i], 2, true); // bottom-up, as 1
      else
        begin
          px := RawPixels(ipfRgb24, buf[i]);
          px.HasColorKey := true;
          px.ColorKey := $C8140A; // R 10, G 20, B 200
          inc(PByte(px.Data)^); // other pixels, not the same image
        end;
      end;
      b := Box(40 + i * 60, 700, RAW_W * 10, RAW_H * 10);
      names[i] := doc.CreateOrGetImage(px, @b);
    end;
    pdf := SaveToString(doc);
  finally
    doc.Free;
  end;
  txt := NormalizePdf(pdf, err);
  CheckEqual(err, '');
  // the bottom-up rows are the rows of the padded BGR image: reused
  CheckEqual(names[4], names[1], 'the same rows in another layout: one image');
  CheckEqual(CountOccurrences('/Subtype/Image', txt), 5, 'five images');
  rgb := ImageData(txt, names[0]);
  CheckEqual(length(rgb), RAW_W * RAW_H * 3, 'RGB rows');
  CheckEqual(ImageData(txt, names[1]), rgb, 'BGR padded = RGB');
  CheckEqual(ImageData(txt, names[2]), rgb, 'BGRx = RGB, x skipped');
  CheckEqual(length(ImageData(txt, names[3])), RAW_W * RAW_H, 'one index per pixel');
  CheckEqual(CountOccurrences('<00070E 151C23 ', txt), 1, 'the palette');
  CheckEqual(CountOccurrences('/Mask[10 10 20 20 200 200]', txt), 1, 'the color key');
  CheckGolden('images_raw', pdf);
end;

{$ifndef NO_USE_PDFSECURITY}
procedure TPdfImageRawTests.PaletteEncrypted;
var
  doc: TPdfDocument;
  buf, pdf, lut: RawByteString;
  px: TPdfImagePixels;
  b: TPdfBox;
  p, i: integer;
  ok: boolean;
begin
  doc := TPdfDocument.Create(false, 0, pdfaNone,
    TPdfEncryption.New(elRC4_128, '', 'owner', PDF_PERMISSION_ALL));
  try
    doc.CompressionMethod := cmNone;
    doc.StandardFontsReplace := true;
    doc.AddPage;
    px := RawPixels(ipfIndexed8, buf);
    b := Box(40, 700, RAW_W * 10, RAW_H * 10);
    doc.CreateOrGetImage(px, @b);
    pdf := SaveToString(doc);
  finally
    doc.Free;
  end;
  Check(PosEx('00070E 151C23', pdf) = 0, 'no plain palette');
  p := PosEx('/Indexed/DeviceRGB 255 <', pdf);
  if CheckFailed(p > 0, 'the color space') then
    exit;
  inc(p, length('/Indexed/DeviceRGB 255 <'));
  i := PosEx('>', pdf, p);
  lut := HexToBin(copy(pdf, p, i - p)); // empty if it holds no plain hex
  p := i;
  CheckEqual(length(lut), 768, 'the 768 bytes, encrypted as one string');
  // RC4 starts its key stream anew for the pixel stream of the same object:
  // its pixels 0..11 give the stream that decrypts the first palette bytes
  p := PosEx('stream', pdf, p);
  if CheckFailed(p > 0, 'the pixel stream') then
    exit;
  inc(p, length('stream'));
  if pdf[p] = #13 then
    inc(p);
  inc(p); // the line feed
  ok := length(lut) = 768;
  if ok then
    for i := 0 to RAW_W * RAW_H - 1 do
      if ord(lut[i + 1]) xor ord(pdf[p + i]) xor i <> (i * 7) and 255 then
        ok := false;
  Check(ok, 'the palette decrypts with the key of its image');
  // AES: the IV and the padded 768 bytes, 800 in all
  doc := TPdfDocument.Create(false, 0, pdfaNone,
    TPdfEncryption.New(elAES_128, '', 'owner', PDF_PERMISSION_ALL));
  try
    doc.CompressionMethod := cmNone;
    doc.StandardFontsReplace := true;
    doc.AddPage;
    px := RawPixels(ipfIndexed8, buf);
    doc.CreateOrGetImage(px, @b);
    pdf := SaveToString(doc);
  finally
    doc.Free;
  end;
  Check(PosEx('00070E 151C23', pdf) = 0, 'no plain palette with AES');
  p := PosEx('/Indexed/DeviceRGB 255 <', pdf);
  if CheckFailed(p > 0, 'the AES color space') then
    exit;
  inc(p, length('/Indexed/DeviceRGB 255 <'));
  i := PosEx('>', pdf, p);
  CheckEqual(length(HexToBin(copy(pdf, p, i - p))), 800, 'IV and padded palette');
end;
{$endif NO_USE_PDFSECURITY}

procedure TPdfImageRawTests.PixelReuse;
var
  doc: TPdfDocument;
  buf, buf2: RawByteString;
  px, px2: TPdfImagePixels;
  n1, n2, n3, n4, n5, n6: PdfString;
  pdf: RawByteString;
  txt, err: RawUtf8;
begin
  doc := TPdfDocument.Create;
  try
    doc.AddPage;
    px := RawPixels(ipfIndexed8, buf);
    px2 := RawPixels(ipfIndexed8, buf2);
    n1 := doc.CreateOrGetImage(px);
    n2 := doc.CreateOrGetImage(px2);
    px2.Palette[1] := #1;
    n3 := doc.CreateOrGetImage(px2);
    // the same bytes as another format, or with a color key: other images
    px := RawPixels(ipfRgb24, buf);
    n5 := doc.CreateOrGetImage(px);
    px.Format := ipfBgr24;
    n6 := doc.CreateOrGetImage(px);
    Check(n6 <> n5, 'the same bytes as BGR: another image');
    px.Format := ipfRgb24;
    px.HasColorKey := true;
    n6 := doc.CreateOrGetImage(px);
    Check(n6 <> n5, 'the same bytes with a color key: another image');
    // a color key for 32-bit rows, which the TBitmap adapter never sets
    px := RawPixels(ipfBgrx32, buf);
    px.HasColorKey := true;
    px.ColorKey := $C8140A; // R 10, G 20, B 200
    Check(doc.CreateOrGetImage(px) <> '', 'BGRx with a color key');
    doc.ForceNoBitmapReuse := true;
    n4 := doc.CreateOrGetImage(px);
    pdf := SaveToString(doc);
  finally
    doc.Free;
  end;
  txt := NormalizePdf(pdf, err);
  CheckEqual(err, '');
  CheckEqual(CountOccurrences('/Mask[10 10 20 20 200 200]', txt), 2, 'the key of BGRx, R G B');
  Check(n1 <> '', 'named');
  CheckEqual(n2, n1, 'the same pixels in another buffer: one image');
  Check(n3 <> n1, 'another palette: another image');
  Check(n4 <> n1, 'ForceNoBitmapReuse: always a new image');
end;

procedure TPdfImageRawTests.PixelChecks;
var
  doc: TPdfDocument;
  buf: RawByteString;
  px: TPdfImagePixels;
  i: integer;
  raised: boolean;
begin
  doc := TPdfDocument.Create;
  try
    doc.AddPage;
    for i := 0 to 10 do
    begin
      if i in [4, 5, 6] then
        px := RawPixels(ipfIndexed8, buf)
      else
        px := RawPixels(ipfRgb24, buf);
      case i of
        0: px.Width := 0;
        1: px.Stride := RAW_W * 3 - 1;
        2: dec(px.Size);
        3: px.Data := nil;
        4: px.Palette := '';
        5: SetLength(px.Palette, 767);
        6: px.HasColorKey := true;
        7: px.Palette := buf; // no palette with RGB
        8: px.Stride := High(PtrInt) div 2; // (Height - 1) * Stride overflows
        10: px.Height := 0;
      else
        px.Stride := Low(PtrInt);
      end;
      raised := false;
      try
        doc.CreateOrGetImage(px);
      except
        on EPdfInvalidValue do
          raised := true;
      end;
      Check(raised, FormatString('case % raises', [i]));
    end;
  finally
    doc.Free;
  end;
end;

procedure TPdfImageRawTests.JpegData;
var
  doc: TPdfDocument;
  img: TPdfImage;
  name1, name2: PdfString;
  b: TPdfBox;
  pdf: RawByteString;
  txt, err: RawUtf8;
  jpg: RawByteString;
  raised: boolean;
begin
  // not decoded by the engine: written as it is - SOI, text, EOI
  jpg := 'xxxxengine-opaquexx';
  jpg[1] := AnsiChar($FF);
  jpg[2] := AnsiChar($D8);
  jpg[3] := AnsiChar($FF);
  jpg[4] := AnsiChar($E0);
  jpg[18] := AnsiChar($FF);
  jpg[19] := AnsiChar($D9);
  doc := TPdfDocument.Create;
  try
    doc.Info.CreationDate := GOLDEN_DATE;
    doc.StandardFontsReplace := true;
    doc.AddPage;
    // in the xref from its constructor, or added by RegisterImage
    img := TPdfImage.CreateJpeg(doc, pointer(jpg), length(jpg), 8, 6, false);
    name1 := doc.RegisterImage(img);
    img := TPdfImage.CreateJpeg(doc, pointer(jpg), length(jpg), 8, 6, true);
    name2 := doc.RegisterImage(img);
    CheckEqual(doc.RegisterImage(img), name2, 'registered twice: its name');
    b := Box(40, 700, 80, 60);
    doc.DrawImage(name1, @b);
    b := Box(140, 700, 80, 60);
    doc.DrawImage(name2, @b);
    pdf := SaveToString(doc);
  finally
    doc.Free;
  end;
  txt := NormalizePdf(pdf, err);
  CheckEqual(err, '');
  Check(name1 <> name2, 'two names');
  raised := false;
  try
    TPdfImage.CreateJpeg(nil, nil, 0, 8, 6, false); // raises before the xref
  except
    on EPdfInvalidValue do
      raised := true;
  end;
  Check(raised, 'no JPEG data raises');
  CheckEqual(CountOccurrences('/ColorSpace/DeviceRGB', txt), 2, 'RGB');
  CheckEqual(CountOccurrences(jpg, txt), 2, 'the data as it is');
  CheckGolden('images_jpegdata', pdf);
end;

type
  // a form XObject that lists one font, as TPdfForm does once rendered
  TFontListForm = class(TPdfFormXObject)
  public
    constructor Create(aDoc: TPdfDocument; aFont: TPdfFont);
  end;

constructor TFontListForm.Create(aDoc: TPdfDocument; aFont: TPdfFont);
var
  res: TPdfDictionary;
begin
  inherited Create(aDoc, true);
  res := TPdfDictionary.Create(nil);
  fFontList := TPdfDictionary.Create(nil);
  fFontList.AddItem(aFont.ShortCut, aFont.Data);
  res.AddItem('Font', fFontList);
  fAttributes.AddItem('Type', 'XObject');
  fAttributes.AddItem('Subtype', 'Form');
  fAttributes.AddItem('BBox', TPdfArray.Create(nil, [0, 0, 100, 100]));
  fAttributes.AddItem('Resources', res);
end;

// a page that draws a TPdfFormXObject lists the fonts of the form
procedure TPdfImageRawTests.FormFonts;
var
  doc: TPdfDocument;
  font: TPdfFont;
  key: PdfString;
  pdf: RawByteString;
  txt, err: RawUtf8;
begin
  doc := TPdfDocument.Create;
  try
    doc.Info.CreationDate := GOLDEN_DATE;
    doc.CompressionMethod := cmNone;
    doc.StandardFontsReplace := true;
    doc.AddPage;
    font := doc.Canvas.SetFont('Courier', 10, []);
    doc.AddXObject('FontForm', TFontListForm.Create(doc, font));
    doc.AddPage; // no font yet
    doc.Canvas.DrawXObject(40, 600, 100, 100, 'FontForm');
    key := font.ShortCut;
    pdf := SaveToString(doc);
  finally
    doc.Free; // the page and the form each own their reference to the font
  end;
  txt := NormalizePdf(pdf, err);
  CheckEqual(err, '');
  // the first page, the form, and the second page once it drew the form
  CheckEqual(CountOccurrences('/Font<</' + key + ' ', txt), 3, 'listed by both pages');
end;

// TPdfFormWithCanvas: an image and a transparency drawn on its canvas need the
// XObject and ExtGState resources of the form
procedure TPdfImageRawTests.FormWithCanvasImage;
var
  doc: TPdfDocument;
  form: TPdfFormWithCanvas;
  buf: RawByteString;
  img: PdfString;
  pdf: RawByteString;
  txt, err: RawUtf8;
begin
  doc := TPdfDocument.Create;
  try
    doc.Info.CreationDate := GOLDEN_DATE;
    doc.CompressionMethod := cmNone;
    doc.AddPage;
    img := doc.CreateOrGetImage(RawPixels(ipfRgb24, buf));
    form := TPdfFormWithCanvas.Create(doc, 200, 100);
    form.Canvas.SetFillAlpha(0.5);
    form.Canvas.DrawXObject(10, 10, 40, 30, img);
    form.CloseCanvas;
    doc.AddXObject('FormC', form);
    doc.Canvas.DrawXObject(40, 600, 1, 1, 'FormC');
    pdf := SaveToString(doc);
  finally
    doc.Free;
  end;
  txt := NormalizePdf(pdf, err);
  CheckEqual(err, '');
  Check(PosEx('/' + img + ' Do', txt) > 0, 'the image drawn in the form');
  CheckEqual(CountOccurrences('<</' + img + ' ', txt), 1, 'listed by the form');
  CheckEqual(CountOccurrences('/Fca50<<', txt), 1, 'the alpha of the form');
end;

{$ifdef PDF_HASVCLCANVAS}

const
  // every row a multiple of four bytes, even at one bit per pixel: the reuse
  // hash reads padded rows, a shorter LCL row would be read past its end
  IMG_W = 32;
  IMG_H = 4;

// the pixel bytes of each row, from Seed - set after the palette, which the
// VCL may apply by remapping the pixels already there
procedure FillBitmap(B: TBitmap; Seed: byte);
var
  x, y, n: integer;
  {$ifndef FPC}
  W: integer;
  {$endif FPC}
  p: PByteArray;
begin
  {$ifdef FPC}
  // the row as the widgetset holds it: pf24bit is 32-bit on GTK2 and Cocoa
  n := B.RawImage.Description.BytesPerLine;
  B.BeginUpdate(true);
  {$else}
  W := B.Width;
  case B.PixelFormat of
    pf1bit:
      n := W shr 3;
    pf4bit:
      n := W shr 1;
    pf8bit:
      n := W;
    pf24bit:
      n := W * 3;
  else
    n := W * 4;
  end;
  {$endif FPC}
  for y := 0 to B.Height - 1 do
  begin
    p := B.ScanLine[y];
    for x := 0 to n - 1 do
      p[x] := byte(Seed + x * 37 + y * 101);
  end;
  {$ifdef FPC}
  B.EndUpdate;
  {$endif FPC}
end;

function NewBitmap(Format: TPixelFormat; Seed: byte; W: integer = IMG_W): TBitmap;
begin
  result := TBitmap.Create;
  result.PixelFormat := Format;
  result.Width := W;
  result.Height := IMG_H;
  FillBitmap(result, Seed);
end;

{ TPdfImageGoldenTests }

function TPdfImageGoldenTests.SaveDoc(Doc: TPdfDocument): RawByteString;
var
  ms: TMemoryStream;
begin
  ms := TMemoryStream.Create;
  try
    Doc.SaveToStream(ms, GOLDEN_DATE);
    FastSetRawByteString(result, ms.Memory, ms.Size);
  finally
    ms.Free;
  end;
end;

// the rows of B as the image stream must hold them: R, G, B of each pixel -
// on the LCL as its own reader TLazIntfImage sees them, whatever the layout
// (GTK2 and Cocoa hold 32 bits per pixel, Cocoa A,R,G,B), on the VCL read
// from ScanLine[], Bytes bytes per pixel, B, G, R first
function ScanRgb(B: TBitmap; Bytes: integer): RawByteString;
var
  x, y: integer;
  {$ifdef FPC}
  img: TLazIntfImage;
  {$else}
  p: PByteArray;
  {$endif FPC}
  d: PAnsiChar;
begin
  {$ifdef FPC}
  SetLength(result, B.Width * B.Height * 3);
  d := pointer(result);
  img := TLazIntfImage.Create(B.RawImage, {DataOwner=}false);
  try
    for y := 0 to B.Height - 1 do
      for x := 0 to B.Width - 1 do
      begin
        d[0] := AnsiChar(img.Colors[x, y].red shr 8);
        d[1] := AnsiChar(img.Colors[x, y].green shr 8);
        d[2] := AnsiChar(img.Colors[x, y].blue shr 8);
        inc(d, 3);
      end;
  finally
    img.Free;
  end;
  exit;
  {$endif FPC}
  {$ifndef FPC}
  SetLength(result, B.Width * B.Height * 3);
  d := pointer(result);
  for y := 0 to B.Height - 1 do
  begin
    p := B.ScanLine[y];
    for x := 0 to B.Width - 1 do
    begin
      d[0] := AnsiChar(p[x * Bytes + 2]);
      d[1] := AnsiChar(p[x * Bytes + 1]);
      d[2] := AnsiChar(p[x * Bytes]);
      inc(d, 3);
    end;
  end;
  {$endif FPC}
end;

// true when S is not empty and holds the two byte values A and B only
function OnlyBytes(const S: RawByteString; A, B: byte): boolean;
var
  i: PtrInt;
begin
  result := S <> '';
  for i := 1 to length(S) do
    if not (ord(S[i]) in [A, B]) then
      result := false;
end;

function ScanIndexes(B: TBitmap): RawByteString;
var
  y: integer;
begin
  SetLength(result, B.Width * B.Height);
  for y := 0 to B.Height - 1 do
    MoveFast(B.ScanLine[y]^, PByteArray(result)[y * B.Width], B.Width);
end;

procedure TPdfImageGoldenTests.BitmapFormats;
var
  doc: TPdfDocument;
  bmp: array[0..5] of TBitmap;
  names: array[0..6] of PdfString;
  b, c: TPdfBox;
  pdf: RawByteString;
  txt, err: RawUtf8;
  i, raised: integer;
  rgb24, rgb32, idx8, empty: RawByteString;
  none: PdfString;
  e: TBitmap;
begin
  raised := 0;
  FillCharFast(bmp, SizeOf(bmp), 0);
  FillCharFast(names, SizeOf(names), 0);
  doc := TPdfDocument.Create;
  try
    doc.Info.CreationDate := GOLDEN_DATE;
    doc.StandardFontsReplace := true;
    doc.AddPage;
    bmp[0] := NewBitmap(pf24bit, 1);
    bmp[1] := NewBitmap(pf32bit, 2);
    bmp[2] := NewBitmap(pf8bit, 3);
    bmp[3] := NewBitmap(pf4bit, 4);
    bmp[4] := NewBitmap(pf1bit, 5);
    // a fixed transparent color: /Mask with the color as its range
    bmp[5] := NewBitmap(pf24bit, 6);
    bmp[5].TransparentColor := $0000FF;
    bmp[5].TransparentMode := tmFixed;
    for i := 0 to 5 do
    begin
      b := Box(40, 700 - i * 60, IMG_W * 4, IMG_H * 8);
      try
        names[i] := CreateOrGetBitmapImage(doc, bmp[i], @b);
      except
        on EPdfInvalidValue do
          inc(raised);
      end;
    end;
    // the same pixels again, drawn clipped: one image, two draws
    b := Box(300, 700, IMG_W * 4, IMG_H * 8);
    c := Box(310, 700, IMG_W * 2, IMG_H * 8);
    names[6] := CreateOrGetBitmapImage(doc, bmp[0], @b, @c);
    // an empty bitmap gives no image
    e := TBitmap.Create;
    try
      none := CreateOrGetBitmapImage(doc, e, @b);
    finally
      e.Free;
    end;
    // what the streams must hold: the ScanLine[] rows, top first, B G R
    // swapped - the bytes the golden file holds as well, checked without it
    rgb24 := ScanRgb(bmp[0], 3);
    rgb32 := ScanRgb(bmp[1], 4);
    idx8 := ScanIndexes(bmp[2]);
    pdf := SaveDoc(doc);
  finally
    doc.Free;
    for i := 0 to 5 do
      bmp[i].Free;
  end;
  empty := '';
  CheckEqual(none, empty, 'an empty bitmap: no image');
  Check(names[6] = names[0], 'same bitmap, same image');
  Check((names[0] <> names[1]) and (names[1] <> names[5]), 'one image per bitmap');
  txt := NormalizePdf(pdf, err);
  CheckEqual(err, '');
  // the LCL: gray bitmaps, indexed with a gray ramp; the VCL: their palette
  CheckEqual(raised, 0, 'every format embedded');
  CheckEqual(CountOccurrences('/Subtype/Image', txt), 6, 'six images');
  CheckEqual(CountOccurrences('/Indexed', txt), 3, 'the 1, 4 and 8 bit formats indexed');
  CheckEqual(CountOccurrences('/Mask', txt), 1, 'the color key');
  Check(ImageData(txt, names[0]) = rgb24, 'pf24bit: the rows, RGB');
  Check(ImageData(txt, names[1]) = rgb32, 'pf32bit: the rows, RGB, x skipped');
  Check(ImageData(txt, names[2]) = idx8, 'pf8bit: the index bytes');
  {$ifdef FPC}
  CheckEqual(CountOccurrences('<000000 010101 020202 ', txt), 3, 'a gray ramp each');
  Check(OnlyBytes(ImageData(txt, names[4]), 0, 255), 'pf1bit: black or white');
  {$else}
  Check(true, 'SKIP: the VCL writes the palette of the bitmap');
  Check(true, 'SKIP: the VCL indexes pf1bit by its palette');
  {$endif FPC}
  CheckGolden('images_bitmap', pdf);
end;

{$ifndef FPC}
// a 256 entry palette: a gray ramp, or the same ramp reversed
function NewPalette(Reversed: boolean): HPALETTE;
var
  pal: TMaxLogPalette;
  i: integer;
  v: byte;
begin
  pal.palVersion := $300;
  pal.palNumEntries := 256;
  for i := 0 to 255 do
  begin
    v := i;
    if Reversed then
      v := 255 - i;
    pal.palPalEntry[i].peRed := v;
    pal.palPalEntry[i].peGreen := v;
    pal.palPalEntry[i].peBlue := v;
    pal.palPalEntry[i].peFlags := 0;
  end;
  result := CreatePalette(PLogPalette(@pal)^);
end;
{$endif FPC}

// what the reuse hash covers: the palette, and the padding of each row - the
// VCL only, as the LCL has no palette for an indexed bitmap and its rows of a
// width not a multiple of four need not be padded
procedure TPdfImageGoldenTests.BitmapReuse;
var
  {$ifndef FPC}
  doc: TPdfDocument;
  bmp: array[0..4] of TBitmap;
  names: array[0..4] of PdfString;
  {$endif FPC}
  i: integer;
begin
  {$ifdef FPC}
  for i := 1 to 5 do
    Check(true, 'SKIP: the LCL gives indexed bitmaps no palette');
  {$else}
  FillCharFast(bmp, SizeOf(bmp), 0);
  doc := TPdfDocument.Create;
  try
    doc.AddPage;
    // the same indices: with the same palette, then with the reversed one
    for i := 0 to 2 do
    begin
      bmp[i] := NewBitmap(pf8bit, 0);
      bmp[i].Palette := NewPalette(i = 2);
      FillBitmap(bmp[i], 11);
    end;
    Check(CompareMem(bmp[0].ScanLine[1], bmp[2].ScanLine[1], IMG_W),
      'the same indices under both palettes');
    // a width of 30 pixels: 90 bytes of a row, then 2 of padding
    bmp[3] := NewBitmap(pf24bit, 12, 30);
    bmp[4] := NewBitmap(pf24bit, 12, 30);
    PByteArray(bmp[4].ScanLine[0])[90] := $55;
    for i := 0 to 4 do
      names[i] := CreateOrGetBitmapImage(doc, bmp[i]);
  finally
    doc.Free;
    for i := 0 to 4 do
      bmp[i].Free;
  end;
  Check(names[1] = names[0], 'same indices, same palette: one image');
  Check(names[2] <> names[0], 'another palette: another image');
  Check(names[3] <> '', 'padded rows');
  Check(names[4] <> names[3], 'the padding is hashed');
  {$endif FPC}
end;

// BitmapHash reads each row as long as the framework holds it: a DIB row on the
// VCL, BytesPerLine on the LCL - a pf1bit row of 10 pixels is 2 bytes there,
// where the DIB formula reads 4, past the end of the last row
function RowHash(B: TBitmap): THash128Rec;
var
  y, row: integer;
begin
  FillZero(result.b);
  {$ifdef FPC}
  row := B.RawImage.Description.BytesPerLine;
  {$else}
  case B.PixelFormat of
    pf1bit:
      row := ((B.Width + 31) and not 31) shr 3;
  else
    row := ((B.Width * 8 + 31) and not 31) shr 3;
  end;
  {$endif FPC}
  for y := 0 to B.Height - 1 do
    result.c[y and 3] := crc32c(result.c[y and 3], B.ScanLine[y], row);
end;

{$ifndef FPC}
// 17 x 2 pixels of pf15bit, black - or with the last pixel of each row red
function NewBitmap15(RedLast: boolean): TBitmap;
var
  y: integer;
  p: PWordArray;
begin
  result := TBitmap.Create;
  result.PixelFormat := pf15bit;
  result.Width := 17;
  result.Height := 2;
  for y := 0 to 1 do
  begin
    p := result.ScanLine[y];
    FillChar(p^, 17 * 2, 0);
    if RedLast then
      p^[16] := $7C00;
  end;
end;
{$endif FPC}

// the reuse key: the same pixels with a color key are another image, unless
// the key writes no /Mask; a width whose rows the LCL does not pad to four
// bytes is hashed as the LCL holds it
procedure TPdfImageGoldenTests.BitmapKeys;
var
  doc: TPdfDocument;
  b1, b2, b3, b4: TBitmap;
  n1, n2, n3, n4, n5, n6, n7: PdfString;
  pf: TPixelFormat;
  h1, h2: THash128Rec;
begin
  b1 := NewBitmap(pf24bit, 21);
  b2 := NewBitmap(pf24bit, 21);
  b3 := NewBitmap(pf24bit, 22, 10);
  b4 := NewBitmap(pf32bit, 23);
  doc := TPdfDocument.Create;
  try
    doc.AddPage;
    n1 := CreateOrGetBitmapImage(doc, b1);
    b2.TransparentColor := $0000FF;
    b2.TransparentMode := tmFixed;
    n2 := CreateOrGetBitmapImage(doc, b2);
    n3 := CreateOrGetBitmapImage(doc, b3);
    n4 := CreateOrGetBitmapImage(doc, b3);
    b3.Free;
    b3 := NewBitmap(pf24bit, 22, 10);
    n5 := CreateOrGetBitmapImage(doc, b3);
    // pf32bit writes no /Mask: its color key is no reason for another image
    n6 := CreateOrGetBitmapImage(doc, b4);
    b4.TransparentColor := $0000FF;
    b4.TransparentMode := tmFixed;
    n7 := CreateOrGetBitmapImage(doc, b4);
  finally
    doc.Free;
    b1.Free;
    b2.Free;
    b3.Free;
    b4.Free;
  end;
  Check(n2 <> n1, 'the same pixels with a color key: another image');
  CheckEqual(n4, n3, 'a width of 10 pixels: the same bitmap, one image');
  CheckEqual(n5, n3, 'the same pixels in another bitmap: one image');
  CheckEqual(n7, n6, 'pf32bit: the color key changes nothing');
  {$ifndef FPC}
  // pf15bit holds 16 bits per pixel: a difference in the last pixel of a
  // row is another image (on Delphi 7 pf15bit reads back as pfCustom)
  b1 := NewBitmap15(false);
  b2 := NewBitmap15(true);
  doc := TPdfDocument.Create;
  try
    doc.AddPage;
    n1 := CreateOrGetBitmapImage(doc, b1);
    n2 := CreateOrGetBitmapImage(doc, b2);
  finally
    doc.Free;
    b1.Free;
    b2.Free;
  end;
  Check(n2 <> n1, 'pf15bit: the last pixel of a row is hashed');
  {$endif FPC}
  // four rows of 10 pixels, 1 and 8 bits: the row length of the framework -
  // lanes 1 to 3 hold rows only (lane 0 the palette of the VCL first)
  for pf := pf1bit to pf8bit do
    if pf <> pf4bit then
    begin
      b1 := TBitmap.Create;
      try
        b1.PixelFormat := pf;
        b1.Width := 10;
        b1.Height := 4;
        h1 := BitmapHash(b1);
        h2 := RowHash(b1);
        Check((h1.c1 = h2.c1) and (h1.c2 = h2.c2) and (h1.c3 = h2.c3),
          'the rows of the framework, no more');
      finally
        b1.Free;
      end;
    end;
end;

// a "W 0 0 H X Y cm" operator in Text, the numbers compared as numbers: their
// digits differ between the 32-bit and the 64-bit compilers
function HasMatrix(const Text: RawUtf8; W, H, X, Y: double): boolean;
var
  p, e, b, i: PtrInt;
  v: array[0..5] of double;
  line: RawUtf8;
  P2: PUtf8Char;
begin
  result := true;
  p := PosEx(' cm', Text);
  while p > 0 do
  begin
    b := p;
    while (b > 1) and not (Text[b - 1] in [#10, #13]) do
      dec(b);
    line := copy(Text, b, p - b);
    P2 := pointer(line);
    for i := 0 to 5 do
      v[i] := GetExtended(pointer(GetNextItem(P2, ' ')));
    if (Abs(v[0] - W) < 0.01) and (v[1] = 0) and (v[2] = 0) and
       (Abs(v[3] - H) < 0.01) and (Abs(v[4] - X) < 0.01) and
       (Abs(v[5] - Y) < 0.01) then
      exit;
    e := p + 3;
    p := PosEx(' cm', Text, e);
  end;
  result := false;
end;

// TPdfVclCanvas.Draw and StretchDraw: placement, reuse, a graphic that is no
// TBitmap, and the graphics that draw nothing
procedure TPdfImageGoldenTests.BitmapBridge;
var
  doc: TPdfDocumentVcl;
  c: TPdfVclCanvas;
  bmp, empty: TBitmap;
  jpg: TJpegImage;
  r: TRect; // as the bridge declares it: mormot.pdf's on FPC
  ms: TMemoryStream;
  pdf: RawByteString;
  txt, err: RawUtf8;
begin
  bmp := NewBitmap(pf24bit, 9);
  empty := TBitmap.Create;
  ms := TMemoryStream.Create;
  jpg := TJpegImage.Create;
  doc := TPdfDocumentVcl.Create;
  try
    // decoded from its bytes: other pixels than the bitmap's
    jpg.Assign(bmp);
    jpg.SaveToStream(ms);
    jpg.Free;
    jpg := TJpegImage.Create;
    ms.Position := 0;
    jpg.LoadFromStream(ms);
    doc.Info.CreationDate := GOLDEN_DATE;
    doc.StandardFontsReplace := true;
    doc.ScreenLogPixels := 96; // 3/4 pt per pixel
    doc.AddPage;
    c := doc.VclCanvas;
    c.Draw(40, 40, bmp);
    c.Draw(200, 40, bmp); // the same bitmap: one image drawn twice
    r.Left := 40;
    r.Top := 120;
    r.Right := 40 + IMG_W * 4;
    r.Bottom := 120 + IMG_H * 8;
    c.StretchDraw(r, bmp);
    c.Draw(40, 200, nil);
    c.Draw(40, 200, empty);
    c.StretchDraw(r, nil);
    c.StretchDraw(r, empty);
    c.Draw(40, 260, jpg); // its own bytes
    c.Draw(200, 260, jpg); // the same JPEG: one image drawn twice
    pdf := SaveDoc(doc);
  finally
    doc.Free;
    jpg.Free;
    ms.Free;
    empty.Free;
    bmp.Free;
  end;
  txt := NormalizePdf(pdf, err);
  CheckEqual(err, '');
  CheckEqual(CountOccurrences('/Subtype/Image', txt), 2, 'the bitmap once, the JPEG once');
  CheckEqual(CountOccurrences('/DCTDecode', txt), 1, 'the JPEG as JPEG');
  CheckEqual(CountOccurrences(' Do', txt), 5, 'five drawn');
  // 3/4 pt per pixel, Y from the top of the 842 pt page
  Check(HasMatrix(txt, 24, 3, 30, 809), 'Draw: 32 x 4 px at 40, 40');
  Check(HasMatrix(txt, 24, 3, 150, 809), 'Draw: at 200, 40');
  Check(HasMatrix(txt, 96, 24, 30, 728), 'StretchDraw: 128 x 32 px at 40, 120');
  CheckGolden('images_bridge', pdf);
end;

procedure TRaisingPng.Draw(ACanvas: TCanvas; const Rect: Types.TRect);
begin
  ESynException.RaiseU('TRaisingPng.Draw');
end;

function HeapUsed: PtrUInt;
begin
  {$ifdef FPC}
  result := GetFPCHeapStatus.CurrHeapUsed;
  {$else}
  result := 0; // no measure on every Delphi memory manager: the raise only
  {$endif FPC}
end;

procedure TPdfImageGoldenTests.BitmapBridgeRaising;
var
  doc: TPdfDocumentVcl;
  bad: TRaisingPng;
  src: TBitmap;
  ms: TMemoryStream;
  r: TRect;
  i, raised: integer;
  before: PtrUInt;
begin
  src := NewBitmap(pf24bit, 9);
  ms := TMemoryStream.Create;
  bad := TRaisingPng.Create;
  doc := TPdfDocumentVcl.Create;
  try
    bad.Assign(src);
    bad.SaveToStream(ms);
    ms.Position := 0;
    bad.LoadFromStream(ms); // not empty: the bridge draws it on a bitmap
    doc.AddPage;
    r.Left := 0;
    r.Top := 0;
    r.Right := 64;
    r.Bottom := 16;
    raised := 0;
    before := 0;
    for i := 0 to 4 do
    begin
      if i = 1 then
        before := HeapUsed; // after a first run: what the LCL keeps for good
      try
        doc.VclCanvas.Draw(10, 10, bad);
      except
        on ESynException do
          inc(raised);
      end;
      try
        doc.VclCanvas.StretchDraw(r, bad);
      except
        on ESynException do
          inc(raised);
      end;
    end;
    CheckEqual(raised, 10, 'the exception reaches the caller');
    // two bitmaps a run left behind made 4 KB a run here; the rest is noise
    Check(HeapUsed < before + 1024, 'no bitmap left behind');
  finally
    doc.Free;
    bad.Free;
    ms.Free;
    src.Free;
  end;
end;

const
  // 8 x 8 px of red as a CMYK JPEG (Adobe APP14), written by Pillow 12.3
  CMYK_JPEG: array[0..350] of byte = (
    $FF, $D8, $FF, $EE, $00, $0E, $41, $64, $6F, $62, $65, $00, $64, $00, $00, $00,
    $00, $00, $FF, $DB, $00, $43, $00, $10, $0B, $0C, $0E, $0C, $0A, $10, $0E, $0D,
    $0E, $12, $11, $10, $13, $18, $28, $1A, $18, $16, $16, $18, $31, $23, $25, $1D,
    $28, $3A, $33, $3D, $3C, $39, $33, $38, $37, $40, $48, $5C, $4E, $40, $44, $57,
    $45, $37, $38, $50, $6D, $51, $57, $5F, $62, $67, $68, $67, $3E, $4D, $71, $79,
    $70, $64, $78, $5C, $65, $67, $63, $FF, $C0, $00, $14, $08, $00, $08, $00, $08,
    $04, $43, $11, $00, $4D, $11, $00, $59, $11, $00, $4B, $11, $00, $FF, $C4, $00,
    $1F, $00, $00, $01, $05, $01, $01, $01, $01, $01, $01, $00, $00, $00, $00, $00,
    $00, $00, $00, $01, $02, $03, $04, $05, $06, $07, $08, $09, $0A, $0B, $FF, $C4,
    $00, $B5, $10, $00, $02, $01, $03, $03, $02, $04, $03, $05, $05, $04, $04, $00,
    $00, $01, $7D, $01, $02, $03, $00, $04, $11, $05, $12, $21, $31, $41, $06, $13,
    $51, $61, $07, $22, $71, $14, $32, $81, $91, $A1, $08, $23, $42, $B1, $C1, $15,
    $52, $D1, $F0, $24, $33, $62, $72, $82, $09, $0A, $16, $17, $18, $19, $1A, $25,
    $26, $27, $28, $29, $2A, $34, $35, $36, $37, $38, $39, $3A, $43, $44, $45, $46,
    $47, $48, $49, $4A, $53, $54, $55, $56, $57, $58, $59, $5A, $63, $64, $65, $66,
    $67, $68, $69, $6A, $73, $74, $75, $76, $77, $78, $79, $7A, $83, $84, $85, $86,
    $87, $88, $89, $8A, $92, $93, $94, $95, $96, $97, $98, $99, $9A, $A2, $A3, $A4,
    $A5, $A6, $A7, $A8, $A9, $AA, $B2, $B3, $B4, $B5, $B6, $B7, $B8, $B9, $BA, $C2,
    $C3, $C4, $C5, $C6, $C7, $C8, $C9, $CA, $D2, $D3, $D4, $D5, $D6, $D7, $D8, $D9,
    $DA, $E1, $E2, $E3, $E4, $E5, $E6, $E7, $E8, $E9, $EA, $F1, $F2, $F3, $F4, $F5,
    $F6, $F7, $F8, $F9, $FA, $FF, $DA, $00, $0E, $04, $43, $00, $4D, $00, $59, $00,
    $4B, $00, $00, $3F, $00, $F4, $0A, $F3, $FA, $F3, $FA, $F4, $0A, $FF, $D9);

procedure TPdfImageGoldenTests.BitmapBridgeCmykJpeg;
var
  doc: TPdfDocumentVcl;
  jpg: TJpegImage;
  ms: TMemoryStream;
  pdf: RawByteString;
  txt, err: RawUtf8;
  ok: boolean;
begin
  ms := TMemoryStream.Create;
  jpg := TJpegImage.Create;
  doc := TPdfDocumentVcl.Create;
  try
    ms.WriteBuffer(CMYK_JPEG, SizeOf(CMYK_JPEG));
    ms.Position := 0;
    jpg.LoadFromStream(ms);
    doc.Info.CreationDate := GOLDEN_DATE;
    doc.AddPage;
    ok := true;
    try
      doc.VclCanvas.Draw(10, 10, jpg);
    except
      ok := false;
    end;
    Check(ok, 'drawn, not refused');
    pdf := SaveDoc(doc);
  finally
    doc.Free;
    jpg.Free;
    ms.Free;
  end;
  txt := NormalizePdf(pdf, err);
  CheckEqual(err, '');
  CheckEqual(CountOccurrences('/Subtype/Image', txt), 1, 'one image');
  CheckEqual(CountOccurrences('/DCTDecode', txt), 0, 'decoded');
end;

procedure TPdfImageGoldenTests.BitmapShortPalette;
{$ifndef FPC} // the LCL reads the pixels, not the palette
var
  doc: TPdfDocument;
  bmp: TBitmap;
  lp: record
    Version, Count: word;
    Entry: array[0..15] of TPaletteEntry;
  end;
  i: integer;
  name: PdfString;
  pdf: RawByteString;
  txt, err: RawUtf8;
begin
  bmp := NewBitmap(pf8bit, 0);
  doc := TPdfDocument.Create;
  try
    lp.Version := $300;
    lp.Count := 16;
    for i := 0 to 15 do
    begin
      lp.Entry[i].peRed := i * 16;
      lp.Entry[i].peGreen := 0;
      lp.Entry[i].peBlue := 0;
      lp.Entry[i].peFlags := 0;
    end;
    bmp.Palette := CreatePalette(PLogPalette(@lp)^);
    doc.AddPage;
    name := '';
    try
      name := CreateOrGetBitmapImage(doc, bmp);
    except
      on EPdfInvalidValue do
        name := '';
    end;
    Check(name <> '', 'not refused');
    pdf := SaveDoc(doc);
  finally
    doc.Free;
    bmp.Free;
  end;
  txt := NormalizePdf(pdf, err);
  CheckEqual(err, '');
  CheckEqual(CountOccurrences('/Indexed', txt), 1, 'indexed, as 256 entries');
end;
{$else}
begin
end;
{$endif FPC}

procedure TPdfImageGoldenTests.BitmapJpeg;
var
  doc: TPdfDocument;
  bmp: TBitmap;
  jpg: TJpegImage;
  ms: TMemoryStream;
  img: TPdfImage;
  b: TPdfBox;
  pdf, encoded: RawByteString;
  txt, err: RawUtf8;
begin
  ms := TMemoryStream.Create;
  bmp := NewBitmap(pf24bit, 7);
  doc := TPdfDocument.Create;
  try
    // encoded once, then fed back: the passthrough and the direct way
    jpg := TJpegImage.Create;
    try
      jpg.Assign(bmp);
      jpg.SaveToStream(ms);
    finally
      jpg.Free;
    end;
    FastSetRawByteString(encoded, ms.Memory, ms.Size);
    doc.Info.CreationDate := GOLDEN_DATE;
    doc.StandardFontsReplace := true;
    doc.AddPage;
    // CreateOrGetBitmapImage with ForceJPEGCompression: the bitmap recompressed,
    // with a quality other than TJpegImage's default of 80
    doc.ForceJPEGCompression := 37;
    b := Box(40, 700, IMG_W * 4, IMG_H * 8);
    CreateOrGetBitmapImage(doc, bmp, @b);
    // a TJpegImage without ForceJPEGCompression: its bytes as they are
    doc.ForceJPEGCompression := 0;
    ms.Position := 0;
    jpg := TJpegImage.Create;
    try
      jpg.LoadFromStream(ms);
      img := CreateGraphicImage(doc, jpg, false);
    finally
      jpg.Free;
    end;
    doc.RegisterXObject(img, 'JpgPass');
    doc.Canvas.DrawXObject(40, 600, IMG_W * 4, IMG_H * 8, 'JpgPass');
    // CreateJpegDirect: no graphics unit involved
    img := TPdfImage.CreateJpegDirect(doc, ms, false);
    doc.RegisterXObject(img, 'JpgDirect');
    doc.Canvas.DrawXObject(40, 500, IMG_W * 4, IMG_H * 8, 'JpgDirect');
    pdf := SaveDoc(doc);
  finally
    doc.Free;
    bmp.Free;
    ms.Free;
  end;
  txt := NormalizePdf(pdf, err);
  CheckEqual(err, '');
  CheckEqual(CountOccurrences('/DCTDecode', txt), 3, 'three JPEG images');
  Check(ImageData(txt, 'JpgDirect') = encoded, 'CreateJpegDirect: the bytes');
  {$ifdef OSWINDOWS}
  // GDI+: SaveInternalToStream writes the bytes it was loaded from
  Check(ImageData(txt, 'JpgPass') = encoded, 'passed through: the bytes');
  {$else}
  Check(true, 'SKIP: the LCL may encode a TJpegImage again');
  {$endif OSWINDOWS}
  CheckGolden('images_jpeg', pdf);
end;

procedure TPdfImageGoldenTests.BitmapJpegKey;
var
  doc: TPdfDocument;
  plain, keyed: TBitmap;
  b: TPdfBox;
  txt, err: RawUtf8;
begin
  { ForceJPEGCompression made a JPEG of a bitmap with a colour key too: the
    /Mask was lost, and the key colour altered (synopse/mORMot2#686) }
  plain := NewBitmap(pf24bit, 7);
  keyed := NewBitmap(pf24bit, 8);
  doc := TPdfDocument.Create;
  try
    doc.Info.CreationDate := GOLDEN_DATE;
    doc.StandardFontsReplace := true;
    doc.ForceJPEGCompression := 80;
    doc.AddPage;
    b := Box(40, 700, IMG_W * 4, IMG_H * 8);
    CreateOrGetBitmapImage(doc, plain, @b);
    keyed.TransparentColor := $0000FF;
    keyed.TransparentMode := tmFixed;
    b := Box(40, 600, IMG_W * 4, IMG_H * 8);
    CreateOrGetBitmapImage(doc, keyed, @b);
    txt := NormalizePdf(SaveDoc(doc), err);
  finally
    doc.Free;
    plain.Free;
    keyed.Free;
  end;
  CheckEqual(err, '');
  CheckEqual(CountOccurrences('/DCTDecode', txt), 1, 'the bitmap without a key');
  CheckEqual(CountOccurrences('/Mask', txt), 1, 'the colour key kept');
end;

{$ifdef OSWINDOWS}

// drawn the same into a TPdfDocumentGdi page and into a TMetaFile
procedure DrawSample(C: TCanvas);
var
  bmp: TBitmap;
begin
  C.Font.Name := 'Arial';
  C.Font.Size := 14;
  C.Font.Style := [fsBold];
  C.Font.Color := clNavy;
  C.TextOut(40, 30, 'Metafile text');
  C.Font.Style := [];
  C.Font.Size := 10;
  C.TextOut(40, 60, 'Second line, plain');
  C.Pen.Color := clRed;
  C.Pen.Width := 2;
  C.Brush.Color := clYellow;
  C.Rectangle(40, 90, 200, 160);
  C.Brush.Color := clAqua;
  C.Ellipse(220, 90, 380, 160);
  C.Pen.Width := 1;
  C.Pen.Color := clBlack;
  C.Polygon([Types.Point(40, 200), Types.Point(120, 180),
    Types.Point(200, 230)]);
  C.MoveTo(40, 250);
  C.LineTo(380, 250);
  bmp := NewBitmap(pf24bit, 9);
  try
    C.StretchDraw(Types.Rect(40, 270, 168, 302), bmp);
  finally
    bmp.Free;
  end;
end;

procedure TPdfImageGoldenTests.MetaFileCanvas;
var
  doc: TPdfDocumentGdi;
  pdf: RawByteString;
  txt, err: RawUtf8;
begin
  doc := TPdfDocumentGdi.Create(true);
  try
    CheckEqual(doc.ScreenLogPixels, GdiScreenLogPixels, 'the screen');
    doc.Info.CreationDate := GOLDEN_DATE;
    doc.EmbeddedTTF := false;
    doc.StandardFontsReplace := true;
    doc.AddPage;
    DrawSample(doc.VclCanvas);
    GdiCommentOutline(doc.VclCanvas.Handle, 'First page', 0);
    GdiCommentBookmark(doc.VclCanvas.Handle, 'page1');
    doc.AddPage;
    DrawSample(doc.VclCanvas);
    GdiCommentLink(doc.VclCanvas.Handle, 'page1',
      {$ifdef FPC}mormot.pdf.{$else}Types.{$endif}Rect(40, 30, 200, 50), false);
    pdf := SaveDoc(doc);
  finally
    doc.Free;
  end;
  txt := NormalizePdf(pdf, err);
  CheckEqual(err, '');
  CheckEqual(CountOccurrences('/Type/Page/', txt) + CountOccurrences('/Type/Page>>', txt), 2,
    'two pages');
  Check(PosEx('/Outlines', txt) > 0, 'the outline comment');
  CheckEqual(CountOccurrences('/Subtype/Image', txt), 1, 'the same bitmap on both pages');
  CheckGolden('emf_canvas', pdf);
end;

procedure TPdfImageGoldenTests.MetaFileRender;
var
  doc: TPdfDocumentGdi;
  mf: TMetaFile;
  mc: TMetaFileCanvas;
  pdf: RawByteString;
  txt, err: RawUtf8;
begin
  mf := TMetaFile.Create;
  doc := TPdfDocumentGdi.Create;
  try
    mf.Width := 400;
    mf.Height := 320;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      DrawSample(mc);
    finally
      mc.Free;
    end;
    doc.Info.CreationDate := GOLDEN_DATE;
    doc.EmbeddedTTF := false;
    doc.StandardFontsReplace := true;
    // RenderMetaFile into the page, twice - TPdfForm: MetaFileForm
    doc.AddPage;
    RenderMetaFile(doc.Canvas, mf, 1, 1, 20, 0);
    doc.AddPage;
    RenderMetaFile(doc.Canvas, mf, 0.5, 0.5, 40, 200);
    pdf := SaveDoc(doc);
  finally
    doc.Free;
    mf.Free;
  end;
  txt := NormalizePdf(pdf, err);
  CheckEqual(err, '');
  CheckEqual(CountOccurrences('/Type/Page/', txt) + CountOccurrences('/Type/Page>>', txt), 2,
    'two pages');
  CheckEqual(CountOccurrences('/Subtype/Image', txt), 1, 'the bitmap, reused');
  CheckGolden('emf_render', pdf);
end;

// TPdfForm of a metafile: before the first page (no canvas state to come back
// to) and in the middle of one; the metafile's bitmap and fonts end in the
// form, its bookmark comment is left out
procedure TPdfImageGoldenTests.MetaFileForm;
var
  doc: TPdfDocumentGdi;
  mf, mfb: TMetaFile;
  mc: TMetaFileCanvas;
  pdf: RawByteString;
  txt, err: RawUtf8;
  w, h: integer;
begin
  mf := TMetaFile.Create;
  mfb := TMetaFile.Create;
  doc := TPdfDocumentGdi.Create;
  try
    mf.Width := 400;
    mf.Height := 320;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      DrawSample(mc);
    finally
      mc.Free;
    end;
    mfb.Width := 200;
    mfb.Height := 100;
    mc := TMetaFileCanvas.Create(mfb, 0);
    try
      mc.Font.Name := 'Arial';
      mc.Font.Size := 12;
      mc.TextOut(10, 10, 'Form with a bookmark comment');
      GdiCommentBookmark(mc.Handle, 'inform');
    finally
      mc.Free;
    end;
    w := mf.Width;
    h := mf.Height;
    doc.Info.CreationDate := GOLDEN_DATE;
    doc.EmbeddedTTF := false;
    doc.StandardFontsReplace := true;
    doc.AddXObject('Frm1', TPdfForm.Create(doc, mf));
    doc.AddPage; // used the freed page of the form before
    doc.Canvas.DrawXObject(40, 400, 1, 1, 'Frm1');
    doc.AddXObject('Frm2', TPdfForm.Create(doc, mfb));
    doc.Canvas.DrawXObject(40, 300, 0.5, 0.5, 'Frm2');
    doc.Canvas.SetFont('Helvetica', 10, []);
    doc.Canvas.TextOut(40, 250, 'After the form');
    doc.AddPage;
    doc.Canvas.DrawXObject(40, 300, 0.5, 0.5, 'Frm1');
    pdf := SaveDoc(doc);
  finally
    doc.Free;
    mfb.Free;
    mf.Free;
  end;
  txt := NormalizePdf(pdf, err);
  CheckEqual(err, '');
  CheckEqual(CountOccurrences('/Type/Page/', txt) + CountOccurrences('/Type/Page>>', txt), 2,
    'two pages');
  CheckEqual(CountOccurrences('/Subtype/Form', txt), 2, 'two forms');
  // the size TMetaFile reports, in pixels of the reference DC (its DPI)
  CheckEqual(CountOccurrences(FormatUtf8('/BBox[0 0 % %]', [w, h]), txt), 1,
    'the size of the metafile');
  CheckEqual(CountOccurrences('/Subtype/Image', txt), 1, 'the bitmap, in the form');
  Check(PosEx('(After the form)', txt) > 0, 'the page goes on after the form');
  Check(PosEx('inform', txt) = 0, 'no bookmark from a form');
  CheckGolden('emf_form', pdf);
end;

// the marked content of each stream - page or form - closed in that stream
function BalancedStreams(const Txt: RawUtf8): boolean;
var
  i, j: PtrInt;
  s: RawUtf8;
begin
  result := false;
  i := PosEx('stream'#10, Txt);
  while i > 0 do
  begin
    j := PosEx(#10'endstream', Txt, i);
    if j = 0 then
      exit;
    s := copy(Txt, i + 7, j - i - 7);
    if CountOccurrences(' BMC', s) + CountOccurrences(' BDC', s) <> CountOccurrences('EMC', s) then
      exit;
    i := PosEx('stream'#10, Txt, j + 10);
  end;
  result := true;
end;

// what the document canvas was doing before a form is built goes on after it:
// a path open on a tagged page, the right-to-left switch; and the optional
// content of a form keeps its /Properties
procedure TPdfImageGoldenTests.MetaFileFormState;
var
  doc: TPdfDocumentGdi;
  mf: TMetaFile;
  mc: TMetaFileCanvas;
  grp: TPdfOptionalContentGroup;
  pdf: RawByteString;
  txt, err: RawUtf8;
  rtl: boolean;
  previous: IFontProvider;
  text: PdfString;
  saved, cur: TPdfTextStateSavedDynArray;
  depth, i: integer;
  kept: boolean;
begin
  mf := TMetaFile.Create;
  doc := TPdfDocumentGdi.Create;
  try
    mf.Width := 100;
    mf.Height := 50;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      mc.MoveTo(5, 5);
      mc.LineTo(90, 40);
      mc.Font.Name := 'Arial';
      mc.TextOut(5, 20, 'Text sets the direction'); // RightToLeftText of the canvas
    finally
      mc.Free;
    end;
    doc.Tagged := true;
    doc.AddPage;
    doc.Canvas.MoveTo(10, 10);
    doc.Canvas.RightToLeftText := true;
    doc.AddXObject('FrmT', TPdfForm.Create(doc, mf));
    rtl := doc.Canvas.RightToLeftText;
    doc.Canvas.LineTo(100, 100);
    doc.Canvas.Stroke;
    doc.Canvas.RightToLeftText := false;
    pdf := SaveDoc(doc);
  finally
    doc.Free;
    mf.Free;
  end;
  Check(rtl, 'the right-to-left switch of the page kept');
  txt := NormalizePdf(pdf, err);
  CheckEqual(err, '');
  Check(BalancedStreams(txt), 'each stream closes its own marked content');
  mf := TMetaFile.Create;
  doc := TPdfDocumentGdi.Create;
  try
    doc.UseOptionalContent := true;
    doc.EmbeddedTTF := false;
    doc.StandardFontsReplace := true;
    doc.AddPage;
    grp := doc.CreateOptionalContentGroup(nil, 'Layer', true);
    mf.Width := 100;
    mf.Height := 50;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      GdiCommentBeginMarkContent(mc.Handle, grp);
      mc.Rectangle(5, 5, 60, 30);
      GdiCommentEndMarkContent(mc.Handle);
    finally
      mc.Free;
    end;
    doc.AddXObject('FrmL', TPdfForm.Create(doc, mf));
    doc.Canvas.DrawXObject(40, 400, 1, 1, 'FrmL');
    pdf := SaveDoc(doc);
  finally
    doc.Free;
    mf.Free;
  end;
  txt := NormalizePdf(pdf, err);
  CheckEqual(err, '');
  Check(PosEx('/OC /oc', txt) > 0, 'the layer drawn in the form');
  Check(PosEx('<</oc', txt) > 0, 'its /Properties kept with the form');
  // a form drawn between a q and its Q of the page keeps the text state the
  // q saved: the word spacing of the CFF text after the Q
  previous := SwapInFakeFace(FakeRoutingFace);
  mf := TMetaFile.Create;
  doc := TPdfDocumentGdi.Create;
  try
    doc.AddTrueTypeFont(FAKE_FACE);
    doc.AddPage;
    mf.Width := 100;
    mf.Height := 50;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      mc.Rectangle(5, 5, 60, 30);
    finally
      mc.Free;
    end;
    doc.Canvas.SetFont(FAKE_FACE, 12, [], 1);
    doc.Canvas.SetWordSpace(6);
    doc.Canvas.GSave;
    saved := Copy(TPdfCanvasPeek(doc.Canvas).fTextStateSaved);
    depth := TPdfCanvasPeek(doc.Canvas).fGStateDepth;
    doc.AddXObject('FrmW', TPdfForm.Create(doc, mf));
    kept := length(TPdfCanvasPeek(doc.Canvas).fTextStateSaved) >= depth;
    cur := TPdfCanvasPeek(doc.Canvas).fTextStateSaved;
    for i := 0 to depth - 1 do
      if kept and
         ((cur[i].Font <> saved[i].Font) or
          (cur[i].FontSize <> saved[i].FontSize) or
          (cur[i].WordSpace <> saved[i].WordSpace)) then
        kept := false;
    doc.Canvas.GRestore;
    doc.Canvas.BeginText;
    doc.Canvas.MoveTextPoint(40, 700);
    text := 'Wi Wi';
    doc.Canvas.ShowText(text);
    doc.Canvas.EndText;
    pdf := SaveDoc(doc);
  finally
    doc.Free;
    mf.Free;
    FontProvider := previous;
  end;
  Check(kept, 'the text states the q of the page saved, untouched by the form');
  Check(PosEx('[<00880087008C> -500 <00880087>] TJ', InflatePdf(pdf)) > 0,
    'the word spacing of the page after the form');
end;

const
  // the record types, by number: the windows unit of FPC lacks some names
  R_POLYPOLYLINE = 7;
  R_POLYDRAW = 56;
  R_FILLRGN = 71;
  R_EXTSELECTCLIPRGN = 75;
  R_BITBLT = 76;
  R_POLYBEZIER16 = 85;
  R_POLYGON16 = 86;
  R_POLYDRAW16 = 92;
  R_OFFSETCLIPRGN = 26;
  R_SCALEVIEWPORTEXTEX = 31;
  R_SCALEWINDOWEXTEX = 32;
  R_EXCLUDECLIPRECT = 29;
  R_CREATEMONOBRUSH = 93;
  R_CREATEDIBPATTERNBRUSHPT = 94;
  R_SAVEDC = 33;
  R_SELECTOBJECT = 37;
  R_EXTCREATEFONTINDIRECTW = 82;
  R_RESTOREDC = 34;
  R_CREATEBRUSHINDIRECT = 39;
  R_STRETCHDIBITS = 81;
  R_SETDIBITSTODEVICE = 80;
  R_EXTTEXTOUTA = 83;
  R_EXTTEXTOUTW = 84;
  R_POLYPOLYLINE16 = 90;
  R_EXTCREATEPEN = 95;
  R_POLYPOLYGON16 = 91;
  R_ALPHABLEND = 114;

type
  // sets the printer resolution a metafile is rendered with
  TPdfDocumentGdiAccess = class(TPdfDocumentGdi);

// AlphaBlend under its gdi32 name: the windows unit of FPC lacks it
function GdiAlphaBlend(Dest: HDC; X, Y, W, H: integer; Src: HDC;
  XS, YS, WS, HS: integer; Blend: DWord): BOOL; stdcall; external 'gdi32.dll';

// the bytes of a metafile, as GetEnhMetaFileBits gives them
function EmfBytes(Mf: TMetaFile): RawByteString;
var
  n: cardinal;
begin
  n := GetEnhMetaFileBits(Mf.Handle, 0, nil);
  SetLength(result, n);
  if n > 0 then
    GetEnhMetaFileBits(Mf.Handle, n, pointer(result));
end;

// the offsets of the records of type RecType in the bytes of a metafile
function EmfRecords(const Bytes: RawByteString; RecType: cardinal): TIntegerDynArray;
var
  o, n: PtrInt;
begin
  result := nil;
  o := 0;
  while o + 8 <= length(Bytes) do
  begin
    if PCardinal(@PByteArray(Bytes)[o])^ = RecType then
    begin
      n := length(result);
      SetLength(result, n + 1);
      result[n] := o;
    end;
    n := PCardinal(@PByteArray(Bytes)[o + 4])^;
    if n < 8 then
      break;
    inc(o, n);
  end;
end;

// the metafile rendered into one page, the PDF normalized and inflated
function RenderedEmf(Mf: TMetaFile; PxX: integer = 0; PxY: integer = 0;
  TextClipping: TPdfCanvasRenderMetaFileTextClipping = tcAlwaysClip;
  ScaleX: single = 1; ScaleY: single = 1;
  Positioning: TPdfCanvasRenderMetaFileTextPositioning = tpSetTextJustification): RawUtf8;
var
  doc: TPdfDocumentGdi;
  ms: TMemoryStream;
  pdf: RawByteString;
  err: RawUtf8;
begin
  ms := TMemoryStream.Create;
  doc := TPdfDocumentGdi.Create;
  try
    doc.Info.CreationDate := GOLDEN_DATE;
    doc.ScreenLogPixels := 96; // the coordinates the checks expect, any screen
    doc.EmbeddedTTF := false;
    doc.StandardFontsReplace := true;
    TPdfDocumentGdiAccess(doc).fPrinterPxPerInch.X := PxX;
    TPdfDocumentGdiAccess(doc).fPrinterPxPerInch.Y := PxY;
    doc.AddPage;
    RenderMetaFile(doc.Canvas, Mf, ScaleX, ScaleY, 0, 0,
      Positioning, 99, 101, TextClipping);
    doc.SaveToStream(ms, GOLDEN_DATE);
    FastSetRawByteString(pdf, ms.Memory, ms.Size);
  finally
    doc.Free;
    ms.Free;
  end;
  result := InflatePdf(NormalizePdf(pdf, err));
  if err <> '' then
    result := '';
end;

// the operands of the last Op (' rg', ' Tm') before Marker in the content
function OperandsBefore(const Txt, Marker, Op: RawUtf8): RawUtf8;
var
  p, i, j, k: PtrInt;
begin
  result := '';
  p := PosEx(Marker, Txt);
  i := 1;
  repeat
    j := PosEx(Op, Txt, i);
    if (j = 0) or
       (j > p) then
      break;
    i := j + length(Op);
    k := j;
    while (k > 1) and
          not (Txt[k - 1] in [#10, #13]) do
      dec(k);
    result := copy(Txt, k, j - k);
  until false;
end;

// binary data from numbers, as CLAUDE.md wants it (W1058 on Delphi 2010)
function BinaryOf(const B: array of byte): RawByteString;
begin
  FastSetRawByteString(result, @B[0], length(B));
end;

// text of a metafile under world transforms: a pure uniform scale is no
// rotation - the EMF TextOut took it for one and drew the text turned by 180
// degrees, its text matrix negated (the trunk's a86d7e6fc)
// the paths of the content that are painted, one item per path: its
// construction lines (m, l, c, re); a path ended by n (a clip) is dropped
function PaintedPaths(const Txt: RawUtf8): TRawUtf8DynArray;
var
  lines: TRawUtf8DynArray;
  path, op: RawUtf8;
  i, j, n: PtrInt;
begin
  result := nil;
  lines := nil;
  CsvToRawUtf8DynArray(pointer(Txt), lines, #10);
  path := '';
  for i := 0 to high(lines) do
  begin
    j := length(lines[i]);
    while (j > 0) and
          (lines[i][j] <> ' ') do
      dec(j);
    op := copy(lines[i], j + 1, maxInt);
    if (op = 'm') or (op = 'l') or (op = 'c') or (op = 're') then
      path := path + lines[i] + #10
    else if op = 'n' then
      path := ''
    else if (op = 'f') or (op = 'f*') or (op = 'S') or (op = 's') or
            (op = 'B') or (op = 'B*') or (op = 'b') or (op = 'b*') then
    begin
      if path <> '' then
      begin
        n := length(result);
        SetLength(result, n + 1);
        result[n] := path;
      end;
      path := '';
    end;
  end;
end;

// the box around the points of a path of PaintedPaths
function PathBox(const Path: RawUtf8): TPdfBox;
var
  lines, v: TRawUtf8DynArray;
  num: TDoubleDynArray;
  x1, y1, x2, y2: double;
  i, j, n: PtrInt;
  first: boolean;
begin
  lines := nil;
  CsvToRawUtf8DynArray(pointer(Path), lines, #10);
  first := true;
  x1 := 0;
  y1 := 0;
  x2 := 0;
  y2 := 0;
  for i := 0 to high(lines) do
  begin
    v := nil;
    CsvToRawUtf8DynArray(pointer(lines[i]), v, ' ');
    n := length(v) - 1; // the numbers, without the operator
    SetLength(num, n);
    for j := 0 to n - 1 do
      num[j] := GetExtended(pointer(v[j]));
    if v[n] = 're' then
    begin
      // x y w h: the second corner
      num[2] := num[0] + num[2];
      num[3] := num[1] + num[3];
    end;
    j := 0;
    while j + 1 < n do
    begin
      if first or (num[j] < x1) then
        x1 := num[j];
      if first or (num[j] > x2) then
        x2 := num[j];
      if first or (num[j + 1] < y1) then
        y1 := num[j + 1];
      if first or (num[j + 1] > y2) then
        y2 := num[j + 1];
      first := false;
      inc(j, 2);
    end;
  end;
  result := Box(x1, y1, x2 - x1, y2 - y1);
end;

procedure TPdfImageGoldenTests.MetaFileWorldTransform;

  // how many text matrices of the content turn the text by 180 degrees
  function NegatedMatrices(const Content: RawUtf8): integer;
  var
    i, j, n: PtrInt;
    line: RawUtf8;
    v: TRawUtf8DynArray;
  begin
    result := 0;
    i := PosEx(' Tm', Content);
    while i > 0 do
    begin
      j := i;
      while (j > 1) and
            not (Content[j - 1] in [#10, #13]) do
        dec(j);
      line := copy(Content, j, i - j);
      v := nil;
      CsvToRawUtf8DynArray(pointer(line), v, ' ');
      n := length(v);
      if (n >= 6) and
         (v[n - 6] <> '') and (v[n - 6][1] = '-') and
         (v[n - 3] <> '') and (v[n - 3][1] = '-') then
        inc(result);
      i := PosEx(' Tm', Content, i + 3);
    end;
  end;

var
  doc: TPdfDocumentGdi;
  mf: TMetaFile;
  mc: TMetaFileCanvas;
  xf: TXForm;
  pdf: RawByteString;
  txt, err: RawUtf8;
begin
  mf := TMetaFile.Create;
  doc := TPdfDocumentGdi.Create;
  try
    mf.Width := 400;
    mf.Height := 320;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      mc.Font.Name := 'Arial';
      mc.Font.Size := 20;
      SetGraphicsMode(mc.Handle, GM_ADVANCED);
      FillChar(xf, SizeOf(xf), 0);
      xf.eM11 := 0.5;
      xf.eM22 := 0.5;
      SetWorldTransform(mc.Handle, xf);
      mc.TextOut(40, 40, 'Half');
      xf.eM11 := 2;
      xf.eM22 := 2;
      SetWorldTransform(mc.Handle, xf);
      mc.TextOut(20, 40, 'Double');
      xf.eM11 := 0;
      xf.eM12 := 1;
      xf.eM21 := -1;
      xf.eM22 := 0;
      xf.eDx := 300;
      SetWorldTransform(mc.Handle, xf);
      mc.TextOut(40, 40, 'Turned');
      ModifyWorldTransform(mc.Handle, xf, MWT_IDENTITY);
      mc.TextOut(40, 260, 'Plain');
    finally
      mc.Free;
    end;
    doc.Info.CreationDate := GOLDEN_DATE;
    doc.EmbeddedTTF := false;
    doc.StandardFontsReplace := true;
    doc.AddPage;
    RenderMetaFile(doc.Canvas, mf, 1, 1, 0, 0);
    pdf := SaveDoc(doc);
  finally
    doc.Free;
    mf.Free;
  end;
  txt := InflatePdf(NormalizePdf(pdf, err));
  CheckEqual(err, '');
  Check(PosEx('(Half)', txt) > 0, 'the half-size text');
  Check(PosEx('(Double)', txt) > 0, 'the double-size text');
  Check(PosEx('(Turned)', txt) > 0, 'the rotated text');
  Check(PosEx('(Plain)', txt) > 0, 'the text after the identity');
  CheckEqual(NegatedMatrices(txt), 0, 'no text turned by 180 degrees');
  CheckGolden('emf_world', pdf);
end;

procedure TPdfImageGoldenTests.MetaFileAlphaBlend;
var
  mf: TMetaFile;
  mc: TMetaFileCanvas;
  mem: HDC;
  bmp, old: HBITMAP;
  bi: TBitmapInfo;
  bits: PCardinalArray;
  txt: RawUtf8;
  i: integer;
begin
  { the BLENDFUNCTION of the record was taken as the transparent colour: the
    usual AC_SRC_OVER with SourceConstantAlpha 255 is $00FF0000, blue }
  mf := TMetaFile.Create;
  try
    mf.Width := 100;
    mf.Height := 100;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      // a 32-bit DIB of blue pixels, whatever the depth of the screen
      FillChar(bi, SizeOf(bi), 0);
      bi.bmiHeader.biSize := SizeOf(bi.bmiHeader);
      bi.bmiHeader.biWidth := 8;
      bi.bmiHeader.biHeight := 8;
      bi.bmiHeader.biPlanes := 1;
      bi.bmiHeader.biBitCount := 32;
      mem := CreateCompatibleDC(0);
      bmp := CreateDIBSection(mem, bi, DIB_RGB_COLORS, pointer(bits), 0, 0);
      for i := 0 to 63 do
        bits[i] := $000000ff; // BGRX: blue
      old := SelectObject(mem, bmp);
      GdiAlphaBlend(mc.Handle, 10, 10, 64, 64, mem, 0, 0, 8, 8, $00FF0000);
      SelectObject(mem, old);
      DeleteObject(bmp);
      DeleteDC(mem);
    finally
      mc.Free;
    end;
    CheckEqual(length(EmfRecords(EmfBytes(mf), R_ALPHABLEND)), 1,
      'recorded as EMR_ALPHABLEND');
    txt := RenderedEmf(mf);
  finally
    mf.Free;
  end;
  CheckEqual(CountOccurrences('/Subtype/Image', txt), 1, 'the bitmap');
  CheckEqual(CountOccurrences('/Mask', txt), 0, 'no colour key');
end;

procedure TPdfImageGoldenTests.MetaFilePolyPolyline;
var
  mf: TMetaFile;
  mc: TMetaFileCanvas;
  pts: array[0..5] of TPoint;
  lines: array[0..1] of DWord;
  polys: array[0..1] of integer;
  bytes: RawByteString;
  txt: RawUtf8;
  i: integer;
begin
  { every polyline of EMR_POLYPOLYLINE/16 got a segment back to its first
    point; a polygon keeps it }
  mf := TMetaFile.Create;
  try
    mf.Width := 400;
    mf.Height := 400;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      lines[0] := 3;
      lines[1] := 3;
      polys[0] := 3;
      polys[1] := 3;
      for i := 0 to 5 do
      begin
        pts[i].X := 20 + i * 30;
        pts[i].Y := 20 + (i and 1) * 40;
      end;
      PolyPolyline(mc.Handle, pts[0], lines[0], 2); // 16-bit coordinates
      for i := 0 to 5 do
        inc(pts[i].Y, 100);
      PolyPolygon(mc.Handle, pts[0], polys[0], 2);
      for i := 0 to 5 do
        pts[i].X := 40000 + i * 30; // past 16 bits: the 32-bit record
      PolyPolyline(mc.Handle, pts[0], lines[0], 2);
    finally
      mc.Free;
    end;
    bytes := EmfBytes(mf);
    CheckEqual(length(EmfRecords(bytes, R_POLYPOLYLINE16)), 1, 'EMR_POLYPOLYLINE16');
    CheckEqual(length(EmfRecords(bytes, R_POLYPOLYLINE)), 1, 'EMR_POLYPOLYLINE');
    CheckEqual(length(EmfRecords(bytes, R_POLYPOLYGON16)), 1, 'EMR_POLYPOLYGON16');
    txt := RenderedEmf(mf);
  finally
    mf.Free;
  end;
  // two open polylines of two segments in each record, two closed triangles
  CheckEqual(CountOccurrences(' l'#10, txt), 2 * 2 + 2 * 2 + 2 * 3, 'line segments');
end;

procedure TPdfImageGoldenTests.MetaFileRestoreDC;
var
  mf: TMetaFile;
  mc: TMetaFileCanvas;
  bytes: RawByteString;
  recs: TIntegerDynArray;
  txt, rel: RawUtf8;
  i: integer;

  procedure Text(Y: integer; const Value: WideString);
  begin
    TextOutW(mc.Handle, 10, Y, pointer(Value), length(Value));
  end;

begin
  { EMR_RESTOREDC popped one state whatever its iRelative, and the saved
    states were an array of 32 guarded by Assert only }
  mf := TMetaFile.Create;
  try
    mf.Width := 400;
    mf.Height := 400;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      SetTextColor(mc.Handle, RGB(255, 0, 0));
      SaveDC(mc.Handle);
      SetTextColor(mc.Handle, RGB(0, 255, 0));
      SaveDC(mc.Handle);
      SetTextColor(mc.Handle, RGB(0, 0, 255));
      RestoreDC(mc.Handle, -2); // back to red
      Text(10, 'Red');
      for i := 1 to 40 do
      begin
        SetTextColor(mc.Handle, RGB(i * 6, 0, 0));
        if i = 37 then
          Text(40, 'Level');
        SaveDC(mc.Handle);
      end;
      RestoreDC(mc.Handle, -4); // the state saved after Level
      Text(70, 'Deep');
    finally
      mc.Free;
    end;
    bytes := EmfBytes(mf);
    CheckEqual(length(EmfRecords(bytes, R_SAVEDC)), 42, 'the saves');
    recs := EmfRecords(bytes, R_RESTOREDC); // the canvas adds one of its own
    rel := '';
    for i := 0 to high(recs) do
      rel := rel + Int32ToUtf8(PInteger(@PByteArray(bytes)[recs[i] + 8])^) + ' ';
    Check(PosEx('-2 -4 ', rel) = 1, 'the restores');
    txt := RenderedEmf(mf);
  finally
    mf.Free;
  end;
  CheckEqual(OperandsBefore(txt, '(Red)', ' rg'), '1 0 0', 'RestoreDC(-2)');
  Check(OperandsBefore(txt, '(Level)', ' rg') <> '', 'the colour of level 37');
  CheckEqual(OperandsBefore(txt, '(Deep)', ' rg'),
    OperandsBefore(txt, '(Level)', ' rg'), 'restored past 32 states');
end;

// the position of the last Op before Marker in the content, 0 if none
function PosBefore(const Txt, Marker, Op: RawUtf8): PtrInt;
var
  p, j: PtrInt;
begin
  result := 0;
  p := PosEx(Marker, Txt);
  j := PosEx(Op, Txt);
  while (j <> 0) and
        (j < p) do
  begin
    result := j;
    j := PosEx(Op, Txt, j + 1);
  end;
end;

// the number of q not closed by a Q before Marker in the content
function OpenBefore(const Txt, Marker: RawUtf8): integer;
var
  s: RawUtf8;
begin
  s := copy(Txt, 1, PosEx(Marker, Txt));
  result := CountOccurrences('q'#10, s) - CountOccurrences('Q'#10, s);
end;

// no q, Q or other graphics state operator within a path, no l, c or
// painting operator without a path
function ValidPaths(const Txt: RawUtf8): boolean;
var
  p: PUtf8Char;
  line, op: RawUtf8;
  i: PtrInt;
  inpath: boolean;
begin
  result := false;
  inpath := false;
  p := pointer(Txt);
  while p <> nil do
  begin
    line := GetNextLine(p, p);
    i := length(line);
    while (i > 0) and
          (line[i] <> ' ') do
      dec(i);
    op := copy(line, i + 1, length(line)); // case matters: M is the miter limit
    if (op = 'm') or
       (op = 're') then
      inpath := true
    else if (op = 'l') or
            (op = 'c') then
    begin
      if not inpath then
        exit;
    end
    else if (line = 'q') or
            (line = 'Q') or
            (op = 'w') or
            (op = 'd') or
            (op = 'J') or
            (op = 'j') or
            (op = 'M') or
            (op = 'RG') or
            (op = 'rg') or
            (op = 'gs') or
            (op = 'cm') or
            (op = 'BMC') or
            (op = 'BDC') or
            (op = 'EMC') then
    begin
      if inpath then
        exit;
    end
    else if (line = 'S') or
            (line = 'f') or
            (line = 'f*') or
            (line = 'B') or
            (line = 'B*') then
    begin
      if not inpath then
        exit;
      inpath := false;
    end
    else if line = 'n' then
      inpath := false;
  end;
  result := true;
end;

procedure TPdfImageGoldenTests.MetaFileClipRestoreDC;
var
  mf, mf2: TMetaFile;
  mc: TMetaFileCanvas;
  pen: HPEN;
  bmp: TBitmap;
  pts: array[0..2] of TPoint;
  doc: TPdfDocumentGdi;
  ms: TMemoryStream;
  pdf: RawByteString;
  txt, meta, two, tagged, more, fill, err: RawUtf8;
  i: PtrInt;

  procedure Text(Y: integer; const Value: WideString);
  begin
    TextOutW(mc.Handle, 10, Y, pointer(Value), length(Value));
  end;

  procedure Clip(L, T, R, B: integer);
  var
    rgn: HRGN;
  begin
    rgn := CreateRectRgn(L, T, R, B);
    SelectClipRgn(mc.Handle, rgn); // EMR_EXTSELECTCLIPRGN, RGN_COPY
    DeleteObject(rgn);
  end;

begin
  { EMR_RESTOREDC kept the clip of EMR_EXTSELECTCLIPRGN: the inner one stayed
    and its q was left open; the Q of a new clip kept the pen of before }
  mf := TMetaFile.Create;
  try
    mf.Width := 400;
    mf.Height := 400;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      SaveDC(mc.Handle);
      Clip(150, 150, 200, 200);
      Text(160, 'Saved');
      RestoreDC(mc.Handle, -1); // no clip: its q closed
      Clip(10, 10, 300, 300);
      Text(20, 'Outer');
      SaveDC(mc.Handle);
      Clip(50, 50, 100, 100);
      Text(60, 'Inner');
      RestoreDC(mc.Handle, -1); // the outer clip again
      Text(120, 'Back');
      pen := CreatePen(PS_DASH, 3, RGB(255, 0, 0));
      SelectObject(mc.Handle, pen);
      MoveToEx(mc.Handle, 20, 200, nil);
      LineTo(mc.Handle, 200, 200);
      Clip(20, 20, 350, 350); // Q q: the pen set again
      LineTo(mc.Handle, 200, 300);
      Text(310, 'Pen');
      SelectObject(mc.Handle, GetStockObject(BLACK_PEN));
      DeleteObject(pen);
    finally
      mc.Free;
    end;
    txt := RenderedEmf(mf, 0, 0, tcNeverClip);
  finally
    mf.Free;
  end;
  mf := TMetaFile.Create;
  try
    mf.Width := 400;
    mf.Height := 400;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      SaveDC(mc.Handle);
      Clip(10, 10, 100, 100);
      SetMetaRgn(mc.Handle); // the clip stays, part of the meta region
      Clip(0, 0, 300, 300);
      Text(20, 'Meta');
      RestoreDC(mc.Handle, -1); // before the meta region
      Text(150, 'Free');
      // a clip change within a path applies once the path is painted
      SaveDC(mc.Handle);
      Clip(10, 10, 300, 300);
      BeginPath(mc.Handle);
      MoveToEx(mc.Handle, 20, 200, nil);
      LineTo(mc.Handle, 200, 200);
      RestoreDC(mc.Handle, -1);
      EndPath(mc.Handle);
      StrokePath(mc.Handle);
      SaveDC(mc.Handle);
      Clip(10, 10, 300, 300);
      BeginPath(mc.Handle);
      MoveToEx(mc.Handle, 20, 210, nil);
      LineTo(mc.Handle, 200, 210);
      EndPath(mc.Handle);
      RestoreDC(mc.Handle, -1);
      StrokePath(mc.Handle);
      BeginPath(mc.Handle);
      MoveToEx(mc.Handle, 20, 220, nil);
      LineTo(mc.Handle, 200, 220);
      SaveDC(mc.Handle);
      Clip(10, 10, 300, 300);
      RestoreDC(mc.Handle, -1);
      LineTo(mc.Handle, 200, 230);
      EndPath(mc.Handle);
      StrokePath(mc.Handle);
      Text(250, 'Path');
      BeginPath(mc.Handle); // SelectClipPath consumes the path
      MoveToEx(mc.Handle, 20, 260, nil);
      LineTo(mc.Handle, 200, 260);
      MoveToEx(mc.Handle, 20, 265, nil);
      EndPath(mc.Handle);
      SelectClipPath(mc.Handle, RGN_COPY);
      LineTo(mc.Handle, 200, 265); // after the path: a line of its own
      Clip(0, 0, 350, 350);
      Text(270, 'After');
      BeginPath(mc.Handle); // painted under the clip of StrokePath, as GDI
      MoveToEx(mc.Handle, 20, 290, nil);
      LineTo(mc.Handle, 200, 290);
      Clip(0, 0, 30, 350);
      EndPath(mc.Handle);
      StrokePath(mc.Handle);
    finally
      mc.Free;
    end;
    meta := RenderedEmf(mf, 0, 0, tcNeverClip);
    // tagged: a recorded path takes its /Artifact BMC along
    ms := TMemoryStream.Create;
    doc := TPdfDocumentGdi.Create;
    try
      doc.Info.CreationDate := GOLDEN_DATE;
      doc.Tagged := true;
      doc.AddPage;
      RenderMetaFile(doc.Canvas, mf, 1, 1, 0, 0, tpSetTextJustification,
        99, 101, tcNeverClip);
      doc.SaveToStream(ms, GOLDEN_DATE);
      FastSetRawByteString(pdf, ms.Memory, ms.Size);
      tagged := InflatePdf(NormalizePdf(pdf, err));
      CheckEqual(err, '', 'tagged normalized');
    finally
      doc.Free;
      ms.Free;
    end;
  finally
    mf.Free;
  end;
  // what is drawn in a path bracket but is no geometry goes to the page
  mf := TMetaFile.Create;
  bmp := TBitmap.Create;
  try
    mf.Width := 400;
    mf.Height := 400;
    bmp.PixelFormat := pf24bit;
    bmp.Width := 4;
    bmp.Height := 4;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      BeginPath(mc.Handle);
      Text(20, 'InPath');
      mc.Draw(10, 40, bmp);
      MoveToEx(mc.Handle, 20, 80, nil);
      LineTo(mc.Handle, 200, 80);
      SelectObject(mc.Handle, GetStockObject(BLACK_PEN)); // a pen of the bracket
      LineTo(mc.Handle, 200, 120);
      EndPath(mc.Handle);
      StrokePath(mc.Handle);
      BeginPath(mc.Handle); // a shape adds to the path, painted once
      Rectangle(mc.Handle, 250, 250, 300, 300);
      EndPath(mc.Handle);
      SelectObject(mc.Handle, GetStockObject(NULL_PEN));
      MoveToEx(mc.Handle, 20, 350, nil);
      LineTo(mc.Handle, 200, 350); // of a null pen: ended, not in the fill
      FillPath(mc.Handle);
    finally
      mc.Free;
    end;
    more := RenderedEmf(mf, 0, 0, tcNeverClip);
  finally
    bmp.Free;
    mf.Free;
  end;
  // the painting records as GDI paints: fill mode, closed figures
  mf := TMetaFile.Create;
  try
    mf.Width := 400;
    mf.Height := 400;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      SetPolyFillMode(mc.Handle, ALTERNATE);
      SelectObject(mc.Handle, GetStockObject(NULL_PEN));
      SelectObject(mc.Handle, GetStockObject(NULL_BRUSH));
      pts[0].X := 20;
      pts[0].Y := 20;
      pts[1].X := 100;
      pts[1].Y := 20;
      pts[2].X := 60;
      pts[2].Y := 90;
      BeginPath(mc.Handle); // kept although neither pen nor brush shows it
      Polygon(mc.Handle, pts, 3);
      EndPath(mc.Handle);
      SelectObject(mc.Handle, GetStockObject(GRAY_BRUSH));
      FillPath(mc.Handle); // f* for ALTERNATE
      SelectObject(mc.Handle, GetStockObject(BLACK_PEN));
      BeginPath(mc.Handle); // an open triangle, closed by StrokeAndFillPath
      MoveToEx(mc.Handle, 20, 200, nil);
      LineTo(mc.Handle, 100, 200);
      LineTo(mc.Handle, 60, 290);
      Rectangle(mc.Handle, 150, 200, 200, 250); // a figure of its own
      EndPath(mc.Handle);
      StrokeAndFillPath(mc.Handle);
    finally
      mc.Free;
    end;
    fill := RenderedEmf(mf, 0, 0, tcNeverClip);
  finally
    mf.Free;
  end;
  // a metafile ending in a path never painted, then another one
  mf := TMetaFile.Create;
  mf2 := TMetaFile.Create;
  ms := TMemoryStream.Create;
  doc := TPdfDocumentGdi.Create;
  try
    mf.Width := 400;
    mf.Height := 400;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      BeginPath(mc.Handle);
      MoveToEx(mc.Handle, 20, 20, nil);
      LineTo(mc.Handle, 200, 20);
      EndPath(mc.Handle);
    finally
      mc.Free;
    end;
    mf2.Width := 400;
    mf2.Height := 400;
    mc := TMetaFileCanvas.Create(mf2, 0);
    try
      MoveToEx(mc.Handle, 20, 40, nil);
      LineTo(mc.Handle, 200, 40);
    finally
      mc.Free;
    end;
    doc.Info.CreationDate := GOLDEN_DATE;
    doc.EmbeddedTTF := false;
    doc.StandardFontsReplace := true;
    doc.AddPage;
    RenderMetaFile(doc.Canvas, mf);
    RenderMetaFile(doc.Canvas, mf2);
    doc.SaveToStream(ms, GOLDEN_DATE);
    FastSetRawByteString(pdf, ms.Memory, ms.Size);
    two := InflatePdf(NormalizePdf(pdf, err));
    CheckEqual(err, '', 'two metafiles normalized');
  finally
    doc.Free;
    ms.Free;
    mf2.Free;
    mf.Free;
  end;
  CheckEqual(CountOccurrences('q'#10, txt), CountOccurrences('Q'#10, txt),
    'q and Q balanced');
  Check(OperandsBefore(txt, '(Inner)', ' re') <>
    OperandsBefore(txt, '(Outer)', ' re'), 'the inner clip');
  CheckEqual(OperandsBefore(txt, '(Back)', ' re'),
    OperandsBefore(txt, '(Outer)', ' re'), 'the outer clip restored');
  Check(PosBefore(txt, '(Pen)', ' RG'#10) > PosBefore(txt, '(Pen)', #10'Q'#10),
    'the pen colour after Q');
  Check(PosBefore(txt, '(Pen)', ' w'#10) > PosBefore(txt, '(Pen)', #10'Q'#10),
    'the pen width after Q');
  Check(PosBefore(txt, '(Pen)', ' d'#10) > PosBefore(txt, '(Pen)', #10'Q'#10),
    'the pen dash after Q');
  CheckEqual(CountOccurrences('q'#10, meta), CountOccurrences('Q'#10, meta),
    'q and Q balanced with SetMetaRgn');
  CheckEqual(OpenBefore(meta, '(Meta)'), 3, 'the meta region kept');
  CheckEqual(OpenBefore(meta, '(Free)'), 1, 'the meta region restored');
  Check(ValidPaths(meta), 'valid paths');
  CheckEqual(CountOccurrences(' l'#10, meta), 6, 'every segment kept');
  Check((PosEx('0 842 22.5 -262.5 re', meta) > 0) and
        (PosEx('0 842 22.5 -262.5 re', meta) < PosEx('15 624.5 m', meta)),
    'the path under the clip of its painting');
  CheckEqual(CountOccurrences('BMC'#10, tagged) + CountOccurrences(' BDC'#10, tagged),
    CountOccurrences('EMC'#10, tagged), 'marked content balanced');
  Check(ValidPaths(tagged), 'valid tagged paths');
  Check(PosEx('(InPath)', more) > 0, 'text in a path');
  Check(PosEx(' Do'#10, more) > 0, 'a bitmap in a path');
  Check(ValidPaths(more), 'valid paths with text and bitmap');
  CheckEqual(CountOccurrences('S'#10, more), 1, 'the path stroked once');
  CheckEqual(CountOccurrences(#10'B'#10, more) + CountOccurrences(#10'f'#10, more) +
    CountOccurrences(#10'B*'#10, more) + CountOccurrences(#10'f*'#10, more), 1,
    'the shape painted once');
  Check(PosEx('75 827 l'#10, fill) > 0, 'a polygon of no pen nor brush kept');
  CheckEqual(CountOccurrences(#10'f*'#10, fill), 1, 'FillPath in ALTERNATE mode');
  i := PosEx(' re'#10, fill);
  while (i > 1) and
        (fill[i - 1] <> #10) do
    dec(i);
  Check((i > 2) and
        (copy(fill, i - 2, 2) = 'h'#10), 'StrokeAndFillPath closes the figure');
  Check(PosBefore(meta, '(After)', ' re'#10) > PosBefore(meta, '(After)', ' l'#10),
    'a clip after SelectClipPath');
  Check(PosEx(' l'#10'S'#10, two) > 0, 'a line after a path never painted');
end;

procedure TPdfImageGoldenTests.MetaFileUnderlineClipped;
var
  mf: TMetaFile;
  mc: TMetaFileCanvas;
  font: HFONT;
  pen: HPEN;
  r: Windows.TRect;
  s: WideString;
  txt: RawUtf8;
begin
  { the Q after a clipped text forgot only the fill colour, while its
    underline had set the pen and then the one of before again: a line of
    that pen kept the width of before the q }
  mf := TMetaFile.Create;
  try
    mf.Width := 400;
    mf.Height := 400;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      pen := CreatePen(PS_SOLID, 1, 0); // of a width: NeedPen caches it
      SelectObject(mc.Handle, pen);
      font := CreateFontW(-20, 0, 0, 0, FW_NORMAL, 0, 1, 0, DEFAULT_CHARSET,
        0, 0, 0, 0, 'Arial');
      SelectObject(mc.Handle, font);
      SetTextColor(mc.Handle, RGB(255, 0, 0));
      r.Left := 10;
      r.Top := 10;
      r.Right := 300;
      r.Bottom := 60;
      s := 'Under';
      ExtTextOutW(mc.Handle, 10, 10, ETO_CLIPPED, @r, pointer(s), length(s), nil);
      MoveToEx(mc.Handle, 20, 200, nil); // the pen of before the text
      LineTo(mc.Handle, 200, 200);
      s := 'End';
      TextOutW(mc.Handle, 10, 300, pointer(s), length(s));
      SelectObject(mc.Handle, GetStockObject(SYSTEM_FONT));
      SelectObject(mc.Handle, GetStockObject(BLACK_PEN));
      DeleteObject(font);
      DeleteObject(pen);
    finally
      mc.Free;
    end;
    txt := RenderedEmf(mf);
  finally
    mf.Free;
  end;
  Check(PosEx('(Under)', txt) > 0, 'the text');
  Check(PosBefore(txt, '(End)', ' w'#10) > PosBefore(txt, '(End)', #10'Q'#10),
    'the pen width after the Q of the text');
end;

procedure TPdfImageGoldenTests.MetaFileNullPenLines;
var
  mf: TMetaFile;
  mc: TMetaFileCanvas;
  pen: HPEN;
  txt, two: RawUtf8;
begin
  { GDI draws no line of a null pen: its m l and the ArcTo stayed open, the
    next shape stroked them in the colour of before, and the Arc was
    stroked at once; a line of a pen is stroked at once, yet the next shape
    wrote a lone S }
  mf := TMetaFile.Create;
  try
    mf.Width := 400;
    mf.Height := 400;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      SelectObject(mc.Handle, GetStockObject(NULL_PEN));
      MoveToEx(mc.Handle, 20, 20, nil);
      LineTo(mc.Handle, 200, 20);
      ArcTo(mc.Handle, 20, 40, 120, 140, 120, 90, 20, 90);
      Arc(mc.Handle, 150, 40, 250, 140, 250, 90, 150, 90);
      SelectObject(mc.Handle, GetStockObject(GRAY_BRUSH));
      Rectangle(mc.Handle, 250, 250, 300, 300);
    finally
      mc.Free;
    end;
    txt := RenderedEmf(mf, 0, 0, tcNeverClip);
  finally
    mf.Free;
  end;
  mf := TMetaFile.Create;
  try
    mf.Width := 400;
    mf.Height := 400;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      pen := CreatePen(PS_SOLID, 1, 0);
      SelectObject(mc.Handle, pen);
      MoveToEx(mc.Handle, 20, 20, nil);
      LineTo(mc.Handle, 200, 20);
      SelectObject(mc.Handle, GetStockObject(GRAY_BRUSH));
      Rectangle(mc.Handle, 250, 250, 300, 300);
      SelectObject(mc.Handle, GetStockObject(BLACK_PEN));
      DeleteObject(pen);
    finally
      mc.Free;
    end;
    two := RenderedEmf(mf, 0, 0, tcNeverClip);
  finally
    mf.Free;
  end;
  CheckEqual(CountOccurrences(#10'S'#10, txt), 0, 'a null pen strokes nothing');
  Check(ValidPaths(txt), 'valid paths of a null pen');
  Check((PosBefore(txt, #10'f'#10, ' l'#10) > 0) and
        (PosBefore(txt, #10'f'#10, ' l'#10) < PosBefore(txt, #10'f'#10, #10'n'#10)),
    'the line ended before the shape');
  Check((PosBefore(txt, #10'f'#10, ' c'#10) > 0) and
        (PosBefore(txt, #10'f'#10, ' c'#10) < PosBefore(txt, #10'f'#10, #10'n'#10)),
    'the arcs ended before the shape');
  CheckEqual(CountOccurrences(#10'S'#10, two), 1, 'the line stroked once');
  Check(ValidPaths(two), 'no stroke left pending for the shape');
end;

// the content of a metafile of the lines of LineAfterEndedPath, case Kind
function LineAfterEndedPathEmf(Kind: integer): RawUtf8;
var
  mf: TMetaFile;
  mc: TMetaFileCanvas;
  pen: HPEN;
  rgn: HRGN;
  pts: array[0..3] of Windows.TPoint;
  counts: array[0..1] of DWORD;
begin
  pts[0].X := 20;
  pts[0].Y := 200;
  pts[1].X := 90;
  pts[1].Y := 250;
  pts[2].X := 150;
  pts[2].Y := 200;
  pts[3].X := 220;
  pts[3].Y := 250;
  counts[0] := 2;
  counts[1] := 2;
  mf := TMetaFile.Create;
  try
    mf.Width := 400;
    mf.Height := 400;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      pen := CreatePen(PS_SOLID, 1, 0);
      SelectObject(mc.Handle, pen);
      case Kind of
        0, 1: // PolylineTo alone, of a pen or of a null pen
          begin
            if Kind = 1 then
              SelectObject(mc.Handle, GetStockObject(NULL_PEN));
            MoveToEx(mc.Handle, 20, 60, nil);
            PolylineTo(mc.Handle, PPoint(@pts)^, 2);
          end;
        2: // a polyline of a null pen ends with n
          begin
            SelectObject(mc.Handle, GetStockObject(NULL_PEN));
            Polyline(mc.Handle, PPoint(@pts)^, 2);
            SelectObject(mc.Handle, pen);
          end;
        3: // FillRgn
          begin
            rgn := CreateRectRgn(250, 250, 300, 300);
            FillRgn(mc.Handle, rgn, GetStockObject(GRAY_BRUSH));
            DeleteObject(rgn);
          end;
        4: // PolyPolyline
          PolyPolyline(mc.Handle, PPoint(@pts)^, PDWORD(@counts)^, 2);
        5: // PolylineTo within a path, painted by StrokePath
          begin
            BeginPath(mc.Handle);
            MoveToEx(mc.Handle, 20, 60, nil);
            PolylineTo(mc.Handle, PPoint(@pts)^, 2);
            EndPath(mc.Handle);
            StrokePath(mc.Handle);
          end;
      end;
      if Kind in [2..4] then
      begin
        MoveToEx(mc.Handle, 20, 100, nil); // the line after it, nothing else
        LineTo(mc.Handle, 300, 100);
      end;
      SelectObject(mc.Handle, GetStockObject(BLACK_PEN));
      DeleteObject(pen);
    finally
      mc.Free;
    end;
    result := RenderedEmf(mf, 0, 0, tcNeverClip);
  finally
    mf.Free;
  end;
end;

// a line drawn between EndPath and StrokePath, with no MoveTo after the
// path: Kind 0 after a shape, 1 after a MoveTo inside the path
function LineAfterPathBracketEmf(Kind: integer): RawUtf8;
var
  mf: TMetaFile;
  mc: TMetaFileCanvas;
begin
  mf := TMetaFile.Create;
  try
    mf.Width := 400;
    mf.Height := 400;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      SelectObject(mc.Handle, GetStockObject(BLACK_PEN));
      MoveToEx(mc.Handle, 20, 20, nil);
      BeginPath(mc.Handle);
      if Kind = 0 then
        Rectangle(mc.Handle, 250, 250, 300, 300)
      else
      begin
        MoveToEx(mc.Handle, 10, 10, nil);
        LineTo(mc.Handle, 50, 10);
        MoveToEx(mc.Handle, 20, 150, nil);
      end;
      EndPath(mc.Handle);
      LineTo(mc.Handle, 200, 350);
      StrokePath(mc.Handle);
    finally
      mc.Free;
    end;
    result := RenderedEmf(mf, 0, 0, tcNeverClip);
  finally
    mf.Free;
  end;
end;

// MoveToEx(10,10), a record of Kind (0 Polyline, 1 Polygon, 2 PolyBezier,
// 3 PolyPolyline, 4 PolyPolygon, 5 SetPixelV, 6 Polyline beyond 16 bits),
// then LineTo(10,50); Records32 counts the EMR_POLYLINE records
function PositionAfterPolyEmf(Kind: integer; out Records32: integer): RawUtf8;
var
  mf: TMetaFile;
  mc: TMetaFileCanvas;
  pts: array[0..3] of Windows.TPoint;
  counts: array[0..1] of DWORD;
begin
  pts[0].X := 100;
  pts[0].Y := 100;
  pts[1].X := 150;
  pts[1].Y := 50;
  pts[2].X := 200;
  pts[2].Y := 150;
  pts[3].X := 250;
  pts[3].Y := 100;
  counts[0] := 2;
  counts[1] := 2;
  mf := TMetaFile.Create;
  try
    mf.Width := 400;
    mf.Height := 400;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      SelectObject(mc.Handle, GetStockObject(BLACK_PEN));
      MoveToEx(mc.Handle, 10, 10, nil);
      case Kind of
        0:
          Polyline(mc.Handle, PPoint(@pts)^, 4);
        1:
          Polygon(mc.Handle, PPoint(@pts)^, 4);
        2:
          PolyBezier(mc.Handle, PPoint(@pts)^, 4);
        3:
          PolyPolyline(mc.Handle, PPoint(@pts)^, PDWORD(@counts)^, 2);
        4:
          PolyPolygon(mc.Handle, PPoint(@pts)^, PInteger(@counts)^, 2);
        5:
          SetPixelV(mc.Handle, 30, 30, 0);
        6:
          begin
            pts[3].X := 40000; // a coordinate beyond 16 bits
            Polyline(mc.Handle, PPoint(@pts)^, 4);
          end;
      end;
      LineTo(mc.Handle, 10, 50);
    finally
      mc.Free;
    end;
    Records32 := length(EmfRecords(EmfBytes(mf), EMR_POLYLINE));
    result := RenderedEmf(mf, 0, 0, tcNeverClip);
  finally
    mf.Free;
  end;
end;

// the first two operands of the line of Txt that ends at the #10 at P
procedure LineOperands(const Txt: RawUtf8; P: PtrInt; out X, Y: double);
var
  r: PtrInt;
  line: RawUtf8;
begin
  r := P;
  while (r > 1) and
        (Txt[r - 1] <> #10) do
    dec(r);
  line := copy(Txt, r, P - r);
  X := GetExtended(pointer(GetCsvItem(pointer(line), 0, ' ')));
  Y := GetExtended(pointer(GetCsvItem(pointer(line), 1, ' ')));
end;

procedure TPdfImageGoldenTests.MetaFileCurrentPositionAfterPoly;
const
  WHAT: array[0..6] of RawUtf8 = (
    'Polyline', 'Polygon', 'PolyBezier', 'PolyPolyline', 'PolyPolygon',
    'SetPixelV', 'Polyline of 32-bit points');
var
  k, n32: integer;
  txt: RawUtf8;
  p, q: PtrInt;
  mx, my, lx, ly: double;
begin
  for k := 0 to high(WHAT) do
  begin
    txt := PositionAfterPolyEmf(k, n32);
    Check(txt <> '', Utf8ToString(WHAT[k]));
    if k = 6 then
      CheckEqual(n32, 1, 'recorded as EMR_POLYLINE');
    // the LineTo is the last l; the line before it is its own m
    p := 0;
    q := PosEx(' l'#10, txt);
    while q > 0 do
    begin
      p := q;
      q := PosEx(' l'#10, txt, q + 1);
    end;
    Check(p > 0, Utf8ToString(WHAT[k]));
    if p = 0 then
      continue;
    LineOperands(txt, p + 2, lx, ly);
    while (p > 1) and
          (txt[p - 1] <> #10) do
      dec(p);
    dec(p); // the #10 ending the line before
    Check((txt[p - 1] = 'm') and
          (txt[p - 2] = ' '), Utf8ToString(WHAT[k]));
    LineOperands(txt, p, mx, my);
    // from (10,10) to (10,50) px: x 7.5 pt, 30 pt between both y
    CheckSame(mx, 7.5, 0.01, Utf8ToString(WHAT[k]));
    CheckSame(my - ly, 30, 0.01, Utf8ToString(WHAT[k]));
  end;
end;

// one signature for every compiler: the windows units differ
function GdiPolyDraw(DC: HDC; Points, Types: pointer; Count: integer): BOOL;
  stdcall; external 'gdi32.dll' name 'PolyDraw';

// MoveToEx(10,10), then a PolyDraw of two lines (Kind 0), one bezier
// (Kind 1), two lines closing the figure (Kind 2) or two lines with a
// coordinate beyond 16 bits (Kind 3) from there, outside a path;
// Records32 counts the EMR_POLYDRAW records
function PolyDrawEmf(Kind: integer; out Records32: integer): RawUtf8;
var
  mf: TMetaFile;
  mc: TMetaFileCanvas;
  pts: array[0..2] of Windows.TPoint;
  types: array[0..2] of byte;
  n: integer;
begin
  pts[0].X := 50;
  pts[0].Y := 10;
  pts[1].X := 50;
  pts[1].Y := 50;
  pts[2].X := 90;
  pts[2].Y := 90;
  if Kind <> 1 then
  begin
    types[0] := PT_LINETO;
    types[1] := PT_LINETO;
    if Kind = 2 then
      types[1] := PT_LINETO or PT_CLOSEFIGURE;
    if Kind = 3 then
      pts[1].X := 40000;
    n := 2;
  end
  else
  begin
    types[0] := PT_BEZIERTO;
    types[1] := PT_BEZIERTO;
    types[2] := PT_BEZIERTO;
    n := 3;
  end;
  mf := TMetaFile.Create;
  try
    mf.Width := 400;
    mf.Height := 400;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      SelectObject(mc.Handle, GetStockObject(BLACK_PEN));
      MoveToEx(mc.Handle, 10, 10, nil);
      GdiPolyDraw(mc.Handle, @pts, @types, n);
    finally
      mc.Free;
    end;
    Records32 := length(EmfRecords(EmfBytes(mf), R_POLYDRAW));
    result := RenderedEmf(mf, 0, 0, tcNeverClip);
  finally
    mf.Free;
  end;
end;

procedure TPdfImageGoldenTests.MetaFilePolyDraw;
const
  OP: array[0..3] of RawUtf8 = (' l'#10, ' c'#10, ' l'#10, ' l'#10);
var
  k, n32: integer;
  txt: RawUtf8;
  p: PtrInt;
  mx, my: double;
begin
  for k := 0 to 3 do
  begin
    txt := PolyDrawEmf(k, n32);
    if k = 3 then
      CheckEqual(n32, 1, 'EMR_POLYDRAW');
    if k = 2 then
      Check(PosEx(' l'#10'h'#10, txt) > 0, 'the figure closed with h');
    Check(txt <> '', 'rendered');
    Check(ValidPaths(txt), 'no l or c without a current point');
    // the line before the first segment: the m at (10,10) px
    p := PosEx(OP[k], txt);
    Check(p > 0, 'drawn');
    if p = 0 then
      continue;
    while (p > 1) and
          (txt[p - 1] <> #10) do
      dec(p);
    dec(p);
    Check((txt[p - 1] = 'm') and
          (txt[p - 2] = ' '), 'an m before it');
    LineOperands(txt, p, mx, my);
    CheckSame(mx, 7.5, 0.01, 'from x = 10 px');
  end;
end;

procedure TPdfImageGoldenTests.MetaFileSetPixelWidth0Pen;
var
  mf: TMetaFile;
  mc: TMetaFileCanvas;
  pen: HPEN;
  txt, w: RawUtf8;
begin
  mf := TMetaFile.Create;
  try
    mf.Width := 400;
    mf.Height := 400;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      pen := CreatePen(PS_SOLID, 0, 0);
      SelectObject(mc.Handle, pen);
      SetPixelV(mc.Handle, 10, 10, 0);
      MoveToEx(mc.Handle, 20, 20, nil);
      LineTo(mc.Handle, 200, 20);
      SelectObject(mc.Handle, GetStockObject(BLACK_PEN));
      DeleteObject(pen);
    finally
      mc.Free;
    end;
    txt := RenderedEmf(mf, 0, 0, tcNeverClip);
  finally
    mf.Free;
  end;
  Check(txt <> '', 'rendered');
  // the width the line is stroked with: the last w of the page
  w := OperandsBefore(txt + '#end', '#end', ' w');
  Check(w <> '', 'a width written');
  Check(w <> '0', 'not 0 w');
  CheckSame(GetExtended(pointer(w)), 0.75, 0.01, 'one pixel');
end;

procedure TPdfImageGoldenTests.MetaFileNegativeScalePen;
var
  mf: TMetaFile;
  mc: TMetaFileCanvas;
  pen: HPEN;
  txt, line: RawUtf8;
  p: PUtf8Char;
  negative: boolean;
begin
  mf := TMetaFile.Create;
  try
    mf.Width := 400;
    mf.Height := 400;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      pen := CreatePen(PS_SOLID, 2, 0);
      SelectObject(mc.Handle, pen);
      SelectObject(mc.Handle, GetStockObject(NULL_BRUSH));
      Rectangle(mc.Handle, 20, 20, 120, 120);
      SelectObject(mc.Handle, GetStockObject(BLACK_PEN));
      DeleteObject(pen);
      pen := CreatePen(PS_SOLID, 0, 0);
      SelectObject(mc.Handle, pen);
      SetPixelV(mc.Handle, 200, 200, 0);
      MoveToEx(mc.Handle, 20, 200, nil);
      LineTo(mc.Handle, 150, 200);
      SelectObject(mc.Handle, GetStockObject(BLACK_PEN));
      DeleteObject(pen);
    finally
      mc.Free;
    end;
    txt := RenderedEmf(mf, 0, 0, tcAlwaysClip, -1, -1);
  finally
    mf.Free;
  end;
  Check(txt <> '', 'rendered');
  CheckEqual(OperandsBefore(txt, ' re', ' w'), '1.5', 'the 2 px pen');
  CheckEqual(OperandsBefore(txt + '#end', '#end', ' w'), '0.75',
    'the pen of width 0');
  // the pixel and the pen of width 0: no w operand below 0
  negative := false;
  p := pointer(txt);
  while p <> nil do
  begin
    line := GetNextLine(p, p);
    if (length(line) > 2) and
       (line[1] = '-') and
       (copy(line, length(line) - 1, 2) = ' w') then
      negative := true;
  end;
  Check(not negative, 'no negative w');
end;

// 'ABC' by ExtTextOutW at (10,10) with the advances Dx - x,y pairs with
// ETO_PDY - rendered with Positioning
function PdyEmf(const Dx: array of integer; Options: cardinal;
  Positioning: TPdfCanvasRenderMetaFileTextPositioning): RawUtf8;
const
  ABC: array[0..2] of WideChar = ('A', 'B', 'C');
var
  mf: TMetaFile;
  mc: TMetaFileCanvas;
begin
  mf := TMetaFile.Create;
  try
    mf.Width := 400;
    mf.Height := 400;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      SetBkMode(mc.Handle, TRANSPARENT);
      ExtTextOutW(mc.Handle, 10, 10, Options, nil, @ABC, 3, @Dx[0]);
    finally
      mc.Free;
    end;
    result := RenderedEmf(mf, 0, 0, tcNeverClip, 1, 1, Positioning);
  finally
    mf.Free;
  end;
end;

procedure TPdfImageGoldenTests.MetaFileTextPdy;
const
  PDY = $2000; // ETO_PDY
var
  txt, ref, line: RawUtf8;
  p: PUtf8Char;
  xs: array of double;
begin
  // exact positions: the x advances step the glyphs, 20 px = 15 pt each
  txt := PdyEmf([20, 0, 20, 0, 20, 0], PDY, tpExactTextCharacterPositining);
  Check(txt <> '', 'rendered');
  p := pointer(txt);
  while p <> nil do
  begin
    line := GetNextLine(p, p);
    if (length(line) > 3) and
       (copy(line, length(line) - 2, 3) = ' Td') then
    begin
      SetLength(xs, length(xs) + 1);
      xs[high(xs)] := GetExtended(pointer(GetCsvItem(pointer(line), 0, ' ')));
    end;
  end;
  CheckEqual(length(xs), 3, 'one Td per glyph');
  if length(xs) = 3 then
  begin
    CheckSame(xs[1] - xs[0], 15, 0.01, 'the second glyph');
    CheckSame(xs[2] - xs[0], 30, 0.01, 'the third glyph');
  end
  else
  begin
    Check(false, 'the second glyph');
    Check(false, 'the third glyph');
  end;
  // the text's width from the x advances: the scaling of the same advances
  // without ETO_PDY, whatever the y advances
  // (the first Tz: the last one sets 100 back)
  ref := PdyEmf([20, 20, 20], 0, tpSetTextJustification);
  Check((OperandsBefore(ref, ' Tz', ' Tz') <> '') and
        (OperandsBefore(ref, ' Tz', ' Tz') <> '100'), 'a scaling to compare');
  txt := PdyEmf([20, 30, 20, 0, 20, 0], PDY, tpSetTextJustification);
  CheckEqual(OperandsBefore(txt, ' Tz', ' Tz'),
    OperandsBefore(ref, ' Tz', ' Tz'), 'the horizontal scaling');
  txt := PdyEmf([20, 30, 20, 0, 20, 0], PDY, tpExactTextCharacterPositining);
  CheckEqual(OperandsBefore(txt, ' Tz', ' Tz'),
    OperandsBefore(ref, ' Tz', ' Tz'), 'exact positions given up');
end;

procedure TPdfImageGoldenTests.MetaFileOpaqueBackground;
const
  W8: array[0..7] of WideChar = ('W', 'W', 'W', 'W', 'W', 'W', 'W', 'W');
var
  mf: TMetaFile;
  mc: TMetaFileCanvas;
  brush: HBRUSH;
  r1, r2: Windows.TRect;
  txt: RawUtf8;
begin
  mf := TMetaFile.Create;
  try
    mf.Width := 400;
    mf.Height := 400;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      brush := CreateSolidBrush($0000FF); // red
      SelectObject(mc.Handle, brush);
      SetBkColor(mc.Handle, $FF0000); // blue
      SetBkMode(mc.Handle, TRANSPARENT);
      SetRect(r1, 10, 10, 30, 40);
      ExtTextOutW(mc.Handle, 10, 10, ETO_OPAQUE, @r1, @W8, 8, nil);
      SetRect(r2, 100, 60, 140, 80);
      ExtTextOutW(mc.Handle, 100, 60, ETO_OPAQUE, @r2, nil, 0, nil);
      SelectObject(mc.Handle, GetStockObject(WHITE_BRUSH));
      DeleteObject(brush);
    finally
      mc.Free;
    end;
    txt := RenderedEmf(mf, 0, 0, tcClipReference);
  finally
    mf.Free;
  end;
  Check(txt <> '', 'rendered');
  Check(PosEx(#10'0 0 1 rg'#10, txt) > 0, 'filled in the background colour');
  Check(PosEx(#10'1 0 0 rg'#10, txt) = 0, 'not in the brush colour');
  Check(PosEx(#10'W'#10, txt) = 0, 'the text not clipped: no ETO_CLIPPED');
  // (10,10)-(30,40) and (100,60)-(140,80) px, each filled
  Check(PosEx(#10'7.5 812 15 22.5 re'#10'f'#10, txt) > 0, 'the text rectangle');
  Check(PosEx(#10'75 782 30 15 re'#10'f'#10, txt) > 0,
    'the rectangle with no characters');
  // ETO_CLIPPED text right-aligned in the OPAQUE mode: the background fills
  // the clip rectangle (50,100)-(130,130) px
  mf := TMetaFile.Create;
  try
    mf.Width := 400;
    mf.Height := 400;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      brush := CreateSolidBrush($FF0000);
      SelectObject(mc.Handle, brush);
      SetBkColor(mc.Handle, $FF0000);
      SetBkMode(mc.Handle, OPAQUE);
      SetTextAlign(mc.Handle, TA_RIGHT);
      SetRect(r1, 50, 100, 130, 130);
      ExtTextOutW(mc.Handle, 130, 100, ETO_CLIPPED, @r1, @W8, 2, nil);
      SelectObject(mc.Handle, GetStockObject(WHITE_BRUSH));
      DeleteObject(brush);
    finally
      mc.Free;
    end;
    txt := RenderedEmf(mf, 0, 0, tcClipReference);
  finally
    mf.Free;
  end;
  Check(PosEx(#10'37.5 744.5 60 22.5 re'#10'f'#10, txt) > 0,
    'the background of the clipped text');
end;

const
  ROP_CASES = 12;
  ROP_SIZE = 16; // of the image each case draws at 10, 10

// ROP_SIZE x ROP_SIZE: vertical bands of the four colours, as BGRX
procedure RopDib(DC: HDC; X: integer; C0, C1, C2, C3: cardinal; Rop: cardinal);
var
  bmi: TBitmapInfo;
  pix: array[0..ROP_SIZE * ROP_SIZE - 1] of cardinal;
  i: integer;
begin
  FillChar(bmi, SizeOf(bmi), 0);
  bmi.bmiHeader.biSize := SizeOf(bmi.bmiHeader);
  bmi.bmiHeader.biWidth := ROP_SIZE;
  bmi.bmiHeader.biHeight := ROP_SIZE;
  bmi.bmiHeader.biPlanes := 1;
  bmi.bmiHeader.biBitCount := 32;
  for i := 0 to high(pix) do
    case (i and (ROP_SIZE - 1)) shr 2 of
      0:
        pix[i] := C0;
      1:
        pix[i] := C1;
      2:
        pix[i] := C2;
    else
      pix[i] := C3;
    end;
  StretchDIBits(DC, X, 10, ROP_SIZE, ROP_SIZE, 0, 0, ROP_SIZE, ROP_SIZE,
    @pix, bmi, DIB_RGB_COLORS, Rop);
end;

// an icon with a colour bitmap and a 1-bit mask: GDI records it as two
// EMR_STRETCHBLT, SRCAND and SRCINVERT
procedure RopIcon(DC: HDC);
var
  info: TIconInfo;
  mask: array[0..ROP_SIZE - 1] of word;
  screen, mem: HDC;
  old: HGDIOBJ;
  icon: HICON;
  x, y: integer;
begin
  for y := 0 to high(mask) do
    mask[y] := $FF00; // the left byte 0: opaque, the right one clear
  FillChar(info, SizeOf(info), 0);
  info.fIcon := true;
  screen := GetDC(0);
  mem := CreateCompatibleDC(screen);
  info.hbmMask := CreateBitmap(ROP_SIZE, ROP_SIZE, 1, 1, @mask);
  info.hbmColor := CreateCompatibleBitmap(screen, ROP_SIZE, ROP_SIZE);
  old := SelectObject(mem, info.hbmColor);
  PatBlt(mem, 0, 0, ROP_SIZE, ROP_SIZE, BLACKNESS);
  for y := 0 to ROP_SIZE - 1 do
    for x := 0 to ROP_SIZE div 2 - 1 do
      if y < 4 then
        SetPixel(mem, x, y, clRed)
      else
        SetPixel(mem, x, y, clBlue);
  SelectObject(mem, old);
  icon := CreateIconIndirect(info);
  DrawIconEx(DC, 10, 10, icon, ROP_SIZE, ROP_SIZE, 0, 0, DI_NORMAL);
  DestroyIcon(icon);
  DeleteObject(info.hbmMask);
  DeleteObject(info.hbmColor);
  DeleteDC(mem);
  ReleaseDC(0, screen);
end;

// a 1-bit mask, then the colours, as a program draws a masked image
procedure RopMasked(DC: HDC);
var
  mask: array[0..ROP_SIZE - 1] of word;
  screen, mem: HDC;
  old: HGDIOBJ;
  bmp, color: HBITMAP;
  y: integer;
begin
  for y := 0 to high(mask) do
    mask[y] := $FF00; // the left byte 0: opaque, the right one clear
  screen := GetDC(0);
  mem := CreateCompatibleDC(screen);
  bmp := CreateBitmap(ROP_SIZE, ROP_SIZE, 1, 1, @mask);
  color := CreateCompatibleBitmap(screen, ROP_SIZE, ROP_SIZE);
  old := SelectObject(mem, bmp);
  BitBlt(DC, 10, 10, ROP_SIZE, ROP_SIZE, mem, 0, 0, SRCAND);
  SelectObject(mem, color);
  PatBlt(mem, 0, 0, ROP_SIZE, ROP_SIZE, BLACKNESS);
  for y := 0 to ROP_SIZE - 1 do
    SetPixel(mem, y shr 1, y, clRed);
  BitBlt(DC, 10, 10, ROP_SIZE, ROP_SIZE, mem, 0, 0, SRCPAINT);
  SelectObject(mem, old);
  DeleteObject(bmp);
  DeleteObject(color);
  DeleteDC(mem);
  ReleaseDC(0, screen);
end;

// not in the Windows unit of FPC
function GdiTransparentBlt(Dst: HDC; x, y, w, h: integer; Src: HDC;
  xs, ys, ws, hs: integer; Color: cardinal): LongBool; stdcall;
  external 'gdi32.dll' name 'GdiTransparentBlt';

// a part of a larger bitmap: GDI records it with a margin of other rows
procedure RopPart(DC: HDC; Kind: integer);
var
  screen, mem: HDC;
  old: HGDIOBJ;
  bmp: HBITMAP;
  x, y: integer;
begin
  screen := GetDC(0);
  mem := CreateCompatibleDC(screen);
  bmp := CreateCompatibleBitmap(screen, 40, 40);
  old := SelectObject(mem, bmp);
  for y := 0 to 39 do
    for x := 0 to 39 do
      SetPixel(mem, x, y, RGB(x * 6, y * 6, 128));
  case Kind of
    8:
      BitBlt(DC, 10, 10, ROP_SIZE, ROP_SIZE, mem, 5, 7, SRCCOPY);
    9:
      GdiTransparentBlt(DC, 10, 10, ROP_SIZE, ROP_SIZE, mem,
        5, 7, ROP_SIZE, ROP_SIZE, RGB(1, 2, 3));
    10:
      // a BLENDFUNCTION: AC_SRC_OVER with a constant alpha of 255
      GdiAlphaBlend(DC, 10, 10, ROP_SIZE, ROP_SIZE, mem,
        5, 7, ROP_SIZE, ROP_SIZE, $00FF0000);
    11: // two logical units a pixel in the source
      begin
        SetMapMode(mem, MM_ANISOTROPIC);
        SetWindowExtEx(mem, 2, 2, nil);
        SetViewportExtEx(mem, 1, 1, nil);
        BitBlt(DC, 10, 10, ROP_SIZE, ROP_SIZE, mem, 6, 10, SRCCOPY);
      end;
  end;
  SelectObject(mem, old);
  DeleteObject(bmp);
  DeleteDC(mem);
  ReleaseDC(0, screen);
end;

procedure RopCase(DC: HDC; Kind: integer);
begin
  case Kind of
    0:
      RopDib(DC, 10, $FF0000, $0000FF, 0, $FFFFFF, SRCAND);
    1:
      RopDib(DC, 10, $FF0000, $0000FF, 0, $FFFFFF, SRCPAINT);
    2:
      RopDib(DC, 10, $FF0000, $0000FF, 0, $FFFFFF, SRCINVERT);
    3: // a masked image, bands 3 and 4 clear
      begin
        RopDib(DC, 10, 0, 0, $FFFFFF, $FFFFFF, SRCAND);
        RopDib(DC, 10, $FF0000, $0000FF, 0, 0, SRCPAINT);
      end;
    4:
      RopMasked(DC);
    5: // case 3 with three operations
      begin
        RopDib(DC, 10, $FF0000, $0000FF, $00FF00, 0, SRCINVERT);
        RopDib(DC, 10, 0, 0, $FFFFFF, $FFFFFF, SRCAND);
        RopDib(DC, 10, $FF0000, $0000FF, $00FF00, 0, SRCINVERT);
      end;
    6:
      RopIcon(DC);
    7: // the mask lies elsewhere
      begin
        RopDib(DC, 40, 0, 0, $FFFFFF, $FFFFFF, SRCAND);
        RopDib(DC, 10, $FF0000, $0000FF, 0, 0, SRCINVERT);
      end;
    8..11:
      RopPart(DC, Kind);
  end;
end;

procedure TPdfImageGoldenTests.MetaFileBitmapRasterOps;
var
  mf: TMetaFile;
  mc: TMetaFileCanvas;
  bmp: TBitmap;
  expected: RawByteString;
  pixels: array[0..ROP_SIZE * ROP_SIZE * 3 - 1] of byte;
  txt: RawUtf8;
  kind, x, y: integer;
  c: cardinal;
  p, last: PtrInt;
begin
  for kind := 0 to ROP_CASES - 1 do
  begin
    // what GDI draws on a white page
    bmp := TBitmap.Create;
    try
      bmp.PixelFormat := pf24bit;
      bmp.Width := 100;
      bmp.Height := 100;
      PatBlt(bmp.Canvas.Handle, 0, 0, 100, 100, WHITENESS);
      RopCase(bmp.Canvas.Handle, kind);
      for y := 0 to ROP_SIZE - 1 do
        for x := 0 to ROP_SIZE - 1 do
        begin
          c := GetPixel(bmp.Canvas.Handle, 10 + x, 10 + y);
          pixels[(y * ROP_SIZE + x) * 3] := byte(c);
          pixels[(y * ROP_SIZE + x) * 3 + 1] := byte(c shr 8);
          pixels[(y * ROP_SIZE + x) * 3 + 2] := byte(c shr 16);
        end;
    finally
      bmp.Free;
    end;
    expected := BinaryOf(pixels);
    mf := TMetaFile.Create;
    try
      mf.Width := 100;
      mf.Height := 100;
      mc := TMetaFileCanvas.Create(mf, 0);
      try
        RopCase(mc.Handle, kind);
      finally
        mc.Free;
      end;
      txt := RenderedEmf(mf);
    finally
      mf.Free;
    end;
    // the last image lies on top
    last := 0;
    p := PosEx('/Subtype/Image', txt);
    while p > 0 do
    begin
      last := PosEx('stream'#10, txt, p);
      p := PosEx('/Subtype/Image', txt, last);
    end;
    Check((last > 0) and
          (copy(txt, last + 7, length(expected)) = expected),
      FormatString('raster operation case %', [kind]));
  end;
end;

procedure MaskBltCase(DC: HDC; Kind: integer);
const
  KEEP = $00AA0029; // the destination
var
  bits: array[0..19] of cardinal;
  screen, mem: HDC;
  old: HGDIOBJ;
  bmp, mask: HBITMAP;
  x, y: integer;
begin
  for y := 0 to high(bits) do
    if y < 6 then
      bits[y] := $000000FF // 8 pixels set
    else
      bits[y] := $0000F00F shl (y and 3);
  screen := GetDC(0);
  mem := CreateCompatibleDC(screen);
  bmp := CreateCompatibleBitmap(screen, 40, 40);
  mask := CreateBitmap(32, 20, 1, 1, @bits);
  old := SelectObject(mem, bmp);
  for y := 0 to 39 do
    for x := 0 to 39 do
      // $FEFEFE among them: no colour key may hide a pixel of the image
      if x = y then
        SetPixel(mem, x, y, $FEFEFE)
      else
        SetPixel(mem, x, y, RGB(x * 6, y * 6, 128));
  case Kind of
    0:
      MaskBlt(DC, 10, 10, ROP_SIZE, ROP_SIZE, mem, 5, 7, mask, 3, 2,
        MakeRop4(SRCCOPY, KEEP));
    1: // the order of the VCL
      MaskBlt(DC, 10, 10, ROP_SIZE, ROP_SIZE, mem, 0, 0, mask, 0, 0,
        MakeRop4(KEEP, SRCCOPY));
    2:
      MaskBlt(DC, 10, 10, ROP_SIZE, ROP_SIZE, mem, 5, 7, mask, 0, 0,
        MakeRop4(SRCCOPY, NOTSRCCOPY));
    3:
      MaskBlt(DC, 10, 10, ROP_SIZE, ROP_SIZE, mem, 5, 7, 0, 0, 0, SRCCOPY);
    4: // mirrored
      MaskBlt(DC, 25, 10, -ROP_SIZE, ROP_SIZE, mem, 20, 7, mask, 18, 2,
        MakeRop4(SRCCOPY, KEEP));
    5:
      MaskBlt(DC, 10, 25, ROP_SIZE, -ROP_SIZE, mem, 5, 22, mask, 3, 17,
        MakeRop4(SRCCOPY, KEEP));
  end;
  SelectObject(mem, old);
  DeleteObject(bmp);
  DeleteObject(mask);
  DeleteDC(mem);
  ReleaseDC(0, screen);
end;

procedure TPdfImageGoldenTests.MetaFileMaskBlt;
const
  PAGE = $00408020;
var
  mf: TMetaFile;
  mc: TMetaFileCanvas;
  bmp: TBitmap;
  brush: HBRUSH;
  txt: RawUtf8;
  wanted: array[0..ROP_SIZE - 1, 0..ROP_SIZE - 1] of cardinal;
  kind, x, y, i: integer;
  c, key: cardinal;
  p, data, keyed, wrong: PtrInt;
  r: windows.TRect;
begin
  for kind := 0 to 3 do
  begin
    bmp := TBitmap.Create;
    try
      bmp.PixelFormat := pf24bit;
      bmp.Width := 100;
      bmp.Height := 100;
      brush := CreateSolidBrush(PAGE);
      windows.SetRect(r, 0, 0, 100, 100);
      windows.FillRect(bmp.Canvas.Handle, r, brush);
      DeleteObject(brush);
      MaskBltCase(bmp.Canvas.Handle, kind);
      for y := 0 to ROP_SIZE - 1 do
        for x := 0 to ROP_SIZE - 1 do
          wanted[y, x] := GetPixel(bmp.Canvas.Handle, 10 + x, 10 + y);
    finally
      bmp.Free;
    end;
    mf := TMetaFile.Create;
    try
      mf.Width := 100;
      mf.Height := 100;
      mc := TMetaFileCanvas.Create(mf, 0);
      try
        MaskBltCase(mc.Handle, kind);
      finally
        mc.Free;
      end;
      txt := RenderedEmf(mf);
    finally
      mf.Free;
    end;
    p := PosEx('/Subtype/Image', txt);
    data := 0;
    if p > 0 then
      data := PosEx('stream'#10, txt, p) + 7;
    // /Mask [r r g g b b]
    key := $FFFFFFFF;
    p := PosEx('/Mask', txt);
    if (p > 0) and
       (p < data) then
    begin
      key := 0;
      for i := 0 to 5 do
      begin
        while not (txt[p] in ['0'..'9']) do
          inc(p);
        c := 0;
        while txt[p] in ['0'..'9'] do
        begin
          c := c * 10 + cardinal(ord(txt[p]) - ord('0'));
          inc(p);
        end;
        if not odd(i) then
          key := key or (c shl (i * 4));
      end;
    end;
    // the image over the page
    keyed := 0;
    wrong := 0;
    if data > 0 then
      for y := 0 to ROP_SIZE - 1 do
        for x := 0 to ROP_SIZE - 1 do
        begin
          c := ord(txt[data]) or (ord(txt[data + 1]) shl 8) or
            (ord(txt[data + 2]) shl 16);
          inc(data, 3);
          if c = key then
          begin
            inc(keyed);
            c := PAGE;
          end;
          if c <> wanted[y, x] then
            inc(wrong);
        end;
    Check((data > 0) and
          (wrong = 0) and
          ((keyed > 0) = (kind < 2)),
      FormatString('MaskBlt %: % wrong, % transparent', [kind, wrong, keyed]));
  end;
  // a mirrored one is not drawn, and does not stop the export
  for kind := 4 to 5 do
  begin
    mf := TMetaFile.Create;
    try
      mf.Width := 100;
      mf.Height := 100;
      mc := TMetaFileCanvas.Create(mf, 0);
      try
        MaskBltCase(mc.Handle, kind);
        windows.Rectangle(mc.Handle, 50, 50, 60, 60);
      finally
        mc.Free;
      end;
      try
        txt := RenderedEmf(mf);
      except
        on E: Exception do
          txt := '';
      end;
    finally
      mf.Free;
    end;
    Check((PosEx(' re'#10, txt) > 0) and
          (PosEx('/Subtype/Image', txt) = 0),
      FormatString('MaskBlt %: mirrored', [kind]));
  end;
end;

procedure TPdfImageGoldenTests.MetaFileBitmapPixels;
var
  mf: TMetaFile;
  mc: TMetaFileCanvas;
  bmp: TBitmap;
  bmi: TBitmapInfo;
  pix: array[0..15] of cardinal;
  row, expected: RawByteString;
  txt: RawUtf8;
  kind, i: integer;
  p: PtrInt;
begin
  // each row: two red, two blue pixels, as RGB
  row := BinaryOf([$FF, 0, 0, $FF, 0, 0, 0, 0, $FF, 0, 0, $FF]);
  expected := '';
  for i := 1 to 4 do
    Append(expected, row);
  for i := 0 to high(pix) do
    if i and 3 < 2 then
      pix[i] := $00FF0000 // BGRX
    else
      pix[i] := $000000FF;
  for kind := 0 to 1 do
  begin
    mf := TMetaFile.Create;
    try
      mf.Width := 100;
      mf.Height := 100;
      bmp := TBitmap.Create;
      try
        bmp.PixelFormat := pf24bit;
        bmp.Width := 4;
        bmp.Height := 4;
        for i := 0 to 15 do
          if i and 3 < 2 then
            bmp.Canvas.Pixels[i and 3, i shr 2] := clRed
          else
            bmp.Canvas.Pixels[i and 3, i shr 2] := clBlue;
        mc := TMetaFileCanvas.Create(mf, 0);
        try
          if kind = 0 then
          begin
            FillChar(bmi, SizeOf(bmi), 0);
            bmi.bmiHeader.biSize := SizeOf(bmi.bmiHeader);
            bmi.bmiHeader.biWidth := 4;
            bmi.bmiHeader.biHeight := 4;
            bmi.bmiHeader.biPlanes := 1;
            bmi.bmiHeader.biBitCount := 32;
            StretchDIBits(mc.Handle, 10, 10, 40, 40, 0, 0, 4, 4, @pix, bmi,
              DIB_RGB_COLORS, SRCCOPY);
          end
          else
            BitBlt(mc.Handle, 10, 10, 4, 4, bmp.Canvas.Handle, 0, 0, SRCCOPY);
        finally
          mc.Free;
        end;
      finally
        bmp.Free;
      end;
      txt := RenderedEmf(mf);
    finally
      mf.Free;
    end;
    p := PosEx('/Subtype/Image', txt);
    if p > 0 then
      p := PosEx('stream'#10, txt, p);
    if CheckFailed(p > 0, 'an image') then
      continue;
    Check(copy(txt, p + 7, length(expected)) = expected,
      'red and blue, not black');
  end;
end;

procedure TPdfImageGoldenTests.MetaFileStretchDIBitsPatCopy;
var
  mf: TMetaFile;
  mc: TMetaFileCanvas;
  brush: HBRUSH;
  bmi: TBitmapInfo;
  pix: array[0..15] of cardinal;
  txt: RawUtf8;
begin
  mf := TMetaFile.Create;
  try
    mf.Width := 200;
    mf.Height := 200;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      brush := CreateSolidBrush($0000FF); // red
      SelectObject(mc.Handle, brush);
      FillChar(bmi, SizeOf(bmi), 0);
      bmi.bmiHeader.biSize := SizeOf(bmi.bmiHeader);
      bmi.bmiHeader.biWidth := 4;
      bmi.bmiHeader.biHeight := 4;
      bmi.bmiHeader.biPlanes := 1;
      bmi.bmiHeader.biBitCount := 32;
      FillChar(pix, SizeOf(pix), 0);
      StretchDIBits(mc.Handle, 10, 10, 64, 64, 0, 0, 4, 4, @pix, bmi,
        DIB_RGB_COLORS, PATCOPY);
      SelectObject(mc.Handle, GetStockObject(WHITE_BRUSH));
      DeleteObject(brush);
    finally
      mc.Free;
    end;
    CheckEqual(length(EmfRecords(EmfBytes(mf), R_STRETCHDIBITS)), 1,
      'recorded as EMR_STRETCHDIBITS');
    txt := RenderedEmf(mf);
  finally
    mf.Free;
  end;
  Check(txt <> '', 'rendered');
  CheckEqual(CountOccurrences('/Subtype/Image', txt), 0, 'no image');
  Check(PosEx(#10'1 0 0 rg'#10, txt) > 0, 'in the brush colour');
  // (10,10)-(74,74) px
  Check(PosEx(#10'7.5 786.5 48 48 re'#10'f'#10, txt) > 0, 'the destination filled');
end;

procedure TPdfImageGoldenTests.MetaFileMalformedPolyCounts;
var
  mf: TMetaFile;
  mc: TMetaFileCanvas;
  pts: array[0..3] of Windows.TPoint;
  types: array[0..2] of byte;
  counts: array[0..1] of integer;
  bytes: RawByteString;
  recs: TIntegerDynArray;
  txt: RawUtf8;
  raised: boolean;
begin
  pts[0].X := 10;
  pts[0].Y := 10;
  pts[1].X := 50;
  pts[1].Y := 10;
  pts[2].X := 50;
  pts[2].Y := 50;
  pts[3].X := 10;
  pts[3].Y := 50;
  types[0] := PT_LINETO;
  types[1] := PT_LINETO;
  types[2] := PT_LINETO;
  counts[0] := 2;
  counts[1] := 2;
  txt := '';
  raised := false;
  mf := TMetaFile.Create;
  try
    mf.Width := 400;
    mf.Height := 400;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      SelectObject(mc.Handle, GetStockObject(BLACK_PEN));
      SelectObject(mc.Handle, GetStockObject(NULL_BRUSH));
      Polygon(mc.Handle, pts, 3);
      PolyPolygon(mc.Handle, pts, counts, 2);
      PolyBezier(mc.Handle, pts, 4);
      MoveToEx(mc.Handle, 10, 10, nil);
      GdiPolyDraw(mc.Handle, @pts, @types, 3);
      Rectangle(mc.Handle, 100, 100, 150, 150); // drawn after them
    finally
      mc.Free;
    end;
    bytes := EmfBytes(mf);
    // the counts after EMR and rclBounds (24 bytes)
    recs := EmfRecords(bytes, R_POLYGON16);
    if CheckEqual(length(recs), 1, 'EMR_POLYGON16') then
      PCardinal(@PByteArray(bytes)[recs[0] + 24])^ := 100000000;
    recs := EmfRecords(bytes, R_POLYPOLYGON16);
    if CheckEqual(length(recs), 1, 'EMR_POLYPOLYGON16') then
      PCardinal(@PByteArray(bytes)[recs[0] + 32])^ := $7FFFFFFF; // aPolyCounts[0]
    recs := EmfRecords(bytes, R_POLYBEZIER16);
    if CheckEqual(length(recs), 1, 'EMR_POLYBEZIER16') then
      PCardinal(@PByteArray(bytes)[recs[0] + 24])^ := 3; // not 3n+1
    recs := EmfRecords(bytes, R_POLYDRAW16);
    if CheckEqual(length(recs), 1, 'EMR_POLYDRAW16') then
      PCardinal(@PByteArray(bytes)[recs[0] + 24])^ := 100000000;
    mf.Handle := SetEnhMetaFileBits(length(bytes), pointer(bytes));
    try
      txt := RenderedEmf(mf);
    except
      raised := true;
    end;
  finally
    mf.Free;
  end;
  Check(not raised, 'rendered without an exception');
  Check(PosEx(' l'#10, txt) = 0, 'no line of the skipped records');
  Check(PosEx(' c'#10, txt) = 0, 'no curve of the skipped records');
  Check(PosEx(' re'#10, txt) > 0, 'the rectangle after them drawn');
end;

// a 4x4 bitmap by StretchDIBits (Kind 0) or BitBlt (Kind 1), the record
// patched by Patch: its offBmiSrc moved far (0) or its DIB header made
// 64x64 for the 4x4 bits (1); the rendered page, '' when it raised
function BitmapRecordEmf(Kind, Patch: integer; out Raised: boolean): RawUtf8;
var
  mf: TMetaFile;
  mc: TMetaFileCanvas;
  bmi: TBitmapInfo;
  pix: array[0..15] of cardinal;
  bmp: TBitmap;
  bytes: RawByteString;
  recs: TIntegerDynArray;
  rec: PAnsiChar;
  offbmi: PCardinal;
begin
  result := '';
  Raised := false;
  mf := TMetaFile.Create;
  try
    mf.Width := 200;
    mf.Height := 200;
    bmp := TBitmap.Create;
    try
      bmp.PixelFormat := pf24bit;
      bmp.Width := 4;
      bmp.Height := 4;
      bmp.Canvas.Brush.Color := clRed;
      bmp.Canvas.Pixels[0, 0] := clRed;
      mc := TMetaFileCanvas.Create(mf, 0);
      try
        if Kind = 0 then
        begin
          FillChar(bmi, SizeOf(bmi), 0);
          bmi.bmiHeader.biSize := SizeOf(bmi.bmiHeader);
          bmi.bmiHeader.biWidth := 4;
          bmi.bmiHeader.biHeight := 4;
          bmi.bmiHeader.biPlanes := 1;
          bmi.bmiHeader.biBitCount := 32;
          FillChar(pix, SizeOf(pix), $80);
          StretchDIBits(mc.Handle, 10, 10, 40, 40, 0, 0, 4, 4, @pix, bmi,
            DIB_RGB_COLORS, SRCCOPY);
        end
        else
          BitBlt(mc.Handle, 10, 10, 4, 4, bmp.Canvas.Handle, 0, 0, SRCCOPY);
      finally
        mc.Free;
      end;
    finally
      bmp.Free;
    end;
    bytes := EmfBytes(mf);
    if Kind = 0 then
      recs := EmfRecords(bytes, R_STRETCHDIBITS)
    else
      recs := EmfRecords(bytes, R_BITBLT);
    if length(recs) <> 1 then
      exit;
    UniqueRawUtf8(RawUtf8(bytes));
    rec := @PByteArray(bytes)[recs[0]];
    if Kind = 0 then
      offbmi := @PEMRStretchDIBits(rec)^.offBmiSrc
    else
      offbmi := @PEMRBitBlt(rec)^.offBmiSrc;
    if Patch = 0 then
      offbmi^ := $7FFFFFF0
    else
    begin
      PBitmapInfoHeader(rec + offbmi^)^.biWidth := 64;
      PBitmapInfoHeader(rec + offbmi^)^.biHeight := 64;
    end;
    mf.Handle := SetEnhMetaFileBits(length(bytes), pointer(bytes));
    try
      result := RenderedEmf(mf);
    except
      Raised := true;
    end;
  finally
    mf.Free;
  end;
end;

procedure TPdfImageGoldenTests.MetaFileBitmapOutsideRecord;
var
  kind, patch: integer;
  raised: boolean;
  txt: RawUtf8;
begin
  for kind := 0 to 1 do
    for patch := 0 to 1 do
    begin
      txt := BitmapRecordEmf(kind, patch, raised);
      Check(not raised, 'no exception');
      Check(txt <> '', 'rendered');
      CheckEqual(CountOccurrences('/Subtype/Image', txt), 0, 'no image');
    end;
end;

procedure TPdfImageGoldenTests.MetaFileMalformedRegion;
var
  mf: TMetaFile;
  mc: TMetaFileCanvas;
  rgn: HRGN;
  brush: HBRUSH;
  bytes: RawByteString;
  recs: TIntegerDynArray;
  txt: RawUtf8;
  raised: boolean;
begin
  txt := '';
  raised := false;
  mf := TMetaFile.Create;
  try
    mf.Width := 400;
    mf.Height := 400;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      rgn := CreateRectRgn(20, 20, 120, 120);
      brush := CreateSolidBrush($0000FF); // red
      FillRgn(mc.Handle, rgn, brush);
      SelectClipRgn(mc.Handle, rgn);
      DeleteObject(rgn);
      DeleteObject(brush);
      SelectObject(mc.Handle, GetStockObject(BLACK_PEN));
      SelectObject(mc.Handle, GetStockObject(NULL_BRUSH));
      Rectangle(mc.Handle, 50, 50, 100, 100); // drawn after them
    finally
      mc.Free;
    end;
    bytes := EmfBytes(mf);
    UniqueRawUtf8(RawUtf8(bytes));
    recs := EmfRecords(bytes, R_EXTSELECTCLIPRGN);
    // the rectangles of the region: rdh.nCount at 24
    if CheckEqual(length(recs), 1, 'EMR_EXTSELECTCLIPRGN') then
      PCardinal(@PByteArray(bytes)[recs[0] + 24])^ := 1000000;
    recs := EmfRecords(bytes, R_FILLRGN);
    // the size of its region data, cbRgnData at 24
    if CheckEqual(length(recs), 1, 'EMR_FILLRGN') then
      PCardinal(@PByteArray(bytes)[recs[0] + 24])^ := $7FFFFFF0;
    mf.Handle := SetEnhMetaFileBits(length(bytes), pointer(bytes));
    try
      txt := RenderedEmf(mf, 0, 0, tcNeverClip);
    except
      raised := true;
    end;
  finally
    mf.Free;
  end;
  Check(not raised, 'rendered without an exception');
  Check(PosEx(#10'W'#10, txt) = 0, 'no clip of the skipped region');
  Check(PosEx(#10'1 0 0 rg'#10, txt) = 0, 'no fill of the skipped region');
  Check(PosEx(' re'#10, txt) > 0, 'the rectangle after them drawn');
end;

// 'Hello' by ExtTextOutW, then a rectangle; the text record patched: nChars
// $FFFFFFFF (Kind 0) or 200000 (1), offString far (2); '' when it raised
function MalformedTextEmf(Kind: integer; out Raised: boolean): RawUtf8;
const
  HELLO: array[0..4] of WideChar = ('H', 'e', 'l', 'l', 'o');
var
  mf: TMetaFile;
  mc: TMetaFileCanvas;
  bytes: RawByteString;
  recs: TIntegerDynArray;
begin
  result := '';
  Raised := false;
  mf := TMetaFile.Create;
  try
    mf.Width := 400;
    mf.Height := 400;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      ExtTextOutW(mc.Handle, 10, 10, 0, nil, @HELLO, 5, nil);
      SelectObject(mc.Handle, GetStockObject(BLACK_PEN));
      SelectObject(mc.Handle, GetStockObject(NULL_BRUSH));
      Rectangle(mc.Handle, 50, 50, 100, 100); // drawn after it
    finally
      mc.Free;
    end;
    bytes := EmfBytes(mf);
    UniqueRawUtf8(RawUtf8(bytes));
    recs := EmfRecords(bytes, R_EXTTEXTOUTW);
    if length(recs) <> 1 then
      exit;
    // EMRTEXT.nChars at 44, offString at 48
    case Kind of
      0:
        PCardinal(@PByteArray(bytes)[recs[0] + 44])^ := $FFFFFFFF;
      1:
        PCardinal(@PByteArray(bytes)[recs[0] + 44])^ := 200000;
    else
      PCardinal(@PByteArray(bytes)[recs[0] + 48])^ := $7FFFFFF0;
    end;
    mf.Handle := SetEnhMetaFileBits(length(bytes), pointer(bytes));
    try
      result := RenderedEmf(mf, 0, 0, tcNeverClip);
    except
      Raised := true;
    end;
  finally
    mf.Free;
  end;
end;

procedure TPdfImageGoldenTests.MetaFileMalformedText;
var
  k: integer;
  raised: boolean;
  txt: RawUtf8;
begin
  for k := 0 to 2 do
  begin
    txt := MalformedTextEmf(k, raised);
    Check(not raised, 'rendered without an exception');
    Check(PosEx(' Tj'#10, txt) = 0, 'no text of the record');
    Check(PosEx(' re'#10, txt) > 0, 'the rectangle after it drawn');
  end;
end;

procedure TPdfImageGoldenTests.MetaFileForeignComments;
var
  fn: TFileName;
  bmp: TBitmap;
  jpg: TJpegImage;
  mf: TMetaFile;
  mc: TMetaFileCanvas;
  docA, docB: TPdfDocumentGdi;
  grpA, grpB: TPdfOptionalContentGroup;
  r: TRect; // as GdiCommentJpegDirect declares it: mormot.pdf's on FPC
  comment: RawByteString;
  pdf: RawByteString;
  txt, err: RawUtf8;
  pass: integer;
begin
  fn := TemporaryFileName;
  bmp := NewBitmap(pf24bit, 9);
  jpg := TJpegImage.Create;
  try
    jpg.Assign(bmp);
    jpg.SaveToFile(fn);
  finally
    jpg.Free;
    bmp.Free;
  end;
  docA := TPdfDocumentGdi.Create;
  try
    docA.UseOptionalContent := true;
    docA.AddPage;
    grpA := docA.CreateOptionalContentGroup(nil, 'A', true);
    // pass 0: a jpeg comment written as another process would, and the
    // group of another document; pass 1: both recorded for this document
    for pass := 0 to 1 do
    begin
      mf := TMetaFile.Create;
      docB := TPdfDocumentGdi.Create;
      try
        docB.UseOptionalContent := true;
        docB.EmbeddedTTF := false;
        docB.StandardFontsReplace := true;
        docB.AddPage;
        grpB := docB.CreateOptionalContentGroup(nil, 'B', true);
        mf.Width := 200;
        mf.Height := 100;
        mc := TMetaFileCanvas.Create(mf, 0);
        try
          r.Left := 10;
          r.Top := 10;
          r.Right := 50;
          r.Bottom := 40;
          if pass = 0 then
          begin
            FastSetRawByteString(comment, nil, 1 + SizeOf(r));
            comment[1] := AnsiChar(ord(pgcJpegDirect));
            MoveFast(r, comment[2], SizeOf(r));
            Append(comment, StringToUtf8(fn)); // no +: FPC 3.2.2 Win32
            {$ifdef FPC}
            Windows.GdiComment(mc.Handle, length(comment), PByte(comment)^);
            {$else}
            Windows.GdiComment(mc.Handle, length(comment), pointer(comment));
            {$endif FPC}
            GdiCommentBeginMarkContent(mc.Handle, grpA);
          end
          else
          begin
            GdiCommentJpegDirect(mc.Handle, StringToUtf8(fn), r);
            GdiCommentBeginMarkContent(mc.Handle, grpB);
          end;
          mc.Rectangle(60, 10, 120, 50);
          GdiCommentEndMarkContent(mc.Handle);
        finally
          mc.Free;
        end;
        RenderMetaFile(docB.Canvas, mf);
        pdf := SaveDoc(docB);
      finally
        docB.Free;
        mf.Free;
      end;
      txt := NormalizePdf(pdf, err);
      CheckEqual(err, '');
      Check(PosEx(' re'#10, txt) > 0, 'the rectangle drawn');
      Check(BalancedStreams(txt), 'marked content closed');
      if pass = 0 then
      begin
        Check(PosEx('/Subtype/Image', txt) = 0, 'a file name of another metafile not read');
        Check(PosEx('/OC /oc', txt) = 0, 'a group of another document not used');
        Check(PosEx('/OC BMC', txt) > 0, 'its marked content kept without the group');
      end
      else
      begin
        Check(PosEx('/Subtype/Image', txt) > 0, 'a recorded file name read');
        Check(PosEx('/OC /oc', txt) > 0, 'a group of this document used');
        Check(PosEx('/OC BMC', txt) = 0, 'no marked content without a group');
      end;
    end;
  finally
    docA.Free;
    DeleteFile(fn);
  end;
end;

procedure TPdfImageGoldenTests.MetaFilePatternBrush;
var
  mf: TMetaFile;
  mc: TMetaFileCanvas;
  dc: HDC;
  bmp: HBITMAP;
  brush: HBRUSH;
  rgn: HRGN;
  dib: RawByteString;
  hdr: PBitmapInfoHeader;
  txt: RawUtf8;
  kind: integer;
const
  MONOBITS: array[0..7] of word = ($AA, $55, $AA, $55, $AA, $55, $AA, $55);
begin
  for kind := 0 to 1 do
  begin
    bmp := 0;
    mf := TMetaFile.Create;
    try
      mf.Width := 200;
      mf.Height := 100;
      mc := TMetaFileCanvas.Create(mf, 0);
      try
        dc := mc.Handle;
        SelectObject(dc, GetStockObject(NULL_PEN));
        SelectObject(dc, GetStockObject(BLACK_BRUSH));
        Rectangle(dc, 10, 10, 50, 50); // filled black
        if kind = 0 then
        begin
          bmp := CreateBitmap(8, 8, 1, 1, @MONOBITS);
          brush := CreatePatternBrush(bmp);
        end
        else
        begin
          // a packed DIB: 8x8 pixels of 24 bits, rows of 24 bytes
          FastSetRawByteString(dib, nil, SizeOf(TBitmapInfoHeader) + 8 * 24);
          FillCharFast(pointer(dib)^, length(dib), $80);
          hdr := pointer(dib);
          FillCharFast(hdr^, SizeOf(hdr^), 0);
          hdr^.biSize := SizeOf(hdr^);
          hdr^.biWidth := 8;
          hdr^.biHeight := 8;
          hdr^.biPlanes := 1;
          hdr^.biBitCount := 24;
          hdr^.biCompression := BI_RGB;
          brush := CreateDIBPatternBrushPt(pointer(dib), DIB_RGB_COLORS);
        end;
        SelectObject(dc, brush);
        Rectangle(dc, 100, 10, 140, 50); // the pattern: not filled black
        SelectObject(dc, GetStockObject(BLACK_PEN));
        Pie(dc, 10, 60, 50, 95, 50, 60, 10, 60); // stroked, not filled
        Chord(dc, 60, 60, 100, 95, 100, 60, 60, 60);
        SelectObject(dc, GetStockObject(NULL_PEN));
        SelectObject(dc, GetStockObject(BLACK_BRUSH));
        rgn := CreateRectRgn(150, 10, 190, 50);
        FillRgn(dc, rgn, brush); // its own brush, black stays selected
        DeleteObject(rgn);
        Rectangle(dc, 150, 60, 190, 100); // filled black
        DeleteObject(brush);
      finally
        mc.Free;
      end;
      if kind = 0 then
        Check(length(EmfRecords(EmfBytes(mf), R_CREATEMONOBRUSH)) = 1,
          'a mono brush recorded')
      else
        Check(length(EmfRecords(EmfBytes(mf), R_CREATEDIBPATTERNBRUSHPT)) = 1,
          'a DIB pattern brush recorded');
      txt := RenderedEmf(mf);
      CheckEqual(CountOccurrences(#10'f'#10, txt), 2, 'only the black rectangles filled');
      CheckEqual(CountOccurrences(#10'S'#10, txt), 2, 'pie and chord stroked only');
      Check(PosEx(#10'7.5 804.5 30 30 re'#10'f'#10, txt) > 0,
        'the first black rectangle where it was drawn');
      Check(PosEx(#10'112.5 767 30 30 re'#10'f'#10, txt) > 0,
        'black selected again after FillRgn');
    finally
      mf.Free;
      if bmp <> 0 then
        DeleteObject(bmp);
    end;
  end;
end;

// a black square at 0,0-40,40 after one of the clip records
function ClipRecordEmf(Kind: integer; out Records: integer): RawUtf8;
var
  mf: TMetaFile;
  mc: TMetaFileCanvas;
  dc: HDC;
  rgn: HRGN;
  bytes: RawByteString;
  recs: TIntegerDynArray;
begin
  Records := 0;
  mf := TMetaFile.Create;
  try
    mf.Width := 100;
    mf.Height := 100;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      dc := mc.Handle;
      SelectObject(dc, GetStockObject(NULL_PEN));
      SelectObject(dc, GetStockObject(BLACK_BRUSH));
      case Kind of
        0:
          ExcludeClipRect(dc, 10, 10, 20, 20);
        1:
          begin
            IntersectClipRect(dc, 0, 0, 30, 30);
            rgn := CreateRectRgn(10, 10, 50, 50);
            ExtSelectClipRgn(dc, rgn, RGN_AND);
            DeleteObject(rgn);
          end;
      else
        begin
          IntersectClipRect(dc, 0, 0, 20, 20);
          OffsetClipRgn(dc, 10, 10);
        end;
      end;
      Rectangle(dc, 0, 0, 41, 41);
    finally
      mc.Free;
    end;
    bytes := EmfBytes(mf);
    case Kind of
      0:
        Records := length(EmfRecords(bytes, R_EXCLUDECLIPRECT));
      1:
        begin
          // EMREXTSELECTCLIPRGN.iMode at 12
          recs := EmfRecords(bytes, R_EXTSELECTCLIPRGN);
          if (length(recs) = 1) and
             (PInteger(@PByteArray(bytes)[recs[0] + 12])^ = RGN_AND) then
            Records := 1;
        end;
    else
      Records := length(EmfRecords(bytes, R_OFFSETCLIPRGN));
    end;
    result := RenderedEmf(mf);
  finally
    mf.Free;
  end;
end;

procedure TPdfImageGoldenTests.MetaFileClipRecords;
var
  txt: RawUtf8;
  n: integer;
begin
  // the hole at 7.5..15 pt: four boxes around it, within the header bounds
  // GDI records for this square (0..30 pt) a device pixel wider, clip it
  txt := ClipRecordEmf(0, n);
  CheckEqual(n, 1, 'ExcludeClipRect recorded');
  Check(PosEx(#10'W'#10, txt) > 0, 'a clip');
  CheckEqual(CountOccurrences(' re'#10, txt), 5, 'four boxes and the square');
  Check(PosEx(#10'15 827 15.75 7.5 re'#10, txt) > 0, 'the box right of the hole');
  // 0..30 and 10..50: 10..30 px, 7.5..22.5 pt
  txt := ClipRecordEmf(1, n);
  CheckEqual(n, 1, 'ExtSelectClipRgn RGN_AND recorded');
  Check(PosEx(#10'7.5 819.5 15 15 re'#10, txt) > 0, 'the intersection clips');
  // 0..20 moved by 10: 10..30 px
  txt := ClipRecordEmf(2, n);
  CheckEqual(n, 1, 'OffsetClipRgn recorded');
  Check(PosEx(#10'7.5 819.5 15 15 re'#10, txt) > 0, 'the moved region clips');
end;

procedure TPdfImageGoldenTests.MetaFileLineAfterPathBracket;
var
  k: integer;
  txt, line: RawUtf8;
  p, q, r: PtrInt;
begin
  for k := 0 to 1 do
  begin
    txt := LineAfterPathBracketEmf(k);
    Check(txt <> '', 'rendered');
    Check(ValidPaths(txt), 'every l after an m');
    // the line right before the first l is the m of the line's own start,
    // the position GDI draws it from: x = 20 px, 15 pt
    p := PosEx(' l'#10, txt);
    while (p > 1) and
          (txt[p - 1] <> #10) do
      dec(p);
    q := p - 1; // the #10 ending the line before
    Check((q > 2) and
          (txt[q - 1] = 'm') and
          (txt[q - 2] = ' '), 'an m right before the line');
    r := q;
    while (r > 1) and
          (txt[r - 1] <> #10) do
      dec(r);
    line := copy(txt, r, q - r);
    CheckSame(GetExtended(pointer(GetCsvItem(pointer(line), 0, ' '))), 15,
      0.01, 'from x = 20 px');
  end;
end;

procedure TPdfImageGoldenTests.MetaFileLineAfterEndedPath;
const
  STROKES: array[0..5] of integer = (1, 0, 1, 1, 2, 1);
  LINES: array[0..5] of integer = (2, 2, 2, 1, 3, 2);
  WHAT: array[0..5] of RawUtf8 = ('PolylineTo', 'PolylineTo of a null pen',
    'a line after a null pen polyline', 'a line after FillRgn',
    'a line after PolyPolyline', 'PolylineTo in a path');
var
  k: integer;
  txt: RawUtf8;
begin
  { TPdfCanvas.NewPath set the flag that tells the renderer a GDI path is
    being recorded: after a record that ended its path with n, a line had
    no S, and without a MoveTo no m, and PolylineTo wrote its own n first
    and was never stroked }
  for k := 0 to high(STROKES) do
  begin
    txt := LineAfterEndedPathEmf(k);
    CheckEqual(CountOccurrences(#10'S'#10, txt), STROKES[k], WHAT[k]);
    CheckEqual(CountOccurrences(' l'#10, txt), LINES[k], WHAT[k]);
    Check(ValidPaths(txt), Utf8ToString(WHAT[k]));
    Check(PosBefore(txt, 'endstream', ' l'#10) <
      MaxPtrInt(PosBefore(txt, 'endstream', #10'S'#10),
        PosBefore(txt, 'endstream', #10'n'#10)), Utf8ToString(WHAT[k])); // no path left open
  end;
end;

// not in FPC's windows unit
function GdiAbortPath(DC: HDC): BOOL; stdcall;
  external 'gdi32.dll' name 'AbortPath';

function Between(P, After, Before: PtrInt): boolean;
begin
  result := (P > After) and
            (P < Before);
end;

// the operand Item of the line Index lines before the first Op line of Txt
function OperandAt(const Txt, Op: RawUtf8; Index, Item: integer): double;
var
  p, i: PtrInt;
  line: RawUtf8;
begin
  p := PosEx(Op, Txt);
  for i := 0 to Index do
  begin
    while (p > 1) and
          (Txt[p - 1] <> #10) do
      dec(p);
    dec(p); // the #10 before the line
  end;
  line := copy(Txt, p + 1, PosEx(#10, Txt, p + 1) - p - 1);
  result := GetExtended(pointer(GetCsvItem(pointer(line), Item, ' ')));
end;

// the content of a metafile of text in a path, case Kind of MetaFileTextInPath
function TextInPathEmf(Kind: integer): RawUtf8;
var
  mf: TMetaFile;
  mc: TMetaFileCanvas;
  lf: TLogFontW;
  fnt, fnt2: HFONT;
  brush: HBRUSH;
  r: Windows.TRect;
  dc: HDC;
begin
  FillChar(lf, SizeOf(lf), 0);
  lf.lfHeight := -20;
  lf.lfUnderline := ord(Kind = 6);
  if Kind = 10 then
    lf.lfEscapement := 900;
  Utf8ToWideChar(@lf.lfFaceName, 'Arial');
  fnt := CreateFontIndirectW(lf);
  lf.lfUnderline := 0;
  Utf8ToWideChar(@lf.lfFaceName, 'Courier New');
  fnt2 := CreateFontIndirectW(lf);
  brush := CreateSolidBrush($0000FF); // red
  mf := TMetaFile.Create;
  try
    mf.Width := 400;
    mf.Height := 400;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      dc := mc.Handle;
      SelectObject(dc, fnt);
      SelectObject(dc, GetStockObject(BLACK_PEN));
      if Kind = 5 then
        SelectObject(dc, GetStockObject(NULL_BRUSH))
      else
        SelectObject(dc, brush);
      SetTextColor(dc, $FF0000); // blue
      if Kind in [7, 10] then
      begin
        SetBkMode(dc, OPAQUE);
        SetTextAlign(dc, TA_BASELINE);
      end
      else
        SetBkMode(dc, TRANSPARENT);
      BeginPath(dc);
      if Kind = 9 then
      begin
        MoveToEx(dc, 100, 100, nil);
        LineTo(dc, 150, 100);
      end;
      if Kind = 4 then
      begin
        r.Left := 0;
        r.Top := 0;
        r.Right := 300;
        r.Bottom := 100;
        ExtTextOutW(dc, 20, 20, ETO_CLIPPED, @r, 'Path', 4, nil);
      end
      else
        TextOutW(dc, 20, 20, 'Path', 4);
      if Kind = 9 then
        LineTo(dc, 150, 150);
      EndPath(dc);
      if Kind = 8 then
      begin
        SelectObject(dc, fnt2); // drawn at once, before the path
        TextOutW(dc, 20, 200, 'Page', 4);
      end;
      case Kind of
        1, 6:
          StrokePath(dc);
        2:
          StrokeAndFillPath(dc);
        3:
          GdiAbortPath(dc);
      else
        FillPath(dc);
      end;
      SelectObject(dc, GetStockObject(SYSTEM_FONT));
      SelectObject(dc, GetStockObject(WHITE_BRUSH));
    finally
      mc.Free;
    end;
    result := RenderedEmf(mf, 0, 0, tcNeverClip);
  finally
    mf.Free;
    DeleteObject(fnt);
    DeleteObject(fnt2);
    DeleteObject(brush);
  end;
end;

procedure TPdfImageGoldenTests.MetaFileTextInPath;
const
  MODES: array[0..10] of RawUtf8 = ('0 Tr', '1 Tr', '2 Tr', '', '', '', '1 Tr',
    '0 Tr', '0 Tr', '0 Tr', '0 Tr');
  TEXTS: array[0..10] of integer = (1, 1, 1, 0, 0, 0, 1, 1, 2, 1, 1);
  WHAT: array[0..10] of RawUtf8 = ('FillPath', 'StrokePath',
    'StrokeAndFillPath', 'AbortPath', 'ETO_CLIPPED', 'a null brush',
    'an underline', 'an opaque background', 'text after the path',
    'lines around the text', 'a turned opaque background');
var
  k: integer;
  txt: RawUtf8;
  tr, bt: PtrInt;
  base: double;
begin
  { GDI adds the outlines of text in a path to the path, painted or dropped
    with it, in the brush or the pen of the painting record: the renderer
    drew the text at once, in the text colour }
  for k := 0 to high(MODES) do
  begin
    txt := TextInPathEmf(k);
    CheckEqual(CountOccurrences(#10'BT'#10, txt), TEXTS[k], WHAT[k]);
    if MODES[k] <> '' then
      Check(PosEx(#10 + MODES[k] + #10, txt) > 0, Utf8ToString(WHAT[k]))
    else
      Check(PosEx(' Tr'#10, txt) = 0, Utf8ToString(WHAT[k]));
    Check(ValidPaths(txt), Utf8ToString(WHAT[k]));
    CheckEqual(OpenBefore(txt, 'endstream'), 0, WHAT[k]);
    // the text colour only for the text drawn at once
    Check((PosEx(#10'0 0 1 rg'#10, txt) > 0) = (k = 8), Utf8ToString(WHAT[k]));
    Check(PosEx(#10'0 Tz'#10, txt) = 0, Utf8ToString(WHAT[k])); // no text scaled to nothing
    case k of
      6:
        begin
          CheckEqual(CountOccurrences(#10'S'#10, txt), 1, 'no stroke of its own');
          CheckEqual(CountOccurrences(#10'h'#10, txt), 1, 'the underline closed');
        end;
      7:
        begin
          CheckEqual(CountOccurrences(#10'h'#10, txt), 1,
            'the background as a figure');
          // the cell around the baseline of TA_BASELINE, Y up in PDF
          base := OperandAt(txt, ' Td'#10, 0, 1);
          Check((OperandAt(txt, #10'h'#10, 2, 1) > base) and // its top
                (OperandAt(txt, #10'h'#10, 1, 1) < base),
            'the background around the baseline');
        end;
      8:
        begin
          tr := PosEx(' Tr'#10, txt);
          bt := PosEx(#10'BT'#10, txt, tr);
          Check((tr > 0) and
                (PosEx(' Tf'#10, txt, tr) > 0) and
                (PosEx(' Tf'#10, txt, tr) < bt),
            'the text of the path selects its own font');
          Check(Between(PosEx('Tc'#10, txt, tr), tr, bt) and
                Between(PosEx('Tw'#10, txt, tr), tr, bt) and
                Between(PosEx(' Tz'#10, txt, tr), tr, bt),
            'and its own spacing');
        end;
      9:
        CheckEqual(CountOccurrences(' m'#10, txt), 3,
          'the line after the text starts a figure');
      10: // turned by 90 degrees: its top and bottom apart in X, not in Y
        Check((abs(OperandAt(txt, #10'h'#10, 2, 1) -
                   OperandAt(txt, #10'h'#10, 1, 1)) < 0.01) and
              (abs(OperandAt(txt, #10'h'#10, 2, 0) -
                   OperandAt(txt, #10'h'#10, 1, 0)) > 5),
          'the background turned with the text');
    end;
  end;
end;

// the content of a metafile of a path and a layer, case Kind of
// MetaFileMarkedContentInPath
function MarkedPathEmf(Kind: integer): RawUtf8;
var
  doc: TPdfDocumentGdi;
  grp: TPdfOptionalContentGroup;
  mf: TMetaFile;
  mc: TMetaFileCanvas;
  ms: TMemoryStream;
  dc: HDC;
  pdf: RawByteString;
  err: RawUtf8;
begin
  ms := TMemoryStream.Create;
  mf := TMetaFile.Create;
  doc := TPdfDocumentGdi.Create;
  try
    doc.UseOptionalContent := true;
    doc.ScreenLogPixels := 96;
    doc.EmbeddedTTF := false;
    doc.StandardFontsReplace := true;
    doc.AddPage;
    grp := doc.CreateOptionalContentGroup(nil, 'Layer', true);
    mf.Width := 400;
    mf.Height := 400;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      mc.Font.Name := 'Arial';
      mc.Font.Size := 14;
      dc := mc.Handle;
      SetBkMode(dc, TRANSPARENT);
      SelectObject(dc, GetStockObject(BLACK_PEN));
      SelectObject(dc, GetStockObject(GRAY_BRUSH));
      if Kind in [0, 3] then
        GdiCommentBeginMarkContent(dc, grp);
      BeginPath(dc);
      MoveToEx(dc, 100, 100, nil);
      LineTo(dc, 150, 100);
      if Kind in [1, 2] then
        GdiCommentBeginMarkContent(dc, grp);
      if Kind = 2 then
        LineTo(dc, 150, 150)
      else
        TextOutW(dc, 20, 20, 'Path', 4);
      if Kind in [1, 2] then
        GdiCommentEndMarkContent(dc);
      LineTo(dc, 100, 150);
      EndPath(dc);
      if Kind = 3 then
        GdiCommentEndMarkContent(dc);
      FillPath(dc);
      if Kind = 0 then
        GdiCommentEndMarkContent(dc);
    finally
      mc.Free;
    end;
    RenderMetaFile(doc.Canvas, mf, 1, 1, 0, 0, tpSetTextJustification,
      99, 101, tcNeverClip);
    doc.SaveToStream(ms, GOLDEN_DATE);
    FastSetRawByteString(pdf, ms.Memory, ms.Size);
  finally
    doc.Free;
    mf.Free;
    ms.Free;
  end;
  result := InflatePdf(NormalizePdf(pdf, err));
  if err <> '' then
    result := '';
end;

procedure TPdfImageGoldenTests.MetaFileMarkedContentInPath;
const
  WHAT: array[0..3] of RawUtf8 = ('a layer around the path',
    'a layer around the text of the path', 'a layer around a line of the path',
    'a layer closed before the painting');
var
  k: integer;
  txt: RawUtf8;
  bdc, emc, path, fill, bt: PtrInt;
begin
  { the path and its text are kept apart until the painting record: a layer
    comment within the path must stay on the page, never in a buffer, and
    the path is in the layer only when painted in it, as GDI paints it then }
  for k := 0 to high(WHAT) do
  begin
    txt := MarkedPathEmf(k);
    Check(BalancedStreams(txt), Utf8ToString(WHAT[k]));
    Check(ValidPaths(txt), Utf8ToString(WHAT[k]));
    bdc := PosEx(' BDC'#10, txt);
    emc := PosEx(#10'EMC'#10, txt);
    path := PosEx(' m'#10, txt); // the path, painted on its own
    fill := PosEx(#10'f*'#10, txt);
    bt := PosEx(#10'BT'#10, txt);
    if k = 0 then
      Check(Between(bdc, 0, path) and
            Between(fill, path, emc) and
            Between(bt, fill, emc), Utf8ToString(WHAT[k]))
    else
      Check((bdc > 0) and
            Between(emc, bdc, path) and
            (fill > path) and
            ((k = 2) or
             (bt > fill)), Utf8ToString(WHAT[k]));
  end;
end;

// the content of a metafile of a path and a world transform set between
// EndPath and FillPath: none, a translation (Kind 1) or a scale (Kind 2)
function TransformAfterPathEmf(Kind: integer): RawUtf8;
var
  mf: TMetaFile;
  mc: TMetaFileCanvas;
  xf: TXForm;
  dc: HDC;
begin
  mf := TMetaFile.Create;
  try
    mf.Width := 400;
    mf.Height := 400;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      mc.Font.Name := 'Arial';
      mc.Font.Size := 14;
      dc := mc.Handle;
      SetBkMode(dc, TRANSPARENT);
      SetGraphicsMode(dc, GM_ADVANCED);
      BeginPath(dc);
      MoveToEx(dc, 100, 100, nil);
      LineTo(dc, 150, 100);
      LineTo(dc, 150, 150);
      TextOutW(dc, 20, 20, 'Path', 4);
      EndPath(dc);
      FillChar(xf, SizeOf(xf), 0);
      xf.eM11 := Kind;
      xf.eM22 := Kind;
      if Kind = 1 then
        xf.eDx := 100;
      if Kind <> 0 then
        SetWorldTransform(dc, xf);
      FillPath(dc);
      MoveToEx(dc, 10, 10, nil); // a line under the new transform
      LineTo(dc, 20, 20);
    finally
      mc.Free;
    end;
    result := RenderedEmf(mf, 0, 0, tcNeverClip);
  finally
    mf.Free;
  end;
end;

procedure TPdfImageGoldenTests.MetaFileTransformAfterPath;
var
  k: integer;
  txt, path, line, path0, line0: RawUtf8;
  p, e: PtrInt;
begin
  { GDI keeps the points of a path in device units from its recording on:
    a world transform set before the painting record moves neither the
    path nor its text, only what is drawn after it }
  for k := 0 to 2 do
  begin
    txt := TransformAfterPathEmf(k);
    p := PosEx('stream'#10, txt); // any cm of the page too
    e := PosEx(#10'ET'#10, txt);
    path := copy(txt, p, e - p + 1);
    line := copy(txt, e, PosEx(#10'S'#10, txt, e) - e);
    if k = 0 then
    begin
      path0 := path;
      line0 := line;
      Check((p > 0) and
            (PosEx(' m'#10, path) > 0) and
            (PosEx(#10'f*'#10, path) > 0) and
            (PosEx(' Tj'#10, path) > 0), 'the path and its text');
    end
    else
    begin
      CheckEqual(path, path0, 'the path and its text where recorded');
      Check(line <> line0, 'the line after the painting transformed');
    end;
  end;
end;

procedure TPdfImageGoldenTests.MetaFileScaledRotation;
var
  mf: TMetaFile;
  mc: TMetaFileCanvas;
  xf: TXForm;
  txt, m: RawUtf8;
  raised: boolean;
begin
  { ScaleMatrix took ArcSin(eM12) and TextOut ArcCos(eM11): with a rotation
    scaled by 2 both get a value past 1 and raise (Delphi) or give NaN (FPC) }
  mf := TMetaFile.Create;
  try
    mf.Width := 400;
    mf.Height := 400;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      mc.Font.Name := 'Arial';
      mc.Font.Size := 10;
      SetGraphicsMode(mc.Handle, GM_ADVANCED);
      FillChar(xf, SizeOf(xf), 0);
      xf.eM12 := 2; // 90 degrees, twice the size
      xf.eM21 := -2;
      xf.eDx := 200;
      SetWorldTransform(mc.Handle, xf);
      mc.TextOut(10, 10, 'Ninety');
      xf.eM11 := -2; // 180 degrees, twice the size
      xf.eM12 := 0;
      xf.eM21 := 0;
      xf.eM22 := -2;
      xf.eDx := 300;
      xf.eDy := 300;
      SetWorldTransform(mc.Handle, xf);
      mc.TextOut(10, 10, 'Turned');
    finally
      mc.Free;
    end;
    raised := false;
    try
      txt := RenderedEmf(mf);
    except
      raised := true;
    end;
  finally
    mf.Free;
  end;
  Check(not raised, 'rendered');
  Check(PosEx('(Ninety)', txt) > 0, 'the text at 90 degrees');
  Check(PosEx('(Turned)', txt) > 0, 'the text at 180 degrees');
  // FPC's ArcCos(-2) is NaN: the text took the negated matrix, drawn upright
  m := OperandsBefore(txt, '(Turned)', ' Tm');
  Check((m <> '') and (m[1] = '-'), 'turned by 180 degrees: ' + Utf8ToString(m));
end;

procedure TPdfImageGoldenTests.MetaFileAnsiText;
var
  mf: TMetaFile;
  mc: TMetaFileCanvas;
  bytes: RawByteString;
  recs: TIntegerDynArray;
  w, a: RawUtf8;
  i: integer;

  // draw Codes at Y in an Arial of CharSet
  procedure Text(Y, CharSet: integer; const Codes: array of word);
  var
    lf: TLogFontW;
    f, old: HFONT;
    ws: WideString;
    c: integer;
  begin
    FillChar(lf, SizeOf(lf), 0);
    lf.lfHeight := -16;
    lf.lfCharSet := CharSet;
    Utf8ToWideChar(@lf.lfFaceName, 'Arial');
    f := CreateFontIndirectW(lf);
    old := SelectObject(mc.Handle, f);
    SetLength(ws, length(Codes));
    for c := 0 to high(Codes) do
      ws[c + 1] := WideChar(Codes[c]);
    TextOutW(mc.Handle, 10, Y, pointer(ws), length(ws));
    SelectObject(mc.Handle, old);
    DeleteObject(f);
  end;

  // the W record at o as an A record of Ansi, its UTF-16 zeroed past the bytes
  procedure ToAnsi(o: integer; const Ansi: RawByteString);
  var
    str: PtrInt;
  begin
    PCardinal(@PByteArray(bytes)[o])^ := R_EXTTEXTOUTA;
    // EMRTEXT.nChars at 44, offString at 48 of the record: room for 4 bytes
    PCardinal(@PByteArray(bytes)[o + 44])^ := length(Ansi);
    str := o + PInteger(@PByteArray(bytes)[o + 48])^;
    FillChar(PByteArray(bytes)[str], 4, 0);
    MoveFast(pointer(Ansi)^, PByteArray(bytes)[str], length(Ansi));
  end;

  // a dx of 100 per byte after the 4 bytes of the A record at o, which held
  // the UTF-16 and the dx of 3 WideChars: wider than the text, so it is used
  procedure WideDx(o: integer);
  var
    j, str: PtrInt;
  begin
    str := PInteger(@PByteArray(bytes)[o + 48])^;
    PInteger(@PByteArray(bytes)[o + 72])^ := str + 4; // EMRTEXT.offDx
    for j := 0 to 3 do
      PInteger(@PByteArray(bytes)[o + str + 4 + j * 4])^ := 100;
  end;

begin
  { EMR_EXTTEXTOUTA went through the Unicode path: its bytes were read as
    WideChars, twice as many as the record holds. Windows records ExtTextOutA
    as EMR_EXTTEXTOUTW, so the A records are made from W ones, in the ANSI
    code page, in the one of a Greek font and in Shift-JIS, three characters
    of four bytes. The W records lose their dx, which an A record has per
    byte: the Shift-JIS one gets a dx of 4 entries, which cannot fit its 3
    WideChars and is dropped - all draw by the measured text }
  mf := TMetaFile.Create;
  try
    mf.Width := 400;
    mf.Height := 400;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      Text(10, ANSI_CHARSET, [ord('A'), ord('b')]);
      Text(40, GREEK_CHARSET, [$03B1, $03B2]); // alpha beta
      Text(70, SHIFTJIS_CHARSET, [ord('A'), $3042, ord('B')]); // hiragana a
    finally
      mc.Free;
    end;
    bytes := EmfBytes(mf);
    recs := EmfRecords(bytes, R_EXTTEXTOUTW);
    if CheckEqual(length(recs), 3, 'three W records') then
    begin
      for i := 0 to 2 do
      begin
        CheckEqual(PCardinal(@PByteArray(bytes)[recs[i] + 44])^, 2 + i shr 1,
          'the characters');
        PCardinal(@PByteArray(bytes)[recs[i] + 72])^ := 0; // EMRTEXT.offDx
      end;
      mf.Handle := SetEnhMetaFileBits(length(bytes), pointer(bytes));
      w := RenderedEmf(mf);
      ToAnsi(recs[0], 'Ab');
      ToAnsi(recs[1], BinaryOf([$E1, $E2])); // code page 1253
      ToAnsi(recs[2], BinaryOf([ord('A'), $82, $A0, ord('B')])); // code page 932
      WideDx(recs[2]);
      mf.Handle := SetEnhMetaFileBits(length(bytes), pointer(bytes));
      a := RenderedEmf(mf);
    end;
  finally
    mf.Free;
  end;
  Check(w <> '', 'the W metafile rendered');
  CheckEqual(a, w, 'the A records draw as the W ones');
end;

// two boxes the same within the rounding of the content stream
function SameBox(const A, B: TPdfBox): boolean;
begin
  result := (Abs(A.Left - B.Left) < 0.02) and
            (Abs(A.Top - B.Top) < 0.02) and
            (Abs(A.Width - B.Width) < 0.02) and
            (Abs(A.Height - B.Height) < 0.02);
end;

// text in the stock font Stock after a large Arial, or (Reference) in a font
// created from the LOGFONT of that stock font; Mapped device pixels per
// logical unit, 1 for MM_TEXT; AsStock: selected by its stock index, as some
// Windows builds record DEFAULT_GUI_FONT and others as a font of the metafile
function StockFontEmf(Stock: integer; Reference: boolean;
  Mapped: integer; AsStock: boolean = false): RawUtf8;
var
  mf: TMetaFile;
  mc: TMetaFileCanvas;
  lf: TLogFontW;
  f, g: HFONT;
  bytes: RawByteString;
  fonts, sel: TIntegerDynArray;
  i, j: PtrInt;
begin
  FillChar(lf, SizeOf(lf), 0);
  lf.lfHeight := -40;
  Utf8ToWideChar(@lf.lfFaceName, 'Arial');
  f := CreateFontIndirectW(lf);
  GetObjectW(GetStockObject(Stock), SizeOf(lf), @lf);
  g := CreateFontIndirectW(lf);
  mf := TMetaFile.Create;
  try
    mf.Width := 400;
    mf.Height := 400;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      if Mapped > 1 then
      begin
        SetMapMode(mc.Handle, MM_ANISOTROPIC);
        SetWindowExtEx(mc.Handle, 100, 100, nil);
        SetViewportExtEx(mc.Handle, 100 * Mapped, 100 * Mapped, nil);
      end;
      SelectObject(mc.Handle, f);
      TextOutW(mc.Handle, 10, 10, 'Arial', 5);
      if Reference then
        SelectObject(mc.Handle, g)
      else
        SelectObject(mc.Handle, GetStockObject(Stock));
      TextOutW(mc.Handle, 10, 100, 'Stock', 5);
      SelectObject(mc.Handle, GetStockObject(SYSTEM_FONT));
    finally
      mc.Free;
    end;
    if AsStock then
    begin
      // a font of the metafile of the stock font's face: selected by index
      bytes := EmfBytes(mf);
      fonts := EmfRecords(bytes, R_EXTCREATEFONTINDIRECTW);
      sel := EmfRecords(bytes, R_SELECTOBJECT);
      for i := 0 to high(fonts) do
        if CompareMem(@PByteArray(bytes)[fonts[i] + 40], @lf.lfFaceName,
             SizeOf(lf.lfFaceName)) then
          for j := 0 to high(sel) do
            if PCardinal(@PByteArray(bytes)[sel[j] + 8])^ =
               PCardinal(@PByteArray(bytes)[fonts[i] + 8])^ then
              PCardinal(@PByteArray(bytes)[sel[j] + 8])^ :=
                $80000000 or cardinal(Stock);
      mf.Handle := SetEnhMetaFileBits(length(bytes), pointer(bytes));
    end;
    result := RenderedEmf(mf);
  finally
    mf.Free;
    DeleteObject(f);
    DeleteObject(g);
  end;
end;

// SYSTEM_FONT (or Font) text on an opaque background at device pixel 320,320,
// aligned by Align, at Mapped device pixels per logical unit
function StockTextEmf(Mapped, Align: integer; Font: HFONT = 0): RawUtf8;
var
  mf: TMetaFile;
  mc: TMetaFileCanvas;
  brush: HBRUSH;
  dc: HDC;
begin
  brush := CreateSolidBrush($0000FF);
  mf := TMetaFile.Create;
  try
    mf.Width := 400;
    mf.Height := 400;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      dc := mc.Handle;
      if Mapped > 1 then
      begin
        SetMapMode(dc, MM_ANISOTROPIC);
        SetWindowExtEx(dc, 100, 100, nil);
        SetViewportExtEx(dc, 100 * Mapped, 100 * Mapped, nil);
      end;
      if Font = 0 then
        Font := GetStockObject(SYSTEM_FONT);
      SelectObject(dc, Font);
      SelectObject(dc, brush); // the background drawn in the brush's colour
      SetBkMode(dc, OPAQUE);
      SetBkColor(dc, $0000FF);
      SetTextAlign(dc, Align);
      TextOutW(dc, 320 div Mapped, 320 div Mapped, 'Stock', 5);
      SelectObject(dc, GetStockObject(WHITE_BRUSH));
    finally
      mc.Free;
    end;
    result := RenderedEmf(mf);
  finally
    mf.Free;
    DeleteObject(brush);
  end;
end;

// text in a metafile that selects no font: the DC's own, SYSTEM_FONT; at two
// device pixels per logical unit, set after the start (Mapped), and after a
// selection of SYSTEM_FONT (Selected)
function DefaultFontEmf(Mapped: boolean = false;
  Selected: boolean = false): RawUtf8;
var
  mf: TMetaFile;
  dc: HDC;
begin
  dc := CreateEnhMetaFileW(0, nil, nil, nil);
  if Selected then
    SelectObject(dc, GetStockObject(SYSTEM_FONT));
  if Mapped then
  begin
    SetMapMode(dc, MM_ANISOTROPIC);
    SetWindowExtEx(dc, 100, 100, nil);
    SetViewportExtEx(dc, 200, 200, nil);
  end;
  TextOutW(dc, 10, 100, 'Stock', 5);
  mf := TMetaFile.Create;
  try
    mf.Handle := CloseEnhMetaFile(dc);
    result := RenderedEmf(mf);
  finally
    mf.Free;
  end;
end;

// the lines of Txt from the last Tf before Marker to Marker
function LastTextState(const Txt, Marker: RawUtf8): RawUtf8;
var
  m, p, q: PtrInt;
begin
  result := '';
  m := PosEx(Marker, Txt);
  p := 0;
  q := PosEx(' Tf'#10, Txt);
  while (q > 0) and
        (q < m) do
  begin
    p := q;
    q := PosEx(' Tf'#10, Txt, q + 1);
  end;
  if p = 0 then
    exit;
  while (p > 1) and
        (Txt[p - 1] <> #10) do
    dec(p);
  result := copy(Txt, p, m - p);
end;

// the size of the last Tf before Marker, 0 if none
function LastFontSize(const Txt, Marker: RawUtf8): double;
var
  state: RawUtf8;
begin
  state := LastTextState(Txt, Marker);
  result := GetExtended(pointer(GetCsvItem(pointer(state), 1, ' ')));
end;

// the /BaseFont names of Txt, in their order
function BaseFonts(const Txt: RawUtf8): RawUtf8;
var
  p, e: PtrInt;
begin
  result := '';
  p := PosEx('/BaseFont/', Txt);
  while p > 0 do
  begin
    e := p + 10;
    while (e <= length(Txt)) and
          not (Txt[e] in ['/', '>', ' ', #10]) do
      inc(e);
    result := result + copy(Txt, p + 10, e - p - 10) + ' ';
    p := PosEx('/BaseFont/', Txt, e);
  end;
end;

procedure TPdfImageGoldenTests.MetaFileBackgroundAligned;
const
  ALIGNS: array[0..3] of integer = (
    TA_LEFT or TA_TOP, TA_RIGHT or TA_TOP, TA_CENTER or TA_TOP,
    TA_LEFT or TA_BOTTOM);
  REFX = 240; // 320 px at 3/4 pt
  REFY = 602; // 842 - 240
var
  a: PtrInt;
  paths: TRawUtf8DynArray;
  b: TPdfBox;
  h, v: boolean;
  font: HFONT;
  old: HGDIOBJ;
  dc: HDC;
  tm: TTextMetric;
begin
  // a font of negative height, as the VCL makes them: its cell is taller
  // than the height by the internal leading - GDI's tmHeight
  font := CreateFontW(-20, 0, 0, 0, FW_NORMAL, 0, 0, 0, ANSI_CHARSET, 0, 0, 0,
    0, 'Arial');
  try
    dc := GetDC(0);
    old := SelectObject(dc, font);
    GetTextMetrics(dc, tm);
    SelectObject(dc, old);
    ReleaseDC(0, dc);
    for a := 0 to 1 do
    begin
      paths := PaintedPaths(StockTextEmf(1, ALIGNS[a * 3], font));
      if length(paths) = 1 then
        b := PathBox(paths[0])
      else
        b := Box(0, 0, 0, 0);
      Check(Abs(b.Height - tm.tmHeight * 0.75) < 0.5, 'the whole cell');
      if a = 0 then
        Check(Abs(b.Top + b.Height - REFY) < 0.5, 'its top at the reference')
      else
        Check(Abs(b.Top - REFY) < 0.5, 'its bottom at the reference');
    end;
  finally
    DeleteObject(font);
  end;
  for a := 0 to high(ALIGNS) do
  begin
    paths := PaintedPaths(StockTextEmf(1, ALIGNS[a]));
    CheckEqual(length(paths), 1, 'one background box');
    if length(paths) <> 1 then
    begin
      Check(false, 'no box to place');
      Check(false, 'no box to place');
      continue;
    end;
    b := PathBox(paths[0]);
    case ALIGNS[a] and TA_CENTER of
      TA_RIGHT:
        h := Abs(b.Left + b.Width - REFX) < 0.5;
      TA_CENTER:
        h := Abs(b.Left + b.Width / 2 - REFX) < 0.5;
    else
      h := Abs(b.Left - REFX) < 0.5;
    end;
    Check(h, 'horizontally at the reference as aligned');
    case ALIGNS[a] and TA_BASELINE of
      TA_BOTTOM:
        v := Abs(b.Top - REFY) < 0.5;
    else
      v := Abs(b.Top + b.Height - REFY) < 0.5;
    end;
    Check(v, 'vertically at the reference as aligned');
  end;
end;

procedure TPdfImageGoldenTests.MetaFileStockFontMetrics;
const
  STOCK: array[0..2] of integer = (SYSTEM_FONT, DEFAULT_GUI_FONT,
    ANSI_FIXED_FONT);
  SCALES: array[0..1] of integer = (2, 32);
  ALIGNS: array[0..1] of integer = (TA_TOP, TA_BASELINE);
var
  i, m, a: integer;
  txt, ref, mapped: RawUtf8;
  paths, mpaths: TRawUtf8DynArray;
  b1, b2: TPdfBox;
begin
  { a stock font selected after a font of the metafile kept that font's
    LOGFONT and metrics: its text was drawn in the size, face and ascent
    of the font before; as GDI, it now takes the stock font's own, in
    device pixels under any map mode (DEFAULT_GUI_FONT is recorded as a
    font of the metafile) - and text before any selection had size 0 }
  for i := 0 to high(STOCK) do
  begin
    txt := StockFontEmf(STOCK[i], false, 1);
    ref := StockFontEmf(STOCK[i], true, 1);
    Check(LastTextState(ref, '(Stock) Tj') <> '', 'the reference drawn');
    CheckEqual(LastTextState(txt, '(Stock) Tj'),
      LastTextState(ref, '(Stock) Tj'),
      'the stock font''s own size and position');
    CheckEqual(BaseFonts(txt), BaseFonts(ref), 'the stock font''s own face');
    for m := 0 to high(SCALES) do
    begin
      mapped := StockFontEmf(STOCK[i], false, SCALES[m]);
      if STOCK[i] = DEFAULT_GUI_FONT then
      begin
        // a TrueType face: logical units, as a font of the metafile - and
        // so selected by its stock index
        Check(Abs(LastFontSize(mapped, '(Stock) Tj') -
                  SCALES[m] * LastFontSize(txt, '(Stock) Tj')) < 0.02,
          'a font of the metafile: of logical units');
        Check(Abs(LastFontSize(StockFontEmf(STOCK[i], false, SCALES[m], true),
          '(Stock) Tj') - SCALES[m] * LastFontSize(txt, '(Stock) Tj')) < 0.02,
          'by its stock index: of logical units');
      end
      else
        Check(Abs(LastFontSize(mapped, '(Stock) Tj') -
                  LastFontSize(txt, '(Stock) Tj')) < 0.02,
          'of device pixels under a map mode');
    end;
  end;
  // its position and background under a map mode: the rounded lfHeight was
  // 0 at 32 pixels per unit
  for a := 0 to high(ALIGNS) do
  begin
    txt := StockTextEmf(1, ALIGNS[a]);
    paths := PaintedPaths(txt);
    for m := 0 to high(SCALES) do
    begin
      mapped := StockTextEmf(SCALES[m], ALIGNS[a]);
      Check((Abs(OperandAt(mapped, '(Stock) Tj', 1, 0) -
                 OperandAt(txt, '(Stock) Tj', 1, 0)) < 0.05) and
            (Abs(OperandAt(mapped, '(Stock) Tj', 1, 1) -
                 OperandAt(txt, '(Stock) Tj', 1, 1)) < 0.05),
        'the stock text where it is in device pixels');
      // its width follows the advances, which the metafile records in
      // whole logical units
      mpaths := PaintedPaths(mapped);
      if (length(paths) = 1) and
         (length(mpaths) = 1) then
      begin
        b1 := PathBox(paths[0]);
        b2 := PathBox(mpaths[0]);
        Check((Abs(b1.Left - b2.Left) < 0.02) and
              (Abs(b1.Top - b2.Top) < 0.02) and
              (Abs(b1.Height - b2.Height) < 0.02), 'its background too');
      end
      else
        Check(false, 'its background too');
    end;
  end;
  txt := DefaultFontEmf;
  Check(LastFontSize(txt, '(Stock) Tj') > 0, 'the default font drawn');
  Check(Abs(LastFontSize(txt, '(Stock) Tj') - LastFontSize(
    StockFontEmf(SYSTEM_FONT, false, 1), '(Stock) Tj')) < 0.01,
    'in the size of SYSTEM_FONT');
  // a map mode set after the font: still of device pixels, the default
  // font of the start as one selected
  Check(Abs(LastFontSize(DefaultFontEmf(true), '(Stock) Tj') -
    LastFontSize(txt, '(Stock) Tj')) < 0.01, 'the default font after a map mode');
  Check(Abs(LastFontSize(DefaultFontEmf(true, true), '(Stock) Tj') -
    LastFontSize(txt, '(Stock) Tj')) < 0.01, 'a stock font after a map mode');
end;

procedure TPdfImageGoldenTests.MetaFileAnsiStockFont;
const
  ANSI: array[0..1] of byte = ($E1, $E2);
var
  mf: TMetaFile;
  mc: TMetaFileCanvas;
  lf: TLogFontW;
  f, old: HFONT;
  bytes: RawByteString;
  recs: TIntegerDynArray;
  w, a: RawUtf8;
  str: PtrInt;
  i, stock: integer;

  // the bytes as CodePage reads them, drawn as a W record after the stock
  // font - one character on a DBCS code page (932, 936, 950)
  procedure Text(Y: integer; StockFont, CodePage: cardinal);
  var
    ws: array[0..1] of WideChar;
    n: integer;
  begin
    SelectObject(mc.Handle, GetStockObject(StockFont));
    n := MultiByteToWideChar(CodePage, 0, @ANSI, 2, @ws, 2);
    TextOutW(mc.Handle, 10, Y, @ws, n);
  end;

begin
  { a stock font selected after a font of the metafile left the code page of
    that font: an EMR_EXTTEXTOUTA drawn then decoded its bytes in it, not in
    the code page of the stock font - the system one, the OEM one for
    OEM_FIXED_FONT }
  mf := TMetaFile.Create;
  try
    mf.Width := 400;
    mf.Height := 400;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      FillChar(lf, SizeOf(lf), 0);
      lf.lfHeight := -16;
      lf.lfCharSet := GREEK_CHARSET;
      Utf8ToWideChar(@lf.lfFaceName, 'Arial');
      f := CreateFontIndirectW(lf);
      old := SelectObject(mc.Handle, f);
      Text(10, SYSTEM_FONT, CP_ACP);
      SelectObject(mc.Handle, f);
      Text(40, OEM_FIXED_FONT, CP_OEMCP);
      SelectObject(mc.Handle, old);
      DeleteObject(f);
    finally
      mc.Free;
    end;
    bytes := EmfBytes(mf);
    recs := EmfRecords(bytes, R_SELECTOBJECT);
    stock := 0; // the VCL canvas may select a stock font of its own
    for i := 0 to high(recs) do
      case PCardinal(@PByteArray(bytes)[recs[i] + 8])^ of
        $80000000 + SYSTEM_FONT:
          stock := stock or 1;
        $80000000 + OEM_FIXED_FONT:
          stock := stock or 2;
      end;
    CheckEqual(stock, 3, 'both stock fonts selected');
    recs := EmfRecords(bytes, R_EXTTEXTOUTW);
    if CheckEqual(length(recs), 2, 'two W records') then
    begin
      for i := 0 to 1 do
        PCardinal(@PByteArray(bytes)[recs[i] + 72])^ := 0; // no dx: see AnsiText
      mf.Handle := SetEnhMetaFileBits(length(bytes), pointer(bytes));
      w := RenderedEmf(mf);
      // the W records as A records of the two bytes
      for i := 0 to 1 do
      begin
        PCardinal(@PByteArray(bytes)[recs[i]])^ := R_EXTTEXTOUTA;
        PCardinal(@PByteArray(bytes)[recs[i] + 44])^ := 2; // EMRTEXT.nChars
        str := recs[i] + PInteger(@PByteArray(bytes)[recs[i] + 48])^;
        FillChar(PByteArray(bytes)[str], 4, 0);
        MoveFast(ANSI, PByteArray(bytes)[str], 2);
      end;
      mf.Handle := SetEnhMetaFileBits(length(bytes), pointer(bytes));
      a := RenderedEmf(mf);
    end;
  finally
    mf.Free;
  end;
  Check(w <> '', 'the W metafile rendered');
  CheckEqual(a, w, 'decoded in the code page of the stock font');
end;

procedure TPdfImageGoldenTests.MetaFileStockCodePages;
begin
  { ANSI_FIXED_FONT and ANSI_VAR_FONT got CP_ACP, though their charset is
    ANSI_CHARSET, cp1252 (Martin on #88): the decoded text differs only where
    the system code page is not 1252, the code page everywhere }
  CheckEqual(StockFontCodePage(ANSI_VAR_FONT), 1252, 'ANSI_VAR_FONT');
  CheckEqual(StockFontCodePage(ANSI_FIXED_FONT), 1252, 'ANSI_FIXED_FONT');
  CheckEqual(StockFontCodePage(OEM_FIXED_FONT), CP_OEMCP, 'OEM_FIXED_FONT');
  CheckEqual(FontCharSetCodePage(DEFAULT_CHARSET), CP_ACP, 'DEFAULT_CHARSET');
  CheckEqual(FontCharSetCodePage(GREEK_CHARSET), 1253, 'GREEK_CHARSET');
  CheckEqual(StockFontCodePage(BLACK_BRUSH), CP_ACP, 'no font');
end;

procedure TPdfImageGoldenTests.MetaFileDIBitsKept;
var
  mf: TMetaFile;
  mc: TMetaFileCanvas;
  xf: TXForm;
  bmi: TBitmapInfo;
  pix: array[0..15] of cardinal;
  before: RawByteString;
  first, second: RawUtf8;
  i: integer;
begin
  { with eM22 < 0, EMR_STRETCHDIBITS negated biHeight inside the record,
    which EnumEnhMetaFile hands out read-only. Windows 11 gives each
    enumeration its own copy, so the old code passed this too: it guards the
    flip in a copy of the header, not a measured failure }
  mf := TMetaFile.Create;
  try
    mf.Width := 200;
    mf.Height := 200;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      SetGraphicsMode(mc.Handle, GM_ADVANCED);
      FillChar(xf, SizeOf(xf), 0);
      xf.eM11 := 1;
      xf.eM22 := -1;
      xf.eDy := 150;
      SetWorldTransform(mc.Handle, xf);
      FillChar(bmi, SizeOf(bmi), 0);
      bmi.bmiHeader.biSize := SizeOf(bmi.bmiHeader);
      bmi.bmiHeader.biWidth := 4;
      bmi.bmiHeader.biHeight := 4;
      bmi.bmiHeader.biPlanes := 1;
      bmi.bmiHeader.biBitCount := 32;
      for i := 0 to high(pix) do
        pix[i] := cardinal(i) * $00101010; // a top-bottom gradient
      StretchDIBits(mc.Handle, 10, 10, 64, 64, 0, 0, 4, 4, @pix, bmi,
        DIB_RGB_COLORS, SRCCOPY);
    finally
      mc.Free;
    end;
    before := EmfBytes(mf);
    CheckEqual(length(EmfRecords(before, R_STRETCHDIBITS)), 1,
      'recorded as EMR_STRETCHDIBITS');
    first := RenderedEmf(mf);
    second := RenderedEmf(mf);
    Check(EmfBytes(mf) = before, 'the metafile unchanged');
  finally
    mf.Free;
  end;
  CheckEqual(CountOccurrences('/Subtype/Image', first), 1, 'the bitmap');
  CheckEqual(second, first, 'drawn the same twice');
end;

procedure TPdfImageGoldenTests.MetaFilePrinterRes;
var
  mf: TMetaFile;
  mc: TMetaFileCanvas;
  auto, zero: RawUtf8;
  raised: boolean;
begin
  { the metric map modes scale by the printer resolution: one of 0 - a
    printer DC that failed - was kept, as only its X was checked }
  mf := TMetaFile.Create;
  try
    mf.Width := 400;
    mf.Height := 400;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      SetMapMode(mc.Handle, MM_LOMETRIC);
      Windows.Rectangle(mc.Handle, 100, -100, 600, -400);
    finally
      mc.Free;
    end;
    auto := RenderedEmf(mf); // the resolution asked from the printer
    raised := false;
    try
      zero := RenderedEmf(mf, 300, 0);
    except
      raised := true;
    end;
  finally
    mf.Free;
  end;
  Check(not raised, 'rendered with a resolution of 0');
  Check(auto <> '', 'rendered');
  CheckEqual(zero, auto, 'asked again');
end;

procedure TPdfImageGoldenTests.MetaFileBoxes;

  // the painted paths of a polygon and of four shapes on its corners,
  // recorded at K logical units per pixel, VX and VY < 0 mirroring an axis
  function Shapes(K, VX, VY: integer): TRawUtf8DynArray;
  var
    mf: TMetaFile;
    mc: TMetaFileCanvas;
    r: Windows.TRect; // not the TRect of mormot.pdf
    pts: array[0..3] of Windows.TPoint;
    i: integer;
  begin
    mf := TMetaFile.Create;
    try
      mf.Width := 100;
      mf.Height := 100;
      mc := TMetaFileCanvas.Create(mf, 0);
      try
        if K > 1 then
        begin
          SetMapMode(mc.Handle, MM_ANISOTROPIC);
          SetWindowExtEx(mc.Handle, 100 * K, 100 * K, nil);
          SetViewportExtEx(mc.Handle, VX, VY, nil);
          SetViewportOrgEx(mc.Handle, 60 * ord(VX < 0), 60 * ord(VY < 0), nil);
        end;
        // the reference: GDI records the points of a polygon as they are
        for i := 0 to 3 do
        begin
          pts[i].X := (10 + 40 * ord(i in [1, 2])) * K;
          pts[i].Y := (10 + 40 * ord(i >= 2)) * K;
        end;
        Windows.Polygon(mc.Handle, pts, 4);
        Windows.Rectangle(mc.Handle, 10 * K, 10 * K, 50 * K, 50 * K);
        Windows.Ellipse(mc.Handle, 10 * K, 10 * K, 50 * K, 50 * K);
        Windows.RoundRect(mc.Handle, 10 * K, 10 * K, 50 * K, 50 * K,
          16 * K, 16 * K);
        r.Left := 10 * K;
        r.Top := 10 * K;
        r.Right := 50 * K;
        r.Bottom := 50 * K;
        Windows.FillRect(mc.Handle, r, GetStockObject(BLACK_BRUSH));
      finally
        mc.Free;
      end;
      result := PaintedPaths(RenderedEmf(mf));
    finally
      mf.Free;
    end;
  end;

  // each shape on the box of the polygon
  procedure SameBoxes(const Paths: TRawUtf8DynArray; const Msg: string);
  var
    ref, b: TPdfBox;
    i: integer;
  begin
    if CheckFailed(length(Paths) = 5, Msg) then
      exit;
    ref := PathBox(Paths[0]);
    for i := 1 to 4 do
    begin
      b := PathBox(Paths[i]);
      Check((Abs(b.Left - ref.Left) < 0.02) and
            (Abs(b.Top - ref.Top) < 0.02) and
            (Abs(b.Width - ref.Width) < 0.02) and
            (Abs(b.Height - ref.Height) < 0.02), Msg);
    end;
  end;

var
  px, mapped, mirrored: TRawUtf8DynArray;
  a, b: TPdfBox;
  i: integer;
begin
  { GDI records the right and bottom of Rectangle, Ellipse and RoundRect one
    device pixel inside (49 for 50, 490 for 500 at 10 units per pixel; 500,110
    for 100..500 with the axis mirrored) and a FillRect as an exclusive
    EMR_BITBLT: BoxI removed one logical unit more from all of them,
    RoundRectI none, and its corners were not mapped (synopse/mORMot2#686) }
  px := Shapes(1, 100, 100);
  mapped := Shapes(10, 100, 100);
  SameBoxes(px, 'on the polygon');
  SameBoxes(mapped, 'on the polygon at 10 units per pixel');
  mirrored := Shapes(10, -100, -100);
  SameBoxes(mirrored, 'on the polygon, mirrored');
  // mirrored at the origin 60: the polygon covers the same device pixels
  if (mirrored <> nil) and
     (px <> nil) then
  begin
    a := PathBox(mirrored[0]);
    b := PathBox(px[0]);
    Check((Abs(a.Left - b.Left) < 0.02) and (Abs(a.Top - b.Top) < 0.02) and
          (Abs(a.Width - b.Width) < 0.02) and (Abs(a.Height - b.Height) < 0.02),
      'mirrored: the same place');
  end
  else
    Check(false, 'mirrored: the same place');
  if length(mapped) = length(px) then
    for i := 0 to high(px) do
      CheckEqual(mapped[i], px[i], 'the same at 10 units per pixel');
end;

// a polygon on 10..50, then a clip and text or a shape, recorded at K
// logical units per pixel, VX < 0 mirroring X - Kind:
// 0 a region of device pixels 0..90 intersected with 10..50, then text
// 1 the rectangle 10..50 of an ETO_CLIPPED ExtTextOut
// 2 IntersectClipRect 10..50 alone, then a rectangle and text
// 3 the region alone, then text
// 4 10..70 intersected with 0..50, then a rectangle
// 5 IntersectClipRect 10..50 between SaveDC and RestoreDC, then text
// 6 10..20 intersected with 30..40, then a rectangle
function ClipBoxEmf(Kind, K, VX: integer): RawUtf8;
var
  mf: TMetaFile;
  mc: TMetaFileCanvas;
  r: Windows.TRect;
  pts: array[0..3] of Windows.TPoint;
  i: integer;
  dc: HDC;
  rgn: HRGN;
begin
  mf := TMetaFile.Create;
  try
    mf.Width := 100;
    mf.Height := 100;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      dc := mc.Handle;
      if K > 1 then
      begin
        SetMapMode(dc, MM_ANISOTROPIC);
        SetWindowExtEx(dc, 100 * K, 100 * K, nil);
        SetViewportExtEx(dc, VX, 100, nil);
        SetViewportOrgEx(dc, 60 * ord(VX < 0), 0, nil);
      end;
      for i := 0 to 3 do
      begin
        pts[i].X := (10 + 40 * ord(i in [1, 2])) * K;
        pts[i].Y := (10 + 40 * ord(i >= 2)) * K;
      end;
      Windows.Polygon(dc, pts, 4);
      if Kind in [0, 3] then
      begin
        rgn := CreateRectRgn(0, 0, 90, 90); // device pixels
        SelectClipRgn(dc, rgn);
        DeleteObject(rgn);
      end;
      if Kind = 5 then
        SaveDC(dc);
      case Kind of
        0, 2, 5:
          IntersectClipRect(dc, 10 * K, 10 * K, 50 * K, 50 * K);
        4:
          begin
            IntersectClipRect(dc, 10 * K, 10 * K, 70 * K, 70 * K);
            IntersectClipRect(dc, 0, 0, 50 * K, 50 * K);
          end;
        6:
          begin
            IntersectClipRect(dc, 10 * K, 10 * K, 20 * K, 20 * K);
            IntersectClipRect(dc, 30 * K, 30 * K, 40 * K, 40 * K);
          end;
      end;
      if Kind = 5 then
        RestoreDC(dc, -1);
      if Kind in [2, 4, 6] then
        Windows.Rectangle(dc, 0, 0, 90 * K, 90 * K);
      if Kind = 1 then
      begin
        r.Left := 10 * K;
        r.Top := 10 * K;
        r.Right := 50 * K;
        r.Bottom := 50 * K;
        ExtTextOutW(dc, 5 * K, 5 * K, ETO_CLIPPED, @r, 'Clipped', 7, nil);
      end
      else if Kind in [0, 2, 3, 5] then
        TextOutW(dc, 5 * K, 5 * K, 'Clipped', 7);
    finally
      mc.Free;
    end;
    result := RenderedEmf(mf); // tcAlwaysClip
  finally
    mf.Free;
  end;
end;

// the last clip rectangle (re h W) before Before in Txt, normalized, and
// the position of its W; false if none
function LastClip(const Txt: RawUtf8; Before: PtrInt; out Box: TPdfBox;
  out At: PtrInt): boolean;
var
  p, l: PtrInt;
  line: RawUtf8;
  v: array[0..3] of double;
  i: integer;
begin
  result := false;
  p := PosEx(' re'#10'h'#10'W'#10, Txt);
  while (p > 0) and
        (p < Before) do
  begin
    l := p;
    while (l > 1) and
          (Txt[l - 1] <> #10) do
      dec(l);
    line := copy(Txt, l, p - l);
    for i := 0 to 3 do
      v[i] := GetExtended(pointer(GetCsvItem(pointer(line), i, ' ')));
    Box.Left := v[0];
    Box.Width := v[2];
    Box.Top := v[1];
    Box.Height := v[3];
    if Box.Width < 0 then
    begin
      Box.Left := Box.Left + Box.Width;
      Box.Width := -Box.Width;
    end;
    if Box.Height < 0 then
    begin
      Box.Top := Box.Top + Box.Height;
      Box.Height := -Box.Height;
    end;
    At := p + 6;
    result := true;
    p := PosEx(' re'#10'h'#10'W'#10, Txt, p + 1);
  end;
end;

// the clip at At still holds at Pos: no Q between them
function ClipHolds(const Txt: RawUtf8; At, Pos: PtrInt): boolean;
var
  q: PtrInt;
begin
  q := PosEx(#10'Q'#10, Txt, At);
  result := (Pos > At) and
            ((q = 0) or
             (q > Pos));
end;

// the line before the first 'n' that follows no path construction or clip
// operator: '' when every 'n' ends a path object (ISO 32000-1 8.2, figure 9)
function StrayPathEnd(const Txt: RawUtf8): RawUtf8;
var
  lines: TRawUtf8DynArray;
  i: PtrInt;
  op: RawUtf8;
begin
  result := '';
  CsvToRawUtf8DynArray(pointer(Txt), lines, #10);
  for i := 1 to high(lines) do
    if lines[i] = 'n' then
    begin
      op := lines[i - 1];
      if PosEx(' ', op) > 0 then
        op := SplitRight(op, ' ');
      if (op <> 'm') and (op <> 'l') and (op <> 'c') and (op <> 'v') and
         (op <> 'y') and (op <> 'h') and (op <> 're') and (op <> 'W') and
         (op <> 'W*') then
      begin
        result := lines[i - 1];
        exit;
      end;
    end;
end;

procedure TPdfImageGoldenTests.MetaFileNoStrayN;
const
  KINDS: array[0..2] of integer = (0, 2, 5);
var
  i, j: integer;
  txt: RawUtf8;
  mf: TMetaFile;
  mc: TMetaFileCanvas;
  brush: HBRUSH;
  bmi: TBitmapInfo;
  pix: array[0..15] of cardinal;
  r: Windows.TRect;
  pts: array[0..5] of Windows.TPoint;
  counts: array[0..1] of integer;
begin
  // a clip pushed or popped, the clip of clipped text
  for i := 0 to high(KINDS) do
  begin
    txt := ClipBoxEmf(KINDS[i], 1, 100);
    Check(PosEx('W'#10'n'#10, txt) > 0, 'the clip ends its path');
    CheckEqual(StrayPathEnd(txt), '', 'clip kind ' + IntToStr(KINDS[i]));
  end;
  // the q of RenderMetaFile followed by a fill, a path bracket, a painted
  // path, a polypolygon; a line of a null pen still ends its path with 'n'
  for i := 0 to 4 do
  begin
    mf := TMetaFile.Create;
    try
      mf.Width := 400;
      mf.Height := 400;
      mc := TMetaFileCanvas.Create(mf, 0);
      try
        brush := CreateSolidBrush($0000FF);
        SelectObject(mc.Handle, brush);
        SelectObject(mc.Handle, GetStockObject(BLACK_PEN));
        case i of
          0:
            begin
              FillChar(bmi, SizeOf(bmi), 0);
              bmi.bmiHeader.biSize := SizeOf(bmi.bmiHeader);
              bmi.bmiHeader.biWidth := 4;
              bmi.bmiHeader.biHeight := 4;
              bmi.bmiHeader.biPlanes := 1;
              bmi.bmiHeader.biBitCount := 32;
              FillChar(pix, SizeOf(pix), 0);
              StretchDIBits(mc.Handle, 10, 10, 64, 64, 0, 0, 4, 4, @pix, bmi,
                DIB_RGB_COLORS, PATCOPY);
              SetBkColor(mc.Handle, $FF0000);
              SetRect(r, 100, 60, 140, 80);
              ExtTextOutW(mc.Handle, 100, 60, ETO_OPAQUE, @r, nil, 0, nil);
            end;
          1, 2, 3:
            begin
              BeginPath(mc.Handle);
              MoveToEx(mc.Handle, 20, 20, nil);
              LineTo(mc.Handle, 200, 20);
              LineTo(mc.Handle, 200, 200);
              EndPath(mc.Handle);
              SaveDC(mc.Handle);
              IntersectClipRect(mc.Handle, 0, 0, 300, 300);
              RestoreDC(mc.Handle, -1); // a clip removed before the painting
              case i of
                1:
                  FillPath(mc.Handle);
                2:
                  StrokePath(mc.Handle);
                3:
                  StrokeAndFillPath(mc.Handle);
              end;
              SelectObject(mc.Handle, GetStockObject(NULL_PEN));
              MoveToEx(mc.Handle, 20, 300, nil);
              LineTo(mc.Handle, 200, 300); // GDI draws nothing: 'l n'
            end;
          4:
            begin
              for j := 0 to 5 do
              begin
                pts[j].X := 10 + 50 * (j mod 3);
                pts[j].Y := 10 + 80 * ord(j mod 3 = 1) + 100 * (j div 3);
              end;
              counts[0] := 3;
              counts[1] := 3;
              PolyPolygon(mc.Handle, PPoint(@pts)^, PInteger(@counts)^, 2);
            end;
        end;
        SelectObject(mc.Handle, GetStockObject(WHITE_BRUSH));
        DeleteObject(brush);
      finally
        mc.Free;
      end;
      txt := RenderedEmf(mf);
    finally
      mf.Free;
    end;
    Check(txt <> '', 'rendered');
    CheckEqual(StrayPathEnd(txt), '', 'case ' + IntToStr(i));
    if i in [1..3] then
      Check(PosEx(' l'#10'n'#10, txt) > 0, 'a null pen line ends with n');
  end;
end;

procedure TPdfImageGoldenTests.MetaFileClipBoxes;
const
  SCALE: array[0..2] of integer = (1, 10, 10);
  VIEW: array[0..2] of integer = (100, 100, -100);
var
  kind, s: integer;
  txt: RawUtf8;
  paths: TRawUtf8DynArray;
  poly, clip: TPdfBox;
  bt, paint, at: PtrInt;
  msg: string;
begin
  { the clip of IntersectClipRect and of an ETO_CLIPPED ExtTextOut is the
    exclusive rectangle, on the box of a polygon of the same points:
    IntersectClipRect clipped nothing without a region and to an empty
    box after one, as did any text after a region, and BoxI took a
    logical unit off both rectangles; the region of device pixels was
    mapped as logical units, ten times too small at 10 units per pixel }
  for kind := 0 to 6 do
    for s := 0 to high(SCALE) do
    begin
      msg := Utf8ToString(FormatUtf8('kind % at % units per pixel, view %',
        [kind, SCALE[s], VIEW[s]]));
      txt := ClipBoxEmf(kind, SCALE[s], VIEW[s]);
      paths := PaintedPaths(txt);
      // a clip path ends with its painting operator, not with Q (8.5.4)
      Check(PosEx(#10'W'#10'Q'#10, txt) = 0, msg + ': W then Q');
      if CheckFailed(length(paths) > 0, msg) then
        continue;
      poly := PathBox(paths[0]);
      bt := PosEx(#10'BT'#10, txt);
      paint := PosEx(#10'B'#10, txt, PosEx(#10'B'#10, txt) + 1); // the rectangle
      case kind of
        0, 1, 2:
          Check(LastClip(txt, bt, clip, at) and
                SameBox(clip, poly) and
                ClipHolds(txt, at, bt), msg);
        3:
          Check(LastClip(txt, bt, clip, at) and
                SameBox(clip, PdfBox(0, 842 - 67.5, 67.5, 67.5)) and
                ClipHolds(txt, at, bt), msg);
        4:
          Check(LastClip(txt, paint, clip, at) and
                SameBox(clip, poly) and
                ClipHolds(txt, at, paint), msg);
        5: // the text drawn, no clip left at it
          Check((bt > 0) and
                (not LastClip(txt, bt, clip, at) or
                 not ClipHolds(txt, at, bt)), msg);
        6:
          Check(LastClip(txt, paint, clip, at) and
                (clip.Width * clip.Height = 0) and
                ClipHolds(txt, at, paint), msg);
      end;
      if kind = 2 then // the shape too
        Check(LastClip(txt, paint, clip, at) and
              SameBox(clip, poly) and
              ClipHolds(txt, at, paint), msg);
    end;
end;

const
  // the steps of MetaFileIsotropic: SetMapMode, SetWindowExtEx,
  // SetViewportExtEx, SetViewportOrgEx, SaveDC, RestoreDC; 0 ends
  ISO_MAP = 1;
  ISO_WIN = 2;
  ISO_VIEW = 3;
  ISO_ORG = 4;
  ISO_SAVE = 5;
  ISO_RESTORE = 6;
  ISO_STEPS: array[0..14, 0..5, 0..2] of integer = (
    ((ISO_MAP, MM_ISOTROPIC, 0), (ISO_WIN, 1000, 1000), (ISO_VIEW, 300, 300),
     (0, 0, 0), (0, 0, 0), (0, 0, 0)),
    ((ISO_MAP, MM_ISOTROPIC, 0), (ISO_WIN, 1000, 1000), (ISO_VIEW, 300, 600),
     (0, 0, 0), (0, 0, 0), (0, 0, 0)),
    ((ISO_MAP, MM_ISOTROPIC, 0), (ISO_WIN, 1000, 1000), (ISO_VIEW, 600, 300),
     (0, 0, 0), (0, 0, 0), (0, 0, 0)),
    ((ISO_MAP, MM_ISOTROPIC, 0), (ISO_WIN, 1000, 1000), (ISO_VIEW, 300, -300),
     (ISO_ORG, 0, 300), (0, 0, 0), (0, 0, 0)),
    // the rounded height decides: 4 * 3 / 9 rounds to 1, both kept
    ((ISO_MAP, MM_ISOTROPIC, 0), (ISO_WIN, 9, 3), (ISO_VIEW, 4, 1),
     (0, 0, 0), (0, 0, 0), (0, 0, 0)),
    // the viewport made isotropic stays so for the next window
    ((ISO_MAP, MM_ISOTROPIC, 0), (ISO_WIN, 1000, 1000), (ISO_VIEW, 300, 600),
     (ISO_WIN, 1000, 2000), (0, 0, 0), (0, 0, 0)),
    ((ISO_MAP, MM_ISOTROPIC, 0), (ISO_WIN, 1000, 1000), (ISO_VIEW, 300, 600),
     (ISO_SAVE, 0, 0), (ISO_RESTORE, 0, 0), (ISO_WIN, 1000, 2000)),
    // a zero extent is refused
    ((ISO_MAP, MM_ISOTROPIC, 0), (ISO_WIN, 1000, 1000), (ISO_VIEW, 300, 600),
     (ISO_WIN, 0, 1000), (0, 0, 0), (0, 0, 0)),
    ((ISO_MAP, MM_ISOTROPIC, 0), (ISO_WIN, 1000, 1000), (ISO_VIEW, 300, 600),
     (ISO_VIEW, 0, 300), (0, 0, 0), (0, 0, 0)),
    // no extents: those of MM_LOMETRIC on the reference device
    ((ISO_MAP, MM_ISOTROPIC, 0), (ISO_ORG, 0, 300), (0, 0, 0),
     (0, 0, 0), (0, 0, 0), (0, 0, 0)),
    // set again: no new start
    ((ISO_MAP, MM_ISOTROPIC, 0), (ISO_WIN, 1000, 1000), (ISO_VIEW, 300, 600),
     (ISO_MAP, MM_ISOTROPIC, 0), (0, 0, 0), (0, 0, 0)),
    // set after MM_ANISOTROPIC: the start of MM_LOMETRIC again
    ((ISO_MAP, MM_ISOTROPIC, 0), (ISO_WIN, 1000, 1000), (ISO_VIEW, 300, 600),
     (ISO_MAP, MM_ANISOTROPIC, 0), (ISO_MAP, MM_ISOTROPIC, 0), (ISO_ORG, 0, 300)),
    // RestoreDC brings back the extents before SaveDC
    ((ISO_MAP, MM_ISOTROPIC, 0), (ISO_WIN, 1000, 1000), (ISO_VIEW, 300, 300),
     (ISO_SAVE, 0, 0), (ISO_WIN, 1000, 2000), (ISO_RESTORE, 0, 0)),
    // the width shrinks, its sign kept
    ((ISO_MAP, MM_ISOTROPIC, 0), (ISO_WIN, -1000, 1000), (ISO_VIEW, -600, 300),
     (0, 0, 0), (0, 0, 0), (0, 0, 0)),
    // a height shrunk to 0: the mapping before stays
    ((ISO_MAP, MM_ISOTROPIC, 0), (ISO_WIN, 1000, 1000), (ISO_VIEW, 300, 300),
     (ISO_WIN, 30000, 10), (0, 0, 0), (0, 0, 0)));
  // the window and viewport extents the playback of GDI keeps; 0: the ones of
  // MM_LOMETRIC on the reference device
  ISO_EXPECTED: array[0..14, 0..3] of integer = (
    (1000, 1000, 300, 300), (1000, 1000, 300, 300), (1000, 1000, 300, 300),
    (1000, 1000, 300, -300), (9, 3, 4, 1), (1000, 2000, 150, 300),
    (1000, 2000, 150, 300), (1000, 1000, 300, 300), (1000, 1000, 300, 300),
    (0, 0, 0, 0), (1000, 1000, 300, 300), (0, 0, 0, 0), (1000, 1000, 300, 300),
    (-1000, 1000, -300, 300), (1000, 1000, 300, 300));

// the square 100,100,300,300 after the steps of ISO_STEPS[Index], or
// (Expected) under MM_ANISOTROPIC with the extents WX, WY, VX, VY
function IsoEmfWith(Index: integer; Expected: boolean;
  WX, WY, VX, VY: integer): TMetaFile;
var
  mc: TMetaFileCanvas;
  dc: HDC;
  i: integer;
  pts: array[0..3] of TPoint;
begin
  result := TMetaFile.Create;
  result.Width := 400;
  result.Height := 400;
  mc := TMetaFileCanvas.Create(result, 0);
  try
    dc := mc.Handle;
    for i := 0 to 5 do
      case ISO_STEPS[Index, i, 0] of
        ISO_MAP:
          if Expected then
            SetMapMode(dc, MM_ANISOTROPIC)
          else
            SetMapMode(dc, ISO_STEPS[Index, i, 1]);
        ISO_WIN:
          if not Expected then
            SetWindowExtEx(dc, ISO_STEPS[Index, i, 1], ISO_STEPS[Index, i, 2], nil);
        ISO_VIEW:
          if not Expected then
            SetViewportExtEx(dc, ISO_STEPS[Index, i, 1], ISO_STEPS[Index, i, 2], nil);
        ISO_ORG:
          SetViewportOrgEx(dc, ISO_STEPS[Index, i, 1], ISO_STEPS[Index, i, 2], nil);
        ISO_SAVE:
          if not Expected then
            SaveDC(dc);
        ISO_RESTORE:
          if not Expected then
            RestoreDC(dc, -1);
      end;
    if Expected then
    begin
      SetWindowExtEx(dc, WX, WY, nil);
      SetViewportExtEx(dc, VX, VY, nil);
    end;
    // a polygon, not Rectangle: the recording DC keeps the viewport asked for,
    // and records a rectangle one of its device pixels inside
    pts[0] := Point(100, 100);
    pts[1] := Point(300, 100);
    pts[2] := Point(300, 300);
    pts[3] := Point(100, 300);
    Windows.Polygon(dc, pts, 4);
  finally
    mc.Free;
  end;
end;

// the square after the steps of ISO_STEPS[Index], or under MM_ANISOTROPIC
// with the extents of ISO_EXPECTED[Index] (Ref: the steps)
function IsoEmf(Index: integer; Ref: TMetaFile = nil): TMetaFile;
var
  hdr: TEnhMetaHeader;
begin
  if Ref = nil then
    result := IsoEmfWith(Index, false, 0, 0, 0, 0)
  else if ISO_EXPECTED[Index, 0] = 0 then
  begin
    // the reference device of the header of the steps
    FillChar(hdr, SizeOf(hdr), 0);
    GetEnhMetaFileHeader(Ref.Handle, SizeOf(hdr), @hdr);
    result := IsoEmfWith(Index, true, hdr.szlMillimeters.cx * 10,
      hdr.szlMillimeters.cy * 10, hdr.szlDevice.cx, -hdr.szlDevice.cy);
  end
  else
    result := IsoEmfWith(Index, true, ISO_EXPECTED[Index, 0],
      ISO_EXPECTED[Index, 1], ISO_EXPECTED[Index, 2], ISO_EXPECTED[Index, 3]);
end;

// Mf with another reference device in its header: Px pixels on Mm millimetres
// - szlMicrometers (offset 100, not in Delphi 7's TEnhMetaHeader) gets the
// same size: GDI's playback takes the aspect of MM_ISOTROPIC from it
procedure SetIsoDevice(Mf: TMetaFile; PxX, PxY, MmX, MmY: integer);
var
  bytes: RawByteString;
begin
  bytes := EmfBytes(Mf);
  PEnhMetaHeader(bytes)^.szlDevice.cx := PxX;
  PEnhMetaHeader(bytes)^.szlDevice.cy := PxY;
  PEnhMetaHeader(bytes)^.szlMillimeters.cx := MmX;
  PEnhMetaHeader(bytes)^.szlMillimeters.cy := MmY;
  if PEnhMetaHeader(bytes)^.nSize >= 108 then
  begin
    PIntegerArray(bytes)^[25] := MmX * 1000;
    PIntegerArray(bytes)^[26] := MmY * 1000;
  end;
  Mf.Handle := SetEnhMetaFileBits(length(bytes), pointer(bytes));
end;

// the box of the pixels GDI itself draws, playing Mf on 400 x 400
function PlayedBox(Mf: TMetaFile): TRect;
var
  mem: HDC;
  bmp, old: HBITMAP;
  bi: TBitmapInfo;
  bits: PCardinalArray;
  r: Windows.TRect;
  x, y: integer;
begin
  result := Rect(MaxInt, MaxInt, -1, -1);
  FillChar(bi, SizeOf(bi), 0);
  bi.bmiHeader.biSize := SizeOf(bi.bmiHeader);
  bi.bmiHeader.biWidth := 400;
  bi.bmiHeader.biHeight := -400; // top-down
  bi.bmiHeader.biPlanes := 1;
  bi.bmiHeader.biBitCount := 32;
  mem := CreateCompatibleDC(0);
  bmp := CreateDIBSection(mem, bi, DIB_RGB_COLORS, pointer(bits), 0, 0);
  old := SelectObject(mem, bmp);
  try
    PatBlt(mem, 0, 0, 400, 400, WHITENESS);
    r.Left := 0;
    r.Top := 0;
    r.Right := 400;
    r.Bottom := 400;
    PlayEnhMetaFile(mem, Mf.Handle, r);
    GdiFlush;
    for y := 0 to 399 do
      for x := 0 to 399 do
        if bits[y * 400 + x] and $ffffff <> $ffffff then
        begin
          if x < result.Left then
            result.Left := x;
          if y < result.Top then
            result.Top := y;
          if x > result.Right then
            result.Right := x;
          if y > result.Bottom then
            result.Bottom := y;
        end;
  finally
    SelectObject(mem, old);
    DeleteObject(bmp);
    DeleteDC(mem);
  end;
end;

// a square of 0,0-50,50 logical under MM_ANISOTROPIC, window and viewport
// 100: Kind 0 as set, 1 window scaled 2/1, 2 window set to 200, 3 viewport
// scaled 1/2, 4 viewport set to 50, 7 window scaled 2/3, 8 window set to
// 66; under MM_LOMETRIC: 5 as set, 6 window scaled 2/1 - rendered, and as
// GDI plays it back (Played)
function ScaleExtentEmf(Kind: integer; out Records: integer;
  out Played: TRect): RawUtf8;
var
  mf: TMetaFile;
  mc: TMetaFileCanvas;
  dc: HDC;
  bytes: RawByteString;
begin
  mf := TMetaFile.Create;
  try
    mf.Width := 200;
    mf.Height := 200;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      dc := mc.Handle;
      SelectObject(dc, GetStockObject(BLACK_PEN));
      SelectObject(dc, GetStockObject(GRAY_BRUSH));
      if Kind in [5, 6] then
        SetMapMode(dc, MM_LOMETRIC)
      else
      begin
        SetMapMode(dc, MM_ANISOTROPIC);
        SetWindowExtEx(dc, 100, 100, nil);
        SetViewportExtEx(dc, 100, 100, nil);
      end;
      case Kind of
        1, 6:
          ScaleWindowExtEx(dc, 2, 1, 2, 1, nil);
        2:
          SetWindowExtEx(dc, 200, 200, nil);
        3:
          ScaleViewportExtEx(dc, 1, 2, 1, 2, nil);
        4:
          SetViewportExtEx(dc, 50, 50, nil);
        7:
          ScaleWindowExtEx(dc, 2, 3, 2, 3, nil);
        8:
          SetWindowExtEx(dc, 66, 66, nil);
      end;
      if Kind in [5, 6] then
        Rectangle(dc, 0, 0, 500, -500) // 50 mm
      else
        Rectangle(dc, 0, 0, 50, 50);
      MoveToEx(dc, 50, 0, nil);
      LineTo(dc, 0, 50);
    finally
      mc.Free;
    end;
    bytes := EmfBytes(mf);
    Records := length(EmfRecords(bytes, R_SCALEWINDOWEXTEX)) +
      length(EmfRecords(bytes, R_SCALEVIEWPORTEXTEX));
    result := RenderedEmf(mf);
    Played := PlayedBox(mf);
  finally
    mf.Free;
  end;
end;

procedure TPdfImageGoldenTests.MetaFileScaleExtents;
var
  plain, scaled, direct: RawUtf8;
  pplain, pscaled, pdirect: TRect;
  n: integer;

  procedure Compare(const What: RawUtf8);
  begin
    // GDI plays both back alike: so does the renderer
    Check((pscaled.Left = pdirect.Left) and (pscaled.Top = pdirect.Top) and
      (pscaled.Right = pdirect.Right) and (pscaled.Bottom = pdirect.Bottom),
      'GDI: ' + What);
    CheckEqual(scaled, direct, What);
  end;

begin
  plain := ScaleExtentEmf(0, n, pplain);
  CheckEqual(n, 0, 'no scale record');
  Check(PosEx(#10'37.5 842 m'#10, plain) > 0, 'unscaled: the line from 50');
  // a window twice as wide maps 50 to 25 device units
  scaled := ScaleExtentEmf(1, n, pscaled);
  CheckEqual(n, 1, 'ScaleWindowExtEx recorded');
  direct := ScaleExtentEmf(2, n, pdirect);
  Check(PosEx(#10'18.75 842 m'#10, scaled) > 0, 'the line from 25 device units');
  Check(pscaled.Right < pplain.Right, 'GDI: the window scale applied');
  Compare('as SetWindowExtEx(200, 200)');
  // a viewport half as wide: the same drawing
  scaled := ScaleExtentEmf(3, n, pscaled);
  CheckEqual(n, 1, 'ScaleViewportExtEx recorded');
  direct := ScaleExtentEmf(4, n, pdirect);
  Check(PosEx(#10'18.75 842 m'#10, scaled) > 0, 'the line from 25 device units');
  Compare('as SetViewportExtEx(50, 50)');
  // 100 * 2 / 3 truncated
  scaled := ScaleExtentEmf(7, n, pscaled);
  direct := ScaleExtentEmf(8, n, pdirect);
  Compare('as SetWindowExtEx(66, 66)');
  // a fixed map mode keeps its mapping
  plain := ScaleExtentEmf(5, n, pdirect);
  scaled := ScaleExtentEmf(6, n, pscaled);
  CheckEqual(n, 1, 'ScaleWindowExtEx recorded under MM_LOMETRIC');
  direct := plain;
  Compare('MM_LOMETRIC not scaled');
end;

// an 8x8 bitmap of four colours at 10,10: SetDIBitsToDevice, or
// StretchDIBits at the same size - rendered, and as GDI plays it back;
// Transform 1 scales the world twice, 2 flips it (eM22 -1, eDy 60), 3
// mirrors the viewport (MM_ANISOTROPIC, extent 2,-2, origin 0,100)
function DibToDeviceEmf(Stretch: boolean; out Records: integer;
  out Played: TRect; Transform: integer = 0): RawUtf8;
var
  mf: TMetaFile;
  mc: TMetaFileCanvas;
  bi: TBitmapInfo;
  bits: array[0..63] of cardinal;
  i: integer;
  bytes: RawByteString;
  x: XForm;
begin
  FillChar(bi, SizeOf(bi), 0);
  bi.bmiHeader.biSize := SizeOf(bi.bmiHeader);
  bi.bmiHeader.biWidth := 8;
  bi.bmiHeader.biHeight := 8;
  bi.bmiHeader.biPlanes := 1;
  bi.bmiHeader.biBitCount := 32;
  bi.bmiHeader.biCompression := BI_RGB;
  for i := 0 to 63 do
    case (i div 8 >= 4) and (i mod 8 >= 4) of
      true:
        bits[i] := $0000FF;
    else
      bits[i] := $FF0000 shr (8 * ((i div 8 + i mod 8) mod 3));
    end;
  mf := TMetaFile.Create;
  try
    mf.Width := 100;
    mf.Height := 100;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      if Transform = 3 then
      begin
        SetMapMode(mc.Handle, MM_ANISOTROPIC);
        SetWindowExtEx(mc.Handle, 1, 1, nil);
        SetViewportExtEx(mc.Handle, 2, -2, nil);
        SetViewportOrgEx(mc.Handle, 0, 100, nil);
      end
      else if Transform <> 0 then
      begin
        SetGraphicsMode(mc.Handle, GM_ADVANCED);
        FillChar(x, SizeOf(x), 0);
        x.eM11 := 1;
        x.eM22 := 1;
        if Transform = 1 then
        begin
          x.eM11 := 2;
          x.eM22 := 2;
        end
        else
        begin
          x.eM22 := -1;
          x.eDy := 60;
        end;
        SetWorldTransform(mc.Handle, x);
      end;
      if Stretch then
        StretchDIBits(mc.Handle, 10, 10, 8, 8, 0, 0, 8, 8, @bits, bi,
          DIB_RGB_COLORS, SRCCOPY)
      else
        SetDIBitsToDevice(mc.Handle, 10, 10, 8, 8, 0, 0, 0, 8, @bits, bi,
          DIB_RGB_COLORS);
    finally
      mc.Free;
    end;
    bytes := EmfBytes(mf);
    if Stretch then
      Records := length(EmfRecords(bytes, R_STRETCHDIBITS))
    else
      Records := length(EmfRecords(bytes, R_SETDIBITSTODEVICE));
    result := RenderedEmf(mf);
    Played := PlayedBox(mf);
  finally
    mf.Free;
  end;
end;

// the image placed by the cm before its Do: width, height, left and bottom
// as numbers, whatever digits the compiler writes
function ImageAt(const Txt: RawUtf8; W, H, X, Y: double): boolean;
var
  ops: RawUtf8;
  p: PUtf8Char;
  v: array[0..5] of double;
  i: integer;
begin
  ops := OperandsBefore(Txt, ' Do'#10, ' cm');
  p := pointer(ops);
  for i := 0 to 5 do
    v[i] := GetNextItemDouble(p, ' ');
  result := (abs(v[0] - W) < 0.01) and (abs(v[3] - H) < 0.01) and
    (abs(v[4] - X) < 0.01) and (abs(v[5] - Y) < 0.01);
end;

procedure TPdfImageGoldenTests.MetaFileSetDIBitsToDevice;
var
  dev, stretch: RawUtf8;
  pdev, pstretch: TRect;
  n: integer;
begin
  dev := DibToDeviceEmf(false, n, pdev);
  CheckEqual(n, 1, 'SetDIBitsToDevice recorded');
  stretch := DibToDeviceEmf(true, n, pstretch);
  CheckEqual(n, 1, 'StretchDIBits recorded');
  Check(pdev.Right > pdev.Left, 'GDI: an image played back');
  Check((pdev.Left = pstretch.Left) and (pdev.Top = pstretch.Top) and
    (pdev.Right = pstretch.Right) and (pdev.Bottom = pstretch.Bottom),
    'GDI: the same box for both');
  Check(PosEx('/Subtype/Image', dev) > 0, 'an image drawn');
  CheckEqual(dev, stretch, 'drawn as StretchDIBits');
  // a world twice as large: the point at 20,20, still 8 device pixels -
  // GDI's playback against the untransformed one (pstretch), within the
  // rounding of its frame scale
  pstretch := pdev;
  dev := DibToDeviceEmf(false, n, pdev, 1);
  Check(abs(pdev.Left - 2 * pstretch.Left) <= 1, 'GDI: scaled, the point');
  Check(abs((pdev.Right - pdev.Left) - (pstretch.Right - pstretch.Left)) <= 1,
    'GDI: scaled, the size');
  Check(ImageAt(dev, 6, 6, 15, 821), 'scaled: 6 pt at 15,821');
  // flipped: the point at 10,50, the image upright below it
  dev := DibToDeviceEmf(false, n, pdev, 2);
  Check(abs(pdev.Top - 5 * pstretch.Top) <= 2, 'GDI: flipped, the point');
  Check(abs((pdev.Bottom - pdev.Top) - (pstretch.Bottom - pstretch.Top)) <= 1,
    'GDI: flipped, the size');
  Check(ImageAt(dev, 6, 6, 7.5, 798.5), 'flipped: 6 pt at 7.5,798.5');
  // a mirrored viewport: the point at 20,80, the image upright below it
  dev := DibToDeviceEmf(false, n, pdev, 3);
  Check(abs(pdev.Left - 2 * pstretch.Left) <= 1, 'GDI: mirrored, the point x');
  Check(abs(pdev.Top - 8 * pstretch.Top) <= 3, 'GDI: mirrored, the point y');
  Check(abs((pdev.Bottom - pdev.Top) - (pstretch.Bottom - pstretch.Top)) <= 1,
    'GDI: mirrored, the size');
  Check(ImageAt(dev, 6, 6, 15, 776), 'mirrored: 6 pt at 15,776');
end;

// a sharp corner drawn with an 8 px pen: Kind 0 CreatePen, 1-3
// ExtCreatePen with PS_JOIN_ROUND, PS_JOIN_BEVEL, PS_JOIN_MITER (round
// ends), then a line with BLACK_PEN - Kind 4 as 2 with CreatePen(PS_SOLID,
// 0) for that line; rendered, and as GDI plays it back
function PenJoinEmf(Kind: integer; out Played: TRect): RawUtf8;
const
  JOIN: array[1..4] of cardinal = (PS_JOIN_ROUND, PS_JOIN_BEVEL, PS_JOIN_MITER,
    PS_JOIN_BEVEL);
var
  mf: TMetaFile;
  mc: TMetaFileCanvas;
  lb: TLogBrush;
  pen, thin: HPEN;
  pts: array[0..2] of Windows.TPoint;
begin
  mf := TMetaFile.Create;
  try
    mf.Width := 100;
    mf.Height := 100;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      if Kind = 0 then
        pen := CreatePen(PS_SOLID, 8, 0)
      else
      begin
        lb.lbStyle := BS_SOLID;
        lb.lbColor := 0;
        lb.lbHatch := 0;
        pen := ExtCreatePen(PS_GEOMETRIC or PS_SOLID or PS_ENDCAP_ROUND or
          JOIN[Kind], 8, lb, 0, nil);
      end;
      SelectObject(mc.Handle, pen);
      pts[0].X := 20;
      pts[0].Y := 80;
      pts[1].X := 40;
      pts[1].Y := 20;
      pts[2].X := 60;
      pts[2].Y := 80;
      Polyline(mc.Handle, pts, 3);
      thin := 0;
      if Kind = 4 then
      begin
        thin := CreatePen(PS_SOLID, 0, 0);
        SelectObject(mc.Handle, thin);
      end
      else
        SelectObject(mc.Handle, GetStockObject(BLACK_PEN));
      DeleteObject(pen);
      // the stock pen after it: solid, one pixel
      MoveToEx(mc.Handle, 10, 90, nil);
      LineTo(mc.Handle, 30, 90);
      LineTo(mc.Handle, 30, 70);
      if thin <> 0 then
      begin
        SelectObject(mc.Handle, GetStockObject(BLACK_PEN));
        DeleteObject(thin);
      end;
    finally
      mc.Free;
    end;
    result := RenderedEmf(mf);
    Played := PlayedBox(mf);
  finally
    mf.Free;
  end;
end;

procedure TPdfImageGoldenTests.MetaFilePenJoin;
var
  txt: RawUtf8;
  created, round, bevel, thin, miter: TRect;
begin
  txt := PenJoinEmf(0, created);
  Check(PosEx(#10'1 j'#10, txt) > 0, 'CreatePen: round');
  txt := PenJoinEmf(1, round);
  Check(PosEx(#10'1 j'#10, txt) > 0, 'PS_JOIN_ROUND');
  txt := PenJoinEmf(2, bevel);
  Check(PosEx(#10'2 j'#10, txt) > 0, 'PS_JOIN_BEVEL');
  CheckEqual(OperandsBefore(txt + '#end', '#end', ' j'), '1',
    'BLACK_PEN after it: its own join');
  CheckEqual(OperandsBefore(txt + '#end', '#end', ' w'), '0.75',
    'BLACK_PEN after it: one pixel');
  txt := PenJoinEmf(3, miter);
  Check(PosEx(#10'0 j'#10, txt) > 0, 'PS_JOIN_MITER');
  // GDI: the wide CreatePen pen corners as the round join, not the mitre
  // one, whose tip reaches higher
  CheckEqual(created.Top, round.Top, 'GDI: CreatePen as PS_JOIN_ROUND');
  Check(miter.Top < round.Top, 'GDI: the mitre tip above the round corner');
  // GDI: BLACK_PEN after the wide pen draws as a solid pen of width 0
  PenJoinEmf(4, thin);
  Check((bevel.Left = thin.Left) and (bevel.Top = thin.Top) and
    (bevel.Right = thin.Right) and (bevel.Bottom = thin.Bottom),
    'GDI: BLACK_PEN as CreatePen(PS_SOLID, 0)');
end;

// a red line with a pen of Width px, then a pen of blue and 1 px selected,
// SetPixelV in blue and the red line again: the content from the first
// line's stroke on
function SetPixelEmf(Width: integer): RawUtf8;
var
  mf: TMetaFile;
  mc: TMetaFileCanvas;
  red, blue: HPEN;
  p: PtrInt;
begin
  red := CreatePen(PS_SOLID, Width, $0000FF);
  blue := CreatePen(PS_SOLID, 1, $FF0000);
  mf := TMetaFile.Create;
  try
    mf.Width := 100;
    mf.Height := 100;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      SelectObject(mc.Handle, red);
      MoveToEx(mc.Handle, 10, 10, nil);
      LineTo(mc.Handle, 90, 10);
      SelectObject(mc.Handle, blue);
      SetPixelV(mc.Handle, 50, 50, $FF0000);
      SelectObject(mc.Handle, red);
      LineTo(mc.Handle, 90, 90);
      SelectObject(mc.Handle, GetStockObject(BLACK_PEN));
    finally
      mc.Free;
    end;
    result := RenderedEmf(mf);
  finally
    mf.Free;
    DeleteObject(red);
    DeleteObject(blue);
  end;
  p := PosEx(#10'S'#10, result);
  if p > 0 then
    result := copy(result, p + 2, maxInt)
  else
    result := '';
end;

// the line width set by the last 'w' of Txt, -1 if there is none
function LastLineWidth(const Txt: RawUtf8): double;
var
  p, b: PtrInt;
begin
  result := -1;
  p := length(Txt);
  while (p > 2) and
        not ((Txt[p] = 'w') and (Txt[p - 1] = ' ')) do
    dec(p);
  if p <= 2 then
    exit;
  b := p - 1;
  while (b > 1) and (Txt[b - 1] in ['0'..'9', '.']) do
    dec(b);
  result := GetExtended(pointer(copy(Txt, b, p - 1 - b)));
end;

procedure TPdfImageGoldenTests.MetaFileSetPixel;
var
  txt, dot: RawUtf8;
  p: PtrInt;
  dotw: double;
begin
  txt := SetPixelEmf(1);
  p := PosEx(#10'S'#10, txt);
  dot := copy(txt, 1, p);
  Check(p > 0, 'the dot stroked');
  Check(PosEx('0 0 1 RG', dot) > 0, 'the dot in its colour, the pen of it unwritten');
  txt := SetPixelEmf(5);
  p := PosEx(#10'S'#10, txt);
  dot := copy(txt, 1, p);
  dotw := LastLineWidth(dot);
  Check(dotw > 0, 'one pixel wide after a 5 px line');
  // the red pen after the dot: its colour and its five times wider width
  // written again
  txt := copy(txt, p + 2, maxInt);
  Check(PosEx('1 0 0 RG', txt) > 0, 'the colour after the dot written again');
  CheckSame(LastLineWidth(copy(txt, 1, PosEx(#10'S'#10, txt))), dotw * 5, 1E-3,
    'the width after the dot written again');
end;

// whether GDI plays A and B as the same pixels
function SamePlayedBox(A, B: TMetaFile): boolean;
var
  pa, pb: TRect;
begin
  pa := PlayedBox(A);
  pb := PlayedBox(B);
  result := (pa.Right >= 0) and
            (pa.Left = pb.Left) and
            (pa.Top = pb.Top) and
            (pa.Right = pb.Right) and
            (pa.Bottom = pb.Bottom);
end;

// the box the renderer paints for Iso and for Ani: the same, one path each
function SameRenderedBox(Iso, Ani: TMetaFile): boolean;
var
  pi, pa: TRawUtf8DynArray;
begin
  pi := PaintedPaths(RenderedEmf(Iso));
  pa := PaintedPaths(RenderedEmf(Ani));
  result := (length(pi) = 1) and
            (length(pa) = 1) and
            SameBox(PathBox(pi[0]), PathBox(pa[0]));
end;

procedure TPdfImageGoldenTests.MetaFileIsotropic;
const
  // the reference device of the reported screen: 1512 x 949 px on 300 x 180 mm
  WIDE: array[0..3] of integer = (1512, 949, 300, 180);
var
  i: integer;
  mf: array[boolean] of TMetaFile;
  b: boolean;
  msg: string;
begin
  for i := 0 to high(ISO_STEPS) do
  begin
    msg := Utf8ToString(FormatUtf8('case %', [i]));
    // both on a reference device of square pixels, whatever the screen: GDI
    // and the renderer then agree, and the start of MM_LOMETRIC is isotropic
    mf[true] := nil;
    mf[false] := IsoEmf(i);
    try
      SetIsoDevice(mf[false], 1000, 1000, 250, 250);
      mf[true] := IsoEmf(i, mf[false]);
      SetIsoDevice(mf[true], 1000, 1000, 250, 250);
      // the oracle: GDI plays the steps with the extents of ISO_EXPECTED
      Check(SamePlayedBox(mf[false], mf[true]), msg + ', GDI playback');
      Check(SameRenderedBox(mf[false], mf[true]), msg);
    finally
      for b := false to true do
        mf[b].Free;
    end;
  end;
  // a reference device of pixels wider than high: GDI shrinks the width of
  // 1000 x 1000 on 300 x 300 to 287 (one unit as wide as high in
  // micrometres), the renderer keeps the square of its square pixels
  mf[true] := nil;
  mf[false] := IsoEmf(0);
  try
    mf[true] := IsoEmfWith(0, true, 1000, 1000, 287, 300);
    for b := false to true do
      SetIsoDevice(mf[b], WIDE[0], WIDE[1], WIDE[2], WIDE[3]);
    Check(SamePlayedBox(mf[false], mf[true]), 'wide pixels, GDI playback');
    mf[true].Free;
    mf[true] := nil;
    mf[true] := IsoEmfWith(0, true, 1000, 1000, 300, 300);
    SetIsoDevice(mf[true], WIDE[0], WIDE[1], WIDE[2], WIDE[3]);
    Check(SameRenderedBox(mf[false], mf[true]), 'explicit extents, wide pixels');
  finally
    for b := false to true do
      mf[b].Free;
  end;
  // the start of MM_LOMETRIC (3000 x 1800 on 1512 x -949) is shrunk to
  // square pixels, as the renderer draws them
  mf[true] := nil;
  mf[false] := IsoEmf(9);
  try
    mf[true] := IsoEmfWith(9, true, 3000, 1800, 1512, -907);
    for b := false to true do
      SetIsoDevice(mf[b], WIDE[0], WIDE[1], WIDE[2], WIDE[3]);
    Check(SameRenderedBox(mf[false], mf[true]), 'MM_LOMETRIC start, wide pixels');
  finally
    for b := false to true do
      mf[b].Free;
  end;
end;

// a polygon on 10..50 and four shapes on the same box under a world scale
// World (GM_ADVANCED), at K units per pixel, rendered at the scale Render
function WorldBoxEmf(World: single; K: integer; Render: single): RawUtf8;
var
  mf: TMetaFile;
  mc: TMetaFileCanvas;
  xf: TXForm;
  r: Windows.TRect;
  pts: array[0..3] of Windows.TPoint;
  i: integer;
  dc: HDC;
begin
  mf := TMetaFile.Create;
  try
    mf.Width := 200;
    mf.Height := 200;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      dc := mc.Handle;
      if K > 1 then
      begin
        SetMapMode(dc, MM_ANISOTROPIC);
        SetWindowExtEx(dc, 100 * K, 100 * K, nil);
        SetViewportExtEx(dc, 100, 100, nil);
      end;
      SetGraphicsMode(dc, GM_ADVANCED);
      FillChar(xf, SizeOf(xf), 0);
      xf.eM11 := World;
      xf.eM22 := World;
      SetWorldTransform(dc, xf);
      for i := 0 to 3 do
      begin
        pts[i].X := (10 + 40 * ord(i in [1, 2])) * K;
        pts[i].Y := (10 + 40 * ord(i >= 2)) * K;
      end;
      Windows.Polygon(dc, pts, 4);
      Windows.Rectangle(dc, 10 * K, 10 * K, 50 * K, 50 * K);
      Windows.Ellipse(dc, 10 * K, 10 * K, 50 * K, 50 * K);
      Windows.RoundRect(dc, 10 * K, 10 * K, 50 * K, 50 * K, 16 * K, 16 * K);
      r.Left := 10 * K;
      r.Top := 10 * K;
      r.Right := 50 * K;
      r.Bottom := 50 * K;
      Windows.FillRect(dc, r, GetStockObject(BLACK_BRUSH));
    finally
      mc.Free;
    end;
    result := RenderedEmf(mf, 0, 0, tcAlwaysClip, Render, Render);
  finally
    mf.Free;
  end;
end;

procedure TPdfImageGoldenTests.MetaFileFontCharset;
var
  mf: TMetaFile;
  mc: TMetaFileCanvas;
  lf: TLogFontW;
  fnt, old: HFONT;
  face, txt: SynUnicode;
  i, cs: integer;
  doc: TPdfDocument;
  s: RawByteString;
begin
  { the font cache of the metafile path compared weight, italic and face
    name: the second font reused the first one, registered for the other
    charset }
  Check(EnsureTestFonts, 'the test fonts registered');
  face := SynUnicode(TEST_SYMBOL);
  txt := 'AB';
  mf := TMetaFile.Create;
  doc := TPdfDocument.Create;
  try
    mf.Width := 400;
    mf.Height := 200;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      for cs := 0 to 1 do
      begin
        FillChar(lf, SizeOf(lf), 0);
        lf.lfHeight := -20;
        lf.lfWeight := FW_NORMAL;
        if cs = 0 then
          lf.lfCharSet := ANSI_CHARSET
        else
          lf.lfCharSet := SYMBOL_CHARSET;
        for i := 1 to length(face) do
          lf.lfFaceName[i - 1] := face[i];
        fnt := CreateFontIndirectW(lf);
        old := SelectObject(mc.Handle, fnt);
        ExtTextOutW(mc.Handle, 20, 20 + cs * 50, 0, nil, pointer(txt),
          length(txt), nil);
        SelectObject(mc.Handle, old);
        DeleteObject(fnt);
      end;
    finally
      mc.Free;
    end;
    doc.CompressionMethod := cmNone;
    doc.EmbeddedTTF := true;
    doc.AddPage;
    RenderMetaFile(doc.Canvas, mf);
    s := SaveToString(doc);
  finally
    doc.Free;
    mf.Free;
  end;
  CheckEqual(CountOccurrences('/Type/FontDescriptor', s), 2,
    'one font for each charset');
end;

procedure TPdfImageGoldenTests.MetaFileWorldBoxes;
const
  WORLD: array[0..4] of single = (1, 2, 0.5, 3, 1.5);
  RENDER: array[0..1] of single = (1, -1);
  PX = 0.75; // one device pixel at 96 dpi
var
  w, k, i, s: integer;
  paths: TRawUtf8DynArray;
  poly, incl, b: TPdfBox;
  msg: string;
begin
  { GM_ADVANCED records Rectangle, Ellipse and RoundRect as called and GDI
    paints them with the right and bottom edges: 81 device pixels for
    10..50 under a world scale of 2, 21 under 0.5 (measured on a memory
    DC). BoxInclI added one logical unit per device pixel of the map mode,
    not divided by the world factor: 82 and 20.5. FillRect stays exclusive.
    Rendered at a negative scale, the device's right and bottom are the
    left and top of the page }
  for s := 0 to high(RENDER) do
  for k := 1 to 2 do
    for w := 0 to high(WORLD) do
    begin
      msg := Utf8ToString(FormatUtf8('world % at % units per pixel, scale %',
        [WORLD[w], 1 + 9 * (k - 1), RENDER[s]]));
      paths := PaintedPaths(WorldBoxEmf(WORLD[w], 1 + 9 * (k - 1), RENDER[s]));
      if CheckFailed(length(paths) = 5, msg) then
        continue;
      poly := PathBox(paths[0]);
      // one device pixel more, right and bottom
      if RENDER[s] > 0 then
        incl := PdfBox(poly.Left, poly.Top - PX, poly.Width + PX,
          poly.Height + PX)
      else
        incl := PdfBox(poly.Left - PX, poly.Top, poly.Width + PX,
          poly.Height + PX);
      for i := 1 to 4 do
      begin
        b := PathBox(paths[i]);
        if i = 4 then
          Check(SameBox(b, poly), msg) // FillRect
        else
          Check(SameBox(b, incl), msg);
      end;
    end;
end;

// a bitmap on 10..50 at K logical units per pixel, alone in the metafile
function BitmapBoundsEmf(K: integer): RawUtf8;
var
  mf: TMetaFile;
  mc: TMetaFileCanvas;
  bmi: TBitmapInfo;
  pix: array[0..15] of cardinal;
  i: integer;
begin
  mf := TMetaFile.Create;
  try
    mf.Width := 100;
    mf.Height := 100;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      if K > 1 then
      begin
        SetMapMode(mc.Handle, MM_ANISOTROPIC);
        SetWindowExtEx(mc.Handle, 100 * K, 100 * K, nil);
        SetViewportExtEx(mc.Handle, 100, 100, nil);
      end;
      FillChar(bmi, SizeOf(bmi), 0);
      bmi.bmiHeader.biSize := SizeOf(bmi.bmiHeader);
      bmi.bmiHeader.biWidth := 4;
      bmi.bmiHeader.biHeight := 4;
      bmi.bmiHeader.biPlanes := 1;
      bmi.bmiHeader.biBitCount := 32;
      for i := 0 to high(pix) do
        pix[i] := cardinal(i) * $00101010;
      StretchDIBits(mc.Handle, 10 * K, 10 * K, 40 * K, 40 * K, 0, 0, 4, 4,
        @pix, bmi, DIB_RGB_COLORS, SRCCOPY);
    finally
      mc.Free;
    end;
    result := RenderedEmf(mf);
  finally
    mf.Free;
  end;
end;

// text in Arial of 20 device pixels at K logical units per pixel, rendered
// with tcClipExplicit: clipped to the bounds of its record
function TextBoundsEmf(K: integer): RawUtf8;
var
  mf: TMetaFile;
  mc: TMetaFileCanvas;
  lf: TLogFontW;
  f: HFONT;
begin
  FillChar(lf, SizeOf(lf), 0);
  lf.lfHeight := -20 * K;
  Utf8ToWideChar(@lf.lfFaceName, 'Arial');
  f := CreateFontIndirectW(lf);
  mf := TMetaFile.Create;
  try
    mf.Width := 200;
    mf.Height := 100;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      if K > 1 then
      begin
        SetMapMode(mc.Handle, MM_ANISOTROPIC);
        SetWindowExtEx(mc.Handle, 100 * K, 100 * K, nil);
        SetViewportExtEx(mc.Handle, 100, 100, nil);
      end;
      SelectObject(mc.Handle, f);
      SetBkMode(mc.Handle, TRANSPARENT);
      TextOutW(mc.Handle, 10 * K, 10 * K, 'Bounds', 6);
      SelectObject(mc.Handle, GetStockObject(SYSTEM_FONT));
    finally
      mc.Free;
    end;
    result := RenderedEmf(mf, 0, 0, tcClipExplicit);
  finally
    mf.Free;
    DeleteObject(f);
  end;
end;

// the content stream of the page: the first stream of Txt
function FirstStream(const Txt: RawUtf8): RawUtf8;
var
  p: PtrInt;
begin
  p := PosEx('stream'#10, Txt);
  result := copy(Txt, p, PosEx('endstream', Txt, p) - p);
end;

procedure TPdfImageGoldenTests.MetaFileBitmapBounds;
var
  px, mapped: RawUtf8;
  clip, b: TPdfBox;
  at: PtrInt;
  k: integer;
begin
  { the bounds of EMR_HEADER clip a bitmap without a region: device pixels,
    the right and bottom ones included, which BoxI took as exclusive
    logical units less one - a bitmap at the edge lost two pixels }
  for k := 0 to 1 do
  begin
    px := FirstStream(BitmapBoundsEmf(1 + 9 * k));
    Check((PosEx(' Do'#10, px) > 0) and
          (Abs(OperandAt(px, #10'W'#10, 0, 2) - OperandAt(px, ' cm'#10, 0, 0)) < 0.02) and
          (Abs(OperandAt(px, #10'W'#10, 0, 3) - OperandAt(px, ' cm'#10, 0, 3)) < 0.02) and
          (Abs(OperandAt(px, #10'W'#10, 0, 0) - OperandAt(px, ' cm'#10, 0, 4)) < 0.02) and
          (Abs(OperandAt(px, #10'W'#10, 0, 1) - OperandAt(px, ' cm'#10, 0, 5)) < 0.02),
      'the bitmap within its clip');
  end;
  { the bounds of an ExtTextOut, tcClipExplicit, are device pixels too, but
    were mapped as logical units: ten times too small at 10 per pixel }
  px := TextBoundsEmf(1);
  mapped := TextBoundsEmf(10);
  Check(LastClip(px, PosEx(#10'BT'#10, px), clip, at) and
        (clip.Width > 20), 'the text clipped to its bounds');
  Check(LastClip(mapped, PosEx(#10'BT'#10, mapped), b, at) and
        SameBox(b, clip), 'the same bounds at 10 units per pixel');
end;

// a bitmap on 10..50 after an empty clip: two disjoint IntersectClipRect
// (Kind 0) or SelectClipRgn of an empty region (Kind 1)
function EmptyClipEmf(Kind: integer): RawUtf8;
var
  mf: TMetaFile;
  mc: TMetaFileCanvas;
  bmi: TBitmapInfo;
  pix: array[0..15] of cardinal;
  i: integer;
  rgn: HRGN;
begin
  mf := TMetaFile.Create;
  try
    mf.Width := 100;
    mf.Height := 100;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      if Kind = 0 then
      begin
        IntersectClipRect(mc.Handle, 10, 10, 20, 20);
        IntersectClipRect(mc.Handle, 30, 30, 40, 40);
      end
      else
      begin
        rgn := CreateRectRgn(0, 0, 0, 0);
        SelectClipRgn(mc.Handle, rgn);
        DeleteObject(rgn);
      end;
      FillChar(bmi, SizeOf(bmi), 0);
      bmi.bmiHeader.biSize := SizeOf(bmi.bmiHeader);
      bmi.bmiHeader.biWidth := 4;
      bmi.bmiHeader.biHeight := 4;
      bmi.bmiHeader.biPlanes := 1;
      bmi.bmiHeader.biBitCount := 32;
      for i := 0 to high(pix) do
        pix[i] := cardinal(i) * $00101010;
      StretchDIBits(mc.Handle, 10, 10, 40, 40, 0, 0, 4, 4,
        @pix, bmi, DIB_RGB_COLORS, SRCCOPY);
    finally
      mc.Free;
    end;
    result := RenderedEmf(mf);
  finally
    mf.Free;
  end;
end;

procedure TPdfImageGoldenTests.MetaFileEmptyClip;
var
  k: integer;
  txt: RawUtf8;
  clip: TPdfBox;
  draw, at: PtrInt;
begin
  { GDI records SelectClipRgn of an empty region as EMR_EXTSELECTCLIPRGN
    without a rectangle: its clip was 'n h W n', no path at all, which a
    viewer may take as no clip; it is an empty box now, as two disjoint
    IntersectClipRect give - the bitmap after it is clipped away }
  for k := 0 to 1 do
  begin
    txt := EmptyClipEmf(k);
    draw := PosEx(' Do'#10, txt);
    Check((draw > 0) and
          LastClip(txt, draw, clip, at) and
          (clip.Width * clip.Height = 0) and
          ClipHolds(txt, at, draw),
      Utf8ToString(FormatUtf8('kind %: the bitmap under an empty clip', [k])));
  end;
end;

// a rectangle and text under the world transform M11, M12, M21, M22 moved
// to 300,100; Prior: after a scale by 2 and a move by 50
function WorldRotationEmf(M11, M12, M21, M22: single; Prior: boolean): RawUtf8;
var
  mf: TMetaFile;
  mc: TMetaFileCanvas;
  xf: TXForm;
  lf: TLogFontW;
  f: HFONT;
  dc: HDC;
begin
  FillChar(lf, SizeOf(lf), 0);
  lf.lfHeight := -20;
  Utf8ToWideChar(@lf.lfFaceName, 'Arial');
  f := CreateFontIndirectW(lf);
  mf := TMetaFile.Create;
  try
    mf.Width := 400;
    mf.Height := 400;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      dc := mc.Handle;
      SetGraphicsMode(dc, GM_ADVANCED);
      SelectObject(dc, f);
      SetBkMode(dc, TRANSPARENT);
      FillChar(xf, SizeOf(xf), 0);
      if Prior then
      begin
        xf.eM11 := 2;
        xf.eM22 := 2;
        xf.eDx := 50;
        xf.eDy := 50;
        SetWorldTransform(dc, xf);
      end;
      xf.eM11 := M11;
      xf.eM12 := M12;
      xf.eM21 := M21;
      xf.eM22 := M22;
      xf.eDx := 300;
      xf.eDy := 100;
      SetWorldTransform(dc, xf);
      Windows.Rectangle(dc, 10, 10, 50, 50);
      TextOutW(dc, 40, 40, 'Turned', 6);
      SelectObject(dc, GetStockObject(SYSTEM_FONT));
    finally
      mc.Free;
    end;
    result := RenderedEmf(mf);
  finally
    mf.Free;
    DeleteObject(f);
  end;
end;

procedure TPdfImageGoldenTests.MetaFileWorldRotation;
const
  // a rotation by 90 and by 30 degrees, a shear
  M: array[0..2, 0..3] of single = ((0, 1, -1, 0),
    (0.866025, 0.5, -0.5, 0.866025), (1, 0, 0.5, 1));
var
  i: integer;
  fresh, prior: RawUtf8;
  a, b: TRawUtf8DynArray;
  msg: string;
begin
  { a rotation or a shear kept the scale and the move of the transform
    before it: what was drawn depended on it (the turned text of emf_world
    twice its size); without the factor and offset, the same drawing.
    The text matrix negated all four terms: right at 90 and 270 degrees
    only, a text at 30 degrees was drawn at 150 }
  for i := 0 to high(M) do
  begin
    msg := Utf8ToString(FormatUtf8('matrix %', [i]));
    fresh := WorldRotationEmf(M[i, 0], M[i, 1], M[i, 2], M[i, 3], false);
    prior := WorldRotationEmf(M[i, 0], M[i, 1], M[i, 2], M[i, 3], true);
    a := PaintedPaths(fresh);
    b := PaintedPaths(prior);
    Check((length(a) = 1) and
          (length(b) = 1) and
          SameBox(PathBox(a[0]), PathBox(b[0])), msg);
    CheckEqual(LastTextState(prior, '(Turned) Tj'),
      LastTextState(fresh, '(Turned) Tj'), StringToUtf8(msg));
    // the text matrix of a rotation: Y goes down in GDI, up in PDF
    if i < 2 then
      Check((Abs(OperandAt(fresh, ' Tm'#10, 0, 0) - M[i, 0]) < 0.01) and
            (Abs(OperandAt(fresh, ' Tm'#10, 0, 1) + M[i, 1]) < 0.01) and
            (Abs(OperandAt(fresh, ' Tm'#10, 0, 2) + M[i, 2]) < 0.01) and
            (Abs(OperandAt(fresh, ' Tm'#10, 0, 3) - M[i, 3]) < 0.01),
        msg + ': the text turned as GDI turns it');
  end;
end;

// a rectangle 10..50 with a pen 3 wide and text at 40,40 under the world
// scale M11, M22, moved back into the picture where negative, the viewport's
// origin at 20,10; Reference: the same rectangle and pen at the page's
// coordinates, no transform, and the text aligned where GDI's mirrored one is
function WorldReflectionEmf(M11, M22: single; Reference: boolean): RawUtf8;
var
  mf: TMetaFile;
  mc: TMetaFileCanvas;
  xf: TXForm;
  lf: TLogFontW;
  f: HFONT;
  pen: HPEN;
  dc: HDC;
  dx, dy: single;
  x1, x2, y1, y2: integer;
begin
  FillChar(lf, SizeOf(lf), 0);
  lf.lfHeight := -20;
  lf.lfUnderline := 1;
  Utf8ToWideChar(@lf.lfFaceName, 'Arial');
  f := CreateFontIndirectW(lf);
  dx := 100 * Abs(M11) * ord(M11 < 0);
  dy := 100 * Abs(M22) * ord(M22 < 0);
  if Reference then
    pen := CreatePen(PS_SOLID, round(3 * Abs(M11)), 0)
  else
    pen := CreatePen(PS_SOLID, 3, 0);
  mf := TMetaFile.Create;
  try
    mf.Width := 400;
    mf.Height := 400;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      dc := mc.Handle;
      SetGraphicsMode(dc, GM_ADVANCED);
      SetViewportOrgEx(dc, 20, 10, nil);
      SelectObject(dc, f);
      SelectObject(dc, pen);
      SetBkMode(dc, TRANSPARENT);
      x1 := round(M11 * 10 + dx);
      x2 := round(M11 * 50 + dx);
      y1 := round(M22 * 10 + dy);
      y2 := round(M22 * 50 + dy);
      if Reference then
      begin
        Windows.Rectangle(dc, MinPtrInt(x1, x2), MinPtrInt(y1, y2),
          MaxPtrInt(x1, x2), MaxPtrInt(y1, y2));
        // mirrored on X, the text ends at the reference point; on Y, it
        // stands on it
        if (M11 < 0) <> (M22 < 0) then
        begin
          SetTextAlign(dc, TA_RIGHT * ord(M11 < 0) + TA_BOTTOM * ord(M22 < 0));
          TextOutW(dc, round(M11 * 40 + dx), round(M22 * 40 + dy), 'Mirror', 6);
        end;
      end
      else
      begin
        FillChar(xf, SizeOf(xf), 0);
        xf.eM11 := M11;
        xf.eM22 := M22;
        xf.eDx := dx;
        xf.eDy := dy;
        SetWorldTransform(dc, xf);
        Windows.Rectangle(dc, 10, 10, 50, 50);
        if (M11 < 0) and
           (M22 < 0) then
          SetTextAlign(dc, TA_BASELINE); // the glyphs' start: the point
        TextOutW(dc, 40, 40, 'Mirror', 6);
      end;
      SelectObject(dc, GetStockObject(SYSTEM_FONT));
      SelectObject(dc, GetStockObject(BLACK_PEN));
    finally
      mc.Free;
    end;
    result := RenderedEmf(mf);
  finally
    mf.Free;
    DeleteObject(f);
    DeleteObject(pen);
  end;
end;

// underlined text turned by 90 degrees (lfEscapement) under the world scale
// M11, M22, moved back into the picture; InPath: filled as a GDI path
function MirroredTurnedEmf(M11, M22: single; InPath: boolean): RawUtf8;
var
  mf: TMetaFile;
  mc: TMetaFileCanvas;
  xf: TXForm;
  lf: TLogFontW;
  f: HFONT;
  dc: HDC;
begin
  FillChar(lf, SizeOf(lf), 0);
  lf.lfHeight := -20;
  lf.lfEscapement := 900;
  lf.lfUnderline := 1;
  Utf8ToWideChar(@lf.lfFaceName, 'Arial');
  f := CreateFontIndirectW(lf);
  mf := TMetaFile.Create;
  try
    mf.Width := 400;
    mf.Height := 400;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      dc := mc.Handle;
      SetGraphicsMode(dc, GM_ADVANCED);
      SelectObject(dc, f);
      SetBkMode(dc, TRANSPARENT);
      FillChar(xf, SizeOf(xf), 0);
      xf.eM11 := M11;
      xf.eM22 := M22;
      xf.eDx := 200 * ord(M11 < 0);
      xf.eDy := 200 * ord(M22 < 0);
      SetWorldTransform(dc, xf);
      if InPath then
        BeginPath(dc);
      TextOutW(dc, 60, 120, 'Turned', 6);
      if InPath then
      begin
        EndPath(dc);
        FillPath(dc);
      end;
      SelectObject(dc, GetStockObject(SYSTEM_FONT));
    finally
      mc.Free;
    end;
    result := RenderedEmf(mf);
  finally
    mf.Free;
    DeleteObject(f);
  end;
end;

// the lowest and highest projection of the l points of Path on the line of
// the glyphs (Tm of Txt): along it from where they start
procedure GlyphProjections(const Txt, Path: RawUtf8; out Lo, Hi: double);
var
  lines: TRawUtf8DynArray;
  i: PtrInt;
  a, b, e, f, n, x, y, d: double;
begin
  a := OperandAt(Txt, ' Tm'#10, 0, 0);
  b := OperandAt(Txt, ' Tm'#10, 0, 1);
  e := OperandAt(Txt, ' Tm'#10, 0, 4);
  f := OperandAt(Txt, ' Tm'#10, 0, 5);
  n := Sqrt(a * a + b * b);
  Lo := 1E9;
  Hi := -1E9;
  lines := nil;
  CsvToRawUtf8DynArray(pointer(Path), lines, #10);
  for i := 0 to high(lines) do
    if (length(lines[i]) > 2) and
       (copy(lines[i], length(lines[i]) - 1, 2) = ' l') then
    begin
      x := GetExtended(pointer(GetCsvItem(pointer(lines[i]), 0, ' ')));
      y := GetExtended(pointer(GetCsvItem(pointer(lines[i]), 1, ' ')));
      d := ((x - e) * a + (y - f) * b) / n;
      if d < Lo then
        Lo := d;
      if d > Hi then
        Hi := d;
    end;
end;

procedure TPdfImageGoldenTests.MetaFileWorldReflection;
const
  M: array[0..4, 0..1] of single = ((-1, 1), (1, -1), (-1, -1), (-2, -2),
    (-1, -2));
var
  i, k: integer;
  lo, hi: double;
  txt, ref: RawUtf8;
  a, b: TRawUtf8DynArray;
  msg: string;
begin
  { a reflection (a negative scale, no shear) was not applied at all: what
    was drawn under it stayed where it was. A scale with negative factors
    mirrors the shapes on the page, with a positive line width; a turn by
    180 degrees (both negative) turns the text too, at the scale's size.
    The world transform comes before the viewport's origin: it was applied
    after it; and the upright glyphs stand where GDI's mirrored ones are }
  for i := 0 to high(M) do
  begin
    msg := Utf8ToString(FormatUtf8('scale % %', [M[i, 0], M[i, 1]]));
    txt := WorldReflectionEmf(M[i, 0], M[i, 1], false);
    ref := WorldReflectionEmf(M[i, 0], M[i, 1], true);
    a := PaintedPaths(txt);
    b := PaintedPaths(ref);
    Check((length(a) >= 1) and
          (length(b) >= 1) and
          SameBox(PathBox(a[0]), PathBox(b[0])), msg);
    Check(Abs(OperandAt(txt, ' w'#10, 0, 0) - OperandAt(ref, ' w'#10, 0, 0)) < 0.01,
      msg + ': the line width');
    if (M[i, 0] < 0) and
       (M[i, 1] < 0) then
    begin
      // the device point of 40,40 under the scale, at 0.75 pt per pixel
      Check((OperandAt(txt, ' Tm'#10, 0, 0) < 0) and
            (OperandAt(txt, ' Tm'#10, 0, 3) < 0) and
            (Abs(OperandAt(txt, ' Tm'#10, 0, 4) -
              (M[i, 0] * 40 + 100 * Abs(M[i, 0]) + 20) * 0.75) < 0.05) and
            (Abs(OperandAt(txt, ' Tm'#10, 0, 5) - (842 -
              (M[i, 1] * 40 + 100 * Abs(M[i, 1]) + 10) * 0.75)) < 0.05),
        msg + ': the text turned by 180 degrees');
      Check(Abs(LastFontSize(txt, '(Mirror) Tj') * Abs(OperandAt(txt, ' Tm'#10, 0, 0)) -
        15 * Abs(M[i, 1])) < 0.05, msg + ': in the size of the scale');
      // its underline turned with it: to the left, above the baseline
      if length(a) = 2 then
      begin
        GlyphProjections(txt, a[1], lo, hi);
        Check((lo > -0.5) and
              (hi > 5) and
              (PathBox(a[1]).Top > OperandAt(txt, ' Tm'#10, 0, 5)),
          msg + ': its underline turned');
      end
      else
        Check(false, msg + ': its underline turned');
      // and under a font's angle, which turns the glyphs without the world
      for k := 0 to 1 do
      begin
        txt := MirroredTurnedEmf(M[i, 0], M[i, 1], k = 1);
        a := PaintedPaths(txt);
        if length(a) = 0 then
          Check(false, msg + ': the turned underline drawn')
        else
        begin
          GlyphProjections(txt, a[0], lo, hi);
          Check((lo > -0.5) and
                (hi > 5), msg + ': the underline along the font''s glyphs');
        end;
      end;
    end
    else
    begin
      Check((Abs(OperandAt(txt, ' Td'#10, 0, 0) - OperandAt(ref, ' Td'#10, 0, 0)) < 0.05) and
            (Abs(OperandAt(txt, ' Td'#10, 0, 1) - OperandAt(ref, ' Td'#10, 0, 1)) < 0.05),
        msg + ': the text where GDI mirrors it');
      Check((length(a) = 2) and
            (length(b) = 2) and
            SameBox(PathBox(a[1]), PathBox(b[1])), msg + ': its underline');
      // turned by the font: the underline, alone or a figure of a path,
      // goes the way the glyphs go from their start
      for k := 0 to 1 do
      begin
        txt := MirroredTurnedEmf(M[i, 0], M[i, 1], k = 1);
        a := PaintedPaths(txt);
        if length(a) = 0 then
          Check(false, msg + ': the turned underline drawn')
        else
        begin
          GlyphProjections(txt, a[0], lo, hi);
          Check((lo > -0.5) and
                (hi > 5), msg + ': the turned underline along the glyphs');
        end;
      end;
    end;
  end;
end;

procedure TPdfImageGoldenTests.MetaFileRecordLayout;
var
  mf: TMetaFile;
  mc: TMetaFileCanvas;
  lb: TLogBrush;
  bytes: RawByteString;
  txt: RawUtf8;
begin
  { the windows unit of FPC 3.2.2 declares EMR_CREATEBRUSHINDIRECT and
    EMR_EXTCREATEPEN with the native LOGBRUSH and EXTLOGPEN, whose ULONG_PTR
    hatch moves the fields on Win64: every brush and extended pen was black }
  mf := TMetaFile.Create;
  try
    mf.Width := 100;
    mf.Height := 100;
    mc := TMetaFileCanvas.Create(mf, 0);
    try
      DeleteObject(SelectObject(mc.Handle, CreateSolidBrush(RGB(255, 0, 0))));
      Windows.Rectangle(mc.Handle, 10, 10, 50, 50);
      lb.lbStyle := BS_SOLID;
      lb.lbColor := RGB(0, 0, 255);
      lb.lbHatch := 0;
      DeleteObject(SelectObject(mc.Handle,
        ExtCreatePen(PS_GEOMETRIC or PS_SOLID, 4, lb, 0, nil)));
      MoveToEx(mc.Handle, 10, 80, nil);
      LineTo(mc.Handle, 90, 80);
    finally
      mc.Free;
    end;
    bytes := EmfBytes(mf);
    Check(length(EmfRecords(bytes, R_CREATEBRUSHINDIRECT)) > 0,
      'recorded as EMR_CREATEBRUSHINDIRECT');
    CheckEqual(length(EmfRecords(bytes, R_EXTCREATEPEN)), 1,
      'recorded as EMR_EXTCREATEPEN');
    txt := RenderedEmf(mf);
  finally
    mf.Free;
  end;
  Check(PosEx(#10'1 0 0 rg'#10, txt) > 0, 'the brush colour');
  Check(PosEx(#10'0 0 1 RG'#10, txt) > 0, 'the extended pen colour');
end;

{$else}

procedure TPdfImageGoldenTests.MetaFileCanvas;
var
  i: integer;
begin
  for i := 1 to 6 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFileRender;
var
  i: integer;
begin
  for i := 1 to 5 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFileForm;
var
  i: integer;
begin
  for i := 1 to 9 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFileFormState;
var
  i: integer;
begin
  for i := 1 to 8 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFileWorldTransform;
var
  i: integer;
begin
  for i := 1 to 8 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFileAlphaBlend;
var
  i: integer;
begin
  for i := 1 to 3 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFilePolyPolyline;
var
  i: integer;
begin
  for i := 1 to 4 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFileRestoreDC;
var
  i: integer;
begin
  for i := 1 to 5 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFileClipRestoreDC;
var
  i: integer;
begin
  for i := 1 to 24 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFileUnderlineClipped;
var
  i: integer;
begin
  for i := 1 to 2 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFileNullPenLines;
var
  i: integer;
begin
  for i := 1 to 6 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFileLineAfterEndedPath;
var
  i: integer;
begin
  for i := 1 to 24 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFileSetPixelWidth0Pen;
var
  i: integer;
begin
  for i := 1 to 4 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFileNegativeScalePen;
var
  i: integer;
begin
  for i := 1 to 4 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFileTextPdy;
var
  i: integer;
begin
  for i := 1 to 7 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFileOpaqueBackground;
var
  i: integer;
begin
  for i := 1 to 7 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFileBitmapRasterOps;
var
  i: integer;
begin
  for i := 1 to 12 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFileMaskBlt;
var
  i: integer;
begin
  for i := 1 to 6 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFileBitmapPixels;
var
  i: integer;
begin
  for i := 1 to 4 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFileStretchDIBitsPatCopy;
var
  i: integer;
begin
  for i := 1 to 5 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFileMalformedPolyCounts;
var
  i: integer;
begin
  for i := 1 to 8 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFileBitmapOutsideRecord;
var
  i: integer;
begin
  for i := 1 to 12 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFileMalformedRegion;
var
  i: integer;
begin
  for i := 1 to 6 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFileMalformedText;
var
  i: integer;
begin
  for i := 1 to 9 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFileForeignComments;
var
  i: integer;
begin
  for i := 1 to 12 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFilePatternBrush;
var
  i: integer;
begin
  for i := 1 to 10 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFileClipRecords;
var
  i: integer;
begin
  for i := 1 to 8 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFileScaleExtents;
var
  i: integer;
begin
  for i := 1 to 16 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFileSetDIBitsToDevice;
var
  i: integer;
begin
  for i := 1 to 16 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFilePenJoin;
var
  i: integer;
begin
  for i := 1 to 9 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFileSetPixel;
var
  i: integer;
begin
  for i := 1 to 5 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFileLineAfterPathBracket;
var
  i: integer;
begin
  for i := 1 to 8 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFileCurrentPositionAfterPoly;
var
  i: integer;
begin
  for i := 1 to 36 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFilePolyDraw;
var
  i: integer;
begin
  for i := 1 to 22 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFileTextInPath;
var
  i: integer;
begin
  for i := 1 to 74 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFileMarkedContentInPath;
var
  i: integer;
begin
  for i := 1 to 12 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFileTransformAfterPath;
var
  i: integer;
begin
  for i := 1 to 5 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFileScaledRotation;
var
  i: integer;
begin
  for i := 1 to 4 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFileAnsiText;
var
  i: integer;
begin
  for i := 1 to 6 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFileAnsiStockFont;
var
  i: integer;
begin
  for i := 1 to 4 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFileBackgroundAligned;
var
  i: integer;
begin
  for i := 1 to 16 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFileStockFontMetrics;
var
  i: integer;
begin
  for i := 1 to 29 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFileStockCodePages;
var
  i: integer;
begin
  for i := 1 to 6 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFileDIBitsKept;
var
  i: integer;
begin
  for i := 1 to 4 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFilePrinterRes;
var
  i: integer;
begin
  for i := 1 to 3 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFileBoxes;
var
  i: integer;
begin
  for i := 1 to 21 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFileNoStrayN;
var
  i: integer;
begin
  for i := 1 to 19 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFileClipBoxes;
var
  i: integer;
begin
  for i := 1 to 66 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFileIsotropic;
var
  i: integer;
begin
  for i := 1 to 30 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFileFontCharset;
begin
  Check(true, 'SKIP: metafiles are Windows only');
  Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFileWorldBoxes;
var
  i: integer;
begin
  for i := 1 to 100 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFileBitmapBounds;
var
  i: integer;
begin
  for i := 1 to 4 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFileEmptyClip;
var
  i: integer;
begin
  for i := 1 to 2 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFileWorldRotation;
var
  i: integer;
begin
  for i := 1 to 8 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFileWorldReflection;
var
  i: integer;
begin
  for i := 1 to 33 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

procedure TPdfImageGoldenTests.MetaFileRecordLayout;
var
  i: integer;
begin
  for i := 1 to 4 do
    Check(true, 'SKIP: metafiles are Windows only');
end;

{$endif OSWINDOWS}

{$endif PDF_HASVCLCANVAS}

end.
