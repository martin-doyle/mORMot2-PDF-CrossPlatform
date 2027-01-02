/// Cross-Platform PDF Engine: VCL/LCL Canvas Adapter
// - this unit is a part of the Open Source Synopse mORMot framework 2,
// licensed under a MPL/GPL/LGPL three license - see LICENSE.md
unit mormot.pdf.canvas;

{
  *****************************************************************************

    VCL/LCL Adapter of the PDF Engine
    - TPdfVclCanvas: the TCanvas bridge
    - TPdfDocumentGdi for GDI/TCanvas rendering support
    (the bridge with TPdfDocumentVcl and the TBitmap/TGraphic images on every
    platform; TPdfDocumentGdi and the paper size and resolution of the
    current printer on Windows; needs the VCL or the LCL: not for Delphi on
    Linux or Android)

  *****************************************************************************
}

interface

{$I mormot.defines.inc}

{$I mormot.pdf.defines.inc} // the same switches as mormot.pdf

// the LCL declares the TCanvas drawing methods virtual, Delphi 7's VCL does
// not: there they are reintroduced, and only a TPdfVclCanvas reference
// reaches them - a call through TCanvas bypasses the bridge; FillRect,
// Polyline, Polygon and StretchDraw are reintroduced on FPC as well
{$ifdef FPC}
  {$define PDF_CANVASVIRTUAL}
{$endif FPC}

uses
  {$ifdef OSWINDOWS}
  windows,
  winspool,
  {$endif OSWINDOWS}
  {$ifdef OSWINDOWS}
  mormot.lib.uniscribe, // GdiScreenLogPixels; the engine uses it as well
  {$endif OSWINDOWS}
  mormot.lib.core,
  {$ifdef FPC}
  lcltype,
  lclproc,
  lclintf,
  graphtype,    // TRawImageDescription
  intfgraphics, // TLazIntfImage: the LCL's reader of any raw image layout
  fpimage,      // TFPColor
  {$ifdef USE_METAFILE}
  mormot.ui.core, // for TMetaFile definition
  {$endif USE_METAFILE}
  {$endif FPC}
  {$ifdef NEEDVCLPREFIX}
  vcl.graphics,
  {$else}
  graphics,
  {$endif NEEDVCLPREFIX}
  sysutils,
  types,
  classes,
  math,
  {$ifdef USE_SYNGDIPLUS}
  mormot.ui.gdiplus,
  {$else}
  {$ifdef OSWINDOWS}
  jpeg,
  {$endif OSWINDOWS}
  {$endif USE_SYNGDIPLUS}
  mormot.core.base,
  mormot.core.os,
  mormot.core.unicode,
  mormot.core.text,
  mormot.core.buffers,
  mormot.pdf;


{ ************ TPdfVclCanvas: the TCanvas bridge }

{$ifdef USE_GRAPHICS_UNIT}

type
  /// coordinate scaling state used by TPdfVclCanvas
  TPdfVclScale = record
    // origin offset in PDF points
    OriginX, OriginY: single;
    // pixels-per-point ratio (screen DPI / 72)
    ScaleX, ScaleY: single;
  end;

  // forward declaration
  TPdfDocumentVcl = class;

  /// TCanvas descendant that records draw operations directly into a TPdfCanvas
  // - replaces TMetaFileCanvas + TPdfEnum for cross-platform use
  // - synchronizes Pen/Brush/Font state to PDF graphics state before each draw
  TPdfVclCanvas = class(TCanvas)
  private
    fPdfCanvas: TPdfCanvas;
    fPdfDoc: TPdfDocumentVcl;
    fScale: TPdfVclScale;
    fMeasureDC: HDC; // dummy DC so the LCL fallback works without a widget
    fMeasurer: TPdfFontMeasurer; // metrics of the font the PDF really uses
    // cached state for SetFont (expensive) and SetRGBStrokeColor
    fLastFontName: string;
    fLastFontSize: integer;
    fLastFontStyle: TFontStyles;
    fLastFontCharset: TFontCharset; // keys the registered font, as the name
    fLastFontColor: TColor;
    // the WinAnsi instance SetFont selected: compared, never dereferenced
    fLastPdfWinAnsi: pointer;
    fLastPdfFontSize: single;
    fStateValid: boolean;
    fPenDashed: boolean; // the dash pattern in force may not be solid
    fDashPage: TPdfPage; // where SyncPen last ran or ResetState found
    fDashRestores: cardinal; // GStateRestores then
    fDashDepth: integer; // the GStateDepth SyncPen last wrote a pattern at
    /// convert pixel X coordinate to PDF point
    function PxToPtX(AX: integer): single;
    /// convert pixel Y coordinate to PDF point (flips Y axis)
    function PxToPtY(AY: integer): single;
    /// convert fractional pixel Y coordinate to PDF point (flips Y axis)
    // - AY is a double, not to narrow a sum the compiler evaluates wider
    function PxToPtYF(const AY: double): single;
    /// height of the page being drawn, in PDF points: the Y flip's reference
    function PageHeightPt: single;
    /// sync pen state to PDF if changed
    procedure SyncPen;
    /// sync brush state to PDF if changed
    procedure SyncBrush;
    /// sync font state to PDF if changed
    procedure SyncFont;
    /// the image XObject of AGraphic, '' if it draws nothing
    function GraphicXObject(AGraphic: TGraphic): PdfString;
    /// select the current Font on fMeasurer; false = fall back to the LCL
    function SetupMeasureFace: boolean;
    /// apply the PDF fill+stroke operation based on current brush/pen
    procedure FillAndStroke;
    /// true when a hollow brush and a null pen leave nothing to paint: no
    // path is written at all
    function Invisible: boolean;
    /// draw already decoded text at a sub-pixel position
    procedure TextOutDecoded(X, Y: single; const AText: SynUnicode);
  protected
    {$ifdef PDF_CANVASVIRTUAL}
    procedure DoMoveTo(X, Y: integer); override; // TCanvas.MoveTo calls this
    procedure DoLineTo(X, Y: integer); override; // TCanvas.LineTo calls this
    {$else}
    procedure DoLineTo(X, Y: integer);
  public
    /// move the pen to X, Y, in canvas pixels - static in Delphi 7's TCanvas
    procedure MoveTo(X, Y: integer); reintroduce;
    /// draw a line with the current Pen to X, Y, in canvas pixels
    procedure LineTo(X, Y: integer); reintroduce;
    {$endif PDF_CANVASVIRTUAL}
  public
    /// draw AText at X, Y in canvas pixels, with the current Font
    procedure TextOut(X, Y: integer; const AText: string);
      {$ifdef PDF_CANVASVIRTUAL}override{$else}reintroduce{$endif};
    /// TextOut at a sub-pixel position
    // - TCanvas.TextOut only takes integers, so a caller that knows its layout
    // more precisely than whole screen pixels would lose that precision at the
    // 0.75 pt (1 px @ 96 DPI) grid; TGDIPages uses this overload to place text
    // at the position it actually computed
    procedure TextOutFrac(X, Y: single; const AText: string);
    /// TextOutFrac for UTF-8 text, the same on every compiler
    // - string is UTF-8 under FPC but ANSI under Delphi 7: RawUtf8 callers
    // such as TGDIPages use this method and need no conversion
    procedure TextOutUtf8(X, Y: single; const AText: RawUtf8);
    /// width of AText in canvas pixels, measured with the font the PDF uses
    // - TCanvas.TextWidth measures with the widgetset's own resolution of
    // Font.Name and rounds to whole screen pixels (0.75 pt @ 96 DPI), while
    // the glyphs are placed with the PDF font metrics: a bounding box derived
    // from it was up to 27% too narrow, and differed per platform
    // - falls back to the LCL when no PDF face resolves for Font.Name
    function TextWidthFrac(const AText: string): single;
    /// TextWidthFrac for UTF-8 text, see TextOutUtf8
    function TextWidthUtf8(const AText: RawUtf8): single;
    /// height of AText in canvas pixels, measured with the PDF font metrics
    // - matches where TextOut/TextOutFrac put the baseline, i.e. abs(Font.Size)
    // below the requested top, plus the descender of the current face
    function TextHeightFrac(const AText: string): single;
    /// integer TextExtent, rounded from TextWidthFrac/TextHeightFrac
    // - TextWidth and TextHeight below do not call it: they round
    // TextWidthFrac and TextHeightFrac themselves
    function TextExtent(const AText: string): TSize;
      {$ifdef PDF_CANVASVIRTUAL}override{$else}reintroduce{$endif};
    /// TextWidthFrac, rounded
    function TextWidth(const AText: string): integer;
      {$ifdef PDF_CANVASVIRTUAL}override{$else}reintroduce{$endif};
    /// TextHeightFrac, rounded
    function TextHeight(const AText: string): integer;
      {$ifdef PDF_CANVASVIRTUAL}override{$else}reintroduce{$endif};
    /// draw a rectangle with the current Pen and Brush, in canvas pixels
    procedure Rectangle(X1, Y1, X2, Y2: integer);
      {$ifdef PDF_CANVASVIRTUAL}override{$else}reintroduce{$endif};
    /// Rectangle at sub-pixel coordinates
    // - TCanvas.Rectangle only takes integers, so an edge derived from
    // TextWidthFrac would be snapped back to the 1 px grid
    procedure RectangleFrac(X1, Y1, X2, Y2: single);
    /// draw the ellipse inside a rectangle with the current Pen and Brush
    procedure Ellipse(X1, Y1, X2, Y2: integer);
      {$ifdef PDF_CANVASVIRTUAL}override{$else}reintroduce{$endif};
    /// draw a rectangle with corners rounded by an X3 x Y3 ellipse
    procedure RoundRect(X1, Y1, X2, Y2, X3, Y3: integer);
      {$ifdef PDF_CANVASVIRTUAL}override{$else}reintroduce{$endif};
    /// fill ARect with the current Brush, without border
    procedure FillRect(const ARect: TRect); reintroduce;
    /// draw the connected lines through Points with the current Pen
    procedure Polyline(const Points: array of TPoint); reintroduce;
    /// draw the closed polygon of Points with the current Pen and Brush
    procedure Polygon(const Points: array of TPoint); reintroduce;
    /// draw AGraphic at X, Y in its own size, as a PDF image
    procedure Draw(X, Y: integer; AGraphic: TGraphic);
      {$ifdef PDF_CANVASVIRTUAL}override{$else}reintroduce{$endif};
    /// draw AGraphic scaled into ARect, as a PDF image
    procedure StretchDraw(const ARect: TRect; AGraphic: TGraphic); reintroduce;
    /// StretchDraw by its four edges - for a caller whose TRect is the one of
    // the Types unit, e.g. mormot.pdf.report, which cannot see this one
    procedure StretchDrawBounds(X1, Y1, X2, Y2: integer; AGraphic: TGraphic);
    /// a link annotation over the pixel rectangle X1,Y1 (top left) .. X2,Y2
    // - in tagged output call it while a psrLink element is open, see
    // TPdfDocument.CreateHyperLink
    procedure CreateHyperLinkFrac(X1, Y1, X2, Y2: single;
      const Url, Description: RawUtf8);
  public
    /// create the bridge drawing on APdfCanvas, at the resolution of APdfDoc
    constructor Create(APdfDoc: TPdfDocumentVcl; APdfCanvas: TPdfCanvas);
    destructor Destroy; override;
    /// reset all cached state (call when switching to a new page)
    procedure ResetState;
    /// the underlying TPdfCanvas this recording canvas writes to
    property PdfCanvas: TPdfCanvas read fPdfCanvas;
  end;

  /// TPdfDocument descendant that exposes a TCanvas-compatible interface
  // - use instead of TPdfDocumentGdi on non-Windows systems
  // - API is identical: AddPage returns a page, VclCanvas returns the canvas
  TPdfDocumentVcl = class(TPdfDocument)
  private
    fVclCanvas: TPdfVclCanvas;
    fCurrentPage: TPdfPage;
    function GetVclCanvas: TPdfVclCanvas;
  public
    /// create the document (same parameters as TPdfDocument.Create)
    constructor Create(AUseOutlines: boolean = false;
      ACodePage: integer = 0; APdfA: TPdfALevel = pdfaNone
      {$ifdef USE_PDFSECURITY}; AEncryption: TPdfEncryption = nil{$endif});
    destructor Destroy; override;
    /// add a new page and prepare the VclCanvas for drawing on it
    // - override: TPdfDocument(Doc).AddPage resets VclCanvas as well
    function AddPage: TPdfPage; override;
    /// open a marked content sequence for Tagged PDF (ISO 32000-1 14)
    // - call before drawing content, EndStructContent must follow
    // - no-op when Tagged = false
    // - AAltText is written as /Alt for Figure elements (image accessibility)
    procedure BeginStructContent(ARole: TPdfStructRole;
      const AAltText: RawUtf8 = '');
    /// open a struct element without any marked-content region
    // - a plain inline run then adds one via ContinueStructContent, a styled
    // run becomes a nested Span
    procedure BeginStructGroup(ARole: TPdfStructRole);
    /// open one more marked-content region for the innermost open element
    procedure ContinueStructContent;
    /// close the region of the innermost open element, which stays open as
    // the parent of the elements nested next
    procedure SuspendStructContent;
    /// close the marked content sequence opened by BeginStructContent
    procedure EndStructContent;
    /// index of the struct element opened by the last BeginStructContent
    // - to be passed to ResumeStructContent, -1 when Tagged = false
    function LastStructContent: integer;
    /// reopen an already closed struct element on the current page
    // - lets one logical block interrupted by a page break stay one tag
    // - must be paired with EndStructContent
    procedure ResumeStructContent(AStructIndex: integer;
      AOpenRegion: boolean = true);
    /// open an /Artifact sequence for content a reader has to skip
    // - e.g. a table header row repeated on a continuation page
    // - decoration paths are wrapped automatically, see TPdfCanvas.BeginArtifact
    procedure BeginArtifact;
    /// close the sequence opened by BeginArtifact
    procedure EndArtifact;
    /// set the fill (non-stroking) opacity for subsequent drawing operations
    // - Value is clamped to [0..1]: 0=fully transparent, 1=fully opaque
    procedure SetFillAlpha(Value: single);
    /// set the stroke opacity for subsequent drawing operations
    // - Value is clamped to [0..1]: 0=fully transparent, 1=fully opaque
    procedure SetStrokeAlpha(Value: single);
    /// the recording canvas - use this to draw on the current page
    // - identical API to TPdfDocumentGdi.VclCanvas
    // - keep the TPdfVclCanvas type: under Delphi, and for FillRect,
    // Polyline, Polygon and StretchDraw under FPC too, a call through a plain
    // TCanvas reference bypasses the bridge and writes nothing into the PDF
    property VclCanvas: TPdfVclCanvas read GetVclCanvas;
  end;

{$endif USE_GRAPHICS_UNIT}


{$ifdef USE_GRAPHICS_UNIT}

/// create an image from a VCL/LCL bitmap, or reuse the same bitmap added before
// - returns the internal XObject name of the resulting TPdfImage
// - if you specify a PPdfBox to draw the image at the given position/size
// - if the same bitmap content is sent more than once, the TPdfImage will
// be reused (it will therefore spare resulting pdf file space) - if the
// Doc.ForceNoBitmapReuse is false
// - if Doc.ForceJPEGCompression is set, the picture will be stored as a JPEG
// - you can specify a clipping rectangle region as ClipRc parameter
// - an empty bitmap (no width or no height) gives no image: returns ''
// - replaces TPdfDocument.CreateOrGetImage(TBitmap); raw pixels go through
// TPdfDocument.CreateOrGetImage(TPdfImagePixels)
function CreateOrGetBitmapImage(Doc: TPdfDocument; B: TBitmap;
  DrawAt: PPdfBox = nil; ClipRc: PPdfBox = nil): PdfString;

/// the key CreateOrGetBitmapImage reuses an image by: four CRC32C lanes over
// the rows of B - as a DIB pads them on the VCL, BytesPerLine of its raw image
// on the LCL - after its palette entries and the color key of a pf24bit
// bitmap with TransparentMode = tmFixed, which writes a /Mask
// - a device or custom PixelFormat is converted to pf24bit first
function BitmapHash(B: TBitmap): THash128Rec;

/// create the image of a VCL/LCL TGraphic instance
// - handle TBitmap and SynGdiPlus picture types, i.e. TJpegImage
// (stored as jpeg), and TGifImage/TPngImage (stored as bitmap)
// - use TPdfForm to handle TMetafile in vectorial format
// - an optional DontAddToFXref is available, if you don't want to add
// this object to the main XRef list of the PDF file
// - raises EPdfInvalidValue for an empty graphic (no width or no height)
// - replaces the TPdfImage.Create(TGraphic) constructor
function CreateGraphicImage(Doc: TPdfDocument; Graphic: TGraphic;
  DontAddToFXref: boolean): TPdfImage;

{$endif USE_GRAPHICS_UNIT}


{$ifdef OSWINDOWS}
/// retrieve the paper size used by the current selected printer
function CurrentPrinterPaperSize: TPdfPaperSize;

/// retrieve the current printer resolution
function CurrentPrinterRes: TPoint;

/// the code page ExtTextOutA reads the bytes of a font of this charset in
// - CP_ACP for DEFAULT_CHARSET, CP_OEMCP for OEM_CHARSET, 42 (CP_SYMBOL) for
// SYMBOL_CHARSET - as GDI records them, U+F020..U+F0FF - else the code page
// of the charset (1252 for ANSI_CHARSET)
function FontCharSetCodePage(CharSet: integer): cardinal;

/// the code page ExtTextOutA reads the bytes of a stock font in
// - from the charset of GetStockObject(StockFont) on this system, CP_ACP if
// it gives none or StockFont is no font: ANSI_FIXED_FONT and ANSI_VAR_FONT
// are ANSI_CHARSET (1252), OEM_FIXED_FONT is OEM_CHARSET, the system fonts
// follow the system charset
function StockFontCodePage(StockFont: integer): cardinal;
{$endif OSWINDOWS}


{ ************ TPdfDocumentGdi for GDI/TCanvas rendering support }


{$ifdef USE_METAFILE}


/// append a EMR_GDICOMMENT message for handling PDF bookmarks
// - will create a PDF destination at the current position (i.e. the last Y
// parameter of a Move), with some text supplied as bookmark name
procedure GdiCommentBookmark(MetaHandle: HDC; const aBookmarkName: RawUtf8);

/// append a EMR_GDICOMMENT message for handling PDF outline
// - used to add an outline at the current position (i.e. the last Y parameter of
// a Move): the text is the associated title, UTF-8 encoded and the outline tree
// is created from the specified numerical level (0=root)
procedure GdiCommentOutline(MetaHandle: HDC;
  const aTitle: RawUtf8; aLevel: integer);

/// append a EMR_GDICOMMENT message for creating a Link into a specified bookmark
procedure GdiCommentLink(MetaHandle: HDC; const aBookmarkName: RawUtf8;
  const aRect: TRect; NoBorder: boolean);

/// append a EMR_GDICOMMENT message for adding jpeg direct
// - RenderMetaFile embeds only a file name recorded by this procedure in the
// running process: a metafile from elsewhere cannot make it read a file
procedure GdiCommentJpegDirect(MetaHandle: HDC; const aFileName: RawUtf8;
  const aRect: TRect);

/// append a EMR_GDICOMMENT message mapping BeginMarkedContent
// - associate optionally a CreateOptionalContentGroup() instance from the
// current PDF document: RenderMetaFile ignores a group that is not one of
// the /OCGs of the document it draws into
procedure GdiCommentBeginMarkContent(MetaHandle: HDC;
  Group: TPdfOptionalContentGroup = nil);

/// append a EMR_GDICOMMENT message mapping EndMarkedContent
procedure GdiCommentEndMarkContent(MetaHandle: HDC);

type
  /// a PDF page, with its corresponding Meta File and Canvas
  TPdfPageGdi = class(TPdfPage)
  private
    // don't use these fVCL* properties directly, but via TPdfDocumentGdi.VclCanvas
    fVclMetaFileCompressed: RawByteString;
    fVclCanvasSize: TSize;
    // it is in fact a TMetaFileCanvas instance from fVclCurrentMetaFile
    fVclCurrentCanvas: TCanvas;
    fVclCurrentMetaFile: TMetaFile;
    // allow to create the meta file and its canvas only if necessary, and
    // compress the page content using SynLZ to reduce memory usage
    procedure CreateVclCanvas;
    procedure SetVclCurrentMetaFile;
    procedure FlushVclCanvas;
  public
    /// release associated memory
    destructor Destroy; override;
  end;

  /// class handling PDF document creation using GDI commands
  // - this class allows using a VCL/LCL standard Canvas class
  // - handles also PDF creation directly from TMetaFile content
  TPdfDocumentGdi = class(TPdfDocument)
  private
    fUseMetaFileTextPositioning: TPdfCanvasRenderMetaFileTextPositioning;
    fUseMetaFileTextClipping: TPdfCanvasRenderMetaFileTextClipping;
    fKerningHScaleTop: single;
    fKerningHScaleBottom: single;
    // not inline: they reach the canvas through TPdfCanvasAccess, which is
    // local to the implementation (Delphi E2441)
    function GetVclCanvas: TCanvas;
    function GetVclCanvasSize: TSize;
  public
    /// create the PDF document instance, with a VCL/LCL Canvas property
    // - see TPdfDocument.Create connstructor for the arguments expectations
    constructor Create(AUseOutlines: boolean = false; ACodePage: integer = 0;
      APdfA: TPdfALevel = pdfaNone
      {$ifdef USE_PDFSECURITY}; AEncryption: TPdfEncryption = nil {$endif});
    /// add a Page to the current PDF document
    function AddPage: TPdfPage; override;
    /// save the PDF file content into a specified Stream
    // - this overridden method draw first the all VclCanvas content into the PDF
    procedure SaveToStream(AStream: TStream; ForceModDate: TDateTime = 0); override;
    /// save the current page content to the PDF file
    // - this overridden method flush the content from the VclCanvas into the PDF
    // - it will reduce the used memory as much as possible, by-passing page
    // content compression
    // - typical use may be:
    // ! with TPdfDocumentGdi.Create do
    // !   try
    // !     Stream := TFileStreamEx.Create(FileName, fmCreate);
    // !     try
    // !       SaveToStreamDirectBegin(Stream);
    // !       for i := 1 to 9 do
    // !       begin
    // !         AddPage;
    // !         with VclCanvas do
    // !         begin
    // !           Font.Name := 'Times new roman';
    // !           Font.Size := 150;
    // !           Font.Style := [fsBold, fsItalic];
    // !           Font.Color := clNavy;
    // !           TextOut(100, 100, 'Page ' + IntToStr(i));
    // !         end;
    // !         SaveToStreamDirectPageFlush; // direct writing
    // !       end;
    // !       SaveToStreamDirectEnd;
    // !     finally
    // !       Stream.Free;
    // !     end;
    // !   finally
    // !     Free;
    // !   end;
    procedure SaveToStreamDirectPageFlush(
      FlushCurrentPageNow: boolean = false); override;
    /// the VCL/LCL Canvas of the current page
    property VclCanvas: TCanvas
      read GetVclCanvas;
    /// the VCL/LCL Canvas size of the current page
    // - useful to calculate coordinates for the current page
    // - filled with (0,0) before first call to VclCanvas property
    property VclCanvasSize: TSize
      read GetVclCanvasSize;
    /// defines how TMetaFile text positioning is rendered
    // - default is tpSetTextJustification
    // - tpSetTextJustification if content used SetTextJustification() API calls
    // - tpExactTextCharacterPositining for exact font kerning, but resulting
    // in bigger pdf size
    // - tpKerningFromAveragePosition will compute average pdf Horizontal Scaling
    // in association with KerningHScaleBottom/KerningHScaleTop properties
    property UseMetaFileTextPositioning: TPdfCanvasRenderMetaFileTextPositioning
      read fUseMetaFileTextPositioning write fUseMetaFileTextPositioning;
    /// defines how TMetaFile text clipping should be applied
    // - tcNeverClip has been reported to work better e.g. when app is running
    // on Wine (wsWine in WindowsSpecs)
    property UseMetaFileTextClipping: TPdfCanvasRenderMetaFileTextClipping
      read fUseMetaFileTextClipping write fUseMetaFileTextClipping;
    /// the % limit below which Font Kerning is transformed into PDF Horizontal
    // Scaling commands (when text positioning is tpKerningFromAveragePosition)
    // - set to 99.0 by default
    property KerningHScaleBottom: single
      read fKerningHScaleBottom write fKerningHScaleBottom;
    /// the % limit over which Font Kerning is transformed into PDF Horizontal
    // Scaling commands (when text positioning is tpKerningFromAveragePosition)
    // - set to 101.0 by default
    property KerningHScaleTop: single
      read fKerningHScaleTop write fKerningHScaleTop;
  end;

  /// handle any form XObject
  // - A form XObject (see Section 4.9, of PDF reference 1.3) is a self-contained
  // description of an arbitrary sequence of graphics objects, defined as a
  // PDF content stream
  TPdfForm = class(TPdfFormXObject)
  public
    /// create a form XObject from a supplied TMetaFile
    constructor Create(aDoc: TPdfDocumentGdi; aMetaFile: TMetafile); reintroduce;
  end;


/// draw a metafile content into the PDF page
procedure RenderMetaFile(C: TPdfCanvas; MF: TMetaFile; ScaleX: single = 1.0;
  ScaleY: single = 0.0; XOff: single = 0.0; YOff: single = 0.0;
  TextPositioning: TPdfCanvasRenderMetaFileTextPositioning = tpSetTextJustification;
  KerningHScaleBottom: single = 99.0; KerningHScaleTop: single = 101.0;
  TextClipping: TPdfCanvasRenderMetaFileTextClipping = tcAlwaysClip);

{$endif USE_METAFILE}


implementation

{$ifdef FPC}
  // ScanLine[] is the pixel access of TBitmap on the VCL and the LCL alike
  {$WARN 5044 off : Symbol "$1" is not portable }
{$endif FPC}

type
  // reach the protected state of the engine classes, as TORHook does in
  // mormot.core.json: no field, no override - only a cast of an instance
  TPdfCanvasAccess = class(TPdfCanvas);
  TPdfDocumentAccess = class(TPdfDocument);
  TPdfObjectAccess = class(TPdfObject);
  TPdfFontTrueTypeAccess = class(TPdfFontTrueType);

{$ifdef FPC}
{$ifdef USE_METAFILE}
type
  TEMRExtTextOut = TEMREXTTEXTOUTW;
  PEMRExtTextOut = ^TEMRExtTextOut;
  PEMRExtCreateFontIndirect = PEMRExtCreateFontIndirectW;
{$endif USE_METAFILE}
{$endif FPC}


{ ************ TPdfVclCanvas: the TCanvas bridge }

{$ifdef USE_GRAPHICS_UNIT}

// ---------------------------------------------------------------------------
// TPdfVclCanvas
// ---------------------------------------------------------------------------

constructor TPdfVclCanvas.Create(APdfDoc: TPdfDocumentVcl;
  APdfCanvas: TPdfCanvas);
begin
  inherited Create;
  fPdfDoc := APdfDoc;
  fPdfCanvas := APdfCanvas;
  // one canvas pixel in PDF points; ScreenLogPixels is never 0, its setter raises
  fScale.ScaleX := 72.0 / APdfDoc.ScreenLogPixels;
  fScale.ScaleY := 72.0 / APdfDoc.ScreenLogPixels;
  fScale.OriginX := 0;
  fScale.OriginY := 0;
  // Create a memory DC so that TCanvas.TextWidth/TextHeight (which call
  // RequiredState([csHandleValid])) work without a visible window.
  // All actual drawing is intercepted by our overrides and goes to fPdfCanvas.
  fMeasureDC := CreateCompatibleDC(0);
  Handle := fMeasureDC;
  ResetState;
end;

destructor TPdfVclCanvas.Destroy;
begin
  Handle := 0;
  FreeAndNil(fMeasurer);
  if fMeasureDC <> 0 then
  begin
    DeleteDC(fMeasureDC);
    fMeasureDC := 0;
  end;
  inherited;
end;

procedure TPdfVclCanvas.ResetState;
begin
  fLastFontName := 'Helvetica';
  fLastFontSize := 10;
  fLastFontStyle := [];
  fLastFontCharset := DEFAULT_CHARSET;
  fLastFontColor := clBlack;
  fLastPdfWinAnsi := nil;
  fStateValid := false;
  fPenDashed := false; // a new page starts solid
  fDashPage := fPdfCanvas.Page;
  fDashRestores := fPdfCanvas.GStateRestores;
  fDashDepth := 0;
end;

function TPdfVclCanvas.PxToPtX(AX: integer): single;
begin
  result := (AX + fScale.OriginX) * fScale.ScaleX;
end;

function TPdfVclCanvas.PageHeightPt: single;
begin
  // the page's own MediaBox, as TPdfCanvas.I2Y: a page made landscape or
  // resized after AddPage keeps its content on the page
  if fPdfCanvas.Page <> nil then
    result := fPdfCanvas.Page.PageHeight
  else
    result := fPdfDoc.DefaultPageHeight;
end;

function TPdfVclCanvas.PxToPtY(AY: integer): single;
begin
  result := PxToPtYF(AY);
