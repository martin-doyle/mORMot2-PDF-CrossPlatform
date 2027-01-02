@echo off
rem Build one project of this repository with the Delphi 2010 command line
rem compiler (roadmap R-25): the first Unicode Delphi check. Win32 only.
rem
rem   tests\build_delphi2010.bat <project.lpr|project.dpr> [extra dcc32 options]
rem
rem   MORMOT2     mORMot2 checkout (the folder holding src\), required
rem   DELPHI2010  Delphi 2010 root,
rem               default "C:\Program Files (x86)\Embarcadero\RAD Studio\7.0"
rem
rem Output: bin\d2010\<project>\ below the repository root. The project is copied
rem to a .dpr there, because dcc32 takes no .lpr - the original stays the source.
rem
rem Warnings stay on, unlike build_delphi7.bat: the implicit string casts
rem (W1057/W1058) are what R-25 looks for.
rem
rem mORMot2\src\ui is on the search path for mormot.ui.core and
rem mormot.ui.gdiplus (our copies in src\core are gone, R-28 Phase 5); it also
rem holds the trunk's mormot.ui.pdf and mormot.ui.report, which no unit of ours
rem names any more.
setlocal
rem an inherited ERRORLEVEL variable would hide the compiler's exit code
set "ERRORLEVEL="

if "%~1"=="" (
  echo usage: %~nx0 ^<project.lpr^|project.dpr^> [extra dcc32 options]
  exit /b 2
)
if "%MORMOT2%"=="" (
  echo MORMOT2 is not set - point it to the mORMot2 checkout
  exit /b 2
)
if "%DELPHI2010%"=="" set "DELPHI2010=C:\Program Files (x86)\Embarcadero\RAD Studio\7.0"
if not exist "%DELPHI2010%\bin\dcc32.exe" (
  echo dcc32.exe not found below "%DELPHI2010%"
  exit /b 2
)
if not exist "%MORMOT2%\src\mormot.defines.inc" (
  echo mormot.defines.inc not found below "%MORMOT2%\src"
  exit /b 2
)

set "ROOT=%~dp0.."
rem no trailing backslash: before a closing quote it would escape the quote
set "PRJDIR=%~dp1"
set "PRJDIR=%PRJDIR:~0,-1%"
set "PRJ=%~n1"
set "OUT=%ROOT%\bin\d2010\%PRJ%"
rem a failed compile must not leave an earlier .exe behind that a caller
rem could run; a failed copy stops below, so the old .dpr is never compiled
if exist "%OUT%\%PRJ%.exe\" (
  echo "%OUT%\%PRJ%.exe" is a folder
  exit /b 2
)
if exist "%OUT%\%PRJ%.exe" del /q "%OUT%\%PRJ%.exe"
if exist "%OUT%\%PRJ%.exe" (
  echo cannot remove "%OUT%\%PRJ%.exe"
  exit /b 2
)
if not exist "%~f1" (
  echo project not found: "%~f1"
  exit /b 2
)
if exist "%~f1\" (
  echo "%~f1" is a folder, not a project
  exit /b 2
)
if not exist "%OUT%\dcu" mkdir "%OUT%\dcu"
rem the IDE wants "unit in 'file.pas' {Form}" in a .dpr; from this copy the
rem path would be wrong, so it is left out: PRJDIR is on the search path
set "PRJSRC=%~f1"
set "PRJDST=%OUT%\%PRJ%.dpr"
powershell -NoProfile -Command "$e = [Text.Encoding]::GetEncoding(28591); $t = [IO.File]::ReadAllText($env:PRJSRC, $e); $t = $t -replace '(?m)^(\s*[\w.]+) in ''[^'']+''( \{\w+\})?', '$1'; [IO.File]::WriteAllText($env:PRJDST, $t, $e)"
if errorlevel 1 (
  echo cannot copy "%~f1" to "%OUT%"
  exit /b 2
)
rem a demo's {$R *.res} names the file lazbuild makes, which is not versioned:
rem without a Lazarus build an empty resource file stands in for it
if exist "%OUT%\%PRJ%.res" del /q "%OUT%\%PRJ%.res"
if not exist "%PRJDIR%\%PRJ%.res" (
  type nul > "%OUT%\%PRJ%.rc"
  "%DELPHI2010%\bin\brcc32.exe" -fo"%OUT%\%PRJ%.res" "%OUT%\%PRJ%.rc" >nul
  if errorlevel 1 (
    echo cannot make an empty "%OUT%\%PRJ%.res"
    exit /b 2
  )
)

set "M=%MORMOT2%\src"
set "UNITS=%PRJDIR%;%ROOT%\src\pdf;%M%\ui"
set "UNITS=%UNITS%;%M%\core;%M%\lib;%M%\crypt;%M%\net;%M%\db;%M%\orm;%M%\rest;%M%\soa;%M%\misc"
set "UNITS=%UNITS%;%DELPHI2010%\lib"
rem %M% for mormot.defines.inc, which every unit of ours includes by name (R-21)
rem %PRJDIR% for the project's own .inc files: the .dpr is compiled from %OUT%
set "INCS=%PRJDIR%;%M%"

pushd "%OUT%"
"%DELPHI2010%\bin\dcc32.exe" -B -Q -H- -U"%UNITS%" -I"%INCS%" -R"%DELPHI2010%\lib;%PRJDIR%" -N0dcu -E. %2 %3 %4 %5 %6 %7 %8 %9 "%PRJ%.dpr"
set "RC=%ERRORLEVEL%"
popd
exit /b %RC%
