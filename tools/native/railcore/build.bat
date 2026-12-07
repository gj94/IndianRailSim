@echo off
rem Builds the railcore extension with Visual Studio's compiler, CMake and Ninja.
rem Output: .local\native_bin\railcore.dll (about three minutes the first time).
rem Any Visual Studio or Build Tools edition with the C++ workload is found by vswhere.
setlocal
set "VSWHERE=%ProgramFiles(x86)%\Microsoft Visual Studio\Installer\vswhere.exe"
if not exist "%VSWHERE%" (
    echo Visual Studio installer not found: install the C++ build tools first.
    exit /b 1
)
set "VSROOT="
for /f "usebackq delims=" %%i in (`"%VSWHERE%" -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath`) do set "VSROOT=%%i"
if not defined VSROOT (
    echo No Visual Studio installation with the C++ tools was found.
    exit /b 1
)
call "%VSROOT%\VC\Auxiliary\Build\vcvars64.bat" >nul
if errorlevel 1 exit /b 1
cd /d "%~dp0"
rem godot-cpp generates its bindings with Python. A pyenv shim is not accepted by
rem CMake: set RAILCORE_PYTHON to a real python.exe in that case.
set "PYTHON_ARG="
if defined RAILCORE_PYTHON set "PYTHON_ARG=-DPython3_EXECUTABLE=%RAILCORE_PYTHON%"
cmake -G Ninja -DCMAKE_BUILD_TYPE=Release %PYTHON_ARG% -S . -B ..\..\..\.local\native\railcore-build
if errorlevel 1 exit /b 1
cmake --build ..\..\..\.local\native\railcore-build -j 6
exit /b %errorlevel%
