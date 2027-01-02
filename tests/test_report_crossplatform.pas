/// TGDIPages cross-platform report engine unit tests
// - tests command recording, page management, text measurement helpers
// - no GUI required: TGDIPages.Create(nil) works headless (no HWND created)
// - migrated to TSynTestCase framework for mORMot2 compatibility
unit test_report_crossplatform;

interface

{$I mormot.defines.inc}

uses
  {$ifdef OSWINDOWS}
  Windows,      // GetProcAddress, GetDeviceCaps: the DPI of a thread
  {$endif OSWINDOWS}
  {$ifdef FPC}
  Interfaces,   // registers the widgetset (Win32 on Windows, GTK2/Cocoa on Unix)
  {$endif FPC}
  Classes,
  SysUtils,
  Graphics,
  mormot.core.base,
  mormot.core.os,      // StringFromFile, FileFromString, FileSetHidden, FileIsWritable
  mormot.core.text,
  mormot.core.unicode, // CountOccurrences
  mormot.core.test,
  pdf_inspect,       // InflatePdf
  {$ifdef FPC}
  printers,                  // Printer: nil, no OS backend is linked here
  intfgraphics,              // TLazIntfImage: the pixels, fast on every widgetset
  fpimage,                   // TFPColor
  mormot.pdf.report.preview, // PrintReport
  {$endif FPC}
  mormot.pdf.report; // re-exports what the ExportPdf* options take

type
  /// TGDIPages report engine test cases
  TReportTests = class(TSynTestCase)
  published
    procedure TestMMHelpers;
    procedure TestDrawCommandRecording;
    procedure TestMultiplePages;
    procedure TestSaveRestoreLayout;
    procedure TestSaveLayoutStack;
    procedure TestPageDimensions;
    procedure TestDrawLine;
    procedure TestDrawFilledRect;
    procedure TestTextAlignment;
    procedure TestTextAlignmentXPosition;
    procedure TestMoveToNextLine;
    procedure TestBeginEndTableRestoresLayout;
    procedure TestFontConstants;
    procedure TestPlatformIndependentMetrics;
    procedure TestTaggedRepeatedHeaderAndTitle;
    procedure TestTableFooterRow;
    procedure TestTableGridColor;
    /// a background left at 0 is a default fill, never black under the
    // black cell text - header, body, a partly set footer, the legacy BeginTable
    procedure TestTableUnsetBackground;
    procedure TestTableGroupsAcrossPages;
    procedure TestListItemBullet;
    procedure TestParagraphKeepsQuotes;
    /// a zoomed rendering scales the font by its pixel height, not to a
    // whole point size
    procedure TestRenderZoomFont;
    procedure TestExportPdfAttachment;
    /// title, author, subject, outline and attachment names beyond the ANSI
    // code page reach /Info, the outline, the file spec and the XMP as written
    procedure TestExportUnicodeMetadata;
    procedure TestTableFooterRowHeader;
    procedure TestExportPdfPageMode;
    procedure TestFrame;
    procedure TestFrameRefusals;
    procedure TestArtifact;
    procedure TestPageTextColumns;
    procedure TestPaperCoordinates;
    procedure TestDrawBitmap;
    procedure TestDrawLink;
    procedure TestExportPdfFile;
    /// a row font of TTableLayout: its name, size and style, each inherited alone
    procedure TestTableRowFonts;
    {$ifdef FPC}
    /// PrintReport without an LCL printer backend raises EPdfReport
    procedure TestPrintWithoutPrinter;
    /// PrintReport calls Abort, not EndDoc, when a page raises
    procedure TestPrintAbortsOnError;
    /// PrintReport keeps the aspect of the page on a printer of another one
    procedure TestPrintKeepsAspect;
    {$endif FPC}
    /// BeginTable with fewer alignments than columns: the rest left-aligned
    procedure TestTableFewerAligns;
    /// the legacy table API tags its rows: Table > THead/TBody > TR > TH/TD
    procedure TestLegacyTableTagged;
    /// the legacy BeginTable saves the layout its EndTable restores
    procedure TestLegacyTableLayoutStack;
    /// an export closes a list left open, as EndDoc does
    procedure TestExportClosesOpenList;
    /// a table header row that does not fit moves to the next page
    procedure TestTableHeaderPageBreak;
    /// the row stripes keep their phase across a page break
    procedure TestTableBandingAcrossPageBreak;
    /// an outline destination uses the bottom margin of its own page
    procedure TestOutlinePerPageMargin;
    /// the PDF export is the same whatever the DPI of the screen
    procedure TestExportIndependentOfScreenDpi;
    /// a call out of order or with a wrong argument raises EPdfReport
    procedure TestMisuseRaises;
    /// PDF/A and Tagged keep the base-14 replacement off, in any order
    procedure TestPdfAEmbedsStandardFonts;
  private
    procedure RunMisuse(const Params: array of const);
  end;

implementation

procedure TReportTests.TestMMHelpers;
begin
  // 2540 units (= 1 inch) at 96 DPI -> 96 pixels
  CheckEqual(96,  MMToPixels(2540, 96),  'MMToPixels(2540,96)');
  // half inch at 96 DPI -> 48 pixels (MulDiv rounding)
  CheckEqual(48,  MMToPixels(1270, 96),  'MMToPixels(1270,96)');
  // A4 width 21000 units at 96 DPI -> 794 pixels (MulDiv rounding)
  CheckEqual(794, MMToPixels(21000, 96), 'A4 width @ 96 DPI');
  // round-trip: PixelsToMM(MMToPixels(x,dpi),dpi) ≈ x  (MulDiv precision)
  CheckEqual(2540, PixelsToMM(MMToPixels(2540, 96), 96), 'round-trip 2540');
end;

procedure TReportTests.TestDrawCommandRecording;
var
  Report: TGDIPages;
begin
  Report := TGDIPages.Create(nil);
  try
    Report.NewPage;
    Report.SetFont('Arial', 12);
    Report.DrawText(100, 100, 'Hallo Welt');
    Report.EndDoc;
    CheckEqual(1, Report.PageCount, 'PageCount = 1');
    Check(Length(Report.Pages[0].Commands) > 0, 'Commands not empty');
    CheckEqual(Ord(dckDrawText),
                Ord(Report.Pages[0].Commands[0].Kind), 'Kind = dckDrawText');
    CheckEqual('Hallo Welt',
             Report.Pages[0].Commands[0].Text, 'Text = Hallo Welt');
    CheckEqual(12, Report.Pages[0].Commands[0].FontSize, 'FontSize = 12');
    CheckEqual('Arial',
             Report.Pages[0].Commands[0].FontName, 'FontName = Arial');
  finally
    Report.Free;
  end;
end;

procedure TReportTests.TestMultiplePages;
var
  Report: TGDIPages;
begin
  Report := TGDIPages.Create(nil);
  try
    Report.NewPage;
    Report.DrawText(0, 0, 'Seite 1');
    Report.NewPage;
    Report.DrawText(0, 0, 'Seite 2');
    Report.NewPage;
    Report.DrawText(0, 0, 'Seite 3');
    Report.EndDoc;
    CheckEqual(3, Report.PageCount, 'PageCount = 3');
    CheckEqual('Seite 1', Report.Pages[0].Commands[0].Text, 'Page 0 text');
    CheckEqual('Seite 2', Report.Pages[1].Commands[0].Text, 'Page 1 text');
    CheckEqual('Seite 3', Report.Pages[2].Commands[0].Text, 'Page 2 text');
  finally
    Report.Free;
  end;
end;

procedure TReportTests.TestSaveRestoreLayout;
var
  Report: TGDIPages;
  Cmd: TDrawCommand;
begin
  Report := TGDIPages.Create(nil);
  try
    Report.NewPage;
    Report.SetFont('Arial', 12);
    Report.TextColor := clBlack;
    Report.SaveLayout;
    // Change font + color
    Report.SetFont('Helvetica', 24);
    Report.TextColor := clRed;
    Report.RestoreLayout;
    // Draw - should use the restored Arial 12 / clBlack
    Report.DrawText(0, 0, 'Restored');
    Report.EndDoc;
    Cmd := Report.Pages[0].Commands[0];
    CheckEqual(12, Cmd.FontSize, 'FontSize restored to 12');
    CheckEqual('Arial', Cmd.FontName, 'FontName restored to Arial');
    CheckEqual(clBlack, Cmd.Color, 'Color restored to clBlack');
  finally
    Report.Free;
  end;
end;

procedure TReportTests.TestSaveLayoutStack;
var
  Report: TGDIPages;
begin
  Report := TGDIPages.Create(nil);
  try
    Report.NewPage;
    Report.SetFont('Arial', 10);
    Report.SaveLayout;               // depth 1 - Arial 10
    Report.SetFont('Helvetica', 14);
    Report.SaveLayout;               // depth 2 - Helvetica 14
    Report.SetFont('Courier', 18);
    Report.RestoreLayout;            // back to Helvetica 14
    Report.DrawText(0, 0, 'H14');
    Report.RestoreLayout;            // back to Arial 10
    Report.DrawText(0, 200, 'A10');
    Report.EndDoc;
    CheckEqual(14, Report.Pages[0].Commands[0].FontSize, 'Depth-2 restore');
    CheckEqual(10, Report.Pages[0].Commands[1].FontSize, 'Depth-1 restore');
  finally
    Report.Free;
  end;
end;

procedure TReportTests.TestBeginEndTableRestoresLayout;
var
  Report: TGDIPages;
  Layout: TTableLayout;
  Cmd: TDrawCommand;
begin
  Report := TGDIPages.Create(nil);
  try
    Report.NewPage;
    // Setze Font VOR der Tabelle
    Report.SetFont('Arial', 14);
    // Erstelle TTableLayout mit allen erforderlichen Feldern
    FillChar(Layout, SizeOf(Layout), 0);
    SetLength(Layout.ColumnWidths, 1);
    SetLength(Layout.ColumnAligns, 1);
    Layout.ColumnWidths[0] := 17000;  // eine breite Spalte
    Layout.ColumnAligns[0] := tcaLeft;
    Layout.HeaderFontName := 'Arial';
    Layout.HeaderFontSize := 12;
    Layout.BodyFontName := 'Arial';
    Layout.BodyFontSize := 10;
    Layout.HeaderBkColor := clSilver;
    Layout.BodyBkColor := clWhite;
    // BeginTable -> SaveLayout (Arial 14 wird gespeichert)
    Report.BeginTable(Layout);
    // Ändere Font innerhalb der Tabelle
    Report.SetFont('Courier', 9);
    // EndTable -> RestoreLayout (soll Arial 14 wiederherstellen)
    Report.EndTable;
    // Zeichne Text NACH der Tabelle - muss Arial 14 verwenden
    Report.DrawText(0, 0, 'NachTabelle');
    Report.EndDoc;
    // Letzter Command = DrawText nach EndTable
    Cmd := Report.Pages[0].Commands[High(Report.Pages[0].Commands)];
    CheckEqual('Arial', Cmd.FontName, 'Font nach EndTable = Font vor BeginTable');
    CheckEqual(14, Cmd.FontSize, 'FontSize nach EndTable = 14');
  finally
    Report.Free;
  end;
end;

procedure TReportTests.TestPageDimensions;
var
  Report: TGDIPages;
begin
  Report := TGDIPages.Create(nil);
  try
    Report.PaperSize := psA4;
    Report.MarginLeft := 2000;  // 20 mm
    Report.MarginRight := 2000;
    Report.MarginTop := 2000;
    Report.MarginBottom := 2000;
    Report.NewPage;
    // A4 paper: 21000 x 29700; minus 4 x 2000 mm margins
    CheckEqual(17000, Report.PageWidth, 'A4 portrait PageWidth');
    CheckEqual(25700, Report.PageHeight, 'A4 portrait PageHeight');
    Report.EndDoc;
  finally
    Report.Free;
  end;
end;

procedure TReportTests.TestDrawLine;
var
  Report: TGDIPages;
  Cmd: TDrawCommand;
