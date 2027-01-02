/// Preview Window and Printing for TGDIPages
// - this unit is a part of the Open Source Synopse mORMot framework 2,
// licensed under a MPL/GPL/LGPL three license - see LICENSE.md
unit mormot.pdf.report.preview;

{
  *****************************************************************************

   Preview Window and Printing for TGDIPages (LCL or VCL)
   - Report Preview and Printing
   (ShowReportPreview: the preview window; PrintReport: printing through the
   LCL/VCL printer; kept apart from mormot.pdf.report, so that a console program
   records, lays out and exports a report without forms or printer)

  *****************************************************************************
}

interface

{$I mormot.defines.inc}

{$ifdef FPC}
  {$define PREVIEW_LCL}       // else the VCL of Delphi on Windows
  {$define PREVIEW_EDITALIGN} // TEdit.Alignment
{$else}
  {$ifdef UNICODE}
    {$define PREVIEW_EDITALIGN}
  {$endif UNICODE}
{$endif FPC}

uses
  {$ifdef PREVIEW_LCL}
  lcltype,
  {$else}
  windows, // first: the units below redefine some of its names
  {$endif PREVIEW_LCL}
  classes,
  sysutils,
  types,
  math,
  graphics,
  controls,
  forms,
  extctrls,
  stdctrls,
  dialogs,
  printers,
  mormot.core.base,
  mormot.core.unicode,
  mormot.pdf.report;


{ ************ Report Preview and Printing }

/// show the pages of Report in a modal preview window
// - zoom (buttons, edit field, Ctrl+wheel, Ctrl +/-/0), page navigation
// (buttons, PgUp/PgDn/Home/End), Esc closes
procedure ShowReportPreview(Report: TGDIPages);

/// print pages [From..To_] of Report on the current printer (Printers.Printer)
// - with its settings, and without a dialog
// - the range is 0-based and clipped to the existing pages; the defaults print
// them all
// - with the LCL, the program links its printer backend, the osprinters unit
// of the package Printer4Lazarus: without it, Printer is nil and this raises
// EPdfReport
// - the geometry of each page keeps its aspect on paper (the printer's dpi of
// each axis): one scale fits the page into the printable area, from its top
// left corner; the orientation is the printer's
// - a page that raises ends the job with Printer.Abort, not EndDoc, and the
// exception reaches the caller
procedure PrintReport(Report: TGDIPages; From: integer = 0;
  To_: integer = MaxInt);


implementation


{ ************ Report Preview and Printing }

const
  /// U+2212 MINUS SIGN - a caption of Delphi 7 is ANSI, which has none
  MINUS_SIGN: RawUtf8 = {$ifdef HASCODEPAGE} #$2212 {$else} '-' {$endif};
  /// VK_OEM_PLUS, VK_OEM_MINUS and VK_0, which not every Delphi declares
  KEY_PLUS = 187;
  KEY_MINUS = 189;
  KEY_0 = 48;
  /// the zoom range of the buttons, the field and the fit commands alike
  ZOOM_MIN = 0.25;
  ZOOM_MAX = 4.0;

// a fit zoom outside the range left ZoomIn or ZoomOut without effect
function ClampZoom(Zoom: double): double;
begin
  if Zoom < ZOOM_MIN then
    result := ZOOM_MIN
  else if Zoom > ZOOM_MAX then
    result := ZOOM_MAX
  else
    result := Zoom;
end;

type
  /// state and event handlers of one modal preview window
  TReportPreview = class
  private
    fReport: TGDIPages;
    fCurrPage: integer;
    fTotalPages: integer;
    fLblPage: TLabel;
    fEdtZoom: TEdit; // editable zoom percentage input
    fPaintBox: TPaintBox;
    fScrollBox: TScrollBox; // scrollable container for zoomed page
    fW: integer;            // base preview width @ 96 DPI (unzoomed)
    fH: integer;            // base preview height @ 96 DPI (unzoomed)
    fZoom: double;          // zoom factor (1.0 = 100%)
    procedure UpdateLabel;
    procedure GoToPage(Page: integer);
    procedure ApplyZoom;
    procedure DoPaint(Sender: TObject);
    procedure DoPrev(Sender: TObject);
    procedure DoNext(Sender: TObject);
    procedure DoZoomIn(Sender: TObject);
    procedure DoZoomOut(Sender: TObject);
    procedure DoFitPage(Sender: TObject);
    procedure DoFitWidth(Sender: TObject);
    procedure DoFormResize(Sender: TObject);
    procedure DoKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
    procedure DoMouseWheel(Sender: TObject; Shift: TShiftState;
      WheelDelta: integer; MousePos: TPoint; var Handled: boolean);
    procedure DoZoomEdit(Sender: TObject);
    {$ifndef PREVIEW_LCL}
    procedure DoZoomKeyPress(Sender: TObject; var Key: char);
    {$endif PREVIEW_LCL}
  public
    constructor Create(Report: TGDIPages);
    procedure Show;
  end;

