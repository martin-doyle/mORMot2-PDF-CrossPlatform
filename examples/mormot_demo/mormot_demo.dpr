/// mORMot ORM Report Demo - mORMot2 PDF Cross-Platform
// A Lazarus and Delphi GUI report whose data comes from a live SQLite database
// through the mORMot ORM: data.pas holds the TOrm classes, server.pas the
// service that returns the rows, uReport.pas the TGDIPages rendering,
// uMainForm.pas the form.
//
// Worth noting:
// - a service method returns a DTO array, so data retrieval and rendering stay
//   separate - the report never touches the ORM
// - the invoice table is a TTableLayout; DrawTableRow paginates and repeats
//   the header row on its own
// - tagged PDF/UA export, switched on before the first drawing command
// - mormot_demo --export [<file.pdf>] builds and exports without showing the
//   window; on Linux the LCL still needs a display for it
// - Lazarus and Delphi share the form file, a .dfm
program mormot_demo;

{$I mormot.defines.inc}

uses
  // memory manager and cthreads for FPC; on Delphi 7 the file would only add
  // FastMM4, which this project does not depend on
  {$ifdef FPC}
  {$I mormot.uses.inc}
  {$endif FPC}
  {$ifdef FPC}
  Interfaces,
  {$endif FPC}
  Forms,
  uMainForm in 'umainform.pas' {MainForm},
  SysUtils,
  data in 'data.pas',
  server in 'server.pas',
  uReport in 'uReport.pas';

{$R *.res}

var
  PdfFile: TFileName;
begin
  {$ifdef FPC}
  RequireDerivedFormResource := True;
  Application.Scaled := True;
  {$endif FPC}
  Application.Initialize;
  // mormot_demo --export [<file.pdf>]: build and export, then quit
  if BatchExportFile(PdfFile) then
  begin
    // a batch run must fail with an exit code: an unhandled exception would
    // end in the LCL's modal dialog and wait for a click that never comes
    try
      ExportReport(DefaultReportOptions, PdfFile);
    except
      on E: Exception do
      begin
        // a Windows GUI executable has no stdout: WriteLn raises I/O error 105
        if IsConsole then
          WriteLn(ErrOutput, 'Export failed: ', E.ClassName, ': ', E.Message);
        ExitCode := 1;
        exit;
      end;
    end;
    if IsConsole then
      WriteLn('PDF exported: ', PdfFile);
    exit;
  end;
  Application.CreateForm(TMainForm, MainForm);
  Application.Run;
end.
