/// Page coordinate system, margins, and rendering tests
unit test_coordinates;

interface

{$I mormot.defines.inc}

uses
  {$ifdef FPC}
  Interfaces,
  {$endif}
  SysUtils,
  Classes,
  Graphics,
  mormot.core.base,
  mormot.core.test,
  mormot.pdf.report;

type
  /// Page coordinate system and rendering test cases
  TPageCoordinateTests = class(TSynTestCase)
  published
    procedure TestPageCoordinates;
    procedure TestPrintableArea;
    procedure TestRenderingDPI;
  end;

implementation

procedure TPageCoordinateTests.TestPageCoordinates;
var
  Report: TGDIPages;
  PageW, PageH, Y0: Integer;
begin
  Report := TGDIPages.Create(nil);
  try
    { Setup: A4 portrait with 15mm margins }
    Report.PaperSize := psA4;
    Report.Orientation := poPortrait;
    Report.MarginLeft := 1500;    { 15mm }
    Report.MarginRight := 1500;   { 15mm }
    Report.MarginTop := 1500;     { 15mm }
    Report.MarginBottom := 1500;  { 15mm }
    Report.NewPage;

    PageW := Report.PageWidth;
    PageH := Report.PageHeight;

    { A4 = 210x297 mm = 21000 x 29700 in 1/100mm }
    { With 15mm margins on all sides: 180x267 mm = 18000 x 26700 }
    CheckEqual(18000, PageW, 'A4 PageWidth with 15mm margins');
    CheckEqual(26700, PageH, 'A4 PageHeight with 15mm margins');

    { Test font setup }
    Report.SetFont('Arial', 11);
    Y0 := Report.CurrentY;
    Report.DrawParagraph('Left-aligned text at X=0');
    Check(Report.CurrentY > Y0, 'DrawParagraph moves CurrentY down');
    CheckEqual(1, Report.PageCount, 'one paragraph stays on one page');
  finally
    Report.Free;
  end;
end;

procedure TPageCoordinateTests.TestPrintableArea;
var
  Report: TGDIPages;
  PhysicalW, PhysicalH: Integer;
  MarginW, MarginH: Integer;
  PrintableW, PrintableH: Integer;
begin
  Report := TGDIPages.Create(nil);
  try
    Report.PaperSize := psA4;
    Report.Orientation := poPortrait;
    Report.MarginLeft := 1500;
    Report.MarginRight := 1500;
    Report.MarginTop := 1500;
    Report.MarginBottom := 1500;

    PhysicalW := 21000;  { A4 width }
    PhysicalH := 29700;  { A4 height }
    MarginW := Report.MarginLeft + Report.MarginRight;
    MarginH := Report.MarginTop + Report.MarginBottom;
    PrintableW := PhysicalW - MarginW;
    PrintableH := PhysicalH - MarginH;

    Report.NewPage;
    CheckEqual(PrintableW, Report.PageWidth, 'PageWidth equals printable area');
    CheckEqual(PrintableH, Report.PageHeight, 'PageHeight equals printable area');
  finally
    Report.Free;
  end;
end;

{ the first and the last column of row Y that is not white, -1 if none }
procedure InkExtent(Bmp: TBitmap; Y: integer; out First, Last: integer);
var
  x: integer;
begin
  First := -1;
  Last := -1;
  for x := 0 to Bmp.Width - 1 do
    if ColorToRGB(Bmp.Canvas.Pixels[x, Y]) and $FFFFFF <> $FFFFFF then
    begin
      if First < 0 then
        First := x;
      Last := x;
    end;
end;

procedure TPageCoordinateTests.TestRenderingDPI;
var
  Report: TGDIPages;
  Bmp: TBitmap;
  zoom, DestW, DestH, First, Last: integer;
begin
  Report := TGDIPages.Create(nil);
  try
    Report.PaperSize := psA4;
    Report.Orientation := poPortrait;
    Report.MarginLeft := 1500;
    Report.MarginRight := 1500;
    Report.MarginTop := 1500;
    Report.MarginBottom := 1500;
    Report.NewPage;
    // 10..30 mm inside the margins: 25..45 mm from the page's top left corner
    Report.DrawFilledRect(1000, 1000, 3000, 3000, clBlack);
    Report.EndDoc;
    // the raster path of the preview and the printer (no PDF bridge), at
    // 96 dpi and at twice that: the rectangle has to scale with the page
    for zoom := 1 to 2 do
    begin
      DestW := Round(zoom * 21000 * 96 / 2540);
      DestH := Round(zoom * 29700 * 96 / 2540);
      Bmp := TBitmap.Create;
      try
        Bmp.Width := DestW;
        Bmp.Height := DestH;
        Bmp.Canvas.Brush.Color := clWhite;
        Bmp.Canvas.FillRect(Rect(0, 0, DestW, DestH));
        Report.RenderPageToCanvas(Bmp.Canvas, 0, DestW, DestH);
        InkExtent(Bmp, Round(3500 * DestH / 29700), First, Last);
        Check(Abs(First - Round(2500 * DestW / 21000)) <= 1,
          'rectangle starts at 25 mm');
        Check(Abs(Last - Round(4500 * DestW / 21000)) <= 2,
          'rectangle ends at 45 mm');
        InkExtent(Bmp, Round(2000 * DestH / 29700), First, Last);
        CheckEqual(-1, First, 'nothing drawn above the rectangle');
      finally
        Bmp.Free;
      end;
    end;
  finally
    Report.Free;
  end;
end;

end.