constructor TReportPreview.Create(Report: TGDIPages);
begin
  inherited Create;
  fReport := Report;
end;

procedure TReportPreview.UpdateLabel;
begin
  if fLblPage <> nil then
    fLblPage.Caption := Format('Page %d / %d', [fCurrPage + 1, fTotalPages]);
end;

procedure TReportPreview.GoToPage(Page: integer);
begin
  if (Page = fCurrPage) or (Page < 0) or (Page >= fTotalPages) then
    exit;
  fCurrPage := Page;
  UpdateLabel;
  if fPaintBox <> nil then
    fPaintBox.Invalidate;
end;

procedure TReportPreview.DoPaint(Sender: TObject);
var
  PB: TPaintBox;
  ZW, ZH: integer;
begin
  PB := TPaintBox(Sender);
  ZW := round(fW * fZoom);
  ZH := round(fH * fZoom);
  PB.Canvas.Brush.Color := clWhite;
  PB.Canvas.FillRect(Rect(0, 0, ZW, ZH));
  if (fCurrPage >= 0) and (fCurrPage < fTotalPages) then
    fReport.RenderPageToCanvas(PB.Canvas, fCurrPage, ZW, ZH);
end;

procedure TReportPreview.DoPrev(Sender: TObject);
begin
  GoToPage(fCurrPage - 1);
end;

procedure TReportPreview.DoNext(Sender: TObject);
begin
  GoToPage(fCurrPage + 1);
end;

procedure TReportPreview.ApplyZoom;
var
  ZW, ZH, CX, CY: integer;
begin
  if (fPaintBox = nil) or (fScrollBox = nil) then
    exit;
  ZW := round(fW * fZoom);
  ZH := round(fH * fZoom);
  fPaintBox.Width := ZW;
  fPaintBox.Height := ZH;
  CX := (fScrollBox.ClientWidth - ZW) div 2;
  CY := (fScrollBox.ClientHeight - ZH) div 2;
  if CX < GRAY_MARGIN then
    CX := GRAY_MARGIN;
  if CY < GRAY_MARGIN then
    CY := GRAY_MARGIN;
  {$ifndef PREVIEW_LCL}
  // the VCL places a control relative to the scrolled view, the LCL does not
  dec(CX, fScrollBox.HorzScrollBar.Position);
  dec(CY, fScrollBox.VertScrollBar.Position);
  {$endif PREVIEW_LCL}
  fPaintBox.Left := CX;
  fPaintBox.Top := CY;
  if fEdtZoom <> nil then
    fEdtZoom.Text := Format('%d%%', [round(fZoom * 100)]);
  fPaintBox.Invalidate;
end;

procedure TReportPreview.DoZoomIn(Sender: TObject);
begin
  if fZoom < ZOOM_MAX then
  begin
    fZoom := ClampZoom(fZoom + 0.25);
    ApplyZoom;
  end;
end;

procedure TReportPreview.DoZoomOut(Sender: TObject);
begin
  if fZoom > ZOOM_MIN then
  begin
    fZoom := ClampZoom(fZoom - 0.25);
    ApplyZoom;
  end;
end;

procedure TReportPreview.DoFitPage(Sender: TObject);
var
  ZX, ZY: double;
begin
  if fScrollBox = nil then
    exit;
  ZX := (fScrollBox.ClientWidth - 2 * GRAY_MARGIN) / fW;
  ZY := (fScrollBox.ClientHeight - 2 * GRAY_MARGIN) / fH;
  fZoom := ClampZoom(Min(ZX, ZY));
  ApplyZoom;
