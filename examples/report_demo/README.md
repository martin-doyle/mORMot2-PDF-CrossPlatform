# report_demo — Report engine with GUI preview

Demo 2 of the [learning path](../../docs/DEMOS.md#demo-2--report_demo).

**Layer 3.** `uses mormot.pdf.report` — nothing else of this library; the form
adds `mormot.pdf.report.preview` for the preview window and printing.

A Lazarus GUI around `TGDIPages`: WYSIWYG preview, printing and tagged PDF
export. The report is built in `uReport.pas`, without a form; `uMainForm.pas`
only passes the options its controls show.

**What is special here**

- `TGDIPages` records draw commands rather than painting; the same report is
  rendered twice, to the preview and to the PDF
- `TTableLayout` with `DrawTableHeader` / `DrawTableRow` / `DrawTableFooter`
  yields a real `Table > THead|TBody|TFoot > TR > TH|TD` tree, the totals line
  being the `TFoot` row
- `SetHeader` / `SetFooter` repeat on the continuation pages that table
  pagination creates and are tagged as artifacts, so they are not read twice
- `ExportPdfTagged := True` before the first drawing command — it decides the
  fonts the layout is measured with

**Build and run**

```bash
lazbuild report_demo.lpi -B
bin/<target>/report_demo                    # GUI
bin/<target>/report_demo --export           # batch -> report_demo_<os>_<cpu>_<compiler>.pdf, next to the executable
bin/<target>/report_demo --export out.pdf   # batch to a file of your choice
```

In the Delphi IDE open `report_demo.dpr` and add to the search path
(Project > Options): `..\..\src\pdf` and, of the mORMot2 checkout, `src`,
`src\core`, `src\lib`, `src\crypt`, `src\net`, `src\db`, `src\orm`, `src\rest`,
`src\soa`, `src\misc` and `src\ui`. `report_demo.res` (icon and manifest) is
not versioned: a Lazarus build writes it.

Lazarus and Delphi share the project, `report_demo.dpr`, and the form,
`uMainForm.dfm`. Keep to properties
Delphi 7 knows: Lazarus and newer Delphi versions add their own when they save
the form (`LCLVersion`, `ClientWidth` of a panel), and Delphi 7 reports an
unknown one only when the program starts.

On Linux the batch mode still needs a display, because the LCL measures the
text — on a headless machine run it under `xvfb-run`. macOS needs none.

Delphi 7 (Win32), from the repository root, with `MORMOT2` set to the mORMot2
checkout (Delphi 2010: `build_delphi2010.bat`, output in `bin\d2010`):

```bat
tests\build_delphi7.bat examples\report_demo\report_demo.dpr
bin\d7\report_demo\report_demo.exe            &rem GUI
bin\d7\report_demo\report_demo.exe --export   &rem -> report_demo_windows_x86_delphi-7.pdf, next to it
```
