@echo off
rem Starts the timetable builder (docs/tt-builder-app.md): its own small window for making
rem timetables, never the game. Usage: tools\tt-builder.cmd [timetable.ttb.json]
rem Straight to the project's Godot when it is there (the quickest start); otherwise
rem tools\tt-builder.ps1 finds Godot (WinGet) and starts it.
setlocal
for %%I in ("%~dp0..") do set "ROOT=%%~fI"
set "GODOT=%ROOT%\.local\godot\Godot_v4.7.2-stable_win64.exe"
if not exist "%GODOT%" (
  powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tt-builder.ps1" %*
  exit /b %errorlevel%
)
if "%~1"=="" (
  start "" "%GODOT%" --path "%ROOT%" --rendering-method gl_compatibility res://tools/tt_builder/app/main.tscn
) else (
  start "" "%GODOT%" --path "%ROOT%" --rendering-method gl_compatibility res://tools/tt_builder/app/main.tscn -- "%~f1"
)