end;

procedure TReportPreview.DoFitWidth(Sender: TObject);
begin
  if fScrollBox = nil then
    exit;
  fZoom := ClampZoom((fScrollBox.ClientWidth - 2 * GRAY_MARGIN) / fW);
  ApplyZoom;
end;

procedure TReportPreview.DoFormResize(Sender: TObject);
begin
  ApplyZoom;
  if fLblPage <> nil then
    fLblPage.Left := (fLblPage.Parent.Width - fLblPage.Width) div 2;
end;

procedure TReportPreview.DoKeyDown(Sender: TObject; var Key: word;
  Shift: TShiftState);
begin
  // the form sees every key first (KeyPreview): the zoom field keeps its
  // caret keys, and a key used here goes to no control after it
  if (fEdtZoom <> nil) and
     fEdtZoom.Focused then
    exit;
  case Key of
    VK_PRIOR:
      DoPrev(nil);
    VK_NEXT:
      DoNext(nil);
    VK_HOME:
      GoToPage(0);
    VK_END:
      GoToPage(fTotalPages - 1);
    KEY_PLUS, VK_ADD:
      if ssCtrl in Shift then
        DoZoomIn(nil)
      else
        exit;
    KEY_MINUS, VK_SUBTRACT:
      if ssCtrl in Shift then
        DoZoomOut(nil)
      else
        exit;
    KEY_0, VK_NUMPAD0:
      if ssCtrl in Shift then
      begin
        fZoom := 1.0;
        ApplyZoom;
      end
      else
        exit;
  else
    exit;
  end;
  Key := 0;
end;

procedure TReportPreview.DoMouseWheel(Sender: TObject; Shift: TShiftState;
  WheelDelta: integer; MousePos: TPoint; var Handled: boolean);
begin
  if ssCtrl in Shift then
  begin
    if WheelDelta > 0 then
      DoZoomIn(nil)
    else
      DoZoomOut(nil);
    Handled := true;
  end
  {$ifndef PREVIEW_LCL}
  else
  begin
    // a TScrollBox of the VCL does not scroll by the wheel itself
    fScrollBox.VertScrollBar.Position :=
      fScrollBox.VertScrollBar.Position - WheelDelta;
    Handled := true;
  end
  {$endif PREVIEW_LCL};
end;

procedure TReportPreview.DoZoomEdit(Sender: TObject);
var
  S: string;
  ZoomVal: double;
  Code: integer;
begin
  if fEdtZoom = nil then
    exit;
  S := SysUtils.Trim(fEdtZoom.Text);
  if (length(S) > 0) and (S[length(S)] = '%') then
    S := SysUtils.Trim(Copy(S, 1, length(S) - 1));
  Val(S, ZoomVal, Code);
  if Code <> 0 then
  begin
    fEdtZoom.Text := Format('%d%%', [round(fZoom * 100)]);
    exit;
  end;
  fZoom := ClampZoom(ZoomVal / 100.0);
  ApplyZoom;
end;

{$ifndef PREVIEW_LCL}
// Enter is part of OnEditingDone in the LCL
procedure TReportPreview.DoZoomKeyPress(Sender: TObject; var Key: char);
begin
  if Key <> #13 then
    exit;
  Key := #0; // no beep
  DoZoomEdit(nil);
end;
{$endif PREVIEW_LCL}

procedure TReportPreview.Show;
var
  Form: TForm;
  ScrollBox: TScrollBox;
  PaintBox: TPaintBox;
  TopPanel, BtnPanel: TPanel;
  BtnZoomOut, BtnZoomIn,
  BtnFitPage, BtnFitWidth: TButton;
  BtnPrev, BtnNext,
  BtnClose: TButton;
  LblPage: TLabel;
  EdtZoom: TEdit;
  First: TPageData;