end;

function TPdfVclCanvas.PxToPtYF(const AY: double): single;
begin
  // PDF Y=0 is at the bottom; screen Y=0 is at the top
  result := PageHeightPt - (AY + fScale.OriginY) * fScale.ScaleY;
end;

procedure TPdfVclCanvas.SyncPen;
var
  dashed: boolean;
begin
  // always written: fStateValid is the font's, and a skipped pen once left a
  // line after text at the PDF default of 1 pt
  fPdfCanvas.SetRGBStrokeColor(ColorToRGB(Pen.Color));
  fPdfCanvas.SetLineWidth(Pen.Width * fScale.ScaleX);
  // the patterns of TPdfEnum.NeedPen: a dashed one each time, the solid one
  // where the pattern may not be solid - after a dashed one, on another page,
  // after a Q that may have undone a pattern written inside a q (the q/Q of
  // images undo none: drawings stay as they were)
  if (fDashPage <> nil) and
     ((fDashPage <> fPdfCanvas.Page) or
      ((fDashDepth > 0) and
       (fDashRestores <> fPdfCanvas.GStateRestores))) then
    fPenDashed := true;
  fDashPage := fPdfCanvas.Page;
  fDashRestores := fPdfCanvas.GStateRestores;
  dashed := Pen.Style in [psDash, psDot, psDashDot, psDashDotDot];
  if not dashed and
     (not fPenDashed or (Pen.Style = psClear)) then
    exit;
  case Pen.Style of
    psDash:
      fPdfCanvas.SetDash([4, 4]);
    psDot:
      fPdfCanvas.SetDash([1, 1]);
    psDashDot:
      fPdfCanvas.SetDash([4, 1, 1, 1]);
    psDashDotDot:
      fPdfCanvas.SetDash([4, 1, 1, 1, 1, 1]);
  else
    fPdfCanvas.SetDash([]);
  end;
  fPenDashed := dashed;
  fDashDepth := fPdfCanvas.GStateDepth;
end;

procedure TPdfVclCanvas.SyncBrush;
begin
  // Always reapply fill color: SyncFont may have overwritten it for text
  if Brush.Style <> bsClear then
    fPdfCanvas.SetRGBFillColor(ColorToRGB(Brush.Color));
end;

// the page font, a TrueType one as its WinAnsi instance: its Unicode twin
// is the same font
function PageWinAnsiFont(Canvas: TPdfCanvas): pointer;
begin
  result := Canvas.Page.Font;
  if TObject(result) is TPdfFontTrueType then
    result := TPdfFontTrueType(result).WinAnsiFont;
end;

procedure TPdfVclCanvas.SyncFont;
var
  style: TPdfFontStyles;
begin
  // the page font may have changed below the bridge: GRestore, SetFont,
  // SetPage - the cache holds only while the page has the font selected here
  if (PageWinAnsiFont(fPdfCanvas) <> fLastPdfWinAnsi) or
     (fPdfCanvas.Page.FontSize <> fLastPdfFontSize) then
    fStateValid := false;
  // Always reapply fill color for text: SyncBrush may have overwritten it
  if fStateValid and (Font.Name = fLastFontName) and
     (Font.Size = fLastFontSize) and (Font.Style = fLastFontStyle) and
     (Font.Charset = fLastFontCharset) then
  begin
    // SetFont is expensive - skip it when font attributes are unchanged,
    // but always reapply the fill color because shape draws may have changed it
    if Font.Color <> fLastFontColor then
      fLastFontColor := Font.Color;
    fPdfCanvas.SetRGBFillColor(ColorToRGB(Font.Color));
    exit;
  end;
  fLastFontName := Font.Name;
  fLastFontSize := Font.Size;
  fLastFontStyle := Font.Style;
  fLastFontCharset := Font.Charset;
  fLastFontColor := Font.Color;
  byte(style) := 0;
  if fsBold in Font.Style then
    include(style, pfsBold);
  if fsItalic in Font.Style then
    include(style, pfsItalic);
  if fsUnderline in Font.Style then
    include(style, pfsUnderline);
  if fsStrikeOut in Font.Style then
    include(style, pfsStrikeOut);
  fPdfCanvas.SetFont(StringToUtf8(Font.Name), abs(Font.Size), style, Font.Charset);
  fLastPdfWinAnsi := PageWinAnsiFont(fPdfCanvas);
  fLastPdfFontSize := fPdfCanvas.Page.FontSize;
  fPdfCanvas.SetRGBFillColor(ColorToRGB(Font.Color));
  fStateValid := true;
end;

function TPdfVclCanvas.Invisible: boolean;
begin
  result := (Brush.Style = bsClear) and
            (Pen.Style = psClear);
end;

procedure TPdfVclCanvas.FillAndStroke;
begin
  if Brush.Style = bsClear then
    fPdfCanvas.Stroke
  else if Pen.Style = psClear then
    fPdfCanvas.Fill
  else
    fPdfCanvas.FillStroke;
end;

// --- Text ---

procedure TPdfVclCanvas.TextOut(X, Y: integer; const AText: string);
begin
  TextOutFrac(X, Y, AText);
end;

procedure TPdfVclCanvas.TextOutDecoded(X, Y: single; const AText: SynUnicode);
begin
  SyncFont;
  // TPdfCanvas.TextOutW handles the Unicode to WinAnsi/CID mapping
  fPdfCanvas.TextOutW((X + fScale.OriginX) * fScale.ScaleX,
    PxToPtYF(Y + abs(Font.Size)),
    pointer(AText)); // abs: SyncFont's size; negative for a positive Height
end;

procedure TPdfVclCanvas.TextOutFrac(X, Y: single; const AText: string);
begin
  // string as the compiler holds it: UTF-8 under FPC, ANSI under Delphi 7
  if AText <> '' then
    TextOutDecoded(X, Y, StringToSynUnicode(AText));
end;

procedure TPdfVclCanvas.TextOutUtf8(X, Y: single; const AText: RawUtf8);
begin
  if AText <> '' then
    TextOutDecoded(X, Y, Utf8ToSynUnicode(AText));
end;

function TPdfVclCanvas.SetupMeasureFace: boolean;
begin
  if fMeasurer = nil then
    fMeasurer := TPdfFontMeasurer.Create;
  { the export flag decides which font the PDF will really use, so it decides
    which metrics a measurement has to use - same rule as TGDIPages }
  result := fMeasurer.SetFont(StringToUtf8(Font.Name),
    fsBold in Font.Style, fsItalic in Font.Style, fPdfDoc.StandardFontsReplace);
end;

function TPdfVclCanvas.TextWidthFrac(const AText: string): single;
begin
  result := TextWidthUtf8(StringToUtf8(AText));
end;

function TPdfVclCanvas.TextWidthUtf8(const AText: RawUtf8): single;
begin
  if AText = '' then
    result := 0
  else if not SetupMeasureFace then
    // no PDF metrics for this font: the LCL is all there is - inherited
    // TextExtent, not inherited TextWidth, which would call back into our
    // TextExtent override and recurse
    result := inherited TextExtent(Utf8ToString(AText)).cx
  else
    // TPdfFontMeasurer works in PDF points, this canvas in screen pixels
    result := fMeasurer.TextWidth(AText, abs(Font.Size)) / fScale.ScaleX;
end;

function TPdfVclCanvas.TextHeightFrac(const AText: string): single;
var
  descent: single;
begin
  if not SetupMeasureFace then
  begin
    result := inherited TextExtent(AText).cy; // see TextWidthFrac
    exit;
  end;
  { TextOutFrac puts the baseline abs(Font.Size) below the requested top, so the
    box of that text is that plus the descender of the face - the ascender is
    not added, it is already covered by the (larger) Font.Size offset }
  descent := abs(fMeasurer.Current.Descent) / 1000 * abs(Font.Size);
  result := abs(Font.Size) + descent / fScale.ScaleX;
end;

function TPdfVclCanvas.TextExtent(const AText: string): TSize;
begin
  result.cx := round(TextWidthFrac(AText));
  result.cy := round(TextHeightFrac(AText));
end;

function TPdfVclCanvas.TextWidth(const AText: string): integer;
begin
  result := round(TextWidthFrac(AText));
end;

function TPdfVclCanvas.TextHeight(const AText: string): integer;
begin
  result := round(TextHeightFrac(AText));
end;

// --- Shapes ---

procedure TPdfVclCanvas.Rectangle(X1, Y1, X2, Y2: integer);
var
  x, y, w, h: single;
begin
  if Invisible then
    exit;
  SyncPen;
  SyncBrush;
  x := PxToPtX(X1);
  y := PxToPtY(Y2); // bottom in PDF coords
  w := (X2 - X1) * fScale.ScaleX;
  h := (Y2 - Y1) * fScale.ScaleY;
  fPdfCanvas.Rectangle(x, y, w, h);
  FillAndStroke;
end;

procedure TPdfVclCanvas.RectangleFrac(X1, Y1, X2, Y2: single);
var
  x, y, w, h: single;
begin
  if Invisible then
    exit;
  SyncPen;
  SyncBrush;
  x := (X1 + fScale.OriginX) * fScale.ScaleX;
  y := PxToPtYF(Y2); // bottom in PDF coords
  w := (X2 - X1) * fScale.ScaleX;
  h := (Y2 - Y1) * fScale.ScaleY;
  fPdfCanvas.Rectangle(x, y, w, h);
  FillAndStroke;
end;

procedure TPdfVclCanvas.Ellipse(X1, Y1, X2, Y2: integer);
begin
  if Invisible then
    exit;
  SyncPen;
  SyncBrush;
  // TPdfCanvas.Ellipse takes the box as Rectangle does: lower-left and size
  fPdfCanvas.Ellipse(PxToPtX(X1), PxToPtY(Y2),
    (X2 - X1) * fScale.ScaleX, (Y2 - Y1) * fScale.ScaleY);
  FillAndStroke;
end;

procedure TPdfVclCanvas.FillRect(const ARect: TRect);
var
  brushStyle: TBrushStyle;
  penStyle: TPenStyle;
begin
  // the caller's styles survive: the next shape or LineTo is drawn with them
  brushStyle := Brush.Style;
  penStyle := Pen.Style;
  Brush.Style := bsSolid;
  Pen.Style := psClear;
  try
    Rectangle(ARect.Left, ARect.Top, ARect.Right, ARect.Bottom);
  finally
    Pen.Style := penStyle;
    Brush.Style := brushStyle;
  end;
end;

// --- Lines ---

{$ifdef PDF_CANVASVIRTUAL}
procedure TPdfVclCanvas.DoMoveTo(X, Y: integer);
begin
  // nothing to write: TFPCustomCanvas.MoveTo already stores PenPos, and an
  // 'm' written here would open a path which the pen settings of the next
  // LineTo end up inside - PAC: "Operator 'RG' not allowed"
end;
{$else}
procedure TPdfVclCanvas.MoveTo(X, Y: integer);
begin
  inherited MoveTo(X, Y); // PenPos only, on the measuring DC - see DoMoveTo
end;

procedure TPdfVclCanvas.LineTo(X, Y: integer);
begin
  DoLineTo(X, Y);
  inherited MoveTo(X, Y); // PenPos to the end point, nothing drawn on the DC
end;
{$endif PDF_CANVASVIRTUAL}

procedure TPdfVclCanvas.DoLineTo(X, Y: integer);
begin
  // one complete path object per segment, in the order ISO 32000-1 8.2
  // requires: graphics state first, then m + l, then the painting operator
  // - PenPos is still the start point here, TFPCustomCanvas.LineTo moves it
  // afterwards, so a chained MoveTo/LineTo/LineTo stays connected
  // - psClear draws nothing: TFPCustomCanvas.LineTo does not even call us
  // then, our Delphi LineTo does
  if Pen.Style = psClear then
    exit;
  SyncPen;
  fPdfCanvas.MoveTo(PxToPtX(PenPos.X), PxToPtY(PenPos.Y));
  fPdfCanvas.LineTo(PxToPtX(X), PxToPtY(Y));
  fPdfCanvas.Stroke;
end;

// --- Rounded Rectangle ---

procedure TPdfVclCanvas.RoundRect(X1, Y1, X2, Y2, X3, Y3: integer);
begin
  if Invisible then
    exit;
  SyncPen;
  SyncBrush;
  // bottom-left and top-right in PDF coordinates, the corner ellipse X3 x Y3
  // as a positive cx/cy: TPdfCanvas.RoundRect clamps it per axis
  fPdfCanvas.RoundRect(
    PxToPtX(X1), PxToPtY(Y2),
    PxToPtX(X2), PxToPtY(Y1),
    X3 * fScale.ScaleX,
    Y3 * fScale.ScaleY);
  FillAndStroke;
end;

// --- Polyline / Polygon ---

procedure TPdfVclCanvas.Polyline(const Points: array of TPoint);
var
  i: integer;
begin
  if (length(Points) < 2) or
     (Pen.Style = psClear) then // as DoLineTo
    exit;
  SyncPen;
  fPdfCanvas.MoveTo(PxToPtX(Points[0].X), PxToPtY(Points[0].Y));
  for i := 1 to high(Points) do
    fPdfCanvas.LineTo(PxToPtX(Points[i].X), PxToPtY(Points[i].Y));
  fPdfCanvas.Stroke;
end;

procedure TPdfVclCanvas.Polygon(const Points: array of TPoint);
var
  i: integer;
begin
  if (length(Points) < 2) or
     Invisible then
    exit;
  SyncPen;
  SyncBrush;
  fPdfCanvas.MoveTo(PxToPtX(Points[0].X), PxToPtY(Points[0].Y));
  for i := 1 to high(Points) do
    fPdfCanvas.LineTo(PxToPtX(Points[i].X), PxToPtY(Points[i].Y));
  // close the path and apply fill/stroke based on current Brush/Pen style
  if Brush.Style = bsClear then
    fPdfCanvas.ClosePathStroke
  else if Pen.Style = psClear then
    fPdfCanvas.Fill // Fill implicitly closes the path per PDF spec
  else
    fPdfCanvas.ClosepathFillStroke;
end;

// --- Bitmap drawing ---

// the bytes of a JPEG as CreateGraphicImage embeds them: kept as they are,
// recompressed only at Doc.ForceJPEGCompression
procedure SaveJpegData(Doc: TPdfDocument; Jpg: TJpegImage; Dest: TStream);
begin
  if Doc.ForceJPEGCompression <> 0 then
    Jpg.CompressionQuality := Doc.ForceJPEGCompression;
  {$ifdef USE_SYNGDIPLUS}
  if Doc.ForceJPEGCompression = 0 then // recompression only if necessary
    Jpg.SaveInternalToStream(Dest)
  else
  {$endif USE_SYNGDIPLUS}
    Jpg.SaveToStream(Dest); // with CompressionQuality recompress
end;

function TPdfVclCanvas.GraphicXObject(AGraphic: TGraphic): PdfString;
var
  bmp: TBitmap;
  ms: TMemoryStream;
  img: TPdfImage;
  hash: THash128Rec;
  w, h, bits: integer;
begin
  result := '';
  if (AGraphic = nil) or AGraphic.Empty then
    exit;
  if AGraphic.InheritsFrom(TJpegImage) then
  begin
    // its own bytes as /DCTDecode, reused by them as a bitmap by its pixels;
    // CMYK, which CreateJpeg refuses, or no JPEG behind the class: decoded
    ms := TMemoryStream.Create;
    try
      SaveJpegData(fPdfDoc, TJpegImage(AGraphic), ms);
      if GetJpegSize(ms.Memory, ms.Size, w, h, bits) and
         ((bits = 8) or
          (bits = 24)) then
      begin
        FillZero(hash.b);
        if not fPdfDoc.ForceNoBitmapReuse then
        begin
          crc128c(ms.Memory, ms.Size, hash.b);
          result := fPdfDoc.GetXObjectImageName(hash, AGraphic.Width,
            AGraphic.Height);
        end;
        if result = '' then
        begin
          img := TPdfImage.CreateJpeg(fPdfDoc, ms.Memory, ms.Size,
            AGraphic.Width, AGraphic.Height, true);
          img.Hash := hash;
          result := fPdfDoc.RegisterImage(img);
        end;
        exit;
      end;
    finally
      ms.Free;
    end;
  end;
  if AGraphic is TBitmap then
  begin
    result := CreateOrGetBitmapImage(fPdfDoc, TBitmap(AGraphic));
    exit;
  end;
  bmp := TBitmap.Create;
  try // freed when the graphic fails to draw on it as well
    bmp.Width := AGraphic.Width;
    bmp.Height := AGraphic.Height;
    bmp.Canvas.Draw(0, 0, AGraphic);
    result := CreateOrGetBitmapImage(fPdfDoc, bmp);
  finally
    bmp.Free;
  end;
end;

procedure TPdfVclCanvas.Draw(X, Y: integer; AGraphic: TGraphic);
var
  xObj: PdfString;
begin
  xObj := GraphicXObject(AGraphic);
  if xObj <> '' then
    fPdfCanvas.DrawXObject(
      PxToPtX(X),
      PxToPtY(Y + AGraphic.Height), // bottom-left in PDF coords
      AGraphic.Width * fScale.ScaleX,
      AGraphic.Height * fScale.ScaleY,
      xObj);
end;

procedure TPdfVclCanvas.StretchDraw(const ARect: TRect; AGraphic: TGraphic);
var
  xObj: PdfString;
begin
  xObj := GraphicXObject(AGraphic);
  if xObj <> '' then
    fPdfCanvas.DrawXObject(
      PxToPtX(ARect.Left),
      PxToPtY(ARect.Bottom), // bottom-left in PDF coords
      (ARect.Right - ARect.Left) * fScale.ScaleX,
      (ARect.Bottom - ARect.Top) * fScale.ScaleY,
      xObj);
end;

procedure TPdfVclCanvas.StretchDrawBounds(X1, Y1, X2, Y2: integer;
  AGraphic: TGraphic);
var
  r: TRect;
begin
  r.Left := X1;
  r.Top := Y1;
  r.Right := X2;
  r.Bottom := Y2;
  StretchDraw(r, AGraphic);
end;

procedure TPdfVclCanvas.CreateHyperLinkFrac(X1, Y1, X2, Y2: single;
  const Url, Description: RawUtf8);
begin
  // /Rect as lower left, upper right (ISO 32000-1 7.9.5): Y2 is the bottom
  fPdfDoc.CreateHyperLink(PdfRect(
    (X1 + fScale.OriginX) * fScale.ScaleX,
    PxToPtYF(Y2),
    (X2 + fScale.OriginX) * fScale.ScaleX,
    PxToPtYF(Y1)),
    Url, abSolid, 0, Description);
end;

// ---------------------------------------------------------------------------
// TPdfDocumentVcl
// ---------------------------------------------------------------------------

constructor TPdfDocumentVcl.Create(AUseOutlines: boolean; ACodePage: integer;
  APdfA: TPdfALevel
  {$ifdef USE_PDFSECURITY}; AEncryption: TPdfEncryption{$endif});
begin
  inherited Create(AUseOutlines, ACodePage, APdfA
    {$ifdef USE_PDFSECURITY}, AEncryption{$endif});
  {$ifdef OSWINDOWS}
  ScreenLogPixels := GdiScreenLogPixels; // the screen this canvas stands for
  {$endif OSWINDOWS}
  // fVclCanvas is created on first AddPage call
end;

destructor TPdfDocumentVcl.Destroy;
begin
  fVclCanvas.Free;
  inherited;
end;

function TPdfDocumentVcl.GetVclCanvas: TPdfVclCanvas;
begin
  result := fVclCanvas;
end;

function TPdfDocumentVcl.AddPage: TPdfPage;
begin
  result := inherited AddPage;
  fCurrentPage := result;
  // (Re-)create or reinitialize the recording canvas for this page
  if fVclCanvas = nil then
    fVclCanvas := TPdfVclCanvas.Create(self, fCanvas)
  else
    fVclCanvas.ResetState;
  // Switch the underlying PDF canvas to the new page
  // (TPdfDocument.AddPage already calls SetPage internally, so fCanvas
  // is pointing at the new page's content stream)
end;

procedure TPdfDocumentVcl.BeginStructContent(ARole: TPdfStructRole;
  const AAltText: RawUtf8);
begin
  Canvas.BeginStructContent(ARole, AAltText);
end;

procedure TPdfDocumentVcl.BeginStructGroup(ARole: TPdfStructRole);
begin
  Canvas.BeginStructGroup(ARole);
end;

procedure TPdfDocumentVcl.ContinueStructContent;
begin
  Canvas.ContinueStructContent;
end;

procedure TPdfDocumentVcl.SuspendStructContent;
begin
  Canvas.SuspendStructContent;
end;

procedure TPdfDocumentVcl.EndStructContent;
begin
  Canvas.EndStructContent;
end;

function TPdfDocumentVcl.LastStructContent: integer;
begin
  result := Canvas.LastStructContent;
end;

procedure TPdfDocumentVcl.ResumeStructContent(AStructIndex: integer;
  AOpenRegion: boolean);
begin
  Canvas.ResumeStructContent(AStructIndex, AOpenRegion);
end;

procedure TPdfDocumentVcl.BeginArtifact;
begin
  Canvas.BeginArtifact;
end;

procedure TPdfDocumentVcl.EndArtifact;
begin
  Canvas.EndArtifact;
end;

procedure TPdfDocumentVcl.SetFillAlpha(Value: single);
begin
  Canvas.SetFillAlpha(Value);
end;

procedure TPdfDocumentVcl.SetStrokeAlpha(Value: single);
begin
  Canvas.SetStrokeAlpha(Value);
end;

{$endif USE_GRAPHICS_UNIT}


{$ifdef OSWINDOWS}

function PrinterDriverExists: boolean;
var
  flags, count, dummy: dword;
  level: byte;
begin
  // avoid using fPrinter.printers.count as this will raise an
  // exception if no printer driver is installed...
  count := 0;
  flags := PRINTER_ENUM_CONNECTIONS or PRINTER_ENUM_LOCAL;
  level := 4;
  {$ifdef FPC}
  EnumPrinters(flags, nil, level, nil, 0, @count, @dummy);
  {$else}
  EnumPrinters(flags, nil, level, nil, 0, count, dummy);
  {$endif FPC}
  result := (count > 0);
end;

function ParseFetchedPrinterStr(Str: PChar): PChar;
var
  P: PChar;
