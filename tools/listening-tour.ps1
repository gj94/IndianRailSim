# Starts the listening tour (tools/listening_tour.gd) from source, in a window.
# Your sound, display, graphics and controller settings are copied in first; the
# tour's journeys and any recovery checkpoint stay in a folder of their own
# (.local/listening/appdata), never among your saves.
#   powershell -ExecutionPolicy Bypass -File tools\listening-tour.ps1
$ErrorActionPreference = "Stop"
$project = Split-Path -Parent $PSScriptRoot
$godot = Join-Path $env:LOCALAPPDATA "Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64.exe"
$mine = Join-Path $env:APPDATA "Godot\app_userdata\Train Game"
$appdata = Join-Path $project ".local\listening\appdata"
$folder = Join-Path $appdata "Godot\app_userdata\Train Game"
New-Item -ItemType Directory -Force $folder | Out-Null
foreach ($name in "audio.cfg", "display.cfg", "graphics.cfg", "controller.cfg") {
    $from = Join-Path $mine $name
    if (Test-Path $from) { Copy-Item $from (Join-Path $folder $name) -Force }
}
$env:APPDATA = $appdata
# The MCP bridge addon must not take the editor's port if the editor is open.
$env:GODOT_MCP_PORT = "6599"
Write-Host "Listening tour: Alt+B before/after, Alt+R replay, Alt+N next, Alt+P previous, Alt+H hide."
Write-Host "Notes of what you heard go to $folder\listening_tour.log"
$extra = @($args)
Start-Process -FilePath $godot -ArgumentList (@('--path', "`"$project`"", '--', '--listening-tour') + $extra)
