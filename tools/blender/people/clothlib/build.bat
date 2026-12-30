@echo off
rem Builds clothlib.dll (a tool for making the passengers' clothes, not part of the game) with Visual Studio's compiler
rem into .local\clothlib\ of this copy. A few seconds.
setlocal
set "VSWHERE=%ProgramFiles(x86)%\Microsoft Visual Studio\Installer\vswhere.exe"
set "VSROOT="
for /f "usebackq delims=" %%i in (`"%VSWHERE%" -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath`) do set "VSROOT=%%i"
if not defined VSROOT exit /b 1
call "%VSROOT%\VC\Auxiliary\Build\vcvars64.bat" >nul
cd /d "%~dp0"
if not exist ..\..\..\..\.local\clothlib mkdir ..\..\..\..\.local\clothlib
cl /nologo /O2 /arch:AVX2 /fp:fast /openmp /EHsc /LD clothlib.cpp /Fo..\..\..\..\.local\clothlib\ /Fe..\..\..\..\.local\clothlib\clothlib.dll
exit /b %errorlevel%