begin
  result := Str;
  if Str = nil then
    exit;
  P := Str;
  while P^ = ' ' do
    inc(P);
  result := P;
  while (P^ <> #0) and
        (P^ <> ',') do
    inc(P);
  if P^ = ',' then
    P^ := #0;
end;

function CurrentPrinterPaperSize: TPdfPaperSize;
var
  h: THandle;
  pt: TPoint;
  logical, physical: TSize;
  tmp: integer;
  name: array[0..1023] of char;
  PC: PChar;
begin
  result := psUserDefined;
  if not PrinterDriverExists then
    exit;
  GetProfileString('windows', 'device', nil, name, length(name)); // chars
  PC := ParseFetchedPrinterStr(name);
  if (PC = nil) or
     (PC^ = #0) then
    exit;
  try
    h := CreateDC(nil, PC, nil, nil);
    if h = 0 then
      exit; // no printer DC: nothing to measure
    try
      pt.x := GetDeviceCaps(h, LOGPIXELSX);
      pt.y := GetDeviceCaps(h, LOGPIXELSY);
      physical.cx := GetDeviceCaps(h, PHYSICALWIDTH);
      physical.cy := GetDeviceCaps(h, PHYSICALHEIGHT);
      logical.cx := mulDiv(physical.cx, 254, pt.x * 10);
      logical.cy := mulDiv(physical.cy, 254, pt.y * 10);
    finally
      DeleteDC(h);
    end;
  except
    on Exception do // raised e.g. if no Printer is existing
      exit;
  end;
  if logical.cx < logical.cy then
  begin // handle landscape or portrait at once
    tmp := logical.cx;
    logical.cx := logical.cy;
    logical.cy := tmp;
  end;
  case logical.cy of
    148:
      result := psA5;
    210:
      result := psA4; // A4 (297 x 210mm)
    216:
      if logical.cx = 279 then
        result := psLetter
      else if logical.cx = 356 then
        result := psLegal;
    297:
      if logical.cx = 420 then
        result := psA3;
  end;
end;

function FontCharSetCodePage(CharSet: integer): cardinal;
begin
  case CharSet of
    DEFAULT_CHARSET:
      result := CP_ACP;
    OEM_CHARSET:
      result := CP_OEMCP;
    SYMBOL_CHARSET:
      result := 42; // CP_SYMBOL: $20..$FF as U+F020..U+F0FF, as GDI records them
    CHINESEBIG5_CHARSET:
      result := 950;
  else
    result := CharSetToCodePage(CharSet);
  end;
end;

function StockFontCodePage(StockFont: integer): cardinal;
var
  h: HGDIOBJ;
  lf: TLogFontW;
begin
  h := GetStockObject(StockFont);
  if (GetObjectType(h) = OBJ_FONT) and
     (GetObjectW(h, SizeOf(lf), @lf) <> 0) then
    result := FontCharSetCodePage(lf.lfCharSet)
  else
    result := CP_ACP;
end;

function CurrentPrinterRes: TPoint;
var
  res: TPoint;
  name: array[0..1023] of Char;
  PC: PChar;
  h: THandle;
begin
  result.X := 300;
  result.Y := 300; // default standard printer resolution
  if not PrinterDriverExists then
    exit;
  GetProfileString('windows', 'device', nil, name, length(name)); // chars
  PC := ParseFetchedPrinterStr(name);
  if (PC = nil) or
     (PC^ = #0) then
    exit;
  try
    h := CreateDC(nil, PC, nil, nil);
    if h = 0 then
      exit; // no printer DC: the default resolution
    try
      res.x := GetDeviceCaps(h, LOGPIXELSX);
      res.y := GetDeviceCaps(h, LOGPIXELSY);
      if res.x > 0 then
        result.x := res.x;
      if res.y > 0 then
        result.y := res.y;
    finally
      DeleteDC(h);
    end;
  except
    on Exception do // raised e.g. if no Printer is existing
      exit;
  end;
end;

function CombineTransform(xform1, xform2: XFORM): XFORM;
begin
  result.eM11 := xform1.eM11 * xform2.eM11 + xform1.eM12 * xform2.eM21;
  result.eM12 := xform1.eM11 * xform2.eM12 + xform1.eM12 * xform2.eM22;
  result.eM21 := xform1.eM21 * xform2.eM11 + xform1.eM22 * xform2.eM21;
  result.eM22 := xform1.eM21 * xform2.eM12 + xform1.eM22 * xform2.eM22;
  result.eDx := xform1.eDx * xform2.eM11 + xform1.eDy * xform2.eM21 + xform2.eDx;
  result.eDy := xform1.eDx * xform2.eM12 + xform1.eDy * xform2.eM22 + xform2.eDy;
end;

procedure InitTransformation(x: PXForm;
  var fIntFactorX, fIntFactorY, fIntOffsetX, fIntOffsetY: single);
begin
  if Assigned(x) then
  begin
    fIntFactorX := x^.eM11;
    fIntFactorY := x^.eM22;
    fIntOffsetX := x^.eDx;
    fIntOffsetY := x^.eDy;
  end
  else
  begin
    fIntFactorX := 1;
    fIntFactorY := 1;
    fIntOffsetX := 0;
    fIntOffsetY := 0;
  end;
end;

function DefaultIdentityMatrix: XFORM;
begin
  result.eM11 := 1;
  result.eM12 := 0;
  result.eM21 := 0;
  result.eM22 := 1;
  result.eDx := 0;
  result.eDy := 0;
end;

{$endif OSWINDOWS}

function ScaleRect(r: TRect; fScaleX, fScaleY: single): TRect;
begin
  result.Left   := trunc(r.Left * fScaleX);
  result.Top    := trunc(r.Top * fScaleY);
  result.Right  := trunc(r.Right * fScaleX);
  result.Bottom := trunc(r.Bottom * fScaleY);
end;

procedure NormalizeRect(var Rect: TRect); overload;
var
  tmp: integer;
begin // PDF can't draw twisted rects -> normalize such values
  if Rect.Right < Rect.Left then
  begin
    tmp := Rect.Left;
    Rect.Left := Rect.Right;
    Rect.Right := tmp;
  end;
  if Rect.Bottom < Rect.Top then
  begin
    tmp := Rect.Top;
    Rect.Top := Rect.Bottom;
    Rect.Bottom := tmp;
  end;
end;


{$ifdef OSWINDOWS}
function PrepareTransformation(
  fIntFactorX, fIntFactorY, fIntOffsetX, fIntOffsetY: single): XForm;
begin
  result.eM11 := fIntFactorX;
  result.eM12 := 0;
  result.eM21 := 0;
  result.eM22 := fIntFactorY;
  result.eDx := fIntOffsetX;
  result.eDy := fIntOffsetY;
end;
{$endif OSWINDOWS}

const
  MWT_IDENTITY      = 1;
  MWT_LEFTMULTIPLY  = 2;
  MWT_RIGHTMULTIPLY = 3;
  MWT_SET           = 4;
  {$ifdef USE_METAFILE}
  cPIdiv180: single = 0.017453292;
  c180divPI: single = 57.29577951;
  {$endif USE_METAFILE}

function RGBA(r, g, b, a: cardinal): cardinal;
  {$ifdef HASINLINE} inline;{$endif}
begin
  result := ((r shr 8) or ((g shr 8) shl 8) or ((b shr 8) shl 16) or ((a shr 8) shl 24));
end;

{$ifdef USE_GRAPHICS_UNIT}
function BitmapHash(B: TBitmap): THash128Rec;
var
  y, w, h, row: integer;
  palcount: cardinal;
  pal: array of TPaletteEntry;
  key: integer;
const
  // pf15bit is stored as 16 bits per pixel: its DIB rows are that long
  PERROW: array[TPixelFormat] of byte = (0, 1, 4, 8, 16, 16, 24, 32, 0);
begin
  FillZero(result.b);
  w := B.Width;
  h := B.Height;
  row := PERROW[B.PixelFormat];
  if row = 0 then
  begin
    B.PixelFormat := pf24bit; // convert any device or custom bitmap
    row := 24;
  end;
  if B.Palette <> 0 then
  begin
    palcount := 0;
    if (GetObject(B.Palette, SizeOf(palcount), @palcount) <> 0) and
       (palcount > 0) then
    begin
      SetLength(pal, palcount);
      if GetPaletteEntries(B.Palette, 0, palcount, pal[0]) = palcount then
        result.c0 := crc32c(result.c0, pointer(pal), palcount * SizeOf(pal[0]));
    end;
  end;
  if (B.PixelFormat = pf24bit) and
     (B.TransparentMode = tmFixed) then
  begin
    key := B.TransparentColor;
    result.c1 := crc32c(result.c1, @key, SizeOf(key));
  end;
  {$ifdef FPC}
  // the LCL's own row length, by which ScanLine[] steps: a DIB row may be
  // longer (a pf1bit row is byte- or word-aligned), the last one read past
  row := B.RawImage.Description.BytesPerLine;
  {$else}
  row := (((w * row) + 31) and (not 31)) shr 3; // inlined BytesPerScanLine
  {$endif FPC}
  for y := 0 to h - 1 do
    result.c[y and 3] := crc32c(result.c[y and 3], B.ScanLine[y], row);
end;

function CreateOrGetBitmapImage(Doc: TPdfDocument; B: TBitmap;
  DrawAt, ClipRc: PPdfBox): PdfString;
var
  jpg: TJpegImage;
  img: TPdfImage;
  hash: THash128Rec; // no DefaultHasher128() because AesNiHash128() makes GPF
begin
  result := '';
  // an empty bitmap gives no image: ScanLine[0] would raise
  if (Doc = nil) or
     (B = nil) or
     (B.Width <= 0) or
     (B.Height <= 0) then
    exit;
  FillZero(hash.b);
  if not Doc.ForceNoBitmapReuse then
  begin
    hash := BitmapHash(B);
    result := Doc.GetXObjectImageName(hash, B.Width, B.Height); // search for matching image
  end;
  if result = '' then
  begin
     // create new if no existing TPdfImage match
    // a colour-keyed bitmap (e.g. from EMR_TRANSPARENTBLT) must stay lossless:
    // JPEG would drop its /Mask and alter the key colour
    if (Doc.ForceJPEGCompression = 0) or
       (B.TransparentMode = tmFixed) then
      img := CreateGraphicImage(Doc, B, true)
    else
    begin
      jpg := TJpegImage.Create;
      try
        jpg.Assign(B);
        img := CreateGraphicImage(Doc, jpg, false);
      finally
        jpg.Free;
      end;
    end;
    img.Hash := hash;
    result := Doc.RegisterImage(img);
  end;
  Doc.DrawImage(result, DrawAt, ClipRc);
end;
{$endif USE_GRAPHICS_UNIT}

{$ifdef USE_GRAPHICS_UNIT}
{$ifdef FPC}
// the rows of B, top first, Bytes bytes per pixel: Data, Stride, Size - the
// LCL's ScanLine[y] is Data + y * BytesPerLine whatever the LineOrder, so a
// bottom-up raw image starts at its last line
procedure ScanRows(B: TBitmap; Bytes: integer; var P: TPdfImagePixels);
var
  d: TRawImageDescription;
begin
  d := B.RawImage.Description;
  if d.LineOrder = riloBottomToTop then
  begin
    P.Data := B.ScanLine[B.Height - 1];
    P.Stride := -PtrInt(d.BytesPerLine);
  end
  else
  begin
    P.Data := B.ScanLine[0];
    P.Stride := d.BytesPerLine;
  end;
  P.Size := PtrInt(B.Height - 1) * PtrInt(d.BytesPerLine) +
            PtrInt(B.Width) * Bytes;
end;

// the pixels of an LCL bitmap as its raw image describes them - the LCL keeps
// no palette, a pf1bit/pf4bit/pf8bit bitmap is gray, and pf24bit/pf32bit are
// 32-bit B,G,R,x on GTK2, A,R,G,B on Cocoa: the layouts of a Windows DIB go
// through as they are, gray as the indexes of a gray ramp, any other layout
// is repacked to RGB through TLazIntfImage, the LCL's own reader
procedure LclPixels(B: TBitmap; var P: TPdfImagePixels; var Buf: RawByteString);
var
  d: TRawImageDescription;
  img: TLazIntfImage;
  x, y, i: integer;
  c: TFPColor;
  dst: PAnsiChar;
begin
  d := B.RawImage.Description;
  P.Width := B.Width;
  P.Height := B.Height;
  if d.Format = ricfGray then
  begin
    SetLength(P.Palette, 768);
    for i := 0 to 255 do
      FillCharFast(PByteArray(P.Palette)[i * 3], 3, i);
    P.Format := ipfIndexed8;
    if (d.BitsPerPixel = 8) and
       (d.Depth = 8) then
    begin
      ScanRows(B, 1, P);
      exit;
    end;
    // 1-bit: one gray level per pixel, read by the LCL from the raw image
    SetLength(Buf, P.Width * P.Height);
    dst := pointer(Buf);
    img := TLazIntfImage.Create(B.RawImage, {DataOwner=}false);
    try
      for y := 0 to P.Height - 1 do
        for x := 0 to P.Width - 1 do
        begin
          dst^ := AnsiChar(img.Colors[x, y].red shr 8);
          inc(dst);
        end;
    finally
      img.Free;
    end;
  end
  else if (d.Format = ricfRGBA) and
          (d.ByteOrder = riboLSBFirst) and
          (d.BitsPerPixel in [24, 32]) and
          (d.RedPrec = 8) and (d.RedShift = 16) and
          (d.GreenPrec = 8) and (d.GreenShift = 8) and
          (d.BluePrec = 8) and (d.BlueShift = 0) then
  begin
    // B, G, R (, x): a Windows DIB row
    if d.BitsPerPixel = 24 then
    begin
      P.Format := ipfBgr24;
      ScanRows(B, 3, P);
    end
    else
    begin
      P.Format := ipfBgrx32;
      ScanRows(B, 4, P);
    end;
    exit;
  end
  else
  begin
    SetLength(Buf, P.Width * P.Height * 3);
    dst := pointer(Buf);
    img := TLazIntfImage.Create(B.RawImage, {DataOwner=}false);
    try
      for y := 0 to P.Height - 1 do
        for x := 0 to P.Width - 1 do
        begin
          c := img.Colors[x, y];
          dst[0] := AnsiChar(c.red shr 8);
          dst[1] := AnsiChar(c.green shr 8);
          dst[2] := AnsiChar(c.blue shr 8);
          inc(dst, 3);
        end;
    finally
      img.Free;
    end;
    P.Format := ipfRgb24;
  end;
  P.Data := pointer(Buf);
  if P.Format = ipfRgb24 then
    P.Stride := P.Width * 3
  else
    P.Stride := P.Width;
  P.Size := length(Buf);
end;
{$endif FPC}

function CreateGraphicImage(Doc: TPdfDocument; Graphic: TGraphic;
  DontAddToFXref: boolean): TPdfImage;
var
  bmp: TBitmap;
  ms: TMemoryStream;
  px: TPdfImagePixels;
  {$ifdef FPC}
  buf: RawByteString;
  {$else}
  entry: array of TPaletteEntry;
  i: integer;
  p: PAnsiChar;
  {$endif FPC}

  procedure NeedBitmap(PF: TPixelFormat);
  begin
    bmp := TBitmap.Create; // create a temp bitmap (pixelformat may change)
    bmp.PixelFormat := PF;
    bmp.Width := Graphic.Width;
    bmp.Height := Graphic.Height;
    bmp.Canvas.Draw(0, 0, Graphic);
  end;

begin
  if (Graphic.Width <= 0) or
     (Graphic.Height <= 0) then
    EPdfInvalidValue.RaiseUtf8('CreateGraphicImage: empty % (% x %)',
      [Graphic.ClassName, Graphic.Width, Graphic.Height]);
  if Graphic.InheritsFrom(TJpegImage) then
  begin
    ms := TMemoryStream.Create;
    try
      SaveJpegData(Doc, TJpegImage(Graphic), ms);
      result := TPdfImage.CreateJpeg(Doc, ms.Memory, ms.Size, Graphic.Width,
        Graphic.Height, DontAddToFXref);
    finally
      ms.Free;
    end;
    exit;
  end;
  if Graphic.InheritsFrom(TBitmap) then
    bmp := TBitmap(Graphic)
  else
    NeedBitmap(pf24bit);
  try
    FillCharFast(px, SizeOf(px), 0);
    {$ifdef FPC}
    if not (bmp.PixelFormat in [pf1bit, pf4bit, pf8bit, pf24bit, pf32bit]) then
      NeedBitmap(pf24bit);
    LclPixels(bmp, px, buf);
    // [ min1 max1 ... minn maxn ]: the color key of a pf24bit bitmap, as on
    // the VCL - whatever layout holds its pixels
    px.HasColorKey := (bmp.PixelFormat = pf24bit) and
                      (bmp.TransparentMode = tmFixed);
    if px.HasColorKey then
      px.ColorKey := bmp.TransparentColor;
    {$else}
    case bmp.PixelFormat of
      pf1bit,
      pf4bit,
      pf8bit:
        begin
          if bmp.PixelFormat <> pf8bit then
            NeedBitmap(pf8bit);
          SetLength(entry, 256); // zeroed: a shorter palette pads with black
          if GetPaletteEntries(bmp.Palette, 0, 256, entry[0]) = 0 then
            // a call, not raise: Delphi 7/2010 then see result set (W1035)
            EPdfInvalidValue.RaiseU('CreateGraphicImage: no palette');
          SetLength(px.Palette, 768);
          p := pointer(px.Palette);
          for i := 0 to 255 do
          begin
            p[0] := AnsiChar(entry[i].peRed);
            p[1] := AnsiChar(entry[i].peGreen);
            p[2] := AnsiChar(entry[i].peBlue);
            inc(p, 3);
          end;
          px.Format := ipfIndexed8;
        end;
    else
      begin
        if not (bmp.PixelFormat in [pf24bit, pf32bit]) then
          NeedBitmap(pf24bit);
        if bmp.PixelFormat = pf24bit then
        begin
          px.Format := ipfBgr24;
          // [ min1 max1 ... minn maxn ]
          px.HasColorKey := bmp.TransparentMode = tmFixed;
          if px.HasColorKey then
            px.ColorKey := bmp.TransparentColor;
        end
        else
          px.Format := ipfBgrx32;
      end;
    end;
    // the rows as ScanLine[] gives them: a DIB is bottom-up
    px.Width := bmp.Width;
    px.Height := bmp.Height;
    px.Data := bmp.ScanLine[0];
    case px.Format of
      ipfIndexed8:
        px.Stride := px.Width;
      ipfBgr24:
        px.Stride := px.Width * 3;
    else
      px.Stride := px.Width * 4;
    end;
    px.Size := px.Stride;
    if px.Height > 1 then
    begin
      px.Stride := PAnsiChar(bmp.ScanLine[1]) - PAnsiChar(px.Data);
      px.Size := PtrInt(px.Height - 1) * abs(px.Stride) + px.Size;
    end;
    {$endif FPC}
    result := TPdfImage.CreatePixels(Doc, px, DontAddToFXref);
  finally
    if bmp <> Graphic then
      bmp.Free;
  end;
end;
{$endif USE_GRAPHICS_UNIT}

{ ************ TPdfDocumentGdi for GDI/TCanvas rendering support }

{$ifdef USE_METAFILE}

procedure SetGdiComment(h: HDC; pgc: TPdfGdiComment; data: pointer; len: PtrInt;
  const last: RawByteString = '');
var
  tmp: TSynTempAdder;
begin
  tmp.Init;
  tmp.AddDirect(AnsiChar(pgc));
  tmp.Add(data, len);
  tmp.Add(last);
  {$ifdef FPC}
  windows.GdiComment(h, tmp.Size, PByte(tmp.Buffer)^);
  {$else}
  windows.GdiComment(h, tmp.Size, tmp.Buffer);
  {$endif FPC}
  tmp.Store.Done;
end;

procedure GdiCommentBookmark(MetaHandle: HDC; const aBookmarkName: RawUtf8);
begin
  // high(TPdfGdiComment)<$47 so it will never begin with GDICOMMENT_IDENTIFIER
  SetGdiComment(MetaHandle, pgcBookmark, nil, 0, aBookMarkName);
end;

procedure GdiCommentOutline(MetaHandle: HDC; const aTitle: RawUtf8; aLevel: integer);
begin
  SetGdiComment(MetaHandle, pgcOutline, @aLevel, 4, aTitle);
end;

procedure GdiCommentLink(MetaHandle: HDC; const aBookmarkName: RawUtf8;
  const aRect: TRect; NoBorder: boolean);
const
  pgc: array[boolean] of TPdfGdiComment = (pgcLink, pgcLinkNoBorder);
begin
  SetGdiComment(MetaHandle, pgc[NoBorder], @aRect, SizeOf(aRect), aBookmarkName);
end;

var
  // the file names GdiCommentJpegDirect recorded: the only ones pgcJpegDirect reads
  JpegDirectLock: TLightLock;
  JpegDirectNames: TRawUtf8DynArray;

function JpegDirectRecorded(const aFileName: RawUtf8): boolean;
begin
  JpegDirectLock.Lock;
  try
    result := FindRawUtf8(JpegDirectNames, aFileName) >= 0;
  finally
    JpegDirectLock.UnLock;
  end;
end;

procedure GdiCommentJpegDirect(MetaHandle: HDC; const aFileName: RawUtf8;
  const aRect: TRect);
begin
  JpegDirectLock.Lock;
  try
    AddRawUtf8(JpegDirectNames, aFileName, {NoDuplicates=}true);
  finally
    JpegDirectLock.UnLock;
  end;
  SetGdiComment(MetaHandle, pgcJpegDirect, @aRect, SizeOf(aRect), aFileName);
end;

procedure GdiCommentBeginMarkContent(MetaHandle: HDC;
  Group: TPdfOptionalContentGroup);
begin
  SetGdiComment(MetaHandle, pgcBeginMarkContent, @Group, SizeOf(Group));
end;

procedure GdiCommentEndMarkContent(MetaHandle: HDC);
begin
  SetGdiComment(MetaHandle, pgcEndMarkContent, nil, 0);
end;


{ TPdfDocumentGdi }

function TPdfDocumentGdi.AddPage: TPdfPage;
begin
  if (fCanvas <> nil) and
     (TPdfCanvasAccess(fCanvas).fPage <> nil) then
    TPdfPageGdi(TPdfCanvasAccess(fCanvas).fPage).FlushVclCanvas;
  result := inherited AddPage;
  // as expected in SaveToStream() below
  TPdfObjectAccess(TPdfObject(TPdfCanvasAccess(fCanvas).fContents)).fSaveAtTheEnd := true;
end;

constructor TPdfDocumentGdi.Create(AUseOutlines: boolean; ACodePage: integer;
  APdfA: TPdfALevel
  {$ifdef USE_PDFSECURITY}; AEncryption: TPdfEncryption{$endif});
begin
  inherited;
  ScreenLogPixels := GdiScreenLogPixels; // the screen this canvas stands for
  fTPdfPageClass := TPdfPageGdi;
  fUseMetaFileTextPositioning := tpSetTextJustification;
  fKerningHScaleBottom := 99.0;
  fKerningHScaleTop := 101.0;
end;

function TPdfDocumentGdi.GetVclCanvas: TCanvas;
var
  page: TPdfPageGdi;
begin
  page := TPdfPageGdi(TPdfCanvasAccess(fCanvas).fPage);
  if page.fVclCurrentCanvas = nil then
    page.CreateVclCanvas;
  result := page.fVclCurrentCanvas;
end;

function TPdfDocumentGdi.GetVclCanvasSize: TSize;
var
  page: TPdfPageGdi;
begin
  if (fCanvas <> nil) and
     (TPdfCanvasAccess(fCanvas).fPage <> nil) then
  begin
    page := TPdfPageGdi(TPdfCanvasAccess(fCanvas).fPage);
    if page.fVclCurrentCanvas = nil then
      page.CreateVclCanvas;
    result := page.fVclCanvasSize;
  end
  else
    Int64(result) := 0;
end;

procedure TPdfDocumentGdi.SaveToStream(AStream: TStream; ForceModDate: TDateTime);
var
  i: PtrInt;
  P: TPdfPageGdi;
begin
  // write the file header
  SaveToStreamDirectBegin(AStream, ForceModDate);
  // then draw the pages VCL/LCL Canvas content on the fly (miminal memory use)
  for i := 0 to fRawPages.Count - 1 do
  begin
    P := fRawPages.List[i];
    P.FlushVclCanvas;
    if P.fVclMetaFileCompressed <> '' then
    begin
      P.SetVclCurrentMetaFile;
      try
        fCanvas.SetPage(P);
        RenderMetaFile(fCanvas, P.fVclCurrentMetaFile, 1, 1, 0, 0,
          fUseMetaFileTextPositioning, KerningHScaleBottom, KerningHScaleTop,
          fUseMetaFileTextClipping);
      finally
        FreeAndNil(P.fVclCurrentMetaFile);
      end;
      inherited SaveToStreamDirectPageFlush;
    end;
  end;
  // finish to write PDF content to destination stream
  SaveToStreamDirectEnd;
end;

procedure TPdfDocumentGdi.SaveToStreamDirectPageFlush(FlushCurrentPageNow: boolean);
var
  P: TPdfPageGdi;
begin
  if fRawPages.Count > 0 then
  begin
    P := fRawPages.List[fRawPages.Count - 1];
    if (P = TPdfCanvasAccess(fCanvas).fPage) and
       (P.fVclMetaFileCompressed = '') and
       (P.fVclCurrentMetaFile <> nil) and
       (P.fVclCurrentCanvas <> nil) then
    begin
      FreeAndNil(P.fVclCurrentCanvas); // manual P.SetVclCurrentMetaFile
      try
        // force flush NOW
        TPdfObjectAccess(TPdfObject(TPdfCanvasAccess(fCanvas).fContents)).fSaveAtTheEnd := false;
        RenderMetaFile(fCanvas, P.fVclCurrentMetaFile, 1, 1, 0, 0,
          fUseMetaFileTextPositioning, KerningHScaleBottom, KerningHScaleTop,
          fUseMetaFileTextClipping);
      finally
        FreeAndNil(P.fVclCurrentMetaFile);
      end;
    end;
  end;
  inherited SaveToStreamDirectPageFlush;
end;


{ TPdfPageGdi }

procedure TPdfPageGdi.SetVclCurrentMetaFile;
var
  tmp: RawByteString;
  str: TStream;
begin
  assert(fVclCurrentMetaFile = nil);
  fVclCurrentMetaFile := TMetaFile.Create;
  fVclCanvasSize.cx := MulDiv(PageWidth, fDoc.ScreenLogPixels, 72);
  fVclCanvasSize.cy := MulDiv(PageHeight, fDoc.ScreenLogPixels, 72);
  fVclCurrentMetaFile.Width := fVclCanvasSize.cx;
  fVclCurrentMetaFile.Height := fVclCanvasSize.cy;
  if fVclMetaFileCompressed <> '' then
  begin
    SetLength(tmp, SynLZdecompressdestlen(pointer(fVclMetaFileCompressed)));
    SynLZdecompress1(pointer(fVclMetaFileCompressed),
      length(fVclMetaFileCompressed), pointer(tmp));
    str := TRawByteStringStream.Create(tmp);
    try
      fVclCurrentMetaFile.LoadFromStream(str);
    finally
      str.Free;
    end;
  end;
end;

procedure TPdfPageGdi.CreateVclCanvas;
begin
  SetVclCurrentMetaFile;
  fVclCurrentCanvas := TMetaFileCanvas.Create(fVclCurrentMetaFile,
    TPdfDocumentAccess(fDoc).EmfDC);
end;

procedure TPdfPageGdi.FlushVclCanvas;
var
  str: TRawByteStringStream;
  len: integer;
begin
  if (self = nil) or
     (fVclCurrentCanvas = nil) then
    exit;
  FreeAndNil(fVclCurrentCanvas);
  assert(fVclCurrentMetaFile <> nil);
  str := TRawByteStringStream.Create;
  try
    fVclCurrentMetaFile.SaveToStream(str);
    len := length(str.DataString);
    SetLength(fVclMetaFileCompressed, SynLZcompressdestlen(len));
    SetLength(fVclMetaFileCompressed, SynLZcompress1(
      pointer(str.DataString), len, pointer(fVclMetaFileCompressed)));
  finally
    str.Free;
  end;
  FreeAndNil(fVclCurrentMetaFile);
end;

destructor TPdfPageGdi.Destroy;
begin
  FreeAndNil(fVclCurrentCanvas);
  FreeAndNil(fVclCurrentMetaFile);
  inherited;
end;


{ TPdfForm }

constructor TPdfForm.Create(aDoc: TPdfDocumentGdi; aMetaFile: TMetafile);
var
  P: TPdfPageGdi;
  res: TPdfDictionary;
  w, h: integer;
  c: TPdfCanvasAccess;
  oldPage: TPdfPage;
  oldFonts: TPdfDictionary;
  oldContents: TPdfStream;
  oldFactor, oldLineWidth: single;
  oldGState, oldCTM: integer;
  oldTextState: TPdfTextStateSavedDynArray;
  oldReselect: boolean;
  oldNewPath, oldArtifact, oldPathArtifact, oldRtl: boolean;
begin
  inherited Create(aDoc, true);
  w := aMetaFile.Width;
  h := aMetaFile.Height;
  P := TPdfPageGdi.Create(nil);
  try
    res := TPdfDictionary.Create(aDoc.fXRef);
    fFontList := TPdfDictionary.Create(nil);
    res.AddItem('Font', fFontList);
    res.AddItem('ProcSet',
      TPdfArray.CreateNames(nil, ['PDF', 'Text', 'ImageC']));
    // owned by the form from now on, also if the rendering raises
    fAttributes.AddItem('Type', 'XObject');
    fAttributes.AddItem('Subtype', 'Form');
    fAttributes.AddItem('BBox', TPdfArray.Create(nil, [0, 0, w, h]));
    fAttributes.AddItem('Matrix', TPdfRawText.Create('[1 0 0 1 0 0]'));
    fAttributes.AddItem('Resources', res);
    P.PageHeight := h; // the Y flip of the integer coordinates
    TPdfDocumentAccess(TPdfDocument(aDoc)).ShareFormResources(res, P);
    // the document's canvas draws into the form, then back where it was -
    // field by field: there may be no current page (SetPage needs one)
    c := TPdfCanvasAccess(TPdfDocumentAccess(TPdfDocument(aDoc)).fCanvas);
    oldPage := c.fPage;
    oldFonts := c.fPageFontList;
    oldContents := c.fContents;
    oldFactor := c.fFactor;
    oldLineWidth := c.fLineWidth;
    oldGState := c.fGStateDepth;
    oldTextState := c.fTextStateSaved;
    oldReselect := c.fFontReselect;
    oldCTM := c.fCTMDepth;
    oldNewPath := c.fNewPath;
    oldArtifact := c.fArtifactOpen;
    oldPathArtifact := c.fPathArtifact;
    oldRtl := c.RightToLeftText;
    try
      c.fPage := P;
      c.fPageFontList := fFontList;
      c.fContents := self;
      c.fFactor := 1;
      c.fLineWidth := 1;
      c.fGStateDepth := 0;
      c.fTextStateSaved := nil; // the form's q/Q, not the page's
      c.fFontReselect := false;
      c.fCTMDepth := 0;
      // an artifact the page left open is not the form's to close, nor the
      // path flag of an enumeration
      c.fNewPath := false;
      c.fArtifactOpen := false;
      c.fPathArtifact := false;
      RenderMetaFile(c, aMetaFile);
    finally
      c.fPage := oldPage;
      c.fPageFontList := oldFonts;
      c.fContents := oldContents;
      c.fFactor := oldFactor;
      c.fLineWidth := oldLineWidth;
      c.fGStateDepth := oldGState;
      c.fTextStateSaved := oldTextState;
      c.fFontReselect := oldReselect;
      c.fCTMDepth := oldCTM;
      c.fNewPath := oldNewPath;
      c.fArtifactOpen := oldArtifact;
      c.fPathArtifact := oldPathArtifact;
      c.RightToLeftText := oldRtl; // the metafile's text sets it
    end;
  finally
    P.Free;
  end;
end;

type
  TFontSpec = packed record
    angle: SmallInt; // -360..+360
    // logical units: a fraction for a stock font under a map mode
    ascent, descent, cell: single;
    // abs(lfHeight) of the same units: the integer rounds to 0 there
    height: single;
  end;

  TPdfEnumStatePen = record
    Null: boolean;
    Color, style: integer;
    Width: single;
  end;

  /// EMR_CREATEBRUSHINDIRECT as the EMF stores it, with a 32-bit LOGBRUSH
  // - the windows unit of FPC 3.2.2 declares lb as LOGBRUSH, whose ULONG_PTR
  // lbHatch moves the fields on Win64: every brush was read as black there
  TEmrCreateBrushIndirect32 = record
    emr: TEMR;
    ihBrush: cardinal;
    lbStyle, lbColor, lbHatch: cardinal;
  end;
  PEmrCreateBrushIndirect32 = ^TEmrCreateBrushIndirect32;

  /// EMR_EXTCREATEPEN as the EMF stores it, with a 32-bit EXTLOGPEN
  // - the same with FPC 3.2.2 on Win64: elpHatch is a ULONG_PTR there
  TEmrExtCreatePen32 = record
    emr: TEMR;
    ihPen, offBmi, cbBmi, offBits, cbBits: cardinal;
    elpPenStyle, elpWidth, elpBrushStyle, elpColor, elpHatch: cardinal;
  end;
  PEmrExtCreatePen32 = ^TEmrExtCreatePen32;

  /// EMR_SETDIBITSTODEVICE as the EMF stores it
  TEmrSetDIBitsToDevice32 = record
    emr: TEMR;
    rclBounds: TRect;
    xDest, yDest, xSrc, ySrc, cxSrc, cySrc: integer;
    offBmiSrc, cbBmiSrc, offBitsSrc, cbBitsSrc: cardinal;
    iUsageSrc, iStartScan, cScans: cardinal;
  end;
  PEmrSetDIBitsToDevice32 = ^TEmrSetDIBitsToDevice32;

  /// a state of the EMF enumeration engine, for the PDF canvas
  // - used also for the SaveDC/RestoreDC stack
  TPdfEnumState = record
    Position: TPoint;
    Moved: boolean;
    WinSize, ViewSize: TSize;
    WinOrg, ViewOrg: TPoint;
    //transformation and clipping
    WorldTransform: XFORM; //current
    MetaRgn: TPdfBox;      //clipping
    ClipRgn: TPdfBox;      //clipping
    ClipRgnNull: boolean;  //clipping
    // the region of EMR_EXTSELECTCLIPRGN, 1-based in TPdfEnum.fClipRegions:
    // 0 if none
    ClipRegion: integer;
    // the regions EMR_SETMETARGN made part of the meta region, 1-based in
    // TPdfEnum.fMetaClips: 0 if none
    MetaClip: integer;
    MappingMode: integer;
    PolyFillMode: integer;
    StretchBltMode: integer;
    ArcDirection: integer;
    // current selected pen
    Pen: TPdfEnumStatePen;
    // current selected brush
    Brush: record
      Null: boolean;
      Color: integer;
      Style: integer;
    end;
    // current selected font
    Font: record
      Color: integer;
      Align: integer;
      BkMode, BkColor: integer;
      Spec: TFontSpec;
      // a font of the metafile is selected, not a stock font
      Selected: boolean;
      // the code page of the stock font while none is (StockFontCodePage)
      StockCodePage: cardinal;
      // that stock font (GetStockObject index), measured again when the map
      // mode changes: its size is of device pixels
      StockFont: integer;
      LogFont: TLogFontW; // better be the last entry in TPdfEnumState record
    end;
  end;

  // the rectangles of a clip region, as PDF boxes
  TPdfBoxDynArray = array of TPdfBox;

  /// internal state machine used during EMF drawing
  // - contain the EMF enumeration engine state parameters
  TPdfEnum = class
  private
    fStrokeColor: integer;
    fFillColor: integer;
    fPenStyle: integer;
    fPenWidth: single;
    fInitTransformMatrix: XFORM;
    fInitMetaRgn: TPdfBox;
    procedure SetFillColor(Value: integer);
    procedure SetStrokeColor(Value: integer);
  protected
    fCanvas: TPdfCanvasAccess;
    // the pen/font/brush objects table, indexed like the THandleTable
    fObj: array of record
      case kind: integer of
        OBJ_PEN:
          (PenColor: integer;
           PenStyle: integer;
           PenWidth: single);
        OBJ_FONT:
          (FontSpec: TFontSpec;
           LogFont: TLogFontW);
        OBJ_BRUSH:
          (BrushColor: integer;
           BrushNull: boolean;
           BrushStyle: integer);
    end;
    // SaveDC/RestoreDC stack
    fDCIndex: integer;
    // the saved states, as deep as the metafile saves them: grown by SaveDC
    // only, so the st pointer of EnumEMFFunc stays valid after other records
    fDC: array of TPdfEnumState;
    // the clip regions as PDF boxes, kept so that RestoreDC can apply the
    // one of the state it restores
    fClipRegions: array of TPdfBoxDynArray;
    // a region SetMetaRgn kept, inside the ones kept before it (Parent)
    fMetaClips: array of record
      Region, Parent: integer;
    end;
    // what the q of the canvas hold: fMetaActive, then fClipActive; 0 if none
    fMetaActive: integer;
    fClipActive: integer;
    // from EMR_BEGINPATH to EMR_ENDPATH: the path's geometry goes to a stream
    // of its own, all else (pen, text, bitmaps) to the page
    fPathRecording: boolean;
    fPathStream: TPdfStream;
    // within a geometry record: the page's contents and path artifact
    fPathIn: boolean;
    fPathSaved: TPdfStream;
    fPathSavedArtifact: boolean;
    // the path artifact the geometry opened in fPathStream
    fPathArtifact: boolean;
    // the recorded path until its painting record, and whether it opened a
    // path artifact, which the painting operator closes
    fPathBuf: RawByteString;
    fPathBufArtifact: boolean;
    // the text of the path apart, as PDF text cannot join a path: painted
    // after it in a text render mode
    fPathText: TPdfStream;
    fPathTextBuf: RawByteString;
    // the reference device of the header: MM_ISOTROPIC starts from it
    fDevicePx, fDeviceMm: TSize;
    // the pixels the last raster operation that reads the destination left,
    // with the record and the place: the next record there starts from them
    fRopBitmap: TBitmap;
    fRopRecord: integer;
    fRopBox, fRopClip: TPdfBox;
    // the number of the current record
    fRecord: integer;
  public
    constructor Create(ACanvas: TPdfCanvas);
    destructor Destroy; override;
    procedure SaveDC;
    procedure RestoreDC(Relative: integer);
    // make Meta and Region (0 = none) the clip of the canvas: Q of the q
    // that are not part of it
    procedure SelectClip(Meta, Region: integer);
    // after a Q: the colours, the line width and the dash are those of before
    procedure GStateRestored;
    // EMR_BEGINPATH: record the path apart, PDF allows no q/Q within it
    procedure PathBegin;
    // around a record of the path's geometry: to its stream and back
    procedure PathIn;
    procedure PathOut;
    // EMR_ENDPATH: back to the page's contents, the path kept
    procedure PathClose;
    // a painting record: back to the page, what it left open ended
    procedure PathPaint;
    // write the kept path, after the clip and the pen of its painting
    // - CloseFigures for EMR_STROKEANDFILLPATH, which closes each figure
    procedure PathReplay(CloseFigures: boolean = false);
    // after the painting operator: the text of the path filled, stroked or both
    procedure PathTextPaint(Fill, Stroke: boolean);
    // the path is painted or dropped
    procedure PathDone;
    procedure NeedPen;
    procedure NeedBrushAndPen;
    procedure FlushPenBrush;
    procedure SelectObjectFromIndex(iObject: integer);
    procedure TextOut(var r: TEMRExtTextOut);
    // EMR_EXTTEXTOUTA/W between EMR_BEGINPATH and EMR_ENDPATH
    procedure PathTextOut(var R: TEMRExtTextOut);
    procedure ScaleMatrix(Custom: PXForm; iMode: integer);
    // the extents of a record, or of EMR_SETMAPMODE (Mode <> 0)
    procedure SetExtents(Window: boolean; const Size: TSize; Mode: integer = 0);
    // EMR_SCALEWINDOWEXTEX/EMR_SCALEVIEWPORTEXTEX: xNum, xDenom, yNum, yDenom
    procedure ScaleExtents(Window: boolean; Factors: PIntegerArray);
    procedure HandleComment(Kind: TPdfGdiComment; P: PAnsiChar; Len: integer);
    procedure CreateFont(ALogFont: PEMRExtCreateFontIndirect);
    // Source as the reference DC selects it: its pitch and metrics
    procedure MeasureFont(const Source: TLogFontW; var LogFont: TLogFontW;
      var Spec: TFontSpec);
    // if Canvas.Doc.JPEGCompression<>0, draw not as a bitmap but jpeg encoded
    procedure DrawBitmap(xs, ys, ws, hs, xd, yd, wd, hd, usage: integer;
      Bmi: PBitmapInfo; bits: pointer; clipRect: PRect; xSrcTransform: PXForm;
      dwRop: DWord; transparent: TPdfColorRGB = $FFFFFFFF;
      DeviceSize: boolean = false; Mask: PEMRMaskBlt = nil);
    // apply the mask and the two raster operations of EMR_MASKBLT to the
    // source pixels: returns the colour of those that keep the destination
    function MaskBitmap(Bmp: TBitmap; Mask: PEMRMaskBlt): TPdfColorRGB;
    procedure FillRectangle(const Rect: TRect);
    procedure FillBox(const Box: TPdfBox);
    procedure FillBoxColor(const Box: TPdfBox; Color: integer);
    // the current value set to SetRGBFillColor (rg)
    property FillColor: integer
      read fFillColor write SetFillColor;
    // the current value set to SetRGBStrokeColor (RG)
    property StrokeColor: integer
      read fStrokeColor write SetStrokeColor;
    // WorldTransform
    property InitTransformMatrix: XFORM
      read fInitTransformMatrix write fInitTransformMatrix;
    // MetaRgn - clipping
    procedure InitMetaRgn(const ClientRect: TRect);
    procedure SetMetaRgn;
    // the part of two boxes both cover, normalized: empty if none
    function IntersectClipRect(
      const ClpRect: TPdfBox; const CurrRect: TPdfBox): TPdfBox;
    // the box around the rectangles of Region (1-based in fClipRegions)
    function RegionBox(Region: integer): TPdfBox;
    // EMR_INTERSECTCLIPRECT: a new region, the current one within Rect
    procedure IntersectClip(const Rect: TRect);
    // a rectangle of device units, as the region of EMR_EXTSELECTCLIPRGN:
    // no window, viewport nor world transform - unnormalized, as BoxI
    function DeviceBox(const Rect: TRect): TPdfBox;
    // the bounds of a record (rclBounds): device units, right and bottom
    // included - normalized
    function DeviceBoundsBox(const Rect: TRect): TPdfBox;
    procedure ExtSelectClipRgn(data: PEMRExtSelectClipRgn);
    // the boxes of the current region, normalized: around the header bounds if none
    function CurrentBoxes: TPdfBoxDynArray;
    // Boxes as a new region, selected: none clips everything
    procedure SelectRegion(const Boxes: TPdfBoxDynArray);
    // EMR_EXCLUDECLIPRECT: the current region without Rect
    procedure ExcludeClip(const Rect: TRect);
    // EMR_OFFSETCLIPRGN: the current region moved by logical units
    procedure OffsetClip(const Offset: TPoint);
    // get current clipping area
    function GetClipRect: TPdfBox;
    procedure GradientFill(Data: PEMGradientFill);
    procedure PolyPoly(Data: PEMRPolyPolygon; iType: integer);
  end;

const
  ETO_PDY = $2000; // ExtTextOut: dx holds an x,y pair per glyph
  // record types the FPC windows unit does not declare
  EMR_SCALEVIEWPORTEXTEX = 31;
  EMR_SCALEWINDOWEXTEX = 32;
  EMR_MASKBLT = 78;
  EMR_SETDIBITSTODEVICE = 80;
  EMR_CREATEMONOBRUSH = 93;
  EMR_CREATEDIBPATTERNBRUSHPT = 94;
  STOCKBRUSHCOLOR: array[WHITE_BRUSH..BLACK_BRUSH] of integer = (
    clWhite, $AAAAAA, $808080, $666666, clBlack);
  STOCKPENCOLOR: array[WHITE_PEN..BLACK_PEN] of integer = (
    clWhite, clBlack);

function CenterPoint(const Rect: TRect): TPoint;
  {$ifdef HASINLINE} inline;{$endif}
begin
  result.X := (Rect.Right + Rect.Left) div 2;
  result.Y := (Rect.Bottom + Rect.Top) div 2;
end;

// the region data of a record, nil unless its header and its rectangles lie
// within the record
function EmfRecordRgn(R: PEnhMetaRecord; Data: pointer;
  CbData: cardinal): PRgnData;
var
  off: PtrUInt;
begin
  result := nil;
  off := PtrUInt(Data) - PtrUInt(R);
  if (CbData < SizeOf(TRgnDataHeader)) or
     (Int64(off) + CbData > R^.nSize) then
    exit;
  if (PRgnData(Data)^.rdh.dwSize < SizeOf(TRgnDataHeader)) or
     (PRgnData(Data)^.rdh.dwSize > CbData) or
     (Int64(PRgnData(Data)^.rdh.nCount) * SizeOf(TRect) >
       CbData - PRgnData(Data)^.rdh.dwSize) then
    exit;
  result := Data;
end;

// the DIB of a bitmap record, nil unless its header and its bits lie within
// the record: a raster operation without a source leaves the sizes 0
function EmfRecordDib(R: PEnhMetaRecord; OffBmi, CbBmi, OffBits,
  CbBits: cardinal): PBitmapInfo;
var
  h: PBitmapInfoHeader;
  stride: Int64;
begin
  result := nil;
  if (OffBmi = 0) or
     (OffBits = 0) or
     (CbBmi < SizeOf(TBitmapInfoHeader)) or
     (CbBits = 0) or
     (Int64(OffBmi) + CbBmi > R^.nSize) or
     (Int64(OffBits) + CbBits > R^.nSize) then
    exit;
  h := pointer(PtrUInt(R) + OffBmi);
  if (h^.biSize < SizeOf(TBitmapInfoHeader)) or
     (h^.biSize > CbBmi) or
     (h^.biWidth = 0) or
     (h^.biHeight = 0) then
    exit;
  if (h^.biCompression = BI_RGB) or
     (h^.biCompression = BI_BITFIELDS) then
  begin
    // the bits StretchDIBits reads: rows padded to 32 bits
    stride := ((Int64(Abs(h^.biWidth)) * h^.biBitCount + 31) div 32) * 4;
    if stride * Abs(h^.biHeight) > CbBits then
      exit;
  end;
  result := pointer(h);
end;

// false for a poly record whose point counts do not fit its size, or a
// bezier record without whole curves: its handler would read past it
function EmfPolyFits(R: PEnhMetaRecord): boolean;
var
  head, n, sum: Int64;
  i, polys: PtrInt;
  counts: PCardinalArray;
begin
  result := true;
  n := 0; // Delphi warns W1036 for the curve check below without it
  case R^.iType of
    EMR_POLYGON, EMR_POLYLINE, EMR_POLYBEZIER, EMR_POLYBEZIERTO,
    EMR_POLYLINETO:
      begin
        n := PEMRPolyline(R)^.cptl;
        head := PtrUInt(@PEMRPolyline(R)^.aptl) - PtrUInt(R);
        result := (n > 0) and
                  (head + n * SizeOf(TPointL) <= R^.nSize);
      end;
    EMR_POLYGON16, EMR_POLYLINE16, EMR_POLYBEZIER16, EMR_POLYBEZIERTO16,
    EMR_POLYLINETO16:
      begin
        n := PEMRPolyline16(R)^.cpts;
        head := PtrUInt(@PEMRPolyline16(R)^.apts) - PtrUInt(R);
        result := (n > 0) and
                  (head + n * SizeOf(TSmallPoint) <= R^.nSize);
      end;
    EMR_POLYDRAW:
      begin
        n := PEMRPolyDraw(R)^.cptl;
        head := PtrUInt(@PEMRPolyDraw(R)^.aptl) - PtrUInt(R);
        result := head + n * (SizeOf(TPointL) + 1) <= R^.nSize;
      end;
    EMR_POLYDRAW16:
      begin
        n := PEMRPolyDraw16(R)^.cpts;
        head := PtrUInt(@PEMRPolyDraw16(R)^.apts) - PtrUInt(R);
        result := head + n * (SizeOf(TSmallPoint) + 1) <= R^.nSize;
      end;
    EMR_POLYPOLYGON, EMR_POLYPOLYLINE, EMR_POLYPOLYGON16, EMR_POLYPOLYLINE16:
      begin
        // the same layout but the point size: nPolys, cptl, counts, points
        n := PEMRPolyPolyline(R)^.nPolys;
        head := PtrUInt(@PEMRPolyPolyline(R)^.aPolyCounts) - PtrUInt(R);
        sum := PEMRPolyPolyline(R)^.cptl;
        if R^.iType in [EMR_POLYPOLYGON, EMR_POLYPOLYLINE] then
          result := head + n * 4 + sum * SizeOf(TPointL) <= R^.nSize
        else
          result := head + n * 4 + sum * SizeOf(TSmallPoint) <= R^.nSize;
        result := result and
                  (n > 0);
        if result then
        begin
          // each polygon reads its count of points, at least one
          counts := @PEMRPolyPolyline(R)^.aPolyCounts;
          polys := n; // fits: n * 4 is within the record
          for i := 0 to polys - 1 do
          begin
            if counts^[i] = 0 then
            begin
              result := false;
              exit;
            end;
            dec(sum, counts^[i]);
          end;
          result := sum = 0;
        end;
      end;
  end;
  // whole curves: a start and three points each, or three points each
  if result then
    case R^.iType of
      EMR_POLYBEZIER, EMR_POLYBEZIER16:
        result := n mod 3 = 1;
      EMR_POLYBEZIERTO, EMR_POLYBEZIERTO16:
        result := n mod 3 = 0;
    end;
end;

/// EMF enumeration callback function, called from GDI
// - draw most content on PDF canvas (do not render 100% GDI content yet)
function EnumEMFFunc(DC: HDC; var Table: THandleTable; R: PEnhMetaRecord;
  NumObjects: DWord; E: TPdfEnum): LongBool; stdcall;
var
  st: ^TPdfEnumState;
  box: TPdfBox;
  n: cardinal;
  rr: PEMRRoundRect;
  bb: PEMRBitBlt;
  sb: PEMRStretchBlt;
  mb: PEMRMaskBlt;
  sdib: PEMRStretchDIBits;
  sdev: PEmrSetDIBitsToDevice32;
  tb: PEMRTransparentBLT;
  ab: PEMRAlphaBlend;
  bmi: PBitmapInfo;
  bmicopy: RawByteString;
  i: PtrInt;
  cp: TPoint;
  brushnull: boolean;
  brushcolor, brushstyle: integer;
  px: single;
  InitTransX: XForm;
  polytypes: PByteArray;
begin
  result := true;
  inc(E.fRecord);
  if not EmfPolyFits(R) then
    exit; // a malformed record is skipped, as a whole
  st := @E.fDC[E.fDCIndex];
  if E.fPathRecording then
    case R^.iType of
      EMR_MOVETOEX, EMR_LINETO, EMR_RECTANGLE, EMR_ELLIPSE, EMR_ROUNDRECT,
      EMR_ARC, EMR_ARCTO, EMR_PIE, EMR_CHORD, EMR_POLYGON, EMR_POLYLINE,
      EMR_POLYGON16, EMR_POLYLINE16, EMR_POLYPOLYGON, EMR_POLYPOLYGON16,
      EMR_POLYPOLYLINE, EMR_POLYPOLYLINE16, EMR_POLYBEZIER, EMR_POLYBEZIER16,
      EMR_POLYBEZIERTO, EMR_POLYBEZIERTO16, EMR_POLYLINETO, EMR_POLYLINETO16,
      EMR_POLYDRAW, EMR_POLYDRAW16, EMR_CLOSEFIGURE:
        E.PathIn;
    end;
  case R^.iType of
    EMR_HEADER:
      begin
        SetLength(E.fObj, PEnhMetaHeader(R)^.nHandles);
        E.fDevicePx := PEnhMetaHeader(R)^.szlDevice;
        E.fDeviceMm := PEnhMetaHeader(R)^.szlMillimeters;
        st^.WinOrg.X := 0;
        st^.WinOrg.Y := 0;
        st^.ViewOrg.X := 0;
        st^.ViewOrg.Y := 0;
        st^.MappingMode := GetMapMode(DC);
        st^.PolyFillMode := GetPolyFillMode(DC);
        st^.StretchBltMode := GetStretchBltMode(DC);
        st^.ArcDirection := AD_COUNTERCLOCKWISE;
        InitTransX := DefaultIdentityMatrix;
        E.InitTransformMatrix := InitTransX;
        E.ScaleMatrix(@InitTransX, MWT_SET); // keep init
        E.InitMetaRgn(TRect(PEnhMetaHeader(R)^.rclBounds));
        // the font of a new DC: text before any selection had size 0
        E.SelectObjectFromIndex(integer(cardinal($80000000) or SYSTEM_FONT));
      end;
    EMR_SETWINDOWEXTEX:
      E.SetExtents(true, PEMRSetWindowExtEx(R)^.szlExtent);
    EMR_SETWINDOWORGEX:
      st^.WinOrg := PEMRSetWindowOrgEx(R)^.ptlOrigin;
    EMR_SETVIEWPORTEXTEX:
      E.SetExtents(false, PEMRSetViewPortExtEx(R)^.szlExtent);
    EMR_SCALEWINDOWEXTEX,
    EMR_SCALEVIEWPORTEXTEX: // emr, then the four factors
      E.ScaleExtents(R^.iType = EMR_SCALEWINDOWEXTEX,
        pointer(PAnsiChar(R) + SizeOf(TEMR)));
    EMR_SETVIEWPORTORGEX:
      st^.ViewOrg := PEMRSetViewPortOrgEx(R)^.ptlOrigin;
    EMR_SETBKMODE:
      st^.Font.BkMode := PEMRSetBkMode(R)^.iMode;
    EMR_SETBKCOLOR:
      if PEMRSetBkColor(R)^.crColor = cardinal(clNone) then
        st^.Font.BkColor := 0
      else
        st^.Font.BkColor := PEMRSetBkColor(R)^.crColor;
    EMR_SETTEXTCOLOR:
      if PEMRSetTextColor(R)^.crColor = cardinal(clNone) then
        st^.Font.Color := 0
      else
        st^.Font.Color := PEMRSetTextColor(R)^.crColor;
    EMR_SETTEXTALIGN:
      st^.Font.Align := PEMRSetTextAlign(R)^.iMode;
    EMR_EXTTEXTOUTA,
    EMR_EXTTEXTOUTW:
      if E.fPathRecording then
        E.PathTextOut(PEMRExtTextOut(R)^)
      else
        E.TextOut(PEMRExtTextOut(R)^);
    EMR_SAVEDC:
      E.SaveDC;
    EMR_RESTOREDC:
      E.RestoreDC(PEMRRestoreDC(R)^.iRelative);
    EMR_SETWORLDTRANSFORM:
      E.ScaleMatrix(@PEMRSetWorldTransform(R)^.xform, MWT_SET);
    EMR_CREATEPEN:
      begin
        n := PEMRCreatePen(R)^.ihPen - 1;
        if n < cardinal(length(E.fObj)) then
        begin
          E.fObj[n].kind := OBJ_PEN;
          E.fObj[n].PenColor := PEMRCreatePen(R)^.lopn.lopnColor;
          E.fObj[n].PenWidth := PEMRCreatePen(R)^.lopn.lopnWidth.X;
          E.fObj[n].PenStyle := PEMRCreatePen(R)^.lopn.lopnStyle;
        end;
      end;
    EMR_CREATEBRUSHINDIRECT:
      begin
        n := PEmrCreateBrushIndirect32(R)^.ihBrush - 1;
        if n < cardinal(length(E.fObj)) then
        begin
          E.fObj[n].kind := OBJ_BRUSH;
          E.fObj[n].BrushColor := PEmrCreateBrushIndirect32(R)^.lbColor;
          E.fObj[n].BrushNull := (PEmrCreateBrushIndirect32(R)^.lbStyle = BS_NULL);
          E.fObj[n].BrushStyle := PEmrCreateBrushIndirect32(R)^.lbStyle;
        end;
      end;
    EMR_CREATEMONOBRUSH,
    EMR_CREATEDIBPATTERNBRUSHPT:
      begin
        // a pattern is not drawn: selected, it fills nothing, rather than
        // leave the brush before it filling the shape
        n := PEmrCreateBrushIndirect32(R)^.ihBrush - 1; // the same offset
        if n < cardinal(length(E.fObj)) then
        begin
          E.fObj[n].kind := OBJ_BRUSH;
          E.fObj[n].BrushColor := 0;
          E.fObj[n].BrushNull := true;
          E.fObj[n].BrushStyle := BS_NULL;
        end;
      end;
    EMR_EXTCREATEFONTINDIRECTW:
      E.CreateFont(PEMRExtCreateFontIndirect(R));
    EMR_DELETEOBJECT:
      if PEMRDeleteObject(R)^.ihObject - 1 < cardinal(length(E.fObj)) then // avoid GPF
        E.fObj[PEMRDeleteObject(R)^.ihObject - 1].kind := 0;
    EMR_SELECTOBJECT:
      E.SelectObjectFromIndex(PEMRSelectObject(R)^.ihObject);
    EMR_MOVETOEX:
      begin
        st^.position := PEMRMoveToEx(R)^.ptl; // temp var to ignore unused moves
        if E.fCanvas.fNewPath then
        begin
          E.fCanvas.MoveToI(st^.position.X, st^.position.Y);
          st^.Moved := true;
        end
        else
          st^.Moved := false;
      end;
    EMR_LINETO:
      begin
        E.NeedPen;
        if not E.fCanvas.fNewPath and
           not st^.Moved then
          E.fCanvas.MoveToI(st^.position.X, st^.position.Y);
        E.fCanvas.LineToI(PEMRLineTo(R)^.ptl.X, PEMRLineTo(R)^.ptl.Y);
        st^.position := PEMRLineTo(R)^.ptl;
        st^.Moved := false;
        if not E.fCanvas.fNewPath then // else painted by the painting record
          if not st^.pen.null then
            E.fCanvas.Stroke
          else
            E.fCanvas.NewPath; // GDI draws nothing: no open path on the page
      end;
    EMR_RECTANGLE,
    EMR_ELLIPSE:
      begin
        E.NeedBrushAndPen;
        box := E.fCanvas.BoxInclI(TRect(PEMRRectangle(R)^.rclBox));
        case R^.iType of
          EMR_RECTANGLE:
            E.fCanvas.Rectangle(box.Left, box.Top, box.Width, box.Height);
          EMR_ELLIPSE:
            E.fCanvas.Ellipse(box.Left, box.Top, box.Width, box.Height);
        end;
        E.FlushPenBrush;
      end;
    EMR_ROUNDRECT:
      begin
        E.NeedBrushAndPen;
        rr := PEMRRoundRect(R);
        E.fCanvas.RoundRectI(rr^.rclBox.left, rr^.rclBox.top, rr^.rclBox.right,
          rr^.rclBox.bottom, rr^.szlCorner.cx, rr^.szlCorner.cy);
        E.FlushPenBrush;
      end;
    EMR_ARC:
      begin
        NormalizeRect(PRect(@PEMRARC(R)^.rclBox)^);
        E.NeedPen;
        cp := CenterPoint(TRect(PEMRARC(R)^.rclBox));
        E.fCanvas.ArcI(cp.X, cp.Y, PEMRARC(R)^.rclBox.Right - PEMRARC(R)^.rclBox.Left,
          PEMRARC(R)^.rclBox.Bottom - PEMRARC(R)^.rclBox.Top,
          PEMRARC(R)^.ptlStart.x, PEMRARC(R)^.ptlStart.y,
          PEMRARC(R)^.ptlEnd.x, PEMRARC(R)^.ptlEnd.y,
          E.fDC[E.fDCIndex].ArcDirection = AD_CLOCKWISE, acArc, st^.position);
        if not E.fCanvas.fNewPath then
          if not st^.pen.null then
            E.fCanvas.Stroke
          else
            E.fCanvas.NewPath;
      end;
    EMR_ARCTO:
      begin
        NormalizeRect(PRect(@PEMRARCTO(R)^.rclBox)^);
        E.NeedPen;
        if not E.fCanvas.fNewPath and
           not st^.Moved then
          E.fCanvas.MoveToI(st^.position.X, st^.position.Y);
        cp := CenterPoint(TRect(PEMRARC(R)^.rclBox));
        // E.Canvas.LineTo(ptlStart.x, ptlStart.y);
        E.fCanvas.ArcI(cp.X, cp.Y, PEMRARC(R)^.rclBox.Right - PEMRARC(R)^.rclBox.Left,
          PEMRARC(R)^.rclBox.Bottom - PEMRARC(R)^.rclBox.Top,
          PEMRARC(R)^.ptlStart.x, PEMRARC(R)^.ptlStart.y,
          PEMRARC(R)^.ptlEnd.x, PEMRARC(R)^.ptlEnd.y,
          E.fDC[E.fDCIndex].ArcDirection = AD_CLOCKWISE, acArcTo, st^.position);
        st^.Moved := false;
        if not E.fCanvas.fNewPath then
          if not st^.pen.null then
            E.fCanvas.Stroke
          else
            E.fCanvas.NewPath;
      end;
    EMR_PIE:
      begin
        NormalizeRect(PRect(@PEMRPie(R)^.rclBox)^);
        E.NeedBrushAndPen;
        cp := CenterPoint(TRect(PEMRPie(R)^.rclBox));
        E.fCanvas.ArcI(cp.X, cp.Y, PEMRPie(R)^.rclBox.Right - PEMRPie(R)^.rclBox.Left,
          PEMRPie(R)^.rclBox.Bottom - PEMRPie(R)^.rclBox.Top,
          PEMRPie(R)^.ptlStart.x, PEMRPie(R)^.ptlStart.y,
          PEMRPie(R)^.ptlEnd.x, PEMRPie(R)^.ptlEnd.y,
          E.fDC[E.fDCIndex].ArcDirection = AD_CLOCKWISE, acPie, st^.position);
        if not E.fPathRecording then // else painted by the painting record
          if st^.brush.null then
            if st^.pen.null then
              E.fCanvas.NewPath
            else
              E.fCanvas.Stroke
          else if st^.pen.null then
            E.fCanvas.Fill
          else
            E.fCanvas.FillStroke;
      end;
    EMR_CHORD:
      begin
        NormalizeRect(PRect(@PEMRChord(R)^.rclBox)^);
        E.NeedBrushAndPen;
        cp := CenterPoint(TRect(PEMRChord(R)^.rclBox));
        E.fCanvas.ArcI(cp.X, cp.Y, PEMRChord(R)^.rclBox.Right - PEMRChord(R)^.rclBox.Left,
          PEMRChord(R)^.rclBox.Bottom - PEMRChord(R)^.rclBox.Top,
          PEMRChord(R)^.ptlStart.x, PEMRChord(R)^.ptlStart.y,
          PEMRChord(R)^.ptlEnd.x, PEMRChord(R)^.ptlEnd.y,
          E.fDC[E.fDCIndex].ArcDirection = AD_CLOCKWISE, acChoord, st^.position);
        if not E.fPathRecording then // else painted by the painting record
          if st^.brush.null then
            if st^.pen.null then
              E.fCanvas.NewPath
            else
              E.fCanvas.Stroke
          else if st^.pen.null then
            E.fCanvas.Fill
          else
            E.fCanvas.FillStroke;
      end;
    EMR_FILLRGN:
      if EmfRecordRgn(R, @PEMRFillRgn(R)^.RgnData,
           PEMRFillRgn(R)^.cbRgnData) <> nil then
      begin
        // the record's own brush: the selected one stays for the shapes after it
        brushnull := st^.brush.null;
        brushcolor := st^.brush.color;
        brushstyle := st^.brush.style;
        E.SelectObjectFromIndex(PEMRFillRgn(R)^.ihBrush);
        E.NeedBrushAndPen;
        E.FillRectangle(
          TRect(PRgnDataHeader(@PEMRFillRgn(R)^.RgnData[0])^.rcBound));
        st^.brush.null := brushnull;
        st^.brush.color := brushcolor;
        st^.brush.style := brushstyle;
      end;
    EMR_POLYGON,
    EMR_POLYLINE,
    EMR_POLYGON16,
    EMR_POLYLINE16:
      if E.fPathRecording or // a path keeps it for a brush selected later
         not st^.brush.null or
         not st^.pen.null then
      begin
        if R^.iType in [EMR_POLYGON, EMR_POLYGON16] then
          E.NeedBrushAndPen
        else
          E.NeedPen;
        if R^.iType in [EMR_POLYGON, EMR_POLYLINE] then
        begin
          E.fCanvas.MoveToI(PEMRPolyLine(R)^.aptl[0].x, PEMRPolyLine(R)^.aptl[0].Y);
          for i := 1 to PEMRPolyLine(R)^.cptl - 1 do
            E.fCanvas.LineToI(PEMRPolyLine(R)^.aptl[i].x, PEMRPolyLine(R)^.aptl[i].Y);
          if E.fPathRecording then // see PolyPoly
            if PEMRPolyLine(R)^.cptl > 0 then
              st^.position := PEMRPolyLine(R)^.aptl[PEMRPolyLine(R)^.cptl - 1]
            else
              st^.position := PEMRPolyLine(R)^.aptl[0];
        end
        else
        begin
          E.fCanvas.MoveToI(PEMRPolyLine16(R)^.apts[0].x, PEMRPolyLine16(R)^.apts[0].Y);
          if PEMRPolyLine16(R)^.cpts > 0 then
          begin
            for i := 1 to PEMRPolyLine16(R)^.cpts - 1 do
              E.fCanvas.LineToI(
                PEMRPolyLine16(R)^.apts[i].x, PEMRPolyLine16(R)^.apts[i].Y);
            if E.fPathRecording then
            begin
              st^.position.X := PEMRPolyLine16(R)^.apts[PEMRPolyLine16(R)^.cpts - 1].x;
              st^.position.Y := PEMRPolyLine16(R)^.apts[PEMRPolyLine16(R)^.cpts - 1].Y;
            end;
          end
          else if E.fPathRecording then
          begin
            st^.position.X := PEMRPolyLine16(R)^.apts[0].x;
            st^.position.Y := PEMRPolyLine16(R)^.apts[0].Y;
          end;
        end;
        st^.Moved := false;
        if R^.iType in [EMR_POLYGON, EMR_POLYGON16] then
        begin
          E.fCanvas.Closepath;
          E.FlushPenBrush;
        end
        else if not E.fPathRecording then // else painted by the painting record
          if not st^.pen.null then
            E.fCanvas.Stroke
          else // for lines
            E.fCanvas.NewPath;
      end;
    EMR_POLYPOLYGON,
    EMR_POLYPOLYGON16,
    EMR_POLYPOLYLINE,
    EMR_POLYPOLYLINE16:
      E.PolyPoly(PEMRPolyPolygon(R), R^.iType);
    EMR_POLYBEZIER:
      begin
        if not st^.pen.null then
          E.NeedPen;
        E.fCanvas.MoveToI(
          PEMRPolyBezier(R)^.aptl[0].x, PEMRPolyBezier(R)^.aptl[0].Y);
        for i := 0 to (PEMRPolyBezier(R)^.cptl div 3) - 1 do
          E.fCanvas.CurveToCI(
            PEMRPolyBezier(R)^.aptl[i * 3 + 1].X,
            PEMRPolyBezier(R)^.aptl[i * 3 + 1].Y,
            PEMRPolyBezier(R)^.aptl[i * 3 + 2].X,
            PEMRPolyBezier(R)^.aptl[i * 3 + 2].Y,
            PEMRPolyBezier(R)^.aptl[i * 3 + 3].X,
            PEMRPolyBezier(R)^.aptl[i * 3 + 3].Y);
        if E.fPathRecording then
          if PEMRPolyBezier(R)^.cptl > 0 then
            st^.position := PEMRPolyBezier(R)^.aptl[PEMRPolyBezier(R)^.cptl - 1]
          else
            st^.position := PEMRPolyBezier(R)^.aptl[0];
        st^.Moved := false;
        if not E.fCanvas.fNewPath then
          if not st^.pen.null then
            E.fCanvas.Stroke
          else
            E.fCanvas.NewPath;
      end;
    EMR_POLYBEZIER16:
      begin
        if not st^.pen.null then
          E.NeedPen;
        E.fCanvas.MoveToI(
          PEMRPolyBezier16(R)^.apts[0].x, PEMRPolyBezier16(R)^.apts[0].Y);
        if PEMRPolyBezier16(R)^.cpts > 0 then
        begin
          for i := 0 to (PEMRPolyBezier16(R)^.cpts div 3) - 1 do
            E.fCanvas.CurveToCI(
              PEMRPolyBezier16(R)^.apts[i * 3 + 1].X,
              PEMRPolyBezier16(R)^.apts[i * 3 + 1].Y,
              PEMRPolyBezier16(R)^.apts[i * 3 + 2].X,
              PEMRPolyBezier16(R)^.apts[i * 3 + 2].Y,
              PEMRPolyBezier16(R)^.apts[i * 3 + 3].X,
              PEMRPolyBezier16(R)^.apts[i * 3 + 3].Y);
          if E.fPathRecording then
          begin
            st^.position.X := PEMRPolyBezier16(R)^.apts[PEMRPolyBezier16(R)^.cpts - 1].x;
            st^.position.Y := PEMRPolyBezier16(R)^.apts[PEMRPolyBezier16(R)^.cpts - 1].Y;
          end;
        end
        else if E.fPathRecording then
        begin
          st^.position.X := PEMRPolyBezier16(R)^.apts[0].x;
          st^.position.Y := PEMRPolyBezier16(R)^.apts[0].Y;
        end;
        st^.Moved := false;
        if not E.fCanvas.fNewPath then
          if not st^.pen.null then
            E.fCanvas.Stroke
          else
            E.fCanvas.NewPath;
      end;
    EMR_POLYBEZIERTO:
      begin
        if not st^.pen.null then
          E.NeedPen;
        if not E.fCanvas.fNewPath then
          if not st^.Moved then
            E.fCanvas.MoveToI(st^.position.X, st^.position.Y);
        if PEMRPolyBezierTo(R)^.cptl > 0 then
        begin
          for i := 0 to (PEMRPolyBezierTo(R)^.cptl div 3) - 1 do
            E.fCanvas.CurveToCI(
              PEMRPolyBezierTo(R)^.aptl[i * 3].X,
              PEMRPolyBezierTo(R)^.aptl[i * 3].Y,
              PEMRPolyBezierTo(R)^.aptl[i * 3 + 1].X,
              PEMRPolyBezierTo(R)^.aptl[i * 3 + 1].Y,
              PEMRPolyBezierTo(R)^.aptl[i * 3 + 2].X,
              PEMRPolyBezierTo(R)^.aptl[i * 3 + 2].Y);
          st^.position := PEMRPolyBezierTo(R)^.aptl[PEMRPolyBezierTo(R)^.cptl - 1];
        end;
        st^.Moved := false;
        if not E.fCanvas.fNewPath then
          if not st^.pen.null then
            E.fCanvas.Stroke
          else
            E.fCanvas.NewPath;
      end;
    EMR_POLYBEZIERTO16:
      begin
        if not st^.pen.null then
          E.NeedPen;
        if not E.fCanvas.fNewPath then
          if not st^.Moved then
            E.fCanvas.MoveToI(st^.position.X, st^.position.Y);
        if PEMRPolyBezierTo16(R)^.cpts > 0 then
        begin
          for i := 0 to (PEMRPolyBezierTo16(R)^.cpts div 3) - 1 do
            E.fCanvas.CurveToCI(
              PEMRPolyBezierTo16(R)^.apts[i * 3].X,
              PEMRPolyBezierTo16(R)^.apts[i * 3].Y,
              PEMRPolyBezierTo16(R)^.apts[i * 3 + 1].X,
              PEMRPolyBezierTo16(R)^.apts[i * 3 + 1].Y,
              PEMRPolyBezierTo16(R)^.apts[i * 3 + 2].X,
              PEMRPolyBezierTo16(R)^.apts[i * 3 + 2].Y);
          st^.position.X := PEMRPolyBezierTo16(R)^.apts[PEMRPolyBezierTo16(R)^.cpts - 1].x;
          st^.position.Y := PEMRPolyBezierTo16(R)^.apts[PEMRPolyBezierTo16(R)^.cpts - 1].Y;
        end;
        st^.Moved := false;
        if not E.fCanvas.fNewPath then
          if not st^.pen.null then
            E.fCanvas.Stroke
          else
            E.fCanvas.NewPath;
      end;
    EMR_POLYLINETO,
    EMR_POLYLINETO16:
      begin
        if not st^.pen.null then
          E.NeedPen;
        if not E.fCanvas.fNewPath then
          if not st^.Moved then
            E.fCanvas.MoveToI(st^.position.X, st^.position.Y);
        if R^.iType = EMR_POLYLINETO then
        begin
          if PEMRPolyLineTo(R)^.cptl > 0 then
          begin
            for i := 0 to PEMRPolyLineTo(R)^.cptl - 1 do
              E.fCanvas.LineToI(PEMRPolyLineTo(R)^.aptl[i].X, PEMRPolyLineTo(R)^.aptl[i].Y);
            st^.position := PEMRPolyLineTo(R)^.aptl[PEMRPolyLineTo(R)^.cptl - 1];
          end;
        end
        else
        // EMR_POLYLINETO16
        if PEMRPolyLineTo16(R)^.cpts > 0 then
        begin
          for i := 0 to PEMRPolyLineTo16(R)^.cpts - 1 do
            E.fCanvas.LineToI(PEMRPolyLineTo16(R)^.apts[i].X, PEMRPolyLineTo16(R)^.apts[i].Y);
          st^.position.X := PEMRPolyLineTo16(R)^.apts[PEMRPolyLineTo16(R)^.cpts - 1].x;
          st^.position.Y := PEMRPolyLineTo16(R)^.apts[PEMRPolyLineTo16(R)^.cpts - 1].Y;
        end;
        st^.Moved := false;
        if not E.fCanvas.fNewPath then
          if not st^.pen.null then
            E.fCanvas.Stroke
          else
            E.fCanvas.NewPath;
      end;
    EMR_POLYDRAW:
      if PEMRPolyDraw(R)^.cptl > 0 then
      begin
        if not st^.pen.null then
          E.NeedPen;
        // a record from the current position: outside a path its m is due,
        // as for PolylineTo; a leading PT_MOVETO starts a new subpath anyway
        if not E.fCanvas.fNewPath and
           not st^.Moved then
          E.fCanvas.MoveToI(st^.position.X, st^.position.Y);
        polytypes := @PEMRPolyDraw(R)^.aptl[PEMRPolyDraw(R)^.cptl];
        i := 0;
        while i < integer(PEMRPolyDraw(R)^.cptl) do
        begin
          case polytypes^[i] and not PT_CLOSEFIGURE of
            PT_LINETO:
              E.fCanvas.LineToI(PEMRPolyDraw(R)^.aptl[i].X, PEMRPolyDraw(R)^.aptl[i].Y);
            PT_BEZIERTO:
              begin
                if i + 2 >= integer(PEMRPolyDraw(R)^.cptl) then
                  break; // a truncated triple
                E.fCanvas.CurveToCI(
                  PEMRPolyDraw(R)^.aptl[i].X,
                  PEMRPolyDraw(R)^.aptl[i].Y,
                  PEMRPolyDraw(R)^.aptl[i + 1].X,
                  PEMRPolyDraw(R)^.aptl[i + 1].Y,
                  PEMRPolyDraw(R)^.aptl[i + 2].X,
                  PEMRPolyDraw(R)^.aptl[i + 2].Y);
                inc(i, 2); // eventual inc(i) below
              end;
            PT_MOVETO:
              E.fCanvas.MoveToI(PEMRPolyDraw(R)^.aptl[i].X, PEMRPolyDraw(R)^.aptl[i].Y);
          else
            break; // invalid type
          end;
          // h closes to the start of the subpath, with a line join there
          if (polytypes^[i] and PT_CLOSEFIGURE <> 0) and
             (polytypes^[i] and not PT_CLOSEFIGURE <> PT_MOVETO) then
            E.fCanvas.ClosePath;
          inc(i);
        end;
        st^.position := PEMRPolyDraw(R)^.aptl[PEMRPolyDraw(R)^.cptl - 1];
        st^.Moved := false;
        if not E.fCanvas.fNewPath then
          if not st^.pen.null then
            E.fCanvas.Stroke
          else
            E.fCanvas.NewPath;
      end;
    EMR_POLYDRAW16:
      if PEMRPolyDraw16(R)^.cpts > 0 then
      begin
        if not st^.pen.null then
          E.NeedPen;
        if not E.fCanvas.fNewPath and
           not st^.Moved then
          E.fCanvas.MoveToI(st^.position.X, st^.position.Y);
        polytypes := @PEMRPolyDraw16(R)^.apts[PEMRPolyDraw16(R)^.cpts];
        i := 0;
        while i < integer(PEMRPolyDraw16(R)^.cpts) do
        begin
          case polytypes^[i] and not PT_CLOSEFIGURE of
            PT_LINETO:
              E.fCanvas.LineToI(PEMRPolyDraw16(R)^.apts[i].X, PEMRPolyDraw16(R)^.apts[i].Y);
            PT_BEZIERTO:
              begin
                if i + 2 >= integer(PEMRPolyDraw16(R)^.cpts) then
                  break; // a truncated triple
                E.fCanvas.CurveToCI(
                  PEMRPolyDraw16(R)^.apts[i].X,
                  PEMRPolyDraw16(R)^.apts[i].Y,
                  PEMRPolyDraw16(R)^.apts[i + 1].X,
                  PEMRPolyDraw16(R)^.apts[i + 1].Y,
                  PEMRPolyDraw16(R)^.apts[i + 2].X,
                  PEMRPolyDraw16(R)^.apts[i + 2].Y);
                inc(i, 2); // eventual inc(i) below
              end;
            PT_MOVETO:
              E.fCanvas.MoveToI(PEMRPolyDraw16(R)^.apts[i].X, PEMRPolyDraw16(R)^.apts[i].Y);
          else
            break; // invalid type
          end;
          // h closes to the start of the subpath, with a line join there
          if (polytypes^[i] and PT_CLOSEFIGURE <> 0) and
             (polytypes^[i] and not PT_CLOSEFIGURE <> PT_MOVETO) then
            E.fCanvas.ClosePath;
          inc(i);
        end;
        st^.position.X := PEMRPolyDraw16(R)^.apts[PEMRPolyDraw16(R)^.cpts - 1].X;
        st^.position.Y := PEMRPolyDraw16(R)^.apts[PEMRPolyDraw16(R)^.cpts - 1].Y;
        st^.Moved := false;
        if not E.fCanvas.fNewPath then
          if not st^.pen.null then
            E.fCanvas.Stroke
          else
            E.fCanvas.NewPath;
      end;
    EMR_BITBLT:
      begin
        bb := PEMRBitBlt(R); // only handle RGB bitmaps (no palette)
        bmi := EmfRecordDib(R, bb^.offBmiSrc, bb^.cbBmiSrc, bb^.offBitsSrc,
          bb^.cbBitsSrc);
        if bmi <> nil then
          E.DrawBitmap(bb^.xSrc, bb^.ySrc, bb^.cxDest, bb^.cyDest, bb^.xDest,
            bb^.yDest, bb^.cxDest, bb^.cyDest, bb^.iUsageSrc,
            bmi, pointer(PtrUInt(R) + bb^.offBitsSrc),
            @bb^.rclBounds, @bb^.xformSrc, bb^.dwRop)
        else
          case bb^.dwRop of // we only handle PATCOPY = fillrect
            PATCOPY:
              E.FillRectangle(Rect(bb^.xDest, bb^.yDest,
                bb^.xDest + bb^.cxDest, bb^.yDest + bb^.cyDest));
          end;
      end;
    EMR_STRETCHBLT:
      begin
        sb := PEMRStretchBlt(R); // only handle RGB bitmaps (no palette)
        bmi := EmfRecordDib(R, sb^.offBmiSrc, sb^.cbBmiSrc, sb^.offBitsSrc,
          sb^.cbBitsSrc);
        if bmi <> nil then
          E.DrawBitmap(sb^.xSrc, sb^.ySrc, sb^.cxSrc, sb^.cySrc, sb^.xDest,
            sb^.yDest, sb^.cxDest, sb^.cyDest, sb^.iUsageSrc,
            bmi, pointer(PtrUInt(R) + sb^.offBitsSrc),
            @sb^.rclBounds, @sb^.xformSrc, sb^.dwRop)
        else
          case sb^.dwRop of // we only handle PATCOPY = fillrect
            PATCOPY:
              E.FillRectangle(Rect(sb^.xDest, sb^.yDest,
                sb^.xDest + sb^.cxDest, sb^.yDest + sb^.cyDest));
          end;
      end;
    EMR_MASKBLT:
      begin
        mb := PEMRMaskBlt(R);
        bmi := EmfRecordDib(R, mb^.offBmiSrc, mb^.cbBmiSrc, mb^.offBitsSrc,
          mb^.cbBitsSrc);
        // a mirrored one is not drawn: a TBitmap takes no negative size
        if (bmi <> nil) and
           (mb^.cxDest > 0) and
           (mb^.cyDest > 0) then
          if mb^.offBmiMask = 0 then // as EMR_BITBLT
            E.DrawBitmap(mb^.xSrc, mb^.ySrc, mb^.cxDest, mb^.cyDest, mb^.xDest,
              mb^.yDest, mb^.cxDest, mb^.cyDest, mb^.iUsageSrc,
              bmi, pointer(PtrUInt(R) + mb^.offBitsSrc),
              @mb^.rclBounds, @mb^.xformSrc, mb^.dwRop)
          else if EmfRecordDib(R, mb^.offBmiMask, mb^.cbBmiMask,
                    mb^.offBitsMask, mb^.cbBitsMask) <> nil then
            E.DrawBitmap(mb^.xSrc, mb^.ySrc, mb^.cxDest, mb^.cyDest, mb^.xDest,
              mb^.yDest, mb^.cxDest, mb^.cyDest, mb^.iUsageSrc,
              bmi, pointer(PtrUInt(R) + mb^.offBitsSrc),
              @mb^.rclBounds, @mb^.xformSrc, SRCCOPY, $FFFFFFFF,
              {DeviceSize=}false, mb);
      end;
    EMR_STRETCHDIBITS:
      begin
        sdib := PEMRStretchDIBits(R); // only handle RGB bitmaps (no palette)
        bmi := EmfRecordDib(R, sdib^.offBmiSrc, sdib^.cbBmiSrc,
          sdib^.offBitsSrc, sdib^.cbBitsSrc);
        if bmi <> nil then
        begin
          if st^.WorldTransform.eM22 < 0 then
          begin
            // flipped in a copy: the record belongs to the metafile
            SetLength(bmicopy, sdib^.cbBmiSrc);
            MoveFast(bmi^, pointer(bmicopy)^, sdib^.cbBmiSrc);
            bmi := pointer(bmicopy);
            bmi^.bmiHeader.biHeight := -bmi^.bmiHeader.biHeight;
          end;
          E.DrawBitmap(sdib^.xSrc, sdib^.ySrc, sdib^.cxSrc, sdib^.cySrc,
            sdib^.xDest, sdib^.yDest, sdib^.cxDest, sdib^.cyDest,
            sdib^.iUsageSrc, bmi, pointer(PtrUInt(R) + sdib^.offBitsSrc),
            @sdib^.rclBounds, nil, sdib^.dwRop);
        end
        else
          case sdib^.dwRop of // as EMR_BITBLT: PATCOPY = fillrect
            PATCOPY:
              E.FillRectangle(Rect(sdib^.xDest, sdib^.yDest,
                sdib^.xDest + sdib^.cxDest, sdib^.yDest + sdib^.cyDest));
          end;
      end;
    EMR_SETDIBITSTODEVICE:
      begin
        // the whole bitmap from its first scan line, as one call writes it:
        // a band of scan lines (iStartScan, cScans) is not drawn
        sdev := PEmrSetDIBitsToDevice32(R);
        bmi := EmfRecordDib(R, sdev^.offBmiSrc, sdev^.cbBmiSrc,
          sdev^.offBitsSrc, sdev^.cbBitsSrc);
        if (bmi <> nil) and
           (sdev^.iStartScan = 0) and
           (sdev^.cScans = cardinal(abs(bmi^.bmiHeader.biHeight))) then
          // the destination point is mapped, the size stays device pixels
          // and the image upright under any transform
          E.DrawBitmap(sdev^.xSrc, sdev^.ySrc, sdev^.cxSrc, sdev^.cySrc,
            sdev^.xDest, sdev^.yDest, sdev^.cxSrc, sdev^.cySrc,
            sdev^.iUsageSrc, bmi, pointer(PtrUInt(R) + sdev^.offBitsSrc),
            @sdev^.rclBounds, nil, SRCCOPY, $FFFFFFFF, {DeviceSize=}true);
      end;
    EMR_TRANSPARENTBLT:
      begin
        tb := PEMRTransparentBLT(R); // only handle RGB bitmaps (no palette)
        bmi := EmfRecordDib(R, tb^.offBmiSrc, tb^.cbBmiSrc, tb^.offBitsSrc,
          tb^.cbBitsSrc);
        if bmi <> nil then
          E.DrawBitmap(tb^.xSrc, tb^.ySrc, tb^.cxSrc, tb^.cySrc, tb^.xDest,
            tb^.yDest, tb^.cxDest, tb^.cyDest, tb^.iUsageSrc,
            bmi, pointer(PtrUInt(R) + tb^.offBitsSrc),
            @tb^.rclBounds, @tb^.xformSrc, SRCCOPY,
            tb^.dwRop); // dwRop stores the transparent color
      end;
    EMR_ALPHABLEND:
      begin
        ab := PEMRAlphaBlend(R); // only handle RGB bitmaps (no palette nor transparency)
        bmi := EmfRecordDib(R, ab^.offBmiSrc, ab^.cbBmiSrc, ab^.offBitsSrc,
          ab^.cbBitsSrc);
        if bmi <> nil then
          // drawn opaque: dwRop is a BLENDFUNCTION, no transparent colour
          E.DrawBitmap(ab^.xSrc, ab^.ySrc, ab^.cxSrc, ab^.cySrc, ab^.xDest,
            ab^.yDest, ab^.cxDest, ab^.cyDest, ab^.iUsageSrc,
            bmi, pointer(PtrUInt(R) + ab^.offBitsSrc),
            @ab^.rclBounds, @ab^.xformSrc, SRCCOPY)
        else
          case ab^.dwRop of // we only handle PATCOPY = fillrect
            PATCOPY:
              E.FillRectangle(Rect(ab^.xDest, ab^.yDest,
                ab^.xDest + ab^.cxDest, ab^.yDest + ab^.cyDest));
          end;
      end;
    EMR_GDICOMMENT:
      if PEMRGDIComment(R)^.cbData >= 1 then
        E.HandleComment(TPdfGdiComment(PEMRGDIComment(R)^.Data[0]),
          PAnsiChar(@PEMRGDIComment(R)^.Data) + 1, PEMRGDIComment(R)^.cbData - 1);
    EMR_MODIFYWORLDTRANSFORM:
      E.ScaleMatrix(@PEMRModifyWorldTransform(R)^.xform, PEMRModifyWorldTransform(R)^.iMode);
    EMR_EXTCREATEPEN: // approx. - fast solution
      begin
        n := PEmrExtCreatePen32(R)^.ihPen - 1;
        if n < cardinal(length(E.fObj)) then
        begin
          E.fObj[n].kind := OBJ_PEN;
          E.fObj[n].PenColor := PEmrExtCreatePen32(R)^.elpColor;
          E.fObj[n].PenWidth := PEmrExtCreatePen32(R)^.elpWidth;
          E.fObj[n].PenStyle := PEmrExtCreatePen32(R)^.elpPenStyle and
            (PS_STYLE_MASK or PS_ENDCAP_MASK or PS_JOIN_MASK);
        end;
      end;
    EMR_SETMITERLIMIT:
      if PEMRSetMiterLimit(R)^.eMiterLimit > 0.1 then
        E.fCanvas.SetMiterLimit(PEMRSetMiterLimit(R)^.eMiterLimit);
    EMR_SETMETARGN:
      E.SetMetaRgn;
    EMR_EXTSELECTCLIPRGN:
      E.ExtSelectClipRgn(PEMRExtSelectClipRgn(R));
    EMR_INTERSECTCLIPRECT:
      E.IntersectClip(TRect(PEMRIntersectClipRect(R)^.rclClip));
    EMR_EXCLUDECLIPRECT: // the layout of EMR_INTERSECTCLIPRECT
      E.ExcludeClip(TRect(PEMRIntersectClipRect(R)^.rclClip));
    EMR_OFFSETCLIPRGN: // emr, ptlOffset
      E.OffsetClip(PPoint(PAnsiChar(R) + SizeOf(TEMR))^);
    EMR_SETMAPMODE:
      E.SetExtents(false, st^.ViewSize, PEMRSetMapMode(R)^.iMode);
    EMR_BEGINPATH:
      begin
        E.fCanvas.EndPathArtifact; // no 'n': no path object is open (PathPaint)
        E.PathBegin;
        E.PathIn; // its first point
        if not st^.Moved then
        begin
          E.fCanvas.MoveToI(st^.position.X, st^.position.Y);
          st^.Moved := true;
        end;
      end;
    EMR_ENDPATH:
      E.PathClose;
    EMR_ABORTPATH,
    EMR_SELECTCLIPPATH: // the clip of a path is not applied
      E.PathDone;
    EMR_CLOSEFIGURE:
      E.fCanvas.ClosePath;
    EMR_FILLPATH:
      begin
        E.PathPaint;
        if not st^.brush.Null then
          E.FillColor := st^.brush.color;
        E.PathReplay;
        if not st^.brush.Null then
          if st^.PolyFillMode = ALTERNATE then
            E.fCanvas.EoFill
          else
            E.fCanvas.Fill
        else
          E.fCanvas.NewPath; // 'n' only for a path left unpainted
        E.PathTextPaint(not st^.brush.Null, false);
        E.PathDone;
      end;
    EMR_STROKEPATH:
      begin
        E.PathPaint;
        if not st^.pen.null then
          E.NeedPen;
        E.PathReplay;
        if not st^.pen.null then
          E.fCanvas.Stroke
        else
          E.fCanvas.NewPath; // 'n' only for a path left unpainted
        E.PathTextPaint(false, not st^.pen.null);
        E.PathDone;
      end;
    EMR_STROKEANDFILLPATH:
      begin
        E.PathPaint;
        if not st^.brush.Null then
        begin
          E.NeedPen;
          E.FillColor := st^.brush.color;
        end
        else if not st^.pen.null then
          E.NeedPen;
        E.PathReplay(true);
        if not st^.brush.Null then
        begin
          if not st^.pen.null then
            if st^.PolyFillMode = ALTERNATE then
              E.fCanvas.EofillStroke
            else
              E.fCanvas.FillStroke
          else if st^.PolyFillMode = ALTERNATE then
            E.fCanvas.EoFill
          else
            E.fCanvas.Fill
        end
        else if not st^.pen.null then
          E.fCanvas.Stroke
        else
          E.fCanvas.NewPath; // 'n' only for a path left unpainted
        E.PathTextPaint(not st^.brush.Null, not st^.pen.null);
        E.PathDone;
      end;
    EMR_SETPOLYFILLMODE:
      st^.PolyFillMode := PEMRSetPolyFillMode(R)^.iMode;
    EMR_GRADIENTFILL:
      E.GradientFill(PEMGradientFill(R));
    EMR_SETSTRETCHBLTMODE:
      st^.StretchBltMode := PEMRSetStretchBltMode(R)^.iMode;
    EMR_SETARCDIRECTION:
      st^.ArcDirection := PEMRSetArcDirection(R)^.iArcDirection;
    EMR_SETPIXELV:
      begin
        // one device pixel in its own colour, whatever pen is selected: the
        // colour cache then says what is in force; the width cache holds no
        // scale, so the width is written here and again by the next NeedPen
        px := Abs(E.fCanvas.fWorldFactorX * E.fCanvas.fDevScaleX);
        E.fCanvas.SetLineWidth(px * E.fCanvas.fFactorX);
        E.StrokeColor := PEMRSetPixelV(R)^.crColor;
        // draw point - the current position stays
        E.fCanvas.PointI(PEMRSetPixelV(R)^.ptlPixel.X, PEMRSetPixelV(R)^.ptlPixel.Y);
        E.fCanvas.Stroke;
        st^.Moved := false;
        E.fPenWidth := -1;
      end;
   // TBD
    EMR_SMALLTEXTOUT,
    EMR_SETROP2,
    EMR_ALPHADIBBLEND,
    EMR_SETBRUSHORGEX,
    EMR_SETICMMODE,
    EMR_SELECTPALETTE,
    EMR_CREATEPALETTE,
    EMR_SETPALETTEENTRIES,
    EMR_RESIZEPALETTE,
    EMR_REALIZEPALETTE,
    EMR_EOF:
      ; //do nothing
  else
    R^.iType := R^.iType; // for debug purpose (breakpoint)
  end;
  E.PathOut;
  case R^.iType of
    EMR_RESTOREDC,
    EMR_SETWINDOWEXTEX,
    EMR_SETWINDOWORGEX,
    EMR_SETVIEWPORTEXTEX,
    EMR_SETVIEWPORTORGEX,
    EMR_SCALEWINDOWEXTEX,
    EMR_SCALEVIEWPORTEXTEX,
    EMR_SETMAPMODE:
      E.ScaleMatrix(nil, MWT_SET); //recalc new transformation
  end;
end;

procedure RenderMetaFile(C: TPdfCanvas; MF: TMetaFile; ScaleX, ScaleY,
  XOff, YOff: single; TextPositioning: TPdfCanvasRenderMetaFileTextPositioning;
  KerningHScaleBottom, KerningHScaleTop: single;
  TextClipping: TPdfCanvasRenderMetaFileTextClipping);
var
  A: TPdfCanvasAccess;
  E: TPdfEnum;
  R: TRect;
begin
  R.Left := 0;
  R.Top := 0;
  R.Right := MF.Width;
  R.Bottom := MF.Height;
  if ScaleY = 0 then
    ScaleY := ScaleX; // if ScaleY is ommited -> assume symmetric coordinates
  A := TPdfCanvasAccess(C);
  E := TPdfEnum.Create(C);
  try
    A.fOffsetXDef := XOff;
    A.fOffsetYDef := YOff;
    A.fDevScaleX := ScaleX * A.fFactor;
    A.fDevScaleY := ScaleY * A.fFactor;
    A.fEmfBounds := R; // keep device rect
    A.fUseMetaFileTextPositioning := TextPositioning;
    A.fUseMetaFileTextClipping := TextClipping;
    A.fKerningHScaleBottom := KerningHScaleBottom;
    A.fKerningHScaleTop := KerningHScaleTop;
    if (TPdfDocumentAccess(A.fDoc).fPrinterPxPerInch.X <= 0) or
       (TPdfDocumentAccess(A.fDoc).fPrinterPxPerInch.Y <= 0) then
      // caching for major speedup; the metric map modes scale by both
      TPdfDocumentAccess(A.fDoc).fPrinterPxPerInch := CurrentPrinterRes;
    A.fPrinterPxPerInch := TPdfDocumentAccess(A.fDoc).fPrinterPxPerInch;
    Int64(E.fDC[0].WinSize) := PInt64(@R.Right)^;
    E.fDC[0].ViewSize := E.fDC[0].WinSize;
    C.GSave;
    try
      {$ifdef FPC}
      EnumEnhMetaFile(TPdfDocumentAccess(A.fDoc).EmfDC, MF.Handle, @EnumEMFFunc, E, windows.RECT(R));
      {$else}
      EnumEnhMetaFile(TPdfDocumentAccess(A.fDoc).EmfDC, MF.Handle, @EnumEMFFunc, E, TRect(R));
      {$endif FPC}
    finally
      E.PathDone; // a path never painted
      E.SelectClip(0, 0); // the q of a clip still selected
      C.GRestore;
    end;
  finally
    E.Free;
  end;
end;



{ TPdfEnum }

constructor TPdfEnum.Create(ACanvas: TPdfCanvas);
begin
  fCanvas := TPdfCanvasAccess(ACanvas);
  SetLength(fDC, 32);
  // set invalid colors or style -> force paint
  fFillColor := -1;
  fStrokeColor := -1;
  fPenStyle := -1;
  fPenWidth := -1;
  fDC[0].brush.null := true;
  // white as the page, so nothing is filled before a SetBkColor
  fDC[0].Font.BkColor := clWhite;
  fInitTransformMatrix := DefaultIdentityMatrix;
  fDC[0].WorldTransform := fInitTransformMatrix;
  fInitMetaRgn := PdfBox(0, 0, 0, 0);
  fDC[0].ClipRgnNull := true;
  fDC[0].MappingMode := MM_TEXT;
  fDC[0].PolyFillMode := ALTERNATE;
  fDC[0].StretchBltMode := STRETCH_DELETESCANS;
end;

destructor TPdfEnum.Destroy;
begin
  fRopBitmap.Free;
  inherited Destroy;
end;

procedure TPdfEnum.MeasureFont(const Source: TLogFontW;
  var LogFont: TLogFontW; var Spec: TFontSpec);
var
  hf: HFONT;
  tm: TTextMetric;
  old: HGDIOBJ;
  dest: HDC;
begin
  dest := TPdfDocumentAccess(fCanvas.fDoc).EmfDC;
  hf := CreateFontIndirectW(PLogFontW(@Source)^); // a var of FPC
  old := SelectObject(dest, hf);
  GetTextMetrics(dest, tm);
  SelectObject(dest, old);
  DeleteObject(hf);
  MoveFast(Source, LogFont, SizeOf(LogFont));
  LogFont.lfPitchAndFamily := tm.tmPitchAndFamily;
  if LogFont.lfOrientation <> 0 then
    Spec.angle := LogFont.lfOrientation div 10 // -360..+360
  else
    Spec.angle := LogFont.lfEscapement div 10;
  Spec.ascent := tm.tmAscent;
  Spec.descent := tm.tmDescent;
  Spec.cell := tm.tmHeight - tm.tmInternalLeading;
  Spec.height := Abs(Source.lfHeight);
end;

procedure TPdfEnum.CreateFont(aLogFont: PEMRExtCreateFontIndirect);
var
  n: cardinal;
begin
  n := aLogFont^.ihFont - 1;
  if n < cardinal(length(fObj)) then
  begin
    fObj[n].kind := OBJ_FONT;
    MeasureFont(aLogFont^.elfw.elfLogFont, fObj[n].LogFont, fObj[n].FontSpec);
  end;
end;

// true if the ternary raster operation depends on the destination: bit 0 of
// the index of its truth table is D
function RopReadsDestination(Rop: DWord): boolean;
begin
  Rop := Rop shr 16;
  result := ((Rop xor (Rop shr 1)) and $55) <> 0;
end;

function TPdfEnum.MaskBitmap(Bmp: TBitmap; Mask: PEMRMaskBlt): TPdfColorRGB;
const
  ROP_KEEP = $AA; // the index of the operation that leaves the destination
var
  info: record
    head: windows.TBitmapInfoHeader;
    colors: array[0..1] of cardinal;
  end;
  size: windows.TBitmapInfoHeader;
  dc: HDC;
  maskbmp, dest: HBITMAP;
  olddest, oldbrush: HGDIOBJ;
  brush: HBRUSH;
  pix: PCardinalArray;
  pixels: pointer;
  fore, back: byte;
  c: cardinal;
  i, n: PtrInt;
begin
  result := $FFFFFFFF;
  size := windows.PBitmapInfoHeader(PtrUInt(Mask) + Mask^.offBmiMask)^;
  fore := byte(Mask^.dwRop shr 16);
  back := Mask^.dwRop shr 24;
  FillCharFast(info, SizeOf(info), 0);
  info.head.biSize := SizeOf(info.head);
  info.head.biPlanes := 1;
  info.head.biBitCount := 32;
  info.head.biWidth := Bmp.Width;
  info.head.biHeight := -Bmp.Height;
  dc := CreateCompatibleDC(0);
  pixels := nil;
  dest := windows.CreateDIBSection(dc, windows.PBitmapInfo(@info)^,
    DIB_RGB_COLORS, pixels, 0, 0);
  maskbmp := CreateBitmap(size.biWidth, abs(size.biHeight), 1, 1, nil);
  try
    if (dest = 0) or
       (maskbmp = 0) then
      exit;
    // the record has no colours for the mask: 1 is white, the foreground
    info.head := size;
    info.colors[0] := 0;
    info.colors[1] := $00ffffff;
    windows.SetDIBits(dc, maskbmp, 0, abs(size.biHeight),
      pointer(PtrUInt(Mask) + Mask^.offBitsMask),
      windows.PBitmapInfo(@info)^, DIB_RGB_COLORS);
    olddest := SelectObject(dc, dest);
    windows.PatBlt(dc, 0, 0, Bmp.Width, Bmp.Height, WHITENESS);
    windows.MaskBlt(dc, 0, 0, Bmp.Width, Bmp.Height, Bmp.Canvas.Handle, 0, 0,
      maskbmp, Mask^.xMask, Mask^.yMask, Mask^.dwRop);
    if (fore = ROP_KEEP) or
       (back = ROP_KEEP) then
    begin
      // PDF masks by colour: one the image does not have, near white
      GdiFlush;
      pix := pixels;
      n := PtrInt(Bmp.Width) * Bmp.Height;
      c := $00fefefe;
      i := 0;
      while i < n do
        if pix^[i] and $00ffffff = c then
        begin
          dec(c);
          i := 0;
        end
        else
          inc(i);
      result := ((c and $ff) shl 16) or (c and $ff00) or (c shr 16);
      if fore = ROP_KEEP then
        fore := PATCOPY shr 16
      else
        fore := ROP_KEEP;
      if back = ROP_KEEP then
        back := PATCOPY shr 16
      else
        back := ROP_KEEP;
      brush := CreateSolidBrush(result);
      oldbrush := SelectObject(dc, brush);
      windows.MaskBlt(dc, 0, 0, Bmp.Width, Bmp.Height, Bmp.Canvas.Handle, 0, 0,
        maskbmp, Mask^.xMask, Mask^.yMask,
        (cardinal(back) shl 24) or (cardinal(fore) shl 16));
      SelectObject(dc, oldbrush);
      DeleteObject(brush);
    end;
    windows.BitBlt(Bmp.Canvas.Handle, 0, 0, Bmp.Width, Bmp.Height, dc, 0, 0,
      SRCCOPY);
    SelectObject(dc, olddest);
  finally
    DeleteObject(maskbmp);
    DeleteObject(dest);
    DeleteDC(dc);
  end;
end;

procedure TPdfEnum.DrawBitmap(xs, ys, ws, hs, xd, yd, wd, hd, usage: integer;
  Bmi: PBitmapInfo; bits: pointer; clipRect: PRect; xSrcTransform: PXForm;
  dwRop: DWord; transparent: TPdfColorRGB; DeviceSize: boolean;
  Mask: PEMRMaskBlt);
var
  bmp: TBitmap;
  R: TRect;
  box, clp: TPdfBox;
  fx, fy, ox, oy: single;
  xdib, ydib, wdib, hdib: integer;
  readsdest: boolean;
begin
  if DeviceSize then
  begin
    // only the origin is mapped: wd and hd are device pixels, right and down
    box.Left := fCanvas.I2X(xd);
    box.Width := wd * fCanvas.fDevScaleX;
    box.Height := hd * fCanvas.fDevScaleY;
    box.Top := fCanvas.I2Y(yd) - box.Height;
  end
  else
  begin
    R := TRect(Rect(xd, yd, wd + xd, hd + yd));
    NormalizeRect(R);
    inc(R.Bottom);
    inc(R.Right);
    box := fCanvas.BoxI(R, true);
  end;
  clp := GetClipRect;
  readsdest := RopReadsDestination(dwRop);
  bmp := nil;
  try
    InitTransformation(xSrcTransform, fx, fy, ox, oy);
    xdib := trunc(xs * fx + ox);
    ydib := trunc(ys * fy + oy);
    wdib := trunc(ws * fx);
    hdib := trunc(hs * fy);
    if (xSrcTransform <> nil) and
       (Bmi^.bmiHeader.biHeight > 0) then
      // a blit counts the rows of its source from the top, StretchDIBits
      // from the bottom - and the recorded bitmap has rows beyond the source
      ydib := Bmi^.bmiHeader.biHeight - ydib - hdib;
    if readsdest and
       (fRopBitmap <> nil) and
       (fRopRecord = fRecord - 1) and
       (fRopBitmap.Width = ws) and
       (fRopBitmap.Height = hs) and
       CompareMem(@box, @fRopBox, SizeOf(box)) and
       CompareMem(@clp, @fRopClip, SizeOf(clp)) then
    begin
      // the second part of a masked image or icon
      bmp := fRopBitmap;
      fRopBitmap := nil;
    end
    else
    begin
      // create a TBitmap with (0,0,ws,hs) bounds from DIB bits and info
      bmp := TBitmap.Create;
      if (Bmi^.bmiHeader.biBitCount = 1) and
         (Mask = nil) and
         not readsdest then // a mask is followed by the colours
        bmp.Monochrome := true
      else
        bmp.PixelFormat := pf24bit;
      bmp.Width := ws;
      bmp.Height := hs;
      if readsdest then // what lies on the page is not known: taken as white
        windows.PatBlt(bmp.Canvas.Handle, 0, 0, ws, hs, WHITENESS);
    end;
    {$ifdef FPC}
    // lclintf's StretchDIBits draws nothing; Changed below drops the raw
    // image the LCL cached before GDI drew
    windows.StretchDIBits(bmp.Canvas.Handle, 0, 0, ws, hs, xdib, ydib, wdib, hdib,
      bits, windows.PBitmapInfo(Bmi)^, usage, dwRop);
    {$else}
    StretchDIBits(bmp.Canvas.Handle, 0, 0, ws, hs, xdib, ydib, wdib, hdib,
      bits, Bmi^, usage, dwRop);
    {$endif FPC}
    if Mask <> nil then
      transparent := MaskBitmap(bmp, Mask);
    {$ifdef FPC}
    bmp.Canvas.Changed;
    {$endif FPC}
    if transparent <> $FFFFFFFF then
    begin
      if integer(transparent) < 0 then
        transparent := GetSysColor(transparent and $ff);
      bmp.TransparentColor := transparent;
    end;
    // draw the bitmap on the PDF canvas
    if (clp.Width > 0) and
       (clp.Height > 0) then
      CreateOrGetBitmapImage(fCanvas.Doc, bmp, @box, @clp) // use cliping
    else
      CreateOrGetBitmapImage(fCanvas.Doc, bmp, @box, nil);
    // CreateOrGetBitmapImage() will reuse any matching TPdfImage
    // don't send bmi and bits parameters here, because of StretchDIBits above
    if readsdest then
    begin
      fRopBitmap.Free;
      fRopBitmap := bmp;
      bmp := nil;
      fRopRecord := fRecord;
      fRopBox := box;
      fRopClip := clp;
    end;
  finally
    bmp.Free;
  end;
end;

// simulate gradient (not finished)
procedure TPdfEnum.GradientFill(data: PEMGradientFill);
type
  PTriVertex = ^TTriVertex;
  TTriVertex = packed record // circumvent some bug in older Delphi
    x: integer;
    Y: integer;
    Red: word; // COLOR16 wrongly defined in Delphi 6/7 e.g.
    Green: word;
    Blue: word;
    alpha: word;
  end;
  PTriVertexArray = ^TTriVertexArray;
  TTriVertexArray = array[word] of TTriVertex;
  PGradientTriArray = ^TGradientTriArray;
  TGradientTriArray = array[word] of TGradientTriangle;
  PGradientRectArray = ^TGradientRectArray;
  TGradientRectArray = array[word] of TGradientRect;
var
  i: integer;
  vertex: PTriVertexArray;
  tri: PGradientTriArray;
  r: PGradientRectArray;
  pt1, pt2: PTriVertex;
//    Direction: TGradientDirection;
begin
  if data^.nVer > 0 then
  begin
    vertex := @data.Ver;
    case data^.ulMode of
      GRADIENT_FILL_RECT_H,
      GRADIENT_FILL_RECT_V:
        begin
          fCanvas.EndPathArtifact; // no 'n': no path object is open (PathPaint)
          r := @vertex[data^.nVer];
{         Direction := gdHorizontal;
          if data^.ulMode = GRADIENT_FILL_RECT_V then
            Direction := gdVertical; }
          for i := 1 to data^.nTri do
          begin
            pt1 := @vertex[r[i - 1].UpperLeft];
            pt2 := @vertex[r[i - 1].LowerRight];
            fCanvas.MoveToI(pt1.X, pt1.Y);
            fCanvas.LineToI(pt1.X, pt2.Y);
            fCanvas.LineToI(pt2.X, pt2.Y);
            fCanvas.LineToI(pt2.X, pt1.Y);
            fCanvas.Closepath;
            fCanvas.Fill;
          end;
        end;
      GRADIENT_FILL_TRIANGLE:
        begin
          fCanvas.EndPathArtifact;
          tri := @vertex[data^.nVer];
          for i := 1 to data^.nTri do
          begin
            FillColor := RGBA(vertex[tri[i - 1].Vertex1].Red,
              vertex[tri[i - 1].Vertex1].Green, vertex[tri[i - 1].Vertex1].Blue,
              0); // ignore Alpha
            fCanvas.MoveToI(vertex[tri[i - 1].Vertex1].X, vertex[tri[i - 1].Vertex1].Y);
            fCanvas.LineToI(vertex[tri[i - 1].Vertex2].X, vertex[tri[i - 1].Vertex2].Y);
            fCanvas.LineToI(vertex[tri[i - 1].Vertex3].X, vertex[tri[i - 1].Vertex3].Y);
            fCanvas.LineToI(vertex[tri[i - 1].Vertex1].X, vertex[tri[i - 1].Vertex1].Y);
            // DC[nDC].Moved := Point(pt1.X, pt1.Y);
            fCanvas.Closepath;
            fCanvas.Fill;
          end;
        end;
    end;
  end;
end;

// Polyline, Polygon, PolyBezier, PolyPolyline and PolyPolygon leave the GDI
// current position as it was; within a path they still set it to their last
// vertex: a LineTo there writes no m and goes on where the PDF path ended
procedure TPdfEnum.PolyPoly(data: PEMRPolyPolygon; iType: integer);
var
  i, j, o, f: DWord;
  a: PPointArray;
  a16: PSmallPointArray;
  data16: PEMRPolyPolygon16 absolute data;
begin
  NeedBrushAndPen;
  if not fCanvas.fNewPath then
    fCanvas.EndPathArtifact; // no 'n': no path object is open (PathPaint)
  case iType of
    EMR_POLYPOLYGON,
    EMR_POLYPOLYLINE:
      begin
        o := 0;
        a := {%H-}pointer(PtrUInt(data) +
             SizeOf(TEMRPolyPolyline) - SizeOf(TPoint) +
             (data^.nPolys - 1) * SizeOf(DWord));
        for i := 1 to data^.nPolys do
        begin
          f := o;
          fCanvas.MoveToI(a[o].x, a[o].Y);
          inc(o);
          for j := 2 to data^.aPolyCounts[i - 1] do
          begin
            fCanvas.LineToI(a[o].x, a[o].Y);
            if fPathRecording then
              fDC[fDCIndex].position := Point(a[o].x, a[o].Y);
            inc(o);
          end;
          if iType = EMR_POLYPOLYGON then // a polyline stays open
            fCanvas.LineToI(a[f].x, a[f].Y);
          fDC[fDCIndex].Moved := false;
        end;
      end;
    EMR_POLYPOLYGON16,
    EMR_POLYPOLYLINE16:
      begin
        o := 0;
        a16 := {%H-}pointer(PtrUInt(data16) +
               SizeOf(TEMRPolyPolyline16) - SizeOf(TSmallPoint) +
               (data16^.nPolys - 1) * SizeOf(DWord));
        for i := 1 to data16^.nPolys do
        begin
          f := o;
          fCanvas.MoveToI(a16[o].x, a16[o].Y);
          inc(o);
          for j := 2 to data16^.aPolyCounts[i - 1] do
          begin
            fCanvas.LineToI(a16[o].x, a16[o].Y);
            if fPathRecording then
              fDC[fDCIndex].position := Point(a16[o].x, a16[o].Y);
            inc(o);
          end;
          if iType = EMR_POLYPOLYGON16 then
            fCanvas.LineToI(a16[f].x, a16[f].Y);
          fDC[fDCIndex].Moved := false;
        end;
      end;
  end;
  if fPathRecording then
    exit; // painted by the painting record
  if iType in [EMR_POLYPOLYLINE, EMR_POLYPOLYLINE16] then
  begin // stroke
    if not fDC[fDCIndex].pen.null then
      fCanvas.Stroke
    else
      fCanvas.NewPath;
  end
  else
  begin
    // fill
    if not fDC[fDCIndex].brush.null then
    begin
      if not fDC[fDCIndex].pen.null then
        if fDC[fDCIndex].PolyFillMode = ALTERNATE then
          fCanvas.EofillStroke
        else
          fCanvas.FillStroke
      else if fDC[fDCIndex].PolyFillMode = ALTERNATE then
        fCanvas.EoFill
      else
        fCanvas.Fill
    end
    else if not fDC[fDCIndex].pen.null then
      fCanvas.Stroke
    else
      fCanvas.NewPath;
  end;
end;

procedure TPdfEnum.FillRectangle(const Rect: TRect);
begin
  FillBox(fCanvas.BoxExclI(Rect));
end;

procedure TPdfEnum.FillBox(const Box: TPdfBox);
begin
  if not fDC[fDCIndex].brush.null then
    FillBoxColor(Box, fDC[fDCIndex].brush.color);
end;

procedure TPdfEnum.FillBoxColor(const Box: TPdfBox; Color: integer);
begin
  fCanvas.EndPathArtifact; // no 'n': no path object is open (PathPaint)
  FillColor := Color;
  fCanvas.Rectangle(Box.Left, Box.Top, Box.Width, Box.Height);
  fCanvas.Fill;
end;

procedure TPdfEnum.FlushPenBrush;
begin
  if fPathRecording then
    exit; // painted by the painting record
  if fDC[fDCIndex].brush.null then
  begin
    if not fDC[fDCIndex].pen.null then
      fCanvas.Stroke
    else
      fCanvas.NewPath;
  end
  else if fDC[fDCIndex].pen.null then
    fCanvas.Fill
  else
    fCanvas.FillStroke;
end;

procedure TPdfEnum.SelectObjectFromIndex(iObject: integer);
var
  lf: TLogFontW;
  px: single;
begin
  if iObject < 0 then
  begin // stock object?
    iObject := iObject and $7fffffff;
    case iObject of
      NULL_BRUSH:
        fDC[fDCIndex].brush.null := true;
      WHITE_BRUSH..BLACK_BRUSH:
        begin
          fDC[fDCIndex].brush.color := STOCKBRUSHCOLOR[iObject];
          fDC[fDCIndex].brush.null := false;
        end;
      OEM_FIXED_FONT..DEVICE_DEFAULT_FONT,
      SYSTEM_FIXED_FONT,
      DEFAULT_GUI_FONT:
        begin
          // EMR_EXTTEXTOUTA decodes in the code page of its charset, not in
          // the one of the font selected before
          fDC[fDCIndex].Font.Selected := false;
          fDC[fDCIndex].Font.StockCodePage := StockFontCodePage(iObject);
          fDC[fDCIndex].Font.StockFont := 0;
          // the metafile does not record it: its LOGFONT on this system, or
          // the text kept the size, face and metrics of the font before
          if GetObjectW(GetStockObject(iObject), SizeOf(lf), @lf) <> 0 then
          begin
            MeasureFont(lf, fDC[fDCIndex].Font.LogFont, fDC[fDCIndex].Font.Spec);
            // a TrueType or vector face (DEFAULT_GUI_FONT) is sized in logical
            // units, as a font of the metafile
            if fDC[fDCIndex].Font.LogFont.lfPitchAndFamily and
               (TMPF_TRUETYPE or TMPF_VECTOR) <> 0 then
              exit;
            // a raster face keeps its size of device pixels under any map
            // mode, as in GDI: measured again when it changes; TextOut sizes
            // its positive lfHeight by the cell
            fDC[fDCIndex].Font.StockFont := iObject;
            px := Abs(fCanvas.DevPixelY);
            fDC[fDCIndex].Font.LogFont.lfHeight := round(lf.lfHeight * px);
            fDC[fDCIndex].Font.LogFont.lfWidth :=
              round(lf.lfWidth * Abs(fCanvas.DevPixelX));
            fDC[fDCIndex].Font.Spec.ascent := fDC[fDCIndex].Font.Spec.ascent * px;
            fDC[fDCIndex].Font.Spec.descent := fDC[fDCIndex].Font.Spec.descent * px;
            fDC[fDCIndex].Font.Spec.cell := fDC[fDCIndex].Font.Spec.cell * px;
            fDC[fDCIndex].Font.Spec.height := Abs(lf.lfHeight) * px;
          end;
        end;
      NULL_PEN:
        begin
          fDC[fDCIndex].pen.style := PS_NULL;
          fDC[fDCIndex].pen.null := true;
        end;
      WHITE_PEN,
      BLACK_PEN:
        begin
          // solid and one pixel wide: not the width and join of the pen before
          fDC[fDCIndex].pen.color := STOCKPENCOLOR[iObject];
          fDC[fDCIndex].pen.null := false;
          fDC[fDCIndex].pen.style := PS_SOLID;
          fDC[fDCIndex].pen.width := 0;
        end;
    end;
  end
  else if cardinal(iObject - 1) < cardinal(length(fObj)) then // avoid GPF
    case fObj[iObject - 1].Kind of // ignore any invalid reference
      OBJ_PEN:
        begin
          fDC[fDCIndex].pen.null := (fObj[iObject - 1].PenWidth < 0) or
                      (fObj[iObject - 1].PenStyle = PS_NULL); // !! 0 means as thick as possible
          fDC[fDCIndex].pen.color := fObj[iObject - 1].PenColor;
          fDC[fDCIndex].pen.width := fObj[iObject - 1].PenWidth;
          fDC[fDCIndex].pen.style := fObj[iObject - 1].PenStyle;
        end;
      OBJ_BRUSH:
        begin
          fDC[fDCIndex].brush.null := fObj[iObject - 1].BrushNull;
          fDC[fDCIndex].brush.color := fObj[iObject - 1].BrushColor;
          fDC[fDCIndex].brush.style := fObj[iObject - 1].BrushStyle;
        end;
      OBJ_FONT:
        begin
          fDC[fDCIndex].Font.spec := fObj[iObject - 1].FontSpec;
          fDC[fDCIndex].Font.Selected := true;
          MoveFast(fObj[iObject - 1].LogFont, fDC[fDCIndex].Font.LogFont,
            SizeOf(fObj[iObject - 1].LogFont));
        end;
    end;
end;

procedure TPdfEnum.HandleComment(Kind: TPdfGdiComment; P: PAnsiChar; Len: integer);
var
  Text: RawUtf8;
  Img: TPdfImage;
  ImgName: PdfString;
  ImgRect: TPdfRect;

  // the address is compared, never followed: it may come from another process;
  // Doc is a parameter: reading fCanvas here broke the FPC 3.2.2 builds for
  // Windows (an internal error on Win64, an undefined label on Win32)
  function IsDocumentGroup(Doc: TPdfDocument; Group: pointer): boolean;
  var
    d: TPdfDictionary;
    arr: TPdfArray;
    i: PtrInt;
  begin
    result := false;
    d := Doc.Root.Data.PdfDictionaryByName('OCProperties');
    if d = nil then
      exit;
    arr := d.PdfArrayByName('OCGs');
    if arr <> nil then
      for i := 0 to arr.ItemCount - 1 do
        if pointer(arr.Items[i]) = Group then
        begin
          result := true;
          exit;
        end;
  end;

begin
  // a form is no page: its outlines, bookmarks and links have none to go to
  if (Kind in [pgcOutline, pgcBookmark, pgcLink, pgcLinkNoBorder]) and
     fCanvas.fContents.InheritsFrom(TPdfFormXObject) then
    exit;
  try
    case Kind of
      pgcOutline: // pgcOutline, @aLevel, 4, aTitle
        if Len > 4 then
        begin
          FastSetString(Text, P + 4, Len - 4);
          fCanvas.Doc.CreateOutlineUtf8(TrimU(Text), PInteger(P)^,
            fCanvas.I2Y(fDC[fDCIndex].position.Y));
        end;
      pgcBookmark: // pgcBookmark, nil, 0, aBookMarkName
        begin
          FastSetString(Text, P, Len);
          fCanvas.Doc.CreateBookMark(fCanvas.I2Y(fDC[fDCIndex].position.Y), Text);
        end;
      pgcLink,
      pgcLinkNoBorder: // pgc[NoBorder], @aRect, SizeOf(aRect), aBookmarkName
        if Len > SizeOf(TRect) then
        begin
          FastSetString(Text, P + SizeOf(TRect), Len - SizeOf(TRect));
          fCanvas.Doc.CreateLink(
            fCanvas.RectI(PRect(P)^, true), Text, abSolid, ord(Kind = pgcLink));
        end;
      pgcJpegDirect: // pgcJpegDirect, @aRect, SizeOf(aRect), aFileName
        if Len > SizeOf(TRect) then
        begin
          FastSetString(Text, P + SizeOf(TRect), Len - SizeOf(TRect));
          if not JpegDirectRecorded(Text) then
            exit; // a file name from another metafile: never read
          ImgName := 'SynImgJpg' + PdfString(crc32cUtf8ToHex(Text));
          if fCanvas.Doc.GetXObject(ImgName) = nil then
          begin
            Img := TPdfImage.CreateJpegDirect(fCanvas.Doc, Utf8ToString(Text));
            fCanvas.Doc.RegisterXObject(Img, ImgName);
          end;
          ImgRect := fCanvas.RectI(PRect(P)^, true);
          fCanvas.DrawXObject(ImgRect.Left, ImgRect.Top,
            ImgRect.Right - ImgRect.Left, ImgRect.Bottom - ImgRect.Top, ImgName);
        end;
      pgcBeginMarkContent: // pgcBeginMarkContent, @Group, SizeOf(Group)
        // an address of another bitness opens one as well: its EMC follows
        if (Len = SizeOf(pointer)) and
           IsDocumentGroup(fCanvas.Doc, PPointer(P)^) then
          fCanvas.BeginMarkedContent(PPointer(P)^)
        else
          fCanvas.BeginMarkedContent(nil); // balanced with its EMC
      pgcEndMarkContent: // pgcEndMarkContent, nil, 0
        fCanvas.EndMarkedContent;
    end;
  except
    on Exception do
      ; // ignore any error (continue EMF enumeration)
  end;
end;

procedure TPdfEnum.NeedBrushAndPen;
begin
  if fPathIn then
  begin
    PathOut; // no w, RG or rg within a path
    NeedBrushAndPen;
    PathIn;
    exit;
  end;
  NeedPen;
  if not fDC[fDCIndex].brush.null then
    FillColor := fDC[fDCIndex].brush.color;
end;

procedure TPdfEnum.NeedPen;
begin
  if fPathIn then
  begin
    PathOut; // no w, RG or d within a path
    NeedPen;
    PathIn;
    exit;
  end;
  if not fDC[fDCIndex].pen.null then
  begin
    StrokeColor := fDC[fDCIndex].pen.color;
    if fDC[fDCIndex].pen.style <> fPenStyle then
    begin
      case fDC[fDCIndex].pen.style and PS_STYLE_MASK of
        PS_DASH:
          fCanvas.SetDash([4, 4]);
        PS_DOT:
          fCanvas.SetDash([1, 1]);
        PS_DASHDOT:
          fCanvas.SetDash([4, 1, 1, 1]);
        PS_DASHDOTDOT:
          fCanvas.SetDash([4, 1, 1, 1, 1, 1]);
      else
        fCanvas.SetDash([]);
      end;
      case fDC[fDCIndex].Pen.style and PS_ENDCAP_MASK of
        PS_ENDCAP_ROUND:
          fCanvas.SetLineCap(lcRound_End);
        PS_ENDCAP_SQUARE:
          fCanvas.SetLineCap(lcProjectingSquareEnd);
        PS_ENDCAP_FLAT:
          fCanvas.SetLineCap(lcButt_End);
      end;
      // PS_JOIN_ROUND is 0: the join of a CreatePen pen as well
      case fDC[fDCIndex].Pen.style and PS_JOIN_MASK of
        PS_JOIN_ROUND:
          fCanvas.SetLineJoin(ljRoundJoin);
        PS_JOIN_BEVEL:
          fCanvas.SetLineJoin(ljBevelJoin);
        PS_JOIN_MITER:
          fCanvas.SetLineJoin(ljMiterJoin);
      end;
      fPenStyle := fDC[fDCIndex].pen.style;
    end;
    if fDC[fDCIndex].pen.width * Abs(fCanvas.fWorldFactorX * fCanvas.fDevScaleX) <> fPenWidth then
    begin
      if fDC[fDCIndex].pen.width = 0 then
        fPenWidth := Abs(fCanvas.fWorldFactorX * fCanvas.fDevScaleX)
      else
        fPenWidth := fDC[fDCIndex].pen.width * Abs(fCanvas.fWorldFactorX * fCanvas.fDevScaleX);
      fCanvas.SetLineWidth(fPenWidth * fCanvas.fFactorX);
    end;
  end
  else
  begin
    // pen.null need reset values
    fStrokeColor := -1;
    fPenWidth := -1;
    fPenStyle := -1;
  end;
end;

procedure TPdfEnum.RestoreDC(Relative: integer);
begin
  // an EMF record restores relatively (-1 = the last saved); GDI fails, so
  // ignores, a state that was not saved
  if (Relative >= 0) or
     (Relative < -fDCIndex) then
    exit;
  inc(fDCIndex, Relative);
  SelectClip(fDC[fDCIndex].MetaClip, fDC[fDCIndex].ClipRegion);
end;

procedure TPdfEnum.SaveDC;
begin
  if fDCIndex >= high(fDC) then
    SetLength(fDC, length(fDC) * 2);
  fDC[fDCIndex + 1] := fDC[fDCIndex];
  inc(fDCIndex);
end;

procedure TPdfEnum.SetExtents(Window: boolean; const Size: TSize; Mode: integer);
var
  st: ^TPdfEnumState;
  c: integer;
  win, view: TSize;
begin
  // the playback of GDI on square pixels, measured by MetaFileIsotropic
  st := @fDC[fDCIndex];
  win := st^.WinSize;
  view := st^.ViewSize;
  if Mode <> 0 then
  begin
    if Mode = st^.MappingMode then
      exit;
    if (Mode = MM_ISOTROPIC) and
       (fDevicePx.cx > 0) and
       (fDevicePx.cy > 0) then
    begin
      // it starts from MM_LOMETRIC on the reference device
      st^.WinSize.cx := fDeviceMm.cx * 10;
      st^.WinSize.cy := fDeviceMm.cy * 10;
      st^.ViewSize.cx := fDevicePx.cx;
      st^.ViewSize.cy := -fDevicePx.cy;
    end;
    st^.MappingMode := Mode;
  end
  else if (Size.cx = 0) or
          (Size.cy = 0) then
    exit // refused, the mapping stays
  else if Window then
    st^.WinSize := Size
  else
    st^.ViewSize := Size;
  if (st^.MappingMode <> MM_ISOTROPIC) or
     (st^.WinSize.cx = 0) or
     (st^.WinSize.cy = 0) then
    exit;
  // one unit as wide as high: the viewport extent of the larger ratio shrinks
  // and stays so; the rounded height decides, an equal one keeps both
  c := MulDiv(abs(st^.ViewSize.cx), abs(st^.WinSize.cy), abs(st^.WinSize.cx));
  if c <= 0 then // shrunk to nothing, or an overflow: the mapping stays
  begin
    st^.WinSize := win;
    st^.ViewSize := view;
  end
  else if c < abs(st^.ViewSize.cy) then
  begin
    if st^.ViewSize.cy < 0 then
      c := -c;
    st^.ViewSize.cy := c;
  end
  else if c > abs(st^.ViewSize.cy) then
  begin
    c := MulDiv(abs(st^.ViewSize.cy), abs(st^.WinSize.cx), abs(st^.WinSize.cy));
    if c <= 0 then
    begin
      st^.WinSize := win;
      st^.ViewSize := view;
      exit;
    end;
    if st^.ViewSize.cx < 0 then
      c := -c;
    st^.ViewSize.cx := c;
  end;
end;

procedure TPdfEnum.ScaleExtents(Window: boolean; Factors: PIntegerArray);
var
  sz: TSize;
begin
  if (Factors[1] = 0) or
     (Factors[3] = 0) or
     not (fDC[fDCIndex].MappingMode in [MM_ISOTROPIC, MM_ANISOTROPIC]) then
    exit; // no extent to divide by, or a fixed map mode: the mapping stays
  if Window then
    sz := fDC[fDCIndex].WinSize
  else
    sz := fDC[fDCIndex].ViewSize;
  sz.cx := Int64(sz.cx) * Factors[0] div Factors[1];
  sz.cy := Int64(sz.cy) * Factors[2] div Factors[3];
  SetExtents(Window, sz); // refuses a zero extent, keeps one unit square
end;

procedure TPdfEnum.ScaleMatrix(Custom: PXForm; iMode: integer);
var
  xf: XForm;
begin
  fCanvas.fViewSize := fDC[fDCIndex].ViewSize;
  fCanvas.fViewOrg := fDC[fDCIndex].ViewOrg;
  fCanvas.fWinSize := fDC[fDCIndex].WinSize;
  fCanvas.fWinOrg := fDC[fDCIndex].WinOrg;
  case fDC[fDCIndex].MappingMode of
    MM_TEXT:
      begin
        fCanvas.fViewSize.cx := 1;
        fCanvas.fViewSize.cy := 1;
        fCanvas.fWinSize.cx := 1;
        fCanvas.fWinSize.cy := 1;
      end;
    MM_LOMETRIC:
      begin
        fCanvas.fViewSize.cx := fCanvas.fPrinterPxPerInch.X;
        fCanvas.fViewSize.cy := -fCanvas.fPrinterPxPerInch.Y;
        fCanvas.fWinSize.cx := fDC[fDCIndex].WinSize.cx * 10;
        fCanvas.fWinSize.cy := fDC[fDCIndex].WinSize.cy * 10;
      end;
    MM_HIMETRIC:
      begin
        fCanvas.fViewSize.cx := fCanvas.fPrinterPxPerInch.X;
        fCanvas.fViewSize.cy := -fCanvas.fPrinterPxPerInch.Y;
        fCanvas.fWinSize.cx := fDC[fDCIndex].WinSize.cx * 100;
        fCanvas.fWinSize.cy := fDC[fDCIndex].WinSize.cy * 100;
      end;
    MM_LOENGLISH:
      begin
        fCanvas.fViewSize.cx := fCanvas.fPrinterPxPerInch.X;
        fCanvas.fViewSize.cy := -fCanvas.fPrinterPxPerInch.Y;
        fCanvas.fWinSize.cx := MulDiv(1000, fDC[fDCIndex].WinSize.cx, 254);
        fCanvas.fWinSize.cy := MulDiv(1000, fDC[fDCIndex].WinSize.cy, 254);
      end;
    MM_HIENGLISH:
      begin
        fCanvas.fViewSize.cx := fCanvas.fPrinterPxPerInch.X;
        fCanvas.fViewSize.cy := -fCanvas.fPrinterPxPerInch.Y;
        fCanvas.fWinSize.cx := MulDiv(10000, fDC[fDCIndex].WinSize.cx, 254);
        fCanvas.fWinSize.cy := MulDiv(10000, fDC[fDCIndex].WinSize.cy, 254);
      end;
    MM_TWIPS:
      begin
        fCanvas.fViewSize.cx := fCanvas.fPrinterPxPerInch.X;
        fCanvas.fViewSize.cy := -fCanvas.fPrinterPxPerInch.Y;
        fCanvas.fWinSize.cx := MulDiv(14400, fDC[fDCIndex].WinSize.cx, 254);
        fCanvas.fWinSize.cy := MulDiv(14400, fDC[fDCIndex].WinSize.cy, 254);
      end;
    MM_ISOTROPIC,
    MM_ANISOTROPIC:
      ; // the recorded extents, SetExtents made MM_ISOTROPIC ones isotropic
  end;
  if fCanvas.fWinSize.cx = 0 then // avoid EZeroDivide
    fCanvas.fFactorX := 1.0
  else
    fCanvas.fFactorX := abs(fCanvas.fViewSize.cx / fCanvas.fWinSize.cx);
  if fCanvas.fWinSize.cy = 0 then // avoid EZeroDivide
    fCanvas.fFactorY := 1.0
  else
    fCanvas.fFactorY := abs(fCanvas.fViewSize.cy / fCanvas.fWinSize.cy);
  if Custom <> nil then
  begin
    // S.eM11=fFactorX S.eM12=0 S.eM21=0 S.eM22=fFactorY multiplied by Custom^
    case iMode of
      MWT_IDENTITY: // reset identity matrix
        fDC[fDCIndex].WorldTransform := DefaultIdentityMatrix;
      MWT_LEFTMULTIPLY:
        fDC[fDCIndex].WorldTransform := CombineTransform(Custom^, fDC[fDCIndex].WorldTransform);
      MWT_RIGHTMULTIPLY:
        fDC[fDCIndex].WorldTransform := CombineTransform(fDC[fDCIndex].WorldTransform, Custom^);
      MWT_SET:
        fDC[fDCIndex].WorldTransform := Custom^;
    end;
  end;
  // use transformation: the canvas maps a scale only; any other transform
  // is drawn unscaled, never with the scale and move of the one before
  xf := fDC[fDCIndex].WorldTransform;
  fCanvas.fWorldFactorX := 1;
  fCanvas.fWorldFactorY := 1;
  fCanvas.fWorldOffsetX := 0;
  fCanvas.fWorldOffsetY := 0;
  if (xf.eM11 <> 0) and
     (xf.eM22 <> 0) and
     (xf.eM12 = 0) and
     (xf.eM21 = 0) then
  begin // Scale, a negative factor mirrors
    fCanvas.fWorldFactorX := xf.eM11;
    fCanvas.fWorldFactorY := xf.eM22;
    fCanvas.fWorldOffsetX := fDC[fDCIndex].WorldTransform.eDx;
    fCanvas.fWorldOffsetY := fDC[fDCIndex].WorldTransform.eDy;
  end
  else if (xf.eM22 = xf.eM11) and
          (xf.eM21 = -xf.eM12) then
  begin // Rotate
    // ArcTan2, not ArcSin: a scaled rotation has |eM12| > 1
    fCanvas.fAngle := ArcTan2(xf.eM12, xf.eM11) * c180divPI;
    fCanvas.fWorldOffsetCos := xf.eM11;
    fCanvas.fWorldOffsetSin := xf.eM12;
  end
  else if (xf.eM11 = 0) and
          (xf.eM22 = 0) and
          ((xf.eM12 <> 0) or
           (xf.eM21 <> 0)) then
  begin //Shear

  end
  else if ((xf.eM11 < 0) or
           (xf.eM22 < 0)) and
          (xf.eM12 = 0) and
          (xf.eM21 = 0) then
  begin //Reflection

  end;
  // a stock font in logical units of the new map mode, the default one of
  // EMR_HEADER too
  if not fDC[fDCIndex].Font.Selected and
     (fDC[fDCIndex].Font.StockFont <> 0) then
    SelectObjectFromIndex(integer(cardinal($80000000) or
      cardinal(fDC[fDCIndex].Font.StockFont)));
end;

procedure TPdfEnum.InitMetaRgn(const ClientRect: TRect);
begin
  fInitMetaRgn := DeviceBoundsBox(ClientRect); // BoxI lost two pixels
  fDC[fDCIndex].ClipRgnNull := true;
  fDC[fDCIndex].MetaRgn := fInitMetaRgn;
end;

procedure TPdfEnum.SetMetaRgn;
var
  n: integer;
begin
  if fDC[fDCIndex].ClipRegion <> 0 then
  begin
    n := length(fMetaClips);
    SetLength(fMetaClips, n + 1);
    fMetaClips[n].Region := fDC[fDCIndex].ClipRegion;
    fMetaClips[n].Parent := fDC[fDCIndex].MetaClip;
    // the q of the clip stays, as part of the meta region
    fMetaActive := n + 1;
    fClipActive := 0;
    fDC[fDCIndex].MetaClip := n + 1;
    fDC[fDCIndex].ClipRegion := 0;
  end;
  try
    if not fDC[fDCIndex].ClipRgnNull then
    begin
      fDC[fDCIndex].MetaRgn := IntersectClipRect(fDC[fDCIndex].ClipRgn, fDC[fDCIndex].MetaRgn);
      FillCharFast(fDC[fDCIndex].ClipRgn, SizeOf(fDC[fDCIndex].ClipRgn), 0);
      fDC[fDCIndex].ClipRgnNull := true;
    end;
  except
    on e: Exception do
      ; // ignore any error (continue EMF enumeration)
  end;
end;

function SingleMin(A, B: single): single;
begin
  if A < B then
    result := A
  else
    result := B;
end;

function SingleMax(A, B: single): single;
begin
  if A > B then
    result := A
  else
    result := B;
end;

function NormalizedBox(const Box: TPdfBox): TPdfBox;
begin
  result := Box;
  if result.Width < 0 then
  begin
    result.Left := result.Left + result.Width;
    result.Width := -result.Width;
  end;
  if result.Height < 0 then
  begin
    result.Top := result.Top + result.Height;
    result.Height := -result.Height;
  end;
end;

function TPdfEnum.IntersectClipRect(const ClpRect: TPdfBox;
  const CurrRect: TPdfBox): TPdfBox;
var
  a, b: TPdfBox;
  r, t: single;
begin
  // from both ends: the old code moved Left before it took the old right
  a := NormalizedBox(ClpRect);
  b := NormalizedBox(CurrRect);
  result.Left := SingleMax(a.Left, b.Left);
  result.Top := SingleMax(a.Top, b.Top);
  r := SingleMin(a.Left + a.Width, b.Left + b.Width);
  t := SingleMin(a.Top + a.Height, b.Top + b.Height);
  result.Width := SingleMax(r - result.Left, 0);
  result.Height := SingleMax(t - result.Top, 0);
end;

function TPdfEnum.RegionBox(Region: integer): TPdfBox;
var
  i: PtrInt;
  b: TPdfBox;
  r, t: single;
begin
  if fClipRegions[Region - 1] = nil then
  begin
    result := PdfBox(0, 0, 0, 0); // a region without rectangles
    exit;
  end;
  result := NormalizedBox(fClipRegions[Region - 1][0]);
  r := result.Left + result.Width;
  t := result.Top + result.Height;
  for i := 1 to high(fClipRegions[Region - 1]) do
  begin
    b := NormalizedBox(fClipRegions[Region - 1][i]);
    result.Left := SingleMin(result.Left, b.Left);
    result.Top := SingleMin(result.Top, b.Top);
    r := SingleMax(r, b.Left + b.Width);
    t := SingleMax(t, b.Top + b.Height);
  end;
  result.Width := r - result.Left;
  result.Height := t - result.Top;
end;

function TPdfEnum.DeviceBox(const Rect: TRect): TPdfBox;
var
  h: single;
begin
  // BoxI mapped these as logical units: wrong under any other map mode
  h := fCanvas.fPage.PageHeight - fCanvas.fOffsetYDef;
  result.Left := fCanvas.fOffsetXDef + Rect.Left * fCanvas.fDevScaleX;
  result.Width := (Rect.Right - Rect.Left) * fCanvas.fDevScaleX;
  result.Top := h - Rect.Top * fCanvas.fDevScaleY;
  result.Height := (Rect.Top - Rect.Bottom) * fCanvas.fDevScaleY;
end;

function TPdfEnum.DeviceBoundsBox(const Rect: TRect): TPdfBox;
var
  r: TRect;
begin
  r := Rect;
  inc(r.Right);
  inc(r.Bottom);
  result := NormalizedBox(DeviceBox(r));
end;

procedure TPdfEnum.IntersectClip(const Rect: TRect);
var
  box: TPdfBox;
  cur, n, i, c: PtrInt;
begin
  // GDI clips all output to the current region within Rect, or to Rect
  // without a region: a region of its own, selected as EMR_EXTSELECTCLIPRGN
  box := fCanvas.BoxExclI(Rect); // exclusive, as GDI records it
  cur := fDC[fDCIndex].ClipRegion;
  n := length(fClipRegions);
  SetLength(fClipRegions, n + 1);
  if cur = 0 then
  begin
    SetLength(fClipRegions[n], 1);
    fClipRegions[n][0] := box;
  end
  else
  begin
    SetLength(fClipRegions[n], length(fClipRegions[cur - 1]));
    c := 0;
    for i := 0 to high(fClipRegions[cur - 1]) do
    begin
      fClipRegions[n][c] := IntersectClipRect(box, fClipRegions[cur - 1][i]);
      if (fClipRegions[n][c].Width > 0) and
         (fClipRegions[n][c].Height > 0) then
        inc(c);
    end;
    if c = 0 then
      c := 1; // one empty box: it clips everything, as an empty region
    SetLength(fClipRegions[n], c);
  end;
  fDC[fDCIndex].ClipRegion := n + 1;
  fDC[fDCIndex].ClipRgn := RegionBox(n + 1);
  fDC[fDCIndex].ClipRgnNull := false;
  SelectClip(fDC[fDCIndex].MetaClip, n + 1);
end;

// a box of a region, unless it is empty
procedure AddBox(var Boxes: TPdfBoxDynArray; const Box: TPdfBox);
begin
  if (Box.Width > 0) and
     (Box.Height > 0) then
  begin
    SetLength(Boxes, length(Boxes) + 1);
    Boxes[high(Boxes)] := Box;
  end;
end;

procedure TPdfEnum.ExtSelectClipRgn(data: PEMRExtSelectClipRgn);
var
  i, j: integer;
  d: PRgnData;
  pr: PRect;
  rgn, cur, res: TPdfBoxDynArray;
begin
  // see http://www.codeproject.com/Articles/1944/Guide-to-WIN-Regions
  if (data^.iMode <> RGN_COPY) and
     (data^.iMode <> RGN_AND) then
    exit; // RGN_OR, RGN_DIFF and RGN_XOR are not handled
  if Data^.cbRgnData > 0 then
  begin
    d := EmfRecordRgn(pointer(Data), @Data^.RgnData, Data^.cbRgnData);
    if d = nil then
      exit; // the rectangles do not fit the record: skipped
    pr := pointer(PtrUInt(d) + d^.rdh.dwSize);
    SetLength(rgn, d^.rdh.nCount);
    for i := 0 to integer(d^.rdh.nCount) - 1 do
    begin
      rgn[i] := DeviceBox(pr^); // unnormalized: RGN_COPY writes the 're' as before
      inc(pr);
    end;
    if (data^.iMode = RGN_AND) and
       (fDC[fDCIndex].ClipRegion <> 0) then
    begin
      // the part both regions cover: each pair of their rectangles
      cur := CurrentBoxes;
      res := nil;
      for i := 0 to high(cur) do
        for j := 0 to high(rgn) do
          AddBox(res, IntersectClipRect(cur[i], rgn[j]));
      rgn := res;
    end;
    // an empty region clips everything: one empty box, as IntersectClip -
    // without a rectangle the clip was 'n h W n', no path at all
    SelectRegion(rgn);
  end
  else if data^.iMode = RGN_COPY then
  begin
    fDC[fDCIndex].ClipRegion := 0;
    fDC[fDCIndex].ClipRgnNull := true;
    SelectClip(fDC[fDCIndex].MetaClip, 0);
  end;
end;

function TPdfEnum.CurrentBoxes: TPdfBoxDynArray;
var
  i, cur: PtrInt;
  b: TPdfBox;
begin
  result := nil;
  cur := fDC[fDCIndex].ClipRegion;
  if cur = 0 then
  begin
    // the header bounds, a device pixel wider: a stroke is centred on its
    // edge; a far box only without them, as a box written for the clip
    // widens a figure's /BBox
    b := NormalizedBox(fInitMetaRgn);
    if (b.Width > 0) and
       (b.Height > 0) then
      AddBox(result, PdfBox(b.Left - fCanvas.fDevScaleX, b.Top - fCanvas.fDevScaleY,
        b.Width + 2 * fCanvas.fDevScaleX, b.Height + 2 * fCanvas.fDevScaleY));
    if result = nil then
      AddBox(result, PdfBox(-100000, -100000, 200000, 200000));
  end
  else
    for i := 0 to high(fClipRegions[cur - 1]) do
      AddBox(result, NormalizedBox(fClipRegions[cur - 1][i]));
end;

procedure TPdfEnum.SelectRegion(const Boxes: TPdfBoxDynArray);
var
  n: PtrInt;
begin
  n := length(fClipRegions);
  SetLength(fClipRegions, n + 1);
  fClipRegions[n] := Boxes;
  if fClipRegions[n] = nil then
  begin
    SetLength(fClipRegions[n], 1);
    fClipRegions[n][0] := PdfBox(0, 0, 0, 0);
  end;
  fDC[fDCIndex].ClipRegion := n + 1;
  // the text and bitmaps clip to its box
  fDC[fDCIndex].ClipRgn := RegionBox(n + 1);
  fDC[fDCIndex].ClipRgnNull := false;
  SelectClip(fDC[fDCIndex].MetaClip, n + 1);
end;

procedure TPdfEnum.ExcludeClip(const Rect: TRect);
var
  x, i: TPdfBox;
  cur, res: TPdfBoxDynArray;
  k: PtrInt;
begin
  x := NormalizedBox(fCanvas.BoxExclI(Rect)); // exclusive, as IntersectClip
  cur := CurrentBoxes;
  res := nil;
  for k := 0 to high(cur) do
  begin
    i := IntersectClipRect(cur[k], x);
    if (i.Width <= 0) or
       (i.Height <= 0) then
    begin
      AddBox(res, cur[k]);
      continue;
    end;
    // what is left of the box: below, above, left and right of the hole
    AddBox(res, PdfBox(cur[k].Left, cur[k].Top, cur[k].Width,
      i.Top - cur[k].Top));
    AddBox(res, PdfBox(cur[k].Left, i.Top + i.Height, cur[k].Width,
      cur[k].Top + cur[k].Height - i.Top - i.Height));
    AddBox(res, PdfBox(cur[k].Left, i.Top, i.Left - cur[k].Left, i.Height));
    AddBox(res, PdfBox(i.Left + i.Width, i.Top,
      cur[k].Left + cur[k].Width - i.Left - i.Width, i.Height));
  end;
  SelectRegion(res);
end;

procedure TPdfEnum.OffsetClip(const Offset: TPoint);
var
  cur: TPdfBoxDynArray;
  dx, dy: single;
  k: PtrInt;
begin
  if fDC[fDCIndex].ClipRegion = 0 then
    exit; // no region to move
  dx := fCanvas.I2X(Offset.X) - fCanvas.I2X(0);
  dy := fCanvas.I2Y(Offset.Y) - fCanvas.I2Y(0);
  cur := CurrentBoxes;
  for k := 0 to high(cur) do
  begin
    cur[k].Left := cur[k].Left + dx;
    cur[k].Top := cur[k].Top + dy;
  end;
  SelectRegion(cur);
end;

procedure TPdfEnum.SelectClip(Meta, Region: integer);

  // no 'n' after Q or q: it ends a path object (ISO 32000-1 8.2, figure
  // 9), and none is open there - only the clip's 'W n' ends one
  procedure Pop;
  begin
    fCanvas.GRestore;
    fCanvas.EndPathArtifact;
    GStateRestored;
  end;

  procedure Push(Index: integer);
  var
    i: integer;
  begin
    fCanvas.GSave;
    fCanvas.EndPathArtifact;
    for i := 0 to high(fClipRegions[Index - 1]) do
      fCanvas.Rectangle(fClipRegions[Index - 1][i].Left,
        fClipRegions[Index - 1][i].Top, fClipRegions[Index - 1][i].Width,
        fClipRegions[Index - 1][i].Height);
    fCanvas.Closepath;
    fCanvas.Clip;
    fCanvas.NewPath;
  end;

  function Holds(Node, Target: integer): boolean;
  begin // Node is Target or one it was kept inside
    while (Target <> 0) and
          (Target <> Node) do
      Target := fMetaClips[Target - 1].Parent;
    result := Target = Node;
  end;

  procedure PushMeta(Node: integer);
  begin
    if Node = fMetaActive then
      exit;
    PushMeta(fMetaClips[Node - 1].Parent);
    Push(fMetaClips[Node - 1].Region);
  end;

begin
  if (Meta = fMetaActive) and
     (Region = fClipActive) then
    exit;
  if fClipActive <> 0 then
    Pop;
  while not Holds(fMetaActive, Meta) do
  begin
    Pop;
    fMetaActive := fMetaClips[fMetaActive - 1].Parent;
  end;
  PushMeta(Meta);
  fMetaActive := Meta;
  if Region <> 0 then
    Push(Region);
  fClipActive := Region;
end;

procedure TPdfEnum.GStateRestored;
begin
  fFillColor := -1;
  fStrokeColor := -1;
  fPenWidth := -1;
  fPenStyle := -1;
end;

procedure TPdfEnum.PathBegin;
begin
  if fPathRecording or
     (fPathBuf <> '') or
     (fPathTextBuf <> '') then
    PathDone; // a path begun again drops the one before, as in GDI
  fPathRecording := true;
  fCanvas.fNewPath := true; // the line records add to the path, unpainted
  fPathArtifact := false;
  if fCanvas.fContents = nil then
    exit;
  fPathStream := TPdfStream.Create(fCanvas.fDoc, true);
  fPathText := TPdfStream.Create(fCanvas.fDoc, true);
end;

procedure TPdfEnum.PathIn;
begin
  if fPathIn or
     (fPathStream = nil) then
    exit;
  fPathIn := true;
  fPathSaved := fCanvas.fContents;
  fPathSavedArtifact := fCanvas.fPathArtifact;
  fCanvas.fContents := fPathStream;
  fCanvas.fPathArtifact := fPathArtifact;
end;

procedure TPdfEnum.PathOut;
begin
  if not fPathIn then
    exit;
  fPathIn := false;
  fPathArtifact := fCanvas.fPathArtifact;
  fCanvas.fContents := fPathSaved;
  fCanvas.fPathArtifact := fPathSavedArtifact;
  fPathSaved := nil;
end;

procedure TPdfEnum.PathClose;
begin
  if not fPathRecording then
    exit;
  PathOut;
  fPathRecording := false;
  fCanvas.fNewPath := false;
  // the m of the bracket went with the path: a line drawn before the
  // painting record starts with its own m from the position
  fDC[fDCIndex].Moved := false;
  if fPathStream = nil then
    exit;
  fPathBuf := fPathStream.Writer.ToPdfString;
  FreeAndNil(fPathStream);
  fPathBufArtifact := fPathArtifact;
  fPathTextBuf := fPathText.Writer.ToPdfString;
  FreeAndNil(fPathText);
end;

procedure TPdfEnum.PathPaint;
begin
  PathClose;
  // no 'n': the geometry waits in fPathBuf, and between records no path
  // object of the page is open (SelectClip)
  fCanvas.EndPathArtifact;
end;

procedure TPdfEnum.PathReplay(CloseFigures: boolean);
var
  p, n: PtrInt;
  segment: boolean;
  line: RawByteString;
begin
  PathClose;
  if fPathBuf = '' then
    exit;
  if not CloseFigures then
  begin
    fCanvas.fContents.Writer.Add(fPathBuf);
    fPathBuf := '';
    fCanvas.fPathArtifact := fPathBufArtifact; // closed by the painting
    exit;
  end;
  // an h before each move or re and at the end, after a figure of a segment
  // or more
  segment := false;
  p := 1;
  while p <= length(fPathBuf) do
  begin
    n := PosEx(#10, fPathBuf, p);
    if n = 0 then
      n := length(fPathBuf) + 1;
    line := copy(fPathBuf, p, n - p);
    p := n + 1;
    if line = 'h' then
      segment := false
    else if (length(line) > 3) and
            (copy(line, length(line) - 2, 3) = ' re') then
    begin
      if segment then
        fCanvas.fContents.Writer.Add('h'#10);
      segment := false;
    end
    else if (length(line) > 2) and
            (line[length(line) - 1] = ' ') then
      case line[length(line)] of
        'm':
          begin
            if segment then
              fCanvas.fContents.Writer.Add('h'#10);
            segment := false;
          end;
        'l', 'c', 'v', 'y':
          segment := true;
      end;
    fCanvas.fContents.Writer.Add(line).Add(#10);
  end;
  if segment then
    fCanvas.fContents.Writer.Add('h'#10);
  fPathBuf := '';
  fCanvas.fPathArtifact := fPathBufArtifact; // closed by the painting
end;

procedure TPdfEnum.PathTextPaint(Fill, Stroke: boolean);
begin
  PathClose;
  if (fPathTextBuf = '') or
     not (Fill or Stroke) then
    exit;
  fCanvas.GSave; // Q restores Tr
  if not Fill then
    fCanvas.SetTextRenderingMode(trStroke)
  else if Stroke then
    fCanvas.SetTextRenderingMode(trFillThenStroke)
  else
    fCanvas.SetTextRenderingMode(trFill);
  fCanvas.fContents.Writer.Add(fPathTextBuf);
  fCanvas.GRestore;
end;

procedure TPdfEnum.PathDone;
begin
  PathClose;
  fPathBuf := ''; // dropped when not painted, with its artifact
  fPathTextBuf := '';
  fDC[fDCIndex].Moved := false; // the next segment starts with its own m
end;

function TPdfEnum.GetClipRect: TPdfBox;
begin // get current clip area
  if fDC[fDCIndex].ClipRgnNull then
    result := fDC[fDCIndex].MetaRgn
  else
    result := fDC[fDCIndex].ClipRgn;
end;

procedure TPdfEnum.SetFillColor(Value: integer);
begin
  if fFillColor = Value then
    exit;
  fCanvas.SetRGBFillColor(Value);
  fFillColor := Value;
end;

procedure TPdfEnum.SetStrokeColor(Value: integer);
begin
  if fStrokeColor = Value then
    exit;
  fCanvas.SetRGBStrokeColor(Value);
  fStrokeColor := Value;
end;

// the sum of the n x advances of DX, every Stride integers (2 with ETO_PDY)
function DXTextWidth(DX: PIntegerArray; n, Stride: PtrInt): integer;
var
  i: PtrInt;
begin
  result := 0;
  for i := 0 to n - 1 do
    inc(result, DX^[i * Stride]);
end;

procedure TPdfEnum.TextOut(var R: TEMRExtTextOut);
var
  sx, sy, nspace, i: integer;
  cur: cardinal;
  ws, ss, xs, ys, ww, mw, w, h, hscale: single;
  a, acos, asin, fscaleX, fscaleY: single;
  bx, by, dirx, diry: single; // the background box: corner, directions
  dx: PIntegerArray; // the record's advances, nil when not used
  posi: TPoint;
  tmp: array of WideChar; // R.emrtext is not #0 terminated -> use tmp[]
  hasdx, clipped, isopaque, opaquerect, inpath: boolean;
  n: integer; // the WideChars of tmp, or the glyphs
  stride: integer; // the integers per glyph in dx: 2 with ETO_PDY
  cp: cardinal;
  tmp2: array[0..1] of WideChar;
  clip: TPdfBox;
  backbox: TPdfBox;
  po: TPdfCanvasRenderMetaFileTextPositioning;
  {$ifdef USE_UNISCRIBE}
  fnt: TPdfFont;
  dest: HDC;
  old: HGDIOBJ;
  siz: TSize;
  {$endif USE_UNISCRIBE}

  procedure PathBox(const Rect: TRect);
  var
    box: TPdfBox;
  begin
    box := fCanvas.BoxExclI(Rect);
    PathIn;
    fCanvas.Rectangle(box.Left, box.Top, box.Width, box.Height);
    PathOut;
  end;

  // a figure of the text's width, from Top to Bottom below its baseline,
  // turned with the text as DrawLine's line
  procedure PathFrame(Top, Bottom: single);
  var
    c, s, a: single;

    // Adv along the text and Across below its baseline, from where TextOut
    // starts the glyphs; turned, then mirrored back by sx and sy, as the
    // upright glyphs go on the device
    procedure Corner(Adv, Across: single; Move: boolean);
    var
      x, y: single;
    begin
      x := posi.X - w * c - h * s + sx * (Adv * c + Across * s);
      y := posi.Y - h * c + w * s + sy * (Across * c - Adv * s);
      if Move then
        fCanvas.MoveToS(x, y)
      else
        fCanvas.LineToS(x, y);
    end;

  begin
    c := 1;
    s := 0;
    if fDC[fDCIndex].Font.spec.angle <> 0 then
    begin
      a := fDC[fDCIndex].Font.spec.angle * cPIdiv180; // before acos and asin
      c := cos(a);
      s := sin(a);
    end;
    PathIn;
    Corner(0, Top, true);
    Corner(ww, Top, false);
    Corner(ww, Bottom, false);
    Corner(0, Bottom, false);
    fCanvas.ClosePath;
    PathOut;
  end;

  procedure DrawLine(var P: TPoint; aH: single);
  var
    tmp: TPdfEnumStatePen;
    t: single;
  begin
    if inpath then
    begin
      // GDI adds a rectangle of the line's width to the path
      if fCanvas.fContents <> nil then
      begin
        t := ss / (fscaleY * 30); // half the pen width below
        PathFrame(aH - t, aH + t);
      end;
      exit;
    end;
    tmp := fDC[fDCIndex].Pen;
    fDC[fDCIndex].pen.color := fDC[fDCIndex].Font.color;
    fDC[fDCIndex].pen.width := ss / (fscaleY * 15);
    fDC[fDCIndex].pen.style := PS_SOLID;
    fDC[fDCIndex].pen.null := false;
    NeedPen;
    if fDC[fDCIndex].Font.spec.angle = 0 then
    begin
      // P = textout original coords
      // (-w,-h) = delta to text start pos (at baseline)
      // ww = text width
      // aH = delta h for drawed line (from baseline)
      // sx and sy: the line under the upright glyphs of a mirrored text
      fCanvas.MoveToS(P.X - w, (P.Y - (h - aH * sy)));
      //  deltax := -w     deltaY := (-h+aH)
      fCanvas.LineToS(P.X - w + ww * sx, (P.Y - (h - aH * sy)));
      //  deltax := -w+ww  deltaY := (-h+aH)
    end
    else
    begin
      // rotation pattern, from the glyphs' start (-w, -h) - the offsets
      // along and across the text mirrored back by sx and sy, as PathFrame:
      //   rdx = deltax * acos + deltay * asin
      //   rdy = deltay * acos - deltax * asin
      fCanvas.MoveToS(P.X - w * acos - h * asin + sx * aH * asin,
                     P.Y - h * acos + w * asin + sy * aH * acos);
      fCanvas.LineToS(P.X - w * acos - h * asin + sx * (ww * acos + aH * asin),
                     P.Y - h * acos + w * asin + sy * (aH * acos - ww * asin));
    end;
    fCanvas.Stroke;
    fDC[fDCIndex].Pen := tmp;
    NeedPen;
  end;

begin
  // characters outside the record: skipped, as a whole (dx is checked below)
  if (R.emr.iType = EMR_EXTTEXTOUTA) and
     (R.emrtext.fOptions and ETO_GLYPH_INDEX = 0) then
    i := 1 // bytes
  else
    i := 2; // WideChars or glyph indices
  if Int64(R.emrtext.offString) + Int64(R.emrtext.nChars) * i > R.emr.nSize then
    exit;
  inpath := fPathRecording;
  // ETO_OPAQUE fills its rectangle in the background colour, the brush aside
  opaquerect := (R.emrtext.fOptions and ETO_OPAQUE <> 0) and
                (R.emrtext.rcl.Right > R.emrtext.rcl.Left) and
                (R.emrtext.rcl.Bottom > R.emrtext.rcl.Top);
  if (R.emrtext.nChars = 0) and
     opaquerect and
     not inpath and
     (fDC[fDCIndex].Font.BkColor <> clWhite) then
    FillBoxColor(fCanvas.BoxExclI(TRect(R.emrtext.rcl)),
      fDC[fDCIndex].Font.BkColor);
  if R.emrtext.nChars > 0 then
  begin
    if (R.emr.iType = EMR_EXTTEXTOUTA) and
       (R.emrtext.fOptions and ETO_GLYPH_INDEX = 0) then
    begin
      // bytes in the code page of the font's charset, as ExtTextOutA reads them
      if not fDC[fDCIndex].Font.Selected then
        cp := fDC[fDCIndex].Font.StockCodePage // CP_ACP (0) at the start
      else
        cp := FontCharSetCodePage(fDC[fDCIndex].Font.LogFont.lfCharSet);
      n := MultiByteToWideChar(cp, 0,
        pointer(PtrUInt(@R) + R.emrtext.offString), R.emrtext.nChars, nil, 0);
      if n = 0 then
        exit; // not text in that code page
      SetLength(tmp, n + 1);
      MultiByteToWideChar(cp, 0, pointer(PtrUInt(@R) + R.emrtext.offString),
        R.emrtext.nChars, pointer(tmp), n);
    end
    else
    begin
      n := R.emrtext.nChars;
      SetLength(tmp, n + 1); // faster than WideString for our purpose
      MoveFast(pointer(PtrUInt(@R) + R.emrtext.offString)^, tmp[0], n * 2);
    end;
    tmp[n] := #0;
    sy := 1;
    sx := 1;
    // one axis mirrored: upright glyphs; both: a turn by 180 degrees, the
    // glyphs and their lines turned with it - unless the font's angle turns
    // them, which TextOut does first, without the world's turn
    if ((fCanvas.fWorldFactorX < 0) <> (fCanvas.fWorldFactorY < 0)) or
       (fDC[fDCIndex].Font.spec.angle <> 0) then
    begin
      if fCanvas.fWorldFactorY < 0 then
        sy := -1;
      if fCanvas.fWorldFactorX < 0 then
        sx := -1;
    end;
    fscaleY := abs(fCanvas.fFactorY * fCanvas.fWorldFactorY * fCanvas.fDevScaleY);
    fscaleX := abs(fCanvas.fFactorX * fCanvas.fWorldFactorX * fCanvas.fDevScaleX);
    // guess the font size
    if fDC[fDCIndex].Font.LogFont.lfHeight < 0 then
      ss := abs(fDC[fDCIndex].Font.LogFont.lfHeight) * fscaleY
    else
      ss := abs(fDC[fDCIndex].Font.spec.cell) * fscaleY;
    // ensure this font is selected (very fast if was already selected)
    {$ifdef USE_UNISCRIBE}fnt :={$endif} fCanvas.SetFont(
      TPdfDocumentAccess(fCanvas.fDoc).EmfDC, fDC[fDCIndex].Font.LogFont, ss);
    // calculate coordinates
    po := fCanvas.fUseMetaFileTextPositioning;
    if (R.emrtext.fOptions and ETO_GLYPH_INDEX <> 0) then
      mw := 0
    else
    begin
      ws := 0;
      {$ifdef USE_UNISCRIBE}
      if Assigned(fnt) and fCanvas.fDoc.UseUniScribe and
         fnt.InheritsFrom(TPdfFontTrueType) then
      begin
        // the face's HFONT, selected for this measure only
        dest := TPdfDocumentAccess(fCanvas.fDoc).EmfDC;
        old := SelectObject(dest,
          HGDIOBJ(TPdfFontTrueTypeAccess(fnt).fFace.Handle));
        if GetTextExtentPoint32W(dest, pointer(tmp), n, siz) then
          ws := (siz.cX * fCanvas.fPage.FontSize) / 1000;
        SelectObject(dest, old);
      end;
      {$endif USE_UNISCRIBE}
      if ws = 0 then
        ws := fCanvas.UnicodeTextWidth(pointer(tmp));
      mw := round(ws / fscaleX);
    end;
    // an A record has one dx per byte: they fit the WideChars of a single-byte
    // code page only
    stride := 1;
    if R.emrtext.fOptions and ETO_PDY <> 0 then
      stride := 2; // x,y pairs
    hasdx := (R.emrtext.offDx > 0) and
             (cardinal(n) = R.emrtext.nChars) and
             (R.emrtext.offDx + cardinal(n * stride) * 4 <= R.emr.nSize);
    {$ifdef USE_UNISCRIBE}
    if fCanvas.fDoc.UseUniScribe then
      hasdx := hasdx and (R.emrtext.fOptions and ETO_GLYPH_INDEX <> 0);
    {$endif USE_UNISCRIBE}
    if hasdx then
    begin
      dx := pointer(PtrUInt(@R) + R.emrtext.offDx);
      w := DXTextWidth(dx, n, stride);
      if w < trunc((R.rclBounds.Right - R.rclBounds.Left) / fCanvas.fFactorX) then
        dx := nil; // offDX=0 or within box
      // the y advances are not drawn: one line, positioned as a whole
      if (dx <> nil) and
         (stride = 2) and
         (po = tpExactTextCharacterPositining) then
        for i := 0 to n - 1 do
          if dx^[i * 2 + 1] <> 0 then
          begin
            po := tpSetTextJustification;
            break;
          end;
    end
    else
      dx := nil;
    if dx = nil then
    begin
      w := mw;
      if po = tpExactTextCharacterPositining then
        po := tpSetTextJustification; // exact position expects dx
    end;
    nspace := 0;
    hscale := 100;
    if mw <> 0 then
    begin
      for i := 0 to n - 1 do
        if (tmp[i] = ' ') or
           ((tmp[i] > #0) and
            (tmp[i] < ' ')) then
          inc(nspace); // a control character is written as a space
      if (po = tpSetTextJustification) and
         ((nspace = 0) or (({%H-}w - mw) < nspace)) then
        po := tpKerningFromAveragePosition;
      if (po = tpExactTextCharacterPositining) and
         (fDC[fDCIndex].Font.spec.angle <> 0) then
        po := tpKerningFromAveragePosition;
      case po of
        tpSetTextJustification:
          // we should have had a SetTextJustification() call -> modify word space
          fCanvas.SetWordSpace(((w - mw) * fscaleX) / nspace);
        tpKerningFromAveragePosition:
          begin
            // check if dx[] width differs from PDF width
            hscale := (w * 100) / mw;
            // implement some global kerning if needed (allow hysteresis around 100%)
            if (hscale < fCanvas.fKerningHScaleBottom) or
               (hscale > fCanvas.fKerningHScaleTop) then
              if fDC[fDCIndex].Font.spec.angle = 0 then
                fCanvas.SetHorizontalScaling(hscale)
              else
                hscale := 100
            else
              hscale := 100;
          end;
      end;
    end
    else
      po := tpSetTextJustification;
    ww := w;                                    // right x
    // h Align Mask = TA_CENTER or TA_RIGHT or TA_LEFT = TA_CENTER
    if (fDC[fDCIndex].Font.Align and TA_CENTER) = TA_CENTER then
      w := w / 2  // center x
    else if (fDC[fDCIndex].Font.Align and TA_CENTER) = TA_LEFT then
      w := 0;     // left x
    // V Align mask = TA_BASELINE or TA_BOTTOM or TA_TOP = TA_BASELINE
    if (fDC[fDCIndex].Font.Align and TA_BASELINE) = TA_BASELINE then
    // always zero ?
      h := fDC[fDCIndex].Font.spec.height - abs(fDC[fDCIndex].Font.spec.cell)  // center y
    else if (fDC[fDCIndex].Font.Align and TA_BASELINE) = TA_BOTTOM then
      h := abs(fDC[fDCIndex].Font.spec.descent)  // bottom y
    else
      // needs - vertical coords of baseline from top
      h := -abs(fDC[fDCIndex].Font.spec.ascent); // top
    // a world scale that mirrors: the upright glyphs where GDI's mirrored
    // ones are, their box mirrored around the reference point
    if sy < 0 then
      h := h + abs(fDC[fDCIndex].Font.spec.ascent) -
        abs(fDC[fDCIndex].Font.spec.descent);
    if sx < 0 then
      w := w - ww;
    if (fDC[fDCIndex].Font.align and TA_UPDATECP) = TA_UPDATECP then
      posi := fDC[fDCIndex].position
    else
      posi := R.emrtext.ptlReference;
    // detect clipping
    if fCanvas.fUseMetaFileTextClipping <> tcNeverClip then
    begin
      clipped := (R.emrtext.fOptions and ETO_CLIPPED <> 0) and
                 (R.emrtext.rcl.Right > R.emrtext.rcl.Left) and
                 (R.emrtext.rcl.Bottom > R.emrtext.rcl.Top);
      if clipped then
        clip := fCanvas.BoxExclI(TRect(R.emrtext.rcl)) // exclusive
      else
      begin
        if fCanvas.fUseMetaFileTextClipping = tcClipExplicit then
          clipped := (R.rclBounds.Right > R.rclBounds.Left) and
                     (R.rclBounds.Bottom > R.rclBounds.Top);
        if clipped then
          clip := DeviceBoundsBox(TRect(R.rclBounds))
        else
        begin
          clipped := not fDC[fDCIndex].ClipRgnNull and
                      (fCanvas.fUseMetaFileTextClipping = tcAlwaysClip);
          if clipped then
            clip := GetClipRect;
        end;
      end;
    end
    else
      clipped := false;
    if inpath then
    begin
      // the painting record's clip: GDI adds nothing of ETO_CLIPPED text
      clipped := false;
      if fCanvas.fContents <> nil then
      begin
        // GDI adds the opaque rectangle and the background box
        if (R.emrtext.fOptions and ETO_OPAQUE <> 0) and
           (R.emrtext.rcl.Right > R.emrtext.rcl.Left) and
           (R.emrtext.rcl.Bottom > R.emrtext.rcl.Top) then
          PathBox(TRect(R.emrtext.rcl));
        if fDC[fDCIndex].Font.BkMode = OPAQUE then
          PathFrame(-abs(fDC[fDCIndex].Font.spec.ascent),
            abs(fDC[fDCIndex].Font.spec.descent));
      end;
    end;
    isopaque := not inpath and
               (fDC[fDCIndex].Font.BkColor <> clWhite) and
               (opaquerect or
                (not fDC[fDCIndex].brush.null and
                 (fDC[fDCIndex].Font.BkMode = OPAQUE) and
                 (fDC[fDCIndex].Font.BkColor = fDC[fDCIndex].brush.color)));
    if isopaque then
      if opaquerect or
         ((R.emrtext.fOptions and ETO_CLIPPED <> 0) and
          (R.emrtext.rcl.Right > R.emrtext.rcl.Left) and
          (R.emrtext.rcl.Bottom > R.emrtext.rcl.Top)) then
        backbox := fCanvas.BoxExclI(TRect(R.emrtext.rcl))
      else if (fDC[fDCIndex].Font.spec.angle = 0) and
              (fDC[fDCIndex].WorldTransform.eM12 = 0) and
              (fDC[fDCIndex].WorldTransform.eM21 = 0) and
              (sx > 0) and
              (sy > 0) then
      begin
        // upright text: the cell where the default branch below draws it,
        // from its aligned start, ascent above and descent below its
        // baseline - in single precision, a fraction of a unit is not lost
        dirx := 1;
        if fCanvas.fViewSize.cx <= 0 then
          dirx := -1;
        diry := 1;
        if fCanvas.fViewSize.cy <= 0 then
          diry := -1;
        bx := posi.X - dirx * w;
        by := posi.Y - diry * (h + abs(fDC[fDCIndex].Font.spec.ascent));
        backbox := NormalizedBox(PdfBox(fCanvas.S2X(bx), fCanvas.S2Y(by),
          fCanvas.S2X(bx + dirx * ww) - fCanvas.S2X(bx),
          fCanvas.S2Y(by + diry * (abs(fDC[fDCIndex].Font.spec.ascent) +
            abs(fDC[fDCIndex].Font.spec.descent))) - fCanvas.S2Y(by)));
      end
      else
        // a font angle, a world rotation or shear, one axis mirrored: at the
        // reference point, as before
        backbox := NormalizedBox(PdfBox(fCanvas.S2X(posi.X),
          fCanvas.S2Y(posi.Y), fCanvas.S2X(posi.X + ww) -
          fCanvas.S2X(posi.X), fCanvas.S2Y(posi.Y +
          fDC[fDCIndex].Font.spec.height) - fCanvas.S2Y(posi.Y)));
    if clipped then
    begin
      fCanvas.GSave; // no 'n' after it: no path object is open (SelectClip)
      fCanvas.EndPathArtifact;
      fCanvas.Rectangle({%H-}clip.Left, {%H-}clip.Top,
        {%H-}clip.Width, {%H-}clip.Height);
      fCanvas.ClosePath;
      fCanvas.Clip;
      fCanvas.NewPath; // 'W n': the clip's path object ends here
      if isopaque then
      begin
        FillBoxColor(backbox, fDC[fDCIndex].Font.BkColor);
        isopaque := false; //do not handle more
      end;
    end;
    // draw background (if any)
    if isopaque then
      // don't handle BkMode, since global to the page, but only specific text
      // don't handle rotation here, since should not be used much
      FillBoxColor(backbox, fDC[fDCIndex].Font.BkColor);
    // draw text
    if not inpath then // else the brush or the pen of the painting record
      FillColor := fDC[fDCIndex].Font.color;
    {$ifdef USE_UNISCRIBE}
    fCanvas.RightToLeftText := (R.emrtext.fOptions and ETO_RTLREADING) <> 0;
    {$endif USE_UNISCRIBE}
    fCanvas.BeginText;
    if fDC[fDCIndex].Font.spec.angle <> 0 then
    begin
      a := fDC[fDCIndex].Font.spec.angle * cPIdiv180;
      acos := cos(a);
      asin := sin(a);
      xs := 0;
      ys := 0;
      fCanvas.SetTextMatrix(acos, asin, -asin, acos,
        fCanvas.I2X(posi.X - round(w * acos + h * asin)),
        fCanvas.I2Y(posi.Y - round(h * acos - w * asin)));
    end
    else if ((fDC[fDCIndex].WorldTransform.eM11 = fDC[fDCIndex].WorldTransform.eM22) and
             (fDC[fDCIndex].WorldTransform.eM12 = -fDC[fDCIndex].WorldTransform.eM21) and
             // a pure positive uniform scaling is no rotation: default branch below
             not ((fDC[fDCIndex].WorldTransform.eM12 = 0) and
                  (fDC[fDCIndex].WorldTransform.eM11 > 0)) and
             // the angle by ArcTan2: ArcCos(eM11) fails for a scaled rotation
             not SameValue(ArcTan2(fDC[fDCIndex].WorldTransform.eM12,
               fDC[fDCIndex].WorldTransform.eM11), 0, 0.0001)) or
            // both factors negative, equal or not: a turn by 180 degrees
            ((fDC[fDCIndex].WorldTransform.eM12 = 0) and
             (fDC[fDCIndex].WorldTransform.eM21 = 0) and
             (fDC[fDCIndex].WorldTransform.eM11 < 0) and
             (fDC[fDCIndex].WorldTransform.eM22 < 0)) then
    begin
      xs := 0;
      ys := 0;
      // GDI's Y goes down, PDF's up: negating all four terms was right at
      // 90 and 270 degrees only
      if fDC[fDCIndex].WorldTransform.eM12 = 0 then
        // both factors negative: the canvas maps them and the move, the font
        // size has the scale - the turn by 180 degrees only, from the
        // aligned start as DrawLine draws from it
        fCanvas.SetTextMatrix(-1, 0, 0, -1, fCanvas.S2X(posi.X - w),
          fCanvas.S2Y(posi.Y - h))
      else
        fCanvas.SetTextMatrix(fDC[fDCIndex].WorldTransform.eM11,
          -fDC[fDCIndex].WorldTransform.eM12, -fDC[fDCIndex].WorldTransform.eM21,
          fDC[fDCIndex].WorldTransform.eM22,
          fCanvas.S2X(posi.X * fDC[fDCIndex].WorldTransform.eM11 +
            posi.Y * fDC[fDCIndex].WorldTransform.eM21 + fDC[fDCIndex].WorldTransform.eDx),
          fCanvas.S2Y(posi.X * fDC[fDCIndex].WorldTransform.eM12 +
            posi.Y * fDC[fDCIndex].WorldTransform.eM22 + fDC[fDCIndex].WorldTransform.eDy));
    end
    else
    begin
      acos := 0;
      asin := 0;
      if fCanvas.fViewSize.cx > 0 then
        xs := posi.X - w   // zero point left
      else
        xs := posi.X + w;  // right
      if fCanvas.fViewSize.cy > 0 then
        ys := posi.Y - h   // zero point beyond
      else
        ys := posi.Y + h;  // above
      fCanvas.MoveTextPoint(fCanvas.S2X(xs), fCanvas.S2Y(ys));
    end;
    if (R.emrtext.fOptions and ETO_GLYPH_INDEX) <> 0 then
      fCanvas.ShowGlyph(pointer(tmp), n)
    else if po = tpExactTextCharacterPositining then
    begin
      cur := 0;
      tmp2[1] := #0;
      repeat
        tmp2[0] := tmp[cur];
        fCanvas.ShowText(@tmp2, false);
        if integer(cur) = n - 1 then
          break;
        xs := xs + dx^[integer(cur) * stride];
        fCanvas.EndText;
        fCanvas.BeginText;
        fCanvas.MoveTextPoint(fCanvas.S2X(xs), fCanvas.S2Y(ys));
        inc(cur);
      until false;
    end
    else
      fCanvas.ShowText(pointer(tmp));
    fCanvas.EndText;
    // handle underline or strike out styles (direct draw PDF lines on canvas)
    if fDC[fDCIndex].Font.LogFont.lfUnderline <> 0 then
      DrawLine(posi, ss / (fScaleY * 8));
    if fDC[fDCIndex].Font.LogFont.lfStrikeOut <> 0 then
      DrawLine(posi, -ss / (fScaleY * 4));
    // end any pending clipped TextRect() region
    if clipped then
    begin
      fCanvas.GRestore;
      GStateRestored; // the pen of an underline too
    end;
    // restore previous text justification (after GRestore if clipped)
    case po of
      tpSetTextJustification:
        if nspace > 0 then
          fCanvas.SetWordSpace(0);
      tpKerningFromAveragePosition:
        if hscale <> 100 then
          fCanvas.SetHorizontalScaling(100); // reset horizontal scaling
    end;
    if (fDC[fDCIndex].Font.align and TA_UPDATECP) = TA_UPDATECP then
    begin
      fDC[fDCIndex].position.X := posi.X + trunc(ww);
      fDC[fDCIndex].position.Y := posi.Y;
    end;
    if inpath and
       (fCanvas.fContents <> nil) then
    begin
      // the text ends the figure: the next line starts at the position
      PathIn;
      fCanvas.MoveToI(fDC[fDCIndex].position.X, fDC[fDCIndex].position.Y);
      PathOut;
    end;
  end;
end;

procedure TPdfEnum.PathTextOut(var R: TEMRExtTextOut);
var
  saved: TPdfStream;
  hs: single;
begin
  if R.emrtext.nChars = 0 then
    exit; // no text: nothing for the path
  saved := fCanvas.fContents;
  if R.emrtext.fOptions and ETO_CLIPPED = 0 then
    fCanvas.fContents := fPathText
  else
    fCanvas.fContents := nil; // GDI adds nothing of it to the path
  fCanvas.GSave; // the page's text state stays, for the text after the path
  try
    // painted later, after other text maybe: its own Tf, Tc, Tw and Tz
    fCanvas.fFontReselect := true;
    hs := fCanvas.fPage.HorizontalScaling;
    if hs = 0 then
      hs := 100; // no Tz written yet: the default of PDF
    if fCanvas.fContents <> nil then
      fCanvas.fContents.Writer.AddWithSpace(fCanvas.fPage.CharSpace).
        Add('Tc'#10).AddWithSpace(fCanvas.fPage.WordSpace).Add('Tw'#10).
        Add(hs).Add(' Tz'#10);
    TextOut(R);
  finally
    fCanvas.GRestore;
    fCanvas.fContents := saved;
  end;
end;

{$endif USE_METAFILE}


end.