begin
  fTotalPages := fReport.PageCount;
  if fTotalPages = 0 then
  begin
    ShowMessage('No pages available.');
    exit;
  end;
  fCurrPage := 0;
  fZoom := 1.0;
  // Base preview size @ 96 DPI (unzoomed reference, same DPI as PDF export)
  First := fReport.Pages[0];
  if First.PageWidth > 0 then
  begin
    fW := MMToPixels(First.PageWidth + fReport.MarginLeft + fReport.MarginRight, 96);
    fH := MMToPixels(First.PageHeight + fReport.MarginTop + fReport.MarginBottom, 96);
  end
  else
  begin
    fW := 794;  // A4 portrait fallback: 210mm @ 96 DPI
    fH := 1123; // 297mm @ 96 DPI
  end;
  Form := TForm.Create(nil);
  try
    Form.Caption := Utf8ToString(fReport.Title);
    if Form.Caption = '' then
      Form.Caption := 'Print Preview';
    Form.Position := poScreenCenter;
    Form.BorderStyle := bsSizeable;
    Form.KeyPreview := true;
    Form.Width := Min(round(Screen.Width * 0.8), 1200);
    Form.Height := Min(round(Screen.Height * 0.8), 900);
    Form.OnResize := DoFormResize;
    Form.OnKeyDown := DoKeyDown;
    // --- top toolbar panel (zoom controls) ---
    TopPanel := TPanel.Create(Form);
    TopPanel.Parent := Form;
    TopPanel.Align := alTop;
    TopPanel.Height := 36;
    TopPanel.BevelOuter := bvNone;
    BtnZoomOut := TButton.Create(Form);
    BtnZoomOut.Parent := TopPanel;
    BtnZoomOut.Caption := Utf8ToString(MINUS_SIGN);
    BtnZoomOut.SetBounds(8, 4, 32, 28);
    BtnZoomOut.OnClick := DoZoomOut;
    EdtZoom := TEdit.Create(Form);
    EdtZoom.Parent := TopPanel;
    EdtZoom.SetBounds(44, 6, 60, 24);
    {$ifdef PREVIEW_EDITALIGN}
    EdtZoom.Alignment := taCenter;
    {$endif PREVIEW_EDITALIGN}
    {$ifdef PREVIEW_LCL}
    EdtZoom.OnEditingDone := DoZoomEdit;
    {$else}
    EdtZoom.OnExit := DoZoomEdit;
    EdtZoom.OnKeyPress := DoZoomKeyPress;
    {$endif PREVIEW_LCL}
    fEdtZoom := EdtZoom;
    BtnZoomIn := TButton.Create(Form);
    BtnZoomIn.Parent := TopPanel;
    BtnZoomIn.Caption := '+';
    BtnZoomIn.SetBounds(108, 4, 32, 28);
    BtnZoomIn.OnClick := DoZoomIn;
    BtnFitPage := TButton.Create(Form);
    BtnFitPage.Parent := TopPanel;
    BtnFitPage.Caption := 'Fit &Page';
    BtnFitPage.SetBounds(152, 4, 90, 28);
    BtnFitPage.OnClick := DoFitPage;
    BtnFitWidth := TButton.Create(Form);
    BtnFitWidth.Parent := TopPanel;
    BtnFitWidth.Caption := 'Fit &Width';
    BtnFitWidth.SetBounds(248, 4, 90, 28);
    BtnFitWidth.OnClick := DoFitWidth;
    // --- bottom panel (page navigation) ---
    BtnPanel := TPanel.Create(Form);
    BtnPanel.Parent := Form;
    BtnPanel.Align := alBottom;
    BtnPanel.Height := 42;
    BtnPanel.BevelOuter := bvNone;
    BtnPrev := TButton.Create(Form);
    BtnPrev.Parent := BtnPanel;
    BtnPrev.Caption := '< &Back';
    BtnPrev.SetBounds(8, 6, 84, 28);
    BtnPrev.OnClick := DoPrev;
    LblPage := TLabel.Create(Form);
    LblPage.Parent := BtnPanel;
    LblPage.AutoSize := false;
    LblPage.Width := 140;
    LblPage.Left := (BtnPanel.Width - 140) div 2;
    LblPage.Top := 14;
    LblPage.Alignment := taCenter;
    fLblPage := LblPage;
    UpdateLabel;
    BtnClose := TButton.Create(Form);
    BtnClose.Parent := BtnPanel;
    BtnClose.Caption := '&Close';
    BtnClose.Cancel := true; // Esc
    BtnClose.ModalResult := mrOk;
    BtnClose.Anchors := [akTop, akRight];
    BtnClose.SetBounds(BtnPanel.Width - 112, 6, 96, 28);
    BtnNext := TButton.Create(Form);
    BtnNext.Parent := BtnPanel;
    BtnNext.Caption := '&Next >';
    BtnNext.Anchors := [akTop, akRight];
    BtnNext.SetBounds(BtnPanel.Width - 208, 6, 84, 28);
    BtnNext.OnClick := DoNext;
    // --- scroll box (fills center area) ---
    ScrollBox := TScrollBox.Create(Form);
    ScrollBox.Parent := Form;
    ScrollBox.Align := alClient;
    ScrollBox.Color := clSilver;
    ScrollBox.AutoScroll := true;
    ScrollBox.BorderStyle := bsNone;
    {$ifdef PREVIEW_LCL}
    ScrollBox.OnMouseWheel := DoMouseWheel;
    {$else}
    // the VCL sends the wheel to the focused control and its parents: a button
    Form.OnMouseWheel := DoMouseWheel;
    ScrollBox.DoubleBuffered := true; // DoPaint erases the page first
    {$endif PREVIEW_LCL}
    fScrollBox := ScrollBox;
    // --- paint box (inside scroll box, explicit size set by ApplyZoom) ---
    PaintBox := TPaintBox.Create(Form);
    PaintBox.Parent := ScrollBox;
    PaintBox.Color := clWhite;
    fPaintBox := PaintBox;
    PaintBox.OnPaint := DoPaint;
    ApplyZoom;
    Form.ShowModal;
  finally
    fPaintBox := nil;
    fScrollBox := nil;
    fLblPage := nil;
    fEdtZoom := nil;
    Form.Free;
  end;