begin
  Report := TGDIPages.Create(nil);
  try
    Report.NewPage;
    Report.DrawLine(0, 500, 10000, 500, 2, clNavy);
    Report.EndDoc;
    CheckEqual(1, Length(Report.Pages[0].Commands), 'one command');
    Cmd := Report.Pages[0].Commands[0];
    CheckEqual(Ord(dckDrawLine), Ord(Cmd.Kind), 'Kind = dckDrawLine');
    CheckEqual(0, Cmd.X, 'X1 = 0');
    CheckEqual(500, Cmd.Y, 'Y1 = 500');
    CheckEqual(10000, Cmd.X2, 'X2 = 10000');
    CheckEqual(500, Cmd.Y2, 'Y2 = 500');
    CheckEqual(2, Cmd.LineWidth, 'LineWidth = 2');
    CheckEqual(clNavy, Cmd.Color, 'Color = clNavy');
  finally
    Report.Free;
  end;
end;

procedure TReportTests.TestDrawFilledRect;
var
  Report: TGDIPages;
  Cmd: TDrawCommand;
begin
  Report := TGDIPages.Create(nil);
  try
    Report.NewPage;
    Report.DrawFilledRect(100, 200, 3000, 800, clSilver);
    Report.EndDoc;
    CheckEqual(1, Length(Report.Pages[0].Commands), 'one command');
    Cmd := Report.Pages[0].Commands[0];
    CheckEqual(Ord(dckFillRect), Ord(Cmd.Kind), 'Kind = dckFillRect');
    CheckEqual(100, Cmd.X, 'X1');
    CheckEqual(200, Cmd.Y, 'Y1');
    CheckEqual(3000, Cmd.X2, 'X2');
    CheckEqual(800, Cmd.Y2, 'Y2');
    CheckEqual(clSilver, Cmd.Color, 'Color = clSilver');
  finally
    Report.Free;
  end;
end;

procedure TReportTests.TestTextAlignment;
var
  Report: TGDIPages;
begin
  Report := TGDIPages.Create(nil);
  try
    Report.NewPage;
    Report.DrawText(0, 0, 'Left');         // Align = 0
    Report.DrawTextRight(0, 0, 'Right');   // Align = 1
    Report.DrawTextCenter(0, 0, 'Center'); // Align = 2
    Report.DrawTextAt(500, 0, 'At');       // Align = 0 (same as DrawText)
    Report.EndDoc;
    CheckEqual(0, Report.Pages[0].Commands[0].Align, 'DrawText -> left');
    CheckEqual(1, Report.Pages[0].Commands[1].Align, 'DrawTextRight -> right');
    CheckEqual(2, Report.Pages[0].Commands[2].Align, 'DrawTextCenter -> center');
    CheckEqual(0, Report.Pages[0].Commands[3].Align, 'DrawTextAt -> left');
  finally
    Report.Free;
  end;
end;

procedure TReportTests.TestTextAlignmentXPosition;
var
  Report: TGDIPages;
  Cmd: TDrawCommand;
  PW: Integer;
begin
  // --- Right-Align X=0: Cmd.X = PageWidth - TextWidthMM ---
  Report := TGDIPages.Create(nil);
  try
    Report.NewPage;
    Report.DrawTextRight(0, 0, 'Right');
    Report.EndDoc;
    Cmd := Report.Pages[0].Commands[0];
    PW := Report.PageWidth;
    CheckEqual(PW - Cmd.TextWidthMM, Cmd.X,
      'Right-align X=0: Cmd.X vorberechnet = PageWidth - TextWidth');
  finally
    Report.Free;
  end;

  // --- Right-Align X>0: Cmd.X = X - TextWidthMM ---
  Report := TGDIPages.Create(nil);
  try
    Report.NewPage;
    Report.DrawTextRight(10000, 0, 'Right');
    Report.EndDoc;
    Cmd := Report.Pages[0].Commands[0];
    CheckEqual(10000 - Cmd.TextWidthMM, Cmd.X,
      'Right-align X>0: Cmd.X = X - TextWidth');
  finally
    Report.Free;
  end;

  // --- Center-Align X=0: Cmd.X = (PageWidth - TextWidthMM) div 2 ---
  Report := TGDIPages.Create(nil);
  try
    Report.NewPage;
    Report.DrawTextCenter(0, 0, 'Center');
    Report.EndDoc;
    Cmd := Report.Pages[0].Commands[0];
    PW := Report.PageWidth;
    CheckEqual((PW - Cmd.TextWidthMM) div 2, Cmd.X,
      'Center-align X=0: Cmd.X = (PageWidth - TextWidth) div 2');
  finally
    Report.Free;
  end;
end;

procedure TReportTests.TestMoveToNextLine;
var
  Report: TGDIPages;
begin
  Report := TGDIPages.Create(nil);
  try
    Report.NewPage;
    CheckEqual(0, Report.CurrentY, 'CurrentY starts at 0');
    Report.MoveToNextLine(350);
    CheckEqual(350, Report.CurrentY, 'After +350');
    Report.MoveToNextLine(200);
    CheckEqual(550, Report.CurrentY, 'After +200');
    { AddVerticalSpace takes millimetres, MoveToNextLine 1/100 mm - both land
      in the same fCurrentY, so 5 mm must be 500 units }
    Report.AddVerticalSpace(5);
    CheckEqual(1050, Report.CurrentY, 'After +5 mm');
    Report.EndDoc;
  finally
    Report.Free;
  end;
end;

procedure TReportTests.TestFontConstants;
begin
  Check(REPORT_FONT_SANS  <> '', 'REPORT_FONT_SANS not empty');
  Check(REPORT_FONT_SERIF <> '', 'REPORT_FONT_SERIF not empty');
  Check(REPORT_FONT_MONO  <> '', 'REPORT_FONT_MONO not empty');
  { the three branches must match PDF_FONT_TTF_* in mormot.pdf one for
    one (REPORT_FONT_* only aliases them) -
    this test expected Arial/Times New Roman/Courier New long after the
    constants moved to the ClearType families, and had no OSDARWIN branch at
    all, so it failed on Windows and would have failed on macOS too }
  {$IFDEF OSWINDOWS}
  CheckEqual('Calibri', REPORT_FONT_SANS, 'Windows SANS = Calibri');
  CheckEqual('Cambria', REPORT_FONT_SERIF, 'Windows SERIF = Cambria');
  CheckEqual('Consolas', REPORT_FONT_MONO, 'Windows MONO = Consolas');
  {$ELSE}
  {$IFDEF OSDARWIN}
  CheckEqual('Trebuchet MS', REPORT_FONT_SANS, 'macOS SANS = Trebuchet MS');
  CheckEqual('Georgia', REPORT_FONT_SERIF, 'macOS SERIF = Georgia');
  CheckEqual('Andale Mono', REPORT_FONT_MONO, 'macOS MONO = Andale Mono');
  {$ELSE}
  CheckEqual('Liberation Sans', REPORT_FONT_SANS, 'Unix SANS = Liberation Sans');
  CheckEqual('Liberation Serif', REPORT_FONT_SERIF, 'Unix SERIF = Liberation Serif');
  CheckEqual('Liberation Mono', REPORT_FONT_MONO, 'Unix MONO = Liberation Mono');
  {$ENDIF OSDARWIN}
  {$ENDIF OSWINDOWS}
end;

procedure TReportTests.TestTaggedRepeatedHeaderAndTitle;
var
  Report: TGDIPages;
  Layout: TTableLayout;
  MS: TMemoryStream;
  s: RawByteString;
  i, p, Repeats, FirstPageRepeats: Integer;
begin
  Report := TGDIPages.Create(nil);
  MS := TMemoryStream.Create;
  try
    Report.ExportPdfTagged := true;
    Report.NewPage;
    { no Title set: the first H1 has to name the document (B-10) }
    Report.DrawHeading(1, 'Quarterly R&D');
    FillChar(Layout, SizeOf(Layout), 0);
    SetLength(Layout.ColumnWidths, 2);
    SetLength(Layout.ColumnAligns, 2);
    Layout.ColumnWidths[0] := 5000;
    Layout.ColumnWidths[1] := 5000;
    Layout.ColumnAligns[0] := tcaLeft;
    Layout.ColumnAligns[1] := tcaRight;
    Layout.HeaderBkColor := clSilver;
    Layout.BodyBkColor := clWhite;
    Report.BeginTable(Layout);
    Report.DrawTableHeader(['Item', 'Value']);
    for i := 1 to 150 do
      Report.DrawTableRow(['Row ' + Int32ToUtf8(i), Int32ToUtf8(i * 10)]);
    Report.EndTable;
    Report.EndDoc;
    Check(Report.PageCount > 1, 'the table paginates');
    { the header row repeated on a continuation page is recorded apart from
      the original, so the export can mark it as an artifact }
    Repeats := 0;
    FirstPageRepeats := 0;
    for p := 0 to Report.PageCount - 1 do
      for i := 0 to High(Report.Pages[p].Commands) do
        if (Report.Pages[p].Commands[i].Kind = dckBeginTR) and
           (Report.Pages[p].Commands[i].Color = 2) then
        begin
          Inc(Repeats);
          if p = 0 then
            Inc(FirstPageRepeats);
        end;
    CheckEqual(Report.PageCount - 1, Repeats, 'one repeated header per continuation page');
    CheckEqual(0, FirstPageRepeats, 'the original header row is tagged');
    { BeginArtifact/EndArtifact and the struct stack stay balanced, or the
      export raises and returns false }
    Check(Report.ExportPdfStream(MS), 'tagged export succeeds');
    SetLength(s, MS.Size);
    MS.Position := 0;
    MS.Read(pointer(s)^, MS.Size);
    Check(Pos(RawByteString('<rdf:li xml:lang="x-default">Quarterly R&amp;D</rdf:li>'), s) > 0,
      'dc:title falls back to the first H1');
  finally
    MS.Free;
    Report.Free;
  end;
end;

procedure TReportTests.TestPlatformIndependentMetrics;
const
  { Adobe AFM advances of the base-14 Helvetica, in 1000-per-em units:
    H=722 e=556 l=222 l=222 o=556 -> 'Hello' = 2278, space = 278.
    Taken from the AFM, not from our own code, so this test fails if the
    engine ever measures with something other than the font the PDF uses. }
  W_HELLO = 2278;
  W_SPACE = 278;
  SIZE    = 10;
  FACTOR  = 1.1;
var
  Report: TGDIPages;
  ExpectedW, ExpectedLH, PairW: Integer;
  Lines: Integer;

  function CountTextCmds(P: Integer): Integer;
  var
    j: Integer;
  begin
    Result := 0;
    for j := 0 to High(Report.Pages[P].Commands) do
      if Report.Pages[P].Commands[j].Kind = dckDrawText then
        Inc(Result);
  end;

begin
  { PDF points -> 1/100 mm is x 2540/72 }
  ExpectedW  := Round(W_HELLO * SIZE / 1000 * 2540 / 72);
  ExpectedLH := Round(SIZE * FACTOR * 2540 / 72);
  PairW      := Round((W_HELLO * 2 + W_SPACE) * SIZE / 1000 * 2540 / 72);
  Report := TGDIPages.Create(nil);
  try
    Report.ExportPdfStandardFonts := true; // base-14 AFM widths on every OS
    Report.PaperSize   := psA4;
    Report.Orientation := poPortrait;
    Report.LineHeightFactor := FACTOR;
    Report.NewPage;
    Report.SetFont('Helvetica', SIZE);
    { right-aligned text is placed at PageWidth - TextWidth, so the recorded X
      reveals the width the layout measured }
    Report.DrawTextRight(0, 0, 'Hello');
    CheckEqual(Report.PageWidth - ExpectedW, Report.Pages[0].Commands[0].X,
      'Helvetica 10pt measures Hello with its AFM width');
    { line breaking happens at the same place on every platform: the pair fits
      just above its own width and wraps just below it }
    Report.ForceNewPage;
    Report.DrawTextWrapped(0, PairW + 100, Report.CurrentY, 'Hello Hello');
    CheckEqual(1, CountTextCmds(1), 'pair fits on one line');
    Report.ForceNewPage;
    Report.DrawTextWrapped(0, PairW - 100, Report.CurrentY, 'Hello Hello');
    Lines := CountTextCmds(2);
    CheckEqual(2, Lines, 'pair wraps into two lines');
    { and those lines are exactly one line height apart }
    CheckEqual(ExpectedLH,
      Report.Pages[2].Commands[1].Y - Report.Pages[2].Commands[0].Y,
      'line advance is FontSize x LineHeightFactor, not a widgetset height');
    { the wrapped line keeps its separator for the tagged text stream; the
      width it was measured with excludes it }
    CheckEqual('Hello ', Report.Pages[2].Commands[0].Text, 'first wrapped line');
    CheckEqual(ExpectedW, Report.Pages[2].Commands[0].TextWidthMM,
      'first wrapped line measured without its separator');
    CheckEqual('Hello', Report.Pages[2].Commands[1].Text, 'second wrapped line');
    Report.EndDoc;
  finally
    Report.Free;
  end;
