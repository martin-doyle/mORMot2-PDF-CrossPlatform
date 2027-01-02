/// Cross-Platform PDF File Generation
// - this unit is a part of the Open Source Synopse mORMot framework 2,
// licensed under a MPL/GPL/LGPL three license - see LICENSE.md
unit mormot.pdf;

{
  *****************************************************************************

    High Performance Cross-Platform PDF Engine
    - Shared types and functions
    - Internal classes mapping PDF objects
    - TPdfDocument TPdfPage main rendering classes
    - TPdfFontMeasurer Document-Independent Text Metrics
    (platform backends: GDI on Windows, FreeType and HarfBuzz on POSIX;
    TBitmap/TGraphic images and TPdfDocumentGdi: mormot.pdf.canvas)

  *****************************************************************************
}


interface

{$I mormot.defines.inc}

{$I mormot.pdf.defines.inc} // USE_PDFSECURITY, USE_UNISCRIBE, USE_METAFILE...

uses
  {$ifdef OSWINDOWS}
  windows,
  mormot.lib.uniscribe,  // registers the GDI services via RegisterFontPlatform()
  {$else}
  mormot.lib.freetype,   // registers the FreeType2 services via RegisterFontPlatform()
  mormot.lib.harfbuzz,   // FontShaper / FontSubsetter when libharfbuzz(-subset) loads
  {$endif OSWINDOWS}
  mormot.lib.core,       // font interfaces, set by the backends above
  sysutils,
  types,
  classes,
  variants,
  math,
  {$ifdef USE_PDFSECURITY}
  mormot.crypt.core,
  mormot.crypt.other, // for deprecated RC4
  {$endif USE_PDFSECURITY}
  mormot.core.base,
  mormot.core.os,
  mormot.lib.z,
  mormot.core.unicode,
  mormot.core.text,
  mormot.core.datetime,
  mormot.core.buffers,
  mormot.core.data,
  contnrs;  // TObjectList (for fStructElems)



{ ************ Shared types and functions }

const
  /// PDF standard Type 1 font names - supported by all PDF readers without embedding
  // - use with TPdfDocument.StandardFontsReplace := true
  PDF_FONT_STD_SANS  = 'Helvetica';
  PDF_FONT_STD_SERIF = 'Times';
  PDF_FONT_STD_MONO  = 'Courier';

  /// platform TrueType font names - for embedding, and for tagged output
  // - Calibri/Cambria/Consolas on Windows, Trebuchet MS/Georgia/Andale Mono
  // on macOS, Liberation Sans/Serif/Mono on Linux, the /system/fonts faces
  // Roboto/Noto Serif/Droid Sans Mono on Android
  PDF_FONT_TTF_SANS  = {$ifdef OSWINDOWS}'Calibri'{$else}{$ifdef OSDARWIN}'Trebuchet MS'{$else}{$ifdef OSANDROID}'Roboto'{$else}'Liberation Sans'{$endif}{$endif}{$endif};
  PDF_FONT_TTF_SERIF = {$ifdef OSWINDOWS}'Cambria'{$else}{$ifdef OSDARWIN}'Georgia'{$else}{$ifdef OSANDROID}'Noto Serif'{$else}'Liberation Serif'{$endif}{$endif}{$endif};
  PDF_FONT_TTF_MONO  = {$ifdef OSWINDOWS}'Consolas'{$else}{$ifdef OSDARWIN}'Andale Mono'{$else}{$ifdef OSANDROID}'Droid Sans Mono'{$else}'Liberation Mono'{$endif}{$endif}{$endif};

/// font names matching the embedding mode
// - Embedded=true: the platform TrueType fonts (PDF_FONT_TTF_*)
// - Embedded=false: the PDF standard Type1 fonts (PDF_FONT_STD_*)
procedure GetPdfFonts(Embedded: boolean;
  out SansFont, SerifFont, MonoFont: string);

type
  /// PDF file format version written to the %PDF-1.x header
  // - pdf13 (default) through pdf17 (ISO 32000-1)
  TPdfFileFormat = (pdf13, pdf14, pdf15, pdf16, pdf17);

  /// structure role for Tagged PDF (ISO 32000-1 14) accessibility tags
  // - psrDocument=0; psrH1..psrH6=1..6; psrP=7; psrSpan=8
  // - psrFigure=9 for image/graphic elements
  // - psrTable=10, psrTR=11, psrTH=12, psrTD=13 for table structure
  // - psrL=14, psrLI=15, psrLbl=16, psrLBody=17 for list structure
  // - psrTHead=18, psrTBody=19, psrTFoot=20 group the rows of a table
  // (ISO 32000-1 14.8.4.3.4): a totals row in a TFoot is told apart from the
  // data rows by assistive technology
  // - psrTHRow=21 is a TH which heads its row (/Scope /Row), e.g. the label
  // of a totals row; psrTH heads its column
  // - psrLink=22 holds the text of a link and, as an object reference, the
  // link annotation created while it is open (PDF/UA-1 7.18.5)
  // - TPdfStructRole(Level) for heading Level 1..6 gives psrH1..psrH6
  // - new roles are appended at the end: TPdfStructRole(Level) and the
  // dckBeginTR logic in mormot.pdf.report depend on the existing ordinals
  TPdfStructRole = (psrDocument, psrH1, psrH2, psrH3, psrH4, psrH5, psrH6,
                    psrP, psrSpan,
                    psrFigure,
                    psrTable, psrTR, psrTH, psrTD,
                    psrL, psrLI, psrLbl, psrLBody,
                    psrTHead, psrTBody, psrTFoot,
                    psrTHRow,
                    psrLink);

  /// the PDF library uses internaly AnsiString text encoding
  // - the corresponding charset/codepage is the current system charset, or
  // the one supplied as a parameter to TPdfDocument.Create
  PdfString = RawByteString;

  /// a PDF date, encoded as 'D:20100414113241'
  TPdfDate = PdfString;

{$ifndef OSWINDOWS}

const
  /// Windows charset/font constants - defined here for cross-platform compilation
  ANSI_CHARSET         = 0;
  DEFAULT_CHARSET      = 1;
  SYMBOL_CHARSET       = 2;
  FW_NORMAL            = 400;
  FW_SEMIBOLD          = 600;
  FW_BOLD              = 700;
  TMPF_FIXED_PITCH     = 1;

{$endif OSWINDOWS}

{$ifdef FPC}

{ some FPC/Delphi LCL/VCL compatibility definitions }

type
  /// the VCL TPoint and TRect - FPC wrappers are just pointless and confusing here
  {$ifdef OSWINDOWS}
  TPoint = TPOINTL;
  PPoint = PPOINTL;
  {$else}
  TPoint = packed record
    X, Y: integer;
  end;
  PPoint = ^TPoint;
  {$endif OSWINDOWS}
  TRect = packed record
    case integer of
      0: (Left, Top, Right, Bottom: integer);
      1: (TopLeft, BottomRight: TPoint);
      2: (Rect: types.TRect);
  end;
  PRect = ^TRect;

/// a TRect from its four coordinates, as the VCL Rect() function
function Rect(ALeft, ATop, ARight, ABottom: integer): TRect;
  {$ifdef HASINLINE} inline; {$endif}

/// a TPoint from its two coordinates, as the VCL Point() function
function Point(X, Y: integer): TPoint;
  {$ifdef HASINLINE} inline; {$endif}

{$endif FPC}

type
  /// a PDF coordinates rectangle
  TPdfRect = record
    Left, Top, Right, Bottom: single;
  end;

  PPdfRect = ^TPdfRect;

  /// a PDF coordinates box
  TPdfBox = record
    Left, Top, Width, Height: single;
  end;

  PPdfBox = ^TPdfBox;

  /// the PDF/A level
  // - pdfa3U (ISO 19005-3 level U: every text maps to Unicode) comes last so
  // that the ordinal values of the older members stay what they were
  TPdfALevel = (
    pdfaNone,
    pdfa1A,
    pdfa1B,
    pdfa2A,
    pdfa2B,
    pdfa3A,
    pdfa3B,
    pdfa3U);

  /// PDF exception, raised when an invalid value is given to a constructor
  EPdfInvalidValue = class(ESynException);

  /// PDF exception, raised when an invalid operation is triggered
  EPdfInvalidOperation = class(ESynException);

  /// Page mode determines how the document should appear when opened
  // - pmUseAttachments (PDF 1.6) opens the attachments panel, e.g. for the
  // invoice XML of a ZUGFeRD / Factur-X file; it raises FileFormat to pdf16
  TPdfPageMode = (
    pmUseNone,
    pmUseOutlines,
    pmUseThumbs,
    pmFullScreen,
    pmUseAttachments);

  /// Line cap style specifies the shape to be used at the ends of open
  // subpaths when they are stroked
  TLineCapStyle = (
    lcButt_End,
    lcRound_End,
    lcProjectingSquareEnd);

  /// The line join style specifies the shape to be used at the corners of paths
  // that are stroked
  TLineJoinStyle = (
    ljMiterJoin,
    ljRoundJoin,
    ljBevelJoin);

  /// PDF text paragraph alignment
  TPdfAlignment = (
    paLeftJustify,
    paRightJustify,
    paCenter);

  /// PDF gradient direction
  TGradientDirection = (
    gdHorizontal,
    gdVertical);

  /// allowed types for PDF objects (i.e. TPdfObject)
  TPdfObjectType = (
    otDirectObject,
    otIndirectObject,
    otVirtualObject);

  /// The text rendering mode determines whether text is stroked, filled, or used
  // as a clipping path
  TTextRenderingMode = (
    trFill,
    trStroke,
    trFillThenStroke,
    trInvisible,
    trFillClipping,
    trStrokeClipping,
    trFillStrokeClipping,
    trClipping);

  /// The annotation types determines the valid annotation subtype of TPdfDoc
  TPdfAnnotationSubType = (
    asTextNotes,
    asLink);

  /// The border style of an annotation
  TPdfAnnotationBorder = (
    abSolid,
    abDashed,
    abBeveled,
    abInset,
    abUnderline);

  /// Destination Type determines default user space coordinate system of
  // Explicit destinations
  TPdfDestinationType = (
    dtXYZ,
    dtFit,
    dtFitH,
    dtFitV,
    dtFitR,
    dtFitB,
    dtFitBH,
    dtFitBV);

  /// The page layout to be used when the document is opened
  TPdfPageLayout = (
    plSinglePage,
    plOneColumn,
    plTwoColumnLeft,
    plTwoColumnRight);

  /// Viewer preferences specifying how the reader User Interface must start
  // - vpEnforcePrintScaling will set the file version to be PDF 1.6
  // - vpDisplayDocTitle shows the document title instead of the file name in
  // the window title bar, as PDF/UA-1 requires: Tagged=true sets it
  TPdfViewerPreference = (
    vpHideToolbar,
    vpHideMenubar,
    vpHideWindowUI,
    vpFitWindow,
    vpCenterWindow,
    vpEnforcePrintScaling,
    vpDisplayDocTitle);

  /// set of Viewer preferences
  TPdfViewerPreferences = set of TPdfViewerPreference;

  /// available known paper size (psA4 is the default on TPdfDocument creation)
  TPdfPaperSize = (
    psA4,
    psA5,
    psA3,
    psA2,
    psA1,
    psA0,
    psLetter,
    psLegal,
    psUserDefined);

  /// define if streams must be compressed
  TPdfCompressionMethod = (
    cmNone,
    cmFlateDecode);

  /// the available PDF color range
  TPdfColor = -$7FFFFFFF - 1..$7FFFFFFF;

  /// the PDF color, as expressed in RGB terms
  // - maps COLORREF / TColorRef as used e.g. under windows
  TPdfColorRGB = cardinal;

  /// the recognized families of the Standard 14 Fonts
  TPdfFontStandard = (
    pfsTimes,
    pfsHelvetica,
    pfsCourier);

  /// numerical ID for every XObject
  TXObjectID = integer;

  /// is used to define how TMetaFile text positioning is rendered
  // - tpSetTextJustification will handle efficiently the fact that TMetaFileCanvas
  // used SetTextJustification() API calls to justify text: it will converted
  // to SetWordSpace() pdf rendering
  // - tpExactTextCharacterPositining will use the individual glyph positioning
  // information as specified within the TMetaFile content: resulting pdf size
  // will be bigger, but font kerning will be rendered as expected
  // - tpKerningFromAveragePosition will use global font kerning via
  // SetHorizontalScaling() pdf rendering
  TPdfCanvasRenderMetaFileTextPositioning = (
    tpKerningFromAveragePosition,
    tpSetTextJustification,
    tpExactTextCharacterPositining);

  /// is used to define how TMetaFile text is clipped
  // - by default, the text of a record with ETO_CLIPPED is clipped to its
  // rectangle (TEMRText.rcl), other text is not clipped
  // - you could set tcClipExplicit to clip other text to the record's rclBounds
  // - or tcAlwaysClip to clip it to the current clipping region (if any)
  // - finally, tcNeverClip would disable whole text clipping process, which
  // has been reported to be preferred e.g. on Wine
  TPdfCanvasRenderMetaFileTextClipping = (
    tcClipReference,
    tcClipExplicit,
    tcAlwaysClip,
    tcNeverClip);

  /// is used to define the TMetaFile kind of arc to be drawn
  TPdfCanvasArcType = (
    acArc,
    acArcTo,
    acArcAngle,
    acPie,
    acChoord);

  /// potential font styles
  TPdfFontStyle = (
    pfsBold,
    pfsItalic,
    pfsUnderline,
    pfsStrikeOut);

  /// set of font styles
  TPdfFontStyles = set of TPdfFontStyle;

  /// defines the data stored inside a EMR_GDICOMMENT message
  // - pgcOutline can be used to add an outline at the current position (i.e.
  // the last Y parameter of a Move): the text is the associated title, UTF-8 encoded
  // and the outline tree is created from the number of leading spaces in the title
  // - pgcBookmark will create a destination at the current position (i.e.
  // the last Y parameter of a Move), with some text supplied as bookmark name
  // - pgcLink/pgcLinkNoBorder will create a asLink annotation, expecting the data
  // to be filled with TRect inclusive-inclusive bounding rectangle coordinates,
  // followed by the corresponding bookmark name
  // - pgcJpegDirect will include a JPEG image directly from its file content
  // - pgcBeginMarkContent/pgcEndMarkContent will map
  // BeginMarkedContent/EndMarkedContent sections
  // - use the GdiComment*() functions to append the corresponding
  // EMR_GDICOMMENT message to a metafile content
  TPdfGdiComment = (
    pgcOutline,
    pgcBookmark,
    pgcLink,
    pgcLinkNoBorder,
    pgcJpegDirect,
    pgcBeginMarkContent,
    pgcEndMarkContent);

{$ifdef USE_PDFSECURITY}

  /// the available encryption levels
  // - RC4 40-bit and RC4 128-bit correspond to PDF 1.3 and PDF 1.4 formats
  // - elAES_128 uses AES-128-CBC (PDF 1.6, Standard Security Handler R=4)
  // - elAES_256 uses AES-256-CBC (ISO 32000-2, Standard Security Handler R=6),
  // written as PDF 1.7 with the Adobe extension level 8
  // - for RC4 and AES-128, passwords are restricted to 32 Latin-1 characters;
  // for AES-256 they are UTF-8, cut at 127 bytes
  TPdfEncryptionLevel = (
    elNone,
    elRC4_40,
    elRC4_128,
    elAES_128,
    elAES_256);

  /// PDF can encode various restrictions on document operations which can be
  // granted or denied individually (some settings depend on others, though):
  // - Printing: If printing is not allowed, the print button in Acrobat will be
  // disabled. Acrobat supports a distinction between high-resolution and
  // low-resolution printing. Low-resolution printing generates a bitmapped
  // image of the page which is suitable only for personal use, but prevents
  // high-quality reproduction and re-distilling. Note that bitmap printing
  // not only results in low output quality, but will also considerably slow
  // down the printing process.
  // - General Editing: If this is disabled, any document modification is
  // prohibited. Content extraction and printing are allowed.
  // - Content Copying and Extraction: If this is disabled, selecting document
  // contents and copying it to the clipboard for repurposing the contents is
  // prohibited. The accessibility interface also is disabled. If you need to
  // search such documents with Acrobat you must select the Certified Plugins
  // Only preference in Acrobat.
  // - Authoring Comments and Form Fields: If this is disabled, adding,
  // modifying, or deleting comments and form fields is prohibited. Form field
  // filling is allowed.
  // - Form Field Fill-in or Signing: If this is enabled, users can sign and
  // fill in forms, but not create form fields.
  // - Document Assembly: If this is disabled, inserting, deleting or rotating
  // pages, or creating bookmarks and thumbnails is prohibited.
  TPdfEncryptionPermission = (
    epPrinting,
    epGeneralEditing,
    epContentCopy,
    epAuthoringComment,
    epFillingForms,
    epContentExtraction,
    epDocumentAssembly,
    epPrintingHighResolution);

  /// set of restrictions on PDF document operations
  // - to be used as parameter for TPdfEncryption.New() class method
  // - see PDF_PERMISSION_ALL, PDF_PERMISSION_NOMODIF, PDF_PERSMISSION_NOPRINT,
  // PDF_PERMISSION_NOCOPY and PDF_PERMISSION_NOCOPYNORPRINT constants
  TPdfEncryptionPermissions = set of TPdfEncryptionPermission;

const
  /// allow all actions for a pdf encrypted file
  // - to be used as parameter for TPdfEncryption.New() class method
  PDF_PERMISSION_ALL: TPdfEncryptionPermissions =
    [low(TPdfEncryptionPermission)..high(TPdfEncryptionPermission)];

  /// disable modification and annotation of a pdf encrypted file
  // - to be used as parameter for TPdfEncryption.New() class method
  PDF_PERMISSION_NOMODIF: TPdfEncryptionPermissions = [
    epPrinting,
    epContentCopy,
    epPrintingHighResolution,
    epFillingForms,
    epContentExtraction,
    epDocumentAssembly];

  /// disable printing for a pdf encrypted file
  // - to be used as parameter for TPdfEncryption.New() class method
  PDF_PERSMISSION_NOPRINT: TPdfEncryptionPermissions = [
    epGeneralEditing,
    epContentCopy,
    epAuthoringComment,
    epContentExtraction,
    epDocumentAssembly];

  /// disable content extraction or copy for a pdf encrypted file
  // - to be used as parameter for TPdfEncryption.New() class method
  PDF_PERMISSION_NOCOPY: TPdfEncryptionPermissions = [
    epPrinting,
    epAuthoringComment,
    epPrintingHighResolution,
    epFillingForms];

  /// disable printing and content extraction or copy for a pdf encrypted file
  // - to be used as parameter for TPdfEncryption.New() class method
  PDF_PERMISSION_NOCOPYNORPRINT: TPdfEncryptionPermissions = [];

{$endif USE_PDFSECURITY}

const
  /// used for an used xref entry
  PDF_IN_USE_ENTRY = 'n';
  /// used for an unused (free) xref entry, e.g. the root entry
  PDF_FREE_ENTRY = 'f';
  /// used e.g. for the root xref entry
  PDF_MAX_GENERATION_NUM = 65535;
  PDF_ENTRY_CLOSED = 0;
  PDF_ENTRY_OPENED = 1;

  /// the Carriage Return and Line Feed values used in the PDF file generation
  // - expect #13 and #10 under Windows, but #10 (e.g. only Line Feed) is enough
  // for the PDF standard, and will create somewhat smaller PDF files
  CRLF = #10;

  /// the "pure/posix" Line Feed value
  LF = #10;

  /// range of the horizontal scaling, in percent - TPdfPage clips to it
  PDF_MIN_HORIZONTALSCALING = 10;
  PDF_MAX_HORIZONTALSCALING = 300;

  /// upper bound of the word spacing - not checked
  PDF_MAX_WORDSPACE = 300;

  /// range of the character spacing - TPdfPage raises outside it
  PDF_MIN_CHARSPACE = -30;
  PDF_MAX_CHARSPACE = 300;

  /// upper bound of a font size, in points - TPdfPage raises above it
  PDF_MAX_FONTSIZE  = 2000;

  /// upper bound of the zoom factor of a TPdfDestination
  PDF_MAX_ZOOMSIZE  = 10;

  /// upper bound of the text leading - TPdfPage raises above it
  PDF_MAX_LEADING   = 300;

  /// list of common fonts available by default since Windows 2000
  // - to not embedd these fonts in the PDF document, and save some KB,
  // just use the EmbeddedTtfIgnore property of TPdfDocument/TPdfDocumentGdi:
  // !   PdfDocument.EmbeddedTtfIgnore.Text := MSWINDOWS_DEFAULT_FONTS;
  // - note that this is useful only if the EmbeddedTtf property was set to true
  MSWINDOWS_DEFAULT_FONTS: RawUtf8 =
    'Arial'#13#10#13#10 +
    'Courier New'#13#10 +
    'Georgia'#13#10 +
    'Impact'#13#10 +
    'Lucida Console'#13#10 +
    'Roman'#13#10 +
    'Symbol'#13#10 +
    'Tahoma'#13#10 +
    'Times New Roman'#13#10 +
    'Trebuchet'#13#10 +
    'Verdana'#13#10 +
    'WingDings';


/// this function returns true if the supplied text contain any MBCS character
// - typical call must check first if MBCS is currently enabled
// ! if SysLocale.FarEast and _HasMultiByteString(pointer(Text)) then ...
function HasMultiByteString(Value: PAnsiChar): boolean;

/// convert an unsigned integer into a PdfString text
function UInt32ToPdfString(Value: cardinal): PdfString;
  {$ifdef HASINLINE} inline; {$endif}

/// convert a date, into PDF string format, i.e. as 'D:20100414113241Z'
function DateTimeToPdfDate(ADate: TDateTime): TPdfDate;

/// decode PDF date, encoded as 'D:20100414113241'
function PdfDateToDateTime(const AText: TPdfDate; out AValue: TDateTime): boolean;

/// wrapper to create a temporary PDF coordinates rectangle
function PdfRect(Left, Top, Right, Bottom: single): TPdfRect; overload;
  {$ifdef HASINLINE} inline;{$endif}

/// wrapper to create a temporary PDF coordinates rectangle
function PdfRect(const Box: TPdfBox): TPdfRect; overload;
  {$ifdef HASINLINE} inline;{$endif}

/// wrapper to create a temporary PDF box
function PdfBox(Left, Top, Width, Height: single): TPdfBox;
  {$ifdef HASINLINE} inline;{$endif}

/// reverse char orders for every hebrew and arabic words
// - just reverse all the UTF-16 codepoints in the supplied buffer
procedure L2R(W: PWideChar; L: PtrInt);

/// convert some millimeters dimension to internal PDF twips value
function PdfCoord(MM: single): integer;
  {$ifdef HASINLINE} inline;{$endif}

/// true when this platform can subset a face and keep its glyph IDs
// - a subset that renumbers glyphs would break Identity-H and the /ToUnicode
// round-trip, so tagged output only subsets where this returns true:
// a FontSubsetter is registered - hb-subset on POSIX, CreateFontPackage with
// a glyph keep list on Windows; elsewhere the whole face is embedded
function PdfCanSubsetRetainingGids: boolean;

type
  /// how the outlines of a font face are programmed, as PdfCffParse reads it
  // - pcNone: no 'CFF ' table - a glyf face, or no face at all
  // - pcNameKeyed: a CFF font of named glyphs, e.g. a Latin OTF
  // - pcCidKeyed: a CFF CIDFont, whose Top DICT begins with ROS - the CJK OTF
  // faces of macOS and Linux
  // - pcInvalid: a 'CFF ' table this reader refuses: malformed, or a feature
  // it does not handle, e.g. a ROS string that is a CFF standard string
  TPdfCffKind = (
    pcNone,
    pcNameKeyed,
    pcCidKeyed,
    pcInvalid);

  /// what PdfCffParse reads from a 'CFF ' table
  TPdfCffInfo = record
    /// the kind of the table
    Kind: TPdfCffKind;
    /// the number of glyphs, from the CharStrings INDEX
    GlyphCount: integer;
    /// the name of the font, from the Name INDEX - the CIDFontName of a
    // CID-keyed font, which /BaseFont and /FontName follow (ISO 32000-1
    // tables 117 and 122)
    FontName: RawUtf8;
    /// the Registry and Ordering strings of the ROS - CID-keyed only
    Registry, Ordering: RawUtf8;
    /// the Supplement of the ROS - CID-keyed only
    Supplement: integer;
    /// the CID of each glyph index, GlyphCount entries - CID-keyed only
    // - the codes of a CIDFontType0 are CIDs (ISO 32000-1 9.7.4.2)
    Cid: TWordDynArray;
  end;

/// read the kind, the ROS and the charset of a bare 'CFF ' table
// - bounded: each offset and count is checked against Len, so a malformed
// table gives pcInvalid and nothing outside Data is read
// - returns Info.Kind; Len = 0 gives pcNone
function PdfCffParse(Data: PAnsiChar; Len: PtrInt;
  out Info: TPdfCffInfo): TPdfCffKind;

/// read the 'CFF ' table of a face with PdfCffParse
// - pcNone when the face has no such table
function PdfFaceCffInfo(const Face: IFontFace; out Info: TPdfCffInfo): TPdfCffKind;



{ ************ Internal classes mapping PDF objects }

type
  TPdfObject = class;
  TPdfCanvas = class;
  TPdfFont = class;
  TPdfFontTrueType = class;
  TPdfDocument = class;
  TPdfImage = class;

  /// how the raw pixels of a TPdfImagePixels are laid out
  // - ipfBgr24 and ipfBgrx32 are the rows of a Windows DIB or of a VCL/LCL
  // TBitmap.ScanLine[]; the x byte of ipfBgrx32 is skipped, not taken as
  // alpha (no /SMask is written)
  TPdfImagePixelFormat = (
    ipfRgb24,
    ipfBgr24,
    ipfBgrx32,
    ipfIndexed8);

  /// raw pixels of an image, as TPdfImage.CreatePixels and
  // TPdfDocument.CreateOrGetImage take them - no VCL/LCL type involved
  TPdfImagePixels = record
    /// size of the image, in pixels
    Width, Height: integer;
    /// how each row is laid out
    Format: TPdfImagePixelFormat;
    /// the top row; row y starts at Data + y * Stride
    Data: pointer;
    /// distance between two rows in bytes, padding included
    // - negative for a bottom-up bitmap, whose top row is the last in memory
    Stride: PtrInt;
    /// readable bytes from the row lowest in memory, at least
    // (Height - 1) * Abs(Stride) plus the bytes of one row
    Size: PtrInt;
    /// the 256 colors of ipfIndexed8, as 768 bytes R, G, B
    Palette: RawByteString;
    /// the pixels of ColorKey are not painted (/Mask) - RGB formats only
    HasColorKey: boolean;
    /// the color HasColorKey leaves out, as $BBGGRR
    ColorKey: TPdfColorRGB;
  end;


{$ifdef USE_PDFSECURITY}

  /// abstract class to handle PDF security
  TPdfEncryption = class
  protected
    fLevel: TPdfEncryptionLevel;
    fFlags: integer;
    fInternalKey: TByteDynArray;
    fPermissions: TPdfEncryptionPermissions;
    fUserPassword: string;
    fOwnerPassword: string;
    fDoc: TPdfDocument;
    procedure EncodeBuffer(const BufIn; var BufOut; Count: cardinal); virtual; abstract;
  public
    /// initialize the internal structures with the proper classes
    // - do not call this method directly, but class function TPdfEncryption.New()
    constructor Create(aLevel: TPdfEncryptionLevel;
      aPermissions: TPdfEncryptionPermissions;
      const aUserPassword, aOwnerPassword: string); virtual;
    /// erase the file key
    destructor Destroy; override;
    /// prepare a specific document to be encrypted
    // - internally used by TPdfDocument.NewDoc method
    procedure AttachDocument(aDoc: TPdfDocument); virtual;
    /// returns the byte size of the encrypted output for a given input size
    // - default: returns InSize (RC4 is a stream cipher, same-length output)
    // - AES subclasses override to return 16 + (InSize div 16 + 1) * 16: the
    // IV, then PKCS#7 padding, a whole block when InSize is a multiple of 16
    function GetEncryptedSize(InSize: cardinal): cardinal; virtual;
    /// will create the expected TPdfEncryption instance, depending on aLevel
    // - to be called as parameter of TPdfDocument/TPdfDocumentGdi.Create()
    // - elRC4_40, elRC4_128, elAES_128 and elAES_256 levels are implemented
    // - for RC4 and AES-128, both passwords are expected to be ASCII-7
    // characters only; elAES_256 takes any text as UTF-8, but without the
    // SASLprep preparation of ISO 32000-2: beyond ASCII, give a password
    // already prepared by SASLprep (RFC 4013) for readers that apply it
    // - a password with an unpaired UTF-16 surrogate raises EPdfInvalidOperation
    // - aUserPassword will be asked at file opening: to be set to '' for not
    // blocking display, but optional permission
    // - aOwnerPassword shall not be '', and will be used internally to cypher
    // the pdf file content
    // - aPermissions can be either one of the PDF_PERMISSION_ALL /
    // PDF_PERMISSION_NOMODIF / PDF_PERSMISSION_NOPRINT / PDF_PERMISSION_NOCOPY /
    // PDF_PERMISSION_NOCOPYNORPRINT set of options
    // - typical use may be:
    // ! Doc := TPdfDocument.Create(false,0,pdfaNone,
    // !   TPdfEncryption.New(elRC4_40,'','toto',PDF_PERMISSION_NOMODIF));
    // ! Doc := TPdfDocument.Create(false,0,pdfaNone,
    // !   TPdfEncryption.New(elAES_128,'','toto',PDF_PERMISSION_NOCOPYNORPRINT));
    // ! Doc := TPdfDocument.Create(false,0,pdfaNone,
    // !   TPdfEncryption.New(elAES_256,'user','owner',PDF_PERMISSION_NOMODIF));
    class function New(aLevel: TPdfEncryptionLevel;
      const aUserPassword, aOwnerPassword: string;
      aPermissions: TPdfEncryptionPermissions): TPdfEncryption;
  end;

  /// internal 32 bytes buffer, used during encryption process
  TPdfBuffer32 = array[0..31] of byte;
  /// the 48 bytes of /U and /O of the AES-256 security handler
  TPdfBuffer48 = array[0..47] of byte;

  /// handle PDF security with RC4+MD5 scheme in 40-bit and 128-bit
  // - allowed aLevel parameters for Create() are only elRC4_40 and elRC4_128
  TPdfEncryptionRC4MD5 = class(TPdfEncryption)
  protected
    fLastObjectNumber: integer;
    fLastGenerationNumber: integer;
    fUserPass, fOwnerPass: TPdfBuffer32;
    fLastRC4Key: TRC4;
    procedure EncodeBuffer(const BufIn; var BufOut; Count: cardinal); override;
  public
    /// erase the key schedule of the last object, then the file key
    destructor Destroy; override;
    /// prepare a specific document to be encrypted
    // - will compute the internal keys
    procedure AttachDocument(aDoc: TPdfDocument); override;
  end;

  /// handle PDF security with AES-128-CBC (PDF 1.6, Standard Security Handler R=4)
  // - uses the same MD5-based key derivation as elRC4_128, but AES-128-CBC cipher
  // - output size is 16 (IV) + (input div 16 + 1)*16 bytes, 32 for an
  // empty input - use GetEncryptedSize()
  TPdfEncryptionAES128 = class(TPdfEncryption)
  protected
    fUserPass, fOwnerPass: TPdfBuffer32;
    procedure EncodeBuffer(const BufIn; var BufOut; Count: cardinal); override;
  public
    /// the size of InSize bytes once encrypted: the IV and the PKCS#7 blocks
    function GetEncryptedSize(InSize: cardinal): cardinal; override;
    /// derive the keys from the passwords, add /Encrypt to the trailer
    procedure AttachDocument(aDoc: TPdfDocument); override;
  end;

  /// handle PDF security with AES-256-CBC (ISO 32000-2, Standard Security
  // Handler R=6), written as PDF 1.7 with the Adobe extension level 8
  // - every string and stream is encrypted with the file key itself, after a
  // random IV, with PKCS#7 padding - use GetEncryptedSize()
  TPdfEncryptionAES256 = class(TPdfEncryption)
  protected
    fFileKey: THash256;
    fAes: TAesCbc;
    procedure EncodeBuffer(const BufIn; var BufOut; Count: cardinal); override;
    // ISO 32000-2 7.6.4.3.4 Algorithm 2.B: the hash of a password for R=6
    class procedure Hash2B(Pwd: pointer; PwdLen: integer; Salt, UserKey: pointer;
      UserKeyLen: integer; out Hash: THash256);
  public
    /// release the cipher and erase the file key
    destructor Destroy; override;
    /// the size of InSize bytes once encrypted: the IV and the PKCS#7 blocks
    function GetEncryptedSize(InSize: cardinal): cardinal; override;
    /// a random file key, wrapped by both passwords in /UE and /OE; add
    // /Encrypt to the trailer and the Adobe extension to the catalog
    procedure AttachDocument(aDoc: TPdfDocument); override;
  end;
{$endif USE_PDFSECURITY}

  /// buffered writer class, specialized for PDF encoding
  TPdfWrite = class
  protected
    fB, fBEnd, fBEnd4: PAnsiChar;
    fDestStream: TStream;
    // Int64: a stream may begin, or grow, past 2 GiB - Position raises then
    fDestStreamPosition: Int64;
    fAddGlyphFont: (fNone, fMain, fFallBack);
    // the glyph string is a TJ array: word spacing as adjustments
    fAddGlyphTJ: boolean;
    fDoc: TPdfDocument;
    fTmp: TTemp512;
    /// internal Ansi->Unicode conversion, using the CodePage used in Create()
    // - returned Dest.len is in WideChar count, not in bytes
    // - caller must release the returned memory via Dest.Done
    procedure ToWideChar(const Ansi: PdfString; out Dest: TSynTempBuffer);
    /// internal method shaping the text with FontShaper - Uniscribe on
    // Windows, HarfBuzz on Linux/macOS
    // - returns false if PW was not appended, i.e. the shaper left the whole
    // text to the simple path or gave runs this writer cannot draw
    function AddUnicodeHexTextShaped(PW: PWideChar; PWLen: integer;
      WinAnsiTtf: TPdfFontTrueType; NextLine: boolean; Canvas: TPdfCanvas): boolean;
    /// internal method writing one fskShaped run in the Unicode font of WinAnsiTtf
    procedure AddShapedRun(const Run: TFontShapedRun;
      WinAnsiTtf: TPdfFontTrueType; Canvas: TPdfCanvas);
    /// internal method drawing a part the font lacks glyphs for from the
    // fallback face, shaped again in its context - false if it cannot
    function AddShapedFallback(PW: PWideChar; PWLen: integer;
      const Run: TFontShapedRun; WinAnsiTtf: TPdfFontTrueType;
      Canvas: TPdfCanvas): boolean;
    /// internal method writing glyph indexes of Ttf in its Unicode font
    // - AddGlyphs() with the font of the glyphs given, not the current one
    procedure AddGlyphsOf(Ttf: TPdfFontTrueType; Glyphs: PWord;
      GlyphsCount: integer; Canvas: TPdfCanvas; AVisAttrsPtr: pointer);
    /// internal method NOT using the Windows Uniscribe API
    procedure AddUnicodeHexTextNoUniScribe(PW: PWideChar; Ttf: TPdfFontTrueType;
      NextLine: boolean; Canvas: TPdfCanvas);
    /// internal methods handling font fall-back
    procedure AddGlyphFromChar(Char: WideChar; Canvas: TPdfCanvas;
      Ttf: TPdfFontTrueType; NextLine: PBoolean);
    procedure AddGlyphFlush(Canvas: TPdfCanvas; Ttf: TPdfFontTrueType;
      NextLine: PBoolean);
  public
    /// create the buffered writer, for a specified destination stream
    constructor Create(Destination: TPdfDocument; DestStream: TStream);
    /// add a character to the buffer
    function Add(c: AnsiChar): TPdfWrite; overload;
      {$ifdef HASINLINE} inline;{$endif}
    /// add an integer numerical value to the buffer
    function Add(Value: integer): TPdfWrite; overload;
    /// add an integer numerical value to the buffer
    // - and append a trailing space
    function AddWithSpace(Value: integer): TPdfWrite; overload;
    /// add an integer numerical value to the buffer
    // - with a specified fixed number of digits (left filled by '0')
    function Add(Value, DigitCount: integer): TPdfWrite; overload;
    /// add a floating point numerical value to the buffer
    // - up to 2 decimals are written
    function Add(Value: double): TPdfWrite; overload;
    /// add a floating point numerical value to the buffer
    // - up to 2 decimals are written, together with a trailing space
    function AddWithSpace(Value: double): TPdfWrite; overload;
    /// add a floating point numerical value to the buffer
    // - this version handles a variable number of decimals, together with
    // a trailing space - this is used by ConcatToCTM e.g. or enhanced precision
    // - an exact 0 is written as '0', without decimals, by every compiler
    function AddWithSpace(Value: double; Decimals: cardinal): TPdfWrite; overload;
    /// direct raw write of some data
    // - no conversion is made
    function Add(Text: PAnsiChar; Len: PtrInt): TPdfWrite; overload;
    /// direct raw write of some data
    // - no conversion is made
    function Add(const Text: RawByteString): TPdfWrite; overload;
    /// direct raw write of some data
    // - conversion is forced to UTF-8 output from Text string encoding
    function AddS(const Text: string): TPdfWrite; overload;
    /// hexadecimal write of some row data
    // - row data is written as hexadecimal byte values, one by one
    function AddHex(const Bin: PdfString): TPdfWrite;
    /// add a word value, as Big-Endian 4 hexadecimal characters
    function AddHex4(aWordValue: cardinal): TPdfWrite;
    /// convert some text into unicode characters, then write it as as Big-Endian
    // 4 hexadecimal characters
    // - Ansi to Unicode conversion uses the CodePage set by Create() constructor
    function AddToUnicodeHex(const Text: PdfString): TPdfWrite;
    /// write some unicode text as as Big-Endian 4 hexadecimal characters
    // - never encrypted: for a string inside a content stream, which is
    // encrypted as a whole
    function AddUnicodeHex(PW: PWideChar; WideCharCount: integer): TPdfWrite;
    /// write a text string of an object as <FEFF...>: the BOM and the
    // UTF-16BE characters, encrypted together when the document is
    function AddUnicodeHexString(PW: PWideChar; WideCharCount: integer): TPdfWrite;
    /// convert some text into unicode characters, then write it as PDF Text
    // - Ansi to Unicode conversion uses the CodePage set by Create() constructor
    // - use (...) for all WinAnsi characters, or <..hexa..> for Unicode characters
    // - if NextLine is true, the first written PDF Text command is not Tj but '
    // - during the text process, corresponding TPdfTrueTypeFont properties are
    // updated (Unicode version created if necessary, indicate used glyphs for
    // further Font properties writing to the PDF file content...)
    // - if the current font is not true Type, all Unicode characters are
    // drawn as '?'
    function AddToUnicodeHexText(const Text: PdfString; NextLine: boolean;
      Canvas: TPdfCanvas): TPdfWrite;
    /// write some Unicode text, as PDF text
    // - incoming unicode text must end with a #0
    // - use (...) for all WinAnsi characters, or <..hexa..> for Unicode characters
    // - if NextLine is true, the first written PDF Text command is not Tj but '
    // - during the text process, corresponding TPdfTrueTypeFont properties are
    // updated (Unicode version created if necessary, indicate used glyphs for
    // further Font properties writing to the PDF file content...)
    // - if the current font is not true Type, all Unicode characters are
    // drawn as '?'
    function AddUnicodeHexText(PW: PWideChar; PWLen: integer; NextLine: boolean;
      Canvas: TPdfCanvas): TPdfWrite;
    /// write some Unicode text, encoded as Glyphs indexes, corresponding
    // to the current font
    function AddGlyphs(Glyphs: PWord; GlyphsCount: integer;
      Canvas: TPdfCanvas; AVisAttrsPtr: pointer = nil): TPdfWrite;
    /// add some WinAnsi text as PDF text
    // - used by TPdfText object
    // - will optionally encrypt the content
    function AddEscapeContent(const Text: RawByteString): TPdfWrite;
    /// add some WinAnsi text as PDF text
    // - used by TPdfText object
    function AddEscape(Text: PAnsiChar; TextLen: integer): TPdfWrite;
    /// add some WinAnsi text as PDF text
    // - used by TPdfCanvas.ShowText method for WinAnsi text
    function AddEscapeText(Text: PAnsiChar; Font: TPdfFont): TPdfWrite;
    /// add some PDF /property value
    function AddEscapeName(Text: PAnsiChar): TPdfWrite;
    /// add a PDF color, from its TPdfColorRGB RGB value
    function AddColorStr(Color: TPdfColorRGB): TPdfWrite;
    /// add a TBitmap.Scanline[] content into the stream
    procedure AddRGB(P: PAnsiChar; PInc, Count: integer);
    /// add an ISO 8601 encoded date time (e.g. '2010-06-16T15:06:59-07:00')
    function AddIso8601(DateTime: TDateTime): TPdfWrite;
    /// add an integer value as binary, specifying a storage size in bytes
    function AddIntegerBin(value: integer; bytesize: cardinal): TPdfWrite;
    /// append all TStream content using CopyFrom()
    function AddFrom(source: TStream): TPdfWrite;
  public
    /// flush the internal buffer to the destination stream
    procedure Save;
      {$ifdef HASINLINE}inline;{$endif}
    /// return the current position
    // - add the current internal buffer stream position to the destination
    // stream position
    // - raise EPdfInvalidOperation past 2 GiB: the offsets of the xref and
    // startxref are 32-bit, they would wrap to zero or negative values
    function Position: integer;
      {$ifdef HASINLINE}inline;{$endif}
    /// get the data written to the Writer as a PdfString
    // - this method could not use Save to flush the data, if all input was
    // inside the internal buffer (save some CPU and memory): so don't intend
    // the destination stream to be flushed after having called this method
    function ToPdfString: PdfString;
  end;

  /// object manager is a virtual class to manage instance of indirect PDF objects
  TPdfObjectMgr = class
  public
    /// register an indirect object, giving it its object number
    procedure AddObject(AObject: TPdfObject); virtual; abstract;
    /// the indirect object of this number, nil if there is none
    function GetObject(ObjectID: integer): TPdfObject; virtual; abstract;
  end;

  /// master class for most PDF objects declaration
  TPdfObject = class
  protected
    fObjectType: TPdfObjectType;
    fObjectNumber: integer;
    fGenerationNumber: integer;
    fSaveAtTheEnd: boolean;
    procedure InternalWriteTo(W: TPdfWrite); virtual;
    procedure SetObjectNumber(Value: integer);
    function SpaceNotNeeded: boolean; virtual;
  public
    /// create the PDF object instance
    constructor Create; virtual;
    /// Write object to specified stream
    // - If object is indirect object then write references to stream
    procedure WriteTo(var W: TPdfWrite);
    /// write indirect object to specified stream
    // - this method called by parent object
    procedure WriteValueTo(var W: TPdfWrite);
    /// low-level force the object to be saved now
    // - you should not use this low-level method, unless you want to force
    // the fSaveAtTheEnd internal flag to be set to force, so that
    // TPdfDocument.SaveToStreamDirectPageFlush would flush the object content
    procedure ForceSaveNow;
    /// the associated PDF Object Number
    // - If you set an object number higher than zero, the object is considered
    // as indirect. Otherwise, the object is considered as direct object.
    property ObjectNumber: integer
      read fObjectNumber write SetObjectNumber;
    /// the associated PDF Generation Number
    property GenerationNumber: integer
      read fGenerationNumber;
    /// the corresponding type of this PDF object
    property ObjectType: TPdfObjectType
      read fObjectType;
  end;

  /// a virtual PDF object, with an associated PDF Object Number
  TPdfVirtualObject = class(TPdfObject)
  public
    /// create the object with this object number
    constructor Create(AObjectId: integer); reintroduce;
  end;

  /// a PDF object, storing a boolean value
  TPdfBoolean = class(TPdfObject)
  protected
    fValue: boolean;
    procedure InternalWriteTo(W: TPdfWrite); override;
  public
    /// create the object with its value
    constructor Create(AValue: boolean); reintroduce;
    /// the stored value
    property Value: boolean
      read fValue write fValue;
  end;

  /// a PDF object, storing a NULL value
  TPdfNull = class(TPdfObject)
  protected
    procedure InternalWriteTo(W: TPdfWrite); override;
  end;

  /// a PDF object, storing a numerical (integer) value
  TPdfNumber = class(TPdfObject)
  protected
    fValue: integer;
    procedure InternalWriteTo(W: TPdfWrite); override;
  public
    /// create the object with its value
    constructor Create(AValue: integer); reintroduce;
    /// the stored value
    property Value: integer
      read fValue write fValue;
  end;

  /// a PDF object, storing a numerical (floating point) value
  TPdfReal = class(TPdfObject)
  protected
    fValue: double;
    procedure InternalWriteTo(W: TPdfWrite); override;
  public
    /// create the object with its value
    constructor Create(AValue: double); reintroduce;
    /// the stored value
    property Value: double
      read fValue write fValue;
  end;

  /// a PDF object, storing a textual value
  // - the value is specified as a PdfString
  // - this object is stored as '(escapedValue)'
  // - in case of MBCS, conversion is made into UTF-16 before writing, and
  // stored as '<FEFFHexUnicodeEncodedValue>' with an initial BOM_UTF16LE
  TPdfText = class(TPdfObject)
  protected
    fValue: RawByteString;
    procedure InternalWriteTo(W: TPdfWrite); override;
    function SpaceNotNeeded: boolean; override;
  public
    /// create the object with its value
    constructor Create(const AValue: RawByteString); reintroduce;
    /// the stored value
    property Value: RawByteString
      read fValue write fValue;
  end;

  /// a PDF object, storing a textual value
  // - the value is specified as an UTF-8 encoded string
  // - this object is stored as '(escapedValue)'
  // - a character beyond Latin-1, U+00A0 or U+00AD (which PDFDocEncoding
  // reads otherwise) makes it UTF-16BE: '<FEFFHexUnicodeEncodedValue>'
  TPdfTextUtf8 = class(TPdfObject)
  protected
    fValue: RawUtf8;
    procedure InternalWriteTo(W: TPdfWrite); override;
    function SpaceNotNeeded: boolean; override;
  public
    /// create the object with its value
    constructor Create(const AValue: RawUtf8); reintroduce;
    /// the stored value
    property Value: RawUtf8
      read fValue write fValue;
  end;

  /// a PDF object, storing a textual value
  // - the value is specified as a RTL string
  // - this object is stored as '(escapedValue)'
  // - written as TPdfTextUtf8: '<FEFFHexUnicodeEncodedValue>' beyond Latin-1
  // and for U+00A0 or U+00AD
  TPdfTextString = class(TPdfTextUtf8)
  protected
    function GetValue: string;
    procedure SetValue(const Value: string);
  public
    /// create the object with its value
    constructor Create(const AValue: string); reintroduce;
    /// the stored value, converted from and to UTF-8
    property Value: string
      read GetValue write SetValue;
  end;

  /// a PDF object, storing a raw PDF content
  // - this object is stored into the PDF stream as the defined Value
  TPdfRawText = class(TPdfText)
  protected
    function SpaceNotNeeded: boolean; override;
    procedure InternalWriteTo(W: TPdfWrite); override;
  end;

  /// a PDF object, storing a textual value with no encryption
  // - the value is specified as a memory buffer
  // - this object is stored as '(escapedValue)'
  TPdfClearText = class(TPdfText)
  protected
    procedure InternalWriteTo(W: TPdfWrite); override;
  public
    /// create the object with a copy of Len bytes at Buffer
    constructor Create(Buffer: pointer; Len: integer); reintroduce;
  end;

  /// a PDF object, storing a PDF name
  // - this object is stored as '/Value'
  TPdfName = class(TPdfText)
  protected
    procedure InternalWriteTo(W: TPdfWrite); override;
  public
    /// append the 'SUBSET+' prefix to the Value
    // - used e.g. to notify that a font is included as a subset
    function AppendPrefix: RawUtf8;
  end;

  /// used to store an array of PDF objects
  TPdfArray = class(TPdfObject)
  protected
    fArray: TSynList;
    fObjectMgr: TPdfObjectMgr;
    function GetItems(Index: integer): TPdfObject;
      {$ifdef HASINLINE}inline;{$endif}
    function GetItemCount: integer;
      {$ifdef HASINLINE}inline;{$endif}
    procedure InternalWriteTo(W: TPdfWrite); override;
    function SpaceNotNeeded: boolean; override;
    // AddItem without its search for AItem: for an item known to be new
    function AddNew(AItem: TPdfObject): integer;
  public
    /// create an array of PDF objects
    constructor Create(AObjectMgr: TPdfObjectMgr); reintroduce; overload;
    /// create an array of PDF objects, with some specified TPdfNumber values
    constructor Create(AObjectMgr: TPdfObjectMgr; const AArray: array of integer);
      reintroduce; overload;
    /// create an array of PDF objects, with some specified TPdfNumber values
    constructor Create(AObjectMgr: TPdfObjectMgr; AArray: PWordArray;
      AArrayCount: integer); reintroduce; overload;
    /// create an array of PDF objects, with some specified TPdfName values
    constructor CreateNames(AObjectMgr: TPdfObjectMgr;
      const AArray: array of PdfString); reintroduce; overload;
    /// create an array of PDF objects, with some specified TPdfReal values
    constructor CreateReals(AObjectMgr: TPdfObjectMgr;
      const AArray: array of double); reintroduce; overload;
    /// release the instance memory, and all embedded objects instances
    destructor Destroy; override;
    /// Add a PDF object to the array
    // - if AItem already exists, do nothing
    function AddItem(AItem: TPdfObject): integer;
    /// insert a PDF object to the array
    // - if AItem already exists, do nothing
    procedure InsertItem(Index: integer; AItem: TPdfObject);
    /// retrieve a TPdfName object stored in the array
    function FindName(const AName: PdfString): TPdfName;
    /// remove a specified TPdfName object stored in the array
    function RemoveName(const AName: PdfString): boolean;
    /// retrieve an object instance, stored in the array
    property Items[Index: integer]: TPdfObject
      read GetItems; default;
    /// retrieve the array size
    property ItemCount: integer
      read GetItemCount;
    /// the associated PDF Object Manager
    property ObjectMgr: TPdfObjectMgr
      read fObjectMgr;
    /// direct access to the internal TSynList instance
    // - not to be used normally
    property List: TSynList
      read fArray;
  end;

  /// PDF dictionary element definition
  TPdfDictionaryElement = class
  protected
    fKey: TPdfName;
    fValue: TPdfObject;
    fIsInternal: boolean;
    function GetKey: PdfString;
      {$ifdef HASINLINE}inline;{$endif}
  public
    /// create the corresponding Key / Value pair
    constructor Create(const AKey: PdfString; AValue: TPdfObject;
      AInternal: boolean = false);
    /// release the element instance, and both associated Key and Value
    destructor Destroy; override;
    /// the associated Key Name
    property Key: PdfString
      read GetKey;
    /// the associated Value stored in this element
    property Value: TPdfObject
      read fValue;
    /// if this element was created as internal, i.e. not to be saved to the PDF content
    property IsInternal: boolean
      read fIsInternal;
  end;

  /// a PDF Dictionary is used to manage Key / Value pairs
  TPdfDictionary = class(TPdfObject)
  protected
    fArray: TSynList;
    fObjectMgr: TPdfObjectMgr;
    function GetItems(Index: integer): TPdfDictionaryElement;
      {$ifdef HASINLINE}inline;{$endif}
    function GetItemCount: integer;
      {$ifdef HASINLINE}inline;{$endif}
    function GetTypeOf: PdfString;
    function SpaceNotNeeded: boolean; override;
    procedure DirectWriteto(W: TPdfWrite; Secondary: TPdfDictionary);
    procedure InternalWriteTo(W: TPdfWrite); override;
  public
    /// create the PDF dictionary
    constructor Create(AObjectMgr: TPdfObjectMgr); reintroduce;
    /// release the dictionay instance, and all associated elements
    destructor Destroy; override;
    /// fast find a value by its name
    function ValueByName(const AKey: PdfString): TPdfObject;
    /// fast find a boolean value by its name
    function PdfBooleanByName(const AKey: PdfString): TPdfBoolean;
      {$ifdef HASINLINE}inline;{$endif}
    /// fast find a numerical (integer) value by its name
    function PdfNumberByName(const AKey: PdfString): TPdfNumber;
      {$ifdef HASINLINE}inline;{$endif}
    /// fast find a textual value by its name
    function PdfTextByName(const AKey: PdfString): TPdfText;
      {$ifdef HASINLINE}inline;{$endif}
    /// fast find a textual value by its name
    // - return '' if not found, the TPdfText.Value otherwise
    function PdfTextValueByName(const AKey: PdfString): PdfString;
      {$ifdef HASINLINE}inline;{$endif}
    /// fast find a textual value by its name
    // - return '' if not found, the TPdfTextUtf8.Value otherwise
    function PdfTextUtf8ValueByName(const AKey: PdfString): RawUtf8;
      {$ifdef HASINLINE}inline;{$endif}
    /// fast find a textual value by its name
    // - return '' if not found, the TPdfTextString.Value otherwise
    function PdfTextStringValueByName(const AKey: PdfString): string;
      {$ifdef HASINLINE}inline;{$endif}
    /// fast find a numerical (floating-point) value by its name
    function PdfRealByName(const AKey: PdfString): TPdfReal;
      {$ifdef HASINLINE}inline;{$endif}
    /// fast find a name value by its name
    function PdfNameByName(const AKey: PdfString): TPdfName;
      {$ifdef HASINLINE}inline;{$endif}
    /// fast find a dictionary value by its name
    function PdfDictionaryByName(const AKey: PdfString): TPdfDictionary;
      {$ifdef HASINLINE}inline;{$endif}
    /// fast find an array value by its name
    function PdfArrayByName(const AKey: PdfString): TPdfArray;
      {$ifdef HASINLINE}inline;{$endif}
    /// add a specified Key / Value pair to the dictionary
    // - create PdfDictionaryElement with given key and value, and add it to list
    // - if the element exists, replace value of element by given value
    // - internal items are local to the framework, and not to be saved to the PDF content
    procedure AddItem(const AKey: PdfString; AValue: TPdfObject;
      AInternal: boolean = false); overload;
    /// add a specified Key / Value pair (of type TPdfName) to the dictionary
    procedure AddItem(const AKey, AValue: PdfString); overload;
      {$ifdef HASINLINE} inline;{$endif}
    /// add a specified Key / Value pair (of type TPdfNumber) to the dictionary
    procedure AddItem(const AKey: PdfString; AValue: integer); overload;
      {$ifdef HASINLINE} inline;{$endif}
    /// add a specified Key / Value pair (of type TPdfText) to the dictionary
    procedure AddItemText(const AKey, AValue: PdfString); overload;
      {$ifdef HASINLINE} inline;{$endif}
    /// add a specified Key / Value pair (of type TPdfTextUtf8) to the dictionary
    // - the value can be any UTF-8 encoded text: it will be written as
    // Unicode hexadecimal to the PDF stream, if necessary
    procedure AddItemTextUtf8(const AKey: PdfString; const AValue: RawUtf8); overload;
      {$ifdef HASINLINE} inline;{$endif}
    /// add a specified Key / Value pair (of type TPdfTextUtf8) to the dictionary
    // - the value is a RTL string: it will be written as
    // Unicode hexadecimal to the PDF stream, if necessary
    procedure AddItemTextString(const AKey: PdfString; const AValue: string); overload;
      {$ifdef HASINLINE} inline;{$endif}
    /// remove the element specified by its Key from the dictionary
    // - if the element does not exist, do nothing
    procedure RemoveItem(const AKey: PdfString);
    /// retrieve any dictionary element
    property Items[Index: integer]: TPdfDictionaryElement
      read GetItems; default;
    /// retrieve the dictionary element count
    property ItemCount: integer
      read GetItemCount;
    /// retrieve the associated Object Manager
    property ObjectMgr: TPdfObjectMgr
      read fObjectMgr;
    /// retrieve the type of the pdfdictionary object, i.e. the 'Type' property name
    property TypeOf: PdfString
      read GetTypeOf;
    /// direct access to the internal TSynList instance
    // - not to be used normally
    property List: TSynList
      read fArray;
  end;

  /// a temporary memory stream, to be stored into the PDF content
  // - typicaly used for the page content
  // - can be compressed, if the FlateDecode filter is set
  TPdfStream = class(TPdfObject)
  protected
    fAttributes: TPdfDictionary;
    fSecondaryAttributes: TPdfDictionary;
    {$ifdef USE_PDFSECURITY}
    fDoNotEncrypt: boolean;
    {$endif USE_PDFSECURITY}
    fFilter: PdfString;
    fWriter: TPdfWrite;
    procedure InternalWriteTo(W: TPdfWrite); override;
  public
    /// create the temporary memory stream
    // - an optional DontAddToFXref is available, if you don't want to add
    // this object to the main XRef list of the PDF file
    constructor Create(ADoc: TPdfDocument; DontAddToFXref: boolean = false); reintroduce;
    /// release the memory stream
    destructor Destroy; override;
    /// retrieve the associated attributes, e.g. the stream Length
    property Attributes: TPdfDictionary
      read fAttributes;
    /// retrieve the associated buffered writer
    // - use this TPdfWrite instance to write some data into the stream
    property Writer: TPdfWrite
      read fWriter;
    /// retrieve the associated filter name
    property Filter: PdfString
      read fFilter write fFilter;
  end;

  /// used to handle object which are not defined in this library
  TPdfBinary = class(TPdfObject)
  protected
    fStream: TMemoryStream;
    procedure InternalWriteTo(W: TPdfWrite); override;
  public
    /// create the instance, i.e. its associated stream
    constructor Create; override;
    /// release the instance
    destructor Destroy; override;
    /// the associated memory stream, used to store the corresponding data
    // - the content of this stream will be written to the resulting
    property Stream: TMemoryStream
      read fStream;
  end;

  TPdfXref = class;

  TPdfObjectStream = class;

  /// the Trailer of the PDF File
  TPdfTrailer = class
  protected
    fAttributes: TPdfDictionary;
    fXrefAddress: integer;
    fCrossReference: TPdfStream;
    fObjectStream: TPdfObjectStream;
    fXRef: TPdfXref;
    procedure WriteTo(var W: TPdfWrite);
  public
    /// create the trailer of the objects AObjectMgr numbers
    constructor Create(AObjectMgr: TPdfObjectMgr);
    /// release the trailer and its dictionary
    destructor Destroy; override;
    /// switch to a cross-reference stream (PDF 1.5) holding the trailer
    // entries, and to object streams unless the document is encrypted
    procedure ToCrossReference(Doc: TPdfDocument);
    /// file offset of the cross-reference table or stream
    property XrefAddress: integer
      read fXrefAddress write fXrefAddress;
    /// the trailer dictionary
    property Attributes: TPdfDictionary
      read fAttributes;
  end;

  /// store one entry in the XRef list of the PDF file
  TPdfXrefEntry = class
  protected
    fEntryType: PdfString;
    fByteOffset: integer;
    fGenerationNumber: integer;
    fObjectStreamIndex: integer;
    fValue: TPdfObject;
  public
    /// create the entry, with the specified value
    // - if the value is nil (e.g. root entry), the type is 'f' (PDF_FREE_ENTRY),
    // otherwise the entry type is 'n' (PDF_IN_USE_ENTRY)
    constructor Create(AValue: TPdfObject);
    /// release the memory, and the associated value, if any
    destructor Destroy; override;
    /// write the XRef list entry
    procedure SaveToPdfWrite(var W: TPdfWrite);
    /// return either 'f' (PDF_FREE_ENTRY), either 'n' (PDF_IN_USE_ENTRY)
    property EntryType: PdfString
      read fEntryType write fEntryType;
    /// the position (in bytes) in the PDF file content stream
    // - to be ignored if ObjectStreamIndex>=0
    property ByteOffset: integer
      read fByteOffset;
    /// the index of this object in the global compressed /ObjStm object stream
    // - equals -1 by default, i.e. if stored within the main file content stream
    property ObjectStreamIndex: integer
      read fObjectStreamIndex;
    /// the associated Generation Number
    // - mostly 0, or 65535 (PDF_MAX_GENERATION_NUM) for the root 'f' entry
    property GenerationNumber: integer
      read fGenerationNumber write fGenerationNumber;
    /// the associated PDF object
    property Value: TPdfObject
      read fValue;
  end;

  /// store the XRef list of the PDF file
  TPdfXref = class(TPdfObjectMgr)
  protected
    fXrefEntries: TSynList;
    function GetItem(ObjectID: integer): TPdfXrefEntry;
      {$ifdef HASINLINE}inline;{$endif}
    function GetItemCount: integer;
      {$ifdef HASINLINE}inline;{$endif}
    procedure WriteTo(var W: TPdfWrite);
  public
    /// initialize the XRef object list
    // - create first a void 'f' (PDF_FREE_ENTRY) as root
    constructor Create;
    /// release instance memory and all associated XRef objects
    destructor Destroy; override;
    /// register object to the xref table, and set corresponding object ID
    procedure AddObject(AObject: TPdfObject); override;
    /// retrieve an object from its object ID, nil if ObjectID is out of range
    function GetObject(ObjectID: integer): TPdfObject; override;
    /// retrieve a XRef object instance, from its object ID
    // - note that ObjectID is not checked, and should be within 0..ItemCount-1
    property Items[ObjectID: integer]: TPdfXrefEntry
      read GetItem; default;
    /// retrieve the XRef object count
    property ItemCount: integer
      read GetItemCount;
  end;


{ ************ TPdfDocument TPdfPage main rendering classes }

    /// any object stored to the PDF file
  // - these objects are the main unit of the PDF file content
  // - these objects are written in the PDF file, followed by a "xref" table
  TPdfXObject = class(TPdfStream);

  /// generic PDF Outlines entries, stored as a PDF dictionary
  TPdfOutlines = class(TPdfDictionary);

  /// generic PDF Optional Content entry
  TPdfOptionalContentGroup = class(TPdfDictionary);

  /// predefined values for relationships for associated files
  // - as defined by ISO 32000-2, 14.13, also in PDF/A-3B
  // - see https://www.loc.gov/preservation/digital/formats/fdd/fdd000360.shtml
  TPdfAFRelationship = (
    afrUnspecified,
    afrSource,
    afrData,
    afrAlternative,
    afrSupplement);

  TPdfInfo = class;
  TPdfCatalog = class;
  TPdfDestination = class;
  TPdfOutlineEntry = class;
  TPdfOutlineRoot = class;
  TPdfPage = class;
  TPdfPageClass = class of TPdfPage;

  /// one embedded font file, shared by every font with byte-identical data
  // - several TPdfFontTrueType instances may resolve to the very same physical
  // font file - e.g. the Regular and Bold styles of a .ttc collection face on
  // POSIX, where only face index 0 is reachable - and would otherwise embed
  // the same megabytes once per instance
  TPdfFontFile2 = record
    /// crc32c of Data, used as a fast pre-filter before the full comparison
    Hash: cardinal;
    /// the exact bytes written to the PDF stream
    Data: PdfString;
    /// its /Subtype, '' for a glyf font file (/Length1 instead)
    Subtype: PdfString;
    /// the shared stream object, referenced by every matching /FontDescriptor
    Stream: TPdfStream;
  end;
  TPdfFontFile2DynArray = array of TPdfFontFile2;

  /// one physical font face to be subset by FontSubsetter at save time
  // - every TPdfFontTrueType resolving to the same bytes - its WinAnsi and
  // Unicode instances, but also e.g. Regular and Bold of one .ttc face - adds
  // its used glyphs to the same Request, so all of them share one subset
  TPdfFontSubset = record
    /// crc32c of Face, used as a fast pre-filter before the full comparison
    Hash: cardinal;
    /// the whole face, as the platform backend returns it
    Face: PdfString;
    /// union of the code points and glyphs used by all sharing fonts
    Request: TFontSubsetRequest;
    /// the subset bytes, or '' if the face could not be subset
    Subset: PdfString;
    /// the 'ABCDEF+' name prefix of ISO 32000-1 9.6.4, derived from Subset
    Tag: PdfString;
    /// the first font found for this face, used to reach the face again
    // - the Windows subsetter reads the bytes through a DC with the font
    // selected, so it needs one of the fonts, not just the face data
    Font: TObject;
  end;
  PPdfFontSubset = ^TPdfFontSubset;
  TPdfFontSubsetDynArray = array of TPdfFontSubset;

  /// the main class of the PDF engine, processing the whole PDF document
  TPdfDocument = class
  protected
    fRoot: TPdfCatalog;
    fCurrentPages: TPdfDictionary;
    fOutputIntents: TPdfArray;
    fMetaData: TPdfStream;
    fCanvas: TPdfCanvas;
    fTrailer: TPdfTrailer;
    fXRef: TPdfXref;
    fInfo: TPdfInfo;
    fFontList: TSynList;
    fObjectList: TSynList;
    fOutlineRoot: TPdfOutlineRoot;
    fStructTree: TPdfDictionary;
    fXObjectList: TPdfArray;
    fDefaultPageWidth: cardinal;
    fDefaultPageHeight: cardinal;
    fDefaultPaperSize: TPdfPaperSize;
    fCompressionMethod: TPdfCompressionMethod;
    fCharSet: integer;
    fCodePage: cardinal;
    // CP_UTF8, the default on POSIX, has ANSI_CHARSET (CodePageToCharSet),
    // but its PdfString holds no WinAnsi codes
    fPdfStringUtf8: boolean;
    fEngine: TSynAnsiConvert;
    fTrueTypeFonts: TRawUtf8DynArray;
    fTrueTypeFontLastName: RawUtf8;
    fTrueTypeFontLastIndex: integer;
    // the index an unknown (raster) font name was resolved to, shared by the
    // canvases of the document and of its forms
    fPreviousRasterFontName: RawUtf8;
    fPreviousRasterFontIndex: integer;
    fPreviousRasterFontFixed: boolean;
    {$ifdef USE_METAFILE}
    fEmfDC: HDC;
    {$endif USE_METAFILE}
    fScreenLogPixels: integer;
    fPrinterPxPerInch: TPoint;
    fStandardFontsReplace: boolean;
    fEmbeddedTtf: boolean;
    fEmbeddedWholeTtf: boolean;
    fEmbeddedTtfIgnore: TRawUtf8List;
    fRawPages: TSynList;
    fForceJPEGCompression: integer;
    fUseOutlines: boolean;
    fUseOptionalContent: boolean;
    fUseUniscribe: boolean;
    fForceNoBitmapReuse: boolean;
    fUseFontFallBack: boolean;
    fFontFallBackIndex: integer;
    // embedded font files, shared between fonts with identical data
    fFontFile2: TPdfFontFile2DynArray;
    // faces to be subset by FontSubsetter, only valid while saving
    fFontSubsets: TPdfFontSubsetDynArray;
    // a list of Bookmark text keys, associated to a TPdfDest object
    fBookMarks: TRawUtf8List;
    fMissingBookmarks: TRawUtf8List;
    fLastOutline: TPdfOutlineEntry; // used by CreateOutline
    fFileFormat: TPdfFileFormat;
    // the version the document's features need: FileFormat never goes below
    fFileFormatMin: TPdfFileFormat;
    fHeaderFileFormat: TPdfFileFormat;
    fPdfA: TPdfALevel;
    fTagged: boolean;
    fDefaultLanguage: RawUtf8;
    fStructElems: TObjectList;
    // currently open struct elements, innermost last (not owning)
    fStructStack: TSynList;
    fPdfAMetadaExtension: RawUtf8;
    fSaveToStreamWriter: TPdfWrite;
    // a save has begun to write: the objects carry its offsets until NewDoc
    fSaveStarted: boolean;
    {$ifdef USE_PDFSECURITY}
    fEncryption: TPdfEncryption;
    fEncryptionObject: TPdfDictionary;
    fCurrentObjectNumber: integer;
    fCurrentGenerationNumber: integer;
    {$endif USE_PDFSECURITY}
    fFileID: THash128;
    function GetGeneratePdf15File: boolean;
    procedure SetGeneratePdf15File(Value: boolean);
    procedure SetFileFormat(Value: TPdfFileFormat);
    // a feature needs at least Value: raises FileFormat and its floor, or
    // the catalog's /Version once a lower header was written
    procedure NeedFileFormat(Value: TPdfFileFormat);
    procedure SetTagged(Value: boolean);
    function GetInfo: TPdfInfo;
      {$ifdef HASINLINE}inline;{$endif}
    function GetOutlineRoot: TPdfOutlineRoot;
      {$ifdef HASINLINE}inline;{$endif}
    procedure SetStandardFontsReplace(Value: boolean);
    {$ifdef HASINLINE}inline;{$endif}
    function GetEmbeddedTtfIgnore: TRawUtf8List;
    procedure SetDefaultPaperSize(Value: TPdfPaperSize);
    procedure SetDefaultPageHeight(Value: cardinal);
    procedure SetDefaultPageWidth(Value: cardinal);
    procedure SetScreenLogPixels(Value: integer);
    procedure SetUseOptionalContent(Value: boolean);
    procedure SetUseOutlines(Value: boolean);
    procedure SetPdfA(Value: TPdfALevel);
    procedure SetDefaultLanguage(const Value: RawUtf8);
    function GetDefaultPageLandscape: boolean;
    procedure SetDefaultPageLandscape(Value: boolean);
    procedure SetFontFallBackName(const Value: string);
    function GetFontFallBackName: string;
    // true if Text is drawn from the characters its UTF-8 encodes: other
    // bytes stay WinAnsi codes, which callers on POSIX may pass
    function PdfStringIsUtf8(const Text: PdfString): boolean;
  protected
    /// can be useful in descendant objects in other units
    fTPdfPageClass: TPdfPageClass;
    procedure RaiseInvalidOperation;
    procedure CheckStructClosed;
    procedure CheckNotSaved;
    procedure CreateInfo;
    /// get the PostScript Name of a TrueType Font
    // - use the Naming Table ('name') of the TTF content if not 7 bit ascii
    function TtfFontPostcriptName(aFontIndex: integer; AStyle: TPdfFontStyles;
      AFont: TPdfFontTrueType): PdfString;
    /// register the font in the font list
    procedure RegisterFont(aFont: TPdfFont);
    /// get the PDF font, from its internal PDF name (e.g. 'Helvetica-Bold')
    // - if the specified font exists in the font list, returns the corresponding object
    // - if the font doesn't exist yet, returns NIL
    function GetRegisteredNotTrueTypeFont(const APdfFontName: PdfString): TPdfFont;
    /// get the supplied TrueType Font from the internal font list
    // - warning: the font index is fTrueTypeFonts.IndexOf(AName)+1, since
    // font index 0 is reserved for all not true Type fonts
    // - if the true type font doesn't exist yet, returns NIL
    // - always return the WinAnsi version of the font: the caller has to
    // use the UnicodeFont property to get the corresponding Unicode aware
    // version, if it was used
    function GetRegisteredTrueTypeFont(AFontIndex: integer;
      AStyle: TPdfFontStyles; ACharSet: byte): TPdfFont; overload;
    /// get the supplied TrueType Font from the internal font list
    // - if the true type font doesn't exist yet, returns NIL
    {$ifdef OSWINDOWS}
    function GetRegisteredTrueTypeFont(const AFontLog: TLogFontW): TPdfFont; overload;
    {$endif OSWINDOWS}
    /// find an index of in fTrueTypeFonts[]
    function GetTrueTypeFontIndex(const AName: RawUtf8): integer;
    /// return the font file stream holding aTtf, creating it if needed
    // - reuses an existing stream when the bytes and the subtype are the same,
    // so that the styles resolving to one font file embed it only once
    // - aSubtype is the /Subtype of a /FontFile3 (ISO 32000-1 table 126), ''
    // for a /FontFile2, which gets /Length1 instead
    function GetOrCreateFontFile2(const aTtf: PdfString;
      const aSubtype: PdfString): TPdfStream;
    /// check that the font program of aFont can be written: an OpenType font
    // file needs PDF 1.6, which PDF/A-1 excludes
    // - raises the file format before the header is written, sets /Version
    // in the catalog after it, raises an error under PDF/A-1
    procedure CheckFontProgram(aFont: TPdfFontTrueType);
    /// true if the TrueType font of index aFontIndex is to be embedded
    function FontEmbedded(aFontIndex: integer): boolean;
    /// true if EmbeddedTtfIgnore names the TrueType font of index aFontIndex
    function FontIgnored(aFontIndex: integer): boolean;
    /// 'PDF/A' or 'PDF/UA' if the document may not draw .notdef, else ''
    function NotdefRefusedBy: RawUtf8;
    /// the version written to the header by SaveToStreamDirectBegin
    property HeaderFileFormat: TPdfFileFormat
      read fHeaderFileFormat;
    /// subset every embedded face with FontSubsetter, before PrepareForSaving
    // - the union of the glyphs of all fonts sharing a face has to be known
    // before the first of them is serialized
    procedure PrepareFontSubsets;
    {$ifdef USE_METAFILE}
    // a reference device context for the EMF code, made when first needed:
    // the fonts measure through their IFontFace
    function EmfDC: HDC;
    {$endif USE_METAFILE}
    // give the page a form draws on the XObject, ExtGState and Properties
    // dictionaries of the form's resources, so that images, transparency and
    // optional content drawn on the page land in the form - TPdfFormWithCanvas,
    // and TPdfForm of mormot.pdf.canvas
    procedure ShareFormResources(FormResources: TPdfDictionary; Page: TPdfPage);
    /// build and write the Tagged PDF structure tree into the document
    // - called from SaveToStreamDirectEnd when Tagged=true
    procedure SerializeStructTree;
    /// make a link annotation the OBJR kid of the Link element open now
    procedure AttachAnnotToLink(aAnnot: TPdfDictionary; aPageIndex: integer);
    /// fill the XMP metadata stream of a Tagged PDF without PDF/A
    // - called from SaveToStreamDirectEnd, since a document streamed page by
    // page creates this stream on its first AddPage, i.e. after
    // SaveToStreamDirectBegin
    procedure WriteTaggedMetadata;
    /// raise if a PDF/A Level is set beside an encryption, ISO 19005 forbids it
    procedure CheckPdfAEncryption(Level: TPdfALevel);
    /// release the current document content
    procedure FreeDoc;
  public
    /// create the PDF document instance, with a Canvas and a default A4 paper size
    // - the current charset and code page are retrieved from the SysLocale
    // value, so the PDF engine is MBCS ready
    // - note that only Win-Ansi encoding allows use of embedded standard fonts
    // - you can specify a Code Page to be used for the PdfString encoding;
    // by default (ACodePage left to 0), the current system code page is used
    // - you can create a PDF/A compliant document by setting APdfA level
    // - you can set an encryption instance, by using TPdfEncryption.New()
    constructor Create(AUseOutlines: boolean = false;
      ACodePage: integer = 0; APdfA: TPdfALevel = pdfaNone
      {$ifdef USE_PDFSECURITY}; AEncryption: TPdfEncryption = nil{$endif}); reintroduce;
    /// release the PDF document instance
    destructor Destroy; override;
    /// create a new document
    // - this method is called first, by the Create constructor
    // - you can call it multiple time if you want to reset the whole document content
    procedure NewDoc;
    /// add a Page to the current PDF document
    function AddPage: TPdfPage; virtual;
    /// register a font to the internal TTF font list
    // - some fonts may not be enumerated in the system, e.g. after calling
    // AddFontMemResourceEx, so could be registered by this method
    // - to be called just after Create(), before anything is written
    function AddTrueTypeFont(const TtfName: RawUtf8): boolean;
    /// create a Pages object
    // - Pages objects can be nested, to save memory used by the Viewer
    // - only necessary if you have more than 8000 pages (this method is called
    // by TPdfDocument.NewDoc, so you shouldn't have to use it)
    function CreatePages(Parent: TPdfDictionary): TPdfDictionary;
    /// register an object (typicaly a TPdfImage) to the PDF document
    // - returns the internal index as added in fXObjectList[]
    function RegisterXObject(AObject: TPdfXObject; const AName: PdfString): integer;
    /// add then register an object (typicaly a TPdfImage) to the PDF document
    // - returns the internal index as added in fXObjectList[]
    function AddXObject(const AName: PdfString; AXObject: TPdfXObject): integer;
    /// save the PDF file content into a specified Stream
    procedure SaveToStream(AStream: TStream; ForceModDate: TDateTime = 0); virtual;
    /// prepare to save the PDF file content into a specified Stream
    // - is called by SaveToStream() method
    // - you can then append other individual pages with
    // SaveToStreamDirectPageFlush to avoid most resource usage (e.g. for
    // report creation)
    // - shall be finished by a SaveToStreamDirectEnd call
    // - a document is saved once: a second save raises EPdfInvalidOperation
    // until NewDoc starts another one
    procedure SaveToStreamDirectBegin(AStream: TStream; ForceModDate: TDateTime = 0);
    /// save the current page content to the PDF file
    // - shall be made one or several times after a SaveToStreamDirectBegin() call
    // and before a final SaveToStreamDirectEnd call
    // - see TPdfDocumentGdi.SaveToStream() in mormot.pdf.canvas, and
    // TGDIPages.ExportPdfStream() in mormot.pdf.report for real use cases
    // - you can set FlushCurrentPageNow=true to force the current page to be
    // part of the flushed content
    procedure SaveToStreamDirectPageFlush(FlushCurrentPageNow: boolean = false); virtual;
    /// prepare to save the PDF file content into a specified Stream
    // - shall be made once after a SaveToStreamDirectBegin() call
    // - is called by SaveToStream() method
    procedure SaveToStreamDirectEnd;
    /// save the PDF file content into a specified file
    // - return false on any writing error (e.g. if the file is opened in the
    // Acrobat Reader)
    // - raise the ESynException of SaveToStream (e.g. EPdfInvalidOperation for
    // a struct element left open, or for a document saved before)
    // - the file it began is deleted whenever it fails, raising or returning
    // false
    function SaveToFile(const aFileName: TFileName): boolean;

    /// convert a UTF-8 text into a PdfString of this document CodePage
    function ToPdfString(const Value: RawUtf8): PdfString;
    /// retrieve a XObject from its name
    // - this method will handle also the Virtual Objects
    function GetXObject(const AName: PdfString): TPdfXObject;
    /// retrieve a XObject index from its name
    // - this method won't handle the Virtual Objects
    function GetXObjectIndex(const AName: PdfString): integer;
    /// retrieve a XObject TPdfImage index from its picture attributes
    // - returns '' if this image is not already there
    // - uses 128-bit hashes of the TBitmap content to avoid false positives
    function GetXObjectImageName(
      const Hash: THash128Rec; Width, Height: integer): PdfString;
    /// wrapper to create an annotation
    // - the annotation is set to a specified position of the current page
    function CreateAnnotation(AType: TPdfAnnotationSubType;
      const ARect: TPdfRect; BorderStyle: TPdfAnnotationBorder = abSolid;
      BorderWidth: integer = 1): TPdfDictionary;
    /// wrapper to create a Link annotation, specified by a bookmark
    // - the link is set to a specified rectangular position of the current page
    // - if the bookmark name is not existing (i.e. if it no such name has been
    // defined yet via the CreateBookMark method), it's added to the internal
    // fMissingBookmarks list, and will be linked at CreateBookMark method call
    // - Description is written as /Contents; tagged output then needs one
    // and falls back to aBookmarkName
    function CreateLink(const ARect: TPdfRect; const aBookmarkName: RawUtf8;
      BorderStyle: TPdfAnnotationBorder = abSolid;
      BorderWidth: integer = 1; const Description: RawUtf8 = ''): TPdfDictionary;
    /// wrapper to create a hyper-link, with a specific URL value
    // - Description is written as /Contents, the url when it is empty in
    // tagged output
    // - in tagged output call it inside BeginStructContent(psrLink) ..
    // EndStructContent, around the text of the link: the annotation then
    // becomes the object reference of that Link element (PDF/UA-1 7.18.5)
    function CreateHyperLink(const ARect: TPdfRect; const url: RawUtf8;
      BorderStyle: TPdfAnnotationBorder = abSolid;
      BorderWidth: integer = 0; const Description: RawUtf8 = ''): TPdfDictionary;
    /// create an Outline entry at a specified position of the current page
    // - the outline tree is created from the specified numerical level (0=root),
    // just after the item added via the previous CreateOutline call
    // - the title is a RTL string: on Delphi 7 an ANSI string, so
    // CreateOutlineUtf8 is the call for any character
    function CreateOutline(const Title: string; Level: integer;
      TopPosition: single): TPdfOutlineEntry;
    /// create an Outline entry from an UTF-8 title
    // - as CreateOutline, without a conversion through the RTL string
    function CreateOutlineUtf8(const Title: RawUtf8; Level: integer;
      TopPosition: single): TPdfOutlineEntry;
    /// create a Destination
    // - the current PDF Canvas page is associated with this destination object
    function CreateDestination: TPdfDestination;
    /// create an internal bookmark entry at a specified position of the current page
    // - the current PDF Canvas page is associated with the destination object
    // - a dtXYZ destination with the corresponding TopPosition Y value is defined
    // - the associated bookmark name must be unique, otherwise an exception is raised
    procedure CreateBookMark(TopPosition: single; const aBookmarkName: RawUtf8);
    /// create an image from raw pixels, or reuse the same pixels added before
    // - returns the internal XObject name of the resulting TPdfImage, and
    // draws it at DrawAt if given, clipped to ClipRc if given
    // - the same Width, Height, rows and palette give the same image, unless
    // ForceNoBitmapReuse is set
    // - ForceJPEGCompression does not apply: the engine has no JPEG encoder;
    // encode the pixels first and use TPdfImage.CreateJpeg and RegisterImage
    // - a VCL/LCL TBitmap goes through CreateOrGetBitmapImage()
    function CreateOrGetImage(const Pixels: TPdfImagePixels; DrawAt: PPdfBox = nil;
      ClipRc: PPdfBox = nil): PdfString;
    /// add a new TPdfImage to the XObjects of this document, named SynImg<n>
    // - returns the name; an image already in the xref (created with
    // DontAddToFXref = false) is registered as it is, an image registered
    // before keeps its name
    function RegisterImage(Image: TPdfImage): PdfString;
    /// draw the image registered as AName at DrawAt, clipped to ClipRc if
    // given - nothing is drawn if DrawAt is nil
    procedure DrawImage(const AName: PdfString; DrawAt: PPdfBox;
      ClipRc: PPdfBox = nil);
    /// create a new optional content group (layer)
    // - returns a TPdfOptionalContentGroup needed for
    // TPdfCanvas.BeginMarkedContent
    // - if ParentContentGroup is not nil, the new content group is a
    // subgroup to ParentContentGroup
    // - Title is the string shown in the PDF Viewer
    // - Visible controls the initial state of the content group
    function CreateOptionalContentGroup(ParentContentGroup: TPdfOptionalContentGroup;
      const Title: string; Visible: boolean = true): TPdfOptionalContentGroup;
    /// create a Radio Optional ContentGroup
    // - ContentGroups is a array of TPdfOptionalContentGroups which should behave like
    // radiobuttons, i.e. only one active at a time
    // - visibility must be set with CreateOptionalContentGroup, only one group should be visible
    procedure CreateOptionalContentRadioGroup(
      const ContentGroups: array of TPdfOptionalContentGroup);
    /// create an attached file from its name
    // - Description is a human readable description of the file content
    // - MimeType could be '' so it would be guessed from Title and Buffer
    // - Relationship is the /AFRelationship of the associated file (PDF/A-3)
    function CreateFileAttachment(const AttachFile: TFileName;
      const Description: string = ''; const MimeType: string = '';
      Relationship: TPdfAFRelationship = afrAlternative): TPdfDictionary;
    /// create an attached file from a buffer and/or a TStream
    // - Title is typically the file name (without any path)
    // - Description is a human readable description of the file content
    // - MimeType could be '' so it would be guessed from Title and Buffer
    // - CreationDate and ModDate are UTC: /Params writes them with 'Z'
    // - the texts are RTL strings: on Delphi 7 ANSI strings, so
    // CreateFileAttachmentFromUtf8 is the call for any character
    function CreateFileAttachmentFrom(const Buffer: RawByteString;
      const Title, Description, MimeType: string; CreationDate, ModDate: TDateTime;
      Stream: TStream = nil; Relationship: TPdfAFRelationship = afrAlternative): TPdfDictionary;
    /// create an attached file from a buffer and/or a TStream, with UTF-8 texts
    // - as CreateFileAttachmentFrom, without a conversion through the RTL string
    function CreateFileAttachmentFromUtf8(const Buffer: RawByteString;
      const Title, Description, MimeType: RawUtf8; CreationDate, ModDate: TDateTime;
      Stream: TStream = nil; Relationship: TPdfAFRelationship = afrAlternative): TPdfDictionary;
    /// retrieve the current PDF Canvas, associated to the current page
    property Canvas: TPdfCanvas
      read fCanvas;
    /// retrieve the PDF information, associated to the PDF document
    property Info: TPdfInfo
      read GetInfo;
    /// retrieve the PDF Document Catalog, as root of the document's object hierarchy
    property Root: TPdfCatalog
      read fRoot;
    /// retrieve the PDF Outline, associated to the PDF document
    // - UseOutlines must be set to true before any use of the OutlineRoot property
    property OutlineRoot: TPdfOutlineRoot
      read GetOutlineRoot;
    /// the default page width, used for new every page creation (i.e. AddPage method call)
    property DefaultPageWidth: cardinal
      read fDefaultPageWidth write SetDefaultPageWidth;
    /// the default page height, used for new every page creation (i.e. AddPage method call)
    property DefaultPageHeight: cardinal
      read fDefaultPageHeight write SetDefaultPageHeight;
    /// the default page orientation
    // - a call to this property will swap default page width and height if the
    // orientation is not correct
    property DefaultPageLandscape: boolean
      read GetDefaultPageLandscape write SetDefaultPageLandscape;
    /// the default page size, used for every new page creation (i.e. AddPage method call)
    // - a write to this property this will reset the default paper orientation
    // to Portrait: you must explicitly set DefaultPageLandscape to true, if needed
    property DefaultPaperSize: TPdfPaperSize
      read fDefaultPaperSize write SetDefaultPaperSize;
    /// the compression method used for page content storage
    // - is set by default to cmFlateDecode when the class instance is created
    property CompressionMethod: TPdfCompressionMethod
      read fCompressionMethod write fCompressionMethod;
    /// if set to true, the used true Type fonts will be embedded to the PDF content
    // - not set by default, to save disk space and produce tiny PDF
    // - a font whose Type0 font was selected on a page (text beyond WinAnsi,
    // or any text of a CFF face) is embedded anyway: Identity-H needs the
    // program
    property EmbeddedTtf: boolean
      read fEmbeddedTtf write fEmbeddedTtf;
    /// you can add some font names to this list, if you want these fonts
    // not to be embedded to the PDF file, even if the EmbeddedTtf property is set
    // - ignored for PDF/A and Tagged documents, which embed every font
    // - also excludes the program a used Type0 font asks for, so its
    // Identity-H text is not conforming
    // - if you want to ignore all standard windows fonts, use:
    // !   EmbeddedTtfIgnore.Text := MSWINDOWS_DEFAULT_FONTS;
    property EmbeddedTtfIgnore: TRawUtf8List
      read GetEmbeddedTtfIgnore;
    /// if set to true, the embedded true Type fonts will be totaly Embeddeded
    // - by default, is set to false, meaning that a subset of the TTF font is
    // stored into the PDF file, i.e. only the used glyphs are stored
    // - this option is only available if running on Windows XP or later
    property EmbeddedWholeTtf: boolean
      read fEmbeddedWholeTtf write fEmbeddedWholeTtf;
    /// used to define if the PDF document will use outlines
    // - must be set to true before any use of the OutlineRoot property, here
    // or as AUseOutlines of the constructor
    property UseOutlines: boolean
      read fUseOutlines write SetUseOutlines;
    /// used to define if the PDF document will use optional content (layers)
    // - will also force PDF 1.5 as minimal file format
    // - must be set to true before calling NewDoc
    // - warning: setting a value to this propery after creation will call the
    // NewDoc method, therefore will erase all previous content and pages
    // (including Info properties)
    property UseOptionalContent: boolean
      read fUseOptionalContent write SetUseOptionalContent;
    /// the current Code Page encoding used for this PDF Document
    property CodePage: cardinal
      read fCodePage;
    /// the current Code Page encoder used for this PDF Document
    property Engine: TSynAnsiConvert
      read fEngine;
    /// the current CharSet used for this PDF Document
    property CharSet: integer
      read fCharSet;
    /// set if the PDF engine must use standard fonts substitution
    // - if true, 'Arial', 'Times New Roman' and 'Courier New' will be
    // replaced by the corresponding internal Type 1 fonts, defined in the Reader
    // - only works with current ANSI_CHARSET, i.e. if you want to display
    // some other unicode characters, don't enable this property: all non WinAnsi
    // glyphs would be replaced by a '?' sign
    // - default value is false (i.e. not embedded standard font)
    // - stays false under PDF/A and Tagged, set before or after them: both
    // forbid the unembedded base-14 faces
    property StandardFontsReplace: boolean
      read fStandardFontsReplace write SetStandardFontsReplace;
    /// set if the PDF engine must shape the text with the platform's shaper:
    // Uniscribe on Windows, HarfBuzz on Linux and macOS
    // - the name is the original API's; it is the one shaping switch on every
    // platform, RightToLeftText only sets the direction
    // - useful for Hebrew, Arabic and some Asiatic languages handling
    // - set to false by default, for faster content generation
    // - declared on every platform on purpose, so that portable code can set
    // it without a conditional: USE_UNISCRIBE is defined inside this unit and
    // does NOT reach the units that use it, so an {$ifdef USE_UNISCRIBE}
    // around the assignment would silently compile to nothing
    // - HarfBuzz shapes a run when RightToLeftText is set or the run holds a
    // script that needs shaping (Arabic, Hebrew, Indic, Thai, ...): like with
    // Uniscribe, Latin text stays in the simple font. Without RightToLeftText
    // it takes the direction from the script
    // - you can set this property temporary to true, when using the Canvas
    // property, but this property must be set appropriately before the content
    // generation if you use any TPdfDocumentGdi.VclCanvas text output with
    // such scripting (since the PDF rendering is done once just before the
    // saving, e.g. before SaveToFile() or SaveToStream() methods calls)
    // - glyphs missing from the font are drawn from FontFallBackName while
    // UseFontFallBack is true, also for shaped runs; without it they come out
    // as .notdef - PDF/A and Tagged documents raise EPdfInvalidOperation instead
    property UseUniscribe: boolean
      read fUseUniscribe write fUseUniscribe;
    /// used to define if the PDF document will handle "font fallback" for
    // characters not existing in the current font: it will avoid rendering
    // block/square symbols instead of the correct characters (e.g. for Chinese text)
    // - will use the font specified by FontFallBackName property to add any
    // Unicode glyph not existing in the currently selected font
    // - default value is true
    property UseFontFallBack: boolean
      read fUseFontFallBack write fUseFontFallBack;
    /// set the font name to be used for missing characters
    // - used only if UseFontFallBack is true
    // - default value is 'Arial Unicode MS' if available, on Windows the
    // system's font for the code page of a Chinese, Japanese, Korean or Thai
    // document, or 'Lucida Sans Unicode'
    // - but you may also consider https://fonts.google.com/noto/fonts
    // - here is a list of usual fallback fonts which could potentially work
    // based on the language (any additionnal feedback is welcome):
    // $ Arabic: "Tahoma" or "Amiri"
    // $ Armenian: "Sylfaen"
    // $ Bengali: "Vrinda" or "Nirmala UI"
    // $ Chinese (Simplified): "Simsun" or "Microsoft YaHei"
    // $ Chinese (Traditional): "MingLiU" or "Microsoft JhengHei"
    // $ Cyrillic (Russian): "Arial" or "Times New Roman"
    // $ Ethiopic (Amharic): "Nyala" or "Ebrima"
    // $ Georgian: "Sylfaen"
    // $ Greek: "Arial" or "Georgia"
    // $ Hebrew: "David" or "Arial Hebrew"
    // $ Hindi/Devanagari: "Mangal" or "Nirmala UI"
    // $ Japanese: "MS Mincho" or "Meiryo"
    // $ Khmer: "Khmer UI"
    // $ Korean: "Malgun Gothic" or "Batang"
    // $ Lao: "Lao UI"
    // $ Tamil: "Latha" or "Nirmala UI"
    // $ Thai: "Tahoma" or "LilyUPC"
    // $ Vietnamese: "Arial" or "Tahoma"
    property FontFallBackName: string
      read GetFontFallBackName write SetFontFallBackName;

    /// this property can force saving all canvas bitmaps images as JPEG
    // - read by the bitmaps of mormot.pdf.canvas (CreateOrGetBitmapImage,
    // CreateGraphicImage, VclCanvas/TMetaFile); raw pixels have no encoder
    // - by default, this property is set to 0 by the constructor of this class,
    // meaning that the JPEG compression is not forced, and the engine will use
    // the native resolution of the bitmap - in this case, the resulting
    // PDF file content will be bigger in size (e.g. use this for printing)
    // - 60 is the preferred way e.g. for publishing PDF over the internet
    // - 80/90 is a good ratio if you want to have a nice PDF to see on screen
    // - of course, this doesn't affect vectorial (i.e. emf) pictures
    property ForceJPEGCompression: integer
      read fForceJPEGCompression write fForceJPEGCompression;
    /// this property can force all canvas bitmaps to be stored directly
    // - by default, the library will try to match an existing same bitmap
    // content, and reuse the existing pdf object - you can set this property
    // for a faster process, if you do not want to use this feature
    property ForceNoBitmapReuse: boolean
      read fForceNoBitmapReuse write fForceNoBitmapReuse;
    /// direct read-only access to all corresponding TPdfPage
    // - can be useful in inherited classe
    property RawPages: TSynList
      read fRawPages;
    /// the resolution in DPI that pixel coordinates are mapped with
    // - 96 on every platform; TPdfDocumentVcl and TPdfDocumentGdi set the
    // screen's on Windows
    // - the TCanvas bridge takes its scale at the first page: set it before
    // - the pixel methods of TPdfCanvas (MoveToI ...) and RenderMetaFile map
    // with it; PDF itself is 72 points per inch
    // - a value of 0 or less raises EPdfInvalidValue
    property ScreenLogPixels: integer
      read fScreenLogPixels write SetScreenLogPixels;
    /// is pdfaXXX if the file was created in order to be PDF/A compliant
    // - set PdfA parameter to a level for Create constructor in order to use it
    // - warning: setting a value to this propery after creation will call the
    // NewDoc method, therefore will erase all previous content and pages
    // (including Info properties)
    property PdfA: TPdfALevel
      read fPdfA write SetPdfA;
    /// optional metadata for PDF/A document generation
    // - see e.g. PdfMetadataZugferd constant
    property PdfAMetadaExtension: RawUtf8
      read fPdfAMetadaExtension write fPdfAMetadaExtension;
    /// set to true to force PDF 1.5 format, which may produce smaller files
    // - under PDF/A-1 only the header changes: see FileFormat
    property GeneratePdf15File: boolean
      read GetGeneratePdf15File write SetGeneratePdf15File;
    /// select the PDF version written to the file header (%PDF-1.x)
    // - default is pdf13; pdf17 = ISO 32000-1 (2008)
    // - PDF/A levels auto-raise this value (pdfa1x -> pdf14, pdfa2x/3x -> pdf17)
    // - a value below what the document's features already need (PDF/A,
    // Tagged, encryption, optional content...) is raised to it
    // - once the header is streamed, the file follows HeaderFileFormat: a
    // feature needing more sets the catalog's /Version, and a value assigned
    // then no longer changes the output
    // - pdf15 and up write an xref stream (with object streams, unless
    // encrypted), except under PDF/A-1, which forbids an xref stream: an
    // xref table there, whatever the header
    property FileFormat: TPdfFileFormat
      read fFileFormat write SetFileFormat;
    /// enable Tagged PDF (ISO 32000-1 14) accessibility structure tags
    // - adds /MarkInfo, /Lang and /StructTreeRoot to the document catalog
    // - must be set before the first AddPage call: a change raises later
    // - raises EPdfInvalidOperation when the encryption does not allow
    // epContentExtraction: PDF/UA-1 7.16 needs /P bit 10 - epContentCopy with
    // elRC4_40, whose revision 2 has no bit 10
    // - H1..H6 headings and paragraph text are wrapped in BDC/EMC operators
    property Tagged: boolean
      read fTagged write SetTagged;
    /// BCP-47 language tag written to the /Lang catalog entry when Tagged=true
    // - default 'en'; may be changed after the first AddPage: the catalog,
    // written at the end, takes the last value
    property DefaultLanguage: RawUtf8
      read fDefaultLanguage write SetDefaultLanguage;
  end;

  /// a PDF page
  TPdfPage = class(TPdfDictionary)
  protected
    fDoc: TPdfDocument;
    fMediaBox: TPdfArray;
    fWordSpace: single;
    fCharSpace: single;
    fFontSize: single;
    fFont: TPdfFont;
    fLeading: single;
    fHorizontalScaling: single;
    fCurrentMCID: integer;    // per-page MCID counter, reset to 0 in AddPage
    fStructParents: integer;  // StructParents key for ParentTree (-1 = not tagged)
    function GetPageLandscape: boolean;
    procedure SetPageLandscape(Value: boolean);
    procedure SetWordSpace(Value: single);
    procedure SetCharSpace(Value: single);
    procedure SetFontSize(Value: single);
    procedure SetHorizontalScaling(Value: single);
    procedure SetLeading(Value: single);
    procedure SetPageWidth(AValue: integer); virtual;
    procedure SetPageHeight(AValue: integer); virtual;
    function GetPageWidth: integer;
    function GetPageHeight: integer;
    function GetResources(const AName: PdfString): TPdfDictionary;
      {$ifdef HASINLINE}inline;{$endif}
    function CharWidthAt(const Text: PdfString; var Index: integer;
      Utf8: boolean; out Glyphs: integer): integer;
    procedure AddCharWidth(const Text: PdfString; var Index: integer;
      Utf8: boolean; var Units: Int64; var Chars: integer);
    function SpacedWidth(Units: Int64; Chars, Spaces: integer): double;
  public
    /// create the page with its internal VCL/LCL Canvas
    constructor Create(ADoc: TPdfDocument); reintroduce; virtual;
    /// calculate width of specified text according to current attributes
    // - this function is compatible with MBCS strings
    function TextWidth(const Text: PdfString): single;
    /// calculate the number of chars which can be displayed in the specified
    // width, according to current attributes
    // - this function is compatible with MBCS strings, and returns the
    // byte count of the characters that fit, not their glyph count:
    // copy(Text, 1, result) is the text that fits
    function MeasureText(const Text: PdfString; Width: single): integer;
  public
    /// retrieve or set the word Space attribute, in PDF coordinates of 1/72 inch
    property WordSpace: single
      read fWordSpace write SetWordSpace;
    /// retrieve or set the Char Space attribute, in PDF coordinates of 1/72 inch
    property CharSpace: single
      read fCharSpace write SetCharSpace;
    /// retrieve or set the Horizontal Scaling attribute, in PDF coordinates of 1/72 inch
    property HorizontalScaling: single
      read fHorizontalScaling write SetHorizontalScaling;
    /// retrieve or set the text Leading attribute, in PDF coordinates of 1/72 inch
    property Leading: single
      read fLeading write SetLeading;
    /// retrieve or set the font Size attribute, in system TFont.Size units
    property FontSize: single
      read fFontSize write SetFontSize;
    /// retrieve the current used font
    // - for TPdfFontTrueType, this points not always to the WinAnsi version of
    // the Font, but can also point to the Unicode Version, if the last
    // drawn character by ShowText() was unicode - see TPdfWrite.AddUnicodeHexText
    property Font: TPdfFont
      read fFont write fFont;
    /// retrieve or set the current page width, in PDF coordinates of 1/72 inch
    property PageWidth: integer
      read GetPageWidth write SetPageWidth;
    /// retrieve or set the current page height, in PDF coordinates of 1/72 inch
    property PageHeight: integer
      read GetPageHeight write SetPageHeight;
    /// retrieve or set the paper orientation (landscape = width > height)
    // - setting this property swaps the current page width and height
    // - default (false) = portrait orientation (height > width)
    // - affects the page's coordinate system and rendering layout
    property PageLandscape: boolean
      read GetPageLandscape write SetPageLandscape;
  end;

  /// the text state of a page TPdfCanvas.GSave keeps, as q saves it
  // - with the line width, which widens a Figure's /BBox
  TPdfTextStateSaved = record
    Font: TPdfFont;
    FontSize, WordSpace, CharSpace, HorizontalScaling, Leading: single;
    LineWidth: single;
    FontReselect: boolean;
  end;
  TPdfTextStateSavedDynArray = array of TPdfTextStateSaved;

  /// access to the PDF Canvas, used to draw on the page
  TPdfCanvas = class
  protected
    fContents: TPdfStream;
    fPage: TPdfPage;
    fPageFontList: TPdfDictionary;
    fDoc: TPdfDocument;
    // = 72/fDoc.fScreenLogPixels
    fFactor: single;
    // = ViewSize.cx/WinSize.cx*fFactor
    fFactorX: single;
    // = ViewSize.cy/WinSize.cy*fFactor
    fFactorY: single;
    // = (MulDiv(ViewOrg.x, WinSize.cx, ViewSize.cx) - WinOrg.x)*fFactor
    fOffsetX: single;
    // = FHeight - (MulDiv(ViewOrg.y, WinSize.cy, ViewSize.cy) - WinOrg.y)*fFactor
    fOffsetY: single;
    // = XOff,YOff parameters specified in RenderMetaFile()
    fOffsetXDef, fOffsetYDef: single;
    // WorldTransform factor and offs
    fWorldFactorX, fWorldFactorY, fWorldOffsetX, fWorldOffsetY, fAngle,
      fWorldOffsetCos, fWorldOffsetSin: single;
    fDevScaleX, fDevScaleY: single;
    fWinSize, fViewSize: TSize;
    fWinOrg, fViewOrg: TPoint;
    fMappingMode: integer;
    fEmfBounds: TRect;
    fPrinterPxPerInch: TPoint;
    fNewPath: boolean;
    /// true between BeginArtifact and EndArtifact
    fArtifactOpen: boolean;
    /// number of BeginMarkedContent (layers) not ended yet
    fMarkedContentDepth: integer;
    /// true while a path object is wrapped in /Artifact BMC by
    // BeginPathArtifact, until its painting operator
    fPathArtifact: boolean;
    /// current line width, to widen a Figure's /BBox by half a stroke
    fLineWidth: single;
    /// number of open GSave (q) on the current page
    fGStateDepth: integer;
    /// number of GRestore (Q) written so far
    fGStateRestores: cardinal;
    // the text state of the page at each fGStateDepth: Q restores Tf and Tw,
    // which the page caches - SetPdfFont skips a Tf by it, and the TJ
    // adjustments of Type0 text are computed from it
    fTextStateSaved: TPdfTextStateSavedDynArray;
    // a Q restored a state without font: Tf is written again before text
    fFontReselect: boolean;
    /// fGStateDepth + 1 at which ConcatToCTM changed the CTM, 0 if unchanged
    // - coordinates are then no longer in page space and cannot extend a
    // Figure's /BBox
    fCTMDepth: integer;
    /// if text must be rendered from right to left (RTL paragraph direction)
    // - only the direction: it takes effect while TPdfDocument.UseUniscribe
    // switches shaping on, with Uniscribe (Windows) and HarfBuzz (Unix/macOS)
    fRightToLeftText: boolean;
    /// parameters taken from RenderMetaFile() call
    fUseMetaFileTextPositioning: TPdfCanvasRenderMetaFileTextPositioning;
    fUseMetaFileTextClipping: TPdfCanvasRenderMetaFileTextClipping;
    fKerningHScaleBottom: single;
    fKerningHScaleTop: single;
    // result := fOffsetX + (X * fFactorX);
    // write Tf again if fFontReselect, before text
    procedure ReselectFont;
    function I2X(X: integer): single;
    function S2X(X: single): single;
    // result := fOffsetY - Y * fFactorY;
    function I2Y(Y: integer): single;
    function S2Y(Y: single): single;
    // true when the content written now lies inside a marked-content sequence
    function InMarkedContent: boolean;
    // Tagged PDF: a path object outside any struct region is decoration, and
    // PDF/UA requires it to be marked as /Artifact - called by every path
    // construction operator, so the sequence encloses the whole path object
    procedure BeginPathArtifact;
    // closes the sequence of BeginPathArtifact - called by the operators
    // which end a path object, i.e. painting and 'n'
    procedure EndPathArtifact;
    // raise if a struct region, an artifact or a layer is open: its BDC/BMC
    // and EMC would land in two content streams
    procedure CheckNoOpenContent;
    // raise on a form canvas: its MCIDs would be filed under a page
    procedure CheckStructOnPage;
    // raise under PDF/A: its only output intent is RGB (ISO 19005-1 6.2.3.3,
    // -2/-3 6.2.4.3)
    procedure CheckCmykAllowed;
    // extend the /BBox of every Figure open on the struct stack
    procedure ExtendFigure(x1, y1, x2, y2: single);
    // extend it by one path point, widened by half the line width
    procedure ExtendFigurePoint(x, y: single);
    // wrapper calling I2X/S2X and I2Y/S2Y for conversion
    procedure LineToI(x, y: integer);
    procedure LineToS(x, y: single);
    procedure MoveToI(x, y: integer);
    procedure MoveToS(x, y: single);
    procedure CurveToCI(x1, y1, x2, y2, x3, y3: integer);
    procedure RoundRectI(x1, y1, x2, y2, cx, cy: integer);
    procedure ArcI(centerx, centery, W, H, Sx, Sy, Ex, Ey: integer;
      clockwise: boolean; arctype: TPdfCanvasArcType; var position: TPoint);
    function BoxI(const Box: TRect; Normalize: boolean): TPdfBox;
      {$ifdef HASINLINE}inline;{$endif}
    procedure PointI(x, y: single);
      {$ifdef HASINLINE}inline;{$endif}
    function RectI(const Rect: TRect; Normalize: boolean): TPdfRect;
    // size of one device pixel of the metafile, in logical units - negative
    // when the mapping mirrors that axis
    function DevPixelX: single;
    function DevPixelY: single;
    // inclusive-inclusive GDI box (EMR_RECTANGLE, EMR_ELLIPSE)
    function BoxInclI(Box: TRect): TPdfBox;
    // r normalized, one device pixel added on the device's right and bottom
    procedure AddDevicePixel(var r: TPdfRect);
    // exclusive GDI box (FillRect = EMR_BITBLT PATCOPY)
    function BoxExclI(Box: TRect): TPdfBox;
    procedure DrawXObjectPrepare(const AXObjectName: PdfString);
    procedure XObjectTextStateDefault;
    // wrappers about offset calculation
    function ViewOffsetX(X: single): single;
    function ViewOffsetY(Y: single): single;
    property WorldFactorX: single
      read fWorldFactorX write fWorldFactorX;
    property WorldFactorY: single
      read fWorldFactorY write fWorldFactorY;
    // property getters
    function GetDoc: TPdfDocument;
      {$ifdef HASINLINE}inline;{$endif}
    function GetPage: TPdfPage;
      {$ifdef HASINLINE}inline;{$endif}
  public
    /// create the PDF canvas instance
    constructor Create(APdfDoc: TPdfDocument);

    /// pushes a copy of the entire graphics state onto the stack
    procedure GSave;                                             {  q   }
    /// restores the entire graphics state to its former value by popping
    // it from the stack
    procedure GRestore;                                          {  Q   }
    /// Modify the CTM by concatenating the specified matrix
    // - The current transformation matrix (CTM) maps positions from user
    // coordinates to device coordinates
    // - This matrix is modified by each application of the ConcatToCTM method
    // - CTM Initial value is  a matrix that transforms default user coordinates
    // to device coordinates
    // - since floating-point precision does make sense for a transformation
    // matrix, we added a custom decimal number parameter here
    procedure ConcatToCTM(a, b, c, d, e, f: single; Decimals: cardinal = 6); {  cm  }

    /// Set the flatness tolerance in the graphics state
    // - see Section 6.5.1, "Flatness Tolerance" of the PDF 1.3 reference:
    // The flatness tolerance controls the maximum permitted distance in
    // device pixels between the mathematically correct path and an
    // approximation constructed from straight line segments
    // - Flatness is a number in the range 0 to 100; a value of 0 specifies
    // the output device's default flatness tolerance
    procedure SetFlat(flatness: byte);                           {  i   }
    /// Set the line cap style in the graphics state
    // - The line cap style specifies the shape to be used at the
    // ends of open subpaths (and dashes, if any) when they are stroked
    procedure SetLineCap(linecap: TLineCapStyle);                {  J   }
    /// Set the line dash pattern in the graphics state
    // - The line dash pattern controls the pattern of dashes and gaps
    // used to stroke paths. It is specified by a dash array and a dash phase.
    // The dash array's elements are numbers that specify the lengths of
    // alternating dashes and gaps; the dash phase specifies the distance into
    // the dash pattern at which to start the dash. The elements of both the
    // dash array and the dash phase are expressed in user space units.
    // Before beginning to stroke a path, the dash array is cycled through,
    // adding up the lengths of dashes and gaps. When the accumulated length
    // equals the value specified by the dash phase, stroking of the path begins,
    // using the dash array cyclically from that point onward.
    procedure SetDash(const aarray: array of integer; phase: integer = 0); {  d   }
    /// Set the line join style in the graphics state
    // - The  line join style specifies the shape to be used at the
    // corners of paths that are stroked
    procedure SetLineJoin(linejoin: TLineJoinStyle);             {  j   }
    /// Set the line width in the graphics state
    // - The line width parameter specifies the thickness of the line used
    // to stroke a path. It is a nonnegative number expressed in user space
    // units; stroking a path entails painting all points whose perpendicular
    // distance from the path in user space is less than or equal to half the
    // line width. The effect produced in device space depends on the current
    // transformation matrix (CTM) in effect at the time the path is stroked.
    // If the CTM specifies scaling by different factors in the x and y
    // dimensions, the thickness of stroked lines in device space will vary
    // according to their orientation. The actual line width achieved can differ
    // from the requested width by as much as 2 device pixels, depending on
    // the positions of lines with respect to the pixel grid.
    procedure SetLineWidth(linewidth: single);                   {  w   }
    /// Set the miter limit in the graphics state
    // - When two line segments meet at a sharp angle and mitered joins have been
    // specified as the line join style, it is possible for the miter to extend
    // far beyond the thickness of the line stroking the path. The miter limit
    // imposes a maximum on the ratio of the miter length to the line width.
    // When the limit is exceeded, the join is converted from a miter to a bevel
    procedure SetMiterLimit(miterlimit: single);                 {  M   }

    /// change the current coordinates position
    // - Begin a new subpath by moving the current point to coordinates
    // (x, y), omitting any connecting line segment. If the previous path
    // construction operator in the current path was also MoveTo(), the new MoveTo()
    // overrides it; no vestige of the previous MoveTo() call remains in the path.
    procedure MoveTo(x, y: single);                              {  m   }
    /// Append a straight line segment from the current point to the point (x, y).
    // -  The new current point is (x, y)
    procedure LineTo(x, y: single);                              {  l   }
    /// Append a cubic Bezier curve to the current path
    // - The curve extends from the current point to the point (x3, y3),
    // using (x1, y1) and (x2, y2) as the Bezier control points
    // - The new current point is (x3, y3)
    procedure CurveToC(x1, y1, x2, y2, x3, y3: single);          {  c   }
    /// Append a cubic Bezier curve to the current path
    // - The curve extends from the current point to the point (x3, y3),
    // using the current point and (x2, y2) as the Bezier control points
    // - The new current point is (x3, y3)
    procedure CurveToV(x2, y2, x3, y3: single);                  {  v   }
    /// Append a cubic Bezier curve to the current path
    // - The curve extends from the current point to the point (x3, y3),
    // using (x1, y1) and (x3, y3) as the Bezier control points
    // - The new current point is (x3, y3)
    procedure CurveToY(x1, y1, x3, y3: single);                  {  y   }
    /// Append a rectangle to the current path as a complete subpath, with
    // lower-left corner (x, y) and dimensions  width and  height in user space
    procedure Rectangle(x, y, width, height: single);            {  re  }
    /// Close the current subpath by appending a straight line segment
    // from the current point to the starting point of the subpath
    // - This operator terminates the current subpath; appending another
    // segment to the current path will begin a new subpath, even if the new
    // segment begins at the endpoint reached by the h operation
    // - If the current subpath is already closed or the current path is empty,
    // it does nothing
    procedure Closepath;                                         {  h   }
    /// End the path object without filling or stroking it
    // - This operator is a "path-painting no-op", used primarily for the
    // side effect of changing the clipping path
    procedure NewPath;                                           {  n   }
    /// Stroke the path
    procedure Stroke;                                            {  S   }
    /// Close and stroke the path
    // - This operator has the same effect as the sequence ClosePath; Stroke;
    procedure ClosePathStroke;                                   {  s   }
    /// Fill the path, using the nonzero winding number rule to determine
    // the region to fill
    procedure Fill;                                              {  f   }
    /// Fill the path, using the even-odd rule to determine the region to fill
    procedure EoFill;                                            {  f*  }
    /// Fill and then stroke the path, using the nonzero winding number rule
    // to determine the region to fill
    // - This produces the same result as constructing two identical path
    // objects, painting the first with Fill and the second with Stroke. Note,
    // however, that the filling and stroking portions of the operation consult
    // different values of several graphics state parameters, such as the color
    procedure FillStroke;                                        {  B   }
    /// Close, fill, and then stroke the path, using the nonzero winding number
    // rule to determine the region to fill
    // - This operator has the same effect as the sequence ClosePath; FillStroke;
    procedure ClosepathFillStroke;                               {  b   }
    /// Fill and then stroke the path, using the even-odd rule to determine
    // the region to fill
    // - This operator produces the same result as FillStroke, except that
    // the path is filled as if with Eofill instead of Fill
    procedure EofillStroke;                                      {  B*  }
    /// Close, fill, and then stroke the path, using the even-odd rule to
    // determine the region to fill
    // - This operator has the same effect as the sequence Closepath; EofillStroke;
    procedure ClosepathEofillStroke;                             {  b*  }
    /// Nonzero winding clipping path set
    // - Modify the current clipping path by intersecting it with the current path,
    // using the nonzero winding number rule to determine which regions
    // lie inside the clipping path
    // - The graphics state contains a clipping path that limits the regions of
    // the page affected by painting operators. The closed subpaths of this path
    // define the area that can be painted. Marks falling inside this area will
    // be applied to the page; those falling outside it will not. (Precisely what
    // is considered to be inside a path is discussed under "Filling", above.)
    // - The initial clipping path includes the entire page. Both clipping path
    // methods (Clip and EoClip) may appear after the last path construction operator
    // and before the path-painting operator that terminates a path object.
    // Although the clipping path operator appears before the painting operator,
    // it does not alter the clipping path at the point where it appears. Rather,
    // it modifies the effect of the succeeding painting operator. After the path
    // has been painted, the clipping path in the graphics state is set to the
    // intersection of the current clipping path and the newly constructed path.
    procedure Clip;                                              {  W   }
    /// Even-Odd winding clipping path set
    // - Modify the current clipping path by intersecting it with the current path,
    // using the even-odd rule to determine which regions lie inside the clipping path
    procedure EoClip;                                            {  W*  }

    /// Set the character spacing
    // - CharSpace is a number expressed in unscaled text space units.
    // - Character spacing is used by the ShowText and ShowTextNextLine methods
    // - Default value is 0
    procedure SetCharSpace(charSpace: single);                   {  Tc  }
    /// Set the word spacing
    // - WordSpace is a number expressed in unscaled text space units
    // - word spacing is used by the ShowText and ShowTextNextLine methods
    // - Default value is 0
    procedure SetWordSpace(wordSpace: single);                   {  Tw  }
    /// Set the horizontal scaling to (scale/100)
    // - hScaling is a number specifying the percentage of the normal width
    // - Default value is 100 (e.g. normal width)
    // - not clamped: TPdfPage.HorizontalScaling clamps to 10..300, this
    // method writes and measures the value it is given
    procedure SetHorizontalScaling(hScaling: single);              {  Tz  }
    /// Set the text leading, Tl, to the specified leading value
    // - leading which is a number expressed in unscaled text space units;
    // it specifies the vertical distance between the baselines of adjacent
    // lines of text
    // - Text leading is used only by the MoveToNextLine and ShowTextNextLine methods
    // - you can force the next line to be just below the current one by calling:
    // ! SetLeading(Attributes.FontSize);
    // - Default value is 0
    procedure SetLeading(leading: single);                       {  TL  }
    /// Set the font, Tf, to  font and the font size, Tfs , to size.
    // - font is the name of a font resource in the Font subdictionary of the
    // current resource dictionary (e.g. 'F0')
    // - size is a number representing a scale factor
    // - There is no default value for either font or size; they must be specified
    // using this method before any text is shown
    procedure SetFontAndSize(const fontshortcut: PdfString; size: single);    {  Tf  }
      {$ifdef HASINLINE}inline;{$endif}
    /// Set the text rendering mode
    // - the text rendering mode determines whether text is stroked, filled,
    // or used as a clipping path
    procedure SetTextRenderingMode(mode: TTextRenderingMode);    {  Tr  }
    /// Set the text rise, Trise, to the specified value
    // - rise is a number expressed in unscaled text space units, which
    // specifies the distance, in unscaled text space units, to move the
    // baseline up or down from its default location. Positive values of
    // text rise move the baseline up. Adjustments to the baseline are
    // useful for drawing superscripts or subscripts. The default location of
    // the baseline can be restored by setting the text rise to 0.
    // - Default value is 0
    procedure SetTextRise(rise: single);                         {  Ts  }
    /// Begin a text object
    // - Text objects cannot be nested
    procedure BeginText;                   {  BT  }
     {$ifdef HASINLINE}inline;{$endif}
    /// End a text object, discarding the text matrix
    procedure EndText;                     {  ET  }
      {$ifdef HASINLINE}inline;{$endif}
    /// Move to the start of the next line, offset from the start of the current
    // line by (tx ,ty)
    // - tx and ty are numbers expressed in unscaled text space units
    procedure MoveTextPoint(tx, ty: single); {  Td  }
      {$ifdef HASINLINE}inline;{$endif}
    /// set the Text Matrix to a,b,c,d and the text line Matrix x,y
    procedure SetTextMatrix(a, b, c, d, x, y: single);           {  Tm  }
    /// Move to the start of the next line
    procedure MoveToNextLine;                                    {  T*  }
    {$ifdef HASVARUSTRING}
    /// Show a text string
    // - text is expected to be Unicode encoded
    // - if NextLine is true, moves to the next line and show a text string;
    // in this case, method as the same effect as MoveToNextLine; ShowText(s);
    procedure ShowText(const text: UnicodeString; NextLine: boolean = false);
      overload; inline; {  Tj  or ' }
    {$endif HASVARUSTRING}
    /// Show a text string
    // - text is expected to be Ansi-Encoded, in the current CharSet; if
    // some Unicode or MBCS conversion is necessary, it will be notified to the
    // corresponding
    // - if NextLine is true, moves to the next line and show a text string;
    // in this case, method as the same effect as MoveToNextLine; ShowText(s);
    procedure ShowText(const text: PdfString; NextLine: boolean = false);
      overload; {  Tj  or ' }
    /// Show an Unicode Text string
    // - if NextLine is true, moves to the next line and show a text string;
    // in this case, method as the same effect as MoveToNextLine; ShowText(s);
    procedure ShowText(PW: PWideChar; NextLine: boolean = false); overload;
      {$ifdef HASINLINE} inline;{$endif}
    /// Show an Unicode Text string, encoded as Glyphs or the current font
    // - PW must follow the ETO_GLYPH_INDEX layout, i.e. refers to an array as
    // returned from the GetCharacterPlacement: all glyph indexes are 16-bit values
    procedure ShowGlyph(PW: PWord; Count: integer);
      {$ifdef HASINLINE}inline;{$endif}
    /// Paint the specified XObject
    procedure ExecuteXObject(const xObject: PdfString);                   {  Do  }

    /// Set the color space to a Device-dependent RGB value
    // - this method set the color to use for nonstroking operations
    procedure SetRGBFillColor(Value: TPdfColor);                 {  rg  }
    /// Set the color space to a Device-dependent RGB value
    // - this method set the color to use for stroking operations
    procedure SetRGBStrokeColor(Value: TPdfColor);               {  RG  }
    /// Set the color space to a CMYK percent value
    // - this method set the color to use for nonstroking operations
    // - raises EPdfInvalidOperation under PDF/A, whose output intent is RGB
    procedure SetCMYKFillColor(C, M, Y, K: integer);                 {  k  }
    /// Set the color space to a CMYK value
    // - this method set the color to use for stroking operations
    // - raises EPdfInvalidOperation under PDF/A, whose output intent is RGB
    procedure SetCMYKStrokeColor(C, M, Y, K: integer);               {  K  }
    /// Set the fill (non-stroking) opacity via an ExtGState graphics state
    // - Value is clamped to [0..1]: 0=fully transparent, 1=fully opaque
    // - emits a named ExtGState entry (/ca operator) into page resources
    // - raises FileFormat to pdf14 at least
    procedure SetFillAlpha(Value: single);
    /// Set the stroke opacity via an ExtGState graphics state
    // - Value is clamped to [0..1]: 0=fully transparent, 1=fully opaque
    // - emits a named ExtGState entry (/CA operator) into page resources
    // - raises FileFormat to pdf14 at least
    procedure SetStrokeAlpha(Value: single);

    /// assign the canvas to the specified page
    // - raises EPdfInvalidOperation while a struct region, a BeginArtifact or
    // a layer is open on the current page (TPdfDocument.AddPage too): close
    // or suspend it first - a struct container (Table, L...) may stay open,
    // and a path's automatic artifact is closed here
    procedure SetPage(APage: TPdfPage); virtual;
    /// set the current font for the PDF Canvas
    procedure SetPdfFont(AFont: TPdfFont; ASize: single);
    /// set the current font for the PDF Canvas
    // - expect the font name to be either a standard embedded font
    // ('Helvetica','Courier','Times') or its Windows equivalency (i.e.
    // 'Arial','Courier New','Times New Roman'), either a UTF-8 encoded
    // true Type font name available on the system
    // - if no CharSet is specified (i.e. if it remains -1), the current document
    // CharSet parameter is used - DEFAULT_CHARSET for a Chinese, Japanese,
    // Korean or Thai document: GDI would ignore the name of a font without
    // that charset
    function SetFont(const AName: RawUtf8; ASize: single; AStyle: TPdfFontStyles;
      ACharSet: integer = -1; AForceTtf: integer = -1;
      AIsFixedWidth: boolean = false): TPdfFont; overload;
    {$ifdef OSWINDOWS}
    /// set the current font for the PDF Canvas
    // - this method use the Win32 structure that defines the characteristics
    // of the logical font
    function SetFont(
      ADC: HDC; const ALogFont: TLogFontW; ASize: single): TPdfFont; overload;
    {$endif OSWINDOWS}

    /// show some text at a specified page position
    procedure TextOut(X, Y: single; const Text: PdfString);
    /// show some unicode text at a specified page position
    procedure TextOutW(X, Y: single; PW: PWideChar);
    /// show the text in the specified rectangle and alignment
    // - optional clipping can be applied
    procedure TextRect(ARect: TPdfRect; const Text: PdfString;
      Alignment: TPdfAlignment; Clipping: boolean);
    /// show the text in the specified rectangle and alignment
    // - text can be multiline, separated by CR + LF (i.e. #13#10)
    // - text can optionaly word wrap
    // - note: this method only work with embedded fonts by now, not true type
    // fonts (because it use text width measuring)
    procedure MultilineTextRect(ARect: TPdfRect; const Text: PdfString;
      WordWrap: boolean);
    /// draw the specified object (typicaly an image) with stretching
    // - a form is drawn with the default Tc, Tw, Tz and TL, which its own
    // canvas assumed, whatever this canvas has set (Ts and Tr: inherited)
    procedure DrawXObject(X, Y, AWidth, AHeight: single;
      const AXObjectName: PdfString);
    /// draw the specified object (typicaly an image) with stretching and clipping
    // - a form is drawn with the default Tc, Tw, Tz and TL, as by DrawXObject
    procedure DrawXObjectEx(X, Y, AWidth, AHeight: single;
      ClipX, ClipY, ClipWidth, ClipHeight: single; const AXObjectName: PdfString);
    /// draw an ellipse
    // - use Bezier curves internaly to draw the ellipse
    procedure Ellipse(x, y, width, height: single);
    /// draw a rounded rectangle
    // - use Bezier curves internaly to draw the rounded rectangle
    // - cx/cy are the corner's full width and height, signed as x2 - x1 and
    // y2 - y1; one larger than the box is clamped to it, so the shape stays
    // inside the box
    procedure RoundRect(x1, y1, x2, y2, cx, cy: single);
    /// calculate width of specified text according to current Canvas attributes
    // - works with MBCS strings
    function TextWidth(const Text: PdfString): single;
    /// calculate width of specified text according to current Canvas attributes
    // - this function compute the raw width of the specified text, and won't
    // use HorizontalScaling, CharSpace nor WordSpace in its calculation
    function UnicodeTextWidth(PW: PWideChar): single;
    /// calculate the number of chars which can be displayed in the specified
    // width, according to current attributes
    // - this function is compatible with MBCS strings, and returns the
    // byte count of the characters that fit, not their glyph count:
    // copy(Text, 1, result) is the text that fits
    function MeasureText(const Text: PdfString; AWidth: single): integer;
    /// get the index of the next word in the supplied text
    // - this function is compatible with MBCS strings, and returns
    // the index in Text, not the glyphs index
    function GetNextWord(const S: PdfString; var Index: integer): PdfString;
    /// starts optional content (layer)
    // - Group must be registered with TPdfDocument.CreateOptionalContentGroup
    // - each BeginMarkedContent must have a corresponding EndMarkedContent
    // - nested BeginMarkedContent/EndMarkedContent are possible
    // - useful for creating multi-layer PDFs where content can be toggled on/off
    procedure BeginMarkedContent(Group: TPdfOptionalContentGroup);
    /// ends optional content (layer)
    // - must be called after BeginMarkedContent to properly close the marked content section
    // - mismatch of Begin/End pairs will result in invalid PDF
    procedure EndMarkedContent;
    /// open a Tagged PDF marked content section (BDC operator)
    // - only writes when TPdfDocument.Tagged=true
    // - auto-increments the per-page MCID counter and registers the struct element
    // - must be paired with EndStructContent
    // - AAltText is written to the properties dict as /Alt for Figure elements
    // - raises EPdfInvalidOperation on the canvas of a form XObject (so do
    // BeginStructGroup, ContinueStructContent and ResumeStructContent)
    procedure BeginStructContent(ARole: TPdfStructRole;
      const AAltText: RawUtf8 = '');
    /// open a Tagged PDF struct element without any marked-content region
    // - for a paragraph whose inline runs own the regions: a plain run adds
    // one to this element via ContinueStructContent, a styled run becomes a
    // nested Span, and /K then lists both in reading order
    // - must be paired with EndStructContent, as BeginStructContent is
    procedure BeginStructGroup(ARole: TPdfStructRole);
    /// open one more marked-content region for the innermost open element
    // - does nothing when that element already has an open region
    procedure ContinueStructContent;
    /// close the marked-content region of the innermost open element, which
    // stays open as the parent of the elements nested next
    // - does nothing when that element has no open region
    procedure SuspendStructContent;
    /// close a Tagged PDF marked content section (EMC operator)
    // - only writes when TPdfDocument.Tagged=true
    procedure EndStructContent;
    /// index of the struct element opened by the last BeginStructContent
    // - to be passed to ResumeStructContent, -1 when Tagged=false
    function LastStructContent: integer;
    /// reopen an already closed struct element on the current page
    // - emits a new BDC region with a fresh MCID which is added to the very
    // same element, so one logical block split by a page break stays one tag
    // - must be paired with EndStructContent, as BeginStructContent is
    // - AOpenRegion=false reopens the element without a region, as
    // BeginStructGroup does
    procedure ResumeStructContent(AStructIndex: integer;
      AOpenRegion: boolean = true);
    /// open an /Artifact marked-content sequence (BMC operator)
    // - for content which a reader has to skip, e.g. a table header row
    // repeated on a continuation page, or a running page header
    // - only writes when TPdfDocument.Tagged=true; no struct element may be
    // opened before the matching EndArtifact
    // - path objects drawn outside any struct region are wrapped
    // automatically, so decoration does not need this call
    procedure BeginArtifact;
    /// close the sequence opened by BeginArtifact (EMC operator)
    procedure EndArtifact;
  public
    /// retrieve the current Canvas content stream, i.e. where the PDF
    // commands are to be written to
    property Contents: TPdfStream
      read fContents;
    /// retrieve the current Canvas Page
    property Page: TPdfPage
      read GetPage;
    /// retrieve the associated PDF document instance which created this Canvas
    property Doc: TPdfDocument
      read GetDoc;
    /// number of GSave (q) open on the current page, 0 at its start
    property GStateDepth: integer
      read fGStateDepth;
    /// number of GRestore (Q) written, on any page
    // - a cache of graphics state above this canvas, written at a GStateDepth
    // above 0, may be stale once this changes: a Q may have undone it
    property GStateRestores: cardinal
      read fGStateRestores;
    /// if text must be rendered from right to left (RTL paragraph direction)
    // - only the direction: it takes effect while TPdfDocument.UseUniscribe
    // switches shaping on, with Uniscribe (Windows) and HarfBuzz (Unix/macOS)
    property RightToLeftText: boolean
      read fRightToLeftText write fRightToLeftText;
  end;

  {$M+}
  /// common ancestor to all dictionary wrapper classes
  TPdfDictionaryWrapper = class
  protected
    fData: TPdfDictionary;
    function GetHasData: boolean;
      {$ifdef HASINLINE} inline; {$endif}
    procedure SetData(AData: TPdfDictionary);
  public
    /// the associated dictionary, containing all data
    property Data: TPdfDictionary
      read fData write SetData;
    /// return true if has any data stored within
    property HasData: boolean
      read GetHasData;
  end;
  {$M-}

  /// a dictionary wrapper class for the PDF document information fields
  // - all values use the RTL string type, and will be encoded
  // as Unicode if necessary
  TPdfInfo = class(TPdfDictionaryWrapper)
  protected
    fCustomMetadata: RawUtf8;
    function GetAuthor: string;
    procedure SetAuthor(const Value: string);
    function GetCreationDate: TDateTime;
    procedure SetCreationDate(Value: TDateTime);
    function GetCreator: string;
    procedure SetCreator(const Value: string);
    function GetKeywords: string;
    procedure SetKeywords(const Value: string);
    function GetSubject: string;
    procedure SetSubject(const Value: string);
    function GetTitle: string;
    procedure SetTitle(const Value: string);
    function GetModDate: TDateTime;
    procedure SetModDate(Value: TDateTime);
  public
    /// the PDF document Author
    property Author: string
      read GetAuthor write SetAuthor;
    /// the PDF document Creation Date
    // - in UTC, as written in /Info and XMP with the 'Z' of UT: by default
    // NowUtc at TPdfDocument.Create or NewDoc
    property CreationDate: TDateTime
      read GetCreationDate write SetCreationDate;
    /// the Software or Library name which created this PDF document
    property Creator: string
      read GetCreator write SetCreator;
    /// the PDF document associated key words
    property Keywords: string
      read GetKeywords write SetKeywords;
    /// the PDF document modification date
    // - in UTC, as CreationDate: by default NowUtc at the save, unless the
    // ForceModDate of SaveToStream or SaveToStreamDirectBegin gives it
    property ModDate: TDateTime
      read GetModDate write SetModDate;
    /// the PDF document subject
    property Subject: string
      read GetSubject write SetSubject;
    /// the PDF document title
    property Title: string
      read GetTitle write SetTitle;
    /// allow to add some custom XMP metadata for PDFA/1
    // - may be used e.g. to generate ZUGFeRD-PDF content
    property CustomMetadata: RawUtf8
     read fCustomMetadata write fCustomMetadata;
  end;

  /// a dictionary wrapper class for the PDF document catalog fields
  // - It contains references to other objects defining the document's contents,
  // outline, article threads (PDF 1.1), named destinations, and other attributes.
  // In addition, it contains information about how the document should be displayed
  // on the screen, such as whether its outline and thumbnail page images should be
  // displayed automatically and whether some location other than the first page
  // should be shown when the document is opened
  TPdfCatalog = class(TPdfDictionaryWrapper)
  protected
    fOpenAction: TPdfDestination;
    fOwner: TPdfDocument;
    procedure SetPageLayout(Value: TPdfPageLayout);
    procedure SetPageMode(Value: TPdfPageMode);
    procedure SetNonFullScreenPageMode(Value: TPdfPageMode);
    procedure SetViewerPreference(Value: TPdfViewerPreferences);
    procedure SetPages(APages: TPdfDictionary);
    function GetPageLayout: TPdfPageLayout;
    function GetPageMode: TPdfPageMode;
    function GetNonFullScreenPageMode: TPdfPageMode;
    function GetViewerPreference: TPdfViewerPreferences;
    function GetPages: TPdfDictionary;
  protected
    procedure SaveOpenAction;
  public
    /// a Destination to be displayed when the document is opened
    property OpenAction: TPdfDestination
      read fOpenAction write fOpenAction;
    /// The page layout to be used when the document is opened
    property PageLayout: TPdfPageLayout
      read GetPageLayout write SetPageLayout;
    /// Page mode determines how the document should appear when opened
    property NonFullScreenPageMode: TPdfPageMode
      read GetNonFullScreenPageMode write SetNonFullScreenPageMode;
    /// Page mode determines how the document should appear when opened
    property PageMode: TPdfPageMode
      read GetPageMode write SetPageMode;
    /// A viewer preferences dictionary specifying the way the document is to be
    // displayed on the screen
    // - If this entry is absent, viewer applications should use their own current
    // user preference settings
    property ViewerPreference: TPdfViewerPreferences
      read GetViewerPreference write SetViewerPreference;
    /// The page tree node that is the root of the document's page tree
    // - Required, must be an indirect reference
    // - you can set a value to it in order to add some nested pages
    property Pages: TPdfDictionary
      read GetPages write SetPages;
  end;

  /// a generic PDF font object
  TPdfFont = class(TPdfDictionaryWrapper)
  protected
    fName: PdfString;
    fShortCut: PdfString;
    fFirstChar, fLastChar: integer;
    fDefaultWidth: cardinal;
    fAscent, fDescent: integer;
    fUnicode: boolean;
    /// index in TrueTypeFontsIndex[] + 1, 0 if not a TPdfFontTrueType
    // - same TPdfFontTrueType index may appear multiple times in the font list,
    // e.g. with normal, bold and/or italic attributes
    // - this hidden property is used by TPdfDocument for faster font list handling
    fTrueTypeFontsIndex: integer;
    /// contains a bit for every WinAnsi encoded char
    // - encoding in TPdfFont, even if used by TPdfFontWinAnsi descendent only
    fWinAnsiUsed: TSynAnsicharSet;
  public
    /// create the PDF font object instance
    // - ARegister = false keeps its dictionary out of the file: the font is
    // internal, its owner frees the dictionary
    constructor Create(AXref: TPdfXref; const AName: PdfString;
      ARegister: boolean = true);
    /// mark some WinAnsi char as used
    procedure AddUsedWinAnsiChar(aChar: AnsiChar);
      {$ifdef HASINLINE}inline;{$endif}
    /// retrieve the width of a specified character
    // - implementation of this method is either WinAnsi (by TPdfFontWinAnsi),
    // either compatible with MBCS strings (TPdfFontCIDFontType2)
    // - return 0 by default (descendant must handle the Ansi charset)
    function GetAnsiCharWidth(const AText: PdfString; APos: integer): integer; virtual;
    /// the internal PDF font name (e.g. 'Helvetica-Bold')
    // - postscript font names are inside the unit: these postscript names
    // could not match the "official" true Type font name, stored as
    // UTF-8 in fTrueTypeFonts
    property Name: PdfString
      read FName;
    /// the internal PDF shortcut (e.g. 'F3')
    property ShortCut: PdfString
      read FShortCut;
    /// is set to true if the font is dedicated to Unicode Chars
    property Unicode: boolean
      read fUnicode;
  end;

  PPdfWinAnsiWidth = ^TPdfWinAnsiWidth;
  TPdfWinAnsiWidth = array[#32..#255] of word;

  /// a generic PDF font object, handling at least WinAnsi encoding
  // - TPdfFontTrueType descendent will handle also Unicode chars,
  // for all WideChar which are outside the WinAnsi selection
  TPdfFontWinAnsi = class(TPdfFont)
  protected
    /// contain the Width array of the corresponding WinAnsi encoded char
    fWinAnsiWidth: PPdfWinAnsiWidth;
  public
    /// retrieve the width of a specified character
    // - implementation of this method expect WinAnsi encoding
    // - return the value contained in fWinAnsiWidth[] by default
    function GetAnsiCharWidth(const AText: PdfString; APos: integer): integer; override;
    /// release the used memory
    destructor Destroy; override;
  end;

  /// an embedded WinAnsi-Encoded standard Type 1 font
  // - handle Helvetica, Courier and Times font by now
  TPdfFontType1 = class(TPdfFontWinAnsi)
  protected
  public
    /// create a standard font instance, with a given name and char widths
    // - if WidthArray is nil, it will create a fixed-width font of 600 units
    // - WidthArray[0]=Ascent, WidthArray[1]=Descent, WidthArray[2..]=Width(#32..)
    constructor Create(AXref: TPdfXref; const AName: PdfString;
      WidthArray: PSmallIntArray); reintroduce;
  end;

  /// an embedded Composite CIDFontType2
  // - i.e. a CIDFont whose glyph descriptions are based on TrueType font technology
  // - typicaly handle Japan or Chinese standard fonts
  // - used with MBCS encoding, not WinAnsi
  TPdfFontCIDFontType2 = class(TPdfFont)
    { TODO: implement standard TPdfFontCIDFontType2 MBCS font }
  end;

  /// the points of a metafile record, for indexed access
  TPointArray = array[word] of TPoint;
  PPointArray = ^TPointArray;

  /// the 16-bit points of a metafile record, for indexed access
  TSmallPointArray = array[word] of TSmallPoint;
  PSmallPointArray = ^TSmallPointArray;

  /// The 'cmap' table begins with an index containing the table version number
  // followed by the number of encoding tables. The encoding subtables follow.
  TCmapHeader = packed record
    /// Version number (Set to zero)
    version: word;
    /// Number of encoding subtables
    numberSubtables: word;
  end;
  /// points to every 'cmap' encoding subtables
  TCmapSubTableArray = packed array[byte] of packed record
    /// Platform identifier
    platformID: word;
    /// Platform-specific encoding identifier
    platformSpecificID: word;
    /// Offset of the mapping table
    offset: cardinal;
  end;

  /// The 'hhea' table contains information needed to layout fonts whose
  // characters are written horizontally, that is, either left to right or
  // right to left
  TCmapHHEA = packed record
    version: integer;
    ascent: word;
    descent: word;
    lineGap: word;
    advanceWidthMax: word;
    minLeftSideBearing: word;
    minRightSideBearing: word;
    xMaxExtent: word;
    caretSlopeRise: SmallInt;
    caretSlopeRun: SmallInt;
    caretOffset: SmallInt;
    reserved: Int64;
    metricDataFormat: SmallInt;
    numOfLongHorMetrics: word;
  end;

  /// The 'head' table contains global information about the font
  TCmapHEAD = packed record
    version: integer;
    fontRevision: integer;
    checkSumAdjustment: cardinal;
    magicNumber: cardinal;
    flags: word;
    unitsPerEm: word;
    createdDate: Int64;
    modifiedDate: Int64;
    xMin: SmallInt;
    yMin: SmallInt;
    xMax: SmallInt;
    yMax: SmallInt;
    macStyle: word;
    lowestRec: word;
    fontDirection: SmallInt;
    indexToLocFormat: SmallInt;
    glyphDataFormat: SmallInt
  end;

  /// header for the 'cmap' Format 4 table
  // - this is a two-byte encoding format
  TCmapFmt4 = packed record
    format: word;
    length: word;
    language: word;
    segCountX2: word;
    searchRange: word;
    entrySelector: word;
    rangeShift: word;
  end;

  /// the groups of a 'cmap' format 12 table, clipped to the BMP: each maps
  // FirstCode..LastCode to FirstGlyph and the glyphs after it
  TCmapGroups = array of packed record
    FirstCode, LastCode, FirstGlyph: word;
  end;

  /// handle Unicode glyph description for a true Type Font
  // - cf http://www.microsoft.com/typography/OTSPEC/otff.htm#otttables
  // - handle Microsoft cmap format 4 encoding (i.e. most used
  // true type fonts on Windows)
  TPdfTtf = class
  protected
    // we use TWordDynArray for auto garbage collection and generic handling
    // - since the Ttf file is big endian, we swap all words at loading, to
    // be used directly by the Intel x86 code; integer (32-bit) values
    // must take care of this byte swapping
    fcmap, fhead, fhhea, fhmtx: TWordDynArray;
    // the bytes of the cmap table, which may be odd: fcmap ends with a pad
    fcmapSize: cardinal;
  public
    // these are pointers to the useful data of the true Type Font:
    /// Font header
    head: ^TCmapHEAD;
    /// Horizontal header
    hhea: ^TCmapHHEA;
    /// Character to glyph mapping (cmap) table, in format 4
    fmt4: ^TCmapFmt4;
    /// Start character code for each cmap format 4 segment
    startCode: PWordArray;
    /// End characterCode for each cmap format 4 segment
    endCode: PWordArray;
    /// Delta for all character codes in each cmap format 4 segment
    idDelta: PSmallIntArray;
    /// Offsets into glyphIndexArray or 0
    idRangeOffset: PWordArray;
    /// Glyph index array (arbitrary length)
    glyphIndexArray: PWordArray;
    /// true if the cmap read is the (3,0) one of a symbol font
    Symbol: boolean;
    /// true if the face has a (3,0) cmap, read or not
    SymbolCmap: boolean;
    /// the BMP part of a format 12 cmap, read when the face has no format 4
    Groups: TCmapGroups;
    /// true if the face has no (3,1) and no (3,0) cmap: a simple TrueType
    // font cannot reach its glyphs (ISO 32000-1 9.6.6.4)
    NoSimpleCmap: boolean;
    /// the glyphs of the face: a cmap entry at or past it is no glyph
    // - maxp.numGlyphs, fewer for a CID-keyed CFF with fewer charstrings;
    // 0 if unknown (CreateCmap of a face without maxp): no bound
    NumGlyphs: integer;
  protected
    // the glyph of aCode in the cmap read, not bound by NumGlyphs
    function CmapGlyph(aCode: cardinal): integer;
    // read the cmap of aFace: true with fmt4 and its arrays set, or Groups
    function LoadCmap(const aFace: IFontFace): boolean;
    // read the format 12 cmap of aFace into Groups: (3,10), (0,4), another (0,x)
    function LoadCmap12(const aFace: IFontFace): boolean;
    // glyphIndexArray[Index], 0 outside the table read
    function GlyphIndex(Index: PtrInt): integer;
  public
    /// create Unicode glyph description for a supplied true Type Font
    // - reads the tables of its face (aUnicodeTtf.fFace)
    // - this constructor will fill fUsedWide[] and fUsedWideChar of aUnicodeTtf
    // with every available unicode value, and its corresponding glyph and width
    constructor Create(aUnicodeTtf: TPdfFontTrueType); reintroduce;
    /// read the cmap of a face only, for GlyphOf
    constructor CreateCmap(const aFace: IFontFace);
    /// the glyph a code point has in the cmap read, 0 if none
    function GlyphOf(aCode: cardinal): integer;
    /// lower NumGlyphs to the charstrings of a CID-keyed CFF face: GlyphCode
    // writes a glyph past them as CID 0
    procedure BoundByCff(const Info: TPdfCffInfo);
    /// true if a cmap was read: format 4 or the BMP part of format 12
    function HasCmap: boolean;
  end;

  /// this dynamic array stores details about used unicode characters
  // - every used unicode character has its own width and glyph index in the
  // true type font content
  // - Used maps Width and Glyph fields, to quickly search if set
  TUsedWide = array of packed record
    case byte of
      0:
        (Width: word;
         Glyph: word;);
      1:
        (Used: integer;);
  end;

  /// handle TrueType Font
  // - handle both WinAnsi text and Unicode characters in two separate
  // TPdfFontTrueType instances (since PDF need two separate fonts with
  // diverse encoding)
  TPdfFontTrueType = class(TPdfFontWinAnsi)
  protected
    function GetWideCharUsed: boolean;
      {$ifdef HASINLINE}inline;{$endif}
  protected
    fStyle: TPdfFontStyles;
    fDoc: TPdfDocument;
    // note: fUsedWide[] and fUsedWideChar are used:
    // - in WinAnsi Fonts for glyphs used by ShowText
    // - in Unicode Fonts for all available glyphs from TPdfTtf values
    // - keyed by code point: 32-bit, for the planes beyond the BMP (R-32)
    fUsedWideChar: TSortedIntegerArray;
    fUsedWide: TUsedWide;
    // glyphs used without a code point of their own (shaped glyphs out of the
    // cmap), on the WinAnsi font: sorted indexes, and their widths in parallel
    // - kept apart from fUsedWideChar[], where the synthetic keys they had
    // collided with each other and with real characters
    fShapedGlyph: TSortedWordArray;
    fShapedWidth: TWordDynArray;
    // the code points of fUsedWideChar[] drawn, on the WinAnsi font - the
    // others were only measured, and give way in /ToUnicode (PdfUsedCodes)
    fDrawnCode: TSortedIntegerArray;
    // shared with the Unicode instance, released by reference counting
    fFace: IFontFace;
    fFixedWidth: boolean;
    fFontDescriptor: TPdfDictionary;
    fUnicodeFont: TPdfFontTrueType;
    fWinAnsiFont: TPdfFontTrueType;
    fIsSymbolFont: boolean;
    // 1-based index in fDoc.fFontSubsets[], 0 if this font is not subset
    fSubsetIndex: integer;
    // 'hmtx'/'head'/'hhea' cache for GlyphHmtxWidth, filled on first use
    fHmtx, fHmtxHead, fHmtxHhea: TWordDynArray;
    fHmtxChecked: boolean;
    // the 'CFF ' table of the face, read on first use by GetCff
    fCff: TPdfCffInfo;
    fCffRead: boolean;
    // the WinAnsi font of a CID-keyed or an embedded CFF face (Type0Only):
    // its dictionary is not in the file
    fInternal: boolean;
    // set on the WinAnsi font once its Type0 font was selected on a page
    fType0Used: boolean;
    // the WinAnsi characters the face does not map, read on first use by
    // WinAnsiMissing
    fWinAnsiMissing: set of AnsiChar;
    fWinAnsiMissingRead: boolean;
    // below are some bigger structures
    fLogFont: TFontRequest;
    fM: TFontMetrics;
    fOTM: TFontOutlineMetrics;
    procedure CreateAssociatedUnicodeFont;
    // true if the face does not map the WinAnsi character and a missing one
    // has a way out - the fallback font, or the PDF/A error: such a character
    // is drawn by glyph, not in the simple font
    function WinAnsiMissing(aAnsi: integer): boolean;
    // true if a character this font lacks is drawn by the fallback font
    function FallbackOn: boolean;
    /// true when GetWideCharWidth returns 0 for a character the face lacks,
    // not for a glyph whose advance is 0 (a combining mark)
    function WideCharMissing(aWideChar: WideChar): boolean;
    // the width of aWideChar in the fallback font: its advance there, or the
    // /DW of that font for one it lacks too - drawn as glyph 0, which /W
    // leaves out, so a viewer advances /DW
    function FallbackCharWidth(aWideChar: WideChar): integer;
    // raise the error of a face that cannot be embedded, with its way out
    procedure RaiseNotEmbeddable;
    // update font description from used chars
    procedure PrepareForSaving;
    // true if this font file is to be embedded into the PDF
    function IsEmbedded: boolean;
    // raise if the embedding was switched off after the text was drawn
    procedure CheckEmbeddingKept;
    // true for a symbol font, whose glyphs are reached through the (3,0) cmap
    function IsSymbolic: boolean;
    // the whole face as returned by the platform backend
    function GetFaceData(out aTtf: PdfString): boolean;
    // add the code points and glyphs used by this WinAnsi font to aRequest
    procedure AddToSubsetRequest(var aRequest: TFontSubsetRequest);
    // the subset of this font file, or nil if it is not subset
    function GetSubset: PPdfFontSubset;
    // low level add glyph (returns the real glyph index found, aGlyph if none)
    function GetAndMarkGlyphAsUsed(aGlyph: word): word;
    // mark the registered code points of aGlyph as drawn (fDrawnCode)
    procedure MarkGlyphDrawn(aGlyph: word);
    // register a glyph without a code point, see fShapedGlyph
    procedure AddShapedGlyph(aGlyph: word; aWidth: integer);
    // the glyphs used by this WinAnsi font, as /W and /ToUnicode list them
    procedure GetUsedGlyphs(out aKeys: TIntegerDynArray; out aUsed: TUsedWide);
    // register a shaped glyph with the advance width a shaper gave it
    // - used by AddShapedRun for a run with Advances (HarfBuzz): a glyph out
    // of the cmap gets the true 'hmtx' advance instead of /DW (which would
    // cause character overlap)
    // - aWidth is the shaper's advance, used only if 'hmtx' cannot be read
    procedure GetAndMarkGlyphAsUsedWithWidth(aGlyph: word; aWidth: integer);
    // the advance width of aGlyph in PDF units, straight from the font's
    // 'hmtx' table - the value /W has to carry per ISO 14289-1 7.21.5
    // - returns -1 when the tables cannot be read, so the caller can fall
    // back: 0 is a genuine advance (a mark)
    function GlyphHmtxWidth(aGlyph: word): integer;
    // mark some Unicode code point as used, as FindOrAddUsedWideChar
    // - protected until R-32 step 2: /ToUnicode writes code points up to
    // U+FFFF only (AddHex4), so a caller must not pass one beyond the BMP
    function FindOrAddUsedCodePoint(aCode: cardinal): integer;
    // the width registered for aGlyph, i.e. the one that will reach /W
    // - returns -1 if the glyph is not registered on this font instance: 0
    // is a width (a mark's)
    function UsedWideGlyphWidth(aGlyph: word): integer;
    // the CFF kind of the face, its table read once by the WinAnsi font
    function GetCff: TPdfCffKind;
    // the code of aGlyph in the Type0 font: its CID in a CID-keyed CFF face
    // (ISO 32000-1 9.7.4.2), the glyph index otherwise - the shaper, the
    // metrics and the subsetter keep using glyph indexes
    function GlyphCode(aGlyph: word): word;
    // true for a CID-keyed or an embedded CFF face: all its text goes through
    // the Type0 font, its WinAnsi font is never selected - a simple font
    // cannot take a CID-keyed CFF program (ISO 32000-1 9.6.2.1, table 126);
    // the glyph indexes of an unembedded name-keyed face mean nothing to a
    // viewer, its Latin text stays in the simple font
    function Type0Only: boolean;
  public
    /// create the TrueType font object instance
    constructor Create(ADoc: TPdfDocument; AFontIndex: integer;
      AStyle: TPdfFontStyles; const ALogFont: TFontRequest;
      AWinAnsiFont: TPdfFontTrueType); reintroduce; overload;
    /// the width of a WinAnsi character, from the WinAnsi font of the face
    // - the Unicode font has no WinAnsi widths of its own, and is the page
    // font after Unicode text or for all the text of a CFF face
    function GetAnsiCharWidth(const AText: PdfString; APos: integer): integer; override;
    /// release the dictionary of an internal WinAnsi font
    destructor Destroy; override;
    {$ifdef OSWINDOWS}
    /// create the TrueType font object instance from a Windows logical font
    // - the font is created from the whole LOGFONT (e.g. lfWidth), the rest
    // goes through FontProvider as for a TFontRequest
    constructor Create(ADoc: TPdfDocument; AFontIndex: integer;
      AStyle: TPdfFontStyles; const ALogFont: TLogFontW;
      AWinAnsiFont: TPdfFontTrueType); reintroduce; overload;
    {$endif OSWINDOWS}
    /// mark some UTF-16 codepoint as used
    // - return the index in fUsedWideChar[] and fUsedWide[]
    // - this index is the one just added, or the existing one if the value
    // was found to be already in the fUserWideChar[] array
    function FindOrAddUsedWideChar(aWideChar: WideChar): integer;
    /// retrieve the width of an UTF-16 codepoint
    // - WinAnsi characters are taken from fWinAnsiWidth[], unicode chars from
    // fUsedWide[].Width
    // - 0 for a character the font lacks - for a WinAnsi one of a glyf face
    // only while the fallback font is on - the caller measures it where it is
    // drawn, as UnicodeTextWidth and GetAnsiCharWidth do (FallbackCharWidth,
    // or the /DW of this font)
    function GetWideCharWidth(aWideChar: WideChar): integer;
    /// is set to true if the PDF used any true type encoding
    property WideCharUsed: boolean
      read GetWideCharUsed;
    /// the associated Font Styles
    property Style: TPdfFontStyles
      read fStyle;
    /// is set to true if the font has a fixed width
    property FixedWidth: boolean
      read fFixedWidth;
    /// points to the corresponding Unicode font
    // - returns NIL if the Unicode font has not yet been created by the
    // CreateUnicodeFont method
    // - may return SELF if the font is itself the Unicode version
    property UnicodeFont: TPdfFontTrueType
      read fUnicodeFont;
    /// points to the corresponding WinAnsi font
    // - always return a value, whatever it is self
    property WinAnsiFont: TPdfFontTrueType
      read fWinAnsiFont;
  end;

  /// A destination defines a particular view of a document, consisting of the following:
  // - The page of the document to be displayed
  // - The location of the display window on that page
  // - The zoom factor to use when displaying the page
  TPdfDestination = class
  protected
    fDoc: TPdfDocument;
    fPage: TPdfPage;
    fType: TPdfDestinationType;
    fValues: array[0..3] of integer;
    fZoom: single;
    fReference: TObject;
    procedure SetElement(Index: integer; Value: integer);
    procedure SetZoom(Value: single);
    function GetElement(Index: integer): integer;
    function GetPageWidth: integer;
    function GetPageHeight: integer;
  public
    /// create the PDF destination object
    // - the current document page is associated with this destination
    constructor Create(APdfDoc: TPdfDocument);
    /// release the object
    destructor Destroy; override;
    /// retrieve the array containing the location of the display window
    // - the properties values which are not used are ignored
    function GetValue: TPdfArray;
    /// Destination Type determines default user space coordinate system of
    // Explicit destinations
    property DestinationType: TPdfDestinationType
      read fType write fType;
    /// the associated PDF document which created this Destination object
    property Doc: TPdfDocument
      read fDoc;
    /// the associated Page
    property Page: TPdfPage
      read fPage;
    /// retrieve the left coordinate of the location of the display window
    // - a negative value is written as null for dtXYZ, dtFitV and dtFitBV:
    // the viewer keeps its current left coordinate (ISO 32000-1 12.3.2.2)
    property Left: integer index 0
      read GetElement write SetElement;
    /// retrieve the top coordinate of the location of the display window
    // - a negative value is written as null for dtXYZ, dtFitH and dtFitBH:
    // the viewer keeps its current top coordinate (ISO 32000-1 12.3.2.2)
    property Top: integer index 1
      read GetElement write SetElement;
    /// retrieve the righ tcoordinate of the location of the display window
    property Right: integer index 2
      read GetElement write SetElement;
    /// retrieve the bottom coordinate of the location of the display window
    property Bottom: integer index 3
      read GetElement write SetElement;
    /// the page height of the current page
    // - return the corresponding MediaBox value
    property PageHeight: integer
      read GetPageHeight;
    /// the page width of the current page
    // - return the corresponding MediaBox value
    property PageWidth: integer
      read GetPageWidth;
    /// the associated Zoom factor
    // - by default, the Zoom factor is 1
    property Zoom: single
      read fZoom write SetZoom;
    /// an object associated to this destination, to be used for conveniance
    property Reference: TObject
      read fReference write fReference;
  end;

  /// an Outline entry in the PDF document
  TPdfOutlineEntry = class(TPdfDictionaryWrapper)
  protected
    fParent: TPdfOutlineEntry;
    fNext: TPdfOutlineEntry;
    fPrev: TPdfOutlineEntry;
    fFirst: TPdfOutlineEntry;
    fLast: TPdfOutlineEntry;
    fDest: TPdfDestination;
    fDoc: TPdfDocument;
    fTitle: RawUtf8;
    fOpened: boolean;
    fReference: TObject;
    fLevel: integer;
  protected
    function GetTitle: string;
    procedure SetTitle(const Value: string);
    procedure Save; virtual;
  public
    /// create the Outline entry instance
    // - if TopPosition is set, a corresponding destination is created
    // on the current PDF Canvas page, at this Y position
    constructor Create(AParent: TPdfOutlineEntry;
      TopPosition: integer = -1); reintroduce;
    /// release the associated memory and reference object
    destructor Destroy; override;
    /// create a new entry in the outline tree
    // - this is the main method to create a new entry
    function AddChild(TopPosition: integer = -1): TPdfOutlineEntry;
    /// the associated PDF document which created this Destination object
    property Doc: TPdfDocument
      read fDoc;
    /// the parent outline entry of this entry
    property Parent: TPdfOutlineEntry
      read fParent;
    /// the next outline entry of this entry
    property Next: TPdfOutlineEntry
      read fNext;
    /// the previous outline entry of this entry
    property Prev: TPdfOutlineEntry
      read fPrev;
    /// the first outline entry of this entry list
    property First: TPdfOutlineEntry
      read fFirst;
    /// the last outline entry of this entry list
    property Last: TPdfOutlineEntry
      read fLast;
    /// the associated destination
    property Dest: TPdfDestination
      read fDest write fDest;
    /// the associated title, as a RTL string
    // - on Delphi 7 an ANSI string: TitleUtf8 keeps every character
    property Title: string
      read GetTitle write SetTitle;
    /// the associated title, as UTF-8
    property TitleUtf8: RawUtf8
      read fTitle write fTitle;
    /// if the outline must be opened
    property Opened: boolean
      read fOpened write fOpened;
    /// an object associated to this destination, to be used for conveniance
    property Reference: TObject
      read fReference write fReference;
    /// an internal property (not exported to PDF content)
    property Level: integer
      read fLevel write fLevel;
  end;

  /// Root entry for all Outlines of the PDF document
  // - this is a "fake" entry which must be used as parent for all true
  // TPdfOutlineEntry instances, but must not be used as a real outline entry
  TPdfOutlineRoot = class(TPdfOutlineEntry)
  public
    /// create the Root entry for all Outlines of the PDF document
    constructor Create(ADoc: TPdfDocument); reintroduce;
    /// update internal parameters (like outline entries count) before saving
    procedure Save; override;
  end;

  /// generic image object
  // - is either bitmap encoded or jpeg encoded
  TPdfImage = class(TPdfXObject)
  protected
    fPixelHeight: integer;
    fPixelWidth: integer;
    fHash: THash128Rec; // the reuse key of GetXObjectImageName, zero for none
  public
    /// create the image from raw pixels
    // - raises EPdfInvalidValue if aPixels does not describe a valid buffer
    // - an optional DontAddToFXref is available, if you don't want to add
    // this object to the main XRef list of the PDF file
    constructor CreatePixels(aDoc: TPdfDocument; const aPixels: TPdfImagePixels;
      DontAddToFXref: boolean);
    /// create the image from JPEG content, written as it is
    // - the color space comes from the data: /DeviceGray for one component,
    // /DeviceRGB otherwise; /Width and /Height are aWidth and aHeight
    // - raises EPdfInvalidValue for no data, no size or a CMYK JPEG
    constructor CreateJpeg(aDoc: TPdfDocument; aJpeg: pointer; aJpegLen: PtrInt;
      aWidth, aHeight: integer; DontAddToFXref: boolean);
    /// create an image from a supplied JPEG file name
    // - will raise an EFOpenError exception if the file doesn't exist
    // - an optional DontAddToFXref is available, if you don't want to add
    // this object to the main XRef list of the PDF file
    constructor CreateJpegDirect(aDoc: TPdfDocument;
      const aJpegFileName: TFileName;
      DontAddToFXref: boolean = true); reintroduce; overload;
    /// create an image from a supplied JPEG content
    // - an optional DontAddToFXref is available, if you don't want to add
    // this object to the main XRef list of the PDF file
    constructor CreateJpegDirect(aDoc: TPdfDocument; aJpegFile: TMemoryStream;
      DontAddToFXref: boolean = true); reintroduce; overload;
    /// width of the image, in pixels units
    property PixelWidth: integer
      read fPixelWidth;
    /// height of the image, in pixels units
    property PixelHeight: integer
      read fPixelHeight;
    /// the key TPdfDocument.GetXObjectImageName finds this image with
    // - zero: the image is never reused
    property Hash: THash128Rec
      read fHash write fHash;
  end;

  /// a form XObject whose fonts the page that draws it lists as well
  // - the base of TPdfForm, the form of a TMetaFile
  TPdfFormXObject = class(TPdfXObject)
  protected
    fFontList: TPdfDictionary;
  end;

  /// a form XObject with a Canvas for drawing
  // - once created, you can create this XObject, then draw it anywhere on
  // any page - see sample
  TPdfFormWithCanvas = class(TPdfXObject)
  protected
    fFontList: TPdfDictionary;
    fPage: TPdfPage;
    fCanvas: TPdfCanvas;
  public
    /// create a form XObject with TPdfCanvas
    constructor Create(aDoc: TPdfDocument; W, H: integer); reintroduce;
    /// release used memory
    destructor Destroy; override;
    /// close the internal canvas
    procedure CloseCanvas;
    /// access to the private canvas associated with the PDF form XObject
    property Canvas: TPdfCanvas
      read fCanvas;
  end;

  /// used to handle compressed object stream (in PDF 1.5 format)
  TPdfObjectStream = class(TPdfXObject)
  protected
    fObjectCount: integer;
    fAddingStream: TPdfWrite;
    fObject: array of record
      Number: integer;
      Position: integer;
    end;
    procedure InternalWriteTo(W: TPdfWrite); override;
  public
    /// create the instance, i.e. its associated stream
    constructor Create(aDoc: TPdfDocument); reintroduce;
    /// release internal memory structures
    destructor Destroy; override;
    /// add an object to this compressed object stream
    // - returns the object index in this object stream
    function AddObject(Value: TPdfObject): PtrInt;
    /// the number of compressed objects within this object stream
    property ObjectCount: integer
      read fObjectCount;
  end;

const
  /// a sample value which could be set to TPdfDocument.PdfAMetadaExtension
  // - see Factur-X specification 1.07.2 page 69f
  // - specification wants 2.3 but validators rejects those so we use Version=3
  // - taken from https://github.com/HaraldSimon/SynPDF
  PdfMetadataZugferd =
    '<rdf:Description xmlns:fx="urn:factur-x:pdfa:CrossIndustryDocument:invoice:1p0#" rdf:about="">' +
    '<fx:DocumentType>INVOICE</fx:DocumentType>' +
    '<fx:DocumentFileName>xrechnung.xml</fx:DocumentFileName>' +
    '<fx:Version>3</fx:Version>' +
    '<fx:ConformanceLevel>XRECHNUNG</fx:ConformanceLevel>' +
    '</rdf:Description>' +
    '<rdf:Description xmlns:pdfaExtension="http://www.aiim.org/pdfa/ns/extension/" ' +
      'xmlns:pdfaField="http://www.aiim.org/pdfa/ns/field#" xmlns:pdfaProperty="http://' +
      'www.aiim.org/pdfa/ns/property#" xmlns:pdfaSchema="http://www.aiim.org/pdfa/' +
      'ns/schema#" xmlns:pdfaType="http://www.aiim.org/pdfa/ns/type#" rdf:about="">' +
    '<pdfaExtension:schemas>' +
    '<rdf:Bag>' +
    '<rdf:li rdf:parseType="Resource">' +
    '<pdfaSchema:schema>Factur-X PDFA Extension Schema</pdfaSchema:schema>' +
    '<pdfaSchema:namespaceURI>urn:factur-x:pdfa:CrossIndustryDocument:invoice:1p0#</pdfaSchema:namespaceURI>' +
    '<pdfaSchema:prefix>fx</pdfaSchema:prefix>' +
    '<pdfaSchema:property>' +
    '<rdf:Seq>' +
    '<rdf:li rdf:parseType="Resource">' +
    '<pdfaProperty:name>DocumentFileName</pdfaProperty:name>' +
    '<pdfaProperty:valueType>Text</pdfaProperty:valueType>' +
    '<pdfaProperty:category>external</pdfaProperty:category>' +
    '<pdfaProperty:description>name of the embedded XML invoice file</pdfaProperty:description>' +
    '</rdf:li>' +
    '<rdf:li rdf:parseType="Resource">' +
    '<pdfaProperty:name>DocumentType</pdfaProperty:name>' +
    '<pdfaProperty:valueType>Text</pdfaProperty:valueType>' +
    '<pdfaProperty:category>external</pdfaProperty:category>' +
    '<pdfaProperty:description>INVOICE</pdfaProperty:description>' +
    '</rdf:li>' +
    '<rdf:li rdf:parseType="Resource">' +
    '<pdfaProperty:name>Version</pdfaProperty:name>' +
    '<pdfaProperty:valueType>Text</pdfaProperty:valueType>' +
    '<pdfaProperty:category>external</pdfaProperty:category>' +
    '<pdfaProperty:description>The actual version of the ZUGFeRD data</pdfaProperty:description>' +
    '</rdf:li>' +
    '<rdf:li rdf:parseType="Resource">' +
    '<pdfaProperty:name>ConformanceLevel</pdfaProperty:name>' +
    '<pdfaProperty:valueType>Text</pdfaProperty:valueType>' +
    '<pdfaProperty:category>external</pdfaProperty:category>' +
    '<pdfaProperty:description>The conformance level of the ZUGFeRD data</pdfaProperty:description>' +
    '</rdf:li>' +
    '</rdf:Seq>' +
    '</pdfaSchema:property>' +
    '</rdf:li>' +
    '</rdf:Bag>' +
    '</pdfaExtension:schemas>' +
    '</rdf:Description>';

/// the XMP metadata of a ZUGFeRD 2.x / Factur-X 1.x invoice, to be set to
// TPdfDocument.PdfAMetadaExtension
// - returns the fx: properties with their PDF/A extension schema description
// - ConformanceLevel is the profile: 'MINIMUM', 'BASIC WL', 'BASIC',
// 'EN 16931', 'EXTENDED' (or 'XRECHNUNG' for ZUGFeRD only)
// - DocumentFileName is the name of the attached XML, i.e. 'factur-x.xml'
// ('xrechnung.xml' for the XRECHNUNG profile)
// - the values are XML-escaped here
function PdfMetadataFacturX(const ConformanceLevel: RawUtf8;
  const DocumentFileName: RawUtf8 = 'factur-x.xml';
  const Version: RawUtf8 = '1.0'; const DocumentType: RawUtf8 = 'INVOICE'): RawUtf8;


{ ************ TPdfFontMeasurer Document-Independent Text Metrics }

type
  /// the metrics of one resolved face, in 1000-per-em PDF units
  // - as used by TPdfFontMeasurer - see the comments there
  TPdfFaceMetrics = class
  protected
    fName: RawUtf8;
    fBold, fItalic: boolean;
    fStandardReq: boolean; // the request, i.e. the cache key
    fStandard: boolean;    // the outcome, i.e. AFM tables were used
    fAscent, fDescent: integer;
    fDefaultWidth: word;
    fWidth: array[32..255] of word;
    fFace: IFontFace;
    fValid: boolean;
    fCmap: TPdfTtf;
    fCmapRead: boolean;
    procedure FromStandardFont(Index: PtrInt);
    function FromPlatformFont: boolean;
    function GlyphWidth(aCode: Ucs4CodePoint): integer;
  public
    /// resolve this face, exactly like TPdfCanvas.SetFont would
    constructor Create(const aName: RawUtf8;
      aBold, aItalic, aStandardFonts: boolean);
    /// finalize this instance
    destructor Destroy; override;
    /// advance width of aText, in 1000-per-em units
    // - text is decoded as UTF-8: a WinAnsi character has the width of
    // /Widths, another code point the hmtx advance of its glyph, as /W states
    // it, and DefaultWidth when the face lacks it - '?' in a base-14 font;
    // above U+FFFF twice DefaultWidth or '?', one per UTF-16 code unit
    function TextWidth(const aText: RawUtf8): integer;
    /// true if the face could be resolved and its widths retrieved
    property Valid: boolean
      read fValid;
    /// true if the base-14 AFM width tables were used, not a platform font
    property Standard: boolean
      read fStandard;
    /// ascender, in 1000-per-em units
    property Ascent: integer
      read fAscent;
    /// descender, in 1000-per-em units (negative)
    property Descent: integer
      read fDescent;
  end;

  /// measure text with the very engine which will later place the glyphs
  // - TGDIPages lays its pages out long before any TPdfDocument exists, so it
  // used to measure with an LCL TCanvas while the PDF engine placed the glyphs:
  // two font engines, two sets of metrics, hence a layout differing per
  // platform and inline advances quantised to whole screen pixels
  // - resolves a font name the way TPdfCanvas.SetFont does: the base-14 AFM
  // width tables when aStandardFonts is set and the name is one of
  // Helvetica/Times/Courier (including their 'Arial'/'Times New Roman'/
  // 'Courier New' aliases), the registered platform backend otherwise
  // - faces are cached per (name, bold, italic), so measuring a whole report
  // costs one font creation per style
  TPdfFontMeasurer = class
  protected
    fFaces: TObjectList;
    fCurrent: TPdfFaceMetrics;
  public
    /// initialize the face cache
    constructor Create;
    /// release all cached faces
    destructor Destroy; override;
    /// select the face used by the next TextWidth() calls
    // - returns false if no metrics could be resolved, in which case the
    // caller is expected to fall back to its own measurement
    function SetFont(const aName: RawUtf8;
      aBold, aItalic, aStandardFonts: boolean): boolean;
    /// advance width of aText in PDF points, for the current face and aFontSize
    function TextWidth(const aText: RawUtf8; aFontSize: single): single;
    /// the face selected by the last SetFont(), nil if it could not resolve
    property Current: TPdfFaceMetrics
      read fCurrent;
  end;






implementation




{ ************ Shared types and functions }

procedure GetPdfFonts(Embedded: boolean;
  out SansFont, SerifFont, MonoFont: string);
begin
  if Embedded then
  begin
    SansFont := PDF_FONT_TTF_SANS;
    SerifFont := PDF_FONT_TTF_SERIF;
    MonoFont := PDF_FONT_TTF_MONO;
  end
  else
  begin
    SansFont := PDF_FONT_STD_SANS;
    SerifFont := PDF_FONT_STD_SERIF;
    MonoFont := PDF_FONT_STD_MONO;
  end;
end;

{$ifdef FPC}

{ some FPC/Delphi LCL/VCL/LCL compatibility definitions }


function Rect(ALeft, ATop, ARight, ABottom: integer): TRect;
begin
  result.Left   := ALeft;
  result.Top    := ATop;
  result.Right  := ARight;
  result.Bottom := ABottom;
end;

function Point(X, Y: integer): TPoint;
begin
  result.X := X;
  result.Y := Y;
end;

{$endif FPC}

// for the Japanese words of GetNextWord only
function ByteType(P: PAnsiChar; Index: PtrInt): TMbcsByteType;
var
  i: PtrInt;
begin
  result := mbSingleByte;
  if (P = nil) or
     (P[Index] = #0) then
    exit;
  if Index = 0 then
  begin
    if P[0] in LeadBytes then
      result := mbLeadByte;
  end
  else
  begin
    i := Index - 1;
    while (i >= 0) and
          (P[i] in LeadBytes) do
      dec(i);
    if ((Index - i) and 1) = 0 then
      result := mbTrailByte
    else if P[Index] in LeadBytes then
      result := mbLeadByte;
  end;
end;

// the bytes of the character at P, of the Len left, in an ANSI code page: as
// IsDBCSLeadByteEx says, but on every system, whatever its own code page
function CodePageCharLen(CodePage: cardinal; P: PAnsiChar; Len: PtrInt): integer;
var
  lead: boolean;
begin
  case CodePage of
    932: // Shift JIS
      lead := ord(P^) in [$81 .. $9f, $e0 .. $fc];
    936, 949, 950: // GBK, Korean, Big5
      lead := ord(P^) in [$81 .. $fe];
  else
    lead := false;
  end;
  if lead and
     (Len > 1) then
    result := 2
  else
    result := 1;
end;

// charsets most fonts do not support: GDI then ignores the face name, and
// selects its own font for the charset
function IsAsianCharSet(CharSet: integer): boolean;
begin
  case CharSet of
    SHIFTJIS_CHARSET, HANGEUL_CHARSET, GB2312_CHARSET, CHINESEBIG5_CHARSET,
    THAI_CHARSET:
      result := true;
  else
    result := false;
  end;
end;

const
  PDF_PAGE_LAYOUT_NAMES: array[TPdfPageLayout] of PdfString = (
    'SinglePage', 'OneColumn', 'TwoColumnLeft', 'TwoColumnRight');
  PDF_PAGE_MODE_NAMES: array[TPdfPageMode] of PdfString = (
    'UseNone', 'UseOutlines', 'UseThumbs', 'FullScreen', 'UseAttachments');
  PDF_ANNOTATION_TYPE_NAMES: array[0..12] of PdfString = (
    'Text', 'Link', 'Sound', 'FreeText', 'Stamp', 'Square', 'Circle',
    'StrikeOut', 'Highlight', 'Underline', 'Ink', 'FileAttachment', 'Popup');
  PDF_DESTINATION_TYPE_NAMES: array[TPdfDestinationType] of PdfString = (
    'XYZ', 'Fit', 'FitH', 'FitV', 'FitR', 'FitB', 'FitBH', 'FitBV');


{ utility functions }

function DateTimeToPdfDate(ADate: TDateTime): TPdfDate;
var
  D: array[2..8] of word;
  i: PtrInt;
begin
  DecodeDate(ADate, D[2], D[3], D[4]);
  DecodeTime(ADate, D[5], D[6], D[7], D[8]);
  SetLength(result{%H-}, 17);
  YearToPChar(D[2], pointer(PtrUInt(result) + 2));
  PWord(result)^ := ord('D') + ord(':') shl 8;
  for i := 3 to 7 do
    PWordArray(pointer(result))^[i] := TwoDigitLookupW[D[i]];
  PByteArray(result)[16] := ord('Z');
//  Assert(abs(_PdfDateToDateTime(result)-ADate)<MilliSecsPerSec);
end;

function PdfDateToDateTime(const AText: TPdfDate; out AValue: TDateTime): boolean;
var
  Y, M, D, H, MI, SS: cardinal;
begin
  result := false;
  if Length(AText) < 16 then
    exit;
  Y := ord(AText[3]) * 1000 + ord(AText[4]) * 100 + ord(AText[5]) * 10 +
       ord(AText[6]) - (48 + 480 + 4800 + 48000);
  M := ord(AText[7]) * 10 + ord(AText[8]) - (48 + 480);
  D := ord(AText[9]) * 10 + ord(AText[10]) - (48 + 480);
  AValue := EncodeDate(Y, M, D);
  H  := ord(AText[11]) * 10 + ord(AText[12]) - (48 + 480);
  MI := ord(AText[13]) * 10 + ord(AText[14]) - (48 + 480);
  SS := ord(AText[15]) * 10 + ord(AText[16]) - (48 + 480);
  if (H < 24) and
    (MI < 60) and
    (SS < 60) then // inlined EncodeTime()
    // the time of day is a fraction of a day: divide, don't multiply
    AValue := AValue + (H * MilliSecsPerHour +
                        MI * MilliSecsPerMin +
                        SS * MilliSecsPerSec) / MilliSecsPerDay
  else
    exit;
  result := true;
end;

function HasMultiByteString(Value: PAnsiChar): boolean;
begin
  if Value <> nil then
    while true do
      if Value^ = #0 then
        break
      else if not (Value^ in LeadBytes) then
        inc(Value)
      else
      begin
        result := true;
        exit;
      end;
  result := false;
end;

function UInt32ToPdfString(Value: cardinal): PdfString;
begin
  UInt32ToUtf8(Value, RawUtf8(result));
end;

function PdfRect(Left, Top, Right, Bottom: single): TPdfRect;
begin
  result.Left   := Left;
  result.Top    := Top;
  result.Right  := Right;
  result.Bottom := Bottom;
end;

function PdfRect(const Box: TPdfBox): TPdfRect;
begin
  result.Left    := Box.Left;
  result.Top    := Box.Top;
  result.Right  := Box.Left + Box.Width;
  result.Bottom := Box.Top - Box.Height;
end;

function PdfBox(Left, Top, Width, Height: single): TPdfBox;
begin
  result.Left   := Left;
  result.Top    := Top;
  result.Width  := Width;
  result.Height := Height;
end;

procedure L2R(W: PWideChar; L: PtrInt);
var
  tmp: TSynTempBuffer;
  i: PtrInt;
begin
  tmp.Init(W, L * 2);
  dec(L);
  for i := 0 to L do
    W[i] := PWideChar(tmp.buf)[L - i];
  tmp.Done;
end;

function PdfCoord(MM: single): integer;
begin
  result := round(2.8346456693 * MM);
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

procedure NormalizeRect(var Rect: TPdfRect); overload;
var
  tmp: single;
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


const
  // those constants are not defined in earlier Delphi revisions
  c2PI: double = 6.283185307;
  cPIdiv2: double = 1.570796326;
  // the XMP packet header; begin is U+FEFF, the byte order mark (EF BB BF)
  XPACKET_BEGIN: RawUtf8 = '<?xpacket begin="' +
    {$ifdef HASCODEPAGE} #$FEFF'" ' {$else} #$EF#$BB#$BF'" ' {$endif} +
    'id="W5M0MpCehiHzreSzNTczkc9d"?>';

{$ifdef OSPOSIX}
// no VCL/LCL: the few Windows API names used outside the metafile code;
// system colors fall back to Windows defaults - on Windows they come from
// the system as before (a framework color is resolved by its adapter, as
// TPdfVclCanvas does with ColorToRGB)
const
  MM_TEXT = 1;

function GetSysColor(Index: integer): cardinal;
begin
  case Index of
    5, 14:  // COLOR_WINDOW, COLOR_HIGHLIGHTTEXT
      result := $FFFFFF;
    15:     // COLOR_BTNFACE
      result := $F0F0F0;
    13:     // COLOR_HIGHLIGHT
      result := $D77800;
    17:     // COLOR_GRAYTEXT
      result := $6D6D6D;
  else      // COLOR_WINDOWTEXT, COLOR_BTNTEXT and the rest
    result := 0;
  end;
end;
{$endif OSPOSIX}

type
  /// the face of a font the backend could not resolve: every query fails,
  // as the FreeType backend answered a nil font before IFontFace
  TPdfNoFace = class(TInterfacedObject, IFontFace)
  public
    function Handle: TFontHandle;
    function GetTextMetrics(out Metrics: TFontMetrics): boolean;
    function GetOutlineMetrics(out Metrics: TFontOutlineMetrics): boolean;
    function GetCharAbcWidths(FirstChar, LastChar: cardinal;
      out Widths: TFontCharAbcArray): boolean;
    function GetGlyphAdvance(Glyph: cardinal; out Advance: integer): boolean;
    function GetFontData(TableTag, Offset: cardinal; Buffer: pointer;
      BufferSize: cardinal): cardinal;
    function GetFaceFile(out Face: RawByteString): boolean;
  end;

function TPdfNoFace.Handle: TFontHandle;
begin
  result := nil;
end;

function TPdfNoFace.GetTextMetrics(out Metrics: TFontMetrics): boolean;
begin
  FillCharFast(Metrics, SizeOf(Metrics), 0);
  result := false;
end;

function TPdfNoFace.GetOutlineMetrics(out Metrics: TFontOutlineMetrics): boolean;
begin
  FillCharFast(Metrics, SizeOf(Metrics), 0);
  result := false;
end;

function TPdfNoFace.GetCharAbcWidths(FirstChar, LastChar: cardinal;
  out Widths: TFontCharAbcArray): boolean;
begin
  Widths := nil;
  result := false;
end;

function TPdfNoFace.GetGlyphAdvance(Glyph: cardinal; out Advance: integer): boolean;
begin
  Advance := 0;
  result := false;
end;

function TPdfNoFace.GetFontData(TableTag, Offset: cardinal; Buffer: pointer;
  BufferSize: cardinal): cardinal;
begin
  result := FONT_DATA_ERROR;
end;

function TPdfNoFace.GetFaceFile(out Face: RawByteString): boolean;
begin
  Face := '';
  result := false;
end;

function GetTtfData(const aFace: IFontFace; aTableName: PAnsiChar;
  var Ref: TWordDynArray; Size: PCardinal = nil): pointer;
var
  L: cardinal;
  tag: cardinal;
begin
  result := nil;
  tag := PCardinal(aTableName)^;
  L := aFace.GetFontData(tag, 0, nil, 0);
  if L = FONT_DATA_ERROR then
    exit;
  if Size <> nil then
    Size^ := L; // the bytes of the table, without the word added below
  SetLength(Ref, L shr 1 + 1);
  if aFace.GetFontData(tag, 0, pointer(Ref), L) = FONT_DATA_ERROR then
    exit;
  result := pointer(Ref);
  bswap16array(result, L shr 1);
end;

// EnumFontsProcW and EnumFontFamiliesExW moved to mormot.lib.uniscribe
// (GDI services registered via RegisterFontPlatform)

{$ifdef OSWINDOWS}
function LCIDToCodePage(ALcid: LCID): integer;
var
  tmp: array[0..6] of Char;
begin
  GetLocaleInfo(ALcid, LOCALE_IDEFAULTANSICODEPAGE, tmp{%H-}, SizeOf(tmp));
  result := StrToIntDef(tmp, GetACP);
end;
{$else}
function LCIDToCodePage(const ALcid): integer; // SysLocale.DefaultLCID type differs
begin
  result := CP_UTF8; // default to UTF-8 on non-Windows
end;
{$endif OSWINDOWS}

type
  tcaRes = (
    caMoveto,
    caLine,
    caCurve,
    caPosition);

  teaDrawtype = record
    res: tcaRes;
    pts: array[0..2] of record
      X, Y: single;
    end;
  end;

  teaDrawArray = array of teaDrawtype;

function CalcCurveArcData(centerx, centery, W, H, Sx, Sy, Ex, Ey: integer;
  aClockWise: boolean; arctype: TPdfCanvasArcType; out res: teaDrawArray): boolean;
type
  TCoeff = array[0..3] of double;
  TCoeffArray = array[0..1, 0..3] of TCoeff;
const
  // coefficients for error estimation
  // while using cubic Bezier curves for approximation
  // 0 < b/a < 1/4
  coeffsLow: TCoeffArray =
    (((3.85268, -21.229, -0.330434, 0.0127842),
      (-1.61486, 0.706564, 0.225945, 0.263682),
      (-0.910164, 0.388383, 0.00551445, 0.00671814),
      (-0.630184, 0.192402, 0.0098871, 0.0102527)),
     ((-0.162211, 9.94329, 0.13723, 0.0124084),
      (-0.253135, 0.00187735, 0.0230286, 0.01264),
      (-0.0695069, - 0.0437594, 0.0120636, 0.0163087),
      (-0.0328856, -0.00926032, -0.00173573, 0.00527385)));
  // coefficients for error estimation
  // while using cubic Bezier curves for approximation
  // 1/4 <= b/a <= 1
  coeffsHigh: TCoeffArray =
      (((0.0899116, -19.2349, -4.11711, 0.183362),
        (0.138148, -1.45804, 1.32044, 1.38474),
        (0.230903, -0.450262, 0.219963, 0.414038),
        (0.0590565, -0.101062, 0.0430592, 0.0204699)),
       ((0.0164649, 9.89394, 0.0919496, 0.00760802),
        (0.0191603, -0.0322058, 0.0134667, -0.0825018),
        (0.0156192, -0.017535, 0.00326508, -0.228157),
        (-0.0236752, 0.0405821, -0.0173086, 0.176187)));
  // safety factor to convert the "best" error approximation
  // into a "max bound" error
  safety: TCoeff = (0.001, 4.98, 0.207, 0.0067);
var
  fcx, fcy: double;            // center of the ellipse
  faRad, fbRad: double;        // semi-major axis
  feta1, feta2: double;        // start end angle of the arc
  fx1, fy1, fx2, fy2: double;  // start and endpoint
  fArctype: TPdfCanvasArcType; // center to endpoints line inclusion
  fClockWise: boolean;

  procedure InitFuncData;
  var
    lambda1, lambda2: double;
  begin
    fcx := centerx;
    fcy := centery;
    faRad := (W - 1) / 2;
    fbRad := (H - 1) / 2;
    fArctype := arctype;
    // Calculate Rotation at Start and EndPoint
    fClockWise := aClockWise;
    if aClockWise then
    begin
      lambda1 := ArcTan2(Sy - fcy, Sx - fcx);
      lambda2 := ArcTan2(Ey - fcy, Ex - fcx);
    end
    else
    begin
      lambda2 := ArcTan2(Sy - fcy, Sx - fcx);
      lambda1 := ArcTan2(Ey - fcy, Ex - fcx);
    end;
    feta1 := ArcTan2(sin(lambda1) / fbRad, cos(lambda1) / faRad);
    feta2 := ArcTan2(sin(lambda2) / fbRad, cos(lambda2) / faRad);
    // make sure we have eta1 <= eta2 <= eta1 + 2 PI
    feta2 := feta2 - (c2PI * floor((feta2 - feta1) / c2PI));
    // the preceding correction fails if we have exactly et2 - eta1 = 2 PI
    // it reduces the interval to zero length
    if SameValue(feta1, feta2) then
      feta2 := feta2 + c2PI;
    // start point
    fx1 := fcx + (faRad * cos(feta1));
    fy1 := fcy + (fbRad * sin(feta1));
    // end point
    fx2 := fcx + (faRad * cos(feta2));
    fy2 := fcy + (fbRad * sin(feta2));
  end;

  function estimateError(etaA, etaB: double): double;
  var
    coeffs: ^TCoeffArray;
    c0, c1, cos2, cos4, cos6, dEta, eta, x: double;

    function rationalFunction(x: double; const c: TCoeff): double;
    begin
      result := (x * (x * c[0] + c[1]) + c[2]) / (x + c[3]);
    end;

  begin
    eta := 0.5 * (etaA + etaB);
    x := fbRad / faRad;
    dEta := etaB - etaA;
    cos2 := cos(2 * eta);
    cos4 := cos(4 * eta);
    cos6 := cos(6 * eta);
    // select the right coeficients set according to degree and b/a
    if x < 0.25 then
      coeffs := @coeffsLow
    else
      coeffs := @coeffsHigh;
    c0 := rationalFunction(x, coeffs[0][0]) +
          cos2 * rationalFunction(x, coeffs[0][1]) +
          cos4 * rationalFunction(x, coeffs[0][2]) +
          cos6 * rationalFunction(x, coeffs[0][3]);
    c1 := rationalFunction(x, coeffs[1][0]) +
          cos2 * rationalFunction(x, coeffs[1][1]) +
          cos4 * rationalFunction(x, coeffs[1][2]) +
          cos6 * rationalFunction(x, coeffs[1][3]);
    result := rationalFunction(x, safety) * faRad * exp(c0 + c1 * dEta);
  end;

  procedure BuildPathIterator;
  var
    alpha: double;
    found: boolean;
    n: integer;
    dEta, etaB, etaA: double;
    cosEtaB, sinEtaB, aCosEtaB, bSinEtaB, aSinEtaB, bCosEtaB: double;
    xB, yB, xBDot, yBDot: double;
    i: integer;
    t, xA, xADot, yA, yADot: double;
    ressize: integer;         // Index var for result Array
    r: ^teaDrawtype;
    lstartx, lstarty: double; // Start from
  const
    defaultFlatness = 0.5;    // half a pixel
  begin
    // find the number of Bezier curves needed
    found := false;
    n := 1;
    while (not found) and
          (n < 1024) do
    begin
      dEta := (feta2 - feta1) / n;
      if dEta <= cPIdiv2 then
      begin
        etaB := feta1;
        found := true;
        for i := 0 to n - 1 do
        begin
          etaA := etaB;
          etaB := etaB + dEta;
          found := (estimateError(etaA, etaB) <= defaultFlatness);
          if not found then
            break;
        end;
      end;
      n := n shl 1;
    end;
    dEta := (feta2 - feta1) / n;
    etaB := feta1;
    cosEtaB := cos(etaB);
    sinEtaB := sin(etaB);
    aCosEtaB := faRad * cosEtaB;
    bSinEtaB := fbRad * sinEtaB;
    aSinEtaB := faRad * sinEtaB;
    bCosEtaB := fbRad * cosEtaB;
    xB := fcx + aCosEtaB;
    yB := fcy + bSinEtaB;
    xBDot := -aSinEtaB;
    yBDot := +bCosEtaB;
    lstartx := xB;
      lstarty := yB;
    // calculate and reserve Space for the result
    ressize := n;
    case fArctype of
      acArc:
        inc(ressize, 1); // first move
      acArcTo:
        inc(ressize, 3); // first line and move
      acArcAngle:
        inc(ressize, 1); // first move
      acPie:
        inc(ressize, 3); // first and last Line
      acChoord:
        inc(ressize, 2);
    end;
    SetLength(res, ressize);
    r := pointer(res);
    case fArctype of
      acArc:
        begin   // start with move
          r^.res := caMoveto;
          r^.pts[0].x := xB;
          r^.pts[0].Y := yB;
          inc(r);
        end;
      acArcTo:
        begin   // start with line and move
          r^.res := caLine;
          if fClockWise then
          begin
            r^.pts[0].x := fx1;
            r^.pts[0].Y := fy1;
          end
          else
          begin
            r^.pts[0].x := fx2;
            r^.pts[0].Y := fy2;
          end;
          inc(r);
          r^.res := caMoveto;
          r^.pts[0].x := fx1;
          r^.pts[0].Y := fy1;
          inc(r);
        end;
      acArcAngle:
        ;
      acPie:
        begin
          r^.res := caMoveto;
          r^.pts[0].x := fcx;
          r^.pts[0].Y := fcy;
          inc(r);
          r^.res := caLine;
          r^.pts[0].x := xB;
          r^.pts[0].Y := yB;
          inc(r);
        end;
      acChoord:
        begin
          r^.res := caMoveto;
          r^.pts[0].x := xB;
          r^.pts[0].Y := yB;
          inc(r);
        end;
    end;
    t := tan(0.5 * dEta);
    alpha := sin(dEta) * (sqrt(4 + 3 * t * t) - 1) / 3;
    for i := 0 to n - 1 do
    begin
      xA := xB;
      yA := yB;
      xADot := xBDot;
      yADot := yBDot;
      etaB := etaB + dEta;
      cosEtaB := cos(etaB);
      sinEtaB := sin(etaB);
      aCosEtaB := faRad * cosEtaB;
      bSinEtaB := fbRad * sinEtaB;
      aSinEtaB := faRad * sinEtaB;
      bCosEtaB := fbRad * cosEtaB;
      xB := fcx + aCosEtaB;
      yB := fcy + bSinEtaB;
      xBDot := -aSinEtaB;
      yBDot := bCosEtaB;
      r^.res := caCurve;
      r^.pts[0].x := xA + alpha * xADot;
      r^.pts[0].Y := yA + alpha * yADot;
      r^.pts[1].x := xB - alpha * xBDot;
      r^.pts[1].Y := yB - alpha * yBDot;
      r^.pts[2].x := xB;
      r^.pts[2].Y := yB;
      inc(r);
    end; // Loop
    case fArctype of
      acArcTo:
        begin
          r^.res := caPosition;
          if fClockWise then
          begin
            r^.pts[0].x := fx2;
            r^.pts[0].Y := fy2;
          end
          else
          begin
            r^.pts[0].x := fx1;
            r^.pts[0].Y := fy1;
          end
        end;
      acPie:
        begin
          r^.res := caLine;
          r^.pts[0].x := fcx;
          r^.pts[0].Y := fcy;
        end;
      acChoord:
        begin
          r^.res := caLine;
          r^.pts[0].x := lstartx;
          r^.pts[0].Y := lstarty;
        end;
    end;
  end;

begin
  res := nil;
  InitFuncData;
  buildPathIterator;
  result := length(res) > 1;
end;


{ ************ Internal classes mapping PDF objects }

{ TPdfObject }

constructor TPdfObject.Create;
begin
  fObjectNumber := -1;
end;

procedure TPdfObject.ForceSaveNow;
begin
  fSaveAtTheEnd := false;
end;

procedure TPdfObject.InternalWriteTo(W: TPdfWrite);
begin
  {$ifdef USE_PDFSECURITY}
  if fObjectNumber > 0 then
  begin
    W.fDoc.fCurrentObjectNumber := fObjectNumber;
    W.fDoc.fCurrentGenerationNumber := fGenerationNumber;
  end;
  {$endif USE_PDFSECURITY}
end;

procedure TPdfObject.SetObjectNumber(Value: integer);
begin
  fObjectNumber := Value;
  if Value > 0 then
    fObjectType := otIndirectObject
  else
    fObjectType := otDirectObject;
end;

function TPdfObject.SpaceNotNeeded: boolean;
begin
  result := false;
end;

procedure TPdfObject.WriteTo(var W: TPdfWrite);
begin
  if fObjectType = otDirectObject then
    InternalWriteTo(W)
  else
    W.AddWithSpace(fObjectNumber).AddWithSpace(fGenerationNumber).Add('R');
end;

procedure TPdfObject.WriteValueTo(var W: TPdfWrite);
begin
  if fObjectType <> otIndirectObject then
    raise EPdfInvalidOperation.Create('WriteValueTo');
  W.AddWithSpace(fObjectNumber).AddWithSpace(fGenerationNumber).Add('obj' + CRLF);
  InternalWriteTo(W);
  W.Add(CRLF + 'endobj'#10);
end;


{ PdfVirtualObject }

constructor TPdfVirtualObject.Create(AObjectId: integer);
begin
  inherited Create;
  fObjectNumber := AObjectId;
  fObjectType := otVirtualObject;
end;


{ TPdfNull }

procedure TPdfNull.InternalWriteTo(W: TPdfWrite);
begin
  W.Add('null');
end;


{ TPdfBoolean }

procedure TPdfBoolean.InternalWriteTo(W: TPdfWrite);
begin
  W.Add(BOOL_Utf8[Value]);
end;

constructor TPdfBoolean.Create(AValue: boolean);
begin
  inherited Create;
  Value := AValue;
end;


{ TPdfNumber }

procedure TPdfNumber.InternalWriteTo(W: TPdfWrite);
begin
  W.Add(fValue);
end;

constructor TPdfNumber.Create(AValue: integer);
begin
  inherited Create;
  Value := AValue;
end;


{ TPdfReal }

procedure TPdfReal.InternalWriteTo(W: TPdfWrite);
begin
  W.Add(Value);
end;

constructor TPdfReal.Create(AValue: double);
begin
  inherited Create;
  Value := AValue;
end;


{ TPdfText }

procedure TPdfText.InternalWriteTo(W: TPdfWrite);
var
  tmp: TSynTempBuffer;
begin
  // if the value has multibyte character, convert the value to hex unicode.
  // otherwise, escape characters.
  if SysLocale.FarEast and
    HasMultiByteString(pointer(fValue)) then
  begin
    W.ToWideChar(fValue, tmp);
    W.AddUnicodeHexString(tmp.buf, tmp.len);
    tmp.Done;
  end
  else
    W.Add('(').AddEscapeContent(fValue).Add(')');
end;

constructor TPdfText.Create(const AValue: RawByteString);
begin
  inherited Create;
  Value := AValue;
end;

function TPdfText.SpaceNotNeeded: boolean;
begin
  result := true;
end;


{ TPdfTextUtf8 }

constructor TPdfTextUtf8.Create(const AValue: RawUtf8);
begin
  inherited Create;
  Value := AValue;
end;

// true if a text string can be written as a literal of WinAnsi bytes: those
// mean the same in PDFDocEncoding (ISO 32000-1 D.2), but for A0, the euro
// sign there, and AD, undefined - U+00A0 and U+00AD need UTF-16
function PdfDocLiteral(Utf8: PUtf8Char): boolean;
begin
  result := false;
  if not IsWinAnsiU8Bit(Utf8) then
    exit;
  if Utf8 <> nil then
    while Utf8^ <> #0 do
    begin
      if (ord(Utf8^) = $c2) and
         ((ord(Utf8[1]) = $a0) or
          (ord(Utf8[1]) = $ad)) then
        exit;
      inc(Utf8);
    end;
  result := true;
end;

procedure TPdfTextUtf8.InternalWriteTo(W: TPdfWrite);
var
  utf16: RawByteString;
begin
  // if the value has multibyte character, convert the value to hex unicode.
  // otherwise, escape characters
  if PdfDocLiteral(pointer(fValue)) then
    W.Add('(').AddEscapeContent(Utf8ToWinAnsi(fValue)).Add(')')
  else
  begin
    utf16 := Utf8DecodeToUnicodeRawByteString(fValue);
    W.AddUnicodeHexString(pointer(utf16), Length(utf16) shr 1);
  end;
end;

function TPdfTextUtf8.SpaceNotNeeded: boolean;
begin
  result := true;
end;


{ TPdfTextString }

constructor TPdfTextString.Create(const AValue: string);
begin
  inherited Create(StringToUtf8(AValue));
end;

function TPdfTextString.GetValue: string;
begin
  result := Utf8ToString(fValue);
end;

procedure TPdfTextString.SetValue(const Value: string);
begin
  fValue := StringToUtf8(Value);
end;


{ TPdfRawText }

procedure TPdfRawText.InternalWriteTo(W: TPdfWrite);
begin
  W.Add(fValue);
end;

function TPdfRawText.SpaceNotNeeded: boolean;
begin
  result := false;
end;


{ TPdfClearText }

constructor TPdfClearText.Create(Buffer: pointer; Len: integer);
var
  tmp: RawByteString;
begin
  FastSetRawByteString(tmp, Buffer, Len);
  inherited Create(tmp);
end;

procedure TPdfClearText.InternalWriteTo(W: TPdfWrite);
begin
  W.Add('(').AddEscape(pointer(fValue), Length(fValue)).Add(')');
end;


{ TPdfName }

procedure TPdfName.InternalWriteTo(W: TPdfWrite);
begin
  W.Add('/').AddEscapeName(pointer(fValue));
end;

function TPdfName.AppendPrefix: RawUtf8;
var
  prefix: RawUtf8;
  c: cardinal;
  i: PtrInt;
begin
  if self = nil then
    exit;
  SetLength(prefix, 7);
  c := Random32; // we will consume only 24-bit of randomness
  for i := 1 to 6 do
  begin
    prefix[i] := AnsiChar((c and 15) + 65);
    c := c shr 4;
  end;
  prefix[7] := '+';
  fValue := prefix + fValue; // we ensured a single subset per font
  result := fValue;
end;


{ TPdfArray }

function TPdfArray.GetItems(Index: integer): TPdfObject;
begin
  result := TPdfObject(fArray[Index]);
  if result.ObjectType = otVirtualObject then
    if fObjectMgr <> nil then
      result := fObjectMgr.GetObject(result.ObjectNumber)
    else
      result := nil;
end;

function TPdfArray.GetItemCount: integer;
begin
  if self = nil then
    result := 0
  else
    result := fArray.Count;
end;

procedure TPdfArray.InternalWriteTo(W: TPdfWrite);
var
  i: PtrInt;
  obj: TPdfObject;
begin
  inherited;
  W.Add('[');
  for i := 0 to fArray.Count - 1 do
  begin
    obj := fArray.List[i];
    if (i <> 0) and
       not obj.SpaceNotNeeded then
      W.Add(' ');
    obj.WriteTo(W);
  end;
  W.Add(']');
end;

constructor TPdfArray.Create(AObjectMgr: TPdfObjectMgr);
begin
  inherited Create;
  fArray := TSynList.Create;
  fObjectMgr := AObjectMgr;
end;

constructor TPdfArray.Create(AObjectMgr: TPdfObjectMgr;
  const AArray: array of integer);
var
  i: PtrInt;
begin
  Create(AObjectMgr);
  for i := 0 to high(AArray) do
    AddItem(TPdfNumber.Create(AArray[i]));
end;

constructor TPdfArray.Create(AObjectMgr: TPdfObjectMgr; AArray: PWordArray;
  AArrayCount: integer);
var
  i: PtrInt;
begin
  Create(AObjectMgr);
  for i := 0 to AArrayCount - 1 do
    AddItem(TPdfNumber.Create(AArray^[i]));
end;

constructor TPdfArray.CreateNames(AObjectMgr: TPdfObjectMgr;
  const AArray: array of PdfString);
var
  i: PtrInt;
begin
  Create(AObjectMgr);
  for i := 0 to high(AArray) do
    AddItem(TPdfName.Create(AArray[i]));
end;

constructor TPdfArray.CreateReals(AObjectMgr: TPdfObjectMgr;
  const AArray: array of double);
var
  i: PtrInt;
begin
  Create(AObjectMgr);
  for i := 0 to high(AArray) do
    AddItem(TPdfReal.Create(AArray[i]));
end;

destructor TPdfArray.Destroy;
var
  i: PtrInt;
begin
  for i := 0 to fArray.Count - 1 do
    TPdfObject(fArray.List[i]).Free;
  fArray.Free;
  inherited;
end;

function TPdfArray.AddItem(AItem: TPdfObject): integer;
begin
  result := fArray.IndexOf(AItem);
  if result < 0 then // if AItem already exists, do nothing
    result := AddNew(AItem);
end;

function TPdfArray.AddNew(AItem: TPdfObject): integer;
begin
  if AItem.ObjectType = otDirectObject then
    result := fArray.Add(AItem)
  else
    result := fArray.Add(TPdfVirtualObject.Create(AItem.ObjectNumber))
end;

procedure TPdfArray.InsertItem(Index: integer; AItem: TPdfObject);
begin
  if fArray.IndexOf(AItem) >= 0 then
    exit; // if AItem already exists, do nothing
  if AItem.ObjectType = otDirectObject then
    fArray.Insert(AItem, Index)
  else
    fArray.Insert(TPdfVirtualObject.Create(AItem.ObjectNumber), Index)
end;

function TPdfArray.FindName(const AName: PdfString): TPdfName;
var
  i: PtrInt;
begin
  for i := 0 to ItemCount - 1 do
  begin
    result := fArray.List[i];
    if (result <> nil) and
       result.InheritsFrom(TPdfName) and
       (result.Value = AName) then
      exit;
  end;
  result := nil;
end;

function TPdfArray.RemoveName(const AName: PdfString): boolean;
var
  o: TPdfObject;
begin
  result := false;
  o := FindName(AName);
  if o <> nil then
  begin
    fArray.Remove(o);
    if o.ObjectType = otDirectObject then
      o.Free;
    result := true;
  end;
end;

function TPdfArray.SpaceNotNeeded: boolean;
begin
  result := true;
end;


{ TPdfDictionaryElement }

function TPdfDictionaryElement.GetKey: PdfString;
begin
  if self = nil then
    result := ''
  else
    result := fKey.Value;
end;

constructor TPdfDictionaryElement.Create(const AKey: PdfString;
  AValue: TPdfObject; AInternal: boolean);
begin
  if not (AValue is TPdfObject) then
    EPdfInvalidValue.RaiseUtf8('TPdfDictionaryElement(%,%)', [AKey, AValue]);
  fKey := TPdfName.Create(AKey);
  fValue := AValue;
  fIsInternal := AInternal;
end;

destructor TPdfDictionaryElement.Destroy;
begin
  fKey.Free;
  fValue.Free;
  inherited;
end;


{ TPdfDictionary }

function TPdfDictionary.GetItems(Index: integer): TPdfDictionaryElement;
begin
  result := TPdfDictionaryElement(fArray[Index]);
end;

function TPdfDictionary.GetItemCount: integer;
begin
  if self = nil then
    result := 0
  else
    result := fArray.Count;
end;

procedure TPdfDictionary.DirectWriteto(W: TPdfWrite; Secondary: TPdfDictionary);

  procedure WriteArray(aArray: TSynList);
  var
    i: PtrInt;
    e: TPdfDictionaryElement;
  begin
    for i := 0 to aArray.Count - 1 do
    begin
      e := aArray.List[i];
      if not e.IsInternal then
      begin
        e.fKey.WriteTo(W);
        if not e.fValue.SpaceNotNeeded then
          W.Add(' ');
        e.fValue.WriteTo(W);
      end;
    end;
  end;

begin
  inherited InternalWriteTo(W);
  W.Add('<<');
  WriteArray(fArray);
  if Secondary <> nil then
    WriteArray(Secondary.fArray);
  W.Add('>>');
end;

procedure TPdfDictionary.InternalWriteTo(W: TPdfWrite);
begin
  DirectWriteto(W, nil);
end;

constructor TPdfDictionary.Create(AObjectMgr: TPdfObjectMgr);
begin
  inherited Create;
  fArray := TSynList.Create;
  fObjectMgr := AObjectMgr;
end;

destructor TPdfDictionary.Destroy;
var
  i: integer;
begin
  for i := 0 to fArray.Count - 1 do
    TPdfDictionaryElement(fArray[i]).Free;
  fArray.Free;
  inherited;
end;

function TPdfDictionary.ValueByName(const AKey: PdfString): TPdfObject;
var
  i: PtrInt;
  elem: TPdfDictionaryElement;
begin
  if self <> nil then
    for i := 0 to fArray.Count - 1 do
    begin
      elem := fArray.List[i];
      if elem.fKey.Value = AKey then
      begin
        result := elem.Value;
        if result.ObjectType = otVirtualObject then
          if fObjectMgr <> nil then
            result := fObjectMgr.GetObject(result.ObjectNumber)
          else
            result := nil;
        exit;
      end;
    end;
  result := nil;
end;

function TPdfDictionary.PdfNumberByName(const AKey: PdfString): TPdfNumber;
begin
  result := TPdfNumber(ValueByName(AKey));
end;

function TPdfDictionary.PdfTextByName(const AKey: PdfString): TPdfText;
begin
  result := TPdfText(ValueByName(AKey));
end;

function TPdfDictionary.PdfTextValueByName(const AKey: PdfString): PdfString;
var
  P: TPdfText;
begin
  P := TPdfText(ValueByName(AKey));
  if P = nil then
    result := ''
  else
    result := P.Value;
end;

function TPdfDictionary.PdfTextStringValueByName(const AKey: PdfString): string;
var
  P: TPdfTextString;
begin
  P := TPdfTextString(ValueByName(AKey));
  if P = nil then
    result := ''
  else
    result := P.Value;
end;

function TPdfDictionary.PdfTextUtf8ValueByName(const AKey: PdfString): RawUtf8;
var
  P: TPdfTextUtf8;
begin
  P := TPdfTextUtf8(ValueByName(AKey));
  if P = nil then
    result := ''
  else
    result := P.Value;
end;

function TPdfDictionary.PdfRealByName(const AKey: PdfString): TPdfReal;
begin
  result := TPdfReal(ValueByName(AKey));
end;

function TPdfDictionary.PdfNameByName(const AKey: PdfString): TPdfName;
begin
  result := TPdfName(ValueByName(AKey));
end;

function TPdfDictionary.PdfDictionaryByName(const AKey: PdfString): TPdfDictionary;
begin
  result := TPdfDictionary(ValueByName(AKey));
end;

function TPdfDictionary.PdfArrayByName(const AKey: PdfString): TPdfArray;
begin
  result := TPdfArray(ValueByName(AKey));
end;

function TPdfDictionary.PdfBooleanByName(const AKey: PdfString): TPdfBoolean;
begin
  result := TPdfBoolean(ValueByName(AKey));
end;

procedure TPdfDictionary.AddItem(const AKey: PdfString; AValue: TPdfObject;
  AInternal: boolean);
var
  FItem: TPdfDictionaryElement;
begin
  if self = nil then
    exit;
  RemoveItem(AKey);
  if AValue.ObjectType = otDirectObject then
    FItem := TPdfDictionaryElement.Create(AKey, AValue, AInternal)
  else
    FItem := TPdfDictionaryElement.Create(
      AKey, TPdfVirtualObject.Create(AValue.ObjectNumber), AInternal);
  fArray.Add(FItem);
end;

procedure TPdfDictionary.AddItem(const AKey, AValue: PdfString);
begin
  AddItem(AKey, TPdfName.Create(AValue));
end;

procedure TPdfDictionary.AddItem(const AKey: PdfString; AValue: integer);
begin
  AddItem(AKey, TPdfNumber.Create(AValue));
end;

procedure TPdfDictionary.AddItemText(const AKey, AValue: PdfString);
begin
  AddItem(AKey, TPdfText.Create(AValue));
end;

procedure TPdfDictionary.AddItemTextUtf8(const AKey: PdfString; const AValue: RawUtf8);
begin
  AddItem(AKey, TPdfTextUtf8.Create(AValue));
end;

procedure TPdfDictionary.AddItemTextString(const AKey: PdfString; const AValue: string);
begin
  AddItem(AKey, TPdfTextString.Create(AValue));
end;

procedure TPdfDictionary.RemoveItem(const AKey: PdfString);
var
  i: PtrInt;
  e: TPdfDictionaryElement;
begin
  if self <> nil then
    for i := 0 to fArray.Count - 1 do
    begin
      e := fArray.List[i];
      if e.fKey.Value = AKey then
      begin
        fArray.Remove(e);
        e.Free;
        break;
      end;
    end;
end;

function TPdfDictionary.GetTypeOf: PdfString;
var
  n: TPdfName;
begin
  n := PdfNameByName('Type');
  if n <> nil then
    result := n.Value
  else
    result := '';
end;

function TPdfDictionary.SpaceNotNeeded: boolean;
begin
  result := true;
end;


{ TPdfStream }

procedure TPdfStream.InternalWriteTo(W: TPdfWrite);
var
  len: TPdfNumber;
  buflen: integer;
  tmp: TSynTempBuffer;
  buf: pointer;
  {$ifdef USE_PDFSECURITY}
  encLen: cardinal;
  tmpEnc: TSynTempBuffer;
  needTmpEnc: boolean;
  {$endif USE_PDFSECURITY}
begin
  inherited;
  len := fAttributes.PdfNumberByName('Length');
  fWriter.Save; // flush fWriter content
  buf := TMemoryStream(fWriter.fDestStream).Memory;
  buflen := fWriter.Position;
  tmp.buf := nil;
  {$ifdef USE_PDFSECURITY}
  needTmpEnc := false;
  tmpEnc.buf := nil;
  {$endif USE_PDFSECURITY}
  try
    if fFilter = 'FlateDecode' then
      if buflen < 100 then // don't compress tiny blocks
        fFilter := ''
      else
      begin
        tmp.Init(zlibCompressMax(buflen));
        buflen := CompressMem(buf, tmp.buf, buflen, tmp.len, 7, true);
        buf := tmp.buf;
      end;
    {$ifdef USE_PDFSECURITY}
    if (W.fDoc.fEncryption <> nil) and not fDoNotEncrypt then
      encLen := W.fDoc.fEncryption.GetEncryptedSize(buflen)
    else
      encLen := cardinal(buflen);
    if encLen > cardinal(High(integer)) then // AES grew it past 2 GiB
      EPdfInvalidOperation.RaiseUtf8('PDF stream of % bytes past 2 GiB ' +
        'once encrypted', [buflen]);
    len.Value := integer(encLen);
    {$else}
    len.Value := buflen;
    {$endif USE_PDFSECURITY}
    if fFilter <> '' then
      fAttributes.AddItem('Filter', fFilter);
    fAttributes.DirectWriteTo(W, fSecondaryAttributes);
    {$ifdef USE_PDFSECURITY}
    // AES: an empty stream is an IV and one padding block too (7.6.2)
    if (W.fDoc.fEncryption <> nil) and not fDoNotEncrypt then
    begin
      if encLen = cardinal(buflen) then
        // RC4: in-place encryption, same output size
        W.fDoc.fEncryption.EncodeBuffer(buf^, buf^, buflen)
      else
      begin
        // AES: output is larger - use a separate temporary buffer
        tmpEnc.Init(integer(encLen));
        needTmpEnc := true;
        W.fDoc.fEncryption.EncodeBuffer(buf^, tmpEnc.buf^, buflen);
        buf := tmpEnc.buf;
        buflen := integer(encLen);
      end;
    end;
    {$endif USE_PDFSECURITY}
    W.Add(#10'stream'#10).Add(buf, buflen).Add(#10'endstream');
    fWriter.fDestStream.Size := 0; // release internal stream memory
  finally
    tmp.Done;
    {$ifdef USE_PDFSECURITY}
    if needTmpEnc then
      tmpEnc.Done;
    {$endif USE_PDFSECURITY}
  end;
end;

constructor TPdfStream.Create(ADoc: TPdfDocument; DontAddToFXref: boolean);
var
  x: TPdfXRef;
begin
  inherited Create;
  if DontAddToFXref then
    x := nil
  else
  begin
    x := ADoc.fXRef;
    x.AddObject(self);
  end;
  fAttributes := TPdfDictionary.Create(x);
  fAttributes.AddItem('Length', TPdfNumber.Create(0));
  if ADoc.CompressionMethod = cmFlateDecode then
    fFilter := 'FlateDecode';
  fWriter := TPdfWrite.Create(ADoc, TMemoryStream.Create);
end;

destructor TPdfStream.Destroy;
begin
  // nil when a constructor of TPdfImage raised before inherited Create
  if fWriter <> nil then
    fWriter.fDestStream.Free;
  fWriter.Free;
  fAttributes.Free;
  inherited;
end;


{ TPdfBinary }

procedure TPdfBinary.InternalWriteTo(W: TPdfWrite);
begin
  inherited;
  W.Add(Stream.Memory, fStream.Size);
end;

constructor TPdfBinary.Create;
begin
  inherited;
  fStream := TMemoryStream.Create;
end;

destructor TPdfBinary.Destroy;
begin
  fStream.Free;
  inherited;
end;


{ TPdfObjectStream }

function TPdfObjectStream.AddObject(Value: TPdfObject): PtrInt;
begin
  result := fObjectCount;
  inc(fObjectCount);
  if fObjectCount > length(fObject) then
    SetLength(fObject, fObjectCount + 15);
  fObject[result].Number := Value.ObjectNumber;
  fObject[result].Position := fAddingStream.Position;
  Value.InternalWriteTo(fAddingStream);
end;

constructor TPdfObjectStream.Create(aDoc: TPdfDocument);
begin
  inherited Create(aDoc, false);
  Attributes.AddItem('Type', 'ObjStm');
  fAddingStream := TPdfWrite.Create(aDoc, TMemoryStream.Create);
end;

destructor TPdfObjectStream.Destroy;
begin
  fAddingStream.fDestStream.Free;
  fAddingStream.Free;
  inherited;
end;

procedure TPdfObjectStream.InternalWriteTo(W: TPdfWrite);
var
  i: PtrInt;
begin
  Attributes.AddItem('N', fObjectCount);
  for i := 0 to fObjectCount - 1 do
    Writer.Add(fObject[i].Number).Add(' ').Add(fObject[i].Position).Add(' ');
  Attributes.AddItem('First', Writer.Position);
  Writer.Add(fAddingStream.ToPdfString);
  inherited;
end;


{ TPdfWrite }

function TPdfWrite.Add(c: AnsiChar): TPdfWrite;
begin
  if fB >= fBEnd then // avoid GPF
    Save;
  fB^ := c;
  inc(fB);
  result := self;
end;

function TPdfWrite.Add(Value: integer): TPdfWrite;
var
  t: TTemp24;
  P: PAnsiChar;
begin
  if fBEnd - fB <= 24 then
    Save;
  if cardinal(Value) < 1000 then
    if cardinal(Value) < 10 then
    begin
      fB^ := AnsiChar(Value + 48);
      inc(fB);
    end
    else if cardinal(Value) < 100 then
    begin
      PWord(fB)^ := TwoDigitLookupW[Value];
      inc(fB, 2);
    end
    else
    begin
      PCardinal(fB)^ := UINT_999[Value].TextLo;
      inc(fB, 3);
    end
  else
  begin
    P := StrInt32(@t[23], Value);
    MoveFast(P^, fB^, @t[23] - P);
    inc(fB, @t[23] - P);
  end;
  result := self;
end;

function TPdfWrite.AddS(const Text: string): TPdfWrite;
begin
  Add(StringToUtf8(Text));
  result := self;
end;

function TPdfWrite.Add(const Text: RawByteString): TPdfWrite;
begin
  result := Add(pointer(Text), length(Text));
end;

function TPdfWrite.Add(Text: PAnsiChar; Len: PtrInt): TPdfWrite;
begin
  if fBEnd - fB <= Len then
  begin
    Save;
    inc(fDestStreamPosition, Len);
    fDestStream.WriteBuffer(Text^, Len);
  end
  else
  begin
    MoveFast(Text^, fB^, Len);
    inc(fB, Len);
  end;
  result := self;
end;

function TPdfWrite.Add(Value, DigitCount: integer): TPdfWrite;
var
  t: TTemp16;
  i64: array[0..1] of Int64 absolute t;
begin
//  assert(DigitCount<high(t));
  if fBEnd - fB <= 16 then
    Save;
  i64[0] := $3030303030303030; // t[0..14]='0'
  i64[1] := $2030303030303030; // t[15]=' '
  if Value < 0 then
    Value := 0;
  StrUInt32(@t[15], Value);
  inc(DigitCount); // append trailing t[15]=' '
  MoveFast(t[16 - DigitCount], fB^, DigitCount);
  inc(fB, DigitCount);
  result := self;
end;

const
  /// the largest real the float writers write: below the 3.403e38 of
  // ISO 32000-1 Annex C, and below the magnitude where Str() of Delphi
  // writes an exponent (TestWriterRealNumbers)
  PDF_MAX_REAL = 1E35;
  /// the decimals a float writer writes at most: its text stays within a
  // ShortString
  PDF_MAX_DECIMALS = 64;

// a number the float writers can write: Inf and NaN are no PDF number
// (7.3.3), and a bounded value keeps its text short (fTmp, DoubleToAscii)
function PdfReal(Value: double): double;
begin
  if (PInt64(@Value)^ shr 52) and $7ff = $7ff then // Inf or NaN
    result := 0
  else if Value > PDF_MAX_REAL then
    result := PDF_MAX_REAL
  else if Value < -PDF_MAX_REAL then
    result := -PDF_MAX_REAL
  else
    result := Value;
end;

function TPdfWrite.Add(Value: double): TPdfWrite;
var
  Buffer: ShortString;
  L: PtrInt;
begin
  Value := PdfReal(Value);
  {$ifdef DOUBLETOSHORT_USEGRISU}
  DoubleToAscii(0, 2, Value, @Buffer);
  {$else}
  Str(Value:0:2, Buffer);
  {$endif DOUBLETOSHORT_USEGRISU}
  L := ord(Buffer[0]);
  // Grisu writes an exact 0 as '0', not '0.00': trim only after a '.'
  if (L > 3) and (Buffer[L - 2] = '.') and (Buffer[L] = '0') then
    if Buffer[L - 1] = '0' then // '3.00' -> '3'
      dec(L, 3)
    else
      dec(L); // '3.40' -> '3.4'
  if fBEnd - fB <= L then // the text formatted first: its real length
    Save;
  MoveFast(Buffer[1], fB^, L);
  inc(fB, L);
  result := self;
end;

function TPdfWrite.AddColorStr(Color: TPdfColorRGB): TPdfWrite;
var
  X: array[0..3] of byte absolute Color;
begin
  if integer(Color) < 0 then
    Color := GetSysColor(Color and $ff);
  result := AddWithSpace(X[0] / 255).AddWithSpace(X[1] / 255).AddWithSpace(X[2] / 255);
end;

function TPdfWrite.AddEscapeContent(const Text: RawByteString): TPdfWrite;
{$ifdef USE_PDFSECURITY}
var
  tmp: TSynTempBuffer;
{$endif USE_PDFSECURITY}
begin
  {$ifdef USE_PDFSECURITY}
  // AES: an empty string is an IV and one padding block too (7.6.2)
  if fDoc.fEncryption <> nil then
  begin
    if (Text <> '') or
       (fDoc.fEncryption.GetEncryptedSize(0) > 0) then
    begin
      tmp.Init(integer(fDoc.fEncryption.GetEncryptedSize(length(Text))));
      fDoc.fEncryption.EncodeBuffer(pointer(Text)^, tmp.buf^, length(Text));
      AddEscape(tmp.buf, tmp.len);
      tmp.Done;
    end;
  end
  else
  {$endif USE_PDFSECURITY}
  if Text <> '' then
    AddEscape(pointer(Text), length(Text));
  result := self;
end;

function TPdfWrite.AddEscape(Text: PAnsiChar; TextLen: integer): TPdfWrite;
var
  textend: PAnsiChar;
begin
  textend := Text + TextLen;
  while Text < textend do
  begin
    if fB >= fBEnd4 then
      Save;
    case Text^ of
      '(', ')', '\':
        PWord(fB)^ := ord('\') + ord(Text^) shl 8;
      #0:
        begin
          PInteger(fB)^ := ord('\') + ord('0') shl 8 + ord('0') shl 16 + ord('0') shl 24;
          inc(fB, 2);
        end;
      #8:
        PWord(fB)^ := ord('\') + ord('b') shl 8;
      #9:
        PWord(fB)^ := ord('\') + ord('t') shl 8;
      #10:
        PWord(fB)^ := ord('\') + ord('n') shl 8;
      #12:
        PWord(fB)^ := ord('\') + ord('f') shl 8;
      #13:
        PWord(fB)^ := ord('\') + ord('r') shl 8;
    else
      begin
        fB^ := Text^;
        inc(fB);
        inc(Text);
        continue;
      end;
    end;
    inc(fB, 2);
    inc(Text);
  end;
  result := self;
end;

const // should be local for better code generation
  HexChars: TTemp16 = '0123456789ABCDEF';
  // the bytes a name holds as #xx: all but the regular characters (ISO
  // 32000-1 7.3.5) - the space too, e.g. of a CFF font name
  ESCAPENAME: TSynAnsicharSet = [
    #1..#32, '%', '(', ')', '<', '>', '[', ']', '{', '}', '/', '#', #127..#255];

function TPdfWrite.AddEscapeName(Text: PAnsiChar): TPdfWrite;
var
  c: cardinal;
begin
  if Text <> nil then
    repeat
      if fB >= fBEnd4 then
        Save;
      c := ord(Text^);
      if c = 0 then
        break
      else if AnsiChar(c) in ESCAPENAME then
      begin
        fB[0] := '#';
        fB[1] := HexChars[c shr 4];
        fB[2] := HexChars[c and $F];
        inc(fB, 3);
        inc(Text);
      end
      else
      begin
        fB^ := AnsiChar(c);
        inc(fB);
        inc(Text);
      end;
    until false;
  result := self;
end;

function TPdfWrite.AddEscapeText(Text: PAnsiChar; Font: TPdfFont): TPdfWrite;
begin // this function is intented to use with Tj or '
  if Text <> nil then
    repeat
      if fB >= fBEnd4 then
        Save;
      if Font <> nil then
        if Text^ in [#1..#31, #160] then
          include(Font.fWinAnsiUsed, ' ') // the code written below
        else
          include(Font.fWinAnsiUsed, Text^);
      case Text^ of
        #0:
          break;
        #1..#31, #160:
          begin
            // fixed space is written as normal space; a control character
            // too, as it is measured: a font has no glyph for it
            fB^ := ' ';
            inc(fB);
            inc(Text);
          end;
        #40, #41, #92:
          begin // see PDF 2nd ed. p. 290
            fB[1] := Text^;
            fB[0] := '\';
            inc(fB, 2);
            inc(Text);
          end;
      else
        begin
          fB^ := Text^;
          inc(fB);
          inc(Text);
        end;
      end;
    until false;
  result := self;
end;

function TPdfWrite.AddHex(const Bin: PdfString): TPdfWrite;
var
  L, len: PtrInt;
  PW: pointer;
begin
  len := length(Bin);
  PW := pointer(Bin);
  repeat
    L := len;
    if PtrInt(fBEnd - fB) <= L * 2 then // note: PtrInt(fBEnd - fB) could be < 0
    begin
      Save;
      if L > high(fTmp) shr 1 then
        L := high(fTmp) shr 1;
    end;
    mormot.core.text.BinToHex(PW, fB, L);
    inc(PByte(PW), L);
    inc(fB, L * 2);
    dec(len, L);
  until len = 0;
  result := self;
end;

function TPdfWrite.AddHex4(aWordValue: cardinal): TPdfWrite;
var
  v: cardinal;
begin
  if fB >= fBEnd4 then
    Save;
  v := aWordValue shr 8;
  aWordValue := aWordValue and $ff;
  fB[0] := HexChars[v shr 4];            // MSB stored first (BigEndian)
  fB[1] := HexChars[v and $F];
  fB[2] := HexChars[aWordValue shr 4];   // LSB stored last (BigEndian)
  fB[3] := HexChars[aWordValue and $F];
  inc(fB, 4);
  result := self;
end;

procedure TPdfWrite.AddRGB(P: PAnsiChar; PInc, Count: integer);
begin
  while Count > 0 do
  begin
    dec(Count);
    if fB >= fBEnd4 then
      Save;
    fB[0] := P[2];  // write the RGB value in expected order
    fB[1] := P[1];
    fB[2] := P[0];
    inc(fB, 3);
    inc(P, PInc);
  end;
end;

function TPdfWrite.AddIso8601(DateTime: TDateTime): TPdfWrite;
begin // add e.g. '2010-06-16T15:06:59'
  result := Add(DateTimeToIso8601(DateTime, true, 'T'));
end;

function TPdfWrite.AddWithSpace(Value: double): TPdfWrite;
var
  tmp: ShortString;
  L: integer;
begin
  Value := PdfReal(Value);
  // Value := Trunc(Value * 100 + 0.5) / 100; // 2 decim rounding done by str()
  if abs(Value) < 1E-2 then
    Add('0 ')
  else
  begin
    {$ifdef DOUBLETOSHORT_USEGRISU}
    DoubleToAscii(0, 2, Value, @tmp);
    {$else}
    Str(Value:0:2, tmp);
    {$endif DOUBLETOSHORT_USEGRISU}
    L := ord(tmp[0]);
    if tmp[L] = '0' then
      if tmp[L - 1] = '0' then // '3.00' -> '3 '
        dec(L, 2)
      else // '3.40' -> '3.4 '
    else
      inc(L);  // '3.45' -> '3.45 '
    tmp[L] := ' '; // append space at the end
    if fBEnd - fB <= L then
      Save;
    MoveFast(tmp[1], fB^, L);
    inc(fB, L);
  end;
  result := self;
end;

function TPdfWrite.AddIntegerBin(value: integer; bytesize: cardinal): TPdfWrite;
var
  i: cardinal;
begin
  if fBEnd - fB <= 4 then
    Save;
  for i := 1 to bytesize do
    fB[i - 1] := PAnsiChar(@value)[bytesize - i];
  inc(fB, bytesize);
  result := self;
end;

function TPdfWrite.AddWithSpace(Value: double; Decimals: cardinal): TPdfWrite;
var
  tmp: ShortString;
  L: integer;
begin
  Value := PdfReal(Value);
  if Value = 0 then // as Grisu writes it: Str() gives '0.000000'
  begin
    result := Add('0 ');
    exit;
  end;
  if Decimals > PDF_MAX_DECIMALS then
    Decimals := PDF_MAX_DECIMALS;
  {$ifdef DOUBLETOSHORT_USEGRISU}
  DoubleToAscii(0, Decimals, Value, @tmp);
  {$else}
  Str(Value:0:Decimals, tmp);
  {$endif DOUBLETOSHORT_USEGRISU}
  L := ord(tmp[0]) + 1;
  tmp[L] := ' '; // append space at the end
  if fBEnd - fB <= L then
    Save;
  MoveFast(tmp[1], fB^, L);
  inc(fB, L);
  result := self;
end;

function TPdfWrite.AddFrom(source: TStream): TPdfWrite;
begin
  if Assigned(source) then
  begin
    if fB <> @fTmp then
      Save; // flush pending data from buffer
    if (fDestStreamPosition = 0) and
       fDestStream.InheritsFrom(TMemoryStream) then
    begin
      // optimize reading all content with no temp buffer
      TMemoryStream(fDestStream).LoadFromStream(source);
      fDestStreamPosition := TMemoryStream(fDestStream).Size;
    end
    else
      // StreamCopyUntilEnd() = read() + write() seems safer than CopyFrom()
      inc(fDestStreamPosition, StreamCopyUntilEnd(source, fDestStream));
  end;
  result := self;
end;

procedure TPdfWrite.ToWideChar(const Ansi: PdfString; out Dest: TSynTempBuffer);
begin
  Dest.Init(Length(Ansi) * 2 + 2); // maximum possible length
  Dest.len := fDoc.Engine.AnsiBufferToUnicode(
    Dest.buf, pointer(Ansi), Length(Ansi)) - Dest.buf;
end;

function TPdfWrite.AddToUnicodeHex(const Text: PdfString): TPdfWrite;
var
  tmp: TSynTempBuffer;
begin
  ToWideChar(Text, tmp);
  AddUnicodeHex(tmp.buf, tmp.len);
  tmp.Done;
  result := self;
end;

function TPdfWrite.AddToUnicodeHexText(const Text: PdfString; NextLine: boolean;
  Canvas: TPdfCanvas): TPdfWrite;
var
  tmp: TSynTempBuffer;
begin
  ToWideChar(Text, tmp);
  try
    AddUnicodeHexText(tmp.buf, tmp.len, NextLine, Canvas);
  finally
    tmp.Done; // a character refused under PDF/A or PDF/UA raises
  end;
  result := self;
end;

function TPdfWrite.AddUnicodeHex(PW: PWideChar; WideCharCount: integer): TPdfWrite;

  procedure BinToHex4(Bin, Hex: PAnsiChar; BinWords: integer); // BigEndian order
  var
    j, v: cardinal;
  begin
    for j := 1 to BinWords do
    begin
      v := byte(Bin^);
      inc(Bin);
      Hex[2] := HexChars[v shr 4];   // LSB stored last (BigEndian)
      Hex[3] := HexChars[v and $F];
      v := byte(Bin^);
      inc(Bin);
      Hex[0] := HexChars[v shr 4];   // MSB stored first (BigEndian)
      Hex[1] := HexChars[v and $F];
      inc(Hex, 4);
    end;
  end;

var
  L: PtrInt;
begin
  if WideCharCount > 0 then
  begin
    repeat
      L := WideCharCount;
      if fBEnd - fB <= L * 4 then
      begin
        Save;
        if L > high(fTmp) shr 2 then
          L := high(fTmp) shr 2; // max WideCharCount allowed in Tmp[]
      end;
      BinToHex4(pointer(PW), fB, L);
      inc(PByte(PW), L * 2);
      inc(fB, L * 4);
      dec(WideCharCount, L);
    until WideCharCount = 0;
  end;
  result := self;
end;

function TPdfWrite.AddUnicodeHexString(PW: PWideChar;
  WideCharCount: integer): TPdfWrite;
{$ifdef USE_PDFSECURITY}
var
  be, enc: RawByteString;
  p: PByteArray;
  i: PtrInt;
{$endif USE_PDFSECURITY}
begin
  {$ifdef USE_PDFSECURITY}
  if fDoc.fEncryption <> nil then
  begin
    // ISO 32000-1 7.6.2: the whole string is encrypted, its BOM included
    SetLength(be, WideCharCount * 2 + 2);
    p := pointer(be);
    p[0] := $fe;
    p[1] := $ff;
    for i := 0 to WideCharCount - 1 do
    begin
      p[i * 2 + 2] := PWordArray(PW)[i] shr 8;
      p[i * 2 + 3] := PWordArray(PW)[i] and $ff;
    end;
    SetLength(enc, fDoc.fEncryption.GetEncryptedSize(length(be)));
    fDoc.fEncryption.EncodeBuffer(pointer(be)^, pointer(enc)^, length(be));
    result := Add('<').AddHex(enc).Add('>');
    exit;
  end;
  {$endif USE_PDFSECURITY}
  result := Add('<FEFF').AddUnicodeHex(PW, WideCharCount).Add('>');
end;

const
  SHOWTEXTCMD: array[boolean] of PdfString = (' Tj'#10, ' '''#10);

procedure TPdfWrite.AddShapedRun(const Run: TFontShapedRun;
  WinAnsiTtf: TPdfFontTrueType; Canvas: TPdfCanvas);
var
  i, n, kern: integer;
  hasOffsets: boolean;
  Widths: TIntegerDynArray;

  function Offset(i: integer): integer;
  begin
    if Run.Offsets = nil then
      result := 0
    else
      result := Run.Offsets[i];
  end;

begin
  // the font the run was shaped with: a run drawn unshaped before may have
  // left the fallback font active
  if WinAnsiTtf.UnicodeFont = nil then
    WinAnsiTtf.CreateAssociatedUnicodeFont;
  Canvas.SetPdfFont(WinAnsiTtf.UnicodeFont, Canvas.fPage.FontSize);
  n := length(Run.Glyphs);
  if n = 0 then
    exit; // every glyph of the run draws nothing: the font switch only
  if Run.Advances = nil then
  begin
    // the advances of the font apply (Uniscribe): one Tj
    Add('<');
    for i := 0 to n - 1 do
      AddHex4(WinAnsiTtf.GlyphCode(
        WinAnsiTtf.GetAndMarkGlyphAsUsed(Run.Glyphs[i])));
    Add('> Tj'#10);
    exit;
  end;
  // register every glyph first, and keep the width that actually lands in /W.
  // It is the font's own 'hmtx' advance, which is what ISO 14289-1 7.21.5
  // requires and is not always what the shaper returns: HarfBuzz reports the
  // *positioned* advance, so a glyph with a GPOS cursive adjustment comes back
  // shortened by the same amount it is offset. The viewer advances the pen by
  // /W, so wherever the two differ the difference has to be made up in the TJ
  // array - otherwise correcting /W would move the text.
  SetLength(Widths, n);
  for i := 0 to n - 1 do
  begin
    WinAnsiTtf.GetAndMarkGlyphAsUsedWithWidth(Run.Glyphs[i], Run.Advances[i]);
    Widths[i] := WinAnsiTtf.UsedWideGlyphWidth(Run.Glyphs[i]);
    if Widths[i] < 0 then
      Widths[i] := Run.Advances[i]; // unknown: assume the shaper's value is used
  end;
  hasOffsets := false;
  for i := 0 to n - 1 do
    if (Offset(i) <> 0) or
       (Widths[i] <> Run.Advances[i]) then
    begin
      hasOffsets := true;
      break;
    end;
  if not hasOffsets then
  begin
    // fast path: nothing to correct - single Tj
    Add('<');
    for i := 0 to n - 1 do
      AddHex4(WinAnsiTtf.GlyphCode(Run.Glyphs[i]));
    Add('> Tj'#10);
  end
  else
  begin
    // per-glyph positioning via TJ.
    // PDF TJ: positive kern = shift left by kern/1000 text units.
    // A shaper's offset > 0 = shift right -> TJ kern = -offset.
    // Between glyph i-1 and i: kern = Offsets[i-1] - Offsets[i], plus the
    // advance error (Widths[i-1] - Advances[i-1]) the viewer has just applied.
    Add('[');
    if Offset(0) <> 0 then
      Add(-Offset(0)).Add(' ');
    for i := 0 to n - 1 do
    begin
      Add('<');
      AddHex4(WinAnsiTtf.GlyphCode(Run.Glyphs[i]));
      Add('>');
      kern := Widths[i] - Run.Advances[i];
      if i < n - 1 then
        inc(kern, Offset(i) - Offset(i + 1));
      if kern <> 0 then
        Add(' ').Add(kern);
    end;
    // restore pen position after last offset
    if Offset(n - 1) <> 0 then
      Add(' ').Add(Offset(n - 1));
    Add('] TJ'#10);
  end;
end;

function TPdfWrite.AddShapedFallback(PW: PWideChar; PWLen: integer;
  const Run: TFontShapedRun; WinAnsiTtf: TPdfFontTrueType;
  Canvas: TPdfCanvas): boolean;
var
  doc: TPdfDocument;
  shaper: IFontRunShaper;
  fallback: TPdfFontTrueType;
  r: TFontShapedRun;
begin
  result := false;
  doc := Canvas.fDoc;
  // a part shaped with the font's missing glyph, or one the shaper could not
  // shape with the font (Uniscribe: a script the font lacks)
  if not ((Run.Outcome = fsoMissingGlyphs) or
          ((Run.Kind = fskPlain) and
           (Run.Outcome = fsoFailed))) or
     not doc.fUseFontFallBack or
     (doc.fFontFallBackIndex < 0) or
     not Supports(FontShaper, IFontRunShaper, shaper) then
    exit;
  // AForceTtf >= 0: the font object only, the page font stays
  fallback := Canvas.SetFont('', Canvas.fPage.FontSize, WinAnsiTtf.fStyle,
    -1, doc.fFontFallBackIndex) as TPdfFontTrueType;
  if fallback = nil then
    exit;
  fallback := fallback.WinAnsiFont;
  if fallback = WinAnsiTtf then
    exit; // the main font is the fallback font
  r := Run;
  if not shaper.ShapeRun(PW, PWLen, fallback.fFace.Handle, r) or
     (r.Outcome <> fsoDone) or // the fallback face lacks a glyph too
     ((r.Kind <> fskShaped) and
      (r.Kind <> fskSkip)) or
     ((r.Advances <> nil) and
      (length(r.Advances) <> length(r.Glyphs))) or
     ((r.Offsets <> nil) and
      ((r.Advances = nil) or
       (length(r.Offsets) <> length(r.Glyphs)))) then
    exit;
  if r.Kind = fskShaped then
    AddShapedRun(r, fallback, Canvas);
  result := true;
end;

function TPdfWrite.AddUnicodeHexTextShaped(PW: PWideChar; PWLen: integer;
  WinAnsiTtf: TPdfFontTrueType; NextLine: boolean; Canvas: TPdfCanvas): boolean;
var
  Runs: TFontShapedRuns;
  run: ^TFontShapedRun;
  i, covered: integer;
  tmp: TSynTempBuffer;
begin
  result := false;
  if (FontShaper = nil) or
     (WinAnsiTtf = nil) or
     (PWLen <= 0) then
    exit;
  Runs := nil; // a managed out parameter: silences FPC
  if not FontShaper.Shape(PW, PWLen, WinAnsiTtf.fFace.Handle,
       Canvas.RightToLeftText, Runs) then
    exit; // e.g. no part of the text needs shaping
  // check every run before anything is written: runs which do not cover the
  // text, or arrays this writer cannot draw, leave it to the simple path
  covered := 0;
  for i := 0 to high(Runs) do
  begin
    run := @Runs[i];
    if (run^.TextStart < 0) or
       (run^.TextLen <= 0) or // a run covers at least one code unit
       (run^.TextStart + run^.TextLen > PWLen) or
       ((run^.Kind = fskShaped) and
        (((run^.Advances <> nil) and
          (length(run^.Advances) <> length(run^.Glyphs))) or
         ((run^.Offsets <> nil) and
          ((run^.Advances = nil) or // offsets are drawn with the advances only
           (length(run^.Offsets) <> length(run^.Glyphs)))))) then
      exit;
    inc(covered, run^.TextLen);
  end;
  if covered <> PWLen then
    exit;
  result := true;
  if NextLine then
    Canvas.MoveToNextLine; // once, before the first run
  for i := 0 to high(Runs) do
    if not AddShapedFallback(PW, PWLen, Runs[i], WinAnsiTtf, Canvas) then
      if (Runs[i].Kind = fskPlain) or
         (Runs[i].Outcome = fsoUnknown) then // the shaper left it unset
      begin
        // the simple path reads up to a #0, and falls back per character
        tmp.Init(PW + Runs[i].TextStart, Runs[i].TextLen * 2);
        try
          PWordArray(tmp.buf)[Runs[i].TextLen] := 0;
          AddUnicodeHexTextNoUniScribe(tmp.buf, WinAnsiTtf, false, Canvas);
        finally
          tmp.Done; // a character refused under PDF/A or PDF/UA raises
        end;
      end
      else if Runs[i].Kind = fskShaped then
      begin
        if (Runs[i].Outcome = fsoMissingGlyphs) and
           (Canvas.fDoc.NotdefRefusedBy <> '') then
          EPdfInvalidOperation.RaiseUtf8('%: "%" lacks a glyph of the ' +
            'shaped text at % and no fallback font has it - set ' +
            'FontFallBackName to a font that has it', [
            Canvas.fDoc.NotdefRefusedBy,
            Canvas.fDoc.fTrueTypeFonts[WinAnsiTtf.fTrueTypeFontsIndex - 1],
            Runs[i].TextStart]);
        AddShapedRun(Runs[i], WinAnsiTtf, Canvas);
      end;
      // fskSkip: nothing to draw
end;

// a default-ignorable code point (Unicode 5.21): a format or join control
// draws nothing
function IsDefaultIgnorable(c: cardinal): boolean;
begin
  case c of
    $00AD, $034F, $061C, $115F, $1160, $17B4, $17B5, $180B..$180F,
    $200B..$200F, $202A..$202E, $2060..$206F, $3164, $FE00..$FE0F, $FEFF,
    $FFA0, $FFF0..$FFF8:
      result := true;
  else
    result := false;
  end;
end;

procedure TPdfWrite.AddGlyphFromChar(Char: WideChar; Canvas: TPdfCanvas;
  Ttf: TPdfFontTrueType; NextLine: PBoolean);
var
  changed: boolean;
  fnt: TPdfFontTrueType;
  Glyph: word;
  idx: integer;
  doc: TPdfDocument;
begin
  assert((Ttf <> nil) and not Ttf.Unicode);
  if (Char > #0) and
     (Char < ' ') then
    Char := ' '; // a control character as AddEscapeText writes it
  changed := fAddGlyphFont = fNone;
  idx := Ttf.FindOrAddUsedWideChar(Char); // grow fUsedWide before reading it
  if idx < length(Ttf.fUsedWide) then
    Glyph := Ttf.fUsedWide[idx].Glyph
  else
    Glyph := 0;
  if (Glyph = 0) and
     IsDefaultIgnorable(ord(Char)) then
    exit; // no glyph for a control: nothing to draw, nor to fall back for
  doc := Canvas.fDoc;
  if (Glyph = 0) and
     doc.fUseFontFallBack and
     (doc.fFontFallBackIndex >= 0) then
  begin
    if fAddGlyphFont = fMain then
    begin
      AddGlyphFlush(Canvas, Ttf, NextLine);
      changed := true; // the fallback string is a new one
    end;
    fAddGlyphFont := fFallBack;
    // the canvas drawn on: a form's has its own page, the document's none
    // before the first AddPage
    fnt := Canvas.SetFont('', Canvas.fPage.FontSize, Ttf.fStyle, -1,
      doc.fFontFallBackIndex) as TPdfFontTrueType;
    assert(not fnt.Unicode);
    idx := fnt.FindOrAddUsedWideChar(Char);
    if idx < length(fnt.fUsedWide) then
      Glyph := fnt.fUsedWide[idx].Glyph
    else
      Glyph := 0;
  end
  else
  begin
    if fAddGlyphFont = fFallBack then
    begin
      AddGlyphFlush(Canvas, Ttf, NextLine);
      changed := true;
    end;
    fAddGlyphFont := fMain;
    fnt := Ttf;
  end;
  if (Glyph = 0) and
     (Canvas.fDoc.NotdefRefusedBy <> '') then
    EPdfInvalidOperation.RaiseUtf8('%: U+% is in neither "%" nor the ' +
      'fallback font - set FontFallBackName to a font that has it', [
      Canvas.fDoc.NotdefRefusedBy, IntToHex(ord(Char), 4),
      Canvas.fDoc.fTrueTypeFonts[Ttf.fTrueTypeFontsIndex - 1]]);
  fnt.fDrawnCode.Add(ord(Char)); // not only measured: its /ToUnicode value
  if (Canvas.fPage.Font <> fnt.UnicodeFont) and
     (fnt.UnicodeFont = nil) then
    fnt.CreateAssociatedUnicodeFont;
  Canvas.SetPdfFont(fnt.UnicodeFont, Canvas.fPage.FontSize);
  if changed then
  begin
    // Tw applies to the one-byte code 32 only (ISO 32000-1 9.3.3): a word
    // spacing becomes an adjustment after each space of a TJ array
    fAddGlyphTJ := (Canvas.fPage.WordSpace <> 0) and
                   (Canvas.fPage.FontSize > 0) and
                   fnt.Type0Only; // glyf faces: their output as before
    if fAddGlyphTJ then
    begin
      if (NextLine <> nil) and
         NextLine^ then
      begin
        Add('T*'#10); // TJ has no form that moves to the next line first
        NextLine^ := false;
      end;
      Add('[<');
    end
    else
      Add('<');
  end;
  AddHex4(fnt.GlyphCode(Glyph)); // the code of the face drawing it
  if fAddGlyphTJ and
     ((Char = ' ') or
      (Char = #160)) then
    Add('> ').AddWithSpace(-1000 * Canvas.fPage.WordSpace /
      Canvas.fPage.FontSize).Add('<');
end;

procedure TPdfWrite.AddGlyphFlush(Canvas: TPdfCanvas; Ttf: TPdfFontTrueType;
  NextLine: PBoolean);
var
  nxtlin: boolean;
begin
  if fAddGlyphFont = fNone then
    exit;
  if NextLine = nil then
    nxtlin := false
  else
  begin
    nxtlin := NextLine^;
    NextLine^ := false;  // MoveToNextLine only once
  end;
  fAddGlyphFont := fNone;
  if fAddGlyphTJ then
    Add('>] TJ'#10) // NextLine was written before the array
  else
    Add('>').Add(SHOWTEXTCMD[nxtlin]);
end;

procedure TPdfWrite.AddUnicodeHexTextNoUniScribe(PW: PWideChar;
  Ttf: TPdfFontTrueType; NextLine: boolean; Canvas: TPdfCanvas);
var
  ansi: integer;
  symbolfont, type0only: boolean;

  // a WinAnsi character the face lacks is drawn by glyph, which falls back
  function Missing(aAnsi: integer): boolean;
  begin
    result := (Ttf <> nil) and
              not symbolfont and
              not type0only and
              Ttf.WinAnsiMissing(aAnsi);
  end;

begin
  type0only := false;
  if Ttf <> nil then
  begin
    if Ttf.UnicodeFont <> nil then
      symbolfont := Ttf.UnicodeFont.fIsSymbolFont
    else
      symbolfont := Ttf.fIsSymbolFont;
    Ttf := Ttf.WinAnsiFont; // we expect the WinAnsi font in the code below
    type0only := Ttf.Type0Only; // WinAnsi characters as glyphs too
  end
  else
    symbolfont := false;
  ansi := WideCharToWinAnsi(cardinal(PW^));
  if (Ttf = nil) and
     (ansi < 0) then
    ansi := ord('?'); // WinAnsi only font shows ? glyph for unicode chars
  while ansi <> 0 do
  begin
    if (ansi > 0) and
       not symbolfont and
       not type0only and
       not Missing(ansi) then
    begin
      // add WinAnsi-encoded chars as such
      if (Ttf <> nil) and
         (Canvas.fPage.Font <> Ttf) then
        Canvas.SetPdfFont(Ttf, Canvas.fPage.FontSize);
      Add('(');
      repeat
        case ansi of
          40, 41, 92:
            Add('\');   // see PDF 2nd ed. p. 290
          1..31, 160:
            ansi := 32; // fixed space and control characters: see AddEscapeText
        end;
        Ttf.AddUsedWinAnsiChar(AnsiChar(ansi));
        Add(AnsiChar(ansi));
        inc(PW);
        ansi := WideCharToWinAnsi(cardinal(PW^));
        if (Ttf = nil) and
           (ansi < 0) then
          ansi := ord('?'); // WinAnsi only font shows ? glyph for unicode chars
      until (ansi <= 0) or
            Missing(ansi);
      Add(')').Add(SHOWTEXTCMD[NextLine]);
      NextLine := false; // MoveToNextLine only once
    end;
    if ansi = 0 then
      break;
    // here we know that PW^ is not a Win-ansi glyph, and that Ttf exists
    repeat
      AddGlyphFromChar(PW^, Canvas, Ttf, @NextLine);
      inc(PW);
      ansi := WideCharToWinAnsi(cardinal(PW^));
      if ansi = 160 then
        ansi := 32;
      // a space ends the run: WinAnsi 32, where Tw applies - it starts a new
      // glyph string for a symbol face; in the run for Type0Only, or if missing
    until (ansi = 0) or
          ((ansi > 0) and
           not type0only and
           not Missing(ansi));
    AddGlyphFlush(Canvas, Ttf, @NextLine);
  end;
end;

function TPdfWrite.AddUnicodeHexText(PW: PWideChar; PWLen: integer; NextLine: boolean;
  Canvas: TPdfCanvas): TPdfWrite;
var
  ttf, cur: TPdfFontTrueType;
  shaped: boolean;
begin
  if PW <> nil then
  begin
    if Canvas.fPage.fFont.FTrueTypeFontsIndex = 0 then
      ttf := nil
    else
      ttf := TPdfFontTrueType(Canvas.fPage.fFont);
    // UseUniscribe is the one shaping switch; the shaper decides which text
    // needs shaping and leaves a Latin text to the simple path
    shaped := Canvas.fDoc.UseUniScribe and
              (ttf <> nil) and
              AddUnicodeHexTextShaped(PW, PWLen, ttf.WinAnsiFont, NextLine, Canvas);
    if not shaped then
      AddUnicodeHexTextNoUniScribe(PW, ttf, NextLine, Canvas);
    // a text ending on a fallback glyph left the fallback font selected: the
    // next text and its measure belong to the caller's font again
    if ttf <> nil then
    begin
      cur := TPdfFontTrueType(Canvas.fPage.fFont);
      if (cur <> ttf) and
         (cur.WinAnsiFont <> ttf.WinAnsiFont) then
        Canvas.SetPdfFont(ttf, Canvas.fPage.FontSize);
    end;
  end;
  result := self;
end;

function TPdfWrite.AddGlyphs(Glyphs: PWord; GlyphsCount: integer;
  Canvas: TPdfCanvas; AVisAttrsPtr: pointer): TPdfWrite;
begin
  if (Glyphs <> nil) and
     (GlyphsCount > 0) then
    if Canvas.fPage.fFont.FTrueTypeFontsIndex <> 0 then // we need a ttf font
      AddGlyphsOf(TPdfFontTrueType(Canvas.fPage.fFont), Glyphs, GlyphsCount,
        Canvas, AVisAttrsPtr);
  result := self;
end;

procedure TPdfWrite.AddGlyphsOf(Ttf: TPdfFontTrueType; Glyphs: PWord;
  GlyphsCount: integer; Canvas: TPdfCanvas; AVisAttrsPtr: pointer);
var
  first: boolean;
  glyph: integer;
  {$ifdef USE_UNISCRIBE}
  attr: PScriptVisAttr;
  {$endif USE_UNISCRIBE}
begin
  if (Glyphs <> nil) and
     (GlyphsCount > 0) then
  begin
    if (Canvas.fPage.Font <> Ttf.UnicodeFont) and
       (Ttf.UnicodeFont = nil) then
      Ttf.CreateAssociatedUnicodeFont;
    Canvas.SetPdfFont(Ttf.UnicodeFont, Canvas.fPage.FontSize);
    first := true;
    {$ifdef USE_UNISCRIBE}
    attr := AVisAttrsPtr;
    {$endif USE_UNISCRIBE}
    while GlyphsCount > 0 do
    begin
      {$ifdef USE_UNISCRIBE}
      if (attr = nil) or
         not (attr^.fFlags * [fDiacritic, fZeroWidth] = [fZeroWidth]) then
      {$endif USE_UNISCRIBE}
      begin
        glyph := Ttf.WinAnsiFont.GetAndMarkGlyphAsUsed(Glyphs^);
        // this font shall by definition contain all needed glyphs
        // -> no Font Fallback is to be implemented here
        if first then
        begin
          first := false;
          Add('<');
        end;
        AddHex4(Ttf.WinAnsiFont.GlyphCode(glyph));
      end;
      inc(Glyphs);
      dec(GlyphsCount);
      {$ifdef USE_UNISCRIBE}
      if attr <> nil then
        inc(attr);
      {$endif USE_UNISCRIBE}
    end;
    if not first then
      Add('> Tj'#10);
  end;
end;

function TPdfWrite.AddWithSpace(Value: integer): TPdfWrite;
var
  t: array[0..25] of AnsiChar;
  P: PAnsiChar;
  L: integer;
begin
  if fBEnd - fB <= 16 then
    Save;
  if cardinal(Value) < 1000 then
    if cardinal(Value) < 10 then
    begin
      PWord(fB)^ := Value + (48 + 32 shl 8);
      inc(fB, 2);
    end
    else if cardinal(Value) < 100 then
    begin
      PCardinal(fB)^ := TwoDigitLookupW[Value] + 32 shl 16;
      inc(fB, 3);
    end
    else
    begin
      PCardinal(fB)^ := UINT_999[Value].TextLo + 32 shl 24;
      inc(fB, 4);
    end
  else
  begin
    t[24] := ' ';
    P := StrInt32(@t[24], Value);
    L := @t[25] - P;
    MoveFast(P^, fB^, L);
    inc(fB, @t[25] - P);
  end;
  result := self;
end;

constructor TPdfWrite.Create(Destination: TPdfDocument; DestStream: TStream);
begin
  fDoc := Destination;
  fDestStream := DestStream;
  fDestStreamPosition := fDestStream.Position;
  fB := @fTmp;
  fBEnd := fB + high(fTmp);
  fBEnd4 := fBEnd - 4;
end;

function TPdfWrite.Position: integer;
var
  pos: Int64;
begin
  pos := fDestStreamPosition + PtrInt((PtrUInt(fB) - PtrUInt(@fTmp)));
  if pos > High(integer) then
    EPdfInvalidOperation.RaiseUtf8('PDF offset % past 2 GiB: the 32-bit ' +
      'offsets of the cross-reference table would wrap', [pos]);
  result := pos;
end;

procedure TPdfWrite.Save;
var
  L: integer;
begin
  L := PtrUInt(fB) - PtrUInt(@fTmp);
  inc(fDestStreamPosition, L);
  fDestStream.WriteBuffer(fTmp, L);
  fB := @fTmp;
end;

function TPdfWrite.ToPdfString: PdfString;
begin
  if fDestStreamPosition = 0 then
    // we remained in the internal buffer -> not necessary to use stream
    FastSetRawByteString(result, @fTmp, PtrUInt(fB) - PtrUInt(@fTmp))
  else
  begin
    // we used the stream -> flush remaining, and get whole data at once
    Save;
    result := '';
    SetLength(result, fDestStreamPosition);
    fDestStream.Seek(0, soBeginning);
    fDestStream.Read(pointer(result)^, fDestStreamPosition);
  end;
end;


{ TPdfTrailer }

constructor TPdfTrailer.Create(AObjectMgr: TPdfObjectMgr);
begin
  inherited Create;
  fAttributes := TPdfDictionary.Create(AObjectMgr);
  fAttributes.AddItem('Size', TPdfNumber.Create(0));
end;

procedure TPdfTrailer.WriteTo(var W: TPdfWrite);
type
  TXRefType = (xrefFree, xrefInUse, xrefInUseCompressed);
const
  TYPEWIDTH = 1;
var
  offsetWidth, genWidth, i: integer;
  WR: TPdfWrite;
  e: TPdfXrefEntry;
begin
  if fCrossReference = nil then
  begin
    W.Add('trailer' + CRLF);
    fAttributes.WriteTo(W);
  end
  else
  begin
    if fXrefAddress < 60000 then
      offsetWidth := 2
    else if fXrefAddress < 13421772 then
      offsetWidth := 3
    else
      offsetWidth := 4;
    if (fObjectStream = nil) or
       (fObjectStream.ObjectCount < 255) then
      genWidth := 1
    else if fObjectStream.ObjectCount < 65535 then
      genWidth := 2
    else
      genWidth := 3;
    fAttributes.AddItem('W',
      TPdfArray.Create(nil, [TYPEWIDTH, offsetWidth, genWidth]));
    WR := fCrossReference.Writer;
    WR.AddIntegerBin(ord(xrefFree), TYPEWIDTH).
       AddIntegerBin(0, offsetWidth).
       AddIntegerBin(-1, genWidth);
    for i := 1 to fXRef.ItemCount - 1 do
    begin
      e := fXRef.Items[i];
      if e.ObjectStreamIndex >= 0 then
      begin
        assert(fObjectStream <> nil);
        WR.AddIntegerBin(ord(xrefInUseCompressed), TYPEWIDTH).
           AddIntegerBin(fObjectStream.ObjectNumber, offsetWidth).
           AddIntegerBin(e.ObjectStreamIndex, genWidth);
      end
      else
      begin
        WR.AddIntegerBin(ord(xrefInUse), TYPEWIDTH).
          AddIntegerBin(e.ByteOffset, offsetWidth).
          AddIntegerBin(e.GenerationNumber, genWidth);
      end;
    end;
    fCrossReference.WriteValueTo(W);
  end;
  W.Add(CRLF + 'startxref' + CRLF).
    Add(fXrefAddress).
    Add(CRLF + '%%EOF' + CRLF);
end;

destructor TPdfTrailer.Destroy;
begin
  fAttributes.Free;
  inherited;
end;

procedure TPdfTrailer.ToCrossReference(Doc: TPdfDocument);
var
  i: integer;
  e: TPdfXrefEntry;
  {$ifdef USE_PDFSECURITY}
  enc: TPdfEncryption;
  {$endif USE_PDFSECURITY}
begin
  fXRef := Doc.fXRef;
  fCrossReference := TPdfStream.Create(Doc);
  fCrossReference.fSecondaryAttributes := fAttributes;
  fAttributes.AddItem('Type', 'XRef');
  {$ifdef USE_PDFSECURITY}
  fCrossReference.fDoNotEncrypt := true;
  if Doc.fEncryption <> nil then
    exit; // still a bug with encryption + objectstream
  {$endif USE_PDFSECURITY}
  fObjectStream := TPdfObjectStream.Create(Doc);
  {$ifdef USE_PDFSECURITY}
  fObjectStream.fDoNotEncrypt := true;
  enc := Doc.fEncryption;
  try
    Doc.fEncryption := nil; // force /ObjStm content not encrypted
  {$endif USE_PDFSECURITY}
    for i := 1 to fXRef.ItemCount - 1 do
    begin
      e := fXRef.Items[i];
      if (e.ByteOffset <= 0) and e.Value.InheritsFrom(TPdfDictionary) then
      begin
        e.fByteOffset := maxInt; // mark already handled
        e.fObjectStreamIndex := fObjectStream.AddObject(e.Value);
      end;
    end;
  {$ifdef USE_PDFSECURITY}
  finally
    Doc.fEncryption := enc;
  end;
  {$endif USE_PDFSECURITY}
end;


{ TPdfXrefEntry }

constructor TPdfXrefEntry.Create(AValue: TPdfObject);
begin
  fByteOffset := -1;
  fObjectStreamIndex := -1;
  if AValue <> nil then
  begin
    fEntryType := PDF_IN_USE_ENTRY;
    fGenerationNumber := AValue.GenerationNumber;
    fValue := AValue;
  end
  else
    fEntryType := PDF_FREE_ENTRY;
end;

destructor TPdfXrefEntry.Destroy;
begin
  if fEntryType = PDF_IN_USE_ENTRY then
    fValue.Free;
  inherited;
end;

procedure TPdfXrefEntry.SaveToPdfWrite(var W: TPdfWrite);
begin
  W.Add(fByteOffset, 10).Add(fGenerationNumber, 5).Add(fEntryType).Add(' '#10);
end;


{ TPdfXref }

constructor TPdfXref.Create;
var
  root: TPdfXrefEntry;
begin
  fXrefEntries := TSynList.Create;
  // create first a void PDF_FREE_ENTRY as root
  root := TPdfXrefEntry.Create(nil);
  root.GenerationNumber := PDF_MAX_GENERATION_NUM;
  fXrefEntries.Add(root);
end;

destructor TPdfXref.Destroy;
var
  i: integer;
begin
  for i := 0 to fXrefEntries.Count - 1 do
    GetItem(i).Free;
  fXrefEntries.Free;
  inherited;
end;

procedure TPdfXref.AddObject(AObject: TPdfObject);
var
  objnum: integer;
  root: TPdfXrefEntry;
begin
  if (AObject = nil) or
     (AObject.ObjectType <> otDirectObject) then
    raise EPdfInvalidOperation.Create('AddObject');
  root := TPdfXrefEntry.Create(AObject);
  objnum := fXrefEntries.Add(root);
  AObject.SetObjectNumber(objnum);
end;

function TPdfXref.GetItem(ObjectID: integer): TPdfXrefEntry;
begin
  result := TPdfXrefEntry(fXrefEntries[ObjectID]);
end;

function TPdfXref.GetItemCount: integer;
begin
  result := fXrefEntries.Count;
end;

function TPdfXref.GetObject(ObjectID: integer): TPdfObject;
begin
  if cardinal(ObjectID) < cardinal(fXrefEntries.Count) then
    result := TPdfXrefEntry(fXrefEntries.List[ObjectID]).Value
  else
    result := nil;
end;

procedure TPdfXref.WriteTo(var W: TPdfWrite);
var
  i: integer;
begin
  W.Add('xref' + CRLF + '0 ').Add(fXrefEntries.Count).Add(#10);
  for i := 0 to fXrefEntries.Count - 1 do
    Items[i].SaveToPdfWrite(W);
end;



{ TPdfFont }

function TPdfFont.GetAnsiCharWidth(const AText: PdfString; APos: integer): integer;
begin
  result := 0;
end;

constructor TPdfFont.Create(AXref: TPdfXref; const AName: PdfString;
  ARegister: boolean);
begin
  inherited Create;
  FName := AName;
  Data := TPdfDictionary.Create(AXref);
  if ARegister then
    AXref.AddObject(fData);
end;

procedure TPdfFont.AddUsedWinAnsiChar(aChar: AnsiChar);
begin
  if self <> nil then
    include(fWinAnsiUsed, aChar);
end;


{ TPdfFontWinAnsi }

destructor TPdfFontWinAnsi.Destroy;
begin
  FreeMem(fWinAnsiWidth);
  inherited;
end;

function TPdfFontWinAnsi.GetAnsiCharWidth(const AText: PdfString; APos: integer): integer;
begin
  if fWinAnsiWidth = nil then
    result := fDefaultWidth
  else if AText[APos] >= #32 then
    result := fWinAnsiWidth[AText[APos]]
  else
    result := fWinAnsiWidth[' ']; // a control character is drawn as a space
end;


{ TPdfFontType1 }

const
  DEFAULT_PDF_WIDTH = 600;
  TTFCFP_UNICODE_PLATFORMID = 0;
  TTFCFP_MAC_PLATFORMID = 1;
  TTFCFP_MS_PLATFORMID = 3;
  TTFCFP_SYMBOL_CHAR_SET = 0;
  TTFCFP_UNICODE_CHAR_SET = 1;
  TTFCFP_UNICODE_FULL_MS = 10; // (3,10): full repertoire, format 12
  // encoding IDs of the Unicode platform (0) cmap subtables
  TTFCFP_UNICODE_BMP = 3;  // BMP only, i.e. the format 4 map we can parse
  TTFCFP_UNICODE_FULL = 4; // full repertoire, usually format 12

function PdfCanSubsetRetainingGids: boolean;
begin
  result := FontSubsetter <> nil;
end;

constructor TPdfFontType1.Create(AXref: TPdfXref; const AName: PdfString;
  WidthArray: PSmallIntArray);
var
  c: AnsiChar;
begin
  inherited Create(AXref, AName);
  // adding standard element to the font definition - no FirstChar, LastChar,
  // Widths or FontDescriptor: for the standard 14 fonts all four or none
  // (ISO 32000-1 table 111), and the widths below are the reader's own
  Data.AddItem('Type', 'Font');
  Data.AddItem('Subtype', 'Type1');
  Data.AddItem('Encoding', 'WinAnsiEncoding');
  Data.AddItem('BaseFont', FName);
  FFirstChar := 32;
  FLastChar := 255;
  GetMem(fWinAnsiWidth, SizeOf(fWinAnsiWidth^));
  if WidthArray = nil then
  begin
     // [] -> Courier fixed-width font
    fDefaultWidth := DEFAULT_PDF_WIDTH;
    fAscent := 833;
    fDescent := -300;
    for c := low(TPdfWinAnsiWidth) to high(TPdfWinAnsiWidth) do
      fWinAnsiWidth^[c] := fDefaultWidth;
  end
  else
  begin
    // WidthArray[0]=Ascent, WidthArray[1]=Descent, WidthArray[2..]=Width(#32..)
    fAscent := WidthArray^[0];
    fDescent := WidthArray^[1];
    for c := low(TPdfWinAnsiWidth) to high(TPdfWinAnsiWidth) do
      fWinAnsiWidth^[c] := WidthArray^[ord(c) - 30];
  end;
end;


{ TPdfTtf }

function TPdfTtf.LoadCmap(const aFace: IFontFace): boolean;
var
  P: pointer;
  SubTable: ^TCmapSubTableArray absolute P;
  Header: ^TCmapHeader;
  i: PtrInt;
  off, uni, len: cardinal;
  last: integer;
begin
  result := false;
  // retrieve the 'cmap' (character code mapping) table
  // see http://developer.apple.com/fonts/TTRefMan/RM06/Chap6cmap.html
  // and http://www.microsoft.com/typography/OTSPEC/cmap.htm
  P := GetTtfData(aFace, 'cmap', fcmap, @fcmapSize);
  if (P = nil) or
     (fcmapSize < cardinal(SizeOf(TCmapHeader))) then
    exit;
  len := fcmapSize;
  Header := P;
  if cardinal(SizeOf(TCmapHeader)) +
     cardinal(Header^.numberSubtables) * cardinal(SizeOf(SubTable^[0])) > len then
    exit; // a directory past the table, as LoadCmap12 rejects it
  inc(PByte(P), SizeOf(TCmapHeader));
  off := 0;
  uni := 0;
  for i := 0 to Header^.numberSubtables - 1 do
    if SubTable^[i].platformID = TTFCFP_MS_PLATFORMID then
    begin
      if SubTable^[i].platformSpecificID = TTFCFP_SYMBOL_CHAR_SET then
      begin
        Symbol := true;
        off := SubTable^[i].offset;
      end
      else if SubTable^[i].platformSpecificID = TTFCFP_UNICODE_CHAR_SET then
      begin
        Symbol := false;
        off := SubTable^[i].offset;
        break; // preferred specific ID
      end;
    end
    else if SubTable^[i].platformID = TTFCFP_UNICODE_PLATFORMID then
      // Apple fonts may expose no Microsoft subtable at all - e.g. the first
      // faces of macOS GeezaPro.ttc only have (0,3) - so keep the Unicode
      // platform map as a fallback, its format 4 layout being identical
      if SubTable^[i].platformSpecificID = TTFCFP_UNICODE_BMP then
        uni := SubTable^[i].offset // preferred: the BMP map is the format 4 one
      else if (SubTable^[i].platformSpecificID = TTFCFP_UNICODE_FULL) and
              (uni = 0) then
        uni := SubTable^[i].offset;
  for i := 0 to Header^.numberSubtables - 1 do
    if (SubTable^[i].platformID = TTFCFP_MS_PLATFORMID) and
       (SubTable^[i].platformSpecificID = TTFCFP_SYMBOL_CHAR_SET) then
      SymbolCmap := true; // also after a (3,1), which ends the loop above
  if off = 0 then
  begin
    off := uni; // no Microsoft subtable: fall back to the Unicode platform
    Symbol := false;
    NoSimpleCmap := true;
  end;
  if off = 0 then
  begin
    result := LoadCmap12(aFace); // no format 4 subtable: macOS Hiragino Sans
    exit;
  end;
  i := LongRec(off).Lo; // offset swap to bswap conversion :)
  LongRec(off).Lo := LongRec(off).Hi;
  LongRec(off).Hi := i;
  if (off > len) or
     (len - off < cardinal(SizeOf(TCmapFmt4))) then
  begin
    result := LoadCmap12(aFace); // a broken offset: maybe a format 12 one
    exit;
  end;
  if off and 1 <> 0 then
  begin
    // odd offset: GetTtfData() applied SwapBuffer() on even-aligned 16-bit
    // words, so every read from here would straddle two swapped words and
    // return garbage (e.g. macOS 'Hiragino Sans GB' has its (3,1) subtable at
    // offset $A5B).  Undo that swap, then redo it from the odd boundary.
    // Note: this test used to run before the swap above, so it checked bit 16
    // of the offset instead of bit 0, and never caught an odd offset at all
    bswap16array(pointer(fcmap), length(fcmap) - 1); // back to big-endian bytes
    bswap16array(pointer(PtrUInt(fcmap) + off),
      (cardinal(length(fcmap) * 2) - off) shr 1);  // swap at the odd boundary
  end;
  fmt4 := pointer(PtrUInt(fcmap) + off);
  // the four arrays and reservedPad within the table, the glyphs checked by
  // GlyphIndex
  if (fmt4^.format <> 4) or
     (len - off - cardinal(SizeOf(TCmapFmt4)) <
      cardinal(fmt4^.segCountX2) * 4 + 2) then
  begin
    fmt4 := nil;
    result := LoadCmap12(aFace); // not format 4: maybe format 12
    exit;
  end;
  endCode := pointer(PtrUInt(@fmt4^.format) + SizeOf(TCmapFmt4));
  startCode := pointer(PtrUInt(endCode) + fmt4^.segCountX2 + 2); // +2 = reservedPad
  idDelta := pointer(PtrUInt(startCode) + fmt4^.segCountX2);
  idRangeOffset := pointer(PtrUInt(idDelta) + fmt4^.segCountX2);
  glyphIndexArray := pointer(PtrUInt(idRangeOffset) + fmt4^.segCountX2);
  // segments in increasing order, as the binary search of fUsedWideChar
  // needs them: out of order or overlapping is no cmap rather than a guess,
  // as for format 12 (a segment ending before its start holds no code)
  last := -1;
  for i := 0 to fmt4^.segCountX2 shr 1 - 1 do
    if (endCode[i] <= last) or
       ((startCode[i] <= endCode[i]) and
        (startCode[i] <= last)) then
    begin
      fmt4 := nil;
      result := LoadCmap12(aFace);
      exit;
    end
    else
      last := endCode[i];
  result := true;
end;

function TPdfTtf.LoadCmap12(const aFace: IFontFace): boolean;
const
  TAG_CMAP = ord('c') + ord('m') shl 8 + ord('a') shl 16 + ord('p') shl 24;
var
  raw: RawByteString;
  P: PByteArray;
  i, k, n, ms, uni, other: PtrInt;
  L, off, len, count: Int64; // 32-bit fields: compared before any narrowing
  plat, enc, size: cardinal;
  first, last, glyph, prev: Int64;

  function U16(o: PtrInt): cardinal;
  begin
    result := P[o] shl 8 + P[o + 1];
  end;

  function U32(o: PtrInt): cardinal;
  begin
    result := U16(o) shl 16 + U16(o + 2);
  end;

begin
  // the raw bytes: GetTtfData() swaps them as 16-bit words, and a format 12
  // table is all 32-bit fields
  result := false;
  Groups := nil;
  size := FONT_DATA_ERROR;
  if aFace <> nil then
    size := aFace.GetFontData(TAG_CMAP, 0, nil, 0);
  if (size = FONT_DATA_ERROR) or
     (size < 4) or
     (size > cardinal(MaxInt)) then
    exit;
  L := size;
  SetLength(raw, PtrInt(size));
  if aFace.GetFontData(TAG_CMAP, 0, pointer(raw), size) = FONT_DATA_ERROR then
    exit;
  P := pointer(raw);
  n := U16(2);
  if 4 + n * 8 > L then
    exit;
  ms := 0;
  uni := 0;
  other := 0;
  NoSimpleCmap := true;
  for i := 0 to n - 1 do
  begin
    plat := U16(4 + i * 8);
    enc := U16(6 + i * 8);
    off := U32(8 + i * 8);
    if (plat = TTFCFP_MS_PLATFORMID) and
       (enc <= TTFCFP_UNICODE_CHAR_SET) and
       (off + 4 <= L) then
      NoSimpleCmap := false; // a (3,0) or (3,1) of another format, in the table
    if (off + 16 > L) or
       (U16(PtrInt(off)) <> 12) then
      continue;
    if (plat = TTFCFP_MS_PLATFORMID) and
       (enc = TTFCFP_UNICODE_FULL_MS) then
      ms := PtrInt(off)
    else if plat = TTFCFP_UNICODE_PLATFORMID then
    begin
      // the first other (0,x): macOS Geneva has it under (0,3), Big Caslon (0,1)
      if enc = TTFCFP_UNICODE_FULL then
        uni := PtrInt(off)
      else if other = 0 then
        other := PtrInt(off);
    end;
  end;
  if ms = 0 then
    ms := uni;
  if ms = 0 then
    ms := other;
  if ms = 0 then
    exit;
  len := U32(ms + 4); // the subtable's own length bounds its groups
  if (len < 16) or
     (len > L - ms) then
    exit;
  count := U32(ms + 12);
  if count > (len - 16) div 12 then
    exit;
  n := PtrInt(count);
  SetLength(Groups, n);
  k := 0;
  prev := -1;
  for i := 0 to n - 1 do
  begin
    first := U32(ms + 16 + i * 12);
    last := U32(ms + 20 + i * 12);
    glyph := U32(ms + 24 + i * 12);
    // every group checked, beyond the BMP too: not in order, overlapping or
    // past glyph 65535 is no cmap rather than a guess
    if (last < first) or
       (first <= prev) or
       (glyph + last - first > $ffff) then
    begin
      Groups := nil;
      exit;
    end;
    prev := last;
    if first > $ffff then
      continue; // beyond the BMP: unsupported (ROADMAP R-32)
    if last > $ffff then
      last := $ffff;
    Groups[k].FirstCode := first;
    Groups[k].LastCode := last;
    Groups[k].FirstGlyph := glyph;
    inc(k);
  end;
  SetLength(Groups, k);
  result := k > 0; // Symbol as LoadCmap left it: true from a (3,0) only
end;

function TPdfTtf.GlyphIndex(Index: PtrInt): integer;
var
  p: PtrUInt;
begin
  // within the table read: a broken cmap is no glyph, not a GPF - a word
  // before the glyph array is read, as GDI maps such a code (the formula
  // never points before idRangeOffset[i]: the lower bound is a guard)
  p := PtrUInt(PtrInt(glyphIndexArray) + Index * 2);
  if (p < PtrUInt(fcmap)) or
     (p + 2 > PtrUInt(fcmap) + fcmapSize) then
    result := 0
  else
    result := PWord(p)^;
end;

// maxp.numGlyphs of aFace, 0 if it has no maxp
function FaceNumGlyphs(const aFace: IFontFace): integer;
const
  TAG_MAXP = ord('m') + ord('a') shl 8 + ord('x') shl 16 + ord('p') shl 24;
var
  size: cardinal;
  maxp: RawByteString;
begin
  result := 0;
  if aFace = nil then
    exit;
  size := aFace.GetFontData(TAG_MAXP, 0, nil, 0);
  if (size = FONT_DATA_ERROR) or
     (size < 6) or
     (size > 1024) then // 6 bytes for version 0.5, 32 for 1.0
    exit;
  SetLength(maxp, size);
  if aFace.GetFontData(TAG_MAXP, 0, pointer(maxp), size) <> FONT_DATA_ERROR then
    result := ord(maxp[5]) shl 8 + ord(maxp[6]);
end;

constructor TPdfTtf.CreateCmap(const aFace: IFontFace);
begin
  inherited Create;
  if not LoadCmap(aFace) then
    fmt4 := nil;
  NumGlyphs := FaceNumGlyphs(aFace);
end;

function TPdfTtf.HasCmap: boolean;
begin
  result := (fmt4 <> nil) or
            (Groups <> nil);
end;

// a viewer reaches the glyphs of a simple TrueType font through its (3,1) or
// (1,0) cmap only (ISO 32000-1 9.6.6.4), and hb-subset drops a (1,0): a face
// without a (3,1) or (3,0) cmap - macOS Geeza Pro has (0,3) only, Hiragino
// Sans (3,10) - is drawn by glyph
// what the cmap of a face means for its simple TrueType font, read once:
// - NoSimple: no (3,1) or (3,0) cmap, so a viewer cannot reach the glyphs
// - Symbolic (/Flags): the (3,0) cmap read, or one beside a (3,1) under
// SYMBOL_CHARSET as before; the charset alone where no cmap can be read
// - SymbolRead: the (3,0) cmap read, which the codes go to without
// /Encoding (ISO 32000-1 9.6.6.4) - the backends measure through it then
procedure FaceCmapKind(const aFace: IFontFace; CharSet: integer;
  out NoSimple, Symbolic, SymbolRead: boolean);
var
  ttf: TPdfTtf;
begin
  ttf := TPdfTtf.CreateCmap(aFace);
  try
    NoSimple := ttf.HasCmap and
                ttf.NoSimpleCmap;
    SymbolRead := ttf.Symbol and
                  (ttf.fmt4 <> nil); // not a format 12 read after it
    if not ttf.HasCmap then
      Symbolic := CharSet = SYMBOL_CHARSET
    else
      Symbolic := ttf.Symbol or
                  (ttf.SymbolCmap and
                   (CharSet = SYMBOL_CHARSET));
  finally
    ttf.Free;
  end;
end;

function TPdfTtf.GlyphOf(aCode: cardinal): integer;
begin
  result := CmapGlyph(aCode);
  if (NumGlyphs > 0) and
     (result >= NumGlyphs) then
    result := 0; // no outline: missing, as TPdfTtf.Create reads it
end;

procedure TPdfTtf.BoundByCff(const Info: TPdfCffInfo);
begin
  if (Info.Kind = pcCidKeyed) and
     ((NumGlyphs = 0) or
      (length(Info.Cid) < NumGlyphs)) then
    NumGlyphs := length(Info.Cid);
end;

function TPdfTtf.CmapGlyph(aCode: cardinal): integer;
var
  i, n, ndx, lo, hi: PtrInt;
begin
  result := 0;
  if aCode > $ffff then
    exit;
  if fmt4 = nil then
  begin
    lo := 0; // the groups of format 12, ordered: a binary search
    hi := high(Groups);
    while lo <= hi do
    begin
      i := (lo + hi) shr 1;
      if aCode < Groups[i].FirstCode then
        hi := i - 1
      else if aCode > Groups[i].LastCode then
        lo := i + 1
      else
      begin
        result := Groups[i].FirstGlyph + integer(aCode) - Groups[i].FirstCode;
        exit;
      end;
    end;
    exit;
  end;
  n := fmt4^.segCountX2 shr 1;
  for i := 0 to n - 1 do
    if endCode[i] >= aCode then
    begin
      if startCode[i] > aCode then
        exit; // in no segment
      if idRangeOffset[i] = 0 then
        result := (integer(aCode) + idDelta[i]) and $ffff
      else
      begin
        ndx := idRangeOffset[i] shr 1 + i - n + PtrInt(aCode) - startCode[i];
        result := GlyphIndex(ndx);
        if result <> 0 then
          result := (result + idDelta[i]) and $ffff;
      end;
      exit;
    end;
end;

// an hmtx advance in 1/1000 em, rounded as the font backends and the trunk's
// mormot.ui.pdf round it: /Widths and /W then agree
function HmtxToPdfWidth(Advance: word; UnitsPerEm: word): integer;
begin
  result := (integer(Advance) * 1000 + UnitsPerEm shr 1) div UnitsPerEm;
end;

constructor TPdfTtf.Create(aUnicodeTtf: TPdfFontTrueType);
var
  P: pointer;
  i, n, code, ndx: PtrInt;
  glyph: integer;
  delta, offs: PtrInt;
  W, numOfLongHorMetrics: word;
begin
  Symbol := aUnicodeTtf.fIsSymbolFont;
  i := ord(LoadCmap(aUnicodeTtf.fFace));
  aUnicodeTtf.fIsSymbolFont := Symbol; // as the selection left it
  if i = 0 then
    exit;
  // 'head', 'hmtx' (horizontal metrics) and 'hhea' (Horizontal Header) tables
  // see http://developer.apple.com/fonts/TTRefMan/RM06/Chap6hmtx.html
  head := GetTtfData(aUnicodeTtf.fFace, 'head', fhead);
  if head = nil then
    exit;
  P := GetTtfData(aUnicodeTtf.fFace, 'hmtx', fhmtx);
  if P = nil then
    exit;
  hhea := GetTtfData(aUnicodeTtf.fFace, 'hhea', fhhea);
  if hhea = nil then
    exit;
  // a cmap entry past the glyphs of the face - or past the charstrings of a
  // CID-keyed CFF, which GlyphCode writes as CID 0 - has no outline: glyph 0,
  // so the fallback font or the PDF/A refusal takes it, never .notdef drawn
  NumGlyphs := FaceNumGlyphs(aUnicodeTtf.fFace);
  if NumGlyphs = 0 then
    exit;
  if aUnicodeTtf.GetCff = pcCidKeyed then
    BoundByCff(aUnicodeTtf.WinAnsiFont.fCff);
  // fill aUnicodeTtf.fUsedWide[] and aUnicodeTtf.fUsedWideChar data
  if fmt4 = nil then
  begin
    // the BMP groups of format 12: one glyph after the other
    for i := 0 to high(Groups) do
      inc(aUnicodeTtf.fUsedWideChar.Count,
        Groups[i].LastCode - Groups[i].FirstCode + 1);
    SetLength(aUnicodeTtf.fUsedWideChar.Values, aUnicodeTtf.fUsedWideChar.Count);
    SetLength(aUnicodeTtf.fUsedWide, aUnicodeTtf.fUsedWideChar.Count);
    ndx := 0;
    for i := 0 to high(Groups) do
      for code := Groups[i].FirstCode to Groups[i].LastCode do
      begin
        aUnicodeTtf.fUsedWideChar.Values[ndx] := code;
        glyph := Groups[i].FirstGlyph + code - Groups[i].FirstCode;
        if glyph >= NumGlyphs then
          glyph := 0;
        aUnicodeTtf.fUsedWide[ndx].Glyph := glyph;
        inc(ndx);
      end;
  end
  else
  begin
    n := fmt4^.segCountX2 shr 1;
    for i := 0 to n - 1 do
      if startCode[i] <= endCode[i] then // a broken segment holds no code
        inc(aUnicodeTtf.fUsedWideChar.Count, endCode[i] - startCode[i] + 1);
    SetLength(aUnicodeTtf.fUsedWideChar.Values, aUnicodeTtf.fUsedWideChar.Count);
    SetLength(aUnicodeTtf.fUsedWide, aUnicodeTtf.fUsedWideChar.Count);
    ndx := 0;
    for i := 0 to n - 1 do
    begin
      delta := idDelta[i];
      offs := idRangeOffset[i] shr 1 + i - n - startCode[i];
      for code := startCode[i] to endCode[i] do
      begin
        aUnicodeTtf.fUsedWideChar.Values[ndx] := code;
        // idRangeOffset, not offs: that sum is 0 for a segment whose codes
        // index glyphIndexArray directly
        if idRangeOffset[i] = 0 then
          glyph := (code + delta) and $ffff
        else
        begin
          glyph := GlyphIndex(offs + code);
          if glyph <> 0 then
            glyph := (glyph + delta) and $ffff;
        end;
        if glyph >= NumGlyphs then
          glyph := 0;
        aUnicodeTtf.fUsedWide[ndx].Glyph := glyph;
        inc(ndx);
      end;
    end;
  end;
  // UnitsPerEm is typically a power of 2 but may be any value 16..16384
  // (e.g. Noto Naskh Arabic uses UPM=1000): a division, never a shift
  if head^.UnitsPerEm > 0 then
  begin
    W := HmtxToPdfWidth(fhmtx[0], head^.UnitsPerEm);
    // every glyph its own advance, in a fixed-pitch face too: its glyphs
    // need not all be as wide as glyph 0 or the space
    numOfLongHorMetrics := fhhea[17];
    for i := 0 to aUnicodeTtf.fUsedWideChar.Count - 1 do
    begin
      glyph := aUnicodeTtf.fUsedWide[i].Glyph;
      if glyph = 0 then
        continue;
      // past the last (advance, bearing) pair: the advance of that pair,
      // as GlyphHmtxWidth - not the bearing after it, nor that of .notdef
      if glyph >= numOfLongHorMetrics then
        glyph := integer(numOfLongHorMetrics) - 1;
      // GetTtfData() adds one zero word past the table: not an advance
      if (glyph >= 0) and
         (glyph * 2 < length(fhmtx) - 1) then
        aUnicodeTtf.fUsedWide[i].Width :=
          HmtxToPdfWidth(fhmtx[glyph * 2], head^.UnitsPerEm)
      else
        aUnicodeTtf.fUsedWide[i].Width := W;
    end;
  end;
end;


{ TPdfFontTrueType }

const
  { collection of flags defining various characteristics of the font
    see PDF Reference 1.3 #5.7.1 }
  PDF_FONT_FIXED_WIDTH = 1 shl 0;
  PDF_FONT_SERIF       = 1 shl 1;
  PDF_FONT_SYMBOLIC    = 1 shl 2;
  PDF_FONT_SCRIPT      = 1 shl 3;
  PDF_FONT_STD_CHARSET = 1 shl 5;
  PDF_FONT_ITALIC      = 1 shl 6;
  PDF_FONT_ALL_CAP     = 1 shl 16;
  PDF_FONT_SMALL_CAP   = 1 shl 17;
  PDF_FONT_FORCE_BOLD  = 1 shl 18;

type
  /// a Ttf name record used for the 'name' Format 4 table
  TNameRecord = packed record
    platformID: word;
    encodingID: word;
    languageID: word;
    nameID: word;
    length: word;
    offset: word;
  end;
  /// header for the 'name' Format 4 table

  TNameFmt4 = packed record
    /// Format selector (=0/1)
    format: word;
    /// Number of name records
    Count: word;
    /// Offset to start of string storage (from start of table)
    stringOffset: word;
    /// The name records where count is the number of records
    FirstNameRecord: TNameRecord;
  end;

function TPdfFontTrueType.FindOrAddUsedWideChar(aWideChar: WideChar): integer;
begin
  result := FindOrAddUsedCodePoint(ord(aWideChar));
end;

function TPdfFontTrueType.FindOrAddUsedCodePoint(aCode: cardinal): integer;
var
  n, i, range, ansi: integer;
begin
  if fUnicode then // we need fUsedWide[] to be the used glyphs
  begin
    result := WinAnsiFont.FindOrAddUsedCodePoint(aCode);
    exit;
  end;
  result := fUsedWideChar.Add(aCode);
  if result < 0 then
  begin
    result := -(result + 1); // this code point was already existing -> return index
    exit;
  end;
  // this code point was just added -> reserve space in fUsedWide[]
  if length(fUsedWide) = fUsedWideChar.Count - 1 then
    SetLength(fUsedWide, fUsedWideChar.Count + 100);
  n := fUsedWideChar.Count - 1;
  if result < n then
    MoveFast(fUsedWide[result], fUsedWide[result + 1], (n - result) * 4);
  // create associated Unicode Font if necessary
  if UnicodeFont = nil then
    CreateAssociatedUnicodeFont;
  // update fUsedWide[result] for current glyph
  i := UnicodeFont.fUsedWideChar.IndexOf(aCode);
  if (i < 0) and
     UnicodeFont.fIsSymbolFont then
  begin
    // the WinAnsi byte, as the simple path writes it, in each range ISO
    // 32000-1 9.6.6.4 names for a (3,0) cmap; a character with no such byte
    // keeps glyph 0, so the fallback font draws it
    ansi := WideCharToWinAnsi(aCode);
    range := $f000;
    while (i < 0) and
          (ansi >= 0) and
          (range <= $f200) do
    begin
      i := UnicodeFont.fUsedWideChar.IndexOf(range + ansi);
      inc(range, $100);
    end;
  end;
  if (i < 0) or (i >= length(UnicodeFont.fUsedWide)) or
     // a byte order mark is no text: PDF/A-2/3 6.2.11.7.2 forbids it as a
     // /ToUnicode value, so it is missing - and, ignorable, not drawn
     (aCode = $feff) then
    i := 0 // glyph absent from CMAP or invariant broken -> use .notdef
  else
    i := UnicodeFont.fUsedWide[i].Used;
  fUsedWide[result].Used := i; // update Width and Glyph
end;

procedure TPdfFontTrueType.MarkGlyphDrawn(aGlyph: word);
var
  i: PtrInt;
begin
  if aGlyph <> 0 then
    for i := 0 to fUsedWideChar.Count - 1 do
      if fUsedWide[i].Glyph = aGlyph then
        fDrawnCode.Add(fUsedWideChar.Values[i]);
end;

function TPdfFontTrueType.GetAndMarkGlyphAsUsed(aGlyph: word): word;
var
  i: PtrInt;
  idx, w: integer;
  wa, uni: TPdfFontTrueType;
begin
  result := aGlyph; // fallback to raw glyph index if nothing explicit
  // 1. check if not already registered as used
  wa := WinAnsiFont; // wa.fUsedWide[] = glyphs used by ShowText
  for i := 0 to wa.fUsedWideChar.Count - 1 do
    if wa.fUsedWide[i].Glyph = aGlyph then
    begin
      wa.MarkGlyphDrawn(aGlyph); // perhaps only measured so far
      exit; // fast return already existing glyph index
    end;
  if wa.fShapedGlyph.IndexOf(aGlyph) >= 0 then
    exit;
  // 2. register this glyph, and return Ttf glyph - the index is one of the
  // WinAnsi instance's small fUsedWide[], not of the Unicode one's CMAP array
  uni := UnicodeFont; // uni.fUsedWide[] = available glyphs from TPdfTtf
  for i := 0 to uni.fUsedWideChar.Count - 1 do
    if (uni.fUsedWide[i].Glyph = aGlyph) and
       // the BOM is missing for unshaped text only: a glyph a shaper
       // returns for it is drawn as before (step 3)
       (uni.fUsedWideChar.Values[i] <> $feff) then
    begin
      // split to avoid evaluation-order AV: FindOrAddUsedCodePoint may call
      // SetLength(fUsedWide,...) which moves the array; pre-loading the base
      // pointer before the call would leave a stale reference
      idx := uni.WinAnsiFont.FindOrAddUsedCodePoint(uni.fUsedWideChar.Values[i]);
      result := uni.WinAnsiFont.fUsedWide[idx].Glyph;
      uni.WinAnsiFont.MarkGlyphDrawn(result);
      exit; // result may be 0 if this glyph doesn't exist in the CMAP content
    end;
  // 3. GSUB-substituted glyph (Arabic contextual form, ligature, etc.):
  // not in CMAP after step 2 -> look up advance width by glyph index and
  // register it so /W has correct widths instead of /DW
  if not fFace.GetGlyphAdvance(aGlyph, w) then
    w := fDefaultWidth;
  AddShapedGlyph(aGlyph, w);
end;

function TPdfFontTrueType.UsedWideGlyphWidth(aGlyph: word): integer;
// the width /W will state for aGlyph: the entries are kept on the WinAnsi
// instance, which is what the /W array is built from when saving
var
  i: PtrInt;
begin
  // glyph 0 of width 0 (a missing character) is not in /W (PdfUsedCodes):
  // the viewer takes /DW, as the measure does - not a width of 0
  result := -1;
  for i := 0 to fUsedWideChar.Count - 1 do
    if (fUsedWide[i].Glyph = aGlyph) and
       (fUsedWide[i].Used <> 0) then
    begin
      result := fUsedWide[i].Width;
      exit;
    end;
  i := fShapedGlyph.IndexOf(aGlyph);
  if (i >= 0) and
     ((aGlyph <> 0) or
      (fShapedWidth[i] <> 0)) then
    result := fShapedWidth[i];
end;

function TPdfFontTrueType.GetCff: TPdfCffKind;
var
  wa: TPdfFontTrueType;
begin
  wa := WinAnsiFont;
  if not wa.fCffRead then
  begin
    PdfFaceCffInfo(wa.fFace, wa.fCff);
    wa.fCffRead := true;
  end;
  result := wa.fCff.Kind;
end;

function TPdfFontTrueType.GlyphCode(aGlyph: word): word;
begin
  result := aGlyph;
  if GetCff = pcCidKeyed then
    if aGlyph < length(WinAnsiFont.fCff.Cid) then
      result := WinAnsiFont.fCff.Cid[aGlyph]
    else
      result := 0; // no such glyph in the face: .notdef
end;

destructor TPdfFontTrueType.Destroy;
begin
  if fInternal then
    FreeAndNil(fData); // never given to the xref
  inherited Destroy;
end;

function TPdfFontTrueType.Type0Only: boolean;
begin
  result := WinAnsiFont.fInternal;
end;

function TPdfFontTrueType.GetAnsiCharWidth(const AText: PdfString;
  APos: integer): integer;
begin
  if Type0Only then
  begin
    // drawn as glyphs: the widths of /W - a character the face lacks is
    // measured where it is drawn, as UnicodeTextWidth does: by the fallback
    // font, or as glyph 0 of this one, which advances its /DW
    result := WinAnsiFont.GetWideCharWidth(
      WideChar(WinAnsiConvert.AnsiToWide[ord(AText[APos])]));
    if (result = 0) and
       WinAnsiFont.WideCharMissing(
         WideChar(WinAnsiConvert.AnsiToWide[ord(AText[APos])])) then
      if FallbackOn then
        result := FallbackCharWidth(
          WideChar(WinAnsiConvert.AnsiToWide[ord(AText[APos])]))
      else
        result := WinAnsiFont.fDefaultWidth;
  end
  else if not fUnicode and
          FallbackOn and
          WinAnsiMissing(ord(AText[APos])) then
    // drawn by the fallback font (ShowText): measured there
    result := FallbackCharWidth(
      WideChar(WinAnsiConvert.AnsiToWide[ord(AText[APos])]))
  else if fUnicode then
    result := fWinAnsiFont.GetAnsiCharWidth(AText, APos)
  else
    result := inherited GetAnsiCharWidth(AText, APos);
end;

function TPdfFontTrueType.GlyphHmtxWidth(aGlyph: word): integer;
// the advance width of aGlyph as the embedded font program states it
var
  head: ^TCmapHEAD;
  numOfLongHorMetrics: word;
begin
  result := -1;
  if not fHmtxChecked then
  begin
    fHmtxChecked := true; // read the three tables once per font instance
    if (GetTtfData(fFace, 'head', fHmtxHead) = nil) or
       (GetTtfData(fFace, 'hmtx', fHmtx) = nil) or
       (GetTtfData(fFace, 'hhea', fHmtxHhea) = nil) then
    begin
      fHmtxHead := nil; // mark as unusable, so the caller falls back
      fHmtx := nil;
      fHmtxHhea := nil;
    end;
  end;
  if (fHmtx = nil) or (fHmtxHead = nil) or (fHmtxHhea = nil) then
    exit;
  head := pointer(fHmtxHead);
  if head^.UnitsPerEm = 0 then
    exit;
  // hmtx holds numOfLongHorMetrics (advance, bearing) pairs, then bearings
  // only - a glyph past the last pair keeps the advance of that pair, which
  // is how monospaced tails are encoded
  numOfLongHorMetrics := fHmtxHhea[17];
  if numOfLongHorMetrics = 0 then
    exit;
  if aGlyph >= numOfLongHorMetrics then
    aGlyph := numOfLongHorMetrics - 1;
  if aGlyph * 2 >= length(fHmtx) - 1 then
    exit; // the last word is the zero GetTtfData() adds past the table
  result := HmtxToPdfWidth(fHmtx[aGlyph * 2], head^.UnitsPerEm);
end;

procedure TPdfFontTrueType.GetAndMarkGlyphAsUsedWithWidth(aGlyph: word; aWidth: integer);
// GetAndMarkGlyphAsUsed for a shaper which gives the advances (HarfBuzz):
// registers a GSUB-substituted glyph so that the /W array gets a width
// instead of falling back to /DW.
var
  i: PtrInt;
  uni: TPdfFontTrueType;
  idx: integer;
  w: integer;
begin
  // Step 1: already registered in WinAnsi tracking arrays - drawn now
  for i := 0 to fUsedWideChar.Count - 1 do
    if fUsedWide[i].Glyph = aGlyph then
    begin
      MarkGlyphDrawn(aGlyph);
      exit;
    end;
  if fShapedGlyph.IndexOf(aGlyph) >= 0 then
    exit;
  // Step 2: reverse CMAP lookup (same logic as GetAndMarkGlyphAsUsed Step 2)
  uni := UnicodeFont;
  if uni <> nil then
    for i := 0 to uni.fUsedWideChar.Count - 1 do
      if (uni.fUsedWide[i].Glyph = aGlyph) and
         (uni.fUsedWideChar.Values[i] <> $feff) then // as GetAndMarkGlyphAsUsed
      begin
        idx := uni.WinAnsiFont.FindOrAddUsedCodePoint(uni.fUsedWideChar.Values[i]);
        uni.WinAnsiFont.MarkGlyphDrawn(uni.WinAnsiFont.fUsedWide[idx].Glyph);
        exit; // width from CMAP hmtx data
      end;
  // Step 3: GSUB-only glyph not in CMAP - register it by its index.
  // The width must come from the font's 'hmtx' table, NOT from the shaper:
  // HarfBuzz returns the *positioned* advance, which for a glyph carrying a
  // GPOS x_offset differs from the font's own advance. /W has to state what
  // the embedded font program states (ISO 14289-1 7.21.5), and the offset is
  // rendered separately as a TJ adjustment by the caller - writing the shaped
  // advance here made both wrong at once, cancelling out on screen while the
  // dictionary disagreed with the face. Geeza Pro glyph 273: 'hmtx'
  // says 407, HarfBuzz says 317 with x_offset -91.
  // Fall back to the shaper's value only if the tables cannot be read, which
  // is still far better than /DW.
  w := GlyphHmtxWidth(aGlyph);
  if w < 0 then
    w := aWidth;
  if w < 0 then
    w := 0; // a word in /W: a negative advance would wrap
  AddShapedGlyph(aGlyph, w);
end;

{$ifdef OSWINDOWS}
function LogFontToRequest(const LogFont: TLogFontW): TFontRequest;
begin
  result.FaceName := SynUnicode(PWideChar(@LogFont.lfFaceName));
  result.Height := LogFont.lfHeight;
  result.Weight := LogFont.lfWeight;
  result.Italic := LogFont.lfItalic;
  result.CharSet := LogFont.lfCharSet;
  result.PitchAndFamily := LogFont.lfPitchAndFamily;
end;

constructor TPdfFontTrueType.Create(ADoc: TPdfDocument; AFontIndex: integer;
  AStyle: TPdfFontStyles; const ALogFont: TLogFontW; AWinAnsiFont: TPdfFontTrueType);
begin
  // the face from the whole LOGFONT, as before W3: lfWidth or the precisions
  // change widths and font selection, which TFontRequest does not carry
  if AWinAnsiFont = nil then
    fFace := GdiCreateFace(ALogFont);
  Create(ADoc, AFontIndex, AStyle, LogFontToRequest(ALogFont), AWinAnsiFont);
end;
{$endif OSWINDOWS}

constructor TPdfFontTrueType.Create(ADoc: TPdfDocument; AFontIndex: integer;
  AStyle: TPdfFontStyles; const ALogFont: TFontRequest; AWinAnsiFont: TPdfFontTrueType);
var
  W: TFontCharAbcArray;
  c: AnsiChar;
  nam: PdfString;
  flags: integer;
  noSimple, symbolic, symbolRead: boolean;
begin
  noSimple := false;
  symbolic := false;
  symbolRead := false;
  if AWinAnsiFont <> nil then
  begin
    fWinAnsiFont := AWinAnsiFont;
    fUnicode := true;
    fUnicodeFont := self;
    fFace := AWinAnsiFont.fFace; // one face for both
  end
  else
  begin
    fWinAnsiFont := self;
    if fFace = nil then // not made from a TLogFontW
      fFace := FontProvider.CreateFace(ALogFont);
    if fFace = nil then // no font at all: no metrics, as before
      fFace := TPdfNoFace.Create;
  end;
  if AWinAnsiFont <> nil then // we use the Postscript Name here
    nam := AWinAnsiFont.fName
  else
  begin
    nam := ADoc.TtfFontPostcriptName(AFontIndex, AStyle, self);
    FaceCmapKind(fFace, ALogFont.CharSet, noSimple, symbolic, symbolRead);
    // a CFF face, or one without a (3,1) or (3,0) cmap, drawing through its Type0
    // font only (Type0Only): its WinAnsi font is internal - metrics,
    // descriptor, subset - and not written
    fCffRead := true;
    case PdfFaceCffInfo(fFace, fCff) of
      pcCidKeyed:
        fInternal := true;
      pcNameKeyed, pcInvalid:
        fInternal := ADoc.FontEmbedded(AFontIndex);
      pcNone:
        // its simple font could not use the program its Type0 font embeds
        fInternal := noSimple and
                     (ADoc.FontEmbedded(AFontIndex) or
                      not ADoc.FontIgnored(AFontIndex));
    end;
  end;
  inherited Create(ADoc.fXRef, nam, not fInternal);
  fDoc := ADoc;
  fTrueTypeFontsIndex := AFontIndex + 1;
  if fInternal then
    fDoc.CheckFontProgram(self); // as soon as known: the header may follow
  fStyle := AStyle;
  // adding element to the dictionary
  Data.AddItem('Type', 'Font');
  Data.AddItem('BaseFont', FName);
  // retrieve font details
  fLogFont := ALogFont; // we always need our local copy
  if Unicode then
  begin
    // 1. Unicode Font
    Data.AddItem('Subtype', 'Type0');
    Data.AddItem('Encoding', 'Identity-H');
    // Retrieve some font details from WinAnsi version
    fFixedWidth := AWinAnsiFont.fFixedWidth;
    fDefaultWidth := AWinAnsiFont.fDefaultWidth;
    fM := AWinAnsiFont.fM;
    fOTM := AWinAnsiFont.fOTM;
    // get TrueType glyphs info
    TPdfTtf.Create(self).Free; // all the magic in one line :)
  end
  else
  begin
    // 2. WinAnsi Font
    Data.AddItem('Subtype', 'TrueType');
    // a symbolic font has no /Encoding: its codes go to the (3,0) cmap
    // (ISO 19005-2 6.2.11.6, ISO 14289-1 7.21.6) - where the widths are
    // measured through it too
    if not symbolRead then
      Data.AddItem('Encoding', 'WinAnsiEncoding');
    // retrieve default WinAnsi characters widths
    fFace.GetTextMetrics(fM);
    fFace.GetOutlineMetrics(fOTM);
    GetMem(fWinAnsiWidth, SizeOf(fWinAnsiWidth^));
    if not fFace.GetCharAbcWidths(32, 255, W) or
       (length(W) < 224) then
    begin
      W := nil; // zero widths, as GDI left them on failure
      SetLength(W, 224);
    end;
    fDefaultWidth := cardinal(W[0].abcA + integer(W[0].abcB) + W[0].abcC);
    fFixedWidth := fM.tmPitchAndFamily and TMPF_FIXED_PITCH = 0;
    // the width of each glyph, in a fixed-pitch face too: not all of its
    // glyphs need be as wide as the space
    for c := #32 to #255 do
      fWinAnsiWidth[c] := integer(W[ord(c) - 32].abcA +
        integer(W[ord(c) - 32].abcB) + W[ord(c) - 32].abcC);
    // byte 173 is drawn as the 'hyphen' it is named (ISO 32000-1 D.2,
    // 9.6.6.4): its advance, where the face gives U+00AD another one
    if not symbolic then
      fWinAnsiWidth[#173] := fWinAnsiWidth['-'];
    // create font descriptor (the WinAnsi one is used also for unicode)
    FFontDescriptor := TPdfDictionary.Create(ADoc.fXRef);
    FFontDescriptor.fSaveAtTheEnd := true;
    ADoc.fXRef.AddObject(FFontDescriptor);
    FFontDescriptor.AddItem('Type', 'FontDescriptor');
    FFontDescriptor.AddItem('FontName', FName);
    FFontDescriptor.AddItem('Ascent', fOTM.otmAscent);
    FFontDescriptor.AddItem('CapHeight', 666);
    FFontDescriptor.AddItem('Descent', fOTM.otmDescent);
    // the metrics state tenths of a degree, /ItalicAngle degrees
    FFontDescriptor.AddItem('ItalicAngle',
      TPdfReal.Create(fOTM.otmItalicAngle / 10));
    FFontDescriptor.AddItem('StemV', 87);
{    if fFixedWidth then
      flags := PDF_FONT_FIXED_WIDTH else
      flags := 0;
    if (fsItalic in AStyle) and (fOTM.otmItalicAngle<>0) then
      flags := flags or PDF_FONT_ITALIC;
    if flags=0 then
      flags := PDF_FONT_STD_CHARSET;}
    if symbolic then
      flags := PDF_FONT_SYMBOLIC
    else
      flags := PDF_FONT_STD_CHARSET;
    FFontDescriptor.AddItem('Flags', flags);
    FFontDescriptor.AddItem('FontBBox', TPdfArray.Create(fDoc.fXRef, [
      fOTM.otmrcFontBox.Left, fOTM.otmrcFontBox.Bottom,
      fOTM.otmrcFontBox.Right, fOTM.otmrcFontBox.Top]));
    Data.AddItem('FontDescriptor', fFontDescriptor);
  end;
  fAscent := fOTM.otmAscent;
  fDescent := fOTM.otmDescent;
  fDoc.RegisterFont(self);
end;

function TPdfFontTrueType.GetWideCharUsed: boolean;
begin
  result := (fUsedWideChar.Count > 0) or
            (fShapedGlyph.Count > 0);
end;

procedure TPdfFontTrueType.AddShapedGlyph(aGlyph: word; aWidth: integer);
var
  i, n: PtrInt;
  wa: TPdfFontTrueType;
begin
  wa := WinAnsiFont;
  i := wa.fShapedGlyph.Add(aGlyph);
  if i < 0 then
    exit; // already registered
  n := wa.fShapedGlyph.Count;
  if length(wa.fShapedWidth) < n then
    SetLength(wa.fShapedWidth, n + 64);
  if i < n - 1 then
    MoveFast(wa.fShapedWidth[i], wa.fShapedWidth[i + 1], (n - 1 - i) * SizeOf(word));
  wa.fShapedWidth[i] := aWidth;
end;

procedure TPdfFontTrueType.GetUsedGlyphs(out aKeys: TIntegerDynArray;
  out aUsed: TUsedWide);
var
  order: TIntegerDynArray;
  i, j, k, n, s: PtrInt;
  key: integer;
begin
  // a glyph without a code point is listed under $E000 + its index mod 4096,
  // the /ToUnicode value of before: sort them by that key, then by index, and
  // merge them with the characters - the order the single list used to have
  s := fShapedGlyph.Count;
  SetLength(order, s);
  for i := 0 to s - 1 do
    order[i] := (fShapedGlyph.Values[i] and $0FFF) shl 16 + fShapedGlyph.Values[i];
  QuickSortInteger(order);
  n := fUsedWideChar.Count + s;
  SetLength(aKeys, n);
  SetLength(aUsed, n);
  i := 0;
  j := 0;
  key := 0;
  for k := 0 to n - 1 do
  begin
    if j < s then
      key := $E000 or (order[j] shr 16);
    if (i < fUsedWideChar.Count) and
       ((j >= s) or
        (fUsedWideChar.Values[i] <= key)) then
    begin
      aKeys[k] := fUsedWideChar.Values[i];
      aUsed[k] := fUsedWide[i];
      inc(i);
    end
    else
    begin
      aKeys[k] := key;
      aUsed[k].Glyph := order[j] and $ffff;
      aUsed[k].Width := fShapedWidth[fShapedGlyph.IndexOf(aUsed[k].Glyph)];
      inc(j);
    end;
  end;
end;

function TPdfFontTrueType.GetWideCharWidth(aWideChar: WideChar): integer;
var
  i: integer;
begin
  if fUnicode then
  begin // we need fUsedWide[] to be the used glyphs
    result := WinAnsiFont.GetWideCharWidth(aWideChar);
    exit;
  end;
  if (aWideChar > #0) and
     (aWideChar < ' ') then
    aWideChar := ' '; // a control character is drawn as a space
  result := WideCharToWinAnsi(ord(aWideChar));
  if Type0Only then
    result := -1; // a WinAnsi character is drawn as a glyph too: its /W width
  if (result >= 0) and
     fDoc.fUseFontFallBack and
     (fDoc.fFontFallBackIndex >= 0) and
     WinAnsiMissing(result) then
    result := 0 // drawn by the fallback font: UnicodeTextWidth measures it there
  else if result >= 0 then
    if (fWinAnsiWidth <> nil) and
       (result >= 32) then
      result := fWinAnsiWidth[AnsiChar(result)]
    else
      result := fDefaultWidth
  else
  begin
    // FindOrAddUsedWideChar may reallocate fUsedWide[]: call it before
    // indexing, or the array address is read first and becomes stale
    i := FindOrAddUsedWideChar(aWideChar);
    result := fUsedWide[i].Width;
  end;
end;


function TPdfFontTrueType.IsEmbedded: boolean;
begin
  // Identity-H needs the program (ISO 32000-1 9.7.5.2): a used Type0 font
  // embeds it, unless EmbeddedTtfIgnore names the face
  result := fDoc.FontEmbedded(fTrueTypeFontsIndex - 1) or
            (WinAnsiFont.fType0Used and
             not fDoc.FontIgnored(fTrueTypeFontsIndex - 1));
end;

procedure TPdfFontTrueType.CheckEmbeddingKept;
begin
  // a name-keyed CFF face, or one without a (3,1) or (3,0) cmap, drew its text
  // as glyph indexes when it was created embedded: without its program
  // they would mean nothing
  if fInternal and
     fType0Used and // created but never selected: no text to protect
     (GetCff <> pcCidKeyed) and
     not IsEmbedded then
    raise EPdfInvalidOperation.CreateUtf8('% drew its text through its ' +
      'Type0 font: embedding cannot be switched off after it', [Name]);
end;

function TPdfFontTrueType.IsSymbolic: boolean;
var
  flags: TPdfObject;
begin
  flags := WinAnsiFont.fFontDescriptor.ValueByName('Flags');
  result := (flags <> nil) and
            (TPdfNumber(flags).Value and PDF_FONT_SYMBOLIC <> 0);
end;

function TPdfFontTrueType.GetFaceData(out aTtf: PdfString): boolean;
var
  size: cardinal;
begin
  result := false;
  size := fFace.GetFontData(0, 0, nil, 0);
  if (size = FONT_DATA_ERROR) or
     (size = 0) then
    exit;
  SetLength(aTtf, size);
  result := fFace.GetFontData(0, 0, pointer(aTtf), size) = size;
  if not result then
    aTtf := '';
end;


procedure TPdfFontTrueType.AddToSubsetRequest(
  var aRequest: TFontSubsetRequest);
var
  c: AnsiChar;
  i, n: PtrInt;
begin
  // WinAnsi text reaches its glyphs through the cmap: keep the code points
  n := length(aRequest.Unicodes);
  SetLength(aRequest.Unicodes, n + 225 + fUsedWideChar.Count);
  for c := #32 to #255 do
    if c in fWinAnsiUsed then
    begin
      aRequest.Unicodes[n] := WinAnsiConvert.AnsiToWide[ord(c)];
      inc(n);
    end;
  // WinAnsiEncoding names byte 173 'hyphen' (ISO 32000-1 D.2), which a reader
  // looks up as U+002D in the (3,1) cmap (9.6.6.4), not as U+00AD
  if #173 in fWinAnsiUsed then
  begin
    aRequest.Unicodes[n] := $2d;
    inc(n);
  end;
  for i := 0 to fUsedWideChar.Count - 1 do
  begin
    aRequest.Unicodes[n] := fUsedWideChar.Values[i];
    inc(n);
  end;
  SetLength(aRequest.Unicodes, n);
  // Identity-H text addresses glyphs directly, including shaped ones which
  // have no code point: keep the glyph IDs
  n := length(aRequest.Glyphs);
  SetLength(aRequest.Glyphs, n + fUsedWideChar.Count + fShapedGlyph.Count);
  for i := 0 to fUsedWideChar.Count - 1 do
    aRequest.Glyphs[n + i] := fUsedWide[i].Glyph;
  inc(n, fUsedWideChar.Count);
  for i := 0 to fShapedGlyph.Count - 1 do
    aRequest.Glyphs[n + i] := fShapedGlyph.Values[i];
end;


function TPdfFontTrueType.GetSubset: PPdfFontSubset;
begin
  result := nil;
  if (fSubsetIndex > 0) and
     (fSubsetIndex <= length(fDoc.fFontSubsets)) then
  begin
    result := @fDoc.fFontSubsets[fSubsetIndex - 1];
    if result^.Subset = '' then
      result := nil;
  end;
end;

// a CFF-flavoured sfnt carries a 'CFF ' table under the 'OTTO' signature:
// ISO 32000-1 9.9 puts it in /FontFile3 (as /OpenType, or its bare CFF as
// /CIDFontType0C) - /FontFile2 and /Length1 are for the glyf flavour only
function PdfIsCffFace(const aTtf: PdfString): boolean;
  {$ifdef HASINLINE} inline;{$endif}
begin
  result := (length(aTtf) > 4) and
            (PCardinal(aTtf)^ = ord('O') + ord('T') shl 8 +
                                ord('T') shl 16 + ord('O') shl 24);
end;



{ PdfCffParse - the CFF of Adobe Technical Note #5176 }

type
  // an INDEX of a CFF table, its offsets checked
  TCffIndex = record
    Count: integer;
    OffSize: integer;
    OffsetPos: PtrInt; // the offset array
    DataBase: PtrInt;  // the byte before the data: the offsets are 1-based
    Next: PtrInt;      // the byte after the INDEX
  end;

function CffCard(P: PByteArray; Pos, Size: PtrInt): cardinal;
var
  i: PtrInt;
begin
  result := 0;
  for i := Pos to Pos + Size - 1 do
    result := result shl 8 + P[i];
end;

function CffReadIndex(P: PByteArray; Len, Pos: PtrInt; out Ndx: TCffIndex): boolean;
var
  i: integer;
  prev, o: cardinal;
begin
  result := false;
  if (Pos < 0) or
     (Pos > Len - 2) then
    exit;
  Ndx.Count := P[Pos] shl 8 + P[Pos + 1];
  if Ndx.Count = 0 then
  begin
    Ndx.OffSize := 0;
    Ndx.OffsetPos := Pos + 2;
    Ndx.DataBase := Pos + 1;
    Ndx.Next := Pos + 2;
    result := true;
    exit;
  end;
  if Pos > Len - 3 then
    exit;
  Ndx.OffSize := P[Pos + 2];
  if (Ndx.OffSize < 1) or
     (Ndx.OffSize > 4) then
    exit;
  Ndx.OffsetPos := Pos + 3;
  if PtrInt(Ndx.Count + 1) * Ndx.OffSize > Len - Ndx.OffsetPos then
    exit; // the offset array does not fit - checked before adding to Pos
  Ndx.DataBase := Ndx.OffsetPos + PtrInt(Ndx.Count + 1) * Ndx.OffSize - 1;
  prev := 1;
  for i := 0 to Ndx.Count do
  begin
    o := CffCard(P, Ndx.OffsetPos + PtrInt(i) * Ndx.OffSize, Ndx.OffSize);
    if ((i = 0) and
        (o <> 1)) or
       (o < prev) then
      exit;
    prev := o;
  end;
  if prev > cardinal(Len - Ndx.DataBase) then
    exit; // the data does not fit
  Ndx.Next := Ndx.DataBase + PtrInt(prev);
  result := true;
end;

// the bytes of entry Index of a checked INDEX
procedure CffIndexItem(P: PByteArray; const Ndx: TCffIndex; Index: integer;
  out Start, Stop: PtrInt);
begin
  Start := Ndx.DataBase + PtrInt(CffCard(P,
    Ndx.OffsetPos + PtrInt(Index) * Ndx.OffSize, Ndx.OffSize));
  Stop := Ndx.DataBase + PtrInt(CffCard(P,
    Ndx.OffsetPos + PtrInt(Index + 1) * Ndx.OffSize, Ndx.OffSize));
end;

// the string of a ROS SID, from the String INDEX
// - a SID below 391 is a standard string, which no CIDFont uses for its ROS:
// refused rather than carrying the table of 391 names for it
function CffSidString(P: PByteArray; const Strings: TCffIndex; Sid: integer;
  out Value: RawUtf8): boolean;
var
  start, stop: PtrInt;
begin
  result := (Sid >= 391) and
            (Sid - 391 < Strings.Count);
  if not result then
    exit;
  CffIndexItem(P, Strings, Sid - 391, start, stop);
  FastSetString(Value, @P[start], stop - start);
end;

// PdfCffParse of a table that is there: false if it is refused
function CffParse(P: PByteArray; Len: PtrInt; var Info: TPdfCffInfo): boolean;
const
  CFF_MAXSTACK = 48; // the operand limit of a DICT
var
  names, tops, strings, glyphs: TCffIndex;
  pos, stop, gid, q: PtrInt;
  stack: array[0..CFF_MAXSTACK - 1] of integer;
  isreal: array[0..CFF_MAXSTACK - 1] of boolean;
  n, op, b, first, left, k, cid: integer;
  ros: array[0..2] of integer;
  hasros, firstop: boolean;
  charset, charstrings: integer;
  seen: array of byte;
begin
  result := false;
  // header, Name INDEX, Top DICT INDEX, String INDEX
  if (Len < 4) or
     (P[0] <> 1) or
     (P[2] < 4) or
     not CffReadIndex(P, Len, P[2], names) or
     (names.Count <> 1) or // a FontSet of several fonts is no font program
     not CffReadIndex(P, Len, names.Next, tops) or
     (tops.Count <> 1) or
     not CffReadIndex(P, Len, tops.Next, strings) then
    exit;
  CffIndexItem(P, names, 0, pos, stop);
  FastSetString(Info.FontName, @P[pos], stop - pos);
  // the Top DICT of the first font: ROS, charset, CharStrings
  CffIndexItem(P, tops, 0, pos, stop);
  n := 0;
  hasros := false;
  firstop := true;
  charset := 0;
  charstrings := 0;
  while pos < stop do
  begin
    b := P[pos];
    inc(pos);
    if b <= 21 then
    begin
      // an operator
      op := b;
      if b = 12 then
      begin
        if pos >= stop then
          exit;
        op := 1200 + P[pos];
        inc(pos);
      end;
      case op of
        1230: // ROS: the first operator of a CIDFont Top DICT
          begin
            if not firstop or
               (n <> 3) or
               isreal[0] or isreal[1] or isreal[2] then
              exit;
            ros[0] := stack[0];
            ros[1] := stack[1];
            ros[2] := stack[2];
            hasros := true;
          end;
        15: // charset
          begin
            if (n <> 1) or
               isreal[0] then
              exit;
            charset := stack[0];
          end;
        17: // CharStrings
          begin
            if (n <> 1) or
               isreal[0] then
              exit;
            charstrings := stack[0];
          end;
      end;
      firstop := false;
      n := 0;
      continue;
    end;
    // an operand
    if n = CFF_MAXSTACK then
      exit;
    isreal[n] := false;
    case b of
      28:
        begin
          if pos > stop - 2 then
            exit;
          stack[n] := smallint(P[pos] shl 8 + P[pos + 1]);
          inc(pos, 2);
        end;
      29:
        begin
          if pos > stop - 4 then
            exit;
          stack[n] := integer(CffCard(P, pos, 4));
          inc(pos, 4);
        end;
      30: // a real: skipped up to its end nibble, only flagged
        begin
          repeat
            if pos >= stop then
              exit;
            k := P[pos];
            inc(pos);
          until (k and 15 = 15) or
                (k shr 4 = 15);
          stack[n] := 0;
          isreal[n] := true;
        end;
      32..246:
        stack[n] := b - 139;
      247..250:
        begin
          if pos >= stop then
            exit;
          stack[n] := (b - 247) * 256 + P[pos] + 108;
          inc(pos);
        end;
      251..254:
        begin
          if pos >= stop then
            exit;
          stack[n] := -(b - 251) * 256 - P[pos] - 108;
          inc(pos);
        end;
    else
      exit; // reserved
    end;
    inc(n);
  end;
  if (n <> 0) or
     (charstrings <= 0) or
     not CffReadIndex(P, Len, charstrings, glyphs) or
     (glyphs.Count < 1) then
    exit;
  Info.GlyphCount := glyphs.Count;
  if not hasros then
  begin
    // name-keyed: the glyph index is the code (9.7.4.2), its charset of
    // glyph names is not needed
    Info.Kind := pcNameKeyed;
    result := true;
    exit;
  end;
  if not CffSidString(P, strings, ros[0], Info.Registry) or
     not CffSidString(P, strings, ros[1], Info.Ordering) then
    exit;
  Info.Supplement := ros[2];
  // the charset: GID -> CID - a CIDFont has no predefined one (TN #5176 13)
  if (charset <= 2) or
     (charset >= Len) then
    exit;
  SetLength(Info.Cid, Info.GlyphCount);
  SetLength(seen, 8192);
  seen[0] := 1; // CID 0 is .notdef, at glyph 0 only
  q := charset + 1;
  gid := 1;
  case P[charset] of
    0:
      begin
        if q > Len - PtrInt(Info.GlyphCount - 1) * 2 then
          exit;
        while gid < Info.GlyphCount do
        begin
          Info.Cid[gid] := P[q] shl 8 + P[q + 1];
          inc(q, 2);
          inc(gid);
        end;
      end;
    1, 2:
      while gid < Info.GlyphCount do
      begin
        if q > Len - 2 - P[charset] then
          exit; // 3 bytes per range in format 1, 4 in format 2
        first := P[q] shl 8 + P[q + 1];
        if P[charset] = 1 then
        begin
          left := P[q + 2];
          inc(q, 3);
        end
        else
        begin
          left := P[q + 2] shl 8 + P[q + 3];
          inc(q, 4);
        end;
        if first + left > 65535 then
          exit;
        for k := 0 to left do
        begin
          if gid >= Info.GlyphCount then
            break; // a last range beyond the glyphs
          Info.Cid[gid] := first + k;
          inc(gid);
        end;
      end;
  else
    exit;
  end;
  for gid := 1 to Info.GlyphCount - 1 do
  begin
    cid := Info.Cid[gid];
    if seen[cid shr 3] and (1 shl (cid and 7)) <> 0 then
      exit; // two glyphs of one CID could not be told apart
    seen[cid shr 3] := seen[cid shr 3] or (1 shl (cid and 7));
  end;
  Info.Kind := pcCidKeyed;
  result := true;
end;

function PdfCffParse(Data: PAnsiChar; Len: PtrInt;
  out Info: TPdfCffInfo): TPdfCffKind;
begin
  Finalize(Info);
  FillCharFast(Info, SizeOf(Info), 0);
  if (Data <> nil) and
     (Len > 0) and
     not CffParse(pointer(Data), Len, Info) then
  begin
    Finalize(Info); // nothing of a refused table
    FillCharFast(Info, SizeOf(Info), 0);
    Info.Kind := pcInvalid;
  end;
  result := Info.Kind;
end;

function PdfFaceCffInfo(const Face: IFontFace; out Info: TPdfCffInfo): TPdfCffKind;
const
  TAG_CFF = ord('C') + ord('F') shl 8 + ord('F') shl 16 + ord(' ') shl 24;
  TAG_CFF2 = ord('C') + ord('F') shl 8 + ord('F') shl 16 + ord('2') shl 24;
var
  L: cardinal;
  cff: RawByteString;
begin
  // the raw bytes: GetTtfData() would swap them as 16-bit words
  L := FONT_DATA_ERROR;
  if Face <> nil then
    L := Face.GetFontData(TAG_CFF, 0, nil, 0);
  if (L = FONT_DATA_ERROR) or
     (L = 0) then
  begin
    result := PdfCffParse(nil, 0, Info);
    // CFF2 (variable OpenType) is a table of its own, which no PDF 1.x font
    // program allows: not to be taken for a glyf face
    if (Face <> nil) and
       (Face.GetFontData(TAG_CFF2, 0, nil, 0) <> FONT_DATA_ERROR) then
    begin
      Info.Kind := pcInvalid;
      result := pcInvalid;
    end;
  end
  else
  begin
    FastNewRawByteString(cff, L);
    if Face.GetFontData(TAG_CFF, 0, pointer(cff), L) <> L then
      cff := '';
    result := PdfCffParse(pointer(cff), length(cff), Info);
    if cff = '' then
    begin
      Info.Kind := pcInvalid; // the table is there but could not be read
      result := pcInvalid;
    end;
  end;
end;

// the bytes of table Tag of the sfnt Data, '' if there is none
function SfntTableOf(const Data: RawByteString; const Tag: RawByteString): RawByteString;
var
  P: PByteArray;
  i, n: integer;
  off, len: cardinal;
begin
  result := '';
  P := pointer(Data);
  if length(Data) < 12 then
    exit;
  n := P[4] shl 8 + P[5];
  if 12 + 16 * n > length(Data) then
    exit;
  for i := 0 to n - 1 do
    if CompareMem(@P[12 + 16 * i], pointer(Tag), 4) then
    begin
      off := CffCard(P, 12 + 16 * i + 8, 4);
      len := CffCard(P, 12 + 16 * i + 12, 4);
      if (off <= cardinal(length(Data))) and
         (len <= cardinal(length(Data)) - off) then
        result := copy(Data, off + 1, len);
      exit;
    end;
end;

// the PostScript name (name ID 6) of the sfnt Data, '' if it has none in
// ASCII: Windows Unicode (3,1) first, then Macintosh Roman (1,0)
function SfntPostScriptName(const Data: RawByteString): RawUtf8;
var
  name: RawByteString;
  P: PByteArray;
  i, n, store, plat, enc, len, off, k: integer;
  mac: RawUtf8;
begin
  result := '';
  mac := '';
  name := SfntTableOf(Data, 'name');
  P := pointer(name);
  if length(name) < 6 then
    exit;
  n := P[2] shl 8 + P[3];
  store := P[4] shl 8 + P[5];
  if 6 + 12 * n > length(name) then
    exit;
  for i := 0 to n - 1 do
  begin
    plat := P[6 + 12 * i] shl 8 + P[7 + 12 * i];
    enc := P[8 + 12 * i] shl 8 + P[9 + 12 * i];
    if (P[12 + 12 * i] shl 8 + P[13 + 12 * i] <> 6) or
       not (((plat = 3) and (enc = 1)) or
            ((plat = 1) and (enc = 0))) then
      continue;
    len := P[14 + 12 * i] shl 8 + P[15 + 12 * i];
    off := store + P[16 + 12 * i] shl 8 + P[17 + 12 * i];
    if (len = 0) or
       (off + len > length(name)) then
      continue;
    if plat = 1 then
    begin
      if mac = '' then
        FastSetString(mac, @P[off], len);
      continue;
    end;
    SetLength(result, len shr 1);
    for k := 0 to len shr 1 - 1 do
      if (P[off + k * 2] <> 0) or
         (P[off + k * 2 + 1] >= 128) then
      begin
        result := ''; // not ASCII: no PostScript name
        break;
      end
      else
        result[k + 1] := AnsiChar(P[off + k * 2 + 1]);
    if result <> '' then
      exit;
  end;
  result := mac;
end;

procedure TPdfFontTrueType.RaiseNotEmbeddable;
var
  style, hint: RawUtf8;
begin
  // the family, the style (a file of its own), the cause, and the way out -
  // EmbeddedTtfIgnore, which PDF/A and Tagged ignore
  style := '';
  if pfsBold in fStyle then
    style := 'bold';
  if pfsItalic in fStyle then
    if style = '' then
      style := 'italic'
    else
      style := style + ' italic';
  if style <> '' then
    style := ' (' + style + ')';
  if (fDoc.fPdfA = pdfaNone) and
     not fDoc.fTagged then
    hint := ' - add it to EmbeddedTtfIgnore to write it without embedding'
  else
    hint := '';
  raise EPdfInvalidOperation.CreateUtf8(
    'Font "%"% must be embedded, but neither a subset nor its font file ' +
    'can be read%', [fDoc.fTrueTypeFonts[fTrueTypeFontsIndex - 1], style, hint]);
end;

// the used glyphs of a Type0 font as GlyphCode() shl 38 + code point shl 16
// + width, sorted, one entry per code - a drawn code point before one only
// measured (bit 37), then the smallest wins
function PdfUsedCodes(WinAnsi: TPdfFontTrueType): TInt64DynArray;
var
  keys: TIntegerDynArray;
  used: TUsedWide;
  i, n: PtrInt;
  measured: Int64;
begin
  WinAnsi.GetUsedGlyphs(keys, used);
  SetLength(result, length(keys));
  n := 0;
  for i := 0 to high(keys) do
    if used[i].Used <> 0 then
    begin
      if (WinAnsi.fUsedWideChar.IndexOf(keys[i]) >= 0) and
         (WinAnsi.fDrawnCode.IndexOf(keys[i]) < 0) then
        measured := Int64(1) shl 37
      else
        measured := 0; // drawn, or a shaped glyph without a code point
      result[n] := Int64(WinAnsi.GlyphCode(used[i].Glyph)) shl 38 + measured +
                   Int64(keys[i]) shl 16 + used[i].Width;
      inc(n);
    end;
  if n > 1 then
    QuickSortInt64(pointer(result), 0, n - 1);
  SetLength(result, n);
  n := 0;
  for i := 0 to high(result) do
    if (n = 0) or
       (result[i] shr 38 <> result[n - 1] shr 38) then
    begin
      result[n] := result[i];
      inc(n);
    end;
  SetLength(result, n);
end;

const
  // PDF 1.4 Appendix C, ISO 19005-1 6.1.12: an array of at most 8191 elements
  PDF_ARRAY_MAX = 8191;
  // runs of /W kept apart; each one more array split from a run of 65536
  // codes at most stays below PDF_ARRAY_MAX elements in all
  PDF_WIDTH_RUNS = 4000;

// write the /W array of Codes, packed as PdfUsedCodes gives them: one
// c [w1 w2 ...] per run of consecutive codes - with too many runs, the
// smallest gaps are bridged by DefaultWidth, as their codes are never drawn
procedure WriteWidthArray(WR: TPdfWrite; const Codes: TInt64DynArray;
  DefaultWidth: integer);
var
  i, n, runs, inner: PtrInt;
  gap, code, prev, c: cardinal;
  gaps: TIntegerDynArray;

  procedure AddWidth(At: cardinal; Width: integer);
  begin
    if inner = PDF_ARRAY_MAX then
    begin
      WR.Add(']').Add(At).Add('[');
      inner := 0;
    end
    else if inner > 0 then
      WR.Add(' ');
    WR.Add(Width);
    inc(inner);
  end;

begin
  n := length(Codes);
  gap := 0;
  runs := 0;
  for i := 1 to n - 1 do
    if cardinal(Codes[i] shr 38) <> cardinal(Codes[i - 1] shr 38) + 1 then
      inc(runs); // runs - 1, the gaps
  if runs >= PDF_WIDTH_RUNS then
  begin
    SetLength(gaps, runs);
    runs := 0;
    for i := 1 to n - 1 do
    begin
      code := cardinal(Codes[i] shr 38);
      prev := cardinal(Codes[i - 1] shr 38);
      if code <> prev + 1 then
      begin
        gaps[runs] := code - prev - 1;
        inc(runs);
      end;
    end;
    QuickSortInteger(gaps);
    // bridge every gap up to the one that leaves PDF_WIDTH_RUNS runs
    gap := gaps[runs - PDF_WIDTH_RUNS];
  end;
  WR.Add('[');
  inner := 0;
  prev := 0;
  for i := 0 to n - 1 do
  begin
    code := cardinal(Codes[i] shr 38);
    if (i = 0) or
       (code - prev - 1 > gap) then
    begin
      if i > 0 then
        WR.Add(']');
      WR.Add(code).Add('[');
      inner := 0;
    end
    else
      for c := prev + 1 to code - 1 do
        AddWidth(c, DefaultWidth);
    AddWidth(code, integer(Codes[i] and $ffff));
    prev := code;
  end;
  if n > 0 then
    WR.Add(']');
  WR.Add(']');
end;

procedure TPdfFontTrueType.PrepareForSaving;
var
  c: AnsiChar;
  i, n, L, ndx, count, done: integer;
  fonts: TPdfArray;
  font, info: TPdfDictionary;
  tounicode: TPdfStream;
  str: TStream;
  WR: TPdfWrite;
  ttf: PdfString;
  sub: PPdfFontSubset;
  codes: TInt64DynArray;
  fontname: TPdfName;
  cff: PdfString;
  prog: TPdfCffInfo;
begin
  str := TMemoryStream.Create;
  WR := TPdfWrite.Create(fDoc, str);
  try
    if Unicode then
    begin
      // 1. Unicode Font (see PDF 1.3 reference #5.9)
      // create font font
      font := TPdfDictionary.Create(fDoc.fXRef);
      font.AddItem('Type', 'Font');
      // 9.7.4: a CFF face is a CIDFontType0, a glyf one a CIDFontType2 -
      // read from the face, whether it is subset, embedded whole or not
      if WinAnsiFont.GetCff <> pcNone then
        font.AddItem('Subtype', 'CIDFontType0')
      else
        font.AddItem('Subtype', 'CIDFontType2');
      font.AddItem('BaseFont', // may have been prefixed
        TPdfName(WinAnsiFont.Data.ValueByName('BaseFont')).Value);
      // 9.6.4: a subset font carries its tag, and the Type0 has to agree with
      // its descendant - the WinAnsi peer is prepared first, so its BaseFont
      // is final here whichever subsetter made it (hb-subset or FontSub); without a
      // subset both names are the plain face name and this is a no-op
      TPdfName(Data.ValueByName('BaseFont')).Value :=
        TPdfName(WinAnsiFont.Data.ValueByName('BaseFont')).Value;
      // only a CIDFontType2 maps CIDs to glyphs, and only into an embedded
      // program (table 117); Identity is the default, but PDF/A and PDF/UA-1
      // (7.21.3.2) want it written. The WinAnsi peer, prepared first, has
      // attached the program or not
      if (WinAnsiFont.GetCff = pcNone) and
         (WinAnsiFont.fFontDescriptor.ValueByName('FontFile2') <> nil) then
        font.AddItem('CIDToGIDMap', 'Identity');
      // the ROS of a CID-keyed face, whose CIDs the codes are (9.7.3);
      // Adobe-Identity-0 for glyph indexes
      info := TPdfDictionary.Create(fDoc.fXRef);
      if WinAnsiFont.GetCff = pcCidKeyed then
      begin
        info.AddItem('Supplement', WinAnsiFont.fCff.Supplement);
        info.AddItemTextUtf8('Ordering', WinAnsiFont.fCff.Ordering);
        info.AddItemTextUtf8('Registry', WinAnsiFont.fCff.Registry);
      end
      else
      begin
        info.AddItem('Supplement', 0);
        info.AddItemText('Ordering', 'Identity');
        info.AddItemText('Registry', 'Adobe');
      end;
      font.AddItem('CIDSystemInfo', info);
      codes := PdfUsedCodes(WinAnsiFont);
      n := length(codes);
      font.AddItem('DW', WinAnsiFont.fDefaultWidth);
      // /W for a fixed-pitch face too: its glyphs need not all be as wide
      // as /DW (a zero-width mark, a double-width glyph)
      WriteWidthArray(WR, codes, WinAnsiFont.fDefaultWidth);
      font.AddItem('W', TPdfRawText.Create(WR.ToPdfString));
      font.AddItem('FontDescriptor', WinAnsiFont.fFontDescriptor);
      fDoc.fXRef.AddObject(font);
      // create and associate DescendantFonts array
      fonts := TPdfArray.Create(fDoc.fXRef);
      fonts.AddItem(font);
      Data.AddItem('DescendantFonts', fonts);
      // create tounicode CMaping
      tounicode := TPdfStream.Create(fDoc);
      tounicode.Writer.Add('/CIDInit/ProcSet findresource begin'#10 +
        '12 dict begin'#10'begincmap'#10'/CIDSystemInfo'#10'<<'#10'/Registry (').
        Add(ShortCut).
        Add('+0)'#10'/Ordering (UCS)'#10'/Supplement 0'#10'>> def'#10 +
        '/CMapName/').Add(ShortCut).Add('+0 def'#10'/CMapType 2 def'#10 +
        // every two-byte code: the used codes are not a range of their own
        '1 begincodespacerange'#10'<0000> <FFFF>'#10'endcodespacerange'#10);
      ndx := 0;
      while n > 0 do
      begin
        if n > 99 then
          L := 99
        else
          L := n;
        tounicode.Writer.Add(L).Add(' beginbfchar'#10);
        for i := ndx to ndx + L - 1 do
          tounicode.Writer.Add('<').AddHex4(cardinal(codes[i] shr 38)).
            Add('> <').AddHex4(cardinal(codes[i] shr 16) and $1fffff).
            Add('>'#10);
        dec(n, L);
        inc(ndx, L);
        tounicode.Writer.Add('endbfchar'#10);
      end;
      tounicode.Writer.Add('endcmap'#10 +
        'CMapName currentdict /CMap defineresource pop'#10'end'#10'end');
      Data.AddItem('ToUnicode', tounicode);
    end
    else
    begin
      // 2. WinAnsi Font
      for c := #32 to #255 do
        if c in fWinAnsiUsed then
        begin
          fFirstChar := ord(c);
          break;
        end;
      for c := #255 downto #32 do
        if c in fWinAnsiUsed then
        begin
          fLastChar := ord(c);
          break;
        end;
      if fFirstChar <> 0 then
      begin
        Data.AddItem('FirstChar', fFirstChar);
        Data.AddItem('LastChar', fLastChar);
        WR.Add('[');
        for c := AnsiChar(fFirstChar) to AnsiChar(fLastChar) do
          if c in fWinAnsiUsed then
            WR.AddWithSpace(fWinAnsiWidth[c])
          else
            WR.Add('0 ');
        fData.AddItem('Widths', TPdfRawText.Create(WR.Add(']').ToPdfString));
      end
      else
      begin
        // the WinAnsi peer of a face drawing CJK or Arabic only: selected with
        // Tf, but no character shown. FirstChar, LastChar and Widths are still
        // required for a simple TrueType font (ISO 32000-1 table 111) - PAC
        // stops without them. Leaving the peer out would be the cleaner fix
        Data.AddItem('FirstChar', 32);
        Data.AddItem('LastChar', 32);
        WR.Add('[').AddWithSpace(fWinAnsiWidth[' ']);
        fData.AddItem('Widths', TPdfRawText.Create(WR.Add(']').ToPdfString));
      end;
      CheckEmbeddingKept; // streamed: pages are drawn after the begin
      // embedd true Type font into the PDF file (allow subset of used glyph)
      if IsEmbedded then
      begin
        // subset prepared by FontSubsetter for all fonts sharing it
        sub := GetSubset;
        if sub <> nil then
        begin
          ttf := sub^.Subset;
          // see 9.6.4 Font Subsets: begins with a tag followed by a +
          fontname := TPdfName(fFontDescriptor.ValueByName('FontName'));
          fontname.Value := sub^.Tag + fontname.Value;
          TPdfName(Data.ValueByName('BaseFont')).Value :=
            TPdfName(fFontDescriptor.ValueByName('FontName')).Value;
        end
        // the whole face - extracted from its .ttc: a collection is no font
        // program
        else if not fFace.GetFaceFile(ttf) then
          ttf := '';
        // embedding was asked for (PDF/A and PDF/UA need it): a face that
        // cannot be found fails the save, never leaves the font unembedded;
        // asked for by a used Type0 font only, it stays unembedded as before
        if (ttf = '') and
           fDoc.FontEmbedded(fTrueTypeFontsIndex - 1) then
          RaiseNotEmbeddable;
        if ttf <> '' then
        begin
          // subsetting (if any) is done: the bytes are final, so identical
          // data can now share a single stream object
          // /FontDescriptor is common to WinAnsi and Unicode fonts
          if GetCff <> pcNone then
          begin
            // the name of the program behind the subset tag (tables 117, 122):
            // the CIDFontName of a bare CFF, the PostScript name of OpenType
            cff := SfntTableOf(ttf, 'CFF ');
            if PdfCffParse(pointer(cff), length(cff), prog) <> pcCidKeyed then
            begin
              cff := SfntPostScriptName(ttf);
              if cff <> '' then
                prog.FontName := cff;
            end;
            if prog.FontName <> '' then
            begin
              if sub <> nil then
                prog.FontName := sub^.Tag + prog.FontName;
              if length(prog.FontName) > 127 then
                SetLength(prog.FontName, 127); // the name limit (ISO 32000-1 C)
              TPdfName(fFontDescriptor.ValueByName('FontName')).Value :=
                prog.FontName;
              TPdfName(Data.ValueByName('BaseFont')).Value := prog.FontName;
            end;
          end;
          if GetCff = pcCidKeyed then
          begin
            // the program of a CID-keyed face is its bare 'CFF ' table, a
            // CIDFontType0C (table 126): PDF 1.3, so also PDF/A-1
            ttf := SfntTableOf(ttf, 'CFF ');
            if ttf = '' then
              RaiseNotEmbeddable;
            fFontDescriptor.AddItem('FontFile3',
              fDoc.GetOrCreateFontFile2(ttf, 'CIDFontType0C'));
          end
          else if PdfIsCffFace(ttf) then
          begin
            // a name-keyed CFF has no CIDs: the OpenType font file (PDF 1.6),
            // checked again as EmbeddedTtf may have changed
            fDoc.CheckFontProgram(self);
            fFontDescriptor.AddItem('FontFile3',
              fDoc.GetOrCreateFontFile2(ttf, 'OpenType'));
            if not fInternal then
              // embedding set after the font was created: its simple font is
              // written, a /Type1 for CFF outlines (9.6.2.1), not a /TrueType
              TPdfName(Data.ValueByName('Subtype')).Value := 'Type1';
          end
          else
            fFontDescriptor.AddItem('FontFile2',
              fDoc.GetOrCreateFontFile2(ttf, ''));
        end;
      end;
      // PDF/A and PDF/UA (i.e. Tagged) require a ToUnicode CMap for all fonts,
      // including WinAnsi - without it pdffonts reports uni=no and text
      // extraction has no reliable round-trip
      if ((fDoc.fPdfA <> pdfaNone) or
          fDoc.fTagged) and
         (fFirstChar <> 0) and
         not fInternal then // a stream would be written for nothing
      begin
        tounicode := TPdfStream.Create(fDoc);
        tounicode.Writer.Add('/CIDInit/ProcSet findresource begin'#10 +
          '12 dict begin'#10'begincmap'#10'/CIDSystemInfo'#10'<<'#10'/Registry (').
          Add(ShortCut).
          Add('+0)'#10'/Ordering (UCS)'#10'/Supplement 0'#10'>> def'#10 +
          '/CMapName/').Add(ShortCut).Add('+0 def'#10'/CMapType 2 def'#10 +
          '1 begincodespacerange'#10'<00> <FF>'#10'endcodespacerange'#10);
        count := 0;
        for c := AnsiChar(fFirstChar) to AnsiChar(fLastChar) do
          if c in fWinAnsiUsed then
            inc(count);
        // at most 100 entries per block (Adobe CMap specification 5014, 7.4)
        done := 0;
        for c := AnsiChar(fFirstChar) to AnsiChar(fLastChar) do
          if c in fWinAnsiUsed then
          begin
            if done mod 99 = 0 then
            begin
              if done > 0 then
                tounicode.Writer.Add('endbfchar'#10);
              if count - done > 99 then
                tounicode.Writer.Add(99)
              else
                tounicode.Writer.Add(count - done);
              tounicode.Writer.Add(' beginbfchar'#10);
            end;
            tounicode.Writer.Add('<').Add(HexChars[ord(c) shr 4]).
              Add(HexChars[ord(c) and $F]).Add('> <').
              AddHex4(WinAnsiConvert.AnsiToWide[ord(c)]).Add('>'#10);
            inc(done);
          end;
        if done > 0 then
          tounicode.Writer.Add('endbfchar'#10);
        tounicode.Writer.Add('endcmap'#10 +
          'CMapName currentdict /CMap defineresource pop'#10'end'#10'end');
        Data.AddItem('ToUnicode', tounicode);
      end;
    end;
  finally
    WR.Free;
    str.Free;
  end;
end;

procedure TPdfFontTrueType.CreateAssociatedUnicodeFont;
begin
  fUnicodeFont := TPdfFontTrueType.Create(
    fDoc, fTrueTypeFontsIndex - 1, fStyle, fLogFont, self);
end;

function TPdfFontTrueType.WideCharMissing(aWideChar: WideChar): boolean;
var
  i: integer;
begin
  if fUnicode then
  begin
    result := WinAnsiFont.WideCharMissing(aWideChar);
    exit;
  end;
  if (WideCharToWinAnsi(ord(aWideChar)) >= 0) and
     not Type0Only then
    result := true // a WinAnsi character at 0 is drawn by the fallback font
  else
  begin
    i := FindOrAddUsedWideChar(aWideChar);
    result := fUsedWide[i].Glyph = 0;
  end;
end;

function TPdfFontTrueType.FallbackOn: boolean;
begin
  result := (fDoc.Canvas <> nil) and
            fDoc.fUseFontFallBack and
            (fDoc.fFontFallBackIndex >= 0);
end;

function TPdfFontTrueType.FallbackCharWidth(aWideChar: WideChar): integer;
var
  fallback: TPdfFontTrueType;
begin
  // a forced index leaves the page font as it is
  fallback := fDoc.Canvas.SetFont('', 1, fStyle, -1,
    fDoc.fFontFallBackIndex) as TPdfFontTrueType;
  result := fallback.WinAnsiFont.GetWideCharWidth(aWideChar);
  if (result = 0) and
     fallback.WinAnsiFont.WideCharMissing(aWideChar) then
    result := fallback.WinAnsiFont.fDefaultWidth;
end;

function TPdfFontTrueType.WinAnsiMissing(aAnsi: integer): boolean;
var
  ttf: TPdfTtf;
  c: AnsiChar;
begin
  result := false;
  if fUnicode then
  begin
    result := fWinAnsiFont.WinAnsiMissing(aAnsi);
    exit;
  end;
  if not ((fDoc.fUseFontFallBack and
           (fDoc.fFontFallBackIndex >= 0)) or
          (fDoc.NotdefRefusedBy <> '')) then
    exit; // no way out: the simple font draws it, as it always did
  if aAnsi = 160 then
    aAnsi := 32; // written as a space
  if (aAnsi < 32) or
     (aAnsi > 255) then
    exit;
  if not fWinAnsiMissingRead then
  begin
    // the face's own cmap: the Unicode instance would add a font object
    fWinAnsiMissingRead := true;
    ttf := TPdfTtf.CreateCmap(fFace);
    try
      if GetCff = pcCidKeyed then
        ttf.BoundByCff(WinAnsiFont.fCff); // as TPdfTtf.Create reads the cmap
      if ttf.HasCmap and // an unreadable cmap: no check
         not ttf.Symbol then
        for c := #32 to #255 do
          if ttf.GlyphOf(WinAnsiConvert.AnsiToWide[ord(c)]) = 0 then
            include(fWinAnsiMissing, c);
    finally
      ttf.Free;
    end;
  end;
  result := AnsiChar(aAnsi) in fWinAnsiMissing;
end;


{ TPdfDestination }

constructor TPdfDestination.Create(APdfDoc: TPdfDocument);
begin
  inherited Create;
  fDoc := APdfDoc;
  if fDoc = nil then
    raise EPdfInvalidOperation.Create('TPdfDestination');
  fPage := fDoc.Canvas.Page;
  fZoom := 1;
end;

destructor TPdfDestination.Destroy;
begin
  if fReference <> nil then
    fReference.Free;
  inherited;
end;

function TPdfDestination.GetElement(Index: integer): integer;
begin
  result := fValues[Index];
end;

procedure TPdfDestination.SetElement(Index: integer; Value: integer);
begin
  if fValues[Index] <> Value then
    if Value < 0 then
      fValues[Index] := -1
    else
      fValues[Index] := Value;
end;

procedure TPdfDestination.SetZoom(Value: single);
begin
  if Value <> fZoom then
    if Value < 0 then
      raise EPdfInvalidValue.Create('Zoom<0')
    else if Value > PDF_MAX_ZOOMSIZE then
      EPdfInvalidValue.RaiseUtf8('Zoom>%', [PDF_MAX_ZOOMSIZE])
    else
      fZoom := Value;
end;

function TPdfDestination.GetPageWidth: integer;
begin
  if fPage.fMediaBox <> nil then
    result := TPdfNumber(fPage.fMediaBox.Items[2]).Value
  else
    result := fDoc.DefaultPageWidth;
end;

function TPdfDestination.GetPageHeight: integer;
begin
  if fPage.fMediaBox <> nil then
    result := TPdfNumber(fPage.fMediaBox.Items[3]).Value
  else
    result := fDoc.DefaultPageHeight;
end;

function TPdfDestination.GetValue: TPdfArray;
const
  DEST_MAX_VALUE = 100;
begin
  // create TPdfArray object from the specified values.
  // the values which are not used are ignored.
  result := TPdfArray.Create(fDoc.fXRef);
  result.AddItem(fPage);
  result.AddItem(TPdfName.Create(PDF_DESTINATION_TYPE_NAMES[fType]));
  case fType of
    // if the type is dtXYZ, only Left, Top and Zoom values are used,
    // other properties are ignored; SetElement stores a negative value as -1,
    // written as null: the viewer keeps its current coordinate
    dtXYZ:
      begin
        if fValues[0] >= 0 then
          result.AddItem(TPdfNumber.Create(Left))
        else
          result.AddItem(TPdfNull.Create);
        if fValues[1] >= 0 then
          result.AddItem(TPdfNumber.Create(Top))
        else
          result.AddItem(TPdfNull.Create);
        if fZoom < 0 then
          fZoom := 0;
        result.AddItem(TPdfReal.Create(fZoom));
      end;
    // if the type is dtFitR, all values except Zoom are used.
    dtFitR:
      begin
        if fValues[0] >= -DEST_MAX_VALUE then
          result.AddItem(TPdfNumber.Create(Left))
        else
          result.AddItem(TPdfNull.Create);
        if fValues[1] >= -DEST_MAX_VALUE then
          result.AddItem(TPdfNumber.Create(Bottom))
        else
          result.AddItem(TPdfNull.Create);
        if fValues[2] >= 0 then
          result.AddItem(TPdfNumber.Create(Right))
        else
          result.AddItem(TPdfNull.Create);
        if fValues[3] >= 0 then
          result.AddItem(TPdfNumber.Create(Top))
        else
          result.AddItem(TPdfNull.Create);
      end;
    // if the type is dtFitH or dtFitBH, only Top property is used.
    dtFitH,
    dtFitBH:
      if fValues[1] >= 0 then
        result.AddItem(TPdfNumber.Create(Top))
      else
        result.AddItem(TPdfNull.Create);
    // if the type is dtFitV or dtFitBV, only Left property is used.
    dtFitV,
    dtFitBV:
      if fValues[0] >= 0 then
        result.AddItem(TPdfNumber.Create(Left))
      else
        result.AddItem(TPdfNull.Create);
  end;
end;


{ TPdfOutlineEntry }

constructor TPdfOutlineEntry.Create(AParent: TPdfOutlineEntry; TopPosition: integer);
begin
  inherited Create;
  if AParent = nil then
    raise EPdfInvalidValue.Create('CreateEntry');
  fParent := AParent;
  fDoc := AParent.Doc;
  // before registering: a failed constructor frees itself, and an entry in
  // fObjectList would be freed a second time by the document
  if (TopPosition >= 0) and
     (fDoc.Canvas.fPage = nil) then
    fDoc.RaiseInvalidOperation;
  Data := TPdfDictionary.Create(fDoc.fXRef);
  fDoc.fXRef.AddObject(Data);
  fDoc.fObjectList.Add(self);
  if TopPosition >= 0 then
  begin
    fDest := fDoc.CreateDestination;
    fDest.DestinationType := dtXYZ;
    fDest.Zoom := 0; // will leave Zoom factor unchanged
    fDest.Left := 0; // go to left side of the page
    fDest.Top := TopPosition;
  end;
end;

destructor TPdfOutlineEntry.Destroy;
begin
  if fReference <> nil then
    fReference.Free;
  inherited;
end;

function TPdfOutlineEntry.AddChild(TopPosition: integer): TPdfOutlineEntry;
begin
  result := TPdfOutlineEntry.Create(self, TopPosition); // may raise
  if fFirst = nil then
    fFirst := result;
  if fLast <> nil then
    fLast.fNext := result;
  result.fPrev := fLast;
  fLast := result;
end;

// the entries below Entry a reader shows (ISO 32000-1 Table 153): each child,
// and what an open child shows in turn - read at saving, as Opened may
// change after the entries were added
function OutlineVisible(Entry: TPdfOutlineEntry): integer;
begin
  result := 0;
  Entry := Entry.First;
  while Entry <> nil do
  begin
    inc(result);
    if Entry.Opened then
      inc(result, OutlineVisible(Entry));
    Entry := Entry.Next;
  end;
end;

// true if an entry below Entry is open
function OutlineAnyOpen(Entry: TPdfOutlineEntry): boolean;
begin
  result := true;
  Entry := Entry.First;
  while Entry <> nil do
  begin
    if Entry.Opened or
       OutlineAnyOpen(Entry) then
      exit;
    Entry := Entry.Next;
  end;
  result := false;
end;

function TPdfOutlineEntry.GetTitle: string;
begin
  result := Utf8ToString(fTitle);
end;

procedure TPdfOutlineEntry.SetTitle(const Value: string);
begin
  fTitle := StringToUtf8(Value);
end;

procedure TPdfOutlineEntry.Save;
begin
  Data.AddItem('Parent', fParent.Data);
  // a closed entry: minus the number it would show opened
  if Opened then
    Data.AddItem('Count', OutlineVisible(self))
  else
    Data.AddItem('Count', -OutlineVisible(self));
  Data.AddItemTextUtf8('Title', fTitle);
  if fDest <> nil then
    Data.AddItem('Dest', fDest.GetValue);
  if fFirst <> nil then
  begin
    Data.AddItem('First', fFirst.Data);
    fFirst.Save;
  end;
  if fLast <> nil then
    Data.AddItem('Last', fLast.Data);
  if fPrev <> nil then
    Data.AddItem('Prev', fPrev.Data);
  if fNext <> nil then
  begin
    Data.AddItem('Next', fNext.Data);
    fNext.Save;
  end;
end;


{ TPdfOutlineRoot }

constructor TPdfOutlineRoot.Create(ADoc: TPdfDocument);
begin
  // no inherited Create() for this "fake" entry
  fDoc := ADoc;
  fOpened := true;
  Data := TPdfDictionary.Create(ADoc.fXRef);
  fDoc.fXRef.AddObject(Data);
  Data.AddItem('Type', 'Outlines');
  fDoc.fObjectList.Add(self);
end;

procedure TPdfOutlineRoot.Save;
begin
  // Table 152: omitted while no entry is open
  if OutlineAnyOpen(self) then
    Data.AddItem('Count', OutlineVisible(self));
  if fFirst <> nil then
  begin
    Data.AddItem('First', fFirst.Data);
    fFirst.Save;
  end;
  if fLast <> nil then
    Data.AddItem('Last', fLast.Data);
end;


{ ************ TPdfDocument TPdfPage main rendering classes }

{ TPdfDocument }

constructor TPdfDocument.Create(AUseOutlines: boolean;
  ACodePage: integer; APdfA: TPdfALevel
  {$ifdef USE_PDFSECURITY}; AEncryption: TPdfEncryption{$endif});
var
  i: integer;
  names: IFontNameResolver;
begin
  fPdfA := APdfA;
  {$ifdef USE_PDFSECURITY}
  fEncryption := AEncryption;
  {$endif USE_PDFSECURITY}
  fTPdfPageClass := TPdfPage;
  if ACodePage = 0 then
    fCodePage := LCIDToCodePage(SysLocale.DefaultLCID)
  else // GetACP can be<>SysLocale
    fCodePage := ACodePage;
  fCharSet := CodePageToCharSet(fCodePage);
  fPdfStringUtf8 := fCodePage = CP_UTF8;
  fEngine := TSynAnsiConvert.Engine(fCodePage);
  DefaultPaperSize := psA4;
  fRawPages := TSynList.Create;
  // retrieve the current reference DC/font parameters
  if not FontPlatformRegistered then
    raise ESynException.Create(
      'TPdfDocument: no platform backend registered - ' +
      'ensure libfreetype is installed and mormot.lib.freetype is used');
  // no screen here: the canvas adapters set the screen's resolution
  fScreenLogPixels := 96;
  fCanvas := TPdfCanvas.Create(self); // need fScreenLogPixels
  // retrieve true type fonts available for all charsets (via platform backend)
  FontEnumerator.EnumTrueTypeFonts(fTrueTypeFonts);
  QuickSortRawUtf8(fTrueTypeFonts, length(fTrueTypeFonts), nil, @StrIComp);
  fCompressionMethod := cmFlateDecode; // deflate by default
  fDefaultLanguage := 'en';
  fStructElems := TObjectList.Create;
  fStructStack := TSynList.Create;
  fBookMarks := TRawUtf8List.CreateEx([fCaseSensitive, fNoDuplicate]);
  fMissingBookmarks := TRawUtf8List.Create;
  fUseOutlines := AUseOutlines;
  fUseFontFallBack := true;
  fFontFallBackIndex := GetTrueTypeFontIndex('Arial Unicode MS');
  if (fFontFallBackIndex < 0) and
     IsAsianCharSet(fCharSet) and
     Supports(FontEnumerator, IFontNameResolver, names) then
    // the font of the system for the characters of the document
    fFontFallBackIndex := GetTrueTypeFontIndex(names.CharSetFontName(fCharSet));
  if fFontFallBackIndex < 0 then // would handle at least greek/hebrew/cyrillic
    fFontFallBackIndex := GetTrueTypeFontIndex('Lucida Sans Unicode');
  if fFontFallBackIndex < 0 then
    for i := 0 to high(fTrueTypeFonts) do
      if PosEx('Unicode', fTrueTypeFonts[i]) > 0 then
      begin
        fFontFallBackIndex := i;
        break;
      end;
  // common Linux/macOS fonts without 'Unicode' in the name
  if fFontFallBackIndex < 0 then
    fFontFallBackIndex := GetTrueTypeFontIndex('DejaVu Sans');
  if fFontFallBackIndex < 0 then
    fFontFallBackIndex := GetTrueTypeFontIndex('Liberation Sans');
  if fFontFallBackIndex < 0 then
    fFontFallBackIndex := GetTrueTypeFontIndex('FreeSans');
  if (fFontFallBackIndex < 0) and (fTrueTypeFonts <> nil) then
    fFontFallBackIndex := 0; // last resort: first available font
  NewDoc;
end;

function TPdfDocument.GetInfo: TPdfInfo;
begin
  if fInfo = nil then
    CreateInfo;
  result := fInfo;
end;

function TPdfDocument.GetOutlineRoot: TPdfOutlineRoot;
begin
  if not UseOutlines then
    RaiseInvalidOperation;
  result := fOutlineRoot;
end;

destructor TPdfDocument.Destroy;
begin
  FreeDoc;
  fStructStack.Free;
  fStructElems.Free;
  fCanvas.Free;
  {$ifdef USE_METAFILE}
  if fEmfDC <> 0 then
    DeleteDC(fEmfDC);
  {$endif USE_METAFILE}
  FEmbeddedTtfIgnore.Free;
  fRawPages.Free;
  fBookMarks.Free;
  fMissingBookmarks.Free;
  inherited;
  {$ifdef USE_PDFSECURITY}
  fEncryption.Free;
  {$endif USE_PDFSECURITY}
end;

function TPdfDocument.RegisterXObject(AObject: TPdfXObject;
  const AName: PdfString): integer;
begin
   // check object and register it
  if AObject = nil then
    raise EPdfInvalidValue.Create('RegisterXObject: no AObject');
  if AObject.Attributes.TypeOf <> 'XObject' then
    raise EPdfInvalidValue.Create('RegisterXObject: no XObject');
  if AObject.ObjectType <> otIndirectObject then
    fXRef.AddObject(AObject);
  if AObject.Attributes.ValueByName('Name') = nil then
  begin
    if GetXObject(AName) <> nil then
      EPdfInvalidValue.RaiseUtf8('RegisterXObject: dup name %', [AName]);
    result := fXObjectList.AddItem(AObject);
    AObject.Attributes.AddItem('Name', AName);
  end
  else
    result := -1;
end;

function TPdfDocument.ToPdfString(const Value: RawUtf8): PdfString;
var
  e: TSynAnsiConvert;
begin
  if self = nil then
    e := CurrentAnsiConvert
  else
    e := fEngine;
  result := e.Utf8ToAnsi(Value);
end;

const
  PDF_PRODUCER = SYNOPSE_FRAMEWORK_NAME + ' 2.' + SYNOPSE_FRAMEWORK_BRANCH;

procedure TPdfDocument.CreateInfo;
var
  d: TPdfDictionary;
begin
  d := TPdfDictionary.Create(fXRef);
  fXRef.AddObject(d);
  d.AddItemText('Producer', PDF_PRODUCER);
  fTrailer.Attributes.AddItem('Info', d);
  fInfo := TPdfInfo.Create;
  fInfo.SetData(d);
  fObjectList.Add(fInfo);
end;

procedure AddKids(AParent, AKid: TPdfDictionary);
var
  a: TPdfArray;
begin
  // adding page object to the parent pages object.
  a := AParent.PdfArrayByName('Kids');
  a.AddItem(AKid);
  AParent.PdfNumberByName('Count').Value := a.ItemCount;
end;

function TPdfDocument.CreatePages(Parent: TPdfDictionary): TPdfDictionary;
begin
  // create pages object and register to xref.
  result := TPdfDictionary.Create(fXRef);
  result.fSaveAtTheEnd := true;
  fXRef.AddObject(result);
  result.AddItem('Type', 'Pages');
  result.AddItem('Kids', TPdfArray.Create(fXRef));
  result.AddItem('Count', 0);
  if (Parent <> nil) and
     (Parent.TypeOf = 'Pages') then
    AddKids(Parent, result)
  else
    fRoot.Pages := result;
end;

function TPdfDocument.GetXObjectIndex(const AName: PdfString): integer;
var
  xo: TPdfXObject;
begin
  for result := 0 to fXObjectList.ItemCount - 1 do
  begin
    xo := fXObjectList.fArray.List[result];
    if (xo.fObjectType <> otVirtualObject) and
       (xo.Attributes <> nil) and
       (TPdfName(xo.Attributes.ValueByName('Name')).Value = AName) then
      exit;
  end;
  result := -1;
end;

function TPdfDocument.GetXObject(const AName: PdfString): TPdfXObject;
var
  i: PtrInt;
begin
  for i := 0 to fXObjectList.ItemCount - 1 do
  begin
    result := fXObjectList.fArray.List[i];
    if result.fObjectType = otVirtualObject then
    begin
      result := TPdfXObject(fXRef.GetObject(result.fObjectNumber));
      if (result = nil) or
         not result.InheritsFrom(TPdfXObject) then
        continue;
    end;
    if result.Attributes <> nil then
      if TPdfName(result.Attributes.ValueByName('Name')).Value = AName then
        exit;
  end;
  result := nil;
end;

function TPdfDocument.GetXObjectImageName(const Hash: THash128Rec;
  Width, Height: integer): PdfString;
var
  obj: TPdfXObject;
  img: TPdfImage absolute obj;
  i: PtrInt;
begin
  if not IsZero(Hash.b) then
    for i := 0 to fXObjectList.ItemCount - 1 do
    begin
      obj := fXObjectList.fArray.List[i];
      if obj.fObjectType = otVirtualObject then
        obj := TPdfXObject(fXRef.GetObject(obj.fObjectNumber));
      if (obj <> nil) and
         obj.InheritsFrom(TPdfImage) and
         (img.PixelWidth = Width) and
         (img.PixelHeight = Height) and
         IsEqual(img.fHash.b, Hash.b) and
         (obj.Attributes <> nil) then
      begin
        result := TPdfName(obj.Attributes.ValueByName('Name')).Value;
        if result <> '' then
          exit;
      end;
    end;
  result := '';
end;

function TPdfDocument.CreateAnnotation(AType: TPdfAnnotationSubType;
  const ARect: TPdfRect; BorderStyle: TPdfAnnotationBorder;
  BorderWidth: integer): TPdfDictionary;
var
  ann, bs: TPdfDictionary;
  a: TPdfArray;
  p: TPdfPage;
const
  FLAGS_PRINT = 4;
  BORDER: array[TPdfAnnotationBorder] of PdfString = ('S', 'D', 'B', 'I', 'U');
begin
  // create new annotation and set the properties
  ann := TPdfDictionary.Create(fXRef);
  ann.fSaveAtTheEnd := true;
  fXRef.AddObject(ann);
  ann.AddItem('Type', 'Annot');
  ann.AddItem('Subtype', PDF_ANNOTATION_TYPE_NAMES[ord(AType)]);
  ann.AddItem('F', FLAGS_PRINT);
  if (BorderStyle <> abSolid) or
     (BorderWidth <> 1) then
  begin
    bs := TPdfDictionary.Create(fXRef);
    if BorderStyle <> abSolid then
      bs.AddItem('S', BORDER[BorderStyle]);
    if BorderWidth <> 1 then
      bs.AddItem('W', BorderWidth);
    ann.AddItem('BS', bs);
  end;
  ann.AddItem('Rect', TPdfArray.CreateReals(fXRef,
    [ARect.Left, ARect.Top, ARect.Right, ARect.Bottom]));
  // adding annotation to the current page
  p := fCanvas.Page;
  a := p.PdfArrayByName('Annots');
  if a = nil then
  begin
    a := TPdfArray.Create(fXRef);
    p.AddItem('Annots', a);
  end;
  a.AddItem(ann);
  if fTagged then
  begin
    // PDF/UA-1 7.18.3: a page with annotations orders them by structure
    if p.ValueByName('Tabs') = nil then
      p.AddItem('Tabs', 'S');
    AttachAnnotToLink(ann, p.fStructParents);
  end;
  result := ann;
end;

function TPdfDocument.CreateLink(const ARect: TPdfRect;
  const aBookmarkName: RawUtf8; BorderStyle: TPdfAnnotationBorder;
  BorderWidth: integer; const Description: RawUtf8): TPdfDictionary;
var
  aDest: TPdfDestination;
begin
  result := CreateAnnotation(asLink, ARect, BorderStyle, BorderWidth);
  // PDF/UA-1 7.18.1: an annotation needs a description
  if Description <> '' then
    result.AddItemTextUtf8('Contents', Description)
  else if fTagged then
    result.AddItemTextUtf8('Contents', aBookmarkName);
  aDest := fBookmarks.GetObjectFrom(aBookmarkName);
  if aDest = nil then
    fMissingBookmarks.AddObject(aBookmarkName, result)
  else
    result.AddItem('Dest', aDest.GetValue);
end;

// a URI action holds 7-bit ASCII (ISO 32000-1 12.6.4.7): a byte beyond it,
// a control or a space percent encoded, as RFC 3986 encodes UTF-8
function UriAscii(const Url: RawUtf8): RawUtf8;
const
  HEX: array[0..15] of AnsiChar = '0123456789ABCDEF';
var
  i, n: PtrInt;
  b: byte;
begin
  n := 0;
  for i := 1 to length(Url) do
    if (ord(Url[i]) <= 32) or
       (ord(Url[i]) >= 127) then
      inc(n);
  if n = 0 then
  begin
    result := Url;
    exit;
  end;
  SetLength(result, length(Url) + n * 2);
  n := 0;
  for i := 1 to length(Url) do
  begin
    b := ord(Url[i]);
    inc(n);
    if (b <= 32) or
       (b >= 127) then
    begin
      result[n] := '%';
      result[n + 1] := HEX[b shr 4];
      result[n + 2] := HEX[b and 15];
      inc(n, 2);
    end
    else
      result[n] := Url[i];
  end;
end;

function TPdfDocument.CreateHyperLink(const ARect: TPdfRect; const url: RawUtf8;
  BorderStyle: TPdfAnnotationBorder; BorderWidth: integer;
  const Description: RawUtf8): TPdfDictionary;
var
  aURIObj: TPdfDictionary;
begin
  result := CreateAnnotation(asLink, ARect, BorderStyle, BorderWidth);
  // PDF/UA-1 7.18.1: an annotation needs a description
  if Description <> '' then
    result.AddItemTextUtf8('Contents', Description)
  else if fTagged then
    result.AddItemTextUtf8('Contents', url);
  aURIObj := TPdfDictionary.Create(fXRef);
  aURIObj.fSaveAtTheEnd := true;
  aURIObj.AddItem('Type', 'Action');
  aURIObj.AddItem('S', 'URI');
  aURIObj.AddItemTextUtf8('URI', UriAscii(url));
  fXRef.AddObject(aURIObj);
  result.AddItem('A', aURIObj);
end;

function TPdfDocument.CreateDestination: TPdfDestination;
begin
  result := TPdfDestination.Create(self);
  fObjectList.Add(result);
end;

procedure TPdfDocument.CreateBookMark(TopPosition: single;
  const aBookmarkName: RawUtf8);
var
  aDest: TPdfDestination;
  i: integer;
begin
  if Canvas.fPage = nil then
    RaiseInvalidOperation; // we need a page to refer to
  if (aBookmarkName = '') or
     (fBookMarks.IndexOf(aBookmarkName) >= 0) then
    EPdfInvalidValue.RaiseUtf8(
      'Duplicated or void bookmark name "%"', [aBookmarkName]);
  aDest := CreateDestination;
  aDest.DestinationType := dtXYZ;
  aDest.Zoom := 0; // will leave Zoom factor unchanged
  aDest.Left := 0; // go to left side of the page
  aDest.Top := round(TopPosition);
  fBookMarks.AddObject(aBookmarkName, aDest);
  for i := fMissingBookmarks.Count - 1 downto 0 do
    if fMissingBookmarks.Strings[i] = aBookmarkName then
    begin
      TPdfDictionary(fMissingBookmarks.Objects[i]).AddItem('Dest', aDest.GetValue);
      fMissingBookmarks.Delete(i);
    end;
end;

procedure TPdfDocument.NewDoc;
var
  cat: TPdfDictionary;
  dic: TPdfDictionary;
  dicD: TPdfDictionary;
  rgb: TPdfStream;
  ID: TPdfArray;
  hexFileID: PdfString;
  needFileID: boolean;
  P: PAnsiChar;
const
  ICC: array[0..139] of cardinal = (805437440, 1161970753, 4098, 1920233069,
    541214546, 542792024, 134270983, 318769920, 989868800, 1886610273,
    1280331841, 0, 1701736302, 0, 0, 0, 0, 3606446080, 256, 768802816,
    1161970753, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 167772160, 1953656931,
    4227858432, 838860800, 1668506980, 805371904, 1795162112, 1953526903,
    2617311232, 335544320, 1953524578, 2952855552, 335544320, 1129469042,
    3288399872, 234881024, 1129469031, 3556835328, 234881024, 1129469026,
    3825270784, 234881024, 1515804786, 4093706240, 335544320, 1515804775,
    134348800, 335544320, 1515804770, 469893120, 335544320, 1954047348, 0,
    2037411651, 1751607666, 808591476, 1092628528, 1700949860, 1937330976,
    1936549236, 1668172064, 1869640303, 1702125938, 100, 1668506980, 0,
    285212672, 1651467329, 1196564581, 824713282, 691550521, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 542792024, 0, 1374879744,
    256, 3423994112, 542792024, 0, 0, 0, 0, 1987212643, 0, 16777216, 13058,
    1987212643, 0, 16777216, 13058, 1987212643, 0, 16777216, 13058, 542792024,
    0, 412876800, 2773417984, 4228120576, 542792024, 0, 2368995328, 748683264,
    2500788224, 542792024, 0, 824573952, 789577728, 2629697536);
begin
  CheckPdfAEncryption(fPdfA); // before the document is freed
  fLastOutline := nil;
  fRawPages.Clear;
  fBookMarks.Clear;
  fMissingBookmarks.Clear;
  FreeDoc;
  // the floor of FileFormat is rebuilt from what this document keeps:
  // PDF/A, optional content and encryption below, Tagged here
  fFileFormatMin := pdf13;
  if fTagged then
    NeedFileFormat(pdf17);
  // freed with the objects above: a later test of them must see nil
  fMetaData := nil;
  fOutputIntents := nil;
  fOutlineRoot := nil;
  fFontFile2 := nil;
  {$ifdef USE_PDFSECURITY}
  fEncryptionObject := nil; // AttachDocument below fills a new one
  {$endif USE_PDFSECURITY}
  if fCanvas <> nil then
  begin
    fCanvas.fPage := nil;
    fCanvas.fContents := nil;
    fCanvas.fPageFontList := nil;
    fCanvas.fArtifactOpen := false;
    fCanvas.fPathArtifact := false;
    fCanvas.fMarkedContentDepth := 0;
  end;
  fStructTree := nil;
  if fStructStack <> nil then
    fStructStack.Clear;
  if fStructElems <> nil then
    fStructElems.Clear;
  fXRef := TPdfXref.Create;
  fTrailer := TPdfTrailer.Create(fXRef);
  fFontList := TSynList.Create;
  fXObjectList := TPdfArray.Create(fXRef);
  fXObjectList.fSaveAtTheEnd := true;
  fObjectList := TSynList.Create;
  fRoot := TPdfCatalog.Create;
  fRoot.fOwner := self;
  cat := TPdfDictionary.Create(fXRef);
  fXRef.AddObject(cat);
  cat.AddItem('Type', 'Catalog');
  fTrailer.Attributes.AddItem('Root', cat);
  fRoot.SetData(cat);
  fRoot.PageLayout := plSinglePage;
  fObjectList.Add(fRoot);
  if UseOutlines then
  begin
    fOutlineRoot := TPdfOutlineRoot.Create(self);
    fRoot.Data.AddItem('Outlines', fOutlineRoot.Data);
  end;
  CreateInfo;
  fInfo.CreationDate := NowUtc; // written with 'Z', as UT
  fCurrentPages := CreatePages(nil); // nil -> create root Pages XObject
  fRoot.SetPages(fCurrentPages);
  needFileID := false;
  if fUseOptionalContent then
  begin
    NeedFileFormat(pdf15);
    dic := TPdfDictionary.Create(fXRef);
    dicD := TPdfDictionary.Create(fXRef);
    dicD.AddItemText('Name', 'Default'); // required by PDF/A-2 and A-3 6.9
    dicD.AddItem('BaseState', 'ON');  // must be ON in default configuration
    dicD.AddItem('OFF', TPdfArray.Create(fXRef));
    dicD.AddItem('Order', TPdfArray.Create(fXRef));
    dicD.AddItem('ListMode', 'AllPages');
    // default value but some viewers cause trouble when missing
    dicD.AddItem('RBGroups', TPdfArray.Create(fXRef));
    dic.AddItem('D', dicD);
    dic.AddItem('OCGs', TPdfArray.Create(fXRef));
    fRoot.Data.AddItem('OCProperties', dic);
  end;
  {$ifdef USE_PDFSECURITY}
  if fEncryption <> nil then
    needFileID := true;
  {$endif USE_PDFSECURITY}
  if fPdfA <> pdfaNone then
  begin
    if fPdfA >= pdfa2A then
    begin // PDF/A-2 is a subtype of 1.7 (ISO 32000-1:2008)
      NeedFileFormat(pdf17);
    end
    else
      NeedFileFormat(pdf14);
    fUseFontFallBack := true;
    fOutputIntents := TPdfArray.Create(fXRef);
    dic := TPdfDictionary.Create(fXRef);
    dic.AddItem('Type', 'OutputIntent');
    dic.AddItem('S', 'GTS_PDFA1'); // there is no GTS_PdfA2 or GTS_PdfA3
    dic.AddItemText('OutputConditionIdentifier', 'sRGB');
    dic.AddItemText('Info', 'sRGB'); // to show the output intents on Acrobat-Reader tab "standards"
    dic.AddItemText('RegistryName', 'http://www.color.org');
    rgb := TPdfStream.Create(self);
    rgb.Attributes.AddItem('N', 3);
    rgb.Writer.Add(@ICC, SizeOf(ICC));
    dic.AddItem('DestOutputProfile', rgb);
    fOutputIntents.AddItem(dic);
    cat.AddItem('OutputIntents', fOutputIntents);
    fMetaData := TPdfStream.Create(self);
    fMetaData.Attributes.AddItem('Subtype', 'XML');
    fMetaData.Attributes.AddItem('Type', 'Metadata');
    fMetaData.fFilter := '';
    cat.AddItem('Metadata', fMetaData);
    // no MarkInfo or StructTreeRoot here: the Tagged setup in AddPage writes
    // both, with /Lang and DisplayDocTitle - an empty direct StructTreeRoot
    // here made it skip that setup, and SerializeStructTree then referenced
    // the direct object from a second dictionary, which freed it twice
    needFileID := true;
  end;
  if needFileID then
  begin
    SharedRandom.Fill(@fFileID, SizeOf(fFileID));
    SetLength(hexFileID, SizeOf(fFileID) * 2 + 2);
    P := pointer(hexFileID);
    P[0] := '<';
    mormot.core.text.BinToHex(PAnsiChar(@fFileID), P + 1, 16);
    P[SizeOf(fFileID) * 2 + 1] := '>';
    ID := TPdfArray.Create(fXRef); // array of 2 strings, as file identifier
    ID.AddItem(TPdfRawText.Create(hexFileID)); // creation ID
    ID.AddItem(TPdfRawText.Create(hexFileID)); // modified ID
    fTrailer.Attributes.AddItem('ID', ID);
  end;
  {$ifdef USE_PDFSECURITY}
  if fEncryption <> nil then
    fEncryption.AttachDocument(self);
  {$endif USE_PDFSECURITY}
end;

function TPdfDocument.AddXObject(
  const AName: PdfString; AXObject: TPdfXObject): integer;
begin
  if GetXObject(AName) <> nil then
    EPdfInvalidValue.RaiseUtf8('AddXObject: dup name %', [AName]);
  // check whether AImage is valid PdfImage or not.
  if (AXObject = nil) or
     (AXObject.Attributes = nil) or
     (AXObject.Attributes.TypeOf <> 'XObject') or
     (AXObject.Attributes.PdfNameByName('Subtype') = nil) then
    EPdfInvalidValue.RaiseUtf8(
      'AddXObject: invalid TPdfImage %', [AName]);
  fXRef.AddObject(AXObject);
  result := RegisterXObject(AXObject, AName);
end;

function TPdfDocument.AddPage: TPdfPage;
var
  FResources: TPdfDictionary;
  hexFileID: RawByteString;
  P: PAnsiChar;
  xrefID: TPdfArray;
begin
  if fCurrentPages = nil then
    raise EPdfInvalidOperation.Create('AddPage');
  if fCanvas.fPage <> nil then
    fCanvas.CheckNoOpenContent; // before the document changes
  // create a new page object and add it to the current pages dictionary
  result := fTPdfPageClass.Create(self);
  fXRef.AddObject(result);
  fRawPages.Add(result); // pages may be nested
  AddKids(fCurrentPages, result);
  result.AddItem('Type', 'Page');
  result.AddItem('Parent', fCurrentPages);
  // create page resources
  FResources := TPdfDictionary.Create(fXRef);
  result.AddItem('Resources', FResources);
  FResources.AddItem('Font', TPdfDictionary.Create(fXRef));
  FResources.AddItem('XObject', TPdfDictionary.Create(fXRef));
  // create page content
  FResources.AddItem('ProcSet',
    TPdfArray.CreateNames(fXRef, ['PDF', 'Text', 'ImageC']));
  result.AddItem('Contents', TPdfStream.Create(self));
  // assign this page to the current PDF canvas
  fCanvas.SetPage(result);
  // Tagged PDF: set up struct tree on first page and StructParents per page
  if fTagged then
  begin
    result.fStructParents := fRawPages.Count - 1;
    result.fCurrentMCID := 0;
    result.AddItem('StructParents', fRawPages.Count - 1);
    if fStructTree = nil then
    begin
      // lazy catalog setup: add MarkInfo, Lang, StructTreeRoot on first AddPage
      NeedFileFormat(pdf14);
      fRoot.Data.AddItem('MarkInfo', TPdfRawText.Create('<</Marked true>>'));
      // PDF/UA-1 7.1: the viewer has to show the title, not the file name
      fRoot.ViewerPreference := fRoot.ViewerPreference + [vpDisplayDocTitle];
      if fDefaultLanguage <> '' then
        fRoot.Data.AddItemText('Lang', fDefaultLanguage);
      fStructTree := TPdfDictionary.Create(fXRef);
      fXRef.AddObject(fStructTree);
      fStructTree.fSaveAtTheEnd := true;
      fStructTree.AddItem('Type', 'StructTreeRoot');
      fRoot.Data.AddItem('StructTreeRoot', fStructTree);
      // XMP metadata stream (PDF/UA-1) - only when PDF/A has not already set it
      if (fPdfA = pdfaNone) and (fMetaData = nil) then
      begin
        fMetaData := TPdfStream.Create(self);
        fMetaData.Attributes.AddItem('Subtype', 'XML');
        fMetaData.Attributes.AddItem('Type', 'Metadata');
        fMetaData.fFilter := '';
        // filled by WriteTaggedMetadata: a page flush must not write it empty
        fMetaData.fSaveAtTheEnd := true;
        fRoot.Data.AddItem('Metadata', fMetaData);
        if fTrailer.Attributes.PdfArrayByName('ID') = nil then
        begin
          SharedRandom.Fill(@fFileID, SizeOf(fFileID));
          SetLength(hexFileID, SizeOf(fFileID) * 2 + 2);
          P := pointer(hexFileID);
          P[0] := '<';
          mormot.core.text.BinToHex(PAnsiChar(@fFileID), P + 1, 16);
          P[SizeOf(fFileID) * 2 + 1] := '>';
          xrefID := TPdfArray.Create(fXRef);
          xrefID.AddItem(TPdfRawText.Create(hexFileID));
          xrefID.AddItem(TPdfRawText.Create(hexFileID));
          fTrailer.Attributes.AddItem('ID', xrefID);
        end;
      end;
    end;
  end;
end;

function TPdfDocument.AddTrueTypeFont(const TtfName: RawUtf8): boolean;
var
  fallback: RawUtf8;
  i, ins: PtrInt;
  f: TPdfFont;
begin
  result := GetTrueTypeFontIndex(TtfName) < 0;
  if not result then
    exit;
  if fFontFallBackIndex >= 0 then
    fallback := fTrueTypeFonts[fFontFallBackIndex];
  AddRawUtf8(fTrueTypeFonts, TtfName);
  QuickSortRawUtf8(fTrueTypeFonts, length(fTrueTypeFonts), nil, @StrIComp);
  // the sort moves the indexes: the cached ones, the fallback's, and those
  // of the fonts already created (1-based, 0 for no TrueType font)
  fTrueTypeFontLastName := '';
  fPreviousRasterFontName := '';
  if fallback <> '' then
    fFontFallBackIndex := GetTrueTypeFontIndex(fallback);
  ins := GetTrueTypeFontIndex(TtfName);
  for i := 0 to fFontList.Count - 1 do
  begin
    f := fFontList.List[i];
    if f.fTrueTypeFontsIndex > ins then
      inc(f.fTrueTypeFontsIndex);
  end;
end;

procedure TPdfDocument.CheckPdfAEncryption(Level: TPdfALevel);
begin
  {$ifdef USE_PDFSECURITY}
  if (Level <> pdfaNone) and
     (fEncryption <> nil) then
    raise EPdfInvalidOperation.Create(
      'PDF/A not allowed when encryption is enabled');
  {$endif USE_PDFSECURITY}
end;

procedure TPdfDocument.FreeDoc;
var
  i: PtrInt;
begin
  FreeAndNil(fSaveToStreamWriter); // a SaveToStreamDirectBegin never ended
  fSaveStarted := false;
  if fXObjectList <> nil then
  begin
    FreeAndNil(fXObjectList);
    for i := fFontList.Count - 1 downto 0 do
      TObject(fFontList.List[i]).Free;
    FreeAndNil(fFontList);
    for i := fObjectList.Count - 1 downto 0 do
      TObject(fObjectList.List[i]).Free;
    FreeAndNil(fObjectList);
    FreeAndNil(fXRef);
    FreeAndNil(fTrailer);
  end;
end;

procedure TPdfDocument.SaveToStream(AStream: TStream; ForceModDate: TDateTime = 0);
begin
  if fCanvas.Page = nil then
    RaiseInvalidOperation;
  // before SaveToStreamDirectBegin, which consumes the document: the caller
  // may close the element and save again
  CheckStructClosed;
  SaveToStreamDirectBegin(AStream, ForceModDate);
  SaveToStreamDirectEnd;
end;

procedure TPdfDocument.RaiseInvalidOperation;
begin
  raise EPdfInvalidOperation.Create('TPdfDocument.Document is null');
end;

procedure TPdfDocument.CheckStructClosed;
begin
  if fTagged and
     (fStructTree <> nil) and
     (fStructStack.Count > 0) then
    raise EPdfInvalidOperation.CreateUtf8(
      '% struct element(s) left open: missing EndStructContent',
      [fStructStack.Count]);
end;

procedure TPdfDocument.CheckNotSaved;
begin
  // the first save consumed the document: every object keeps its offset and
  // is never written again, the subsets and the structure tree are built
  if fSaveStarted then
    raise EPdfInvalidOperation.Create(
      'TPdfDocument already saved: call NewDoc for another document');
end;

function TPdfDocument.SaveToFile(const aFileName: TFileName): boolean;
var
  str: TStream;
begin
  CheckNotSaved; // before fmCreate empties the file of the first save
  result := false;
  try
    str := TFileStreamEx.Create(aFileName, fmCreate);
  except
    exit; // the file cannot be created (opened in a reader?)
  end;
  try
    try
      SaveToStream(str);
      result := true;
    finally
      str.Free;
    end;
  except
    on E: Exception do
    begin
      DeleteFile(aFileName); // never leave a truncated file
      // a caller error or a conformance stop (a struct element left open,
      // an unreadable font under PDF/A) keeps its message, as SaveToStream
      if E.InheritsFrom(ESynException) then
        raise;
    end;
  end;
end;

const
  PDF_HEADER: array[TPdfFileFormat] of AnsiChar = (
    '3', '4', '5', '6', '7');
  PDFA_APART: array[TPdfALevel] of AnsiChar = (
    ' ', '1', '1', '2', '2', '3', '3', '3');
  PDFA_CONFORMANCE: array[TPdfALevel] of AnsiChar = (
    ' ', 'A', 'B', 'A', 'B', 'A', 'B', 'U');
  // PDF/A conformation requires at least four binary (>#128) characters
  PDFA_MARKER: array[0..5] of byte = (ord('%'), 237, 238, 239, 240, 10);

const
  // the namespaces of a PDF/A extension schema description (ISO 19005-1 6.7.8)
  XMP_PDFA_EXTENSION_NS =
    'xmlns:pdfaExtension="http://www.aiim.org/pdfa/ns/extension/" ' +
    'xmlns:pdfaSchema="http://www.aiim.org/pdfa/ns/schema#" ' +
    'xmlns:pdfaProperty="http://www.aiim.org/pdfa/ns/property#"';
  XMP_PDFA_EXTENSION_BAG = '<pdfaExtension:schemas><rdf:Bag>';
  // pdfuaid is none of the schemas PDF/A predefines, so a document claiming
  // both PDF/A and PDF/UA has to describe it (ISO 19005-3 6.6.2.3.1)
  XMP_PDFUAID_SCHEMA =
    '<rdf:li rdf:parseType="Resource">' +
    '<pdfaSchema:schema>PDF/UA Universal Accessibility Schema</pdfaSchema:schema>' +
    '<pdfaSchema:namespaceURI>http://www.aiim.org/pdfua/ns/id/</pdfaSchema:namespaceURI>' +
    '<pdfaSchema:prefix>pdfuaid</pdfaSchema:prefix>' +
    '<pdfaSchema:property><rdf:Seq><rdf:li rdf:parseType="Resource">' +
    '<pdfaProperty:name>part</pdfaProperty:name>' +
    '<pdfaProperty:valueType>Integer</pdfaProperty:valueType>' +
    '<pdfaProperty:category>internal</pdfaProperty:category>' +
    '<pdfaProperty:description>Indicates, which part of ISO 14289 standard ' +
    'is followed</pdfaProperty:description>' +
    '</rdf:li></rdf:Seq></pdfaSchema:property></rdf:li>';
  XMP_FACTURX_NS = 'urn:factur-x:pdfa:CrossIndustryDocument:invoice:1p0#';

// text as XMP element content: a title such as 'R&D' would otherwise make the
// whole packet unparsable - '&' first, so the entities added next stay single
function XmpTextUtf8(const Value: RawUtf8): RawUtf8;
begin
  result := StringReplaceAll(Value, ['&', '&amp;', '<', '&lt;', '>', '&gt;']);
end;

function XmpFacturXProperty(const Name, Description: RawUtf8): RawUtf8;
begin
  result := '<rdf:li rdf:parseType="Resource">' +
    '<pdfaProperty:name>' + Name + '</pdfaProperty:name>' +
    '<pdfaProperty:valueType>Text</pdfaProperty:valueType>' +
    '<pdfaProperty:category>external</pdfaProperty:category>' +
    '<pdfaProperty:description>' + Description + '</pdfaProperty:description>' +
    '</rdf:li>';
end;

function PdfMetadataFacturX(const ConformanceLevel, DocumentFileName,
  Version, DocumentType: RawUtf8): RawUtf8;
begin
  result :=
    '<rdf:Description rdf:about="" xmlns:fx="' + XMP_FACTURX_NS + '">' +
    '<fx:DocumentType>' + XmpTextUtf8(DocumentType) + '</fx:DocumentType>' +
    '<fx:DocumentFileName>' + XmpTextUtf8(DocumentFileName) +
    '</fx:DocumentFileName>' +
    '<fx:Version>' + XmpTextUtf8(Version) + '</fx:Version>' +
    '<fx:ConformanceLevel>' + XmpTextUtf8(ConformanceLevel) +
    '</fx:ConformanceLevel>' +
    '</rdf:Description>' +
    '<rdf:Description rdf:about="" ' + XMP_PDFA_EXTENSION_NS + '>' +
    XMP_PDFA_EXTENSION_BAG +
    '<rdf:li rdf:parseType="Resource">' +
    '<pdfaSchema:schema>Factur-X PDFA Extension Schema</pdfaSchema:schema>' +
    '<pdfaSchema:namespaceURI>' + XMP_FACTURX_NS + '</pdfaSchema:namespaceURI>' +
    '<pdfaSchema:prefix>fx</pdfaSchema:prefix>' +
    '<pdfaSchema:property><rdf:Seq>' +
    XmpFacturXProperty('DocumentFileName',
      'The name of the embedded XML document') +
    XmpFacturXProperty('DocumentType',
      'The type of the hybrid document in capital letters, e.g. INVOICE') +
    XmpFacturXProperty('Version',
      'The actual version of the standard applying to the embedded XML document') +
    XmpFacturXProperty('ConformanceLevel',
      'The conformance level of the embedded XML document') +
    '</rdf:Seq></pdfaSchema:property></rdf:li>' +
    '</rdf:Bag></pdfaExtension:schemas></rdf:Description>';
end;

procedure TPdfDocument.SaveToStreamDirectBegin(AStream: TStream; ForceModDate: TDateTime);
var
  ext: RawUtf8;
  i: PtrInt;
begin
  if fSaveToStreamWriter <> nil then
    raise EPdfInvalidOperation.Create('SaveToStreamDirectBegin called twice');
  CheckNotSaved;
  // /PageMode /UseAttachments needs PDF 1.6 (ISO 32000-1 table 28), which
  // PDF/A-1 (PDF 1.4) excludes - checked before anything is written
  if fRoot.PageMode = pmUseAttachments then
    if fPdfA in [pdfa1A, pdfa1B] then
      raise EPdfInvalidOperation.Create(
        'PageMode UseAttachments not allowed with PDF/A-1')
    else
      NeedFileFormat(pdf16);
  // the font programs known so far, before the version is written
  for i := 0 to fFontList.Count - 1 do
    if TPdfFont(fFontList.List[i]).fTrueTypeFontsIndex <> 0 then
      CheckFontProgram(TPdfFontTrueType(fFontList.List[i]));
  fSaveStarted := true;
  // write all objects to specified stream
  if ForceModDate = 0 then
    fInfo.ModDate := NowUtc
  else
    fInfo.ModDate := ForceModDate;
  fRoot.SaveOpenAction;
  // some PDF/A-1 requirements
  if fPdfA <> pdfaNone then
  begin
    fMetaData.Writer.Add(
      XPACKET_BEGIN +
      '<x:xmpmeta xmlns:x="adobe:ns:meta/" x:xmptk="mormot.ui.pdf">' +
      '<rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">' +
      '<rdf:Description rdf:about="" xmlns:xmp="http://ns.adobe.com/xap/1.0/">' +
      '<xmp:CreateDate>').
      AddIso8601(Info.CreationDate).
      Add('Z</xmp:CreateDate><xmp:ModifyDate>').
      AddIso8601(Info.ModDate).
      Add('Z</xmp:ModifyDate><xmp:CreatorTool>').
      Add(XmpTextUtf8(Info.Data.PdfTextUtf8ValueByName('Creator'))).
      Add('</xmp:CreatorTool></rdf:Description>' +
      '<rdf:Description rdf:about="" xmlns:dc="http://purl.org/dc/elements/1.1/">' +
      '<dc:title><rdf:Alt><rdf:li xml:lang="x-default">').
      Add(XmpTextUtf8(Info.Data.PdfTextUtf8ValueByName('Title'))).
      Add('</rdf:li></rdf:Alt></dc:title>' +
      '<dc:creator><rdf:Seq><rdf:li xml:lang="x-default">').
      Add(XmpTextUtf8(Info.Data.PdfTextUtf8ValueByName('Author'))).
      Add('</rdf:li></rdf:Seq></dc:creator>' +
      '<dc:description><rdf:Alt><rdf:li xml:lang="x-default">').
      Add(XmpTextUtf8(Info.Data.PdfTextUtf8ValueByName('Subject'))).
      Add('</rdf:li></rdf:Alt></dc:description>' +
      '</rdf:Description>').
      Add(Info.CustomMetadata).
      Add('<rdf:Description rdf:about="" xmlns:pdf="http://ns.adobe.com/pdf/1.3/">' +
      '<pdf:Keywords>').
      Add(XmpTextUtf8(Info.Data.PdfTextUtf8ValueByName('Keywords'))).
      Add('</pdf:Keywords>' +
      '<pdf:Producer>' + PDF_PRODUCER + '</pdf:Producer></rdf:Description>' +
      '<rdf:Description rdf:about="" xmlns:pdfaid="http://www.aiim.org/pdfa/ns/id/">' +
      '<pdfaid:part>').
      Add(PDFA_APART[fPdfA]).
      Add('</pdfaid:part><pdfaid:conformance>').
      Add(PDFA_CONFORMANCE[fPdfA]).
      Add('</pdfaid:conformance></rdf:Description>');
    ext := fPdfAMetadaExtension;
    if fTagged then
    begin
      fMetaData.Writer.Add(
        '<rdf:Description rdf:about="" xmlns:pdfuaid="http://www.aiim.org/pdfua/ns/id/">' +
        '<pdfuaid:part>1</pdfuaid:part></rdf:Description>');
      // describe pdfuaid in the caller's list of extension schemas, if there
      // is one (as PdfMetadataFacturX writes): a second pdfaExtension:schemas
      // property on the same resource would not be valid XMP
      i := PosEx(XMP_PDFA_EXTENSION_BAG, ext);
      if i > 0 then
        Insert(XMP_PDFUAID_SCHEMA, ext, i + length(XMP_PDFA_EXTENSION_BAG))
      else
        ext := ext + '<rdf:Description rdf:about="" ' + XMP_PDFA_EXTENSION_NS +
          '>' + XMP_PDFA_EXTENSION_BAG + XMP_PDFUAID_SCHEMA +
          '</rdf:Bag></pdfaExtension:schemas></rdf:Description>';
    end;
    fMetaData.Writer.
      Add(ext).
      Add('</rdf:RDF></x:xmpmeta><?xpacket end="w"?>');
  end;
  // write beginning of the content
  fSaveToStreamWriter := TPdfWrite.Create(self, AStream);
  fHeaderFileFormat := fFileFormat; // FileFormat may still be changed
  fSaveToStreamWriter.Add('%PDF-1.').Add(PDF_HEADER[fFileformat]).Add(#10);
  if fFileFormat > pdf13 then
    fSaveToStreamWriter.Add(@PDFA_MARKER, SizeOf(PDFA_MARKER));
end;

procedure TPdfDocument.WriteTaggedMetadata;
begin
  // PDF/UA-1 5 (pdfuaid:part) and 7.1 (dc:title) - PDF/A writes its own packet
  // in SaveToStreamDirectBegin, extended with pdfuaid there
  if not fTagged or
     (fPdfA <> pdfaNone) or
     (fMetaData = nil) or
     (fMetaData.Writer.Position <> 0) then
    exit;
  fMetaData.Writer.Add(
    XPACKET_BEGIN +
    '<x:xmpmeta xmlns:x="adobe:ns:meta/" x:xmptk="mormot.ui.pdf">' +
    '<rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">' +
    '<rdf:Description rdf:about="" xmlns:xmp="http://ns.adobe.com/xap/1.0/">' +
    '<xmp:CreateDate>').AddIso8601(Info.CreationDate).
    Add('Z</xmp:CreateDate><xmp:ModifyDate>').AddIso8601(Info.ModDate).
    Add('Z</xmp:ModifyDate><xmp:CreatorTool>').
    Add(XmpTextUtf8(Info.Data.PdfTextUtf8ValueByName('Creator'))).
    Add('</xmp:CreatorTool></rdf:Description>' +
    '<rdf:Description rdf:about="" xmlns:dc="http://purl.org/dc/elements/1.1/">' +
    '<dc:title><rdf:Alt><rdf:li xml:lang="x-default">').
    Add(XmpTextUtf8(Info.Data.PdfTextUtf8ValueByName('Title'))).
    Add('</rdf:li></rdf:Alt></dc:title>' +
    '<dc:creator><rdf:Seq><rdf:li>').
    Add(XmpTextUtf8(Info.Data.PdfTextUtf8ValueByName('Author'))).
    Add('</rdf:li></rdf:Seq></dc:creator></rdf:Description>' +
    '<rdf:Description rdf:about="" xmlns:pdf="http://ns.adobe.com/pdf/1.3/">' +
    '<pdf:Producer>' + PDF_PRODUCER + '</pdf:Producer></rdf:Description>' +
    '<rdf:Description rdf:about="" xmlns:pdfuaid="http://www.aiim.org/pdfua/ns/id/">' +
    '<pdfuaid:part>1</pdfuaid:part></rdf:Description>' +
    '</rdf:RDF></x:xmpmeta><?xpacket end="w"?>');
end;

procedure TPdfDocument.SaveToStreamDirectPageFlush(FlushCurrentPageNow: boolean);
var
  i: integer;
  e: TPdfXrefEntry;
begin
  if (self = nil) or
     (fSaveToStreamWriter = nil) or
     (fCanvas.fPage = nil) then
    raise EPdfInvalidOperation.Create('SaveToStreamDirectPageFlush');
  if FlushCurrentPageNow then
    fCanvas.fPage.fSaveAtTheEnd := false;
  for i := 1 to fXRef.ItemCount - 1 do  // ignore fXRef[0] = root PDF_FREE_ENTRY
  begin
    e := fXRef.Items[i];
    if (e.ByteOffset <= 0) and
       not e.Value.fSaveAtTheEnd then
    begin
      e.fByteOffset := fSaveToStreamWriter.Position;
      e.Value.WriteValueTo(fSaveToStreamWriter);
    end;
  end;
end;

procedure TPdfDocument.SaveToStreamDirectEnd;
var
  i: PtrInt;
  fnt: TPdfFontTrueType;
  e: TPdfXrefEntry;
  xrefstream: boolean;
begin
  if (self = nil) or
     (fSaveToStreamWriter = nil) then
    raise EPdfInvalidOperation.Create('SaveToStreamDirectEnd');
  try
    // saving outline tree
    if UseOutlines then
      fOutlineRoot.Save;
    // update font details after all the pages are drawn
    PrepareFontSubsets;
    for i := 0 to fFontList.Count - 1 do
    begin
      fnt := fFontList.List[i];
      if fnt.fTrueTypeFontsIndex <> 0 then
        fnt.PrepareForSaving;
    end;
    fFontSubsets := nil;
    // serialize Tagged PDF structure tree before writing pending objects
    if fTagged and (fStructTree <> nil) then
    begin
      CheckStructClosed; // streamed: pages are drawn after the begin
      SerializeStructTree;
      WriteTaggedMetadata;
    end;
    // write pending objects - the cross-reference as the header allows:
    // FileFormat may have been raised after it; PDF/A-1 forbids an xref
    // stream (6.1.4), and with it object streams, whatever the header
    xrefstream := (fHeaderFileFormat >= pdf15) and
                  not (fPdfA in [pdfa1A, pdfa1B]);
    if xrefstream then
      fTrailer.ToCrossReference(self);
    for i := 1 to fXRef.ItemCount - 1 do
    begin
      e := fXRef.Items[i];
      if (e.fByteOffset <= 0) and
         (e.Value <> fTrailer.fCrossReference) then
      begin
        e.fByteOffset := fSaveToStreamWriter.Position;
        e.Value.WriteValueTo(fSaveToStreamWriter);
      end;
    end;
    fTrailer.XrefAddress := fSaveToStreamWriter.Position;
    if Assigned(fTrailer.fCrossReference) and
      (fTrailer.fCrossReference.ObjectNumber > 0) then
      fXRef.Items[fTrailer.fCrossReference.ObjectNumber].fByteOffset := fTrailer.XrefAddress;
    if not xrefstream then
      fXRef.WriteTo(fSaveToStreamWriter);
    fTrailer.Attributes.PdfNumberByName('Size').Value := fXRef.ItemCount;
    fTrailer.WriteTo(fSaveToStreamWriter);
    fSaveToStreamWriter.Save; // flush TPdfWrite buffer into AStream
  finally
    FreeAndNil(fSaveToStreamWriter);
  end;
end;

{ TPdfStructElement - internal tagged PDF helper (not a PDF object) }

type
  TPdfStructElement = class
  public
    Role: TPdfStructRole;
    /// page index the element starts on, written as /Pg
    PageIndex: integer;
    /// marked-content identifiers owned by this leaf, none for a container
    // - a logical block interrupted by a page break owns one MCID per page,
    // which ISO 32000-1 14.7.4.3 allows as long as each MCR names its /Pg
    MCIDs: TIntegerDynArray;
    /// page index of each MCIDs[] entry
    MCIDPages: TIntegerDynArray;
    /// number of used MCIDs[]/MCIDPages[] entries
    MCIDCount: integer;
    /// document-order rank of each MCIDs[] entry, against KidSeqs[]
    MCIDSeqs: TIntegerDynArray;
    /// owning element, nil for a top-level element below the Document root
    Parent: TPdfStructElement;
    /// child elements, in document order
    Kids: TSynList;
    /// document-order rank of each Kids[] entry, against MCIDSeqs[]
    // - an element may own both regions and kids, e.g. a P whose plain runs
    // are its own regions and whose styled runs are Span kids,
    // and /K must then list both in reading order
    KidSeqs: TIntegerDynArray;
    /// source of the MCIDSeqs[]/KidSeqs[] ranks
    SeqNext: integer;
    /// true while one of this element's marked-content regions is open
    RegionOpen: boolean;
    /// alternative text, written as /Alt on the element (PDF/UA needs it on a
    // Figure); the marked-content region carries its own copy
    AltText: RawUtf8;
    /// link annotations created while this Link element was open, written
    // as /OBJR kids; their page index and document-order rank alongside
    Annots: array of TPdfDictionary;
    AnnotPages: TIntegerDynArray;
    AnnotSeqs: TIntegerDynArray;
    AnnotCount: integer;
    /// indirect dictionary, assigned in SerializeStructTree
    Dic: TPdfDictionary;
    /// true once BBox* hold the extent of what was drawn inside a Figure or
    // a Table
    HasBBox: boolean;
    /// extent of a Figure or Table in PDF user space, written as its /BBox
    // layout attribute (ISO 32000-1 Table 344; PDF/UA-1 7.3, PAC: "Figure
    // element ... with no bounding box")
    BBoxLeft, BBoxBottom, BBoxRight, BBoxTop: single;
    /// the page BBox* were drawn on; -2 once drawing went on another page
    BBoxPage: integer;
    destructor Destroy; override;
    procedure AddKid(aKid: TPdfStructElement);
    procedure AddMCID(aMCID, aPageIndex: integer);
    procedure AddAnnot(aAnnot: TPdfDictionary; aPageIndex: integer);
    procedure ExtendBBox(x1, y1, x2, y2: single; aPage: integer);
  end;

const
  PDF_STRUCT_ROLE: array[TPdfStructRole] of RawUtf8 = (
    'Document', 'H1', 'H2', 'H3', 'H4', 'H5', 'H6', 'P', 'Span',
    'Figure',
    'Table', 'TR', 'TH', 'TD',
    'L', 'LI', 'Lbl', 'LBody',
    'THead', 'TBody', 'TFoot',
    'TH',
    'Link');

  /// roles which only group other elements: they own no marked-content region
  // - a container must not emit BDC/EMC, otherwise the MCID sequence would
  // contain regions without any content
  PDF_STRUCT_CONTAINER: array[TPdfStructRole] of boolean = (
    true,                                     // Document
    false, false, false, false, false, false, // H1..H6
    false, false,                             // P, Span
    false,                                    // Figure
    true, true, false, false,                 // Table, TR, TH, TD
    true, true, false, false,                 // L, LI, Lbl, LBody
    true, true, true,                         // THead, TBody, TFoot
    false,                                    // TH (psrTHRow)
    false);                                   // Link

destructor TPdfStructElement.Destroy;
begin
  Kids.Free;
  inherited Destroy;
end;

procedure TPdfStructElement.AddKid(aKid: TPdfStructElement);
begin
  if Kids = nil then
    Kids := TSynList.Create;
  Kids.Add(aKid);
  if Kids.Count > length(KidSeqs) then
    SetLength(KidSeqs, Kids.Count + 8);
  KidSeqs[Kids.Count - 1] := SeqNext;
  inc(SeqNext);
  aKid.Parent := self;
end;

procedure TPdfStructElement.ExtendBBox(x1, y1, x2, y2: single; aPage: integer);
var
  tmp: single;
begin
  if x1 > x2 then
  begin
    tmp := x1;
    x1 := x2;
    x2 := tmp;
  end;
  if y1 > y2 then
  begin
    tmp := y1;
    y1 := y2;
    y2 := tmp;
  end;
  if not HasBBox then
  begin
    HasBBox := true;
    BBoxPage := aPage;
    BBoxLeft := x1;
    BBoxBottom := y1;
    BBoxRight := x2;
    BBoxTop := y2;
    exit;
  end;
  if aPage <> BBoxPage then
    BBoxPage := -2; // a box of two pages' coordinates means nothing
  if x1 < BBoxLeft then
    BBoxLeft := x1;
  if y1 < BBoxBottom then
    BBoxBottom := y1;
  if x2 > BBoxRight then
    BBoxRight := x2;
  if y2 > BBoxTop then
    BBoxTop := y2;
end;

procedure TPdfStructElement.AddMCID(aMCID, aPageIndex: integer);
begin
  if MCIDCount = length(MCIDs) then
  begin
    SetLength(MCIDs, MCIDCount + 8);
    SetLength(MCIDPages, MCIDCount + 8);
    SetLength(MCIDSeqs, MCIDCount + 8);
  end;
  MCIDs[MCIDCount] := aMCID;
  MCIDPages[MCIDCount] := aPageIndex;
  MCIDSeqs[MCIDCount] := SeqNext;
  inc(SeqNext);
  inc(MCIDCount);
end;

procedure TPdfStructElement.AddAnnot(aAnnot: TPdfDictionary;
  aPageIndex: integer);
begin
  if AnnotCount = length(Annots) then
  begin
    SetLength(Annots, AnnotCount + 4);
    SetLength(AnnotPages, AnnotCount + 4);
    SetLength(AnnotSeqs, AnnotCount + 4);
  end;
  Annots[AnnotCount] := aAnnot;
  AnnotPages[AnnotCount] := aPageIndex;
  AnnotSeqs[AnnotCount] := SeqNext;
  inc(SeqNext);
  inc(AnnotCount);
end;

procedure TPdfDocument.AttachAnnotToLink(aAnnot: TPdfDictionary;
  aPageIndex: integer);
var
  top: TPdfStructElement;
begin
  if fStructStack.Count = 0 then
    exit;
  top := TPdfStructElement(fStructStack.List[fStructStack.Count - 1]);
  if top.Role = psrLink then
    top.AddAnnot(aAnnot, aPageIndex);
end;

procedure TPdfDocument.SerializeStructTree;
type
  TStructElemDynArray = array of TPdfStructElement;
var
  i, j, pageIdx, maxPage, mcid, onePage, key: integer;
  elem: TPdfStructElement;
  docDic, parentTreeDic, attr: TPdfDictionary;
  kidsArr, numsArr, pageArr, mcrArr: TPdfArray;
  page: TPdfPage;
  owners: array of TStructElemDynArray;
  slots: TIntegerDynArray;

  // one /MCR dict for MCIDs[aIndex] - /Pg is written when the region sits on
  // another page than the element itself (a block split by a page break)
  function NewMCR(aElem: TPdfStructElement; aIndex: integer): TPdfDictionary;
  var
    pg: integer;
  begin
    result := TPdfDictionary.Create(fXRef);
    result.AddItem('Type', 'MCR');
    pg := aElem.MCIDPages[aIndex];
    if (pg <> aElem.PageIndex) and
       (cardinal(pg) < cardinal(fRawPages.Count)) then
      result.AddItem('Pg', TPdfPage(fRawPages.List[pg]));
    result.AddItem('MCID', aElem.MCIDs[aIndex]);
  end;

  function FigureOnOnePage(aElem: TPdfStructElement): boolean;
  var
    m: integer;
  begin
    result := false;
    for m := 0 to aElem.MCIDCount - 1 do
      if aElem.MCIDPages[m] <> aElem.PageIndex then
        exit;
    result := true;
  end;

  // a container has no regions of its own: its descendants' decide
  function TreeOnOnePage(aElem: TPdfStructElement; var aPage: integer): boolean;
  var
    m: integer;
  begin
    result := false;
    for m := 0 to aElem.MCIDCount - 1 do
      if aPage < 0 then
        aPage := aElem.MCIDPages[m]
      else if aElem.MCIDPages[m] <> aPage then
        exit;
    if aElem.Kids <> nil then
      for m := 0 to aElem.Kids.Count - 1 do
        if not TreeOnOnePage(TPdfStructElement(aElem.Kids.List[m]), aPage) then
          exit;
    result := true;
  end;

  // the /OBJR dict for Annots[aIndex]: a link annotation as a kid of its
  // Link element (PDF/UA-1 7.18.5)
  function NewOBJR(aElem: TPdfStructElement; aIndex: integer): TPdfDictionary;
  var
    pg: integer;
  begin
    result := TPdfDictionary.Create(fXRef);
    result.AddItem('Type', 'OBJR');
    pg := aElem.AnnotPages[aIndex];
    if cardinal(pg) < cardinal(fRawPages.Count) then
      result.AddItem('Pg', TPdfPage(fRawPages.List[pg]));
    result.AddItem('Obj', aElem.Annots[aIndex]);
  end;

  // /K of an element which has kids or annotations: kid references, own MCR
  // dicts and OBJR dicts merged in document order - a leaf with neither got
  // its MCR in Step 3 instead
  procedure WriteKids(aElem: TPdfStructElement);
  var
    k, m, a, kidCount, seqK, seqM, seqA: integer;
    arr: TPdfArray;
    kid: TPdfStructElement;
  begin
    if (aElem.Kids = nil) and
       (aElem.AnnotCount = 0) and
       not PDF_STRUCT_CONTAINER[aElem.Role] then
      exit;
    if aElem.Kids = nil then
      kidCount := 0
    else
      kidCount := aElem.Kids.Count;
    arr := TPdfArray.Create(fXRef);
    k := 0;
    m := 0;
    a := 0;
    while (k < kidCount) or
          (m < aElem.MCIDCount) or
          (a < aElem.AnnotCount) do
    begin
      seqK := MaxInt;
      seqM := MaxInt;
      seqA := MaxInt;
      if k < kidCount then
        seqK := aElem.KidSeqs[k];
      if m < aElem.MCIDCount then
        seqM := aElem.MCIDSeqs[m];
      if a < aElem.AnnotCount then
        seqA := aElem.AnnotSeqs[a];
      if (seqK < seqM) and
         (seqK < seqA) then
      begin
        kid := TPdfStructElement(aElem.Kids.List[k]);
        arr.AddNew(kid.Dic);
        WriteKids(kid);
        inc(k);
      end
      else if seqM < seqA then
      begin
        arr.AddNew(NewMCR(aElem, m));
        inc(m);
      end
      else
      begin
        arr.AddNew(NewOBJR(aElem, a));
        inc(a);
      end;
    end;
    aElem.Dic.AddItem('K', arr);
  end;

begin
  if (fStructElems = nil) or
     (fStructElems.Count = 0) then
  begin
    fStructTree.AddItem('K', TPdfArray.Create(fXRef));
    fStructTree.AddItem('ParentTreeNextKey', 0);
    exit;
  end;
  // Step 1: create an indirect PDF dictionary for each struct element
  for i := 0 to fStructElems.Count - 1 do
  begin
    elem := TPdfStructElement(fStructElems[i]);
    elem.Dic := TPdfDictionary.Create(fXRef);
    fXRef.AddObject(elem.Dic);
  end;
  // Step 2: create indirect Document root and ParentTree dictionaries
  docDic := TPdfDictionary.Create(fXRef);
  fXRef.AddObject(docDic);
  parentTreeDic := TPdfDictionary.Create(fXRef);
  fXRef.AddObject(parentTreeDic);
  // Step 3: fill each StructElem - /P points at the real parent, so the
  // nesting recorded by BeginStructContent survives into the tag tree
  for i := 0 to fStructElems.Count - 1 do
  begin
    elem := TPdfStructElement(fStructElems[i]);
    elem.Dic.AddItem('Type', 'StructElem');
    elem.Dic.AddItem('S', PDF_STRUCT_ROLE[elem.Role]);
    if elem.Parent = nil then
      elem.Dic.AddItem('P', docDic)
    else
      elem.Dic.AddItem('P', elem.Parent.Dic);
    if cardinal(elem.PageIndex) < cardinal(fRawPages.Count) then
    begin
      page := TPdfPage(fRawPages.List[elem.PageIndex]);
      elem.Dic.AddItem('Pg', page);
    end;
    // PDF/UA 7.3: a Figure without /Alt on its StructElem is an error, and a
    // screen reader never sees the copy inside the content stream
    if elem.AltText <> '' then
      elem.Dic.AddItemTextUtf8('Alt', elem.AltText);
    // PDF/UA-1 7.5: a header cell has to name the cells it heads (PAC: "no
    // associated subcells") - psrTH heads its column,
    // psrTHRow its row, e.g. the label of a totals line
    onePage := elem.PageIndex;
    if elem.Role = psrTH then
      elem.Dic.AddItem('A', TPdfRawText.Create('<</O/Table/Scope/Column>>'))
    else if elem.Role = psrTHRow then
      elem.Dic.AddItem('A', TPdfRawText.Create('<</O/Table/Scope/Row>>'))
    // a Figure or Table on one page needs its bounding box (ISO 32000-1
    // Table 344; PDF/UA-1 7.3, PAC: "Figure element on a single page with
    // no bounding box")
    else if elem.HasBBox and
            (((elem.Role = psrFigure) and
              FigureOnOnePage(elem)) or
             ((elem.Role = psrTable) and
              (elem.BBoxPage = elem.PageIndex) and
              TreeOnOnePage(elem, onePage))) then
    begin
      attr := TPdfDictionary.Create(fXRef);
      attr.AddItem('O', 'Layout');
      attr.AddItem('BBox', TPdfArray.CreateReals(fXRef, [elem.BBoxLeft,
        elem.BBoxBottom, elem.BBoxRight, elem.BBoxTop]));
      elem.Dic.AddItem('A', attr);
    end;
    if (not PDF_STRUCT_CONTAINER[elem.Role]) and
       (elem.Kids = nil) and
       (elem.AnnotCount = 0) then
      if elem.MCIDCount = 1 then
        // a single region: /K is the MCR dict itself
        elem.Dic.AddItem('K', NewMCR(elem, 0))
      else if elem.MCIDCount > 1 then
      begin
        // one logical block, several regions (page break): /K is an MCR array
        mcrArr := TPdfArray.Create(fXRef);
        for j := 0 to elem.MCIDCount - 1 do
          mcrArr.AddNew(NewMCR(elem, j));
        elem.Dic.AddItem('K', mcrArr);
      end;
  end;
  // Step 4: /K of the Document root = the top-level elements, in order
  kidsArr := TPdfArray.Create(fXRef);
  for i := 0 to fStructElems.Count - 1 do
  begin
    elem := TPdfStructElement(fStructElems[i]);
    if elem.Parent = nil then
    begin
      kidsArr.AddNew(elem.Dic);
      WriteKids(elem);
    end;
  end;
  docDic.AddItem('Type', 'StructElem');
  docDic.AddItem('S', 'Document');
  docDic.AddItem('P', fStructTree);
  docDic.AddItem('K', kidsArr);
  // Step 5: build ParentTree /Nums (pageIdx -> array indexed by MCID)
  // - only leaves own MCIDs, so the array index equals the MCID
  // - an element continued after a page break appears in both pages' arrays
  maxPage := 0;
  for i := 0 to fStructElems.Count - 1 do
  begin
    elem := TPdfStructElement(fStructElems[i]);
    if elem.PageIndex > maxPage then
      maxPage := elem.PageIndex;
    for j := 0 to elem.MCIDCount - 1 do
      if elem.MCIDPages[j] > maxPage then
        maxPage := elem.MCIDPages[j];
  end;
  // two passes over the elements, not a search per (page, MCID) slot, which
  // is quadratic; the first element in creation order owns a slot, as that
  // search found it
  SetLength(slots, maxPage + 1); // the slots of each page: its highest MCID + 1
  for i := 0 to fStructElems.Count - 1 do
  begin
    elem := TPdfStructElement(fStructElems[i]);
    for j := 0 to elem.MCIDCount - 1 do
    begin
      pageIdx := elem.MCIDPages[j];
      if (pageIdx >= 0) and
         (elem.MCIDs[j] >= slots[pageIdx]) then
        slots[pageIdx] := elem.MCIDs[j] + 1;
    end;
  end;
  SetLength(owners, maxPage + 1);
  for pageIdx := 0 to maxPage do
    SetLength(owners[pageIdx], slots[pageIdx]); // nil slots
  for i := 0 to fStructElems.Count - 1 do
  begin
    elem := TPdfStructElement(fStructElems[i]);
    for j := 0 to elem.MCIDCount - 1 do
    begin
      pageIdx := elem.MCIDPages[j];
      mcid := elem.MCIDs[j];
      if (pageIdx >= 0) and
         (mcid >= 0) and
         (owners[pageIdx][mcid] = nil) then
        owners[pageIdx][mcid] := elem;
    end;
  end;
  numsArr := TPdfArray.Create(fXRef);
  for pageIdx := 0 to maxPage do
  begin
    if owners[pageIdx] = nil then
      continue;
    pageArr := TPdfArray.Create(fXRef);
    for mcid := 0 to length(owners[pageIdx]) - 1 do
      if owners[pageIdx][mcid] <> nil then
        pageArr.AddNew(owners[pageIdx][mcid].Dic)
      else
        pageArr.AddNew(TPdfNull.Create);
    numsArr.AddNew(TPdfNumber.Create(pageIdx));
    numsArr.AddNew(pageArr);
  end;
  // each link annotation gets a key of its own after those of the pages,
  // which every page holds, content or not: /StructParent on the annotation,
  // its Link element in the tree (PDF/UA-1 7.18.5, ISO 32000-1 14.7.4.4)
  key := fRawPages.Count;
  if key <= maxPage then
    key := maxPage + 1;
  for i := 0 to fStructElems.Count - 1 do
  begin
    elem := TPdfStructElement(fStructElems[i]);
    for j := 0 to elem.AnnotCount - 1 do
    begin
      elem.Annots[j].AddItem('StructParent', key);
      numsArr.AddNew(TPdfNumber.Create(key));
      numsArr.AddNew(elem.Dic);
      inc(key);
    end;
  end;
  parentTreeDic.AddItem('Nums', numsArr);
  // Step 6: fill StructTreeRoot with K, ParentTree, ParentTreeNextKey
  fStructTree.AddItem('K', docDic);
  fStructTree.AddItem('ParentTree', parentTreeDic);
  if key > maxPage + 1 then
    fStructTree.AddItem('ParentTreeNextKey', key)
  else
    fStructTree.AddItem('ParentTreeNextKey', maxPage + 1);
end;

procedure TPdfDocument.RegisterFont(aFont: TPdfFont);
begin
  // fonts are not registered as xref, but registered in FontList[]
  aFont.FShortCut := 'F' + UInt32ToPdfString(fFontList.Count);
  aFont.Data.AddItem('Name', aFont.FShortCut);
  fFontList.Add(aFont);
end;

function TPdfDocument.GetRegisteredNotTrueTypeFont(
  const APdfFontName: PdfString): TPdfFont;
var
  i: PtrInt;
begin
  // if specified standard font exists in fontlist, returns it
  for i := 0 to fFontList.Count - 1 do
  begin
    result := TPdfFont(fFontList.List[i]);
    if (result.FTrueTypeFontsIndex = 0) and
       (result.Name = APdfFontName) then
      exit;
  end;
  result := nil;
end;

function TPdfDocument.GetRegisteredTrueTypeFont(AFontIndex: integer;
  AStyle: TPdfFontStyles; ACharSet: byte): TPdfFont;
var
  i: PtrInt;
begin
  // if specified font exists in fontlist, returns the WinAnsi version
  if AFontIndex >= 0 then
    for i := 0 to fFontList.Count - 1 do
    begin
      result := TPdfFont(fFontList.List[i]);
      if (result.FTrueTypeFontsIndex = AFontIndex) and
         not TPdfFontTrueType(result).Unicode and
         (TPdfFontTrueType(result).Style = AStyle) and
         (TPdfFontTrueType(result).fLogFont.CharSet = ACharSet) then
        exit;
    end;
  result := nil;
end;

function TPdfDocument.GetTrueTypeFontIndex(const AName: RawUtf8): integer;
var
  names: IFontNameResolver;
  listed: RawUtf8;
begin
  if AName = '' then
  begin
    result := -1; // not the empty cache
    exit;
  end;
  if StrIEqual(pointer(fTrueTypeFontLastName), pointer(AName)) then
  begin
    result := fTrueTypeFontLastIndex; // simple but efficient cache
    exit;
  end;
  result := FastFindPUtf8CharSorted(
    pointer(fTrueTypeFonts), high(fTrueTypeFonts), pointer(AName), @StrIComp);
  if (result < 0) and
     Supports(FontEnumerator, IFontNameResolver, names) then
  begin
    // one name is listed per font, in the language of the system
    listed := names.ListedFontName(AName);
    if listed <> '' then
      result := FastFindPUtf8CharSorted(pointer(fTrueTypeFonts),
        high(fTrueTypeFonts), pointer(listed), @StrIComp);
  end;
  if result >= 0 then
  begin
    fTrueTypeFontLastName := AName;
    fTrueTypeFontLastIndex := result;
  end;
end;

function TPdfDocument.GetOrCreateFontFile2(const aTtf: PdfString;
  const aSubtype: PdfString): TPdfStream;
var
  i, n: PtrInt;
  h: cardinal;
begin
  h := crc32c(0, pointer(aTtf), length(aTtf));
  for i := 0 to high(fFontFile2) do
    if (fFontFile2[i].Hash = h) and
       (fFontFile2[i].Subtype = aSubtype) and
       (fFontFile2[i].Data = aTtf) then // crc32c is only a pre-filter: compare the bytes
    begin
      result := fFontFile2[i].Stream; // already embedded by another style or instance
      exit;
    end;
  result := TPdfStream.Create(self);
  result.Writer.Add(aTtf);
  if aSubtype <> '' then
    // /Length1 is the length of the uncompressed glyf-flavoured file, and has
    // no meaning for CFF: 9.9 asks for /Subtype instead
    result.fAttributes.AddItem('Subtype', aSubtype)
  else
    result.fAttributes.AddItem('Length1', length(aTtf));
  n := length(fFontFile2);
  SetLength(fFontFile2, n + 1);
  fFontFile2[n].Hash := h;
  fFontFile2[n].Subtype := aSubtype;
  fFontFile2[n].Data := aTtf;
  fFontFile2[n].Stream := result;
end;

// deterministic 'ABCDEF+' tag, so that identical input gives identical output
function SubsetTag(const aSubset: PdfString): PdfString;
var
  c: cardinal;
  i: PtrInt;
begin
  c := crc32c(0, pointer(aSubset), length(aSubset));
  SetLength(result, 7);
  for i := 1 to 6 do
  begin
    result[i] := AnsiChar(ord('A') + c mod 26);
    c := c div 26;
  end;
  result[7] := '+';
end;

// true if the subset of a CID-keyed face keeps each used glyph with the CID
// the face gives it: the content codes were written with the CIDs of the face
function PdfSubsetKeepsCids(const Subset: RawByteString;
  const Face: TPdfCffInfo; const Glyphs: TIntegerDynArray): boolean;
var
  cff: RawByteString;
  sub: TPdfCffInfo;
  i, g: PtrInt;
begin
  cff := SfntTableOf(Subset, 'CFF ');
  result := (PdfCffParse(pointer(cff), length(cff), sub) = pcCidKeyed) and
            (sub.Registry = Face.Registry) and
            (sub.Ordering = Face.Ordering) and
            (sub.Supplement = Face.Supplement);
  if result then
    for i := 0 to high(Glyphs) do
    begin
      g := Glyphs[i];
      if (g < Face.GlyphCount) and // else GlyphCode() wrote .notdef
         ((g >= sub.GlyphCount) or
          (sub.Cid[g] <> Face.Cid[g])) then
      begin
        result := false;
        exit;
      end;
    end;
end;

function TPdfDocument.NotdefRefusedBy: RawUtf8;
begin
  // ISO 19005-2 6.2.11.8 and ISO 14289-1 7.21.8: no reference to .notdef
  if fPdfA <> pdfaNone then
    result := 'PDF/A'
  else if fTagged then
    result := 'PDF/UA'
  else
    result := '';
end;

function TPdfDocument.FontEmbedded(aFontIndex: integer): boolean;
begin
  // PDF/UA (Tagged) needs every font embedded, as PDF/A does: EmbeddedTtf
  // or EmbeddedTtfIgnore set after Tagged must not undo it
  result := (fPdfA <> pdfaNone) or
            fTagged or
            (EmbeddedTtf and
             not FontIgnored(aFontIndex));
end;

function TPdfDocument.FontIgnored(aFontIndex: integer): boolean;
begin
  result := (fEmbeddedTtfIgnore <> nil) and
            (fEmbeddedTtfIgnore.IndexOf(fTrueTypeFonts[aFontIndex]) >= 0);
end;

procedure TPdfDocument.CheckFontProgram(aFont: TPdfFontTrueType);
begin
  // before fSaveStarted: the caller may undo it and save again
  aFont.CheckEmbeddingKept;
  // a CFF face without CIDs (name-keyed, or one the reader refused) is
  // embedded as an OpenType font file (ISO 32000-1 table 126: PDF 1.6)
  if aFont.Unicode or
     (aFont.GetCff in [pcNone, pcCidKeyed]) or
     not aFont.IsEmbedded then
    exit;
  if fPdfA in [pdfa1A, pdfa1B] then
    raise EPdfInvalidOperation.CreateUtf8('PDF/A-1 cannot embed %: a CFF ' +
      'face without CIDs needs an OpenType font file (PDF 1.6)', [aFont.Name]);
  NeedFileFormat(pdf16);
end;

procedure TPdfDocument.PrepareFontSubsets;
var
  i, j: PtrInt;
  fnt: TPdfFontTrueType;
  face: PdfString;
  h: cardinal;
  ok: boolean;
  sub: PPdfFontSubset;
begin
  fFontSubsets := nil;
  for i := 0 to fFontList.Count - 1 do
  begin
    fnt := fFontList.List[i];
    if fnt.fTrueTypeFontsIndex <> 0 then // not a TPdfFontTrueType otherwise
      fnt.fSubsetIndex := 0;
  end;
  // PDF/A-1 (6.3.5) requires a /CIDSet for every subset CIDFont, which this
  // engine does not write: such documents keep embedding the whole face
  if not PdfCanSubsetRetainingGids or
     fEmbeddedWholeTtf or
     (fPdfA in [pdfa1A, pdfa1B]) then
    exit;
  // 1. group the WinAnsi fonts by face, and merge their used glyphs
  for i := 0 to fFontList.Count - 1 do
  begin
    fnt := TPdfFontTrueType(fFontList.List[i]);
    if (fnt.fTrueTypeFontsIndex = 0) or
       fnt.Unicode or // its used glyphs are tracked by its WinAnsi peer
       not fnt.IsEmbedded or
       // a symbolic font reaches its glyphs through the (3,0) cmap, which
       // not every subsetter keeps (hb-subset drops them): the whole face
       (fnt.IsSymbolic and not FontSubsetter.SupportsSymbolic) or
       not fnt.GetFaceData(face) then
      continue;
    h := crc32c(0, pointer(face), length(face));
    j := 0;
    while (j < length(fFontSubsets)) and
          ((fFontSubsets[j].Hash <> h) or
           (fFontSubsets[j].Face <> face)) do
      inc(j);
    if j = length(fFontSubsets) then
    begin
      SetLength(fFontSubsets, j + 1);
      fFontSubsets[j].Hash := h;
      fFontSubsets[j].Face := face;
      fFontSubsets[j].Font := fnt; // any font of the face reaches it again
    end;
    fnt.AddToSubsetRequest(fFontSubsets[j].Request);
    fnt.fSubsetIndex := j + 1;
  end;
  // 2. subset each face once: all its fonts then share the same bytes, and
  // GetOrCreateFontFile2() still embeds them as a single stream
  for j := 0 to high(fFontSubsets) do
  begin
    sub := @fFontSubsets[j];
    ok := FontSubsetter.Subset(sub^.Face, sub^.Request,
      TPdfFontTrueType(sub^.Font).fFace.Handle, sub^.Subset);
    // a subset of a CID-keyed face has to keep its CIDs: the content
    // was written with them
    if ok and
       (TPdfFontTrueType(sub^.Font).GetCff = pcCidKeyed) and
       not PdfSubsetKeepsCids(sub^.Subset, TPdfFontTrueType(sub^.Font).fCff,
         sub^.Request.Glyphs) then
      ok := false;
    if ok then
      sub^.Tag := SubsetTag(sub^.Subset)
    else
      sub^.Subset := ''; // e.g. a face hb-subset refuses: embed the whole one
    sub^.Face := '';
  end;
end;

{$ifdef OSWINDOWS}
function CompareLogFontW(const L1: TFontRequest; const L2: TLogFontW): boolean;
  {$ifdef HASINLINE} inline;{$endif}
begin
  // the charset keys the font as in the other GetRegisteredTrueTypeFont
  if (L1.Weight <> L2.lfWeight) or
     (L1.Italic <> L2.lfItalic) or
     (L1.CharSet <> L2.lfCharSet) then
    // ignore lfHeight/lfUnderline/lfStrikeOut:
    // font size/underline/strike are internal to PDF graphics state
    result := false
  else
    result := (AnsiICompW(PWideChar(L1.FaceName), L2.lfFaceName) = 0);
end;

function TPdfDocument.GetRegisteredTrueTypeFont(const AFontLog: TLogFontW): TPdfFont;
var
  i: PtrInt;
begin
  // if specified font exists in fontlist, returns the WinAnsi version
  for i := 0 to fFontList.Count - 1 do
  begin
    result := TPdfFont(fFontList.List[i]);
    if (result.FTrueTypeFontsIndex <> 0) and
       not TPdfFontTrueType(result).Unicode and
       CompareLogFontW(TPdfFontTrueType(result).fLogFont, AFontLog) then
      exit;
  end;
  result := nil;
end;
{$endif OSWINDOWS}

procedure TPdfDocument.SetStandardFontsReplace(Value: boolean);
begin
  // Standard PDF fonts (14 base fonts) are charset-independent: the PDF spec
  // defines them regardless of locale/codepage. Don't block them for non-ANSI charsets.
  // PDF/A and PDF/UA forbid them unembedded (ISO 19005-3 6.2.11.4.1, ISO
  // 14289-1 7.21.4.1), whichever is set first
  fStandardFontsReplace := Value and
                           (fPdfA = pdfaNone) and
                           not fTagged;
end;

function TPdfDocument.GetEmbeddedTtfIgnore: TRawUtf8List;
begin
  if fEmbeddedTtfIgnore = nil then
    fEmbeddedTtfIgnore := TRawUtf8List.CreateEx([fCaseSensitive, fNoDuplicate]);
  result := fEmbeddedTtfIgnore;
end;

procedure TPdfDocument.SetDefaultPaperSize(Value: TPdfPaperSize);
const
  PAPERSIZE: array[TPdfPaperSize] of array[0..1] of integer = (
    (595, 842),    // psA4
    (419, 595),    // psA5
    (842, 1190),   // psA3
    (1190, 1683),  // psA2
    (1683, 2382),  // psA1
    (2382, 3369),  // psA0
    (612, 792),    // psLetter
    (612, 1008),   // psLegal
    (0, 0));       // psUserDefined
begin
  fDefaultPaperSize := Value;
  if Value <> psUserDefined then
  begin
    fDefaultPageWidth  := PAPERSIZE[Value, 0];
    fDefaultPageHeight := PAPERSIZE[Value, 1];
  end;
end;

procedure TPdfDocument.SetDefaultPageHeight(Value: cardinal);
begin
  fDefaultPageHeight := Value;
  fDefaultPaperSize  := psUserDefined;
end;

procedure TPdfDocument.SetDefaultPageWidth(Value: cardinal);
begin
  fDefaultPageWidth := Value;
  fDefaultPaperSize := psUserDefined;
end;

procedure TPdfDocument.SetScreenLogPixels(Value: integer);
begin
  if Value <= 0 then
    EPdfInvalidValue.RaiseUtf8('TPdfDocument.ScreenLogPixels := %', [Value]);
  fScreenLogPixels := Value;
  if fCanvas = nil then
    exit;
  // the factors TPdfCanvas.Create took from it
  fCanvas.fFactor := 72 / Value;
  fCanvas.fFactorX := fCanvas.fFactor;
  fCanvas.fFactorY := fCanvas.fFactor;
end;

function TPdfDocument.GetDefaultPageLandscape: boolean;
begin
  result := fDefaultPageWidth > fDefaultPageHeight;
end;

procedure TPdfDocument.SetDefaultPageLandscape(Value: boolean);
var
  tmp: integer;
begin
  if Value <> DefaultPageLandscape then
  begin
    tmp := fDefaultPageHeight;
    fDefaultPageHeight := fDefaultPageWidth;
    fDefaultPageWidth := tmp;
  end;
end;

{$ifdef USE_METAFILE}
function TPdfDocument.EmfDC: HDC;
begin
  if fEmfDC = 0 then
    fEmfDC := CreateCompatibleDC(0);
  result := fEmfDC;
end;
{$endif USE_METAFILE}

function TrueTypeFontName(const aFontName: RawUtf8; AStyle: TPdfFontStyles): PdfString;
var
  i: PtrInt;
  name: RawUtf8;
begin // from PDF 1.3 #5.5.2
  // a copy marked UTF-8, whatever the code page of aFontName: FPC 3.2.2 on
  // Win32 drops an operand of 65535 from a + of mixed code pages
  FastSetString(name, pointer(aFontName), length(aFontName));
  result := name;
  for i := length(result) downto 1 do
    if (result[i] <= ' ') or
       (result[i] >= #127) then
      Delete(result, i, 1); // spaces and not ASCII chars are removed
  if not IsAnsiCompatible(aFontName) then // unique non-void font name
    // crc32c, not DefaultHasher: the same name on every CPU and in every run
    result := result + PdfString(CardinalToHexLower(crc32c(
      0, pointer(aFontName), length(aFontName))));
  if pfsItalic in AStyle then
    if pfsBold in AStyle then
      result := result + ',BoldItalic'
    else
      result := result + ',Italic'
  else if pfsBold in AStyle then
    result := result + ',Bold';
end;

function TPdfDocument.TtfFontPostcriptName(aFontIndex: integer;
  AStyle: TPdfFontStyles; AFont: TPdfFontTrueType): PdfString;
// see http://www.microsoft.com/typography/OTSPEC/name.htm
const
  NAME_POSTCRIPT = 6;
var
  fName, fHead: TWordDynArray;
  name: ^TNameFmt4;
  head: ^TCmapHEAD;
  aFontName: RawUtf8;
  i, j, L, k: integer;
  size, swapped: cardinal;
  Rec: ^TNameRecord;
  PB: PByteArray;
  u: SynUnicode;

  // byte k of the table as the font file holds it
  function TableByte(k: cardinal): word;
  begin
    if k < swapped then
      k := k xor 1;
    result := PB[k];
  end;

begin
  aFontName := fTrueTypeFonts[aFontIndex];
  // the family name when the face has no English (3,1) PostScript name;
  // /BaseFont is that name otherwise, whatever the family (ISO 32000-1 9.6.3)
  result := TrueTypeFontName(aFontName, AStyle);
  if AFont = nil then
    exit;
  name := GetTtfData(AFont.fFace, 'name', fName, @size);
  if (name = nil) or
     (name^.format <> 0) then
    exit;
  Rec := @name^.FirstNameRecord;
  for i := 0 to name^.Count - 1 do
    if (Rec^.nameID = NAME_POSTCRIPT) and
       (Rec^.platformID = TTFCFP_MS_PLATFORMID) and
       (Rec^.encodingID = 1) and
       (Rec^.languageID = $409) then
    begin
      // GetTtfData() swapped every whole word, not a last odd byte: a
      // string at an odd offset is read byte by byte (big-endian)
      PB := pointer(name);
      swapped := size and not 1;
      k := name^.stringOffset + Rec^.offset;
      L := Rec^.length shr 1;
      if cardinal(k + L * 2) > size then
        exit;
      SetLength(u, L);
      for j := 0 to L - 1 do
        PWordArray(pointer(u))^[j] :=
          (TableByte(k + j * 2) shl 8) or TableByte(k + j * 2 + 1);
      RawUnicodeToUtf8(pointer(u), L, aFontName);
      // the name of a styled face names its style (MicrosoftYaHei-Bold):
      // a suffix only for a requested style the face lacks
      head := GetTtfData(AFont.fFace, 'head', fHead);
      if (head <> nil) and
         (length(fHead) * 2 >= SizeOf(TCmapHEAD)) then
      begin
        if head^.macStyle and 1 <> 0 then
          exclude(AStyle, pfsBold);
        if head^.macStyle and 2 <> 0 then
          exclude(AStyle, pfsItalic);
      end;
      result := TrueTypeFontName(aFontName, AStyle);
      exit;
    end
    else
      inc(Rec);
end;

function TPdfDocument.CreateOutline(const Title: string; Level: integer;
  TopPosition: single): TPdfOutlineEntry;
begin
  result := CreateOutlineUtf8(StringToUtf8(Title), Level, TopPosition);
end;

function TPdfDocument.CreateOutlineUtf8(const Title: RawUtf8; Level: integer;
  TopPosition: single): TPdfOutlineEntry;
begin
  result := nil;
  if self = nil then
    exit;
  if fLastOutline = nil then
  begin
    if not UseOutlines then
      exit; // will raise a GPF otherwise
    result := OutlineRoot;
  end
  else
  begin
    result := fLastOutline;
    while (Level <= result.Level) and
          (result.Parent <> nil) do
      result := result.Parent;
  end;
  result := result.AddChild(trunc(TopPosition));
  result.TitleUtf8 := Title;
  result.Level := Level;
  fLastOutline := result;
end;


// the reuse key of raw pixels: four CRC32C lanes over the bytes of the rows,
// after the palette, the format and the color key - one lane seeded apart,
// so that it does not equal the key of a TBitmap with the same bytes
function PixelsHash(const P: TPdfImagePixels): THash128Rec;
const
  BYTES: array[TPdfImagePixelFormat] of byte = (3, 3, 4, 1);
var
  y: integer;
  key: packed record
    format, haskey: byte;
    color: cardinal;
  end;
begin
  FillZero(result.b);
  key.format := ord(P.Format);
  key.haskey := ord(P.HasColorKey);
  key.color := 0;
  if P.HasColorKey then
    key.color := P.ColorKey;
  result.c3 := crc32c($50495853, @key, SizeOf(key));
  if P.Palette <> '' then
    result.c0 := crc32c(result.c0, pointer(P.Palette), length(P.Palette));
  for y := 0 to P.Height - 1 do
    result.c[y and 3] := crc32c(result.c[y and 3],
      PAnsiChar(P.Data) + PtrInt(y) * P.Stride, P.Width * BYTES[P.Format]);
end;

// raise EPdfInvalidValue unless P describes rows that can be read
procedure CheckPixels(const P: TPdfImagePixels);
const
  BYTES: array[TPdfImagePixelFormat] of byte = (3, 3, 4, 1);
var
  row, stride: Int64;
begin
  if (P.Width <= 0) or
     (P.Height <= 0) or
     (P.Data = nil) then
    EPdfInvalidValue.RaiseUtf8('TPdfImagePixels: no pixels (% x %)',
      [P.Width, P.Height]);
  row := Int64(P.Width) * BYTES[P.Format];
  if row > MaxInt then
    EPdfInvalidValue.RaiseUtf8('TPdfImagePixels: a row of % bytes', [row]);
  stride := 0;
  if P.Height > 1 then
  begin
    // divided before multiplied: (Height - 1) * stride + row cannot overflow
    if P.Stride <> low(PtrInt) then
      stride := abs(Int64(P.Stride));
    if stride < row then
      EPdfInvalidValue.RaiseUtf8('TPdfImagePixels: Stride % below a row of %',
        [P.Stride, row]);
    if stride > (high(Int64) - row) div (P.Height - 1) then
      EPdfInvalidValue.RaiseUtf8('TPdfImagePixels: Stride % too big', [P.Stride]);
  end;
  if Int64(P.Size) < Int64(P.Height - 1) * stride + row then
    EPdfInvalidValue.RaiseUtf8('TPdfImagePixels: Size % too small', [P.Size]);
  if (P.Format = ipfIndexed8) <> (P.Palette <> '') then
    raise EPdfInvalidValue.Create('TPdfImagePixels: a palette with ipfIndexed8 only');
  if (P.Format = ipfIndexed8) and
     (length(P.Palette) <> 768) then
    EPdfInvalidValue.RaiseUtf8('TPdfImagePixels: palette of % bytes, not 768',
      [length(P.Palette)]);
  if P.HasColorKey and
     (P.Format = ipfIndexed8) then
    raise EPdfInvalidValue.Create('TPdfImagePixels: no color key with ipfIndexed8');
end;

function TPdfDocument.CreateOrGetImage(const Pixels: TPdfImagePixels;
  DrawAt, ClipRc: PPdfBox): PdfString;
var
  img: TPdfImage;
  hash: THash128Rec;
begin
  result := '';
  if self = nil then
    exit;
  CheckPixels(Pixels);
  FillZero(hash.b);
  if not ForceNoBitmapReuse then
  begin
    hash := PixelsHash(Pixels);
    result := GetXObjectImageName(hash, Pixels.Width, Pixels.Height);
  end;
  if result = '' then
  begin
    img := TPdfImage.CreatePixels(self, Pixels, true);
    img.Hash := hash;
    result := RegisterImage(img);
  end;
  DrawImage(result, DrawAt, ClipRc);
end;

procedure TPdfDocument.ShareFormResources(FormResources: TPdfDictionary;
  Page: TPdfPage);
var
  pres, d: TPdfDictionary;
  i: PtrInt;
const
  SHARED: array[0..2] of PdfString = ('XObject', 'ExtGState', 'Properties');
begin
  // indirect, so that both dictionaries reference them: a direct object is
  // owned by the one dictionary that holds it
  pres := TPdfDictionary.Create(fXRef);
  for i := 0 to high(SHARED) do
  begin
    d := TPdfDictionary.Create(fXRef);
    fXRef.AddObject(d);
    FormResources.AddItem(SHARED[i], d);
    pres.AddItem(SHARED[i], d);
  end;
  Page.AddItem('Resources', pres);
end;

function TPdfDocument.RegisterImage(Image: TPdfImage): PdfString;
var
  name: TPdfName;
begin
  // registered before: its name, as RegisterXObject keeps it
  name := TPdfName(Image.Attributes.ValueByName('Name'));
  if name <> nil then
  begin
    result := name.Value;
    exit;
  end;
  result := 'SynImg' + UInt32ToPdfString(fXObjectList.ItemCount);
  if Image.ObjectType = otDirectObject then
    AddXObject(result, Image)
  else
    RegisterXObject(Image, result);
end;

procedure TPdfDocument.DrawImage(const AName: PdfString;
  DrawAt, ClipRc: PPdfBox);
begin
  if DrawAt <> nil then
    if ClipRc <> nil then
      Canvas.DrawXObjectEx(DrawAt^.Left, DrawAt^.Top, DrawAt^.Width,
        DrawAt^.Height, ClipRc^.Left, ClipRc^.Top, ClipRc^.Width,
        ClipRc^.Height, AName)
    else
      Canvas.DrawXObject(DrawAt^.Left, DrawAt^.Top, DrawAt^.Width,
        DrawAt^.Height, AName);
end;

function TPdfDocument.CreateOptionalContentGroup(
  ParentContentGroup: TPdfOptionalContentGroup; const Title: string;
  Visible: boolean): TPdfOptionalContentGroup;
var
  d, dd: TPdfDictionary;
  arr: TPdfArray;

  function FindParentContentGroupArray(Current: TPdfArray): TPdfArray;
  var
    i: integer;
  begin
    result := nil;
    if Current = nil then
      exit;
    for i := 0 to Current.ItemCount - 1 do
      if Current.Items[i] = ParentContentGroup then
      begin
        if (i < Current.ItemCount - 1) and
           Current.Items[i + 1].InheritsFrom(TPdfArray)
          then
          result := TPdfArray(Current.Items[i + 1])
        else
        begin
          result := TPdfArray.Create(fXRef);
          Current.InsertItem(i + 1, result);
        end;
        exit;
      end;
    for i := 0 to Current.ItemCount - 1 do
      if Current.Items[i].InheritsFrom(TPdfArray) then
      begin
        result := FindParentContentGroupArray(TPdfArray(Current.Items[i]));
        if result <> nil then
          exit;
      end;
  end;

begin
  if fUseOptionalContent then
  begin
    result := TPdfOptionalContentGroup.Create(fXRef);
    fXRef.AddObject(result);
    result.AddItem('Type', 'OCG');
    result.AddItemTextString('Name', Title);
    d := fRoot.Data.PdfDictionaryByName('OCProperties');
    if d <> nil then
    begin
      dd := d.PdfDictionaryByName('D');
      if dd <> nil then
      begin
        arr := dd.PdfArrayByName('Order');
        if ParentContentGroup <> nil then
          arr := FindParentContentGroupArray(arr);
        if arr <> nil then
          arr.AddItem(result);
        if not Visible then
        begin
          arr := dd.PdfArrayByName('OFF');
          if arr <> nil then
            arr.AddItem(result);
        end;
      end;
      arr := d.PdfArrayByName('OCGs');
      if arr <> nil then
        arr.AddItem(result);
    end;
  end
  else
    result := nil;
end;

procedure TPdfDocument.CreateOptionalContentRadioGroup(
  const ContentGroups: array of TPdfOptionalContentGroup);
var
  i: integer;
  d, dd: TPdfDictionary;
  arr, rad: TPdfArray;
begin
  if fUseOptionalContent and
     (Length(ContentGroups) > 0) then
  begin
    d := fRoot.Data.PdfDictionaryByName('OCProperties');
    if d <> nil then
    begin
      dd := d.PdfDictionaryByName('D');
      if dd <> nil then
      begin
        arr := dd.PdfArrayByName('RBGroups');
        if arr <> nil then
        begin
          rad := TPdfArray.Create(fXRef);
          for i := low(ContentGroups) to high(ContentGroups) do
            if ContentGroups[i] <> nil then
              rad.AddItem(ContentGroups[i]);
          if rad.ItemCount > 0 then
            arr.AddItem(rad)
          else
            FreeAndNil(rad);
        end;
      end;
    end;
  end;
end;

function TPdfDocument.CreateFileAttachment(const AttachFile: TFileName;
  const Description, MimeType: string;
  Relationship: TPdfAFRelationship): TPdfDictionary;
var
  lw, fc: TUnixMSTime;
  fs: TStream;
begin
  result := nil;
  if not FileInfoByName(AttachFile, nil, nil, @lw, @fc) then
    exit;
  fs := FileStreamSequentialRead(AttachFile);
  if fs <> nil then
    try
      result := CreateFileAttachmentFrom(
        '', ExtractFileName(AttachFile), Description, MimeType,
        UnixMSTimeToDateTimeZ(fc), UnixMSTimeToDateTimeZ(lw), fs, Relationship);
    finally
      fs.Free;
    end;
end;

const
  AFRelationshipNames: array[TPdfAFRelationship] of PDFString = (
    'Unspecified', 'Source', 'Data', 'Alternative', 'Supplement');

// the bytes TPdfTextUtf8 writes for Value: a name tree is sorted by them
// (ISO 32000-1 7.9.6) - Latin-1, or a byte order mark and UTF-16BE
function PdfTextBytes(const Value: RawUtf8): RawByteString;
var
  u: RawByteString;
  i: PtrInt;
begin
  if PdfDocLiteral(pointer(Value)) then
  begin
    result := Utf8ToWinAnsi(Value);
    exit;
  end;
  u := Utf8DecodeToUnicodeRawByteString(Value); // UTF-16LE
  SetLength(result, length(u) + 2);
  result[1] := AnsiChar($fe);
  result[2] := AnsiChar($ff);
  i := 1;
  while i < length(u) do
  begin
    result[i + 2] := u[i + 1];
    result[i + 3] := u[i];
    inc(i, 2);
  end;
end;

function TPdfDocument.CreateFileAttachmentFrom(const Buffer: RawByteString;
  const Title, Description, MimeType: string; CreationDate, ModDate: TDateTime;
  Stream: TStream; Relationship: TPdfAFRelationship): TPdfDictionary;
begin
  result := CreateFileAttachmentFromUtf8(Buffer, StringToUtf8(Title),
    StringToUtf8(Description), StringToUtf8(MimeType), CreationDate, ModDate,
    Stream, Relationship);
end;

function TPdfDocument.CreateFileAttachmentFromUtf8(const Buffer: RawByteString;
  const Title, Description, MimeType: RawUtf8; CreationDate, ModDate: TDateTime;
  Stream: TStream; Relationship: TPdfAFRelationship): TPdfDictionary;
var
  fs, ef, ndic, efdic, parms: TPdfDictionary;
  arr, af: TPdfArray;
  str: TPdfStream;
  txt: TPdfTextUtf8;
  mime: RawUtf8;
  key: RawByteString;
  i: integer;
begin
  // create embedded file stream with main attributes
  str := TPdfStream.Create(self);
  if pointer(Buffer) <> nil then
    str.Writer.Add(pointer(Buffer), length(Buffer));
  if Assigned(Stream) then
    str.Writer.AddFrom(Stream);
  str.Attributes.AddItem('Type', 'EmbeddedFile');
  if MimeType <> '' then
    mime := MimeType
  else if PosExChar('.', Title) <> 0 then
    mime := GetMimeContentType(Buffer, Utf8ToString(Title))
  else
    mime := GetMimeContentType(Buffer);
  str.Attributes.AddItem('Subtype', mime);
  // file Params attribute
  parms := TPdfDictionary.Create(fXref);
  // the bytes written, from Buffer and Stream - not length(Buffer) alone,
  // which is 0 when the content comes through the stream
  parms.AddItem('Size', str.Writer.Position);
  if CreationDate <> 0 then
    parms.AddItemText('CreationDate', DateTimeToPdfDate(CreationDate));
  if ModDate <> 0 then
    parms.AddItemText('ModDate', DateTimeToPdfDate(ModDate));
  str.Attributes.AddItem('Params', parms);
  // create Filespec
  fs := TPdfDictionary.Create(fXref);
  fXref.AddObject(fs);
  fs.AddItem('Type', 'Filespec');
  fs.AddItemTextUtf8('F', Title);
  fs.AddItemTextUtf8('UF', Title);
  fs.AddItemTextUtf8('Desc', Description);
  fs.AddItem('AFRelationship', AFRelationshipNames[Relationship]);
  ef := TPdfDictionary.Create(fXref);
  ef.AddItem('F', str);
  ef.AddItem('UF', str);
  fs.AddItem('EF', ef);
  // ensure we have the needed Names and EmbeddedFiles dictionaries
  ndic := fRoot.Data.PdfDictionaryByName('Names');
  if ndic = nil then
  begin
    ndic := TPdfDictionary.Create(fXref);
    fRoot.Data.AddItem('Names', ndic);
  end;
  efdic := ndic.PdfDictionaryByName('EmbeddedFiles');
  if efdic = nil then
  begin
    efdic := TPdfDictionary.Create(fXref);
    ndic.AddItem('EmbeddedFiles', efdic);
    arr := TPdfArray.Create(fXref);
    efdic.AddItem('Names', arr);
  end
  else
    arr := efdic.PdfArrayByName('Names');
  // add title and Filespec in Names array, sorted by the key bytes (7.9.6)
  txt := TPdfTextUtf8.Create(Title);
  key := PdfTextBytes(txt.Value);
  i := 0;
  while (i < arr.ItemCount) and
        (CompareBuf(PdfTextBytes(TPdfTextUtf8(arr.Items[i]).Value), key) <= 0) do
    inc(i, 2);
  arr.InsertItem(i, fs);
  arr.InsertItem(i, txt);
  // PDF/A requires an AF (associated files) array at root
  if fPdfA >= pdfa2A then // no embedded file in PDF/A-1
  begin
    af := fRoot.Data.PdfArrayByName('AF');
    if af = nil then
    begin
      af := TPdfArray.Create(fXRef);
      fxRef.AddObject(af);
      af.fSaveAtTheEnd := true; // streamed: a file added after a page flush
      fRoot.Data.AddItem('AF', af);
    end;
    af.AddItem(fs);
  end;
  // return the newly created Filespec dictionary
  result := fs;
end;

procedure TPdfDocument.SetUseOptionalContent(Value: boolean);
begin
  fUseOptionalContent := Value;
  NewDoc;
end;

procedure TPdfDocument.SetUseOutlines(Value: boolean);
begin
  fUseOutlines := Value;
  // NewDoc creates the root only when the flag is set before it runs
  if Value and
     (fOutlineRoot = nil) then
  begin
    fOutlineRoot := TPdfOutlineRoot.Create(self);
    fRoot.Data.AddItem('Outlines', fOutlineRoot.Data);
  end;
end;

procedure TPdfDocument.SetDefaultLanguage(const Value: RawUtf8);
begin
  fDefaultLanguage := Value;
  if fStructTree <> nil then // the first tagged page wrote /Lang already
    if Value <> '' then
      fRoot.Data.AddItemText('Lang', Value) // replaces it
    else
      fRoot.Data.RemoveItem('Lang');
end;

procedure TPdfDocument.SetPdfA(Value: TPdfALevel);
begin
  CheckPdfAEncryption(Value); // before anything changes
  fPdfA := Value;
  if Value <> pdfaNone then
    fStandardFontsReplace := false; // no unembedded base-14 face
  NewDoc;
end;

procedure TPdfDocument.SetFontFallBackName(const Value: string);
begin
  fFontFallBackIndex := GetTrueTypeFontIndex(StringToUtf8(Value));
  fPreviousRasterFontName := ''; // it may have been resolved to the fallback
end;

function TPdfDocument.GetFontFallBackName: string;
begin
  if fFontFallBackIndex >= 0 then
    result := Utf8ToString(fTrueTypeFonts[fFontFallBackIndex])
  else
    result := '';
end;

function TPdfDocument.PdfStringIsUtf8(const Text: PdfString): boolean;
begin
  result := fPdfStringUtf8 and
            not IsAnsiCompatible(Text) and
            IsValidUtf8(Text);
end;

function TPdfDocument.GetGeneratePdf15File: boolean;
begin
  result := (self <> nil) and
            (fFileFormat >= pdf15);
end;

procedure TPdfDocument.SetGeneratePdf15File(Value: boolean);
begin
  if fFileFormat < pdf16 then
    if Value then
      SetFileFormat(pdf15)
    else
      SetFileFormat(pdf14);
end;

procedure TPdfDocument.SetFileFormat(Value: TPdfFileFormat);
begin
  // FileFormat := pdf13 after PDF/A, Tagged or AES-256 wrote a header below
  // what the file uses (TGDIPages.ExportPdf did it for a PDF/A-3)
  if Value < fFileFormatMin then
    Value := fFileFormatMin;
  fFileFormat := Value;
end;

procedure TPdfDocument.NeedFileFormat(Value: TPdfFileFormat);
var
  v: TPdfObject;
  ver: PdfString;
begin
  if fFileFormatMin < Value then
    fFileFormatMin := Value;
  if fFileFormat < Value then
    fFileFormat := Value;
  if (fSaveToStreamWriter = nil) or
     (fHeaderFileFormat >= Value) then
    exit;
  // the header is written (TPdfDocumentGdi, TGDIPages stream from the
  // start): the catalog, written last, overrides its version (7.5.2)
  ver := FormatUtf8('1.%', [PDF_HEADER[Value]]);
  v := fRoot.Data.ValueByName('Version');
  if not (v is TPdfName) or
     (TPdfName(v).Value < ver) then // never lower a version set before
    fRoot.Data.AddItem('Version', ver);
end;

procedure TPdfDocument.SetTagged(Value: boolean);
begin
  // the font mode decides which metrics the whole document is measured with,
  // so switching it once pages exist would break lines with one face and set
  // them with another; switched off, the catalog and the open BDCs of the
  // tagged pages would stay without the tree they refer to
  if fRawPages.Count > 0 then
    if Value = fTagged then
      exit // nothing to switch: the font flags set since stay as they are
    else
      raise ESynException.Create('TPdfDocument.Tagged must be set before ' +
        'the first AddPage: it selects the fonts the document is measured with');
  {$ifdef USE_PDFSECURITY}
  // PDF/UA-1 7.16: assistive technology may extract the content of an
  // encrypted file - P bit 10, or bit 5 for the revision 2 of RC4-40, which
  // has no bit 10 (ISO 32000-1 table 22)
  if Value and
     (fEncryption <> nil) then
    if fEncryption.fLevel = elRC4_40 then
    begin
      if fEncryption.fFlags and $10 = 0 then
        raise EPdfInvalidOperation.Create('TPdfDocument.Tagged (PDF/UA) ' +
          'needs epContentCopy in the permissions of elRC4_40');
    end
    else if fEncryption.fFlags and $200 = 0 then
      raise EPdfInvalidOperation.Create('TPdfDocument.Tagged (PDF/UA) needs ' +
        'epContentExtraction in the encryption permissions');
  {$endif USE_PDFSECURITY}
  fTagged := Value;
  if not fTagged then
    exit;
  NeedFileFormat(pdf17);
  // PDF/UA requires every glyph to map back to Unicode, which the viewer's own
  // non-embedded base-14 Type1 faces cannot provide
  fStandardFontsReplace := false;
  fEmbeddedTtf := true;
  // PDF/UA allows subsets as long as every glyph drawn survives and still
  // maps back to Unicode: FontSubsetter keeps the glyph IDs (hb-subset on
  // POSIX, CreateFontPackage with a glyph keep list on Windows) - set
  // EmbeddedWholeTtf afterwards to override
  fEmbeddedWholeTtf := not PdfCanSubsetRetainingGids;
end;


{ TPdfPage }

// the next character of valid UTF-8 at P as UTF-16: returns its unit count
function Utf8CharToUtf16(var P: PUtf8Char; Dest: PWideChar): integer;
var
  c: Ucs4CodePoint;
begin
  c := NextUtf8Ucs4(P);
  if c >= UTF16_SURROGATE_MIN then
  begin
    dec(c, UTF16_SURROGATE_MIN);
    Dest[0] := WideChar(UTF16_HISURROGATE_MIN + c shr 10);
    Dest[1] := WideChar(UTF16_LOSURROGATE_MIN + c and $3ff);
    result := 2;
  end
  else
  begin
    Dest[0] := WideChar(c);
    result := 1;
  end;
end;

// the UTF-16 units of the character at Text[Index], decoded as ShowText draws
// it, and Index moved behind it - Utf8 from PdfStringIsUtf8(Text)
function DecodePdfChar(Doc: TPdfDocument; const Text: PdfString;
  var Index: integer; Utf8: boolean; Dest: PWideChar): integer;
var
  p, start: PUtf8Char;
  n: integer;
begin
  start := PUtf8Char(pointer(Text)) + Index - 1;
  p := start;
  n := 1;
  result := 1;
  if p^ < #$80 then
    Dest^ := WideChar(ord(p^))
  else if Utf8 then
  begin
    result := Utf8CharToUtf16(p, Dest);
    n := p - start;
  end
  else if Doc.CharSet = ANSI_CHARSET then
    Dest^ := WideChar(WinAnsiConvert.AnsiToWide[ord(p^)])
  else
  begin
    n := CodePageCharLen(Doc.CodePage, PAnsiChar(p),
      length(Text) - Index + 1);
    result := Doc.Engine.AnsiBufferToUnicode(Dest, PAnsiChar(p), n) - Dest;
  end;
  inc(Index, n);
end;

// the width, in 1/1000 em, of a character as ShowText(PWideChar) draws it
function UnicodeCharWidth(Font: TPdfFont; c: WideChar): integer;
var
  ansi: integer;
  wa: TPdfFontTrueType;
begin
  if (c > #0) and
     (c < ' ') then
    c := ' '; // a control character is drawn as a space
  if Font.FTrueTypeFontsIndex = 0 then
  begin
    // a base-14 font is written as WinAnsi, with ? for the rest
    ansi := WideCharToWinAnsi(cardinal(c));
    if ansi < 0 then
      ansi := ord('?')
    else if ansi = 160 then
      ansi := 32;
    if (TPdfFontWinAnsi(Font).fWinAnsiWidth <> nil) and
       (ansi >= 32) then
      result := TPdfFontWinAnsi(Font).fWinAnsiWidth[AnsiChar(ansi)]
    else
      result := TPdfFontWinAnsi(Font).fDefaultWidth;
  end
  else
  begin
    wa := TPdfFontTrueType(Font).WinAnsiFont;
    result := wa.GetWideCharWidth(c);
    // a character the font lacks: where it is drawn - the fallback
    // font, or glyph 0 of this font, whose advance is its /DW; an
    // ignorable one is not drawn at all (AddGlyphFromChar)
    if (result = 0) and
       wa.WideCharMissing(c) then
      if IsDefaultIgnorable(ord(c)) then
        result := 0
      else if wa.FallbackOn then
        result := wa.FallbackCharWidth(c)
      else
        result := wa.fDefaultWidth;
  end;
end;

// true for a character the TrueType Font draws nothing for: an ignorable
// one it lacks, which AddGlyphFromChar drops - no glyph for Tc either
function UnicodeCharDropped(Font: TPdfFont; c: WideChar): boolean;
begin
  result := (Font.FTrueTypeFontsIndex <> 0) and
            IsDefaultIgnorable(ord(c)) and
            (WideCharToWinAnsi(ord(c)) < 0) and
            TPdfFontTrueType(Font).WinAnsiFont.WideCharMissing(c);
end;

function TPdfPage.CharWidthAt(const Text: PdfString; var Index: integer;
  Utf8: boolean; out Glyphs: integer): integer;
var
  i: integer;
  tmp: array[0..3] of WideChar;
begin
  if (Text[Index] >= #$80) and
     (Utf8 or
      // a base-14 font shows the bytes of an ANSI code page as WinAnsi codes
      ((fDoc <> nil) and
       (fDoc.fCharSet <> ANSI_CHARSET) and
       (fFont.fTrueTypeFontsIndex <> 0))) then
  begin
    // measured as ShowText draws it, from the same decoding
    Glyphs := DecodePdfChar(fDoc, Text, Index, Utf8, @tmp);
    result := 0;
    for i := 0 to Glyphs - 1 do
      inc(result, UnicodeCharWidth(fFont, tmp[i]));
    if (Glyphs = 1) and
       UnicodeCharDropped(fFont, tmp[0]) then
      Glyphs := 0;
  end
  else
  begin
    Glyphs := 1;
    result := fFont.GetAnsiCharWidth(Text, Index);
    inc(Index);
  end;
end;

procedure TPdfPage.AddCharWidth(const Text: PdfString; var Index: integer;
  Utf8: boolean; var Units: Int64; var Chars: integer);
var
  w, glyphs: integer;
begin
  w := CharWidthAt(Text, Index, Utf8, glyphs);
  inc(Units, w);
  inc(Chars, glyphs); // Tc follows every glyph, one of no advance too (9.4.4)
end;

// summed in font units and counted spacings, not in rounded points: a long
// line of a row that fits exactly would otherwise not; no Tc after the last
// character, and Tz scales Tc and Tw as the glyphs (ISO 32000-1 9.4.4)
function TPdfPage.SpacedWidth(Units: Int64; Chars, Spaces: integer): double;
begin
  result := Units * fFontSize / 1000 + Spaces * fWordSpace;
  if Chars > 1 then
    result := result + (Chars - 1) * fCharSpace;
  if (fHorizontalScaling <> 0) and
     (fHorizontalScaling <> 100) then
    result := result * fHorizontalScaling / 100;
end;

constructor TPdfPage.Create(ADoc: TPdfDocument);
begin
  if ADoc = nil then
  begin
    // the page a form draws on (TPdfForm, TPdfFormWithCanvas): never written,
    // but the integer coordinates flip Y within its height
    inherited Create(nil);
    fMediaBox := TPdfArray.Create(nil, [0, 0, 0, 0]);
    AddItem('MediaBox', fMediaBox);
  end
  else
  begin
    inherited Create(ADoc.fXRef);
    fDoc := ADoc;
    // set page size
    fMediaBox := TPdfArray.Create(ADoc.fXRef,
      [0, 0, ADoc.DefaultPageWidth, ADoc.DefaultPageHeight]);
    AddItem('MediaBox', fMediaBox);
  end;
  fSaveAtTheEnd := true;
end;

function TPdfPage.GetPageHeight: integer;
begin
  result := TPdfNumber(fMediaBox.Items[3]).Value;
end;

function TPdfPage.GetPageLandscape: boolean;
begin
  result := PageWidth > PageHeight;
end;

function TPdfPage.GetPageWidth: integer;
begin
  result := TPdfNumber(fMediaBox.Items[2]).Value;
end;

function TPdfPage.GetResources(const AName: PdfString): TPdfDictionary;
begin
  result := PdfDictionaryByName('Resources').
            PdfDictionaryByName(AName);
end;

function TPdfPage.MeasureText(const Text: PdfString; Width: single): integer;
var
  ch: AnsiChar;
  fit: single;
  i, next, chars, spaces: integer;
  units: Int64;
  utf8: boolean;
begin
  utf8 := (fDoc <> nil) and
          fDoc.PdfStringIsUtf8(Text);
  result := 0;
  units := 0;
  chars := 0;
  spaces := 0;
  i := 1;
  while i <= Length(Text) do
  begin
    ch := Text[i];
    next := i;
    AddCharWidth(Text, next, utf8, units, chars);
    // the prefix fits when its TextWidth does - no Tc and no Tw after its
    // last character - computed the same way, 0.001 pt for the rounding
    fit := SpacedWidth(units, chars, spaces);
    if fit <= Width + 0.001 then
      result := next - 1 // the bytes of the characters that fit
    else if fCharSpace >= 0 then
      break; // a longer prefix is no narrower: measuring it would register
             // its characters for /ToUnicode; a negative Tc makes a glyph
             // of no advance narrow the next prefix, so scan on there
    if (ch in [#1..' ']) and // a control character is written as a space
       (fWordSpace > 0) then
      inc(spaces);
    i := next;
  end;
end;

procedure TPdfPage.SetCharSpace(Value: single);
begin
  if (Value < PDF_MIN_CHARSPACE) or
     (Value > PDF_MAX_CHARSPACE) then
    raise EPdfInvalidValue.Create('SetCharSpace');
  fCharSpace := Value;
end;

procedure TPdfPage.SetFontSize(Value: single);
begin
  if (Value < 0) or
     (Value > PDF_MAX_FONTSIZE) then
    raise EPdfInvalidValue.Create('SetFontSize');
  fFontSize := Value;
end;

procedure TPdfPage.SetHorizontalScaling(Value: single);
begin
  if Value < PDF_MIN_HORIZONTALSCALING then
    Value := PDF_MIN_HORIZONTALSCALING
  else if Value > PDF_MAX_HORIZONTALSCALING then
    Value := PDF_MAX_HORIZONTALSCALING;
  fHorizontalScaling := Value;
end;

procedure TPdfPage.SetLeading(Value: single);
begin
  if (Value < 0) or
     (Value > PDF_MAX_LEADING) then
    raise EPdfInvalidValue.Create('SetLeading');
  fLeading := Value;
end;

procedure TPdfPage.SetPageHeight(AValue: integer);
begin
  TPdfNumber(fMediaBox.Items[3]).Value := AValue
end;

procedure TPdfPage.SetPageLandscape(Value: boolean);
var
  tmp: integer;
begin
  if Value <> PageLandscape then
  begin
    tmp := PageHeight;
    PageHeight := PageWidth;
    PageWidth := tmp;
  end;
end;

procedure TPdfPage.SetPageWidth(AValue: integer);
begin
  TPdfNumber(fMediaBox.Items[2]).Value := AValue
end;

procedure TPdfPage.SetWordSpace(Value: single);
begin
  if Value < 0 then
    raise EPdfInvalidValue.Create('SetWordSpace');
  fWordSpace := Value;
end;

function TPdfPage.TextWidth(const Text: PdfString): single;
var
  i, next, chars, spaces: integer;
  units: Int64;
  utf8: boolean;
begin
  utf8 := (fDoc <> nil) and
          fDoc.PdfStringIsUtf8(Text);
  units := 0;
  chars := 0;
  spaces := 0;
  i := 1;
  while i <= Length(Text) do
  begin
    next := i;
    AddCharWidth(Text, next, utf8, units, chars);
    if (Text[i] in [#1..' ']) and // a control character is written as a space
       (fWordSpace > 0) and
       (i <> Length(Text)) then
      inc(spaces);
    i := next;
  end;
  result := SpacedWidth(units, chars, spaces);
end;


{ TPdfCanvas }

constructor TPdfCanvas.Create(APdfDoc: TPdfDocument);
begin
  fDoc := APdfDoc;
  fFactor := 72 / fDoc.fScreenLogPixels; // PDF expect 72 pixels per inch
  fFactorX := fFactor;
  fFactorY := fFactor;
  fDevScaleX := 1;
  fDevScaleY := 1;
  fMappingMode := MM_TEXT;
  // the identity of MM_TEXT until a metafile maps its own: the integer
  // coordinate methods computed 0/0 before
  fWinSize.cx := 1;
  fWinSize.cy := 1;
  fViewSize.cx := 1;
  fViewSize.cy := 1;
  fWorldFactorX := 1;
  fWorldFactorY := 1;
  fUseMetaFileTextPositioning := tpSetTextJustification;
  fKerningHScaleBottom := 99.0;
  fKerningHScaleTop := 101.0;
end;

function TPdfCanvas.GetPage: TPdfPage;
begin
  if (self <> nil) and
     (fPage <> nil) then
    result := fPage
  else
    raise EPdfInvalidOperation.Create('GetPage');
end;

procedure TPdfCanvas.CheckNoOpenContent;
var
  i: PtrInt;
begin
  if fArtifactOpen or
     (fMarkedContentDepth > 0) then
    raise EPdfInvalidOperation.Create('Page change inside an open artifact ' +
      'or layer: call EndArtifact or EndMarkedContent first');
  for i := 0 to fDoc.fStructStack.Count - 1 do
    if TPdfStructElement(fDoc.fStructStack.List[i]).RegionOpen then
      raise EPdfInvalidOperation.Create('Page change inside an open struct ' +
        'region: call EndStructContent first');
end;

procedure TPdfCanvas.SetPage(APage: TPdfPage);
begin
  if fPage <> nil then
    CheckNoOpenContent;
  // a path left unpainted must not carry its /Artifact into the next page
  EndPathArtifact;
  // every content stream starts with the default graphics state
  fLineWidth := 1;
  fGStateDepth := 0;
  fCTMDepth := 0;
  // the page keeps its font, its content stream may not after a Q: a Tf is
  // owed before the next text on it
  fFontReselect := APage.fFont <> nil;
  fPage := APage;
  fPageFontList := fPage.GetResources('Font');
  fContents := TPdfStream(fPage.ValueByName('Contents'));
  fFactor := 72 / fDoc.fScreenLogPixels; // PDF expect 72 pixels per inch
end;

procedure TPdfCanvas.SetPdfFont(AFont: TPdfFont; ASize: single);
begin
  // the WinAnsi font of a CFF face stands for its Type0 font
  if (AFont <> nil) and
     (AFont.FTrueTypeFontsIndex <> 0) and
     not AFont.Unicode and
     TPdfFontTrueType(AFont).Type0Only then
  begin
    if TPdfFontTrueType(AFont).UnicodeFont = nil then
      TPdfFontTrueType(AFont).CreateAssociatedUnicodeFont;
    AFont := TPdfFontTrueType(AFont).UnicodeFont;
  end;
  if (AFont <> nil) and
     (AFont.FTrueTypeFontsIndex <> 0) and
     AFont.Unicode then
    TPdfFontTrueType(AFont).WinAnsiFont.fType0Used := true;
  // check if this font is already the current font
  if (AFont = nil) or
     ((fPage.Font = AFont) and
      (fPage.FontSize = ASize) and
      not fFontReselect) then
    exit;
  fFontReselect := false;
  // add this font to the resource array of the current page
  if fPageFontList.ValueByName(AFont.ShortCut) = nil then
    fPageFontList.AddItem(AFont.ShortCut, AFont.Data);
  // change the font
  if fContents <> nil then
    SetFontAndSize(AFont.ShortCut, ASize); // e.g. SetFontAndSize('F0',12)
  fPage.Font := AFont;
  fPage.FontSize := ASize;
end;


const
  // see PDF ref 9.6.2.2: Standard Type 1 Fonts
  // WidthArray[30]=Ascent, WidthArray[31]=Descent,
  // WidthArray[32..255]=Width(#32..#255)
  ARIAL_W_ARRAY: array[30..255] of SmallInt = (905, -212, 278, 278, 355, 556,
    556, 889, 667, 191, 333, 333, 389, 584, 278, 333, 278, 278, 556, 556, 556,
    556, 556, 556, 556, 556, 556, 556, 278, 278, 584, 584, 584, 556, 1015, 667,
    667, 722, 722, 667, 611, 778, 722, 278, 500, 667, 556, 833, 722, 778, 667,
    778, 722, 667, 611, 722, 667, 944, 667, 667, 611, 278, 278, 278, 469, 556,
    333, 556, 556, 500, 556, 556, 278, 556, 556, 222, 222, 500, 222, 833, 556,
    556, 556, 556, 333, 500, 278, 556, 500, 722, 500, 500, 500, 334, 260, 334,
    584, 0, 556, 0, 222, 556, 333, 1000, 556, 556, 333, 1000, 667, 333, 1000, 0,
    611, 0, 0, 222, 222, 333, 333, 350, 556, 1000, 333, 1000, 500, 333, 944, 0,
    500, 667, 0, 333, 556, 556, 556, 556, 260, 556, 333, 737, 370, 556, 584, 0,
    737, 333, 400, 584, 333, 333, 333, 556, 537, 278, 333, 333, 365, 556, 834,
    834, 834, 611, 667, 667, 667, 667, 667, 667, 1000, 722, 667, 667, 667, 667,
    278, 278, 278, 278, 722, 722, 778, 778, 778, 778, 778, 584, 778, 722, 722,
    722, 722, 667, 667, 611, 556, 556, 556, 556, 556, 556, 889, 500, 556, 556,
    556, 556, 278, 278, 278, 278, 556, 556, 556, 556, 556, 556, 556, 584, 611,
    556, 556, 556, 556, 500, 556, 500);
  ARIAL_BOLD_W_ARRAY: array[30..255] of SmallInt = (905, -212, 278, 333, 474,
    556, 556, 889, 722, 238, 333, 333, 389, 584, 278, 333, 278, 278, 556, 556,
    556, 556, 556, 556, 556, 556, 556, 556, 333, 333, 584, 584, 584, 611, 975,
    722, 722, 722, 722, 667, 611, 778, 722, 278, 556, 722, 611, 833, 722, 778,
    667, 778, 722, 667, 611, 722, 667, 944, 667, 667, 611, 333, 278, 333, 584,
    556, 333, 556, 611, 556, 611, 556, 333, 611, 611, 278, 278, 556, 278, 889,
    611, 611, 611, 611, 389, 556, 333, 611, 556, 778, 556, 556, 500, 389, 280,
    389, 584, 0, 556, 0, 278, 556, 500, 1000, 556, 556, 333, 1000, 667, 333,
    1000, 0, 611, 0, 0, 278, 278, 500, 500, 350, 556, 1000, 333, 1000, 556, 333,
    944, 0, 500, 667, 0, 333, 556, 556, 556, 556, 280, 556, 333, 737, 370, 556,
    584, 0, 737, 333, 400, 584, 333, 333, 333, 611, 556, 278, 333, 333, 365, 556,
    834, 834, 834, 611, 722, 722, 722, 722, 722, 722, 1000, 722, 667, 667, 667,
    667, 278, 278, 278, 278, 722, 722, 778, 778, 778, 778, 778, 584, 778, 722,
    722, 722, 722, 667, 667, 611, 556, 556, 556, 556, 556, 556, 889, 556, 556,
    556, 556, 556, 278, 278, 278, 278, 611, 611, 611, 611, 611, 611, 611, 584,
    611, 611, 611, 611, 611, 556, 611, 556);
  ARIAL_ITALIC_W_ARRAY: array[30..255] of SmallInt = (905, -212, 278, 278, 355,
    556, 556, 889, 667, 191, 333, 333, 389, 584, 278, 333, 278, 278, 556, 556,
    556, 556, 556, 556, 556, 556, 556, 556, 278, 278, 584, 584, 584, 556, 1015,
    667, 667, 722, 722, 667, 611, 778, 722, 278, 500, 667, 556, 833, 722, 778,
    667, 778, 722, 667, 611, 722, 667, 944, 667, 667, 611, 278, 278, 278, 469,
    556, 333, 556, 556, 500, 556, 556, 278, 556, 556, 222, 222, 500, 222, 833,
    556, 556, 556, 556, 333, 500, 278, 556, 500, 722, 500, 500, 500, 334, 260,
    334, 584, 0, 556, 0, 222, 556, 333, 1000, 556, 556, 333, 1000, 667, 333,
    1000, 0, 611, 0, 0, 222, 222, 333, 333, 350, 556, 1000, 333, 1000, 500, 333,
    944, 0, 500, 667, 0, 333, 556, 556, 556, 556, 260, 556, 333, 737, 370, 556,
    584, 0, 737, 333, 400, 584, 333, 333, 333, 556, 537, 278, 333, 333, 365, 556,
    834, 834, 834, 611, 667, 667, 667, 667, 667, 667, 1000, 722, 667, 667, 667,
    667, 278, 278, 278, 278, 722, 722, 778, 778, 778, 778, 778, 584, 778, 722,
    722, 722, 722, 667, 667, 611, 556, 556, 556, 556, 556, 556, 889, 500, 556,
    556, 556, 556, 278, 278, 278, 278, 556, 556, 556, 556, 556, 556, 556, 584,
    611, 556, 556, 556, 556, 500, 556, 500);
  ARIAL_BOLDITALIC_W_ARRAY: array[30..255] of SmallInt = (905, -212, 278, 333,
    474, 556, 556, 889, 722, 238, 333, 333, 389, 584, 278, 333, 278, 278, 556,
    556, 556, 556, 556, 556, 556, 556, 556, 556, 333, 333, 584, 584, 584, 611,
    975, 722, 722, 722, 722, 667, 611, 778, 722, 278, 556, 722, 611, 833, 722,
    778, 667, 778, 722, 667, 611, 722, 667, 944, 667, 667, 611, 333, 278, 333,
    584, 556, 333, 556, 611, 556, 611, 556, 333, 611, 611, 278, 278, 556, 278,
    889, 611, 611, 611, 611, 389, 556, 333, 611, 556, 778, 556, 556, 500, 389,
    280, 389, 584, 0, 556, 0, 278, 556, 500, 1000, 556, 556, 333, 1000, 667, 333,
    1000, 0, 611, 0, 0, 278, 278, 500, 500, 350, 556, 1000, 333, 1000, 556, 333,
    944, 0, 500, 667, 0, 333, 556, 556, 556, 556, 280, 556, 333, 737, 370, 556,
    584, 0, 737, 333, 400, 584, 333, 333, 333, 611, 556, 278, 333, 333, 365, 556,
    834, 834, 834, 611, 722, 722, 722, 722, 722, 722, 1000, 722, 667, 667, 667,
    667, 278, 278, 278, 278, 722, 722, 778, 778, 778, 778, 778, 584, 778, 722,
    722, 722, 722, 667, 667, 611, 556, 556, 556, 556, 556, 556, 889, 556, 556,
    556, 556, 556, 278, 278, 278, 278, 611, 611, 611, 611, 611, 611, 611, 584,
    611, 611, 611, 611, 611, 556, 611, 556);
  TIMES_ROMAN_W_ARRAY: array[30..255] of SmallInt = (891, -216, 250, 333, 408,
    500, 500, 833, 778, 180, 333, 333, 500, 564, 250, 333, 250, 278, 500, 500,
    500, 500, 500, 500, 500, 500, 500, 500, 278, 278, 564, 564, 564, 444, 921,
    722, 667, 667, 722, 611, 556, 722, 722, 333, 389, 722, 611, 889, 722, 722,
    556, 722, 667, 556, 611, 722, 722, 944, 722, 722, 611, 333, 278, 333, 469,
    500, 333, 444, 500, 444, 500, 444, 333, 500, 500, 278, 278, 500, 278, 778,
    500, 500, 500, 500, 333, 389, 278, 500, 500, 722, 500, 500, 444, 480, 200,
    480, 541, 0, 500, 0, 333, 500, 444, 1000, 500, 500, 333, 1000, 556, 333, 889,
    0, 611, 0, 0, 333, 333, 444, 444, 350, 500, 1000, 333, 980, 389, 333, 722, 0,
    444, 722, 0, 333, 500, 500, 500, 500, 200, 500, 333, 760, 276, 500, 564, 0,
    760, 333, 400, 564, 300, 300, 333, 500, 453, 250, 333, 300, 310, 500, 750,
    750, 750, 444, 722, 722, 722, 722, 722, 722, 889, 667, 611, 611, 611, 611,
    333, 333, 333, 333, 722, 722, 722, 722, 722, 722, 722, 564, 722, 722, 722,
    722, 722, 722, 556, 500, 444, 444, 444, 444, 444, 444, 667, 444, 444, 444,
    444, 444, 278, 278, 278, 278, 500, 500, 500, 500, 500, 500, 500, 564, 500,
    500, 500, 500, 500, 500, 500, 500);
  TIMES_ITALIC_W_ARRAY: array[30..255] of SmallInt = (891, -216, 250, 333, 420,
    500, 500, 833, 778, 214, 333, 333, 500, 675, 250, 333, 250, 278, 500, 500,
    500, 500, 500, 500, 500, 500, 500, 500, 333, 333, 675, 675, 675, 500, 920,
    611, 611, 667, 722, 611, 611, 722, 722, 333, 444, 667, 556, 833, 667, 722,
    611, 722, 611, 500, 556, 722, 611, 833, 611, 556, 556, 389, 278, 389, 422,
    500, 333, 500, 500, 444, 500, 444, 278, 500, 500, 278, 278, 444, 278, 722,
    500, 500, 500, 500, 389, 389, 278, 500, 444, 667, 444, 444, 389, 400, 275,
    400, 541, 0, 500, 0, 333, 500, 556, 889, 500, 500, 333, 1000, 500, 333, 944,
    0, 556, 0, 0, 333, 333, 556, 556, 350, 500, 889, 333, 980, 389, 333, 667, 0,
    389, 556, 0, 389, 500, 500, 500, 500, 275, 500, 333, 760, 276, 500, 675, 0,
    760, 333, 400, 675, 300, 300, 333, 500, 523, 250, 333, 300, 310, 500, 750,
    750, 750, 500, 611, 611, 611, 611, 611, 611, 889, 667, 611, 611, 611, 611,
    333, 333, 333, 333, 722, 667, 722, 722, 722, 722, 722, 675, 722, 722, 722,
    722, 722, 556, 611, 500, 500, 500, 500, 500, 500, 500, 667, 444, 444, 444,
    444, 444, 278, 278, 278, 278, 500, 500, 500, 500, 500, 500, 500, 675, 500,
    500, 500, 500, 500, 444, 500, 444);
  TIMES_BOLD_W_ARRAY: array[30..255] of SmallInt = (891, -216, 250, 333, 555,
    500, 500, 1000, 833, 278, 333, 333, 500, 570, 250, 333, 250, 278, 500, 500,
    500, 500, 500, 500, 500, 500, 500, 500, 333, 333, 570, 570, 570, 500, 930,
    722, 667, 722, 722, 667, 611, 778, 778, 389, 500, 778, 667, 944, 722, 778,
    611, 778, 722, 556, 667, 722, 722, 1000, 722, 722, 667, 333, 278, 333, 581,
    500, 333, 500, 556, 444, 556, 444, 333, 500, 556, 278, 333, 556, 278, 833,
    556, 500, 556, 556, 444, 389, 333, 556, 500, 722, 500, 500, 444, 394, 220,
    394, 520, 0, 500, 0, 333, 500, 500, 1000, 500, 500, 333, 1000, 556, 333,
    1000, 0, 667, 0, 0, 333, 333, 500, 500, 350, 500, 1000, 333, 1000, 389, 333,
    722, 0, 444, 722, 0, 333, 500, 500, 500, 500, 220, 500, 333, 747, 300, 500,
    570, 0, 747, 333, 400, 570, 300, 300, 333, 556, 540, 250, 333, 300, 330, 500,
    750, 750, 750, 500, 722, 722, 722, 722, 722, 722, 1000, 722, 667, 667, 667,
    667, 389, 389, 389, 389, 722, 722, 778, 778, 778, 778, 778, 570, 778, 722,
    722, 722, 722, 722, 611, 556, 500, 500, 500, 500, 500, 500, 722, 444, 444,
    444, 444, 444, 278, 278, 278, 278, 500, 556, 500, 500, 500, 500, 500, 570,
    500, 556, 556, 556, 556, 500, 556, 500);
  TIMES_BOLDITALIC_W_ARRAY: array[30..255] of SmallInt = (891, -216, 250, 389,
    555, 500, 500, 833, 778, 278, 333, 333, 500, 570, 250, 333, 250, 278, 500,
    500, 500, 500, 500, 500, 500, 500, 500, 500, 333, 333, 570, 570, 570, 500,
    832, 667, 667, 667, 722, 667, 667, 722, 778, 389, 500, 667, 611, 889, 722,
    722, 611, 722, 667, 556, 611, 722, 667, 889, 667, 611, 611, 333, 278, 333,
    570, 500, 333, 500, 500, 444, 500, 444, 333, 500, 556, 278, 278, 500, 278,
    778, 556, 500, 500, 500, 389, 389, 278, 556, 444, 667, 500, 444, 389, 348,
    220, 348, 570, 0, 500, 0, 333, 500, 500, 1000, 500, 500, 333, 1000, 556, 333,
    944, 0, 611, 0, 0, 333, 333, 500, 500, 350, 500, 1000, 333, 1000, 389, 333,
    722, 0, 389, 611, 0, 389, 500, 500, 500, 500, 220, 500, 333, 747, 266, 500,
    606, 0, 747, 333, 400, 570, 300, 300, 333, 576, 500, 250, 333, 300, 300, 500,
    750, 750, 750, 500, 667, 667, 667, 667, 667, 667, 944, 667, 667, 667, 667,
    667, 389, 389, 389, 389, 722, 722, 722, 722, 722, 722, 722, 570, 722, 722,
    722, 722, 722, 611, 611, 500, 500, 500, 500, 500, 500, 500, 722, 444, 444,
    444, 444, 444, 278, 278, 278, 278, 500, 556, 500, 500, 500, 500, 500, 570,
    500, 556, 556, 556, 556, 444, 500, 444);

  STANDARDFONTS: array[0..11] of record
    name: PdfString;
    Widths: PSmallIntArray;
  end = (
    (name: 'Times-Roman'; Widths: @TIMES_ROMAN_W_ARRAY),
    (name: 'Times-Bold'; Widths: @TIMES_BOLD_W_ARRAY),
    (name: 'Times-Italic'; Widths: @TIMES_ITALIC_W_ARRAY),
    (name: 'Times-BoldItalic'; Widths: @TIMES_BOLDITALIC_W_ARRAY),
    (name: 'Helvetica'; Widths: @ARIAL_W_ARRAY),
    (name: 'Helvetica-Bold'; Widths: @ARIAL_BOLD_W_ARRAY),
    (name: 'Helvetica-Oblique'; Widths: @ARIAL_ITALIC_W_ARRAY),
    (name: 'Helvetica-BoldOblique'; Widths: @ARIAL_BOLDITALIC_W_ARRAY),
    (name: 'Courier'; Widths: nil ), // Widths:nil -> set all widths to 600
    (name: 'Courier-Bold'; Widths: nil),
    (name: 'Courier-Oblique'; Widths: nil),
    (name: 'Courier-BoldOblique'; Widths: nil));

  STAND_FONTS_PDF: array[TPdfFontStandard] of RawUtf8 = (
    PDF_FONT_STD_SERIF,   // pfsTimes
    PDF_FONT_STD_SANS,    // pfsHelvetica
    PDF_FONT_STD_MONO);   // pfsCourier
  STAND_FONTS_WIN: array[TPdfFontStandard] of RawUtf8 = (
    'Times New Roman', 'Arial', 'Courier New');
  STAND_FONTS_UPPER: array[TPdfFontStandard] of PAnsiChar = (
    'TIMES', 'HELVETICA', 'COURIER');


{ ************ TPdfFontMeasurer Document-Independent Text Metrics }

{ TPdfFaceMetrics }

constructor TPdfFaceMetrics.Create(const aName: RawUtf8;
  aBold, aItalic, aStandardFonts: boolean);
var
  f: TPdfFontStandard;
  base: PtrInt;
begin
  fName := aName;
  fBold := aBold;
  fItalic := aItalic;
  fStandardReq := aStandardFonts;
  // same resolution order as TPdfCanvas.SetFont: base-14 first, then the
  // platform backend - so measurement and rendering pick the same widths
  if aStandardFonts then
    for f := low(f) to high(f) do
      if SameTextU(aName, STAND_FONTS_PDF[f]) or
         SameTextU(aName, STAND_FONTS_WIN[f]) then
      begin
        base := ord(f) * 4;
        if aBold then
          inc(base);
        if aItalic then
          inc(base, 2);
        FromStandardFont(base);
        exit;
      end;
  fValid := FromPlatformFont;
end;

procedure TPdfFaceMetrics.FromStandardFont(Index: PtrInt);
var
  c: AnsiChar;
  w: PSmallIntArray;
begin
  fStandard := true;
  w := STANDARDFONTS[Index].Widths;
  if w = nil then
  begin
    // Widths=nil is the Courier family: fixed 600 units per glyph
    fDefaultWidth := DEFAULT_PDF_WIDTH;
    fAscent := 833;
    fDescent := -300;
    for c := #32 to #255 do
      fWidth[ord(c)] := DEFAULT_PDF_WIDTH;
  end
  else
  begin
    // WidthArray[0]=Ascent, WidthArray[1]=Descent, WidthArray[2..]=Width(#32..)
    fAscent := w^[0];
    fDescent := w^[1];
    fDefaultWidth := w^[2]; // the space character
    for c := #32 to #255 do
      fWidth[ord(c)] := w^[2 + ord(c) - 32];
  end;
  fValid := true;
end;

function TPdfFaceMetrics.FromPlatformFont: boolean;
var
  lf: TFontRequest;
  otm: TFontOutlineMetrics;
  abc: TFontCharAbcArray;
  c: AnsiChar;
  noSimple, symbolic, symbolRead: boolean;
begin
  result := false;
  if not FontPlatformRegistered then
    exit;
  FillCharFast(lf, SizeOf(lf), 0);
  lf.FaceName := Utf8ToSynUnicode(fName);
  lf.Height := -1000; // em square = 1000 units, as TPdfCanvas.SetFont does
  if fBold then
    lf.Weight := 700  // FW_BOLD
  else
    lf.Weight := 400; // FW_NORMAL
  lf.Italic := ord(fItalic);
  // the charset the bridge and TGDIPages draw with unless Font.Charset is
  // set: ANSI_CHARSET can make GDI map a face of SYMBOL_CHARSET only to another
  lf.CharSet := DEFAULT_CHARSET;
  fFace := FontProvider.CreateFace(lf);
  if fFace = nil then
    exit;
  if fFace.GetOutlineMetrics(otm) then
  begin
    fAscent := otm.otmAscent;
    fDescent := otm.otmDescent;
  end;
  if not fFace.GetCharAbcWidths(32, 255, abc) or
     (length(abc) < 224) then
    exit;
  fDefaultWidth := abc[0].abcA + integer(abc[0].abcB) + abc[0].abcC; // the space character
  // the widths TPdfFontTrueType writes: each glyph its own, fixed pitch or not
  for c := #32 to #255 do
    fWidth[ord(c)] := abc[ord(c) - 32].abcA + integer(abc[ord(c) - 32].abcB) +
      abc[ord(c) - 32].abcC;
  // byte 173 as TPdfFontTrueType measures it: the advance of '-'
  FaceCmapKind(fFace, 0, noSimple, symbolic, symbolRead);
  if not symbolic then
    fWidth[173] := fWidth[ord('-')];
  result := true;
end;

destructor TPdfFaceMetrics.Destroy;
begin
  fCmap.Free;
  inherited Destroy;
end;

function TPdfFaceMetrics.GlyphWidth(aCode: Ucs4CodePoint): integer;
var
  glyph, adv: integer;
  cff: TPdfCffInfo;
begin
  // TPdfCanvas.TextOutW writes '?' for a code point outside WinAnsi in a
  // base-14 font, and draws each
  // UTF-16 code unit of a code point above U+FFFF on its own (R-32) - as
  // drawn unshaped and without the fallback font: the measurer has no document
  if fStandard then
    result := fWidth[ord('?')]
  else
    result := fDefaultWidth;
  if aCode > $ffff then
    result := result * 2; // two code units: two '?' or two glyphs 0 at /DW
  if fStandard or
     (fFace = nil) or
     (aCode > $ffff) then
    exit;
  if not fCmapRead then
  begin
    // read once, when the first code point outside WinAnsi is measured
    fCmapRead := true;
    fCmap := TPdfTtf.CreateCmap(fFace);
    // a symbol face too: TextOutW looks up U+F0xx in its (3,0) cmap
    if not fCmap.HasCmap then
      FreeAndNil(fCmap)
    else if PdfFaceCffInfo(fFace, cff) = pcCidKeyed then
      fCmap.BoundByCff(cff); // as TPdfTtf.Create reads the cmap
  end;
  if fCmap = nil then
    glyph := 0
  else
    glyph := fCmap.GlyphOf(aCode);
  // as TextOutW draws them: a byte order mark, or an ignorable character
  // the face lacks, not at all
  if (aCode = $feff) or
     ((glyph = 0) and
      IsDefaultIgnorable(aCode)) then
    result := 0
  else if (glyph > 0) and
     fFace.GetGlyphAdvance(glyph, adv) then
    result := adv;
end;

function TPdfFaceMetrics.TextWidth(const aText: RawUtf8): integer;
var
  p: PUtf8Char;
  u: Ucs4CodePoint;
  a: integer;
begin
  result := 0;
  p := pointer(aText);
  if p = nil then
    exit;
  while p^ <> #0 do
  begin
    u := NextUtf8Ucs4(p);
    if u = 0 then
      break;
    // TPdfCanvas.TextOutW writes WinAnsi what it can, a glyph the rest
    if u > $ffff then
      a := -1
    else
      a := WideCharToWinAnsi(u);
    if (a >= 32) and
       (a <= 255) then
      inc(result, fWidth[a])
    else if a >= 0 then
      inc(result, fDefaultWidth) // a control character, as GetWideCharWidth
    else
      inc(result, GlyphWidth(u));
  end;
end;


{ TPdfFontMeasurer }

constructor TPdfFontMeasurer.Create;
begin
  fFaces := TObjectList.Create({ownsobjects=}true);
end;

destructor TPdfFontMeasurer.Destroy;
begin
  fFaces.Free;
  inherited Destroy;
end;

function TPdfFontMeasurer.SetFont(const aName: RawUtf8;
  aBold, aItalic, aStandardFonts: boolean): boolean;
var
  i: PtrInt;
  f: TPdfFaceMetrics;
begin
  for i := 0 to fFaces.Count - 1 do
  begin
    f := TPdfFaceMetrics(fFaces[i]);
    if (f.fBold = aBold) and
       (f.fItalic = aItalic) and
       (f.fStandardReq = aStandardFonts) and
       (f.fName = aName) then
    begin
      fCurrent := f;
      result := f.Valid;
      exit;
    end;
  end;
  f := TPdfFaceMetrics.Create(aName, aBold, aItalic, aStandardFonts);
  fFaces.Add(f); // cache the failures too, to not retry on every measurement
  fCurrent := f;
  result := f.Valid;
end;

function TPdfFontMeasurer.TextWidth(const aText: RawUtf8;
  aFontSize: single): single;
begin
  if (fCurrent = nil) or
     not fCurrent.Valid then
    result := 0
  else
    result := (fCurrent.TextWidth(aText) * aFontSize) / 1000;
end;


function TPdfCanvas.SetFont(const AName: RawUtf8; ASize: single;
  AStyle: TPdfFontStyles; ACharSet, AForceTtf: integer;
  AIsFixedWidth: boolean): TPdfFont;

  procedure SetEmbeddedFont(Standard: TPdfFontStandard);
  var
    base: PtrInt;
  begin
    base := ord(Standard) * 4 + (byte(AStyle) and 3);
    result := fDoc.GetRegisteredNotTrueTypeFont(STANDARDFONTS[base].name);
    if result = nil then
    begin // font not already registered -> add now
      result := TPdfFontType1.Create(fDoc.fXRef, STANDARDFONTS[base].name,
        STANDARDFONTS[base].Widths);
      fDoc.RegisterFont(result);
    end;
    SetPdfFont(result, ASize);
  end;

var
  lf: TFontRequest;
  ndx: integer;
  f: TPdfFontStandard;
begin
  result := nil;
  if (self = nil) or
     (fDoc = nil) then
    exit; // avoid GPF
  if AForceTtf >= 0 then
    // an existing true type font has been specified
    ndx := AForceTtf
  else
  begin
    // handle use embedded fonts for standard fonts, if needed
    // Standard PDF fonts (the 14 base fonts) work in any charset context,
    // so don't require ANSI_CHARSET check. They are defined by the PDF spec itself.
    if fDoc.StandardFontsReplace then
    begin
      for f := low(f) to high(f) do
        if SameTextU(AName, STAND_FONTS_PDF[f]) or
           SameTextU(AName, STAND_FONTS_WIN[f]) then
        begin
          SetEmbeddedFont(f);
          if result <> nil then
            exit; // we got a standard/embedded font
        end;
    end;
    if (fDoc.fPreviousRasterFontName <> '') and
       (fDoc.fPreviousRasterFontName = AName) and
       (fDoc.fPreviousRasterFontFixed = AIsFixedWidth) then
      ndx := fDoc.fPreviousRasterFontIndex
    else
    begin
      // search the font in the global system-wide true type fonts list
      ndx := fDoc.GetTrueTypeFontIndex(AName);
      if ndx < 0 then
      begin // unknown, device or raster font
        if AIsFixedWidth then // sounds to be fixed-width -> set 'Courier New'
          ndx := fDoc.GetTrueTypeFontIndex(STAND_FONTS_WIN[pfsCourier]);
        // do not exist as is: find equivalency of some "standard" font
        for f := low(f) to high(f) do
          if (ndx < 0) and
             IdemPChar(pointer(AName), STAND_FONTS_UPPER[f]) then
            ndx := fDoc.GetTrueTypeFontIndex(STAND_FONTS_WIN[f]);
        if ndx < 0 then
        begin // use variable width default font
          ndx := fDoc.fFontFallBackIndex;
          if ndx < 0 then
            ndx := fDoc.GetTrueTypeFontIndex('Arial');
          if ndx < 0 then
            ndx := fDoc.GetTrueTypeFontIndex('DejaVu Sans');
          if ndx < 0 then
            ndx := fDoc.GetTrueTypeFontIndex('Liberation Sans');
          if (ndx < 0) and (fDoc.fTrueTypeFonts <> nil) then
            ndx := 0; // last resort: first available font
          if ndx < 0 then
            exit;
        end;
        fDoc.fPreviousRasterFontName := AName;
        fDoc.fPreviousRasterFontIndex := ndx;
        fDoc.fPreviousRasterFontFixed := AIsFixedWidth;
      end;
    end;
  end;
  if ACharSet < 0 then
    if IsAsianCharSet(fDoc.fCharSet) then
      ACharSet := DEFAULT_CHARSET // the face name decides, not the charset
    else
      ACharSet := fDoc.fCharSet; // force the current PDF Document charset
  result := fDoc.GetRegisteredTrueTypeFont(ndx + 1, AStyle, ACharSet);
  if result = nil then
  begin
    // a font of this kind is not already registered -> create it
    lf.FaceName := Utf8ToSynUnicode(fDoc.fTrueTypeFonts[ndx]);
    lf.Height := -1000;
    if pfsBold in AStyle then
      lf.Weight := FW_BOLD
    else
      lf.Weight := FW_NORMAL;
    lf.Italic := byte(pfsItalic in AStyle);
    lf.CharSet := ACharSet;
    lf.PitchAndFamily := 0;
    // we register now the WinAnsi font to the associated fDoc
    result := TPdfFontTrueType.Create(fDoc, ndx, AStyle, lf, nil);
  end;
  if AForceTtf < 0 then
    SetPdfFont(result, ASize);
end;

{$ifdef OSWINDOWS}
function TPdfCanvas.SetFont(ADC: HDC; const ALogFont: TLogFontW; ASize: single): TPdfFont;
var
  pfs: TPdfFontStyles;
  name: RawUtf8;
begin
  // try if the font is already registered
  result := fDoc.GetRegisteredTrueTypeFont(ALogFont);
  if result <> nil then
  begin
    SetPdfFont(result, ASize); // use the existing font, update size if necessary
    exit;
  end;
  // font is not existing -> create new
  name := RawUnicodeToUtf8(ALogFont.lfFaceName, StrLenW(ALogFont.lfFaceName));
  if ALogFont.lfItalic <> 0 then
    pfs := [pfsItalic]
  else
    byte(pfs) := 0;
  if ALogFont.lfUnderline <> 0 then
    include(pfs, pfsUnderline);
  if ALogFont.lfStrikeOut <> 0 then
    include(pfs, pfsStrikeOut);
  if ALogFont.lfWeight >= FW_SEMIBOLD then
    include(pfs, pfsBold);
  result := SetFont(name, ASize, pfs, ALogFont.lfCharSet, -1,
    ALogFont.lfPitchAndFamily and TMPF_FIXED_PITCH = 0);
end;
{$endif OSWINDOWS}

procedure TPdfCanvas.TextOut(X, Y: single; const Text: PdfString);
begin
  if fContents <> nil then
  begin
    // descent approximated by a quarter of the size: a layout hint only
    ExtendFigure(X, Y - fPage.FontSize / 4, X + TextWidth(Text),
      Y + fPage.FontSize);
    fContents.Writer.Add('BT'#10).AddWithSpace(X).AddWithSpace(Y).Add('Td'#10);
    ShowText(Text);
    fContents.Writer.Add('ET'#10);
  end;
end;

procedure TPdfCanvas.TextOutW(X, Y: single; PW: PWideChar);
begin
  if fContents <> nil then
  begin
    ExtendFigure(X, Y - fPage.FontSize / 4, X + UnicodeTextWidth(PW),
      Y + fPage.FontSize);
    fContents.Writer.Add('BT'#10).AddWithSpace(X).AddWithSpace(Y).Add('Td'#10);
    ShowText(PW);
    fContents.Writer.Add('ET'#10);
  end;
end;

procedure TPdfCanvas.TextRect(ARect: TPdfRect; const Text: PdfString;
  Alignment: TPdfAlignment; Clipping: boolean);
var
  w, x: single;
begin
  // calculate text width and corresponding X position according to alignment
  w := TextWidth(Text);
  case Alignment of
    paCenter:
      x := round((ARect.Right - ARect.Left - w) / 2);
    paRightJustify:
      x := ARect.Right - ARect.Left - round(w);
  else
    x := 0;
  end;
  // clipping client rect if needed
  if Clipping then
  begin
    GSave;
    MoveTo(ARect.Left, ARect.Top);
    LineTo(ARect.Left, ARect.Bottom);
    LineTo(ARect.Right, ARect.Bottom);
    LineTo(ARect.Right, ARect.Top);
    ClosePath;
    Clip;
    NewPath;
  end;
  // show the text in the specified rectangle and alignment
  BeginText;
  MoveTextPoint(ARect.Left + x, ARect.Top - fPage.FontSize * 0.85);
  ShowText(Text);
  EndText;
  if Clipping then
    GRestore;
end;

procedure TPdfCanvas.MultilineTextRect(ARect: TPdfRect; const Text: PdfString;
  WordWrap: boolean);
var
  i, ln: integer;
  txt, s1, s2, line: PdfString;
  yp, width: single;
  newline, wrap: boolean;
begin
  yp := ARect.Top - fPage.FontSize * 0.85;
  width := ARect.Right - ARect.Left;
  txt := Text;
  BeginText;
  MoveTextPoint(ARect.Left, yp);
  i := 1;
  s2 := GetNextWord(txt, i);
  while i <= Length(txt) do
  begin
    ln := Length(s2);
    if (ln >= 2) and
       (s2[ln] = #10) and
       (s2[ln - 1] = #13) then
    begin
      s2 := copy(s2, 1, ln - 2);
      newline := true;
    end
    else
      newline := false;
    s1 := GetNextWord(txt, i);
    // wraps where the clip below would cut: both measured by MeasureText,
    // without the CRLF and the spaces that end the word, which it may cut -
    // spaces or a line end alone never wrap
    wrap := false;
    if WordWrap then
    begin
      ln := Length(s1);
      if (ln >= 2) and
         (s1[ln] = #10) and
         (s1[ln - 1] = #13) then
        dec(ln, 2);
      while (ln > 0) and
            (s1[ln] = ' ') do
        dec(ln);
      if ln > 0 then
      begin
        // not s2 + s1: FPC may convert the sum to UTF-8
        line := s2;
        Append(line, pointer(s1), ln);
        wrap := MeasureText(line, width) < Length(line);
      end;
    end;
    if newline or
       wrap then
    begin
      if s2 <> '' then
        ShowText(copy(s2, 1, MeasureText(s2, width))); // simple clipping
      s2 := '';
      MoveToNextLine;
      ARect.Top := ARect.Top - fPage.Leading;
      if ARect.Top < ARect.Bottom + fPage.FontSize then
        break;
    end;
    Append(s2, s1);
  end;
  ln := Length(s2); // the CRLF that ends the text ends no line to draw
  if (ln >= 2) and
     (s2[ln] = #10) and
     (s2[ln - 1] = #13) then
    s2 := copy(s2, 1, ln - 2);
  if s2 <> '' then
    ShowText(copy(s2, 1, MeasureText(s2, width)));
  EndText;
end;

// a form inherits the text state at Do (ISO 32000-1 8.10.1), but its canvas
// skipped Tc/Tw/Tz/TL equal to the defaults: reset what differs here, inside
// the q/Q of the caller, so the cache of this canvas stays true after Q
procedure TPdfCanvas.XObjectTextStateDefault;
begin
  if (fContents = nil) or
     (fPage = nil) then
    exit;
  if fPage.CharSpace <> 0 then
    fContents.Writer.Add('0 Tc'#10);
  if fPage.WordSpace <> 0 then
    fContents.Writer.Add('0 Tw'#10);
  if (fPage.HorizontalScaling <> 0) and
     (fPage.HorizontalScaling <> 100) then
    fContents.Writer.Add('100 Tz'#10);
  if fPage.Leading <> 0 then
    fContents.Writer.Add('0 TL'#10);
end;

procedure TPdfCanvas.DrawXObjectPrepare(const AXObjectName: PdfString);
var
  x: TPdfXObject;
  o, fonts: TPdfDictionary;
  i: integer;
begin
  // drawing object must be registered. check object name
  x := fDoc.GetXObject(AXObjectName);
  if x = nil then
    EPdfInvalidValue.RaiseUtf8('DrawXObject: unknown %', [AXObjectName]);
  o := fPage.GetResources('XObject');
  if o = nil then
    raise EPdfInvalidValue.Create('DrawXObject: no XObject');
  if o.ValueByName(AXObjectName) = nil then
    o.AddItem(AXObjectName, x);
  if x.InheritsFrom(TPdfFormXObject) then
  begin
    fonts := TPdfFormXObject(x).fFontList;
    for i := 0 to fonts.ItemCount - 1 do
      if fPageFontList.ValueByName(fonts.Items[i].Key) = nil then
        fPageFontList.AddItem(fonts.Items[i].Key, fonts.Items[i].Value);
  end;
end;

procedure TPdfCanvas.DrawXObject(X, Y, AWidth, AHeight: single;
  const AXObjectName: PdfString);
begin
  DrawXObjectPrepare(AXObjectName);
  ExtendFigure(X, Y, X + AWidth, Y + AHeight);
  GSave;
  XObjectTextStateDefault;
  ConcatToCTM(AWidth, 0, 0, AHeight, X, Y);
  ExecuteXObject(AXObjectName);
  GRestore;
end;

procedure TPdfCanvas.DrawXObjectEx(X, Y, AWidth, AHeight: single;
  ClipX, ClipY, ClipWidth, ClipHeight: single; const AXObjectName: PdfString);
begin
  DrawXObjectPrepare(AXObjectName);
  ExtendFigure(X, Y, X + AWidth, Y + AHeight);
  GSave;
  Rectangle(ClipX, ClipY, ClipWidth, ClipHeight);
  Clip;
  NewPath;
  XObjectTextStateDefault;
  ConcatToCTM(AWidth, 0, 0, AHeight, X, Y);
  ExecuteXObject(AXObjectName);
  GRestore;
end;


// Special Graphics State

procedure TPdfCanvas.GSave;
var
  ts: ^TPdfTextStateSaved;
begin
  if fPage <> nil then
  begin
    if fGStateDepth >= length(fTextStateSaved) then
      SetLength(fTextStateSaved, fGStateDepth + 8);
    ts := @fTextStateSaved[fGStateDepth];
    ts^.Font := fPage.fFont;
    ts^.FontSize := fPage.fFontSize;
    ts^.WordSpace := fPage.fWordSpace;
    ts^.CharSpace := fPage.fCharSpace;
    ts^.HorizontalScaling := fPage.fHorizontalScaling;
    ts^.Leading := fPage.fLeading;
    ts^.LineWidth := fLineWidth;
    ts^.FontReselect := fFontReselect;
  end;
  inc(fGStateDepth);
  if fContents <> nil then
    fContents.Writer.Add('q'#10);
end;

procedure TPdfCanvas.GRestore;
var
  ts: ^TPdfTextStateSaved;
begin
  if fGStateDepth > 0 then
  begin
    dec(fGStateDepth);
    inc(fGStateRestores);
    if (fPage <> nil) and
       (fGStateDepth < length(fTextStateSaved)) then
      begin
        ts := @fTextStateSaved[fGStateDepth];
        // as Q restores Tf, Tw, Tc, Tz and TL - but no font: text drawn
        // without one keeps the font of before, as it did
        if ts^.Font <> nil then
        begin
          fPage.fFont := ts^.Font;
          fPage.fFontSize := ts^.FontSize;
          fFontReselect := ts^.FontReselect; // a Tf owed before the q is again
        end
        else
          fFontReselect := fPage.fFont <> nil;
        fPage.fWordSpace := ts^.WordSpace;
        fPage.fCharSpace := ts^.CharSpace;
        fPage.fHorizontalScaling := ts^.HorizontalScaling;
        fPage.fLeading := ts^.Leading;
        fLineWidth := ts^.LineWidth; // as Q restores w
      end;
  end;
  if fCTMDepth > fGStateDepth + 1 then
    fCTMDepth := 0; // the q which saved the untransformed CTM was restored
  if fContents <> nil then
    fContents.Writer.Add('Q'#10);
end;

procedure TPdfCanvas.ReselectFont;
begin
  // the q saved no font: text after Q needs one (ISO 32000-1 table 105) -
  // the page still holds the last one selected
  if fFontReselect and
     (fPage <> nil) and
     (fPage.fFont <> nil) then
    SetPdfFont(fPage.fFont, fPage.fFontSize);
end;

procedure TPdfCanvas.ConcatToCTM(a, b, c, d, e, f: single; Decimals: cardinal);
begin
  if fCTMDepth = 0 then
    fCTMDepth := fGStateDepth + 1;
  if fContents <> nil then
    fContents.Writer.AddWithSpace(a, Decimals).AddWithSpace(b, Decimals).
      AddWithSpace(c, Decimals).AddWithSpace(d, Decimals).
      AddWithSpace(e, Decimals).AddWithSpace(f, Decimals).Add('cm'#10);
end;


// General Graphics State

procedure TPdfCanvas.SetFlat(flatness: byte);
begin
  if fContents <> nil then
    fContents.Writer.Add(flatness).Add(' i'#10);
end;

procedure TPdfCanvas.SetLineCap(linecap: TLineCapStyle);
begin
  if fContents <> nil then
    fContents.Writer.Add(ord(linecap)).Add(' J'#10);
end;

procedure TPdfCanvas.SetDash(const aarray: array of integer; phase: integer);
var
  i: integer;
begin
  if fContents = nil then
    exit;
  fContents.Writer.Add('[');
  if (high(aarray) >= 0) and
     (aarray[0] <> 0) then
    for i := 0 to high(aarray) do
      fContents.Writer.AddWithSpace(aarray[i]);
  fContents.Writer.Add('] ').Add(phase).Add(' d'#10);
end;

procedure TPdfCanvas.SetLineJoin(linejoin: TLineJoinStyle);
begin
  if fContents <> nil then
    fContents.Writer.Add(ord(linejoin)).Add(' j'#10);
end;

procedure TPdfCanvas.SetLineWidth(linewidth: single);
begin
  fLineWidth := linewidth;
  if fContents <> nil then
    fContents.Writer.AddWithSpace(linewidth).Add('w'#10);
end;

procedure TPdfCanvas.SetMiterLimit(miterlimit: single);
begin
  if fContents <> nil then
    fContents.Writer.AddWithSpace(miterlimit).Add('M'#10);
end;


// Paths

procedure TPdfCanvas.MoveTo(x, y: single);
begin
  BeginPathArtifact;
  ExtendFigurePoint(x, y);
  if fContents <> nil then
    fContents.Writer.AddWithSpace(x).AddWithSpace(y).Add('m'#10);
end;

procedure TPdfCanvas.LineTo(x, y: single);
begin
  BeginPathArtifact;
  ExtendFigurePoint(x, y);
  if fContents <> nil then
    fContents.Writer.AddWithSpace(x).AddWithSpace(y).Add('l'#10);
end;

procedure TPdfCanvas.CurveToC(x1, y1, x2, y2, x3, y3: single);
begin
  BeginPathArtifact;
  ExtendFigurePoint(x1, y1);
  ExtendFigurePoint(x2, y2);
  ExtendFigurePoint(x3, y3);
  if fContents <> nil then
    fContents.Writer.AddWithSpace(x1).AddWithSpace(y1).
      AddWithSpace(x2).AddWithSpace(y2).
      AddWithSpace(x3).AddWithSpace(y3).Add('c'#10);
end;

procedure TPdfCanvas.CurveToV(x2, y2, x3, y3: single);
begin
  BeginPathArtifact;
  ExtendFigurePoint(x2, y2);
  ExtendFigurePoint(x3, y3);
  if fContents <> nil then
    fContents.Writer.AddWithSpace(x2).AddWithSpace(y2).
      AddWithSpace(x3).AddWithSpace(y3).Add('v'#10);
end;

procedure TPdfCanvas.CurveToY(x1, y1, x3, y3: single);
begin
  BeginPathArtifact;
  ExtendFigurePoint(x1, y1);
  ExtendFigurePoint(x3, y3);
  if fContents <> nil then
    fContents.Writer.AddWithSpace(x1).AddWithSpace(y1).
      AddWithSpace(x3).AddWithSpace(y3).Add('y'#10);
end;

procedure TPdfCanvas.Rectangle(x, y, width, height: single);
begin
  BeginPathArtifact;
  ExtendFigurePoint(x, y);
  ExtendFigurePoint(x + width, y + height);
  if fContents <> nil then
    fContents.Writer.AddWithSpace(x).AddWithSpace(y).
      AddWithSpace(width).AddWithSpace(height).Add('re'#10);
end;

procedure TPdfCanvas.Closepath;
begin
  if fContents <> nil then
    fContents.Writer.Add('h'#10);
end;

procedure TPdfCanvas.NewPath;
begin
  if fContents <> nil then
    fContents.Writer.Add('n'#10);
  EndPathArtifact;
end;

procedure TPdfCanvas.Stroke;
begin
  if fContents <> nil then
    fContents.Writer.Add('S'#10);
  EndPathArtifact;
end;

procedure TPdfCanvas.ClosePathStroke;
begin
  if fContents <> nil then
    fContents.Writer.Add('s'#10);
  EndPathArtifact;
end;

procedure TPdfCanvas.Fill;
begin
  if fContents <> nil then
    fContents.Writer.Add('f'#10);
  EndPathArtifact;
end;

procedure TPdfCanvas.Eofill;
begin
  if fContents <> nil then
    fContents.Writer.Add('f*'#10);
  EndPathArtifact;
end;

procedure TPdfCanvas.FillStroke;
begin
  if fContents <> nil then
    fContents.Writer.Add('B'#10);
  EndPathArtifact;
end;

procedure TPdfCanvas.ClosepathFillStroke;
begin
  if fContents <> nil then
    fContents.Writer.Add('b'#10);
  EndPathArtifact;
end;

procedure TPdfCanvas.EofillStroke;
begin
  if fContents <> nil then
    fContents.Writer.Add('B*'#10);
  EndPathArtifact;
end;

procedure TPdfCanvas.ClosepathEofillStroke;
begin
  if fContents <> nil then
    fContents.Writer.Add('b*'#10);
  EndPathArtifact;
end;

procedure TPdfCanvas.Clip;
begin
  if fContents <> nil then
    fContents.Writer.Add('W'#10);
end;

procedure TPdfCanvas.Eoclip;
begin
  if fContents <> nil then
    fContents.Writer.Add('W*'#10);
end;


// Text handling

procedure TPdfCanvas.SetCharSpace(charSpace: single);
begin
  if fPage.CharSpace = charSpace then
    exit;
  fPage.SetCharSpace(charSpace);
  if fContents <> nil then
    fContents.Writer.AddWithSpace(charSpace).Add('Tc'#10);
end;

procedure TPdfCanvas.SetWordSpace(wordSpace: single);
begin
  if fPage.WordSpace = wordSpace then
    exit;
  fPage.SetWordSpace(wordSpace);
  if fContents <> nil then
    fContents.Writer.AddWithSpace(wordSpace).Add('Tw'#10);
end;

procedure TPdfCanvas.SetHorizontalScaling(hScaling: single);
begin
  if fPage.fHorizontalScaling = hScaling then
    exit;
  // the value given, not the one TPdfPage.HorizontalScaling clamps to
  // 10..300: TextWidth measures with it and the next call compares with it
  fPage.fHorizontalScaling := hScaling;
  if fContents <> nil then
    fContents.Writer.Add(hScaling).Add(' Tz'#10);
end;

procedure TPdfCanvas.SetLeading(leading: single);
begin
  if fPage.Leading = leading then
    exit;
  fPage.SetLeading(leading);
  if fContents <> nil then
    fContents.Writer.AddWithSpace(leading).Add('TL'#10);
end;

procedure TPdfCanvas.SetFontAndSize(const fontshortcut: PdfString; size: single);
begin
  if fContents <> nil then
    fContents.Writer.Add('/').Add(fontshortcut).
      Add(' ').AddWithSpace(size).Add('Tf'#10);
end;

procedure TPdfCanvas.SetTextRenderingMode(mode: TTextRenderingMode);
begin
  if fContents <> nil then
    fContents.Writer.Add(ord(mode)).Add(' Tr'#10);
end;

procedure TPdfCanvas.SetTextRise(rise: single);
begin
  if fContents <> nil then
    fContents.Writer.AddWithSpace(rise).Add('Ts'#10);
end;

procedure TPdfCanvas.BeginText;
begin
  if fContents <> nil then
    fContents.Writer.Add('BT'#10);
end;

procedure TPdfCanvas.EndText;
begin
  if fContents <> nil then
    fContents.Writer.Add('ET'#10);
end;

procedure TPdfCanvas.MoveTextPoint(tx, ty: single);
begin
  if fContents <> nil then
    fContents.Writer.AddWithSpace(tx).AddWithSpace(ty).Add('Td'#10);
end;

procedure TPdfCanvas.SetTextMatrix(a, b, c, d, x, y: single);
begin
  if fContents <> nil then
    fContents.Writer.AddWithSpace(a).AddWithSpace(b).AddWithSpace(c).
      AddWithSpace(d).AddWithSpace(x).AddWithSpace(y).Add('Tm'#10);
end;

procedure TPdfCanvas.MoveToNextLine;
begin
  if fContents <> nil then
    fContents.Writer.Add('T*'#10);
end;

{$ifdef HASVARUSTRING}

procedure TPdfCanvas.ShowText(const text: UnicodeString; NextLine: boolean);
begin // direct call of the unicode text drawing method below
  ShowText(pointer(text), NextLine);
end;

{$endif HASVARUSTRING}

// true if the face lacks a character of a WinAnsi text: the Unicode path
// draws it, where it falls back
function WinAnsiTextMissing(Ttf: TPdfFontTrueType; const Text: PdfString): boolean;
var
  i: PtrInt;
begin
  result := true;
  if not Ttf.IsSymbolic then
    for i := 1 to length(Text) do
      if Ttf.WinAnsiMissing(ord(Text[i])) then
        exit;
  result := false;
end;

procedure TPdfCanvas.ShowText(const text: PdfString; NextLine: boolean);
var
  tmp: TSynTempBuffer;
  p: PUtf8Char;
  d: PWideChar;
begin
  ReselectFont;
  if (fContents <> nil) and
     (text <> '') then
    if fDoc.PdfStringIsUtf8(text) then
    begin
      // no WinAnsi codes: drawn from the characters, decoded as
      // TPdfPage.CharWidthAt measures them
      tmp.Init(length(text) * 2 + 2);
      try
        p := pointer(text);
        d := tmp.buf;
        while p^ <> #0 do
          inc(d, Utf8CharToUtf16(p, d));
        d^ := #0;
        fContents.Writer.AddUnicodeHexText(
          tmp.buf, d - PWideChar(tmp.buf), NextLine, self);
      finally
        tmp.Done;
      end;
    end
    else if ((fDoc.fCharSet = ANSI_CHARSET) or
        IsAnsiCompatible(text)) and
       ((fPage.fFont.FTrueTypeFontsIndex = 0) or
        not (TPdfFontTrueType(fPage.fFont).Type0Only or
             WinAnsiTextMissing(TPdfFontTrueType(fPage.fFont), text))) then
    begin
      if fPage.Font.Unicode and
         (fPage.fFont.FTrueTypeFontsIndex <> 0) then
        SetPdfFont(TPdfFontTrueType(fPage.Font).WinAnsiFont, fPage.FontSize);
      fContents.Writer.Add('(').AddEscapeText(pointer(text), fPage.Font).
        Add(')').Add(SHOWTEXTCMD[NextLine])
    end
    else
    begin
      if fPage.fFont.FTrueTypeFontsIndex <> 0 then
        // write TrueType text after conversion to unicode
        fContents.Writer.AddToUnicodeHexText(text, NextLine, self)
      else
        // this standard font should expect MBCS encoding
        fContents.Writer.Add('<').AddHex(text).Add('>').
          Add(SHOWTEXTCMD[NextLine]);
    end;
end;

procedure TPdfCanvas.ShowText(PW: PWideChar; NextLine: boolean);
begin
  ReselectFont;
  if fContents <> nil then
    fContents.Writer.AddUnicodeHexText(PW, StrLenW(PW), NextLine, self);
end;

procedure TPdfCanvas.ShowGlyph(PW: PWord; Count: integer);
begin
  ReselectFont;
  if fContents <> nil then
    fContents.Writer.AddGlyphs(PW, Count, self);
end;

procedure TPdfCanvas.ExecuteXObject(const xObject: PdfString);
begin
  // an image outside a Figure region is decoration as well
  BeginPathArtifact;
  if fContents <> nil then
    // escaped as TPdfName escapes the /XObject key: a name may hold a space
    fContents.Writer.Add('/').AddEscapeName(pointer(xObject)).Add(' Do'#10);
  EndPathArtifact;
end;

procedure TPdfCanvas.SetRGBFillColor(Value: TPdfColor);
begin
  if fContents <> nil then
    fContents.Writer.AddColorStr(Value).Add('rg'#10);
end;

procedure TPdfCanvas.SetRGBStrokeColor(Value: TPdfColor);
begin
  if fContents <> nil then
    fContents.Writer.AddColorStr(Value).Add('RG'#10);
end;

procedure TPdfCanvas.CheckCmykAllowed;
begin
  if (fDoc <> nil) and
     (fDoc.fPdfA <> pdfaNone) then
    raise EPdfInvalidOperation.Create(
      'DeviceCMYK under PDF/A: the output intent is RGB - use an RGB color');
end;

procedure TPdfCanvas.SetCMYKFillColor(C, M, Y, K: integer);
begin
  CheckCmykAllowed;
  if fContents <> nil then
    fContents.Writer.AddWithSpace(C / 100).AddWithSpace(M / 100).
      AddWithSpace(Y / 100).AddWithSpace(K / 100).Add('k'#10);
end;

procedure TPdfCanvas.SetCMYKStrokeColor(C, M, Y, K: integer);
begin
  CheckCmykAllowed;
  if fContents <> nil then
    fContents.Writer.AddWithSpace(C / 100).AddWithSpace(M / 100).
      AddWithSpace(Y / 100).AddWithSpace(K / 100).Add('K'#10);
end;

procedure TPdfCanvas.SetFillAlpha(Value: single);
var
  gsName: PdfString;
  extGs: TPdfDictionary;
  gsDict: TPdfDictionary;
  intVal: integer;
begin
  if fContents = nil then
    exit;
  fDoc.NeedFileFormat(pdf14); // /ca and /CA are PDF 1.4 entries
  if Value < 0 then
    Value := 0
  else if Value > 1 then
    Value := 1;
  intVal := round(Value * 100);
  gsName := 'Fca' + PdfString(IntToStr(intVal));
  extGs := fPage.GetResources('ExtGState');
  if extGs = nil then
  begin
    extGs := TPdfDictionary.Create(fDoc.fXRef);
    fPage.PdfDictionaryByName('Resources').AddItem('ExtGState', extGs);
  end;
  if extGs.ValueByName(gsName) = nil then
  begin
    gsDict := TPdfDictionary.Create(fDoc.fXRef);
    gsDict.AddItem('Type', 'ExtGState');
    gsDict.AddItem('ca', TPdfReal.Create(Value));
    extGs.AddItem(gsName, gsDict);
  end;
  fContents.Writer.Add('/').Add(gsName).Add(' gs'#10);
end;

procedure TPdfCanvas.SetStrokeAlpha(Value: single);
var
  gsName: PdfString;
  extGs: TPdfDictionary;
  gsDict: TPdfDictionary;
  intVal: integer;
begin
  if fContents = nil then
    exit;
  fDoc.NeedFileFormat(pdf14); // /ca and /CA are PDF 1.4 entries
  if Value < 0 then
    Value := 0
  else if Value > 1 then
    Value := 1;
  intVal := round(Value * 100);
  gsName := 'SCA' + PdfString(IntToStr(intVal));
  extGs := fPage.GetResources('ExtGState');
  if extGs = nil then
  begin
    extGs := TPdfDictionary.Create(fDoc.fXRef);
    fPage.PdfDictionaryByName('Resources').AddItem('ExtGState', extGs);
  end;
  if extGs.ValueByName(gsName) = nil then
  begin
    gsDict := TPdfDictionary.Create(fDoc.fXRef);
    gsDict.AddItem('Type', 'ExtGState');
    gsDict.AddItem('CA', TPdfReal.Create(Value));
    extGs.AddItem(gsName, gsDict);
  end;
  fContents.Writer.Add('/').Add(gsName).Add(' gs'#10);
end;

function TPdfCanvas.TextWidth(const Text: PdfString): single;
begin
  result := fPage.TextWidth(Text);
end;

function TPdfCanvas.UnicodeTextWidth(PW: PWideChar): single;
var
  w: integer;
begin
  w := 0;
  if PW <> nil then
    while PW^ <> #0 do
    begin
      inc(w, UnicodeCharWidth(fPage.fFont, PW^));
      inc(PW);
    end;
  result := (w * fPage.fFontSize) / 1000;
end;

function TPdfCanvas.MeasureText(const Text: PdfString; AWidth: single): integer;
begin
  result := fPage.MeasureText(Text, AWidth);
end;

const
  // see http://paste.lisp.org/display/1105
  BEZIER: single = 0.55228477716; // = 4/3 * (sqrt(2) - 1);

procedure TPdfCanvas.Ellipse(x, y, width, height: single);
var
  w2, h2, xw2, yh2: single;
begin
  w2 := width / 2;
  h2 := height / 2;
  xw2 := x + w2;
  yh2 := y + h2;
  MoveTo(x, yh2);
  CurveToC(x, yh2 - h2 * BEZIER, xw2 - w2 * BEZIER, y, xw2, y);
  CurveToC(xw2 + w2 * BEZIER, y, x + width, yh2 - h2 * BEZIER, x + width, yh2);
  CurveToC(x + width, yh2 + h2 * BEZIER, xw2 + w2 * BEZIER, y + height, xw2, y + height);
  CurveToC(xw2 - w2 * BEZIER, y + height, x, yh2 + h2 * BEZIER, x, yh2);
end;

procedure TPdfCanvas.RoundRect(x1, y1, x2, y2, cx, cy: single);
var
  half: single;
begin
  cx := cx / 2;
  cy := cy / 2;
  // a corner larger than the box is clamped per axis: the path stays inside
  half := abs(x2 - x1) / 2;
  if abs(cx) > half then
    if cx < 0 then
      cx := -half
    else
      cx := half;
  half := abs(y2 - y1) / 2;
  if abs(cy) > half then
    if cy < 0 then
      cy := -half
    else
      cy := half;
  MoveTo(x1 + cx, y1);
  LineTo(x2 - cx, y1);
  CurveToC(x2 - cx + BEZIER * cx, y1, x2, y1 + cy - BEZIER * cy, x2, y1 + cy);
  LineTo(x2, y2 - cy);
  CurveToC(x2, y2 - cy + BEZIER * cy, x2 - cx + BEZIER * cx, y2, x2 - cx, y2);
  LineTo(x1 + cx, y2);
  CurveToC(x1 + cx - BEZIER * cx, y2, x1, y2 - cy + BEZIER * cy, x1, y2 - cy);
  LineTo(x1, y1 + cy);
  CurveToC(x1, y1 + cy - BEZIER * cy, x1 + cx - BEZIER * cx, y1, x1 + cx, y1);
  ClosePath;
end;

function TPdfCanvas.GetNextWord(const S: PdfString; var Index: integer): PdfString;
var
  ln, i: PtrInt;
begin
  // getting a word from text
  result := '';
  ln := Length(S);
  if Index > ln then
    exit;
  i := Index;
  while true do
    if ((S[i] = #10) and
        (S[i - 1] = #13)) or
       (S[i] = ' ') then
    begin
      result := copy(S, Index, i - (Index - 1));
      break;
    end
    else if i >= ln then
    begin
      result := copy(S, Index, i - (Index - 1));
      break;
    end
    else if (SysLocale.PriLangID = LANG_JAPANESE) and
            (fDoc.fCodePage = 932) then // ByteType reads the system's
      if ByteType(pointer(S), i - 1) = mbTrailByte then
        if (S[i + 1] <> #129) or
           not (S[i + 2] in [#65, #66]) then
        begin
          result := copy(S, Index, i - (Index - 1));
          break;
        end
        else
          inc(i)
      else if (i < ln) and
              (ByteType(pointer(S), i) = mbLeadByte) then
      begin
        result := copy(S, Index, i - (Index - 1));
        break;
      end
      else
        inc(i)
    else
      inc(i);
  Index := i + 1;
end;

function TPdfCanvas.GetDoc: TPdfDocument;
begin
  if fDoc <> nil then
    result := fDoc
  else
    raise EPdfInvalidOperation.Create('GetDoc');
end;

function TPdfCanvas.ViewOffsetX(X: single): single;
begin
  result := (((X - fWinOrg.X) * fViewSize.cx / fWinSize.cx) + fViewOrg.X)
end;

function TPdfCanvas.ViewOffsetY(Y: single): single;
begin
  result := ((Y - fWinOrg.Y) * fViewSize.cy / fWinSize.cy) + fViewOrg.Y
end;

// GDI maps world -> page -> device: the world scale and move first, then
// the window and viewport (they were applied the other way round)
function TPdfCanvas.I2X(X: integer): single;
begin
  result := fOffsetXDef +
            ViewOffsetX(fWorldOffsetX + X * fWorldFactorX) * fDevScaleX
end;

function TPdfCanvas.I2Y(Y: integer): single;
begin
  result := fPage.GetPageHeight - fOffsetYDef -
            ViewOffsetY(fWorldOffsetY + Y * fWorldFactorY) * fDevScaleY
end;

function TPdfCanvas.S2X(X: single): single;
begin
  result := fOffsetXDef +
            ViewOffsetX(fWorldOffsetX + X * fWorldFactorX) * fDevScaleX;
end;

function TPdfCanvas.S2Y(Y: single): single;
begin
  result := fPage.GetPageHeight - fOffsetYDef -
            ViewOffsetY(fWorldOffsetY + Y * fWorldFactorY) * fDevScaleY;
end;

procedure TPdfCanvas.LineToI(x, y: integer);
begin
  LineTo(I2X(x), I2Y(y));
end;

procedure TPdfCanvas.MoveToI(x, y: integer);
begin
  MoveTo(I2X(x), I2Y(y));
end;

procedure TPdfCanvas.CurveToCI(x1, y1, x2, y2, x3, y3: integer);
begin
  CurveToC(I2X(x1), I2Y(y1), I2X(x2), I2Y(y2), I2X(x3), I2Y(y3));
end;

procedure TPdfCanvas.MoveToS(x, y: single);
begin
  MoveTo(S2X(x), S2Y(y));
end;

procedure TPdfCanvas.LineToS(x, y: single);
begin
  LineTo(S2X(x), S2Y(y));
end;

procedure TPdfCanvas.RoundRectI(x1, y1, x2, y2, cx, cy: integer);
var
  r: TPdfRect;
begin
  // the corner size goes through the same window/viewport mapping as the
  // coordinates (MM_ANISOTROPIC metafiles), and the GDI box is
  // inclusive-inclusive - see BoxInclI
  r.Left   := I2X(x1);
  r.Right  := I2X(x2);
  r.Top    := I2Y(y1);
  r.Bottom := I2Y(y2);
  AddDevicePixel(r);
  RoundRect(r.Left, r.Bottom, r.Right, r.Top,
    Abs(I2X(x1 + cx) - I2X(x1)), -Abs(I2Y(y1 + cy) - I2Y(y1)));
end;

procedure TPdfCanvas.ArcI(centerx, centery, W, H, Sx, Sy, Ex, Ey: integer;
  clockwise: boolean; arctype: TPdfCanvasArcType; var position: TPoint);
var
  res: teaDrawArray;
  i: PtrInt;
begin
  if CalcCurveArcData(
       centerx, centery, W, H, Sx, Sy, Ex, Ey, clockwise, arctype, res) then
    for i := 0 to high(res) do
      case res[i].res of
        caMoveto:
          MoveTo(S2X(res[i].pts[0].x), S2Y(res[i].pts[0].Y));
        caLine:
          LineTo(S2X(res[i].pts[0].x), S2Y(res[i].pts[0].Y));
        caCurve:
          CurveToC(S2X(res[i].pts[0].x), S2Y(res[i].pts[0].Y),
            S2X(res[i].pts[1].x), S2Y(res[i].pts[1].Y),
            S2X(res[i].pts[2].x), S2Y(res[i].pts[2].Y));
        caPosition:
          begin
            position.x := round(res[i].pts[0].x);
            position.y := round(res[i].pts[0].Y);
          end;
      end;
end;

procedure TPdfCanvas.PointI(x, y: single);
begin
  Rectangle(S2X(x), S2Y(y), 1E-2, 1E-2);
  // use small width/height size of 1E-2 because of rounding to two decimals
end;

function TPdfCanvas.BoxI(const Box: TRect; Normalize: boolean): TPdfBox;
var
  r: TPdfRect;
begin
  // to PDF coordinates conversion
  r := RectI(Box, Normalize);
  result.Width  := r.Right - r.Left;
  result.Height := r.Bottom - r.Top;
  result.Left   := r.Left;
  result.Top    := r.Top;
end;

function TPdfCanvas.RectI(const Rect: TRect; Normalize: boolean): TPdfRect;
begin
  result.Left   := I2X(Rect.Left);
  result.Right  := I2X(Rect.Right - 1);
  result.Top    := I2Y(Rect.Top);
  result.Bottom := I2Y(Rect.Bottom - 1);
  if Normalize then
    NormalizeRect(result);
end;

function TPdfCanvas.DevPixelX: single;
begin
  if (fViewSize.cx <> 0) and
     (fWinSize.cx <> 0) then
    result := fWinSize.cx / fViewSize.cx
  else
    result := 1;
end;

function TPdfCanvas.DevPixelY: single;
begin
  if (fViewSize.cy <> 0) and
     (fWinSize.cy <> 0) then
    result := fWinSize.cy / fViewSize.cy
  else
    result := 1;
end;

function PdfRectToBox(r: TPdfRect): TPdfBox;
begin
  NormalizeRect(r);
  result.Left   := r.Left;
  result.Top    := r.Top;
  result.Width  := r.Right - r.Left;
  result.Height := r.Bottom - r.Top;
end;

// GDI paints Rectangle/Ellipse with their right and bottom edges: one DEVICE
// pixel more on the device's right and bottom, however the box was recorded
// (one device pixel inside in GM_COMPATIBLE, as called in GM_ADVANCED) and
// the map mode mirrored - a logical unit of the map mode was wrong under a
// world scale; a negative render scale puts the device's right at the left
procedure TPdfCanvas.AddDevicePixel(var r: TPdfRect);
begin
  NormalizeRect(r);
  if fDevScaleX >= 0 then
    r.Right := r.Right + fDevScaleX
  else
    r.Left := r.Left + fDevScaleX;
  if fDevScaleY >= 0 then
    r.Top := r.Top - fDevScaleY // PDF Y goes up: the device's bottom
  else
    r.Bottom := r.Bottom - fDevScaleY;
end;

function TPdfCanvas.BoxInclI(Box: TRect): TPdfBox;
var
  r: TPdfRect;
begin
  r.Left   := I2X(Box.Left);
  r.Right  := I2X(Box.Right);
  r.Top    := I2Y(Box.Top);
  r.Bottom := I2Y(Box.Bottom);
  AddDevicePixel(r);
  result := PdfRectToBox(r);
end;

// FillRect() boxes are exclusive: no pixel nor unit to remove
function TPdfCanvas.BoxExclI(Box: TRect): TPdfBox;
var
  r: TPdfRect;
begin
  NormalizeRect(Box);
  r.Left   := I2X(Box.Left);
  r.Right  := I2X(Box.Right);
  r.Top    := I2Y(Box.Top);
  r.Bottom := I2Y(Box.Bottom);
  result := PdfRectToBox(r);
end;

procedure TPdfCanvas.BeginMarkedContent(Group: TPdfOptionalContentGroup);
var
  r, p: TPdfDictionary;
  id: PdfString;
begin
  if (fContents = nil) or
     not fDoc.UseOptionalContent then
    exit;
  if Group <> nil then
  begin
    id := 'oc' + UInt32ToPdfString(Group.ObjectNumber);
    // register Group in page r p
    r := fPage.PdfDictionaryByName('Resources');
    if r <> nil then
    begin
      p := r.PdfDictionaryByName('Properties');
      if p = nil then
      begin
        p := TPdfDictionary.Create(fDoc.fXRef);
        r.AddItem('Properties', p);
      end;
      if p <> nil then
        p.AddItem(id, Group);
    end;
    fContents.Writer.Add('/OC /').Add(id).Add(' BDC'#10);
  end
  else
    fContents.Writer.Add('/OC BMC'#10);
  inc(fMarkedContentDepth);
end;

procedure TPdfCanvas.EndMarkedContent;
begin
  if (fContents <> nil) and
     fDoc.UseOptionalContent then
  begin
    fContents.Writer.Add('EMC'#10);
    if fMarkedContentDepth > 0 then
      dec(fMarkedContentDepth);
  end;
end;


procedure TPdfCanvas.CheckStructOnPage;
begin
  if self <> fDoc.fCanvas then
    raise EPdfInvalidOperation.Create('Tagged content inside a form ' +
      'XObject is not supported: draw it on the page canvas');
end;

procedure TPdfCanvas.BeginStructContent(ARole: TPdfStructRole;
  const AAltText: RawUtf8);
var
  mcid: integer;
  elem: TPdfStructElement;
  ansi, utf16: RawByteString;
begin
  if (fContents = nil) or not fDoc.fTagged then
    exit;
  CheckStructOnPage;
  elem := TPdfStructElement.Create;
  elem.Role := ARole;
  elem.AltText := AAltText;
  elem.PageIndex := fPage.fStructParents;
  fDoc.fStructElems.Add(elem);
  // link into the currently open element, so the nesting is preserved
  if fDoc.fStructStack.Count > 0 then
    TPdfStructElement(fDoc.fStructStack.List[fDoc.fStructStack.Count - 1]).
      AddKid(elem);
  fDoc.fStructStack.Add(elem);
  if PDF_STRUCT_CONTAINER[ARole] then
    exit; // a container groups kids only: no marked-content region, no MCID
  mcid := fPage.fCurrentMCID;
  inc(fPage.fCurrentMCID);
  elem.AddMCID(mcid, fPage.fStructParents);
  elem.RegionOpen := true;
  fContents.Writer.Add('/').Add(PDF_STRUCT_ROLE[ARole]).
    Add(' <</MCID ').Add(mcid);
  if AAltText <> '' then
  begin
    // /Alt holds a PDF string - a literal one with its parenthesis and its
    // escaping (ISO 32000-1 7.3.4.2), or a hexadecimal UTF-16BE one - bare
    // text is no valid dictionary value; same
    // encoding rule as TPdfTextUtf8, but
    // AddEscape instead of AddEscapeContent: a content stream is encrypted as a
    // whole, so its strings must not be encrypted a second time
    fContents.Writer.Add(' /Alt ');
    if PdfDocLiteral(pointer(AAltText)) then
    begin
      ansi := Utf8ToWinAnsi(AAltText);
      fContents.Writer.Add('(').
        AddEscape(pointer(ansi), length(ansi)).Add(')');
    end
    else
    begin
      utf16 := Utf8DecodeToUnicodeRawByteString(AAltText);
      fContents.Writer.Add('<FEFF').
        AddUnicodeHex(pointer(utf16), length(utf16) shr 1).Add('>');
    end;
  end;
  fContents.Writer.Add('>> BDC'#10);
end;

procedure TPdfCanvas.BeginStructGroup(ARole: TPdfStructRole);
var
  elem: TPdfStructElement;
begin
  if (fContents = nil) or not fDoc.fTagged then
    exit;
  CheckStructOnPage;
  elem := TPdfStructElement.Create;
  elem.Role := ARole;
  elem.PageIndex := fPage.fStructParents;
  fDoc.fStructElems.Add(elem);
  if fDoc.fStructStack.Count > 0 then
    TPdfStructElement(fDoc.fStructStack.List[fDoc.fStructStack.Count - 1]).
      AddKid(elem);
  fDoc.fStructStack.Add(elem);
  // no BDC and no MCID: ContinueStructContent adds them when content follows
end;

procedure TPdfCanvas.ContinueStructContent;
var
  mcid: integer;
  elem: TPdfStructElement;
begin
  if (fContents = nil) or
     not fDoc.fTagged then
    exit;
  CheckStructOnPage;
  if fDoc.fStructStack.Count = 0 then
    exit;
  elem := TPdfStructElement(fDoc.fStructStack.List[fDoc.fStructStack.Count - 1]);
  if elem.RegionOpen or
     PDF_STRUCT_CONTAINER[elem.Role] then
    exit;
  mcid := fPage.fCurrentMCID;
  inc(fPage.fCurrentMCID);
  elem.AddMCID(mcid, fPage.fStructParents);
  elem.RegionOpen := true;
  fContents.Writer.Add('/').Add(PDF_STRUCT_ROLE[elem.Role]).
    Add(' <</MCID ').Add(mcid).Add('>> BDC'#10);
end;

procedure TPdfCanvas.SuspendStructContent;
var
  elem: TPdfStructElement;
begin
  if (fContents = nil) or
     not fDoc.fTagged or
     (fDoc.fStructStack.Count = 0) then
    exit;
  elem := TPdfStructElement(fDoc.fStructStack.List[fDoc.fStructStack.Count - 1]);
  if not elem.RegionOpen then
    exit;
  elem.RegionOpen := false;
  fContents.Writer.Add('EMC'#10);
end;

function TPdfCanvas.LastStructContent: integer;
begin
  if (fContents = nil) or
     not fDoc.fTagged or
     (fDoc.fStructElems.Count = 0) then
    result := -1
  else
    result := fDoc.fStructElems.Count - 1;
end;

procedure TPdfCanvas.ResumeStructContent(AStructIndex: integer;
  AOpenRegion: boolean);
var
  mcid: integer;
  elem: TPdfStructElement;
begin
  if (fContents = nil) or not fDoc.fTagged then
    exit;
  CheckStructOnPage;
  if cardinal(AStructIndex) >= cardinal(fDoc.fStructElems.Count) then
    raise EPdfInvalidOperation.CreateUtf8(
      'ResumeStructContent(%): no such struct element', [AStructIndex]);
  elem := TPdfStructElement(fDoc.fStructElems[AStructIndex]);
  if PDF_STRUCT_CONTAINER[elem.Role] then
    raise EPdfInvalidOperation.CreateUtf8(
      'ResumeStructContent: % is a container', [PDF_STRUCT_ROLE[elem.Role]]);
  // the element is reopened as-is: its parent link and kids stay untouched
  fDoc.fStructStack.Add(elem);
  if not AOpenRegion then
    exit;
  mcid := fPage.fCurrentMCID;
  inc(fPage.fCurrentMCID);
  elem.AddMCID(mcid, fPage.fStructParents);
  elem.RegionOpen := true;
  fContents.Writer.Add('/').Add(PDF_STRUCT_ROLE[elem.Role]).
    Add(' <</MCID ').Add(mcid).Add('>> BDC'#10);
end;

procedure TPdfCanvas.EndStructContent;
var
  elem: TPdfStructElement;
begin
  if (fContents = nil) or not fDoc.fTagged then
    exit;
  if fDoc.fStructStack.Count = 0 then
    raise EPdfInvalidOperation.Create(
      'EndStructContent without matching BeginStructContent');
  elem := TPdfStructElement(fDoc.fStructStack.List[fDoc.fStructStack.Count - 1]);
  fDoc.fStructStack.Delete(fDoc.fStructStack.Count - 1);
  if elem.RegionOpen then
  begin
    elem.RegionOpen := false;
    fContents.Writer.Add('EMC'#10);
  end;
end;


function TPdfCanvas.InMarkedContent: boolean;
var
  i: PtrInt;
begin
  result := true;
  if fArtifactOpen or
     fPathArtifact then
    exit;
  for i := 0 to fDoc.fStructStack.Count - 1 do
    if TPdfStructElement(fDoc.fStructStack.List[i]).RegionOpen then
      exit;
  result := false;
end;

procedure TPdfCanvas.BeginPathArtifact;
begin
  if (fContents = nil) or
     not fDoc.fTagged or
     InMarkedContent then
    exit; // inside a region, e.g. a Figure, the path is real content
  fPathArtifact := true;
  fContents.Writer.Add('/Artifact BMC'#10);
end;

procedure TPdfCanvas.EndPathArtifact;
begin
  if not fPathArtifact then
    exit;
  fPathArtifact := false;
  if fContents <> nil then
    fContents.Writer.Add('EMC'#10);
end;

procedure TPdfCanvas.ExtendFigure(x1, y1, x2, y2: single);
var
  i: PtrInt;
  elem: TPdfStructElement;
begin
  if not fDoc.fTagged or
     (fCTMDepth <> 0) then
    exit;
  for i := 0 to fDoc.fStructStack.Count - 1 do
  begin
    elem := TPdfStructElement(fDoc.fStructStack.List[i]);
    if elem.Role in [psrFigure, psrTable] then
      elem.ExtendBBox(x1, y1, x2, y2, fPage.fStructParents);
  end;
end;

procedure TPdfCanvas.ExtendFigurePoint(x, y: single);
var
  half: single;
begin
  half := fLineWidth / 2;
  ExtendFigure(x - half, y - half, x + half, y + half);
end;

procedure TPdfCanvas.BeginArtifact;
begin
  if (fContents = nil) or
     not fDoc.fTagged then
    exit;
  if InMarkedContent then
    raise EPdfInvalidOperation.Create(
      'BeginArtifact inside an open marked-content sequence');
  fArtifactOpen := true;
  fContents.Writer.Add('/Artifact BMC'#10);
end;

procedure TPdfCanvas.EndArtifact;
begin
  if (fContents = nil) or
     not fDoc.fTagged then
    exit;
  if not fArtifactOpen then
    raise EPdfInvalidOperation.Create('EndArtifact without BeginArtifact');
  fArtifactOpen := false;
  fContents.Writer.Add('EMC'#10);
end;


{ TPdfDictionaryWrapper }

procedure TPdfDictionaryWrapper.SetData(AData: TPdfDictionary);
begin
  fData := AData;
  if fData <> nil then
    fData.fSaveAtTheEnd := true;
end;

function TPdfDictionaryWrapper.GetHasData: boolean;
begin
  result := fData <> nil;
end;


{ TPdfInfo }

procedure TPdfInfo.SetAuthor(const Value: string);
begin
  fData.AddItemTextString('Author', Value);
end;

procedure TPdfInfo.SetCreationDate(Value: TDateTime);
begin
  fData.AddItemText('CreationDate', DateTimeToPdfDate(Value));
end;

procedure TPdfInfo.SetModDate(Value: TDateTime);
begin
  fData.AddItemText('ModDate', DateTimeToPdfDate(Value));
end;

procedure TPdfInfo.SetCreator(const Value: string);
begin
  fData.AddItemTextString('Creator', Value);
end;

procedure TPdfInfo.SetTitle(const Value: string);
begin
  fData.AddItemTextString('Title', Value);
end;

procedure TPdfInfo.SetSubject(const Value: string);
begin
  fData.AddItemTextString('Subject', Value);
end;

procedure TPdfInfo.SetKeywords(const Value: string);
begin
  fData.AddItemTextString('Keywords', Value);
end;

function TPdfInfo.GetAuthor: string;
begin
  result := fData.PdfTextStringValueByName('Author');
end;

function TPdfInfo.GetCreationDate: TDateTime;
var
  p: TPdfText;
begin
  p := fData.PdfTextByName('CreationDate');
  if (p = nil) or
     not PdfDateToDateTime(p.Value, result) then
    result := 0;
end;

function TPdfInfo.GetModDate: TDateTime;
var
  p: TPdfText;
begin
  p := fData.PdfTextByName('ModDate');
  if (p = nil) or
     not PdfDateToDateTime(p.Value, result) then
    result := 0;
end;

function TPdfInfo.GetCreator: string;
begin
  result := fData.PdfTextStringValueByName('Creator');
end;

function TPdfInfo.GetTitle: string;
begin
  result := fData.PdfTextStringValueByName('Title');
end;

function TPdfInfo.GetSubject: string;
begin
  result := fData.PdfTextStringValueByName('Subject');
end;

function TPdfInfo.GetKeywords: string;
begin
  result := fData.PdfTextStringValueByName('Keywords');
end;


{ TPdfCatalog }

procedure TPdfCatalog.SaveOpenAction;
begin
  if (fOpenAction = nil) then
    fData.RemoveItem('OpenAction')
  else
    fData.AddItem('OpenAction', fOpenAction.GetValue);
end;

procedure TPdfCatalog.SetPageLayout(Value: TPdfPageLayout);
var
  p: TPdfName;
begin
  p := fData.PdfNameByName('PageLayout');
  if (p = nil) or
     not p.InheritsFrom(TPdfName) then
    fData.AddItem('PageLayout', PDF_PAGE_LAYOUT_NAMES[Value])
  else
    p.Value := PDF_PAGE_LAYOUT_NAMES[Value];
end;

function TPdfCatalog.GetPageLayout: TPdfPageLayout;
var
  p: TPdfName;
  s: PdfString;
begin
  result := plSinglePage;
  p := fData.PdfNameByName('PageLayout');
  if (p = nil) or
     not p.InheritsFrom(TPdfName) then
    exit;
  s := p.Value;
  for result := low(TPdfPageLayout) to high(TPdfPageLayout) do
    if PDF_PAGE_LAYOUT_NAMES[result] = s then
      exit;
  result := plSinglePage;
end;

function TPdfCatalog.GetNonFullScreenPageMode: TPdfPageMode;
var
  d: TPdfDictionary;
  m: TPdfName;
  s: PdfString;
begin
  result := pmUseNone;
  d := fData.PdfDictionaryByName('ViewerPreferences'); // where the setter writes
  if d = nil then
    exit;
  m := d.PdfNameByName('NonFullScreenPageMode');
  if (m = nil) or
     not (m is TPdfName) then
    exit;
  s := m.Value;
  for result := low(TPdfPageMode) to high(TPdfPageMode) do
    if PDF_PAGE_MODE_NAMES[result] = s then
      exit;
  result := pmUseNone;
end;

const
  PDF_PAGE_VIEWER_NAMES: array[TPdfViewerPreference] of PdfString = (
    'HideToolbar', 'HideMenubar', 'HideWindowUI', 'FitWindow',
    'CenterWindow', 'PrintScaling', 'DisplayDocTitle');

function TPdfCatalog.GetViewerPreference: TPdfViewerPreferences;
var
  d: TPdfDictionary;
  p: TPdfViewerPreference;
begin
  result := [];
  d := fData.PdfDictionaryByName('ViewerPreferences');
  if d <> nil then
    for p := low(p) to high(p) do
      if d.PdfBooleanByName(PDF_PAGE_VIEWER_NAMES[p]) <> nil then
        include(result, p);
end;

procedure TPdfCatalog.SetPageMode(Value: TPdfPageMode);
var
  m: TPdfName;
begin
  m := fData.PdfNameByName('PageMode');
  if (m = nil) or
     not (m is TPdfName) then
    fData.AddItem('PageMode', PDF_PAGE_MODE_NAMES[Value])
  else
    m.Value := PDF_PAGE_MODE_NAMES[Value];
end;

procedure TPdfCatalog.SetNonFullScreenPageMode(Value: TPdfPageMode);
var
  d: TPdfDictionary;
  m: TPdfName;
begin
  d := fData.PdfDictionaryByName('ViewerPreferences');
  if d = nil then
  begin
    d := TPdfDictionary.Create(Data.ObjectMgr);
    Data.AddItem('ViewerPreferences', d);
  end;
  // if Value is pmFullScreen, remove 'PageMode' element (use default value);
  // UseAttachments is no allowed value here (ISO 32000-1 table 150)
  if (Value = pmFullScreen) or
     (Value = pmUseNone) or
     (Value = pmUseAttachments) then
    d.RemoveItem('NonFullScreenPageMode')
  else
  begin
    m := d.PdfNameByName('NonFullScreenPageMode');
    if (m = nil) or
       not (m is TPdfName) then
      d.AddItem('NonFullScreenPageMode', PDF_PAGE_MODE_NAMES[Value])
    else
      m.Value := PDF_PAGE_MODE_NAMES[Value];
  end;
end;

procedure TPdfCatalog.SetViewerPreference(Value: TPdfViewerPreferences);
var
  p: TPdfViewerPreference;
  d: TPdfDictionary;
begin
  d := fData.PdfDictionaryByName('ViewerPreferences');
  if (d = nil) and
     (Value <> []) then
  begin
    d := TPdfDictionary.Create(Data.ObjectMgr);
    fData.AddItem('ViewerPreferences', d);
  end;
  if d <> nil then
  begin
    for p := low(p) to high(p) do
      if p in Value then
        if p = vpEnforcePrintScaling then
          d.AddItem(PDF_PAGE_VIEWER_NAMES[p], TPdfName.Create('None'))
        else
          d.AddItem(PDF_PAGE_VIEWER_NAMES[p], TPdfBoolean.Create(true))
      else
        d.RemoveItem(PDF_PAGE_VIEWER_NAMES[p]);
    if vpEnforcePrintScaling in Value then
    begin
      d.AddItem('Enforce', TPdfArray.CreateNames(Data.ObjectMgr, ['PrintScaling']));
      if fOwner <> nil then
        fOwner.NeedFileFormat(pdf16);
    end
    else
      d.RemoveItem('Enforce');
  end;
end;

function TPdfCatalog.GetPageMode: TPdfPageMode;
var
  m: TPdfName;
  s: PdfString;
begin
  result := pmUseNone;
  m := fData.PdfNameByName('PageMode');
  if (m = nil) or
     not m.InheritsFrom(TPdfName) then
    exit;
  s := m.Value;
  for result := low(PDF_PAGE_MODE_NAMES) to high(PDF_PAGE_MODE_NAMES) do
    if PDF_PAGE_MODE_NAMES[result] = s then
      exit;
  result := pmUseNone;
end;

function TPdfCatalog.GetPages: TPdfDictionary;
begin
  result := fData.PdfDictionaryByName('Pages');
  if result = nil then
    raise EPdfInvalidOperation.Create('GetPages');
end;

procedure TPdfCatalog.SetPages(APages: TPdfDictionary);
begin
  if APages.TypeOf = 'Pages' then
    fData.AddItem('Pages', APages);
end;


{ TPdfImage }

type
  /// the lookup string of an /Indexed color space, written as hex
  // - a string of the file: encrypted with the document (ISO 32000-1 7.6.2)
  TPdfPaletteHex = class(TPdfObject)
  protected
    fPalette: RawByteString;
    procedure InternalWriteTo(W: TPdfWrite); override;
  end;

procedure TPdfPaletteHex.InternalWriteTo(W: TPdfWrite);
var
  {$ifdef USE_PDFSECURITY}
  enc: RawByteString;
  {$endif USE_PDFSECURITY}
  i: PtrInt;
begin
  {$ifdef USE_PDFSECURITY}
  if W.fDoc.fEncryption <> nil then
  begin
    SetLength(enc, W.fDoc.fEncryption.GetEncryptedSize(length(fPalette)));
    W.fDoc.fEncryption.EncodeBuffer(pointer(fPalette)^, pointer(enc)^,
      length(fPalette));
    W.Add('<').AddHex(enc).Add('>');
    exit;
  end;
  {$endif USE_PDFSECURITY}
  // '<rrggbb rrggbb ... >', each entry followed by a space
  W.Add('<');
  for i := 1 to length(fPalette) do
  begin
    W.Add(HexChars[ord(fPalette[i]) shr 4]).
      Add(HexChars[ord(fPalette[i]) and $F]);
    if i mod 3 = 0 then
      W.Add(' ');
  end;
  W.Add('>');
end;


constructor TPdfImage.CreatePixels(aDoc: TPdfDocument;
  const aPixels: TPdfImagePixels; DontAddToFXref: boolean);
var
  pal: TPdfPaletteHex;
  ca: TPdfArray;
  row: PAnsiChar;
  y: integer;
begin
  CheckPixels(aPixels);
  inherited Create(aDoc, DontAddToFXref);
  fPixelWidth := aPixels.Width;
  fPixelHeight := aPixels.Height;
  fAttributes.AddItem('Type', 'XObject');
  fAttributes.AddItem('Subtype', 'Image');
  row := aPixels.Data;
  if aPixels.Format = ipfIndexed8 then
  begin
    pal := TPdfPaletteHex.Create;
    pal.fPalette := aPixels.Palette;
    ca := TPdfArray.Create(nil);
    ca.AddItem(TPdfName.Create('Indexed'));
    ca.AddItem(TPdfName.Create('DeviceRGB'));
    ca.AddItem(TPdfNumber.Create(255));
    ca.AddItem(pal);
    fAttributes.AddItem('ColorSpace', ca);
    for y := 0 to fPixelHeight - 1 do
    begin
      fWriter.Add(row, fPixelWidth);
      inc(row, aPixels.Stride);
    end;
  end
  else
  begin
    fAttributes.AddItem('ColorSpace', 'DeviceRGB');
    for y := 0 to fPixelHeight - 1 do
    begin
      case aPixels.Format of
        ipfRgb24:
          fWriter.Add(row, fPixelWidth * 3);
        ipfBgr24:
          fWriter.AddRGB(row, 3, fPixelWidth);
      else
        fWriter.AddRGB(row, 4, fPixelWidth);
      end;
      inc(row, aPixels.Stride);
    end;
    if aPixels.HasColorKey then
      fAttributes.AddItem('Mask', TPdfArray.CreateReals(nil,
        [(aPixels.ColorKey and $ff), (aPixels.ColorKey and $ff),
         (aPixels.ColorKey shr 8 and $ff), (aPixels.ColorKey shr 8 and $ff),
         (aPixels.ColorKey shr 16 and $ff), (aPixels.ColorKey shr 16 and $ff)]));
  end;
  fAttributes.AddItem('Width', fPixelWidth);
  fAttributes.AddItem('Height', fPixelHeight);
  fAttributes.AddItem('BitsPerComponent', 8);
end;

constructor TPdfImage.CreateJpeg(aDoc: TPdfDocument; aJpeg: pointer;
  aJpegLen: PtrInt; aWidth, aHeight: integer; DontAddToFXref: boolean);
var
  w, h, bits: integer;
begin
  // before inherited Create: a raise there leaves nothing in the xref
  if (aJpeg = nil) or
     (aJpegLen <= 0) or
     (aWidth <= 0) or
     (aHeight <= 0) then
    EPdfInvalidValue.RaiseUtf8('TPdfImage.CreateJpeg: no JPEG (% bytes, % x %)',
      [aJpegLen, aWidth, aHeight]);
  // the colour space of the components the data says, RGB if unrecognized
  if not GetJpegSize(aJpeg, aJpegLen, w, h, bits) then
    bits := 24;
  if bits = 32 then
    EPdfInvalidValue.RaiseUtf8('TPdfImage.CreateJpeg: CMYK JPEG not supported', []);
  inherited Create(aDoc, DontAddToFXref);
  fPixelWidth := aWidth;
  fPixelHeight := aHeight;
  fAttributes.AddItem('Type', 'XObject');
  fAttributes.AddItem('Subtype', 'Image');
  if bits = 8 then
    fAttributes.AddItem('ColorSpace', 'DeviceGray')
  else
    fAttributes.AddItem('ColorSpace', 'DeviceRGB');
  fFilter := 'DCTDecode';
  fWriter.Save; // flush to allow direct access to fDestStream
  fWriter.fDestStream.WriteBuffer(aJpeg^, aJpegLen);
  fWriter.fDestStreamPosition := fWriter.fDestStream.Position;
  fAttributes.AddItem('Width', fPixelWidth);
  fAttributes.AddItem('Height', fPixelHeight);
  fAttributes.AddItem('BitsPerComponent', 8);
end;

constructor TPdfImage.CreateJpegDirect(aDoc: TPdfDocument;
  const aJpegFileName: TFileName; DontAddToFXref: boolean);
var
  MS: TMemoryStream;
begin
  MS := TMemoryStream.Create;
  try
    MS.LoadFromFile(aJpegFileName);
    CreateJpegDirect(aDoc, MS, DontAddToFXref);
  finally
    MS.Free;
  end;
end;

constructor TPdfImage.CreateJpegDirect(aDoc: TPdfDocument;
  aJpegFile: TMemoryStream; DontAddToFXref: boolean);
var
  len, w, h, bits: integer;
begin
  // before inherited Create: a raise there leaves nothing in the xref
  len := aJpegFile.Size;
  if not GetJpegSize(aJpegFile.Memory, len, w, h, bits) then
    EPdfInvalidValue.RaiseUtf8('TPdfImage.CreateJpegDirect: no JPEG (% bytes)',
      [len]);
  if (bits <> 8) and
     (bits <> 24) then
    EPdfInvalidValue.RaiseUtf8(
      'TPdfImage.CreateJpegDirect: % components not supported', [bits shr 3]);
  inherited Create(aDoc, DontAddToFXref);
  fPixelWidth := w;
  fPixelHeight := h;
  fAttributes.AddItem('Type', 'XObject');
  fAttributes.AddItem('Subtype', 'Image');
  fFilter := 'DCTDecode';
  fWriter.Save; // flush to allow direct access to fDestStream
  fWriter.Add(aJpegFile.Memory, len);
  fWriter.fDestStreamPosition := fWriter.fDestStream.Position;
  fAttributes.AddItem('Width', fPixelWidth);
  fAttributes.AddItem('Height', fPixelHeight);
  if bits = 8 then
    fAttributes.AddItem('ColorSpace', 'DeviceGray')
  else
    fAttributes.AddItem('ColorSpace', 'DeviceRGB');
  fAttributes.AddItem('BitsPerComponent', 8);
end;


{ TPdfFormWithCanvas }

constructor TPdfFormWithCanvas.Create(aDoc: TPdfDocument; W, H: integer);
var
  res: TPdfDictionary;
begin
  inherited Create(aDoc, true);
  res := TPdfDictionary.Create(aDoc.fXRef);
  fFontList := TPdfDictionary.Create(nil);
  res.AddItem('Font', fFontList);
  res.AddItem('ProcSet',
    TPdfArray.CreateNames(nil, ['PDF', 'Text', 'ImageC']));
  fPage := TPdfPage.Create(nil);
  fPage.fDoc := aDoc; // TextWidth reads the document code page
  fPage.PageHeight := H;
  aDoc.ShareFormResources(res, fPage);
  fCanvas := TPdfCanvas.Create(aDoc);
  fCanvas.fPage := fPage;
  fCanvas.fPageFontList := fFontList;
  fCanvas.fContents := self;
  fCanvas.fFactor := 1;
  fAttributes.AddItem('Type', 'XObject');
  fAttributes.AddItem('Subtype', 'Form');
  fAttributes.AddItem('BBox', TPdfArray.Create(nil, [0, 0, W, H]));
  fAttributes.AddItem('Matrix', TPdfRawText.Create('[1 0 0 1 0 0]'));
  fAttributes.AddItem('Resources', res);
end;

destructor TPdfFormWithCanvas.Destroy;
begin
  CloseCanvas;
  inherited;
end;

procedure TPdfFormWithCanvas.CloseCanvas;
begin
  FreeAndNil(fCanvas);
  FreeAndNil(fPage);
end;


{$ifdef USE_PDFSECURITY}

{ TPdfEncryption }

// true if a UTF-16 string holds a surrogate without its pair: the conversion
// to UTF-8 stops there or makes up a code point, so the password would be cut
// or changed without an error (never with a code-page string)
function HasUnpairedSurrogate(const Password: string): boolean;
var
  i, c: integer;
begin
  result := true;
  i := 1;
  while i <= length(Password) do
  begin
    c := ord(Password[i]);
    if (c >= $DC00) and
       (c <= $DFFF) then
      exit; // a low surrogate first
    if (c >= $D800) and
       (c <= $DBFF) then
    begin
      inc(i);
      if i > length(Password) then
        exit; // a high surrogate at the end
      c := ord(Password[i]);
      if (c < $DC00) or
         (c > $DFFF) then
        exit; // a high surrogate alone
    end;
    inc(i);
  end;
  result := false;
end;

constructor TPdfEncryption.Create(aLevel: TPdfEncryptionLevel;
  aPermissions: TPdfEncryptionPermissions;
  const aUserPassword, aOwnerPassword: string);
begin
  fLevel := aLevel;
  fPermissions := aPermissions;
  fUserPassword := aUserPassword;
  if aOwnerPassword = '' then
    EPdfInvalidOperation.RaiseUtf8(
      '% expect a non void owner password', [self]);
  if HasUnpairedSurrogate(aUserPassword) or
     HasUnpairedSurrogate(aOwnerPassword) then
    EPdfInvalidOperation.RaiseUtf8(
      '% password with an unpaired UTF-16 surrogate', [self]);
  fOwnerPassword := aOwnerPassword;
end;

destructor TPdfEncryption.Destroy;
begin
  // the key decrypts the saved file: no copy left on the freed heap
  if fInternalKey <> nil then
    FillCharFast(fInternalKey[0], length(fInternalKey), 0);
  inherited Destroy;
end;

class function TPdfEncryption.New(aLevel: TPdfEncryptionLevel;
  const aUserPassword, aOwnerPassword: string;
  aPermissions: TPdfEncryptionPermissions): TPdfEncryption;
begin
  case aLevel of
    elRC4_40,
      elRC4_128:
      result := TPdfEncryptionRC4MD5.Create(aLevel, aPermissions, aUserPassword,
        aOwnerPassword);
    elAES_128:
      result := TPdfEncryptionAES128.Create(aLevel, aPermissions, aUserPassword,
        aOwnerPassword);
    elAES_256:
      result := TPdfEncryptionAES256.Create(aLevel, aPermissions, aUserPassword,
        aOwnerPassword);
  else
    result := nil;
  end;
end;

function TPdfEncryption.GetEncryptedSize(InSize: cardinal): cardinal;
begin
  result := InSize; // stream cipher: output = input size
end;

procedure TPdfEncryption.AttachDocument(aDoc: TPdfDocument);
begin
  fDoc := aDoc;
end;


{ TPdfEncryptionRC4MD5 }

const
  // see "Algorithm 3.2 Computing an encryption key" in the PDF reference doc
  PDF_PADDING: TPdfBuffer32 = (
    $28, $BF, $4E, $5E, $4E, $75, $8A, $41, $64, $00, $4E,
    $56, $FF, $FA, $01, $08, $2E, $2E, $00, $B6, $D0, $68,
    $3E, $80, $2F, $0C, $A9, $FE, $64, $53, $69, $7A);
  // bit of each permission in /P, 0-based
  PDF_FLAGBIT: array[TPdfEncryptionPermission] of byte = (
    2, 3, 4, 5, 8, 9, 10, 11);

destructor TPdfEncryptionRC4MD5.Destroy;
begin
  FillCharFast(fLastRC4Key, SizeOf(fLastRC4Key), 0);
  inherited Destroy;
end;

procedure TPdfEncryptionRC4MD5.AttachDocument(aDoc: TPdfDocument);

  procedure Pad(const source: string; var dest: TPdfBuffer32);
  var
    L: integer;
    tmp: WinAnsiString;
  begin
    tmp := StringToWinAnsi(source);
    L := Length(tmp);
    if L > SizeOf(dest) then
      L := SizeOf(dest)
    else
      MoveFast(PDF_PADDING, dest[L], SizeOf(dest) - L);
    MoveFast(pointer(tmp)^, dest, L);
  end;

const
  HASHSIZE: array[elRC4_40..elRC4_128] of byte = (
    5, 16);
  DICT: array[elRC4_40..elRC4_128] of
    record
      v, r, L: byte
    end = (
      (v: 1; r: 2; L: 40),
      (v: 2; r: 3; L: 128));
  FLAGPATTERN: array[elRC4_40..elRC4_128] of cardinal = (
    $FFFFFFC0, $FFFFF0C0);
var
  rc4: TRC4;
  md5: TMD5;
  f: TPdfEncryptionPermission;
  dig, dig2: TMD5Digest;
  i, j: integer;
  own, usr: TPdfBuffer32;
begin
  inherited;
  // compute corresponding flags
  fFlags := FLAGPATTERN[fLevel];
  for f := low(f) to high(f) do
    if f in fPermissions then
      fFlags := fFlags or (1 shl PDF_FLAGBIT[f]);
  fDoc.NeedFileFormat(pdf14);
  // calc fOwnerPass key (Algorithm 3.3 in PDF reference doc)
  Pad(fUserPassword, usr);
  Pad(fOwnerPassword, own);
  md5.Full(@own, SizeOf(own), dig);
  if fLevel = elRC4_128 then
    for i := 1 to 50 do
      md5.Full(@dig, SizeOf(dig), dig);
  rc4.Init(dig, HASHSIZE[fLevel]);
  rc4.Encrypt(usr, fOwnerPass, SizeOf(fOwnerPass));
  if fLevel = elRC4_128 then
    for i := 1 to 19 do
    begin
      for j := 0 to high(dig2) do
        dig2[j] := dig[j] xor i;
      rc4.Init(dig2, SizeOf(dig2));
      rc4.Encrypt(fOwnerPass, fOwnerPass, SizeOf(fOwnerPass));
    end;
  // calc main file key (Algorithm 3.2 in PDF reference doc)
  md5.Init;
  md5.Update(usr, SizeOf(usr));
  md5.Update(fOwnerPass, SizeOf(fOwnerPass));
  md5.Update(fFlags, SizeOf(fFlags));
  md5.Update(aDoc.fFileID, SizeOf(aDoc.fFileID));
  md5.final(dig);
  if fLevel = elRC4_128 then
    for i := 1 to 50 do
      md5.Full(@dig, SizeOf(dig), dig);
  SetLength(fInternalKey, HASHSIZE[fLevel]);
  MoveFast(dig, fInternalKey[0], HASHSIZE[fLevel]);
  fLastObjectNumber := -1; // the cached object key is of the previous one
  // calc fUserPass content
  case fLevel of
    elRC4_40:
      begin   // Algorithm 3.4 in PDF reference doc
        rc4.Init(fInternalKey[0], HASHSIZE[fLevel]);
        rc4.Encrypt(PDF_PADDING, fUserPass, SizeOf(PDF_PADDING));
      end;
    elRC4_128:
      begin  // Algorithm 3.5 in PDF reference doc
        md5.Init;
        md5.Update(PDF_PADDING, SizeOf(PDF_PADDING));
        md5.Update(aDoc.fFileID, SizeOf(aDoc.fFileID));
        md5.final(dig);
        for i := 0 to 19 do
        begin
          for j := 0 to high(dig2) do
            dig2[j] := fInternalKey[j] xor i;
          rc4.Init(dig2, SizeOf(dig2));
          rc4.Encrypt(dig, dig, SizeOf(dig));
        end;
        MoveFast(dig, fUserPass, SizeOf(dig));
        MoveFast(dig, fUserPass[SizeOf(dig)], SizeOf(dig));
      end;
  end;
  // add encryption dictionary object
  if aDoc.fEncryptionObject = nil then
    aDoc.fEncryptionObject := TPdfDictionary.Create(aDoc.fXRef);
  aDoc.fEncryptionObject.AddItem('Filter', 'Standard');
  aDoc.fEncryptionObject.AddItem('V', DICT[fLevel].v);
  aDoc.fEncryptionObject.AddItem('R', DICT[fLevel].r);
  if DICT[fLevel].v >= 2 then // ISO 32000-1 Table 20: /Length only for V 2 or 3
    aDoc.fEncryptionObject.AddItem('Length', DICT[fLevel].L);
  aDoc.fEncryptionObject.AddItem('P', fFlags); // expected to be written as signed integer
  aDoc.fEncryptionObject.AddItem('O',
    TPdfClearText.Create(@fOwnerPass, SizeOf(fOwnerPass)));
  aDoc.fEncryptionObject.AddItem('U',
    TPdfClearText.Create(@fUserPass, SizeOf(fUserPass)));
  aDoc.fTrailer.Attributes.AddItem('Encrypt', aDoc.fEncryptionObject);
end;

procedure TPdfEncryptionRC4MD5.EncodeBuffer(
  const BufIn; var BufOut; Count: cardinal);
// see http://www.cs.cmu.edu/~dst/Adobe/Gallery/anon21jul01-pdf-encryption.txt
// see "Algorithm 3.1 Encryption of data" in PDF Reference document

  procedure ComputeNewRC4Key;
  const
    KEYSIZE: array[elRC4_40..elRC4_128] of integer = (10, 16);
  var
    md5: TMD5;
    dig: TMD5Digest;
  begin
    md5.Init;
    md5.Update(fInternalKey[0], length(fInternalKey));
    md5.Update(fDoc.fCurrentObjectNumber, 3);
    md5.Update(fDoc.fCurrentGenerationNumber, 2);
    md5.final(dig);
    fLastRC4Key.Init(dig, KEYSIZE[fLevel]);
    fLastObjectNumber := fDoc.fCurrentObjectNumber;
    fLastGenerationNumber := fDoc.fCurrentGenerationNumber;
  end;

var
  work: TRC4; // Encrypt() changes the RC4 state -> local copy for reuse
begin
  if (fDoc.fCurrentObjectNumber <> fLastObjectNumber) or
     (fDoc.fCurrentGenerationNumber <> fLastGenerationNumber) then
    // a lot of string encodings have the same context
    ComputeNewRC4Key;
  work := fLastRC4Key;
  work.Encrypt(BufIn, BufOut, Count); // RC4 allows in-place encryption :)
end;


{ TPdfEncryptionAES128 }

function TPdfEncryptionAES128.GetEncryptedSize(InSize: cardinal): cardinal;
begin
  // IV (16 bytes) + PKCS7-padded ciphertext (always rounds up to next 16-block)
  result := 16 + ((InSize div 16) + 1) * 16;
end;

procedure TPdfEncryptionAES128.AttachDocument(aDoc: TPdfDocument);

  procedure Pad(const source: string; var dest: TPdfBuffer32);
  var
    L: integer;
    tmp: WinAnsiString;
  begin
    tmp := StringToWinAnsi(source);
    L := Length(tmp);
    if L > SizeOf(dest) then
      L := SizeOf(dest)
    else
      MoveFast(PDF_PADDING, dest[L], SizeOf(dest) - L);
    MoveFast(pointer(tmp)^, dest, L);
  end;

const
  AES128_FLAGS  = cardinal($FFFFF0C0); // AES-128 uses same flag pattern as RC4-128
var
  rc4: TRC4;
  md5: TMD5;
  f: TPdfEncryptionPermission;
  dig, dig2: TMD5Digest;
  i, j: integer;
  own, usr: TPdfBuffer32;
  cfDict, stdCf: TPdfDictionary;
begin
  inherited;
  // compute permission flags (same bit layout as RC4)
  fFlags := integer(AES128_FLAGS);
  for f := low(f) to high(f) do
    if f in fPermissions then
      fFlags := fFlags or (1 shl PDF_FLAGBIT[f]);
  aDoc.NeedFileFormat(pdf16); // AES-128 requires PDF 1.6+
  // derive owner key (Algorithm 3.3, step 1-3 identical for all R>=2)
  Pad(fUserPassword, usr);
  Pad(fOwnerPassword, own);
  md5.Full(@own, SizeOf(own), dig);
  for i := 1 to 50 do
    md5.Full(@dig, SizeOf(dig), dig);
  rc4.Init(dig, 16); // 128-bit key
  rc4.Encrypt(usr, fOwnerPass, SizeOf(fOwnerPass));
  for i := 1 to 19 do
  begin
    for j := 0 to high(dig2) do
      dig2[j] := dig[j] xor i;
    rc4.Init(dig2, SizeOf(dig2));
    rc4.Encrypt(fOwnerPass, fOwnerPass, SizeOf(fOwnerPass));
  end;
  // compute 128-bit file encryption key (Algorithm 3.2 with 16-byte key)
  md5.Init;
  md5.Update(usr, SizeOf(usr));
  md5.Update(fOwnerPass, SizeOf(fOwnerPass));
  md5.Update(fFlags, SizeOf(fFlags));
  md5.Update(aDoc.fFileID, SizeOf(aDoc.fFileID));
  md5.final(dig);
  for i := 1 to 50 do
    md5.Full(@dig, SizeOf(dig), dig);
  SetLength(fInternalKey, 16);
  MoveFast(dig, fInternalKey[0], 16);
  // compute /U value (Algorithm 3.5 for R=4, RC4-encrypted padding)
  md5.Init;
  md5.Update(PDF_PADDING, SizeOf(PDF_PADDING));
  md5.Update(aDoc.fFileID, SizeOf(aDoc.fFileID));
  md5.final(dig);
  for i := 0 to 19 do
  begin
    for j := 0 to high(dig2) do
      dig2[j] := fInternalKey[j] xor i;
    rc4.Init(dig2, SizeOf(dig2));
    rc4.Encrypt(dig, dig, SizeOf(dig));
  end;
  MoveFast(dig, fUserPass, SizeOf(dig));
  MoveFast(dig, fUserPass[SizeOf(dig)], SizeOf(dig));
  // build encryption dictionary (V=4, R=4, AES-128 with CF/StmF/StrF)
  if aDoc.fEncryptionObject = nil then
    aDoc.fEncryptionObject := TPdfDictionary.Create(aDoc.fXRef);
  cfDict := TPdfDictionary.Create(aDoc.fXRef);
  stdCf := TPdfDictionary.Create(aDoc.fXRef);
  stdCf.AddItem('AuthEvent', 'DocOpen');
  stdCf.AddItem('CFM', 'AESV2');
  stdCf.AddItem('Length', 16);
  cfDict.AddItem('StdCF', stdCf);
  aDoc.fEncryptionObject.AddItem('Filter', 'Standard');
  aDoc.fEncryptionObject.AddItem('V', 4);
  aDoc.fEncryptionObject.AddItem('R', 4);
  aDoc.fEncryptionObject.AddItem('Length', 128);
  aDoc.fEncryptionObject.AddItem('CF', cfDict);
  aDoc.fEncryptionObject.AddItem('StmF', 'StdCF');
  aDoc.fEncryptionObject.AddItem('StrF', 'StdCF');
  aDoc.fEncryptionObject.AddItem('P', fFlags);
  aDoc.fEncryptionObject.AddItem('O', TPdfClearText.Create(@fOwnerPass, SizeOf(fOwnerPass)));
  aDoc.fEncryptionObject.AddItem('U', TPdfClearText.Create(@fUserPass, SizeOf(fUserPass)));
  aDoc.fTrailer.Attributes.AddItem('Encrypt', aDoc.fEncryptionObject);
end;

procedure TPdfEncryptionAES128.EncodeBuffer(const BufIn; var BufOut; Count: cardinal);
// PDF 1.6 "Algorithm 3.1a" - AES-128-CBC per-object encryption
// Output layout: IV (16 bytes) || AES-CBC( paddedPlaintext )
const
  AES_SALT: array[0..3] of byte = ($73, $41, $6C, $54); // 'sAlt'
var
  md5: TMD5;
  dig: TMD5Digest;
  aes: TAesCbc;
  iv: TAesBlock;
  padLen, padByte: cardinal;
  padBuf: PByteArray;
  outP: PByte;
begin
  // derive per-object 128-bit key (Algorithm 3.1a)
  md5.Init;
  md5.Update(fInternalKey[0], 16);
  md5.Update(fDoc.fCurrentObjectNumber, 3);
  md5.Update(fDoc.fCurrentGenerationNumber, 2);
  md5.Update(AES_SALT, SizeOf(AES_SALT));
  md5.final(dig);
  // an unpredictable IV, as CBC needs: RandomBytes is a predictable generator
  Random128(@iv);
  outP := @BufOut;
  MoveFast(iv, outP^, SizeOf(iv));
  inc(outP, SizeOf(iv));
  // PKCS7-pad the plaintext into a scratch buffer
  padByte := 16 - (Count and 15); // 1..16 padding bytes
  padLen := Count + padByte;
  GetMem(padBuf, padLen);
  try
    MoveFast(BufIn, padBuf^, Count);
    FillCharFast(padBuf^[Count], padByte, padByte);
    // AES-128-CBC encrypt with derived key and random IV
    aes := TAesCbc.Create(dig, 128);
    try
      aes.IV := iv;
      aes.Encrypt(padBuf, outP, padLen);
    finally
      aes.Free;
    end;
  finally
    FreeMem(padBuf);
  end;
end;


{ TPdfEncryptionAES256 }

class procedure TPdfEncryptionAES256.Hash2B(Pwd: pointer; PwdLen: integer;
  Salt, UserKey: pointer; UserKeyLen: integer; out Hash: THash256);
var
  k: array[0..63] of byte; // the current hash: 32, 48 or 64 bytes
  klen, onelen, len, rnd, i, sum: integer;
  k1, e: RawByteString;
  p: PAnsiChar;
  aes: TAesCbc;
  sha256: TSha256;
  sha384: TSha384;
  sha512: TSha512;
begin
  // one allocation for the largest K1, wiped whole at the end
  len := (PwdLen + SizeOf(k) + UserKeyLen) * 64;
  SetLength(k1, len);
  SetLength(e, len);
  try
    // K = SHA-256(password + salt + user key)
    p := pointer(k1);
    MoveFast(Pwd^, p^, PwdLen);
    MoveFast(Salt^, p[PwdLen], 8);
    MoveFast(UserKey^, p[PwdLen + 8], UserKeyLen);
    sha256.Full(p, PwdLen + 8 + UserKeyLen, PSha256Digest(@k)^);
    klen := SizeOf(TSha256Digest);
    rnd := 0;
    repeat
      // K1 = 64 repetitions of (password + K + user key)
      onelen := PwdLen + klen + UserKeyLen;
      len := onelen * 64;
      p := pointer(k1);
      for i := 1 to 64 do
      begin
        MoveFast(Pwd^, p^, PwdLen);
        MoveFast(k, p[PwdLen], klen);
        MoveFast(UserKey^, p[PwdLen + klen], UserKeyLen);
        inc(p, onelen);
      end;
      // E = AES-128-CBC(K1), key K[0..15], IV K[16..31], no padding
      aes := TAesCbc.Create(k, 128, @k[16]);
      try
        aes.Encrypt(pointer(k1), pointer(e), len);
      finally
        aes.Free;
      end;
      // the first 16 bytes of E as a big-endian number modulo 3: as
      // 256 mod 3 = 1, the sum of these bytes modulo 3
      sum := 0;
      for i := 0 to 15 do
        inc(sum, PByteArray(e)[i]);
      case sum mod 3 of
        0:
          begin
            sha256.Full(pointer(e), len, PSha256Digest(@k)^);
            klen := SizeOf(TSha256Digest);
          end;
        1:
          begin
            sha384.Full(pointer(e), len, PSha384Digest(@k)^);
            klen := SizeOf(TSha384Digest);
          end;
      else
        begin
          sha512.Full(pointer(e), len, PSha512Digest(@k)^);
          klen := SizeOf(TSha512Digest);
        end;
      end;
      inc(rnd);
    until (rnd >= 64) and
          (PByteArray(e)[len - 1] <= rnd - 32);
    MoveFast(k, Hash, SizeOf(Hash));
  finally
    FillCharFast(k, SizeOf(k), 0);
    FillZero(k1);
    FillZero(e);
  end;
end;

// R=6 passwords are UTF-8, cut at 127 bytes as ISO 32000-2 says, even within
// a character; SASLprep is not applied
function PdfPasswordUtf8(const Password: string): RawUtf8;
begin
  result := StringToUtf8(Password);
  if length(result) > 127 then
    SetLength(result, 127);
end;

destructor TPdfEncryptionAES256.Destroy;
begin
  fAes.Free;
  FillZero(fFileKey);
  inherited Destroy;
end;

function TPdfEncryptionAES256.GetEncryptedSize(InSize: cardinal): cardinal;
begin
  result := 16 + ((InSize div 16) + 1) * 16;
end;

procedure TPdfEncryptionAES256.AttachDocument(aDoc: TPdfDocument);

  // Algorithms 8 and 9: hash + validation salt + key salt in U or O, the file
  // key wrapped by the hash of the key salt in UE or OE
  procedure Wrap(const Pwd: RawUtf8; UserKey: pointer; UserKeyLen: integer;
    out Key: TPdfBuffer48; out Wrapped: THash256);
  var
    salt: array[0..15] of byte;
    h: THash256;
    aes: TAesCbc;
  begin
    TAesPrng.Main.FillRandom(@salt, SizeOf(salt));
    try
      Hash2B(pointer(Pwd), length(Pwd), @salt[0], UserKey, UserKeyLen, h);
      MoveFast(h, Key[0], 32);
      MoveFast(salt, Key[32], 16);
      Hash2B(pointer(Pwd), length(Pwd), @salt[8], UserKey, UserKeyLen, h);
      aes := TAesCbc.Create(h, 256); // IV = 0, no padding
      try
        aes.Encrypt(@fFileKey, @Wrapped, SizeOf(Wrapped));
      finally
        aes.Free;
      end;
    finally
      FillZero(h);
    end;
  end;

var
  f: TPdfEncryptionPermission;
  pwd: RawUtf8;
  u, o: TPdfBuffer48;
  ue, oe: THash256;
  perms, encperms: TAesBlock;
  aes: TAesEcb;
  cf, stdcf, ext, adbe: TPdfDictionary;
begin
  inherited;
  fFlags := integer($FFFFF0C0);
  for f := low(f) to high(f) do
    if f in fPermissions then
      fFlags := fFlags or (1 shl PDF_FLAGBIT[f]);
  aDoc.NeedFileFormat(pdf17);
  TAesPrng.Main.FillRandom(fFileKey);
  FreeAndNil(fAes); // a second NewDoc gets a new key
  fAes := TAesCbc.Create(fFileKey, 256);
  pwd := PdfPasswordUtf8(fUserPassword);
  try
    Wrap(pwd, nil, 0, u, ue);
    FillZero(RawByteString(pwd));
    pwd := PdfPasswordUtf8(fOwnerPassword);
    Wrap(pwd, @u, SizeOf(u), o, oe); // the owner hashes take the 48 bytes of U
  finally
    FillZero(RawByteString(pwd));
  end;
  // Algorithm 10: /Perms = P little-endian, FFFFFFFF, 'T' (metadata are
  // encrypted), 'adb', 4 random bytes - one block of AES-256-ECB
  TAesPrng.Main.FillRandom(perms);
  perms[0] := fFlags and $ff;
  perms[1] := (fFlags shr 8) and $ff;
  perms[2] := (fFlags shr 16) and $ff;
  perms[3] := (fFlags shr 24) and $ff;
  perms[4] := $ff;
  perms[5] := $ff;
  perms[6] := $ff;
  perms[7] := $ff;
  perms[8] := ord('T');
  perms[9] := ord('a');
  perms[10] := ord('d');
  perms[11] := ord('b');
  aes := TAesEcb.Create(fFileKey, 256);
  try
    aes.Encrypt(@perms, @encperms, SizeOf(perms));
  finally
    aes.Free;
  end;
  if aDoc.fEncryptionObject = nil then
    aDoc.fEncryptionObject := TPdfDictionary.Create(aDoc.fXRef);
  stdcf := TPdfDictionary.Create(aDoc.fXRef);
  stdcf.AddItem('AuthEvent', 'DocOpen');
  stdcf.AddItem('CFM', 'AESV3');
  stdcf.AddItem('Length', 32); // the AESV3 key length in bytes
  cf := TPdfDictionary.Create(aDoc.fXRef);
  cf.AddItem('StdCF', stdcf);
  aDoc.fEncryptionObject.AddItem('Filter', 'Standard');
  aDoc.fEncryptionObject.AddItem('V', 5);
  aDoc.fEncryptionObject.AddItem('R', 6);
  aDoc.fEncryptionObject.AddItem('Length', 256);
  aDoc.fEncryptionObject.AddItem('CF', cf);
  aDoc.fEncryptionObject.AddItem('StmF', 'StdCF');
  aDoc.fEncryptionObject.AddItem('StrF', 'StdCF');
  aDoc.fEncryptionObject.AddItem('P', fFlags);
  aDoc.fEncryptionObject.AddItem('O', TPdfClearText.Create(@o, SizeOf(o)));
  aDoc.fEncryptionObject.AddItem('U', TPdfClearText.Create(@u, SizeOf(u)));
  aDoc.fEncryptionObject.AddItem('OE', TPdfClearText.Create(@oe, SizeOf(oe)));
  aDoc.fEncryptionObject.AddItem('UE', TPdfClearText.Create(@ue, SizeOf(ue)));
  aDoc.fEncryptionObject.AddItem('Perms',
    TPdfClearText.Create(@encperms, SizeOf(encperms)));
  aDoc.fTrailer.Attributes.AddItem('Encrypt', aDoc.fEncryptionObject);
  // R=6 came to PDF 1.7 as the Adobe extension level 8
  adbe := TPdfDictionary.Create(aDoc.fXRef);
  adbe.AddItem('BaseVersion', '1.7');
  adbe.AddItem('ExtensionLevel', 8);
  ext := TPdfDictionary.Create(aDoc.fXRef);
  ext.AddItem('ADBE', adbe);
  aDoc.fRoot.Data.AddItem('Extensions', ext);
end;

procedure TPdfEncryptionAES256.EncodeBuffer(const BufIn; var BufOut;
  Count: cardinal);
begin
  // ISO 32000-2 7.6.3: a random IV, then AES-256-CBC with PKCS#7 padding
  fAes.EncryptPkcs7Buffer(@BufIn, @BufOut, Count, GetEncryptedSize(Count), true);
end;

{$endif USE_PDFSECURITY}




end.

