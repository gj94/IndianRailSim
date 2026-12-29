# Exports a playable Windows folder from this repository (README.md, "Build a Windows folder").
# A plain Godot export of the "Windows Portable" preset, with the native core beside the exe and
# the licence notices. The maintainers' release script (tools/build-windows.ps1) adds update
# packs and guides from material that is not in this repository.
#
# Needs: Godot 4.7.2 with its export templates installed (Editor > Manage Export Templates),
# the native core built (tools\native\railcore\build.bat) and the day prepared
# (tools\prepare-day.ps1).
#
#   powershell -ExecutionPolicy Bypass -File tools\export-windows.ps1 [-Godot <console exe>] [-Out <folder>]
param(
    [string]$Godot = $env:GODOT,
    [string]$Out = ''
)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
Set-Location $root
if (-not $Out) { $Out = Join-Path $root 'export/IndianRailSim-Windows' }

if (-not $Godot) {
    $found = @(Get-ChildItem -Path (Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Packages') -Filter 'Godot_v4.7.2-stable_win64_console.exe' -Recurse -ErrorAction SilentlyContinue)
    if ($found.Count -gt 0) { $Godot = $found[0].FullName }
}
if (-not $Godot -or -not (Test-Path -LiteralPath $Godot)) { throw 'Godot 4.7.2 not found. Pass -Godot <console exe> or set GODOT.' }
$dll = Join-Path $root '.local/native_bin/railcore.dll'
if (-not (Test-Path -LiteralPath $dll)) { throw 'Build the native core first: tools\native\railcore\build.bat.' }
if (-not (Test-Path -LiteralPath (Join-Path $root 'data/timetables/round_the_clock/starts/catalogue.json'))) {
    throw 'Prepare the day first: tools\prepare-day.ps1.'
}
# The preset reads the export templates from .local/export-templates: copy Godot's installed ones there.
$templates = Join-Path $env:APPDATA 'Godot/export_templates/4.7.2.stable'
$local = Join-Path $root '.local/export-templates'
New-Item -ItemType Directory -Force $local | Out-Null
foreach ($name in @('windows_release_x86_64.exe', 'windows_debug_x86_64.exe')) {
    $source = Join-Path $templates $name
    if (-not (Test-Path -LiteralPath $source)) { throw "Export template $name not found in $templates. Install the 4.7.2 templates from the Godot editor." }
    Copy-Item -LiteralPath $source -Destination (Join-Path $local $name) -Force
}
if ((Test-Path -LiteralPath $Out) -and @(Get-ChildItem -LiteralPath $Out -Force).Count -gt 0) { throw "$Out is not empty: remove it or pass -Out." }
New-Item -ItemType Directory -Force $Out | Out-Null

# The railway, the scenery and the trains' shapes laid out beforehand (docs/load-time.md): without them the game
# works them out at every start and as trains come near. A packaged game trusts them, so they are always made anew.
Write-Host '== Laying out the railway and the scenery (about a minute)'
foreach ($name in @('railway.bin', 'scenery.bin', 'train_shapes.bin', 'train_shadows.bin', 'custom_roads.bin')) {
    $old = Join-Path $root "data/prepared/$name"
    if (Test-Path -LiteralPath $old) { Remove-Item -LiteralPath $old }
}
& $Godot --headless --path $root --script res://tools/prepare_railway.gd
if ($LASTEXITCODE -ne 0) { throw 'The railway could not be laid out (tools/prepare_railway.gd).' }
foreach ($name in @('railway.bin', 'scenery.bin', 'train_shapes.bin', 'train_shadows.bin', 'custom_roads.bin')) {
    if (-not (Test-Path -LiteralPath (Join-Path $root "data/prepared/$name"))) { throw "data/prepared/$name was not made: see the errors above (tools/prepare_railway.gd)." }
}

Write-Host '== Exporting (several minutes)'
& $Godot --headless --path $root --export-release 'Windows Portable' (Join-Path $Out 'TrainGame.exe')
if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath (Join-Path $Out 'TrainGame.pck'))) { throw 'Export failed.' }
Copy-Item -LiteralPath $dll -Destination (Join-Path $Out 'railcore.dll')
& $Godot --headless --path $root --script res://tools/write_export_notices.gd -- ((Join-Path $Out 'ENGINE-LICENSES.txt').Replace('\', '/'))
Copy-Item -LiteralPath (Join-Path $root 'LICENSE') -Destination (Join-Path $Out 'LICENSE.txt')
Copy-Item -LiteralPath (Join-Path $root 'docs/assets.md') -Destination (Join-Path $Out 'ASSET-SOURCES.md')
$notice = (@(Get-ChildItem -LiteralPath (Join-Path $root 'data/routes') -Directory) + @(Get-Item -LiteralPath (Join-Path $root 'data/scenery/open_trackside')) + @(Get-Item -LiteralPath (Join-Path $root 'assets/open_trackside')) | ForEach-Object { Join-Path $_.FullName 'README.md' } | Where-Object { Test-Path -LiteralPath $_ } | ForEach-Object { [IO.File]::ReadAllText($_) }) -join "`n---`n`n"
[IO.File]::WriteAllText((Join-Path $Out 'MAP-DATA-LICENSE.md'), $notice)
Write-Host "Ready: $(Join-Path $Out 'TrainGame.exe')"
