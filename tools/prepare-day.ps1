# Prepares the operating day the game ships (its id is round_the_clock, whatever day it is) on this PC.
# The day's saved states (where every service starts, a state every five minutes for the time
# browser) are not in the repository: about 0.5 GB, 5 GB while they are made here from the timetable
# pack (art/timetables/kerala-round-the-clock.json) by running the whole day once with the
# train simulation. Then they are checked (each state restored and compared), installed into
# data/timetables/round_the_clock, given their traffic tables, packed and sealed (the day replayed 64
# times from its own states).
#
# Needs: Godot 4.7.2 (the console exe), Node.js 22.15 or later, and the native core built
# (tools\native\railcore\build.bat; see README.md). About an hour on an 8-core PC, 6 GB free.
#
#   powershell -ExecutionPolicy Bypass -File tools\prepare-day.ps1 [-Godot <path to Godot_v4.7.2-stable_win64_console.exe>]
param(
    [string]$Godot = $env:GODOT
)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
Set-Location $root

if (-not $Godot) {
    $found = @(Get-ChildItem -Path (Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Packages') -Filter 'Godot_v4.7.2-stable_win64_console.exe' -Recurse -ErrorAction SilentlyContinue)
    if ($found.Count -gt 0) { $Godot = $found[0].FullName }
}
if (-not $Godot -or -not (Test-Path -LiteralPath $Godot)) {
    throw 'Godot 4.7.2 not found. Pass -Godot <path to Godot_v4.7.2-stable_win64_console.exe> or set GODOT.'
}
if (-not (Get-Command node -ErrorAction SilentlyContinue)) { throw 'Node.js not found: install Node.js 22 or later.' }
if (-not (Test-Path -LiteralPath (Join-Path $root '.local/native_bin/railcore.dll'))) {
    throw 'The native core is not built: run tools\native\railcore\build.bat first (see README.md).'
}
$env:GODOT = $Godot
$env:TRAIN_GAME_NATIVE_CORE = '1'
$run = '.local/day/normal'
$day = 'data/timetables/round_the_clock'
$pack = 'art/timetables/kerala-round-the-clock.json'

function Step([string]$name, [scriptblock]$body) {
    $began = Get-Date
    Write-Host "== $name"
    & $body
    if ($LASTEXITCODE -ne 0) { throw "$name failed (exit $LASTEXITCODE)." }
    Write-Host ("   done in {0:N0} min" -f ((Get-Date) - $began).TotalMinutes)
}

if (Test-Path -LiteralPath $run) { Remove-Item -LiteralPath $run -Recurse -Force }
Step 'Importing the project (the first time takes a while)' { & $Godot --headless --path . --import | Out-Null }
Step 'Running the day with saved states (about 45 minutes)' {
    & $Godot --headless --path . --script res://tools/prepare_timetable_variant.gd -- "--pack=res://$pack" "--output=res://$run" --predictive --network --lively --native-core --snapshots --defer-verify
}
Step 'Checking every saved state restores exactly (about 10 minutes)' { node tools/verify-checkpoints.mjs $run }
Step 'Installing the day' { node tools/install-day.mjs "--pack=$pack" --no-delayed $run $day }
Step 'Traffic tables for the service browser' { node tools/service-traffic.mjs $run $day }
Step 'Packing the day (several times smaller, docs/small-day.md; about 15 minutes)' { node tools/pack-day.mjs $day --before-proof "--godot=$Godot" }
Step 'Choosing the arrival the benchmark rides (docs/whole-map/re-make.md)' { & $Godot --headless --path . --script res://tools/choose_benchmark_arrival.gd -- --if-missing }
Step 'Sealing the day (64 replays, about 5 minutes)' { node tools/reseal-day.mjs --bootstrap --force "--godot=$Godot" }
Step 'Verifying the installed day' { node tools/verify-timetable-variants.mjs --day=round_the_clock }
Write-Host "The day is ready. Start the game (README.md, 'Play'). The run folder $run can be deleted."