end;

procedure ShowReportPreview(Report: TGDIPages);
var
  Preview: TReportPreview;
begin
  Preview := TReportPreview.Create(Report);
  try
    Preview.Show;
  finally
    Preview.Free;
  end;
end;

procedure PrintReport(Report: TGDIPages; From, To_: integer);
var
  i: integer;
  w, h, dw, dh, xdpi, ydpi: Int64;
  page: TPageData;
begin
  // the LCL creates no printer itself: the program links the OS backend (the
  // VCL always has one)
  if Printer = nil then
    EPdfReport.RaiseUtf8('PrintReport: no printer - add the osprinters unit ' +
      '(package Printer4Lazarus) to the program', []);
  if To_ >= Report.PageCount then
    To_ := Report.PageCount - 1;
  if From < 0 then
    From := 0;
  if From > To_ then
    exit;
  Printer.BeginDoc;
  try
    for i := From to To_ do
    begin
      if i > From then
        Printer.NewPage;
      // one scale for both axes, as RenderPageToCanvas sizes the fonts by the
      // height: the page fits the printable area, its aspect kept in inches
      page := Report.Pages[i];
      w := page.PageWidth + page.MarginLeft + page.MarginRight;
      h := page.PageHeight + page.MarginTop + page.MarginBottom;
      dw := Printer.PageWidth;
      dh := Printer.PageHeight;
      {$ifdef PREVIEW_LCL}
      xdpi := Printer.XDPI;
      ydpi := Printer.YDPI;
      {$else}
      xdpi := GetDeviceCaps(Printer.Handle, LOGPIXELSX);
      ydpi := GetDeviceCaps(Printer.Handle, LOGPIXELSY);
      {$endif PREVIEW_LCL}
      if (xdpi <= 0) or
         (ydpi <= 0) then
      begin
        xdpi := 1;
        ydpi := 1;
      end;
      if (w > 0) and
         (h > 0) then
      begin
        if dw * ydpi * h > dh * xdpi * w then
          dw := (dh * xdpi * w + (h * ydpi) shr 1) div (h * ydpi)
        else
          dh := (dw * ydpi * h + (w * xdpi) shr 1) div (w * xdpi);
      end;
      Report.RenderPageToCanvas(Printer.Canvas, i, dw, dh);
    end;
  except
    // EndDoc would end the job as complete, Abort ends it as aborted; the
    // error of the page, not one of Abort, reaches the caller
    if Printer.Printing then
      try
        Printer.Abort;
      except
      end;
    raise;
  end;
  Printer.EndDoc;
end;

end.
