/// TGDIPages cross-platform report engine unit tests
// - tests command recording, page management, text measurement helpers
// - no GUI required: TGDIPages.Create(nil) works headless (no HWND created)
// - migrated to TSynTestCase framework for mORMot2 compatibility
unit test_report_crossplatform;

interface

{$I mormot.defines.inc}

uses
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
    procedure TestTableGroupsAcrossPages;
    procedure TestListItemBullet;
    procedure TestParagraphKeepsQuotes;
    procedure TestExportPdfAttachment;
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
    /// the legacy table API tags its rows: Table > THead/TBody > TR > TH/TD
    procedure TestLegacyTableTagged;
    /// the legacy BeginTable saves the layout its EndTable restores
    procedure TestLegacyTableLayoutStack;
    /// an export closes a list left open, as EndDoc does
    procedure TestExportClosesOpenList;
    /// a table header row that does not fit moves to the next page
    procedure TestTableHeaderPageBreak;
    /// an outline destination uses the bottom margin of its own page
    procedure TestOutlinePerPageMargin;
    /// a call out of order or with a wrong argument raises EPdfReport
    procedure TestMisuseRaises;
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
    CheckEqual('Hello', Report.Pages[2].Commands[0].Text, 'first wrapped line');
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
        if t <> '' then
          t := t + ' ';
        t := t + Report.Pages[0].Commands[i].Text;
        inc(lines);
      end;
    Check(lines > 1, 'the quoted part wraps like any text');
    CheckEqual(t, QUOTED, 'quotes kept');
  finally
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
begin
  s := MakePdf(true);
  CheckEqual(PdfStructRoles(s), 'Document 1'#10'Link 2'#10'P 3'#10,
    'a link with a URL is a Link, inline and standalone');
  s := InflatePdf(s);
  CheckEqual(2, CountOccurrences('/Type/OBJR', s), 'each Link owns its annotation');
  Check(PosEx('/URI(mailto:info@example.com)', s) > 0, 'the mailto target');
  Check(PosEx('/URI(https://example.com)', s) > 0, 'the http target');
  CheckEqual(2, CountOccurrences('/Subtype/Link', s), 'no annotation without a target');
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
    if not (Params[0].VInteger in [0, 13, 15]) then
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
    end;
  finally
    MS.Free;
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
  MISUSE: array[0..15] of RawUtf8 = (
    'drawing before NewPage', 'drawing after EndDoc', 'heading level 0',
    'heading level 7', 'empty heading', 'EndTable without BeginTable',
    'DrawTableHeader without BeginTable', 'DrawTableRow without BeginTable',
    'DrawTableFooter without BeginTable', 'AddTableRow without BeginTable',
    'BeginTable(Layout) twice', 'BeginTable(widths) twice',
    'ExportPdfTagged after the first page', 'ExportPdfStream without a page',
    'ExportPDF with Protect', 'ExportPDF without a page');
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

end.