end;

procedure TReportTests.TestTableFooterRow;
var
  Report: TGDIPages;
  Layout: TTableLayout;
  MS: TMemoryStream;
  i, p, Footers, HeaderBk, FooterBk, LastTR: Integer;
  Cmd: TDrawCommand;
begin
  Report := TGDIPages.Create(nil);
  MS := TMemoryStream.Create;
  try
    Report.ExportPdfTagged := true;
    Report.NewPage;
    Report.DrawHeading(1, 'Order List');
    FillChar(Layout, SizeOf(Layout), 0);
    SetLength(Layout.ColumnWidths, 2);
    SetLength(Layout.ColumnAligns, 2);
    Layout.ColumnWidths[0] := 5000;
    Layout.ColumnWidths[1] := 5000;
    Layout.ColumnAligns[0] := tcaLeft;
    Layout.ColumnAligns[1] := tcaRight;
    Layout.HeaderBkColor := clSilver;
    Layout.BodyBkColor := clWhite;
    Report.BeginTable(Layout);
    Report.DrawTableHeader(['Item', 'Value']);
    for i := 1 to 3 do
      Report.DrawTableRow(['Row ' + Int32ToUtf8(i), Int32ToUtf8(i * 10)]);
    { the Footer* fields are unset, so the footer takes the header's look }
    Report.DrawTableFooter(['Total', '60']);
    Report.EndTable;
    Report.EndDoc;
    { exactly one footer row (dckBeginTR.Color = 3), and it is the last row }
    Footers := 0;
    LastTR := -1;
    HeaderBk := 0;
    FooterBk := -1;
    for p := 0 to Report.PageCount - 1 do
      for i := 0 to High(Report.Pages[p].Commands) do
      begin
        Cmd := Report.Pages[p].Commands[i];
        if Cmd.Kind = dckBeginTR then
        begin
          LastTR := Cmd.Color;
          if Cmd.Color = 3 then
            inc(Footers);
        end
        else if Cmd.Kind = dckFillRect then
        begin
          if (LastTR = 1) and (HeaderBk = 0) then
            HeaderBk := Cmd.Color;
          if (LastTR = 3) and (FooterBk < 0) then
            FooterBk := Cmd.Color;
        end;
      end;
    CheckEqual(1, Footers, 'one footer row');
    CheckEqual(3, LastTR, 'the footer is the last row of the table');
    CheckEqual(HeaderBk, FooterBk, 'an unset footer style follows the header');
    { the THead/TBody/TFoot groups have to be opened and closed in order, or
      the struct stack is unbalanced and the export raises }
    Check(Report.ExportPdfStream(MS), 'tagged export with a footer succeeds');
  finally
    MS.Free;
    Report.Free;
  end;
end;

procedure TReportTests.TestTableGridColor;

  // the colours of all cell borders the table records: -1 none, -2 mixed
  function GridColorOf(GridColor: TColor): Integer;
  var
    Report: TGDIPages;
    Layout: TTableLayout;
    i: Integer;
    Cmd: TDrawCommand;
  begin
    result := -1;
    Report := TGDIPages.Create(nil);
    try
      Report.NewPage;
      FillChar(Layout, SizeOf(Layout), 0);
      SetLength(Layout.ColumnWidths, 2);
      SetLength(Layout.ColumnAligns, 2);
      Layout.ColumnWidths[0] := 5000;
      Layout.ColumnWidths[1] := 5000;
      Layout.GridColor := GridColor;
      Report.BeginTable(Layout);
      Report.DrawTableHeader(['Item', 'Value']);
      Report.DrawTableRow(['Row', '10']);
      Report.DrawTableFooter(['Total', '10']);
      Report.EndTable;
      Report.EndDoc;
      for i := 0 to High(Report.Pages[0].Commands) do
      begin
        Cmd := Report.Pages[0].Commands[i];
        if Cmd.Kind = dckDrawRect then
          if result = -1 then
            result := Cmd.Color
          else if result <> Cmd.Color then
            result := -2;
      end;
    finally
      Report.Free;
    end;
  end;

begin
  // GridColor 0 is clBlack, the borders' colour before the field existed
  CheckEqual(clBlack, GridColorOf(0), 'unset GridColor draws black borders');
  CheckEqual($C0C0C0, GridColorOf($C0C0C0),
    'GridColor on the header, data and footer borders');
end;

procedure TReportTests.TestTableUnsetBackground;

  { the cell fills the table records: Black counts those of colour 0, First
    is the first fill (the header's) in mode 0 and the last one otherwise }
  procedure Fills(Mode: integer; out Black: integer; out First: TColor);
  var
    Report: TGDIPages;
    Layout: TTableLayout;
    i: Integer;
    Cmd: TDrawCommand;
  begin
    Black := 0;
    First := -1;
    Report := TGDIPages.Create(nil);
    try
      Report.NewPage;
      FillChar(Layout, SizeOf(Layout), 0);
      SetLength(Layout.ColumnWidths, 2);
      SetLength(Layout.ColumnAligns, 2);
      Layout.ColumnWidths[0] := 5000;
      Layout.ColumnWidths[1] := 5000;
      case Mode of
        0:
          begin // nothing but the columns
            Report.BeginTable(Layout);
            Report.DrawTableHeader(['Item', 'Value']);
            Report.DrawTableRow(['Row', '10']);
            Report.DrawTableFooter(['Total', '10']);
            Report.EndTable;
          end;
        1:
          begin // a styled table whose footer sets its font style only
            Layout.HeaderBkColor := clSilver;
            Layout.BodyBkColor := clWhite;
            Layout.FooterFontStyle := [fsBold];
            Report.BeginTable(Layout);
            Report.DrawTableHeader(['Item', 'Value']);
            Report.DrawTableRow(['Row', '10']);
            Report.DrawTableFooter(['Total', '10']);
            Report.EndTable;
          end;
      else
        begin // the legacy overload, after a table of another layout
          Layout.BodyBkColor := clYellow;
          Report.BeginTable(Layout);
          Report.DrawTableRow(['Row', '10']);
          Report.EndTable;
          Report.BeginTable([5000, 5000], []);
          Report.DrawTableRow(['Row', '10']);
          Report.EndTable;
        end;
      end;
      Report.EndDoc;
      for i := 0 to High(Report.Pages[0].Commands) do
      begin
        Cmd := Report.Pages[0].Commands[i];
        if Cmd.Kind = dckFillRect then
        begin
          if First = -1 then
            First := Cmd.Color;
          if Cmd.Color = 0 then
            inc(Black);
        end;
      end;
      if Mode >= 1 then
      begin
        // the last fill: the footer's, or the legacy table's
        for i := High(Report.Pages[0].Commands) downto 0 do
          if Report.Pages[0].Commands[i].Kind = dckFillRect then
          begin
            First := Report.Pages[0].Commands[i].Color;
            break;
          end;
      end;
    finally
      Report.Free;
    end;
  end;

var
  black: integer;
  first: TColor;
begin
  Fills(0, black, first);
  CheckEqual(black, 0, 'no black fill in an unstyled table');
  CheckEqual(first, $E0E0E0, 'an unset header is light grey');
  Fills(1, black, first);
  CheckEqual(black, 0, 'a footer setting its style only is not black');
  CheckEqual(first, clSilver, 'it takes the header background');
  Fills(2, black, first);
  CheckEqual(black, 0, 'no black fill in a legacy table');
  CheckEqual(first, clWhite,
    'the legacy table takes nothing of the table before');
end;

procedure TReportTests.TestTableGroupsAcrossPages;
var
  Report: TGDIPages;
  Layout: TTableLayout;
  MS: TMemoryStream;
  i, p, Repeats: Integer;
begin
  Report := TGDIPages.Create(nil);
  MS := TMemoryStream.Create;
  try
    Report.ExportPdfTagged := true;
    Report.NewPage;
    Report.DrawHeading(1, 'Long List');
    FillChar(Layout, SizeOf(Layout), 0);
    SetLength(Layout.ColumnWidths, 2);
    SetLength(Layout.ColumnAligns, 2);
    Layout.ColumnWidths[0] := 5000;
    Layout.ColumnWidths[1] := 5000;
    Layout.HeaderBkColor := clSilver;
    Layout.BodyBkColor := clWhite;
    Report.BeginTable(Layout);
    Report.DrawTableHeader(['Item', 'Value']);
    for i := 1 to 150 do
      Report.DrawTableRow(['Row ' + Int32ToUtf8(i), Int32ToUtf8(i * 10)]);
    Report.DrawTableFooter(['Total', '113250']);
    Report.EndTable;
    Report.EndDoc;
    Check(Report.PageCount > 1, 'the table paginates');
    Repeats := 0;
    for p := 0 to Report.PageCount - 1 do
      for i := 0 to High(Report.Pages[p].Commands) do
        if (Report.Pages[p].Commands[i].Kind = dckBeginTR) and
           (Report.Pages[p].Commands[i].Color = 2) then
          inc(Repeats);
    Check(Repeats > 0, 'the header row is repeated');
    { A repeated header is an artifact and must not open a second THead, and
      the TBody stays open across the page break: otherwise a struct element
      is left open and the export raises instead of returning true (R-14) }
    Check(Report.ExportPdfStream(MS), 'row groups stay balanced across pages');
  finally
    MS.Free;
    Report.Free;
  end;
end;

procedure TReportTests.TestListItemBullet;
var
  Report: TGDIPages;
  i: Integer;
  t: RawByteString;
begin
  // the default bullet has to reach the command as UTF-8 bytes: as the
  // default value '• ' of a parameter, compiled under CODEPAGE UTF8, it was
  // converted at the call site and arrived as '?'
  Report := TGDIPages.Create(nil);
  try
    Report.NewPage;
    Report.DrawListItem(800, Report.CurrentY, 'Item');
    Report.EndDoc;
    t := '';
    for i := 0 to High(Report.Pages[0].Commands) do
      if Report.Pages[0].Commands[i].Kind = dckDrawText then
      begin
        t := Report.Pages[0].Commands[i].Text;
        break;
      end;
    CheckEqual(8, Length(t), 'bullet, space and item');
    Check((Length(t) >= 4) and (ord(t[1]) = $E2) and (ord(t[2]) = $80) and (ord(t[3]) = $A2) and (t[4] = ' '),
      'U+2022 as UTF-8');
  finally
    Report.Free;
  end;
end;

procedure TReportTests.TestParagraphKeepsQuotes;
const
  QUOTED = '"one two three four five six" end';
var
  Report: TGDIPages;
  i, lines: Integer;
  t: RawUtf8;
begin
  // words are split at spaces only: a quote character is text - the former
  // TStringList split dropped the quotes and kept the quoted part as one word
  Report := TGDIPages.Create(nil);
  try
    Report.NewPage;
    Report.DrawParagraph(0, 3000, Report.CurrentY, QUOTED); // 30 mm: must wrap
    Report.EndDoc;
    t := '';
    lines := 0;
    for i := 0 to High(Report.Pages[0].Commands) do
      if Report.Pages[0].Commands[i].Kind = dckDrawText then
      begin
        t := t + Report.Pages[0].Commands[i].Text; // separators drawn
        inc(lines);
      end;
    Check(lines > 1, 'the quoted part wraps like any text');
    CheckEqual(t, QUOTED, 'quotes kept');
  finally
    Report.Free;
  end;
end;

procedure TReportTests.TestRenderZoomFont;
var
  Report: TGDIPages;
  bmp: TBitmap;
  base, dest, size, i: integer;
begin
  Report := TGDIPages.Create(nil);
  bmp := TBitmap.Create;
  try
    Report.NewPage;
    Report.DrawText('zoomed');
    Report.EndDoc;
    // a screen's resolution: at 72 dpi a pixel height is a whole point size
    bmp.Canvas.Font.PixelsPerInch := 96;
    size := 0;
    for i := 0 to High(Report.Pages[0].Commands) do
      if Report.Pages[0].Commands[i].Kind = dckDrawText then
        size := Report.Pages[0].Commands[i].FontSize;
    CheckEqual(size, 10, 'the text at 10 pt');
    base := MMToPixels(Report.Pages[0].PageHeight + Report.Pages[0].MarginTop +
      Report.Pages[0].MarginBottom, bmp.Canvas.Font.PixelsPerInch);
    // 75% as the preview computes it: 10 pt is 7.5 pt, no whole size
    dest := round(base * 0.75);
    bmp.Width := (dest * 7) div 10;
    bmp.Height := dest;
    Report.RenderPageToCanvas(bmp.Canvas, 0, bmp.Width, dest);
    CheckEqual(bmp.Canvas.Font.Height,
      -round(size * (dest / base) * bmp.Canvas.Font.PixelsPerInch / 72),
      'the pixel height of the zoomed size');
  finally
    bmp.Free;
    Report.Free;
  end;
end;

// true when s holds the key /AF, not only /AFRelationship
function HasAfKey(const s: RawUtf8): boolean;
var
  p: integer;
begin
  result := true;
  p := PosEx('/AF', s, 1);
  while p > 0 do
  begin
    if (p + 3 <= length(s)) and (s[p + 3] <> 'R') then
      exit;
    p := PosEx('/AF', s, p + 3);
  end;
  result := false;
end;

procedure TReportTests.TestExportPdfAttachment;
const
  XML = '<?xml version="1.0"?><rsm:CrossIndustryInvoice/>';
var
  Report: TGDIPages;
  MS: TMemoryStream;
  s: RawUtf8;
begin
  // R-26: ExportPdfStream owns its TPdfDocumentVcl, so a ZUGFeRD/Factur-X
  // invoice needs the attachment and the XMP extension as export options
  Report := TGDIPages.Create(nil);
  MS := TMemoryStream.Create;
  try
    Report.ExportPdfLevel := pdfa3U;
    Report.ExportPdfTagged := true;
    Report.NewPage;
    Report.DrawHeading(1, 'Invoice');
    Report.DrawParagraph(0, 10000, Report.CurrentY, 'Invoice data attached.');
    Report.EndDoc;
    Report.AddExportPdfAttachment(XML, 'factur-x.xml', 'Factur-X invoice data',
      'text/xml', afrAlternative);
    Report.ExportPdfMetadataExtension := PdfMetadataFacturX('EN 16931', 'factur-x.xml');
    Check(Report.ExportPdfStream(MS), 'PDF/A-3U export with attachment');
    FastSetString(s, MS.Memory, MS.Size);
    s := InflatePdf(s);
    Check(PosEx('<pdfaid:conformance>U</pdfaid:conformance>', s) > 0, 'PDF/A-3U');
    Check(HasAfKey(s), 'catalog carries /AF (ISO 19005-3 6.8)');
    Check(PosEx('/EmbeddedFiles', s) > 0, 'EmbeddedFiles name tree');
    Check(PosEx('/AFRelationship/Alternative', s) > 0, 'relationship Alternative');
    Check(PosEx(XML, s) > 0, 'the XML itself is embedded');
    Check(PosEx('<fx:ConformanceLevel>EN 16931</fx:ConformanceLevel>', s) > 0,
      'fx: profile in the XMP');
    Check(PosEx('<fx:DocumentFileName>factur-x.xml</fx:DocumentFileName>', s) > 0,
      'fx: file name in the XMP');
    Check(PosEx('<pdfaSchema:prefix>fx</pdfaSchema:prefix>', s) > 0,
      'fx: schema described');
  finally
    MS.Free;
    Report.Free;
  end;
end;

procedure TReportTests.TestExportUnicodeMetadata;
const
  // U+0416, outside every ANSI code page of Delphi 7's Latin systems
  ZH: RawUtf8 = {$ifdef HASCODEPAGE} #$0416 {$else} #$D0#$96 {$endif};
var
  Report: TGDIPages;
  MS: TMemoryStream;
  s: RawUtf8;
  pdfa: boolean;
begin
  // both XMP writers: the PDF/A packet and the PDF/UA one without PDF/A
  for pdfa := false to true do
  begin
    Report := TGDIPages.Create(nil);
    MS := TMemoryStream.Create;
    try
      if pdfa then
        Report.ExportPdfLevel := pdfa3U;
      Report.ExportPdfTagged := true;
      Report.UseOutlines := true;
      Report.Title := ZH + '-Title';
      Report.Author := ZH + '-Author';
      Report.Subject := ZH + '-Subject';
      Report.ExportPdfCreator := ZH + '-Creator';
      Report.NewPage;
      Report.DrawHeading(1, ZH + '-Head');
      Report.EndDoc;
      Report.AddExportPdfAttachment('<x/>', ZH + '.xml', ZH + '-Desc',
        'text/xml', afrAlternative);
      Check(Report.ExportPdfStream(MS), 'export');
      FastSetString(s, MS.Memory, MS.Size);
      s := InflatePdf(s);
      // U+0416 and '-T', '-A', '-S', '-H', '.x', '-D' as UTF-16BE
      Check(PosEx('/Title<FEFF0416002D0054', s) > 0, '/Info /Title');
      Check(PosEx('/Author<FEFF0416002D0041', s) > 0, '/Info /Author');
      Check(PosEx('/Subject<FEFF0416002D0053', s) > 0, '/Info /Subject');
      Check(PosEx('/Creator<FEFF0416002D0043', s) > 0, '/Info /Creator');
      Check(PosEx('/Title<FEFF0416002D0048', s) > 0, 'outline /Title');
      Check(PosEx('/F<FEFF0416002E0078', s) > 0, 'file spec /F');
      Check(PosEx('/UF<FEFF0416002E0078', s) > 0, 'file spec /UF');
      Check(PosEx('/Desc<FEFF0416002D0044', s) > 0, 'file spec /Desc');
      Check(PosEx('>' + ZH + '-Title</rdf:li>', s) > 0, 'dc:title in the XMP');
      Check(PosEx('>' + ZH + '-Author</rdf:li>', s) > 0, 'dc:creator in the XMP');
      Check(PosEx('>' + ZH + '-Creator</xmp:CreatorTool>', s) > 0,
        'xmp:CreatorTool');
      if pdfa then // the PDF/A packet alone carries the subject
        Check(PosEx('>' + ZH + '-Subject</rdf:li>', s) > 0,
          'dc:description in the XMP');
    finally
      MS.Free;
      Report.Free;
    end;
  end;
end;

procedure TReportTests.TestTableFooterRowHeader;

  // the inflated tagged PDF of a table with two footer rows
  function MakePdf(RowHeader: boolean; out Marked: Integer): RawUtf8;
  var
    Report: TGDIPages;
    Layout: TTableLayout;
    MS: TMemoryStream;
    p, i: Integer;
  begin
    result := '';
    Marked := 0;
    Report := TGDIPages.Create(nil);
    MS := TMemoryStream.Create;
    try
      Report.ExportPdfTagged := true;
      Report.NewPage;
      Report.DrawHeading(1, 'Totals');
      FillChar(Layout, SizeOf(Layout), 0);
      SetLength(Layout.ColumnWidths, 2);
      SetLength(Layout.ColumnAligns, 2);
      Layout.ColumnWidths[0] := 5000;
      Layout.ColumnWidths[1] := 5000;
      Layout.ColumnAligns[0] := tcaLeft;
      Layout.ColumnAligns[1] := tcaRight;
      Layout.FooterRowHeader := RowHeader;
      Report.BeginTable(Layout);
      Report.DrawTableHeader(['Item', 'Value']);
      Report.DrawTableRow(['Row 1', '10']);
      Report.DrawTableFooter(['Net', '10']);
      Report.DrawTableFooter(['Total', '12']);
      Report.EndTable;
      Report.EndDoc;
      for p := 0 to Report.PageCount - 1 do
        for i := 0 to High(Report.Pages[p].Commands) do
          if Report.Pages[p].Commands[i].RowHeader then
            inc(Marked);
      Check(Report.ExportPdfStream(MS), 'tagged export with row headers');
      FastSetString(result, MS.Memory, MS.Size);
      result := InflatePdf(result);
    finally
      MS.Free;
      Report.Free;
    end;
  end;

var
  s: RawUtf8;
  Marked: Integer;
begin
  { opt-in: the first cell of each footer row heads its row (PDF/UA-1 7.5) }
  s := MakePdf(true, Marked);
  CheckEqual(2, Marked, 'the first cell of both footer rows is recorded as a row header');
  CheckEqual(2, CountOccurrences('/Scope/Row', s), 'two TH with /Scope /Row');
  CheckEqual(2, CountOccurrences('/Scope/Column', s), 'the header row keeps /Scope /Column');
  { off by default: footer cells stay TD }
  s := MakePdf(false, Marked);
  CheckEqual(0, Marked, 'no row header without the option');
  CheckEqual(0, CountOccurrences('/Scope/Row', s), 'no /Scope /Row without the option');
end;

procedure TReportTests.TestExportPdfPageMode;

  function MakePdf(Mode: TPdfPageMode; Level: TPdfALevel;
    Tagged: boolean = true): RawUtf8;
  var
    Report: TGDIPages;
    MS: TMemoryStream;
  begin
    result := '';
    Report := TGDIPages.Create(nil);
    MS := TMemoryStream.Create;
    try
      Report.ExportPdfLevel := Level;
      Report.ExportPdfTagged := Tagged and
                                (Level <> pdfaNone);
      Report.NewPage;
      Report.DrawHeading(1, 'Invoice');
      Report.EndDoc;
      Report.AddExportPdfAttachment('<x/>', 'factur-x.xml', 'data',
        'text/xml', afrAlternative);
      Report.ExportPdfPageMode := Mode;
      Check(Report.ExportPdfStream(MS), 'export with a page mode');
      FastSetString(result, MS.Memory, MS.Size);
      result := InflatePdf(result);
    finally
      MS.Free;
      Report.Free;
    end;
  end;

var
  s: RawUtf8;
  Report: TGDIPages;
  MS: TMemoryStream;
begin
  s := MakePdf(pmUseNone, pdfaNone);
  CheckEqual(0, PosEx('/PageMode', s), 'pmUseNone writes no /PageMode');
  Check(PosEx('%PDF-1.3', s) = 1, 'and leaves the version alone');
  s := MakePdf(pmUseAttachments, pdfaNone);
  Check(PosEx('/PageMode/UseAttachments', s) > 0, '/PageMode /UseAttachments');
  Check(PosEx('%PDF-1.6', s) = 1, 'UseAttachments raises the version to 1.6');
  s := MakePdf(pmUseAttachments, pdfa3U);
  Check(PosEx('/PageMode/UseAttachments', s) > 0, 'with PDF/A-3U as well');
  Check(PosEx('%PDF-1.7', s) = 1, 'PDF/A-3 stays at 1.7');
  // without Tagged, which raised it again: the default ExportPdfFileFormat
  // pdf13 was set after the PDF/A-3 document was created
  s := MakePdf(pmUseNone, pdfa3U, false);
  Check(PosEx('%PDF-1.7', s) = 1, 'PDF/A-3 untagged stays at 1.7');
  { PDF/A-1 is PDF 1.4: the mode is refused, even without any attachment }
  Report := TGDIPages.Create(nil);
  MS := TMemoryStream.Create;
  try
    Report.ExportPdfLevel := pdfa1B;
    Report.NewPage;
    Report.DrawHeading(1, 'Invoice');
    Report.EndDoc;
    Report.ExportPdfPageMode := pmUseAttachments;
    Check(not Report.ExportPdfStream(MS), 'UseAttachments refused with PDF/A-1');
  finally
    MS.Free;
    Report.Free;
  end;
end;

procedure TReportTests.TestFrame;
var
  Report: TGDIPages;
  Cmds: TDrawCommandList;
  i, Y0, Bottom1, Bottom2, Lines: Integer;
begin
  Report := TGDIPages.Create(nil);
  try
    Report.MarginLeft := 2000;
    Report.MarginRight := 2000;
    Report.NewPage;
    Report.SetFont('Helvetica', 10);
    Report.DrawText(0, 0, 'before');
    Report.MoveToNextLine(1000);
    Y0 := Report.CurrentY;
    { a frame on the right: X relative to it, the paragraph wraps at its width }
    Report.BeginFrame(9000, Y0, 6000);
    CheckEqual(Y0, Report.CurrentY, 'BeginFrame sets CurrentY');
    Report.DrawHeading(2, 'Right');
    Report.DrawParagraph('one two three four five six seven eight nine ten ' +
      'eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen');
    Report.DrawTextRight(0, Report.CurrentY, 'R');
    Report.DrawLine(0, Report.CurrentY, 6000, Report.CurrentY, 1, clBlack);
    Report.EndFrame;
    Bottom1 := Report.CurrentY;
    { a shorter frame on the left, at the same Y }
    Report.BeginFrame(0, Y0, 8000);
    Report.DrawParagraph('left');
    Bottom2 := Report.CurrentY;
    Report.EndFrame;
    Check(Bottom2 < Bottom1, 'the left frame is the shorter one');
    CheckEqual(Bottom1, Report.CurrentY, 'EndFrame keeps the bottom of the longer frame');
    Report.DrawText(0, Report.CurrentY, 'after');
    Report.EndDoc;
    Cmds := Report.Pages[0].Commands;
    CheckEqual(0, Cmds[0].X, 'text before the frame is not shifted');
    Lines := 0;
    for i := 0 to High(Cmds) do
      if Cmds[i].Kind = dckDrawText then
      begin
        if Cmds[i].Text = 'Right' then
          CheckEqual(9000, Cmds[i].X, 'the heading starts at the frame');
        if PosEx('one', Cmds[i].Text) = 1 then
          CheckEqual(9000, Cmds[i].X, 'the paragraph starts at the frame');
        if (Cmds[i].X = 9000) and (Cmds[i].Text <> 'Right') then
        begin
          inc(Lines);
          Check(Cmds[i].TextWidthMM <= 6000, 'a line stays inside the frame');
        end;
        if Cmds[i].Text = 'R' then
          CheckEqual(15000, Cmds[i].X + Cmds[i].TextWidthMM,
            'right-aligned to the frame edge');
        if Cmds[i].Text = 'left' then
          CheckEqual(0, Cmds[i].X, 'the second frame starts at its own X');
        if Cmds[i].Text = 'after' then
          CheckEqual(0, Cmds[i].X, 'EndFrame removes the offset');
      end
      else if Cmds[i].Kind = dckDrawLine then
      begin
        CheckEqual(9000, Cmds[i].X, 'line start shifted');
        CheckEqual(15000, Cmds[i].X2, 'line end shifted');
      end;
    Check(Lines > 1, 'the paragraph wraps at the frame width');
  finally
    Report.Free;
  end;
end;

procedure TReportTests.TestFrameRefusals;
var
  Report: TGDIPages;

  function Raises(Step: Integer): boolean;
  begin
    result := false;
    try
      case Step of
        0: Report.BeginFrame(0, 0, 1000);           // nested
        1: Report.NewPage;                          // page break in a frame
        2: Report.EndDoc;                           // frame still open
        3: Report.BeginFrame(Report.PageWidth, 0, 5000); // past the paper
        4: Report.EndFrame;                         // no frame
      end;
    except
      on Exception do
        result := true;
    end;
  end;

var
  i: Integer;
begin
  Report := TGDIPages.Create(nil);
  try
    Report.NewPage;
    Report.SetFont('Helvetica', 10);
    Report.BeginFrame(1000, 0, 5000);
    Check(Raises(0), 'frames do not nest');
    Check(Raises(1), 'no page break inside a frame');
    Check(Raises(2), 'EndDoc refuses an open frame');
    { content that does not fit raises instead of breaking the page }
    Report.MoveToNextLine(Report.PageHeight - 100);
    try
      for i := 1 to 3 do
        Report.DrawParagraph('overflow');
      Check(false, 'overflowing a frame raises');
    except
      on Exception do
        Check(true, 'overflowing a frame raises');
    end;
    Report.EndFrame;
    Check(Raises(3), 'a frame beyond the paper is refused');
    Check(Raises(4), 'EndFrame without BeginFrame');
    Report.EndDoc;
  finally
    Report.Free;
  end;
end;

procedure TReportTests.TestArtifact;

  function MakePdf(WithArtifact: boolean): RawUtf8;
  var
    Report: TGDIPages;
    MS: TMemoryStream;
  begin
    result := '';
    Report := TGDIPages.Create(nil);
    MS := TMemoryStream.Create;
    try
      Report.ExportPdfTagged := true;
      Report.NewPage;
      Report.DrawHeading(1, 'Invoice');
      if WithArtifact then
        Report.BeginArtifact;
      Report.DrawText(0, Report.CurrentY, 'Seller Ltd, 1 Main Street');
      Report.DrawLine(0, Report.CurrentY + 500, 8500, Report.CurrentY + 500,
        1, clBlack);
      if WithArtifact then
        Report.EndArtifact;
      Report.MoveToNextLine(1000);
      Report.DrawParagraph('Body');
      Report.EndDoc;
      Check(Report.ExportPdfStream(MS), 'tagged export');
      FastSetString(result, MS.Memory, MS.Size);
    finally
      MS.Free;
      Report.Free;
    end;
  end;

var
  Report: TGDIPages;
  Raised: boolean;
begin
  CheckEqual(PdfStructRoles(MakePdf(false)), 'Document 1'#10'H1 1'#10'P 2'#10,
    'without BeginArtifact the line is a P');
  CheckEqual(PdfStructRoles(MakePdf(true)), 'Document 1'#10'H1 1'#10'P 1'#10,
    'inside BeginArtifact..EndArtifact it is no struct element');
  Report := TGDIPages.Create(nil);
  try
    Report.NewPage;
    Report.BeginArtifact;
    Raised := false;
    try
      Report.DrawHeading(2, 'No');
    except
      on Exception do
        Raised := true;
    end;
    Check(Raised, 'no heading inside an artifact');
    Raised := false;
    try
      Report.NewPage;
    except
      on Exception do
        Raised := true;
    end;
    Check(Raised, 'no page break inside an artifact');
    Report.EndArtifact;
    Report.EndDoc;
  finally
    Report.Free;
  end;
end;

procedure TReportTests.TestPageTextColumns;
var
  Report: TGDIPages;
  MS: TMemoryStream;
  s: RawUtf8;
begin
  Report := TGDIPages.Create(nil);
  MS := TMemoryStream.Create;
  try
    { base-14 fonts, untagged: the texts stay readable in the content stream }
    Report.ExportPdfStandardFonts := true;
    Report.SetFont('Helvetica', 8);
    Report.SetHeader('OLDHEAD');
    Report.SetHeaderColumns(['NEXTHEAD {#}/{total}']);
    Report.SetHeaderColumns(['FIRSTHEAD'], true);
    Report.SetFooterColumns(['FOOTA1'#10'FOOTA2', 'FOOTB', 'PAGE {#}']);
    Report.NewPage;
    Report.DrawText(0, 0, 'one');
    Report.ForceNewPage;
    Report.DrawText(0, 0, 'two');
    Report.EndDoc;
    Check(Report.ExportPdfStream(MS), 'export');
    FastSetString(s, MS.Memory, MS.Size);
    s := InflatePdf(s);
    CheckEqual(1, CountOccurrences('(FIRSTHEAD)', s), 'page 1 has its own header');
    CheckEqual(0, CountOccurrences('(NEXTHEAD 1/2)', s), 'not the one of the other pages');
    CheckEqual(1, CountOccurrences('(NEXTHEAD 2/2)', s), 'page 2 has the common header');
    CheckEqual(0, CountOccurrences('(OLDHEAD)', s), 'the columns replace SetHeader');
    CheckEqual(2, CountOccurrences('(FOOTA1)', s), 'the footer on both pages');
    CheckEqual(2, CountOccurrences('(FOOTA2)', s), 'second line of a column');
    CheckEqual(2, CountOccurrences('(FOOTB)', s), 'second column');
    CheckEqual(1, CountOccurrences('(PAGE 2)', s), 'placeholders in a column');
  finally
    MS.Free;
    Report.Free;
  end;
  { tagged: header and footer columns add no struct element }
  Report := TGDIPages.Create(nil);
  MS := TMemoryStream.Create;
  try
    Report.ExportPdfTagged := true;
    Report.Title := 'Test';
    Report.SetHeaderColumns(['A', 'B']);
    Report.SetFooterColumns(['C'#10'D']);
    Report.NewPage;
    Report.DrawParagraph('Body');
    Report.EndDoc;
    Check(Report.ExportPdfStream(MS), 'tagged export');
    FastSetString(s, MS.Memory, MS.Size);
    CheckEqual(PdfStructRoles(s), 'Document 1'#10'P 1'#10,
      'running columns are artifacts');
  finally
    MS.Free;
    Report.Free;
  end;
end;

procedure TReportTests.TestPaperCoordinates;
var
  Report: TGDIPages;
  Cmds: TDrawCommandList;
  Raised: boolean;
begin
  Report := TGDIPages.Create(nil);
  try
    Report.MarginLeft := 2500;
    Report.MarginTop := 2000;
    Report.NewPage;
    CheckEqual(-2500, Report.PaperX(0), 'PaperX of the paper edge');
    CheckEqual(2500, Report.PaperY(4500), 'PaperY of the window address');
    { a fold mark at the paper edge, 105 mm from the top }
    Report.DrawLine(Report.PaperX(300), Report.PaperY(10500),
      Report.PaperX(800), Report.PaperY(10500), 1, clBlack);
    { a frame may start in the margin }
    Report.BeginFrame(Report.PaperX(2000), Report.PaperY(4500), 8500);
    Report.DrawText(0, Report.CurrentY, 'window');
    Report.EndFrame;
    Raised := false;
    try
      Report.BeginFrame(Report.PaperX(-100), 0, 1000);
    except
      on Exception do
        Raised := true;
    end;
    Check(Raised, 'a frame beyond the paper edge is refused');
    Report.EndDoc;
    Cmds := Report.Pages[0].Commands;
    CheckEqual(-2200, Cmds[0].X, 'line start in the margin');
    CheckEqual(-1700, Cmds[0].X2, 'line end in the margin');
    CheckEqual(8500, Cmds[0].Y, 'line Y from the paper top');
    CheckEqual(-500, Cmds[1].X, 'frame text 20 mm from the paper edge');
    CheckEqual(2500, Cmds[1].Y, 'frame text 45 mm from the paper top');
  finally
    Report.Free;
  end;
end;

procedure TReportTests.TestDrawBitmap;

  function MakePdf(Decorative: boolean): RawUtf8;
  var
    Report: TGDIPages;
    MS: TMemoryStream;
    Bmp: TBitmap;
  begin
    result := '';
    Report := TGDIPages.Create(nil);
    MS := TMemoryStream.Create;
    Bmp := TBitmap.Create;
    try
      Bmp.PixelFormat := pf24bit;
      Bmp.Width := 8;
      Bmp.Height := 8;
      Bmp.Canvas.Brush.Color := clNavy;
      Bmp.Canvas.FillRect(Rect(0, 0, 8, 8));
      Report.ExportPdfTagged := true;
      Report.Title := 'Test';
      Report.NewPage;
      if Decorative then
      begin
        Report.BeginArtifact;
        Report.DrawBitmap(0, 0, 2000, 2000, Bmp, '');
        Report.EndArtifact;
      end
      else
        Report.DrawBitmap(0, 0, 2000, 2000, Bmp, 'Company logo');
      Report.DrawParagraph('Body');
      Report.EndDoc;
      Check(Report.ExportPdfStream(MS), 'tagged export with an image');
      FastSetString(result, MS.Memory, MS.Size);
    finally
      Bmp.Free;
      MS.Free;
      Report.Free;
    end;
  end;

var
  s: RawUtf8;
  Report: TGDIPages;
  Bmp: TBitmap;
  Raised: boolean;
begin
  s := MakePdf(false);
  CheckEqual(PdfStructRoles(s), 'Document 1'#10'Figure 1'#10'P 1'#10,
    'an image is a Figure');
  s := InflatePdf(s);
  Check(PosEx('/Alt(Company logo)', s) > 0, 'with its alternate text');
  Check(PosEx('/Subtype/Image', s) > 0, 'the image reaches the PDF');
  s := MakePdf(true);
  CheckEqual(PdfStructRoles(s), 'Document 1'#10'P 1'#10,
    'inside an artifact it is no Figure');
  Check(PosEx('/Subtype/Image', InflatePdf(s)) > 0, 'but still drawn');
  { tagged output refuses an image without alternate text }
  Report := TGDIPages.Create(nil);
  Bmp := TBitmap.Create;
  try
    Bmp.Width := 4;
    Bmp.Height := 4;
    Report.ExportPdfTagged := true;
    Report.NewPage;
    Raised := false;
    try
      Report.DrawBitmap(0, 0, 1000, 1000, Bmp, '');
    except
      on Exception do
        Raised := true;
    end;
    Check(Raised, 'a Figure needs an alternate text');
    Report.EndDoc;
  finally
    Bmp.Free;
    Report.Free;
  end;
end;

procedure TReportTests.TestDrawLink;

  function MakePdf(Tagged: boolean): RawUtf8;
  var
    Report: TGDIPages;
    MS: TMemoryStream;
  begin
    result := '';
    Report := TGDIPages.Create(nil);
    MS := TMemoryStream.Create;
    try
      Report.ExportPdfTagged := Tagged;
      Report.Title := 'Test';
      Report.NewPage;
      Report.SetFont('Helvetica', 10);
      { inline: one P with a Link kid; standalone: P > Link }
      Report.DrawText('Mail: ');
      Report.DrawLink('info@example.com', 'mailto:info@example.com');
      Report.MoveToNextLine(600);
      Report.DrawLink(0, Report.CurrentY, 'example.com', 'https://example.com');
      Report.MoveToNextLine(600);
      Report.DrawLink(0, Report.CurrentY, 'no target');
      Report.EndDoc;
      Check(Report.ExportPdfStream(MS), 'export with links');
      FastSetString(result, MS.Memory, MS.Size);
    finally
      MS.Free;
      Report.Free;
    end;
  end;

var
  s: RawUtf8;
  i: PtrInt;
  p: PUtf8Char;
  x1, y1, x2, y2: double;
begin
  s := MakePdf(true);
  CheckEqual(PdfStructRoles(s), 'Document 1'#10'Link 2'#10'P 3'#10,
    'a link with a URL is a Link, inline and standalone');
  s := InflatePdf(s);
  CheckEqual(2, CountOccurrences('/Type/OBJR', s), 'each Link owns its annotation');
  Check(PosEx('/URI(mailto:info@example.com)', s) > 0, 'the mailto target');
  Check(PosEx('/URI(https://example.com)', s) > 0, 'the http target');
  CheckEqual(2, CountOccurrences('/Subtype/Link', s), 'no annotation without a target');
  i := PosEx('/Rect[', s);
  if CheckFailed(i > 0, 'the annotation has a rectangle') then
    exit;
  p := @s[i + 6];
  x1 := GetNextItemDouble(p, ' ');
  y1 := GetNextItemDouble(p, ' ');
  x2 := GetNextItemDouble(p, ' ');
  y2 := GetNextItemDouble(p, ']');
  Check((x1 > 0) and (x1 < x2), 'left before right');
  Check((y1 > 0) and (y1 < y2), 'bottom before top');
  { untagged: still clickable }
  s := InflatePdf(MakePdf(false));
  CheckEqual(2, CountOccurrences('/Subtype/Link', s), 'untagged export keeps the links');
  CheckEqual(0, CountOccurrences('/OBJR', s), 'without a structure tree');
end;

procedure TReportTests.TestExportPdfFile;
var
  fn, dir, ro: TFileName;

  function NewReport(Level: TPdfALevel): TGDIPages;
  begin
    result := TGDIPages.Create(nil);
    result.ExportPdfLevel := Level;
    result.NewPage;
    result.DrawHeading(1, 'Invoice');
    result.EndDoc;
  end;

  // a file beside Target named Target.*: ExportPDF writes no temporary one
  // - compared by name: on Windows the mask 'Target.*' matches Target itself
  function LeftOver(const Target: TFileName): boolean;
  var
    sr: TSearchRec;
    prefix: TFileName;
  begin
    result := false;
    prefix := ExtractFileName(Target) + '.';
    if FindFirst(ExtractFilePath(Target) + '*', faAnyFile, sr) = 0 then
    try
      repeat
        if Copy(sr.Name, 1, Length(prefix)) = prefix then
          result := true;
      until result or (FindNext(sr) <> 0);
    finally
      FindClose(sr);
    end;
  end;

  function Raised(Report: TGDIPages; const Target: TFileName;
    Protect, Encrypt: boolean): boolean;
  begin
    result := false;
    try
      Report.ExportPDF(Target, Protect, Encrypt, 'Title', 'Company');
    except
      result := true;
    end;
  end;

  // ExportPDF raised, and fn holds what it held before
  procedure CheckRefused(Report: TGDIPages; Protect, Encrypt: boolean;
    const Msg: string);
  begin
    Check(Raised(Report, fn, Protect, Encrypt), Msg);
    CheckEqual(StringFromFile(fn), 'old', 'the old file is kept');
    Check(not LeftOver(fn), 'no temporary file is left');
  end;

var
  Report: TGDIPages;
  MS: TMemoryStream;
  thrown: boolean;
begin
  fn := WorkDir + 'report_exportpdf.pdf';
  dir := WorkDir + 'report_exportpdf_dir.pdf';
  ro := WorkDir + 'report_exportpdf_ro.pdf';
  try
    FileFromString('old', fn);
    Report := NewReport(pdfaNone);
    try
      // a protection that would not be applied is refused, not ignored
      CheckRefused(Report, true, false, 'Protect refused');
      CheckRefused(Report, false, true, 'Encrypt refused');
      CheckRefused(Report, true, true, 'both refused');
      Report.ExportPDF(fn, false, false, 'Title', 'Company');
      Check(PosEx('%PDF-', StringFromFile(fn)) = 1, 'the old file is replaced');
      Check(not LeftOver(fn), 'nothing left beside it after success');
      // a target the PDF cannot take the place of
      ForceDirectories(dir);
      Check(Raised(Report, dir, false, false), 'a folder as target raises');
      Check(DirectoryExists(dir), 'the folder is kept');
      Check(not LeftOver(dir), 'no temporary file beside the folder');
    finally
      Report.Free;
    end;
    // an export the engine refuses: PDF/A-1 cannot hold /PageMode /UseAttachments
    FileFromString('old', fn);
    Report := NewReport(pdfa1B);
    MS := TMemoryStream.Create;
    try
      Report.ExportPdfPageMode := pmUseAttachments;
      CheckRefused(Report, false, false, 'a failed export raises');
      Check(not Report.ExportPdfStream(MS), 'the stream export still returns false');
      thrown := false;
      try
        Report.ExportPdfStream(MS, {aRaiseException=}true);
      except
        thrown := true;
      end;
      Check(thrown, 'or raises when asked to');
    finally
      MS.Free;
      Report.Free;
    end;
    // no page: nothing to write
    Report := TGDIPages.Create(nil);
    try
      CheckRefused(Report, false, false, 'no page raises');
    finally
      Report.Free;
    end;
    // a read-only file is refused, as fmCreate refused it - last, since on
    // Windows FileSetHidden leaves the file hidden, which fmCreate refuses too
    FileFromString('old', ro);
    FileSetHidden(ro, {ReadOnly=}true);
    if FileIsWritable(ro) then
      Check(true, 'SKIP: read-only file still writable (root on POSIX)')
    else
    begin
      Report := NewReport(pdfaNone);
      try
        Check(Raised(Report, ro, false, false), 'a read-only file raises');
        CheckEqual(StringFromFile(ro), 'old', 'the read-only file is kept');
      finally
        Report.Free;
      end;
    end;
  finally
    DeleteFile(fn);
    RemoveDir(dir);
    FileSetHidden(ro, false); // writable again, so that it can be deleted
    DeleteFile(ro);
  end;
end;

// Params[0]: the case - one misuse each, on a report of its own
procedure TReportTests.RunMisuse(const Params: array of const);
var
  Report: TGDIPages;
  Layout: TTableLayout;
  MS: TMemoryStream;
begin
  SetLength(Layout.ColumnWidths, 1);
  SetLength(Layout.ColumnAligns, 1);
  Layout.ColumnWidths[0] := 17000;
  Layout.ColumnAligns[0] := tcaLeft;
  Layout.HeaderFontName := 'Arial';
  Layout.HeaderFontSize := 12;
  Layout.BodyFontName := 'Arial';
  Layout.BodyFontSize := 10;
  MS := nil;
  Report := TGDIPages.Create(nil);
  try
    if not (Params[0].VInteger in [0, 13, 15, 19, 22, 23]) then
      Report.NewPage;
    case Params[0].VInteger of
      0:
        Report.DrawText('before NewPage');
      1:
        begin
          Report.EndDoc;
          Report.DrawText('after EndDoc');
        end;
      2:
        Report.DrawHeading(0, 'Title');
      3:
        Report.DrawHeading(7, 'Title');
      4:
        Report.DrawHeading(1, '');
      5:
        Report.EndTable;
      6:
        Report.DrawTableHeader(['Head']);
      7:
        Report.DrawTableRow(['Cell']);
      8:
        Report.DrawTableFooter(['Total']);
      9:
        Report.AddTableRow(['Cell']);
      10:
        begin
          Report.BeginTable(Layout);
          Report.BeginTable(Layout);
        end;
      11:
        begin
          Report.BeginTable([17000], [tcaLeft]);
          Report.BeginTable([17000], [tcaLeft]);
        end;
      12:
        Report.ExportPdfTagged := true;
      13:
        begin
          MS := TMemoryStream.Create;
          Report.ExportPdfStream(MS, {aRaiseException=}true);
        end;
      14:
        begin
          Report.EndDoc;
          Report.ExportPDF(WorkDir + 'report_misuse.pdf', {Protect=}true,
            {Encrypt=}false, 'Title', 'Company');
        end;
      15:
        Report.ExportPDF(WorkDir + 'report_misuse.pdf', false, false,
          'Title', 'Company');
      16:
        Report.ExportPdfLevel := pdfa3B; // the page was measured with base-14
      17:
        Report.ExportPdfStandardFonts := false; // the same
      18, 19: // a title of spaces only: no bookmark text, no H element
        Report.DrawHeading(1, '  ');
      20: // at the page bottom: the automatic page break must not reopen it
        begin
          Report.AddVerticalSpace(Report.PageHeight);
          Report.EndDoc;
          Report.DrawText('x');
        end;
      21:
        begin
          Report.EndDoc;
          Report.NewPage;
        end;
      22: // the engine raised its own error about an open struct element
        begin
          Report.ExportPdfTagged := true;
          Report.Title := 'Open table'; // only the table is missing
          Report.NewPage;
          Report.BeginTable(Layout);
          Report.DrawTableRow(['cell']);
          MS := TMemoryStream.Create;
          Report.ExportPdfStream(MS, {aRaiseException=}true);
        end;
      23: // PDF/UA 7.1: no Title and no H1 would leave dc:title empty
        begin
          Report.ExportPdfTagged := true;
          Report.NewPage;
          Report.DrawText('no title');
          MS := TMemoryStream.Create;
          Report.ExportPdfStream(MS, {aRaiseException=}true);
        end;
    end;
  finally
    MS.Free;
    Report.Free;
  end;
end;

procedure TReportTests.TestPdfAEmbedsStandardFonts;
var
  Report: TGDIPages;
begin
  // PDF/A forbids the unembedded base-14 faces (ISO 19005-3 6.2.11.4.1), as
  // PDF/UA does: the level sets the TrueType mode, as ExportPdfTagged does
  Report := TGDIPages.Create(nil);
  try
    Check(Report.ExportPdfStandardFonts, 'the default replaces the fonts');
    Report.ExportPdfLevel := pdfa3B;
    Check(not Report.ExportPdfStandardFonts, 'PDF/A drops the replacement');
    Check(Report.ExportPdfEmbeddedTTF, 'PDF/A embeds');
    Report.ExportPdfStandardFonts := true;
    Check(not Report.ExportPdfStandardFonts, 'and keeps it off when set later');
  finally
    Report.Free;
  end;
  Report := TGDIPages.Create(nil);
  try
    Report.ExportPdfTagged := true;
    Report.ExportPdfStandardFonts := true;
    Check(not Report.ExportPdfStandardFonts, 'Tagged keeps it off when set later');
  finally
    Report.Free;
  end;
end;

// the height of the background of a body row whose layout sets BodySize,
// under an 11 pt page font
function BodyRowHeight(BodySize: integer): integer;
var
  Report: TGDIPages;
  Layout: TTableLayout;
  i: Integer;
begin
  result := 0;
  Report := TGDIPages.Create(nil);
  try
    Report.NewPage;
    Report.SetFont('Arial', 11);
    FillChar(Layout, SizeOf(Layout), 0);
    SetLength(Layout.ColumnWidths, 1);
    SetLength(Layout.ColumnAligns, 1);
    Layout.ColumnWidths[0] := 10000;
    Layout.BodyFontSize := BodySize;
    Layout.BodyBkColor := clWhite;
    Report.BeginTable(Layout);
    Report.DrawTableRow(['Body']);
    Report.EndTable;
    Report.EndDoc;
    for i := 0 to High(Report.Pages[0].Commands) do
      if Report.Pages[0].Commands[i].Kind = dckFillRect then
      begin
        result := Report.Pages[0].Commands[i].Y2 - Report.Pages[0].Commands[i].Y;
        exit;
      end;
  finally
    Report.Free;
  end;
end;

procedure TReportTests.TestTableRowFonts;
var
  Report: TGDIPages;
  Layout: TTableLayout;
  i: Integer;
  head, body: TDrawCommand;
  found: Integer;
begin
  Report := TGDIPages.Create(nil);
  try
    Report.NewPage;
    Report.SetFont('Arial', 11);
    FillChar(Layout, SizeOf(Layout), 0);
    SetLength(Layout.ColumnWidths, 1);
    SetLength(Layout.ColumnAligns, 1);
    Layout.ColumnWidths[0] := 10000;
    Layout.HeaderFontName := 'Courier New';
    Layout.HeaderFontSize := 0;          // a name alone: the size of the page
    Layout.HeaderFontStyle := [fsBold];
    Layout.BodyFontName := '';
    Layout.BodyFontSize := 8;            // a size alone: the font of the page
    Layout.BodyFontStyle := [fsItalic];
    Report.BeginTable(Layout);
    Report.DrawTableHeader(['Head']);
    Report.DrawTableRow(['Body']);
    Report.EndTable;
    Report.EndDoc;
    found := 0;
    for i := 0 to High(Report.Pages[0].Commands) do
      if Report.Pages[0].Commands[i].Kind = dckDrawText then
        if Report.Pages[0].Commands[i].Text = 'Head' then
        begin
          head := Report.Pages[0].Commands[i];
          inc(found);
        end
        else if Report.Pages[0].Commands[i].Text = 'Body' then
        begin
          body := Report.Pages[0].Commands[i];
          inc(found, 2);
        end;
    CheckEqual(found, 3, 'both cells recorded');
    CheckEqual(head.FontName, 'Courier New', 'header: its name');
    CheckEqual(head.FontSize, 11, 'header: size 0 inherits the page font size');
    Check(head.FontStyle = [fsBold], 'header: its style beside a name');
    CheckEqual(body.FontName, 'Arial', 'body: an empty name inherits');
    CheckEqual(body.FontSize, 8, 'body: its size beside an empty name');
    Check(body.FontStyle = [fsItalic], 'body: its style');
  finally
    Report.Free;
  end;
  // the row is as high as its own font, not the page's
  Check(BodyRowHeight(20) * 2 > BodyRowHeight(0) * 3,
    'a 20 pt body row is higher than an 11 pt one');
end;

{$ifdef FPC}
procedure TReportTests.TestPrintWithoutPrinter;
var
  Report: TGDIPages;
  raised: boolean;
begin
  // the test runner links no osprinters: the LCL's Printer stays nil
  if Printer <> nil then
  begin
    Check(true, 'SKIP: a printer backend is linked');
    exit;
  end;
  Report := TGDIPages.Create(nil);
  try
    Report.NewPage;
    Report.DrawText(0, Report.CurrentY, 'Page');
    Report.EndDoc;
    raised := false;
    try
      PrintReport(Report);
    except
      on EPdfReport do
        raised := true;
    end;
    Check(raised, 'EPdfReport, no access violation');
    raised := false;
    try
      PrintReport(Report, 5, 6); // no page to print: raises all the same
    except
      on EPdfReport do
        raised := true;
    end;
    Check(raised, 'EPdfReport for a range beyond the last page');
  finally
    Report.Free;
  end;
end;

type
  // counts how the jobs end
  TEndDocPrinter = class(TPrinter)
  protected
    procedure DoEndDoc(aAborted: boolean); override;
  public
    EndDocs, Aborted: integer;
  end;

procedure TEndDocPrinter.DoEndDoc(aAborted: boolean);
begin
  inc(EndDocs);
  if aAborted then
    inc(Aborted);
end;

procedure TReportTests.TestPrintAbortsOnError;
var
  Report: TGDIPages;
  fake: TEndDocPrinter;
  raised: boolean;
begin
  if Printer <> nil then
  begin
    Check(true, 'SKIP: a printer backend is linked');
    exit;
  end;
  Report := TGDIPages.Create(nil);
  fake := TEndDocPrinter.Create;
  try
    Report.NewPage;
    Report.DrawText(0, Report.CurrentY, 'Page');
    Report.EndDoc;
    fake.RawMode := true; // its Canvas raises EPrinter: a page that fails
    Printer := fake;
    raised := false;
    try
      PrintReport(Report);
    except
      on EPrinter do
        raised := true;
    end;
    Check(raised, 'the error of the page reaches the caller');
    CheckEqual(fake.EndDocs, 1, 'the job ended once');
    CheckEqual(fake.Aborted, 1, 'ended as aborted');
  finally
    Printer := nil;
    fake.Free;
    Report.Free;
  end;
end;

var
  // what TBitmapPrinterCanvas draws on
  PrintBitmap: TBitmap;

type
  // a printer canvas on the handle of PrintBitmap
  TBitmapPrinterCanvas = class(TPrinterCanvas)
  protected
    procedure CreateHandle; override;
  end;

  // one printer, the size of PrintBitmap, at XDpi x YDpi
  TSquarePrinter = class(TPrinter)
  protected
    procedure DoEnumPrinters(Lst: TStrings); override;
    function DoSetPrinter(aName: string): integer; override;
    function GetXDPI: integer; override;
    function GetYDPI: integer; override;
  public
    XDpi, YDpi: integer;
  end;

procedure TBitmapPrinterCanvas.CreateHandle;
begin
  Handle := PrintBitmap.Canvas.Handle;
end;

procedure TSquarePrinter.DoEnumPrinters(Lst: TStrings);
begin
  Lst.Add('Square');
end;

function TSquarePrinter.DoSetPrinter(aName: string): integer;
begin
  result := Printers.IndexOf(aName);
end;

function TSquarePrinter.GetXDPI: integer;
begin
  result := XDpi;
end;

function TSquarePrinter.GetYDPI: integer;
begin
  result := YDpi;
end;

// a 20 mm square at 10,10 mm of an A4 page, printed on W x H pixels at
// XDpi x YDpi: the box of the dark pixels, and the page
function PrintedSquare(XDpi, YDpi, W, H: integer; out Page: TPageData): TRect;
var
  Report: TGDIPages;
  fake: TSquarePrinter;
  paper: TPaperRect;
  img: TLazIntfImage;
  x, y: integer;
  c: TFPColor;
begin
  result.Left := MaxInt;
  result.Top := MaxInt;
  result.Right := -1;
  result.Bottom := -1;
  Report := nil;
  fake := nil;
  PrintBitmap := nil;
  try
    Report := TGDIPages.Create(nil);
    PrintBitmap := TBitmap.Create;
    fake := TSquarePrinter.Create;
    PrintBitmap.SetSize(W, H);
    PrintBitmap.Canvas.Brush.Color := clWhite;
    PrintBitmap.Canvas.FillRect(0, 0, W, H);
    fake.XDpi := XDpi;
    fake.YDpi := YDpi;
    fake.CanvasClass := TBitmapPrinterCanvas;
    FillChar(paper, SizeOf(paper), 0);
    paper.PhysicalRect.Right := W;
    paper.PhysicalRect.Bottom := H;
    paper.WorkRect := paper.PhysicalRect;
    fake.PaperSize.PaperRect := paper;
    Printer := fake;
    Report.NewPage;
    Report.DrawFilledRect(1000, 1000, 3000, 3000, clBlack);
    Report.EndDoc;
    PrintReport(Report);
    Page := Report.Pages[0];
    img := TLazIntfImage.Create(PrintBitmap.RawImage, {DataOwner=}false);
    try
      for y := 0 to H - 1 do
        for x := 0 to W - 1 do
        begin
          // dark only: an antialiased edge is no part of the square
          c := img.Colors[x, y];
          if (c.red shr 8) + (c.green shr 8) + (c.blue shr 8) < 3 * $80 then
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
        end;
    finally
      img.Free;
    end;
  finally
    Printer := nil;
    fake.Free;
    PrintBitmap.Free;
    PrintBitmap := nil;
    Report.Free;
  end;
end;

procedure TReportTests.TestPrintKeepsAspect;
var
  box: TRect;
  page: TPageData;
  mm: double;
begin
  if Printer <> nil then
  begin
    Check(true, 'SKIP: a printer backend is linked');
    exit;
  end;
  // A4 in 400 pixels of height: the 297 mm of the page give the scale
  box := PrintedSquare(96, 96, 400, 400, page);
  mm := 400 / ((page.PageHeight + page.MarginTop + page.MarginBottom) / 100);
  Check(Abs(box.Right - box.Left + 1 - 20 * mm) <= 1.5, 'its width');
  Check(Abs(box.Bottom - box.Top + 1 - 20 * mm) <= 1.5, 'its height');
  // from the top left: the margins and 10 mm
  Check((Abs(box.Left - (10 + page.MarginLeft / 100) * mm) <= 1.5) and
        (Abs(box.Top - (10 + page.MarginTop / 100) * mm) <= 1.5), 'its position');
  // twice the pixels per inch across: twice as wide in pixels, square on paper
  box := PrintedSquare(192, 96, 800, 400, page);
  Check(Abs(box.Right - box.Left + 1 - 40 * mm) <= 2, 'its width at 192 x 96 dpi');
  Check(Abs(box.Bottom - box.Top + 1 - 20 * mm) <= 1.5, 'its height at 192 x 96 dpi');
end;
{$endif FPC}

// the text command of a table cell, for its alignment and position
function FindCell(Report: TGDIPages; const Text: RawUtf8;
  out Cmd: TDrawCommand): boolean;
var
  i: PtrInt;
begin
  result := true;
  for i := 0 to high(Report.Pages[0].Commands) do
  begin
    Cmd := Report.Pages[0].Commands[i];
    if (Cmd.Kind = dckDrawText) and
       (Cmd.Text = Text) then
      exit;
  end;
  result := false;
end;

procedure TReportTests.TestTableFewerAligns;
var
  Report: TGDIPages;
  Layout: TTableLayout;
  ref, refa, cmd: TDrawCommand;
  n: integer;
begin
  // the reference: both columns given as left-aligned
  Report := TGDIPages.Create(nil);
  try
    Report.NewPage;
    Report.BeginTable([5000, 5000], [tcaLeft, tcaLeft]);
    Report.AddTableRow(['a', 'b']);
    Report.EndTable;
    Report.EndDoc;
    if CheckFailed(FindCell(Report, 'b', ref), 'the reference cell') or
       CheckFailed(FindCell(Report, 'a', refa), 'the first reference cell') then
      exit;
  finally
    Report.Free;
  end;
  // no alignment, one of two, and a TTableLayout without ColumnAligns
  for n := 0 to 2 do
  begin
    Report := TGDIPages.Create(nil);
    try
      Report.NewPage;
      case n of
        0:
          Report.BeginTable([5000, 5000], []);
        1:
          Report.BeginTable([5000, 5000], [tcaRight]);
      else
        begin
          FillChar(Layout, SizeOf(Layout), 0); // no managed field set yet
          SetLength(Layout.ColumnWidths, 2);
          Layout.ColumnWidths[0] := 5000;
          Layout.ColumnWidths[1] := 5000;
          Report.BeginTable(Layout);
        end;
      end;
      if n < 2 then
        Report.AddTableRow(['a', 'b'])
      else
        Report.DrawTableRow(['a', 'b']);
      Report.EndTable;
      Report.EndDoc;
      if not CheckFailed(FindCell(Report, 'b', cmd), 'the second cell') then
        CheckEqual(cmd.X, ref.X, 'where a left-aligned cell starts');
      if (n = 1) and
         not CheckFailed(FindCell(Report, 'a', cmd), 'the first cell') then
        // a right cell is placed by its X and recorded left-aligned; a
        // centred one would keep Align 2
        Check((cmd.X > refa.X) and
              (cmd.Align = 0), 'the alignment given: right');
    finally
      Report.Free;
    end;
  end;
end;

procedure TReportTests.TestLegacyTableTagged;
var
  Report: TGDIPages;
  MS: TMemoryStream;
  pdf: RawByteString;
  roles: RawUtf8;
begin
  Report := TGDIPages.Create(nil);
  MS := TMemoryStream.Create;
  try
    Report.ExportPdfTagged := true;
    Report.Title := 'Legacy table';
    Report.NewPage;
    Report.BeginTable([5000, 5000], [tcaLeft, tcaRight]);
    Report.AddTableRow(['Item', 'Value'], true);
    Report.AddTableRow(['One', '1']);
    Report.AddTableRow(['Two', '2']);
    Report.EndTable;
    Report.EndDoc;
    Check(Report.ExportPdfStream(MS, true), 'the export');
    FastSetRawByteString(pdf, MS.Memory, MS.Size);
    roles := PdfStructRoles(pdf);
    Check(PosEx('TR 3', roles) > 0, 'a TR per row: ' + Utf8ToString(roles));
    Check(PosEx('TH 2', roles) > 0, 'the header cells are TH');
    Check(PosEx('TD 4', roles) > 0, 'the data cells are TD');
    Check(PosEx('THead 1', roles) > 0, 'the header row in THead');
    Check(PosEx('TBody 1', roles) > 0, 'the data rows in TBody');
  finally
    MS.Free;
    Report.Free;
  end;
end;

procedure TReportTests.TestLegacyTableLayoutStack;
var
  Report: TGDIPages;
  Cmd: TDrawCommand;
begin
  Report := TGDIPages.Create(nil);
  try
    Report.NewPage;
    Report.SetFont('Arial', 14);
    Report.SaveLayout;                   // the caller's own level
    Report.SetFont('Arial', 9);
    Report.BeginTable([10000], [tcaLeft]);
    Report.SetFont('Courier New', 7);
    Report.AddTableRow(['Cell']);
    Report.EndTable;                     // back to Arial 9, the caller's level kept
    Report.DrawText(0, Report.CurrentY, 'After');
    Report.RestoreLayout;                // the caller's Arial 14
    Report.DrawText(0, Report.CurrentY, 'Restored');
    Report.EndDoc;
    Cmd := Report.Pages[0].Commands[High(Report.Pages[0].Commands) - 1];
    CheckEqual(Cmd.Text, 'After', 'the text after the table');
    CheckEqual(Cmd.FontSize, 9, 'EndTable restores what BeginTable saved');
    Cmd := Report.Pages[0].Commands[High(Report.Pages[0].Commands)];
    CheckEqual(Cmd.FontSize, 14, 'the caller''s saved layout is still there');
  finally
    Report.Free;
  end;
end;

procedure TReportTests.TestExportClosesOpenList;
var
  Report: TGDIPages;
  MS: TMemoryStream;
begin
  Report := TGDIPages.Create(nil);
  MS := TMemoryStream.Create;
  try
    Report.ExportPdfTagged := true;
    Report.Title := 'Open list';
    Report.NewPage;
    Report.DrawListItem(800, Report.CurrentY, 'Item');
    // no EndDoc: the list is still open
    Check(Report.ExportPdfStream(MS), 'the export closes the list');
    Check(MS.Size > 0, 'a PDF written');
  finally
    MS.Free;
    Report.Free;
  end;
end;

procedure TReportTests.TestMisuseRaises;
const
  MISUSE: array[0..23] of RawUtf8 = (
    'drawing before NewPage', 'drawing after EndDoc', 'heading level 0',
    'heading level 7', 'empty heading', 'EndTable without BeginTable',
    'DrawTableHeader without BeginTable', 'DrawTableRow without BeginTable',
    'DrawTableFooter without BeginTable', 'AddTableRow without BeginTable',
    'BeginTable(Layout) twice', 'BeginTable(widths) twice',
    'ExportPdfTagged after the first page', 'ExportPdfStream without a page',
    'ExportPDF with Protect', 'ExportPDF without a page',
    'ExportPdfLevel after the first page',
    'ExportPdfStandardFonts changed after the first page',
    'blank heading', 'blank heading before NewPage',
    'drawing after EndDoc at the page bottom', 'NewPage after EndDoc',
    'tagged export with a table left open',
    'tagged export without a title');
var
  i: integer;
begin
  for i := 0 to high(MISUSE) do
    CheckRaised(RunMisuse, [i], EPdfReport, MISUSE[i]);
end;

{ the index of the first page holding a text command of AText, -1 if none }
function PageOfText(Report: TGDIPages; const AText: RawUtf8): integer;
var
  p, i: integer;
begin
  for p := 0 to Report.PageCount - 1 do
    for i := 0 to high(Report.Pages[p].Commands) do
      if (Report.Pages[p].Commands[i].Kind = dckDrawText) and
         (Report.Pages[p].Commands[i].Text = AText) then
      begin
        result := p;
        exit;
      end;
  result := -1;
end;

procedure TReportTests.TestTableHeaderPageBreak;
var
  Report: TGDIPages;
  Layout: TTableLayout;
begin
  { DrawTableRow and DrawTableFooter break before a row that does not fit;
    the header row was drawn past the bottom margin }
  Report := TGDIPages.Create(nil);
  try
    Report.NewPage;
    Report.AddVerticalSpace((Report.PageHeight - 100) div 100);
    FillChar(Layout, SizeOf(Layout), 0);
    SetLength(Layout.ColumnWidths, 1);
    SetLength(Layout.ColumnAligns, 1);
    Layout.ColumnWidths[0] := 17000;
    Layout.ColumnAligns[0] := tcaLeft;
    Layout.HeaderFontSize := 12;
    Report.BeginTable(Layout);
    Report.DrawTableHeader(['HEAD']);
    Report.DrawTableRow(['ROW']);
    Report.EndTable;
    Report.EndDoc;
    CheckEqual(PageOfText(Report, 'HEAD'), 1, 'the header on the next page');
    CheckEqual(PageOfText(Report, 'ROW'), 1, 'its row below it');
  finally
    Report.Free;
  end;
end;

procedure TReportTests.TestTableBandingAcrossPageBreak;
var
  Report: TGDIPages;
  Layout: TTableLayout;
  p, i, LastTR: integer;
  Fills: array[0..1] of TIntegerDynArray;
  Cmd: TDrawCommand;
begin
  { the header repeated on a continuation page is no body row: the stripes
    go on alternating across the break }
  Report := TGDIPages.Create(nil);
  try
    Report.NewPage;
    FillChar(Layout, SizeOf(Layout), 0);
    SetLength(Layout.ColumnWidths, 1);
    SetLength(Layout.ColumnAligns, 1);
    Layout.ColumnWidths[0] := 17000;
    Layout.AlternateRowColor := $F5F5F5;
    Layout.BodyBkColor := clWhite;
    Report.BeginTable(Layout);
    Report.DrawTableHeader(['HEAD']);
    while Report.PageCount < 2 do
      Report.DrawTableRow(['ROW']);
    Report.EndTable;
    Report.EndDoc;
    CheckEqual(Report.PageCount, 2, 'the table crosses one page break');
    for p := 0 to 1 do
    begin
      Fills[p] := nil;
      LastTR := -1;
      for i := 0 to high(Report.Pages[p].Commands) do
      begin
        Cmd := Report.Pages[p].Commands[i];
        if Cmd.Kind = dckBeginTR then
          LastTR := Cmd.Color
        else if (Cmd.Kind = dckFillRect) and (LastTR = 0) then
        begin
          SetLength(Fills[p], length(Fills[p]) + 1);
          Fills[p][high(Fills[p])] := Cmd.Color;
          LastTR := -1; // one fill per row
        end;
      end;
    end;
    Check((Fills[0] <> nil) and (Fills[1] <> nil), 'body rows on both pages');
    if (Fills[0] <> nil) and (Fills[1] <> nil) then
      Check(Fills[0][high(Fills[0])] <> Fills[1][0],
        'the first row of page 2 differs from the last of page 1');
  finally
    Report.Free;
  end;
end;

{ the Y values of the /XYZ destinations of an outlined two-heading report }
function OutlineYs(ChangeMargin: boolean): RawUtf8;
var
  Report: TGDIPages;
  MS: TMemoryStream;
  s: RawUtf8;
  p, q: integer;
begin
  result := '';
  Report := TGDIPages.Create(nil);
  MS := TMemoryStream.Create;
  try
    Report.UseOutlines := true;
    Report.NewPage;
    Report.DrawHeading(1, 'First');
    if ChangeMargin then
      Report.MarginBottom := 4000;
    Report.NewPage;
    Report.DrawHeading(1, 'Second');
    Report.EndDoc;
    Report.ExportPdfStream(MS);
    SetString(s, PAnsiChar(MS.Memory), MS.Size);
    s := InflatePdf(s);
    p := PosEx('/XYZ 0 ', s);
    while p > 0 do
    begin
      inc(p, 7);
      q := p;
      while (q <= length(s)) and
            (s[q] in ['0'..'9', '.', '-']) do
        inc(q);
      result := result + copy(s, p, q - p) + ' ';
      p := PosEx('/XYZ 0 ', s, q);
    end;
  finally
    MS.Free;
    Report.Free;
  end;
end;

procedure TReportTests.TestOutlinePerPageMargin;
var
  same, changed: RawUtf8;
  sp, cp: integer;
begin
  { a heading's destination used the bottom margin current at export, not
    the one of its page: a margin changed later moved the earlier ones }
  same := OutlineYs(false);
  changed := OutlineYs(true);
  sp := PosEx(' ', same);
  cp := PosEx(' ', changed);
  Check((sp > 1) and
        (PosEx(' ', same, sp + 1) > sp + 1), 'two destinations written');
  CheckEqual(copy(changed, 1, cp - 1), copy(same, 1, sp - 1),
    'the first heading keeps its destination');
end;

{ a heading, text and a rule, exported: normalized, and the DPI the screen had
  while it was laid out and exported - in a thread of DPI awareness Context
  (-1 unaware: 96, -2 system aware: the real one) }
function DpiReportPdf(Context: PtrInt; out Dpi: integer): RawUtf8;
{$ifdef OSWINDOWS}
type
  TSetThreadDpiAwarenessContext = function(Context: PtrInt): PtrInt; stdcall;
var
  setctx: TSetThreadDpiAwarenessContext;
  dc: HDC;
{$endif OSWINDOWS}
var
  old: PtrInt;
  Report: TGDIPages;
  MS: TMemoryStream;
  s: RawByteString;
  err: RawUtf8;
begin
  old := 0;
  {$ifdef OSWINDOWS}
  @setctx := nil;
  @setctx := GetProcAddress(GetModuleHandle('user32.dll'),
    'SetThreadDpiAwarenessContext');
  if Assigned(setctx) then
    old := setctx(Context);
  {$endif OSWINDOWS}
  try
    {$ifdef OSWINDOWS}
    dc := CreateCompatibleDC(0);
    Dpi := GetDeviceCaps(dc, LOGPIXELSY);
    DeleteDC(dc);
    {$else}
    Dpi := 96;
    {$endif OSWINDOWS}
    Report := TGDIPages.Create(nil);
    MS := TMemoryStream.Create;
    try
      Report.NewPage;
      Report.DrawHeading(1, 'Heading');
      Report.DrawText('Some text under it');
      Report.DrawLine(2000, 6000, 12000, 6000, 1, clBlack);
      Report.EndDoc;
      Report.ExportPdfStream(MS);
      SetString(s, PAnsiChar(MS.Memory), MS.Size);
    finally
      MS.Free;
      Report.Free;
    end;
  finally
    {$ifdef OSWINDOWS}
    if old <> 0 then
      setctx(old);
    {$endif OSWINDOWS}
  end;
  result := NormalizePdf(s, err);
end;

procedure TReportTests.TestExportIndependentOfScreenDpi;
var
  ref, aware: RawUtf8;
  refdpi, dpi: integer;
begin
  { the export took the screen DPI for its canvas: the text baseline (the
    font size added in pixels) and the pen widths moved with it }
  ref := DpiReportPdf(-1, refdpi);
  aware := DpiReportPdf(-2, dpi);
  if (refdpi <> 96) or
     (dpi = 96) then
    Check(true, 'SKIP: the screen has 96 dpi, or no DPI-aware thread')
  else
    Check(aware = ref, 'the same PDF at the screen DPI as at 96');
end;

end.
