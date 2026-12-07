<#
.SYNOPSIS
Starts the timetable builder (docs/tt-builder-app.md): its own small window for making
timetables, never the game or its 3D world.

.DESCRIPTION
Runs res://tools/tt_builder/app/main.tscn with the GUI Godot and the Compatibility
renderer (a 2D window: it starts faster than Forward+). tools/tt-builder.cmd does the same
without PowerShell's start-up time and comes here only when it cannot find Godot itself.

With -MeasureLaunch it starts the builder a few times, each quitting by itself once the
window has drawn its first frame and the station catalogue is in, and prints the times
from the process starting.

.EXAMPLE
tools/tt-builder.ps1
The builder, on the timetable you had open last.

.EXAMPLE
tools/tt-builder.ps1 my-coast.ttb.json
The builder on that timetable.

.EXAMPLE
tools/tt-builder.ps1 -MeasureLaunch -Runs 5
How long the window takes to come up, five times.
#>
param(
    # A timetable (.ttb.json) to open.
    [string]$File = '',
    # Open a new timetable, not the last one.
    [switch]$Fresh,
    # This Godot exe instead of the project's or the WinGet one.
    [string]$Executable = '',
    # The console Godot, so the builder's output shows.
    [switch]$Console,
    # The Forward+ renderer (the game's) instead of Compatibility.
    [switch]$Forward,
    # Wait for the window to close.
    [switch]$Wait,
    # Start it -Runs times and print process start to first frame and to the catalogue.
    [switch]$MeasureLaunch,
    [ValidateRange(1, 20)][int]$Runs = 3
)
$ErrorActionPreference = 'Stop'
$project = Split-Path -Parent $PSScriptRoot

function Resolve-Godot([bool]$ConsoleBuild) {
    $suffix = if ($ConsoleBuild) { '_console.exe' } else { '.exe' }
    $local = Join-Path $project ".local\godot\Godot_v4.7.2-stable_win64$suffix"
    if (Test-Path -LiteralPath $local) { return $local }
    $packages = Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Packages'
    $found = @(Get-ChildItem -Path $packages -Filter "Godot_v4.7.2-stable_win64$suffix" -Recurse -ErrorAction SilentlyContinue)
    if ($found.Count -eq 0) { throw "Godot 4.7.2 was found neither in .local\godot nor under $packages. Pass -Executable with its path." }
    return $found[0].FullName
}

# The GUI build (no console window); the console one only when asked, and never to measure
# (it is a wrapper that starts the GUI build as a second process).
$exe = if ($Executable) { (Resolve-Path -LiteralPath $Executable).Path } else { Resolve-Godot ($Console.IsPresent -and -not $MeasureLaunch.IsPresent) }
$engine = @('--path', ('"' + $project + '"'))
if (-not $Forward) { $engine += @('--rendering-method', 'gl_compatibility') }
$engine += 'res://tools/tt_builder/app/main.tscn'
$flags = @()
if ($File) {
    if (-not (Test-Path -LiteralPath $File)) { throw "No such file: $File" }
    $flags += ('"' + (Resolve-Path -LiteralPath $File).Path + '"')
}
if ($Fresh) { $flags += '--ttb-fresh' }

if ($MeasureLaunch) {
    $probe = Join-Path $project '.local\tt-builder-launch.txt'
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $probe) | Out-Null
    $frames = @()
    for ($i = 1; $i -le $Runs; $i++) {
        Remove-Item -LiteralPath $probe -ErrorAction SilentlyContinue
        $arguments = $engine + @('--') + $flags + @("--ttb-probe=$($probe.Replace('\', '/'))")
        $run = Start-Process -FilePath $exe -ArgumentList $arguments -WorkingDirectory $project -PassThru
        $null = $run.Handle
        $started = $run.StartTime
        if (-not $run.WaitForExit(60000)) { Stop-Process -Id $run.Id -Force; Write-Warning "Run $i did not finish in 60 s"; continue }
        if (-not (Test-Path -LiteralPath $probe)) { Write-Warning "Run $i wrote no times (exit $($run.ExitCode))"; continue }
        # unix time when written, engine ms at the first frame, engine ms when written, catalogue load s, engine ms at _ready and after it
        $parts = (Get-Content -LiteralPath $probe -Raw).Trim().Split(' ')
        $written = [DateTimeOffset]::FromUnixTimeMilliseconds([long]([double]$parts[0] * 1000)).LocalDateTime
        $toWritten = ($written - $started).TotalMilliseconds
        $toFrame = $toWritten - ([double]$parts[2] - [double]$parts[1])
        $frames += $toFrame
        Write-Output ('Run {0}: first frame {1:N0} ms after the process started; catalogue in {2:N0} ms ({3:N0} ms loading it on its thread)' -f $i, $toFrame, $toWritten, ([double]$parts[3] * 1000))
        if ($parts.Length -ge 6) {
            # Engine milliseconds: the engine and the scene's scripts up to _ready, _ready, and on to the first frame.
            Write-Output ('       engine and scripts {0} ms, the window built {1} ms, first frame drawn {2} ms later' -f $parts[4], ([int]$parts[5] - [int]$parts[4]), ([int]$parts[1] - [int]$parts[5]))
        }
    }
    if ($frames.Count -gt 0) {
        $sorted = $frames | Sort-Object
        Write-Output ('First frame: median {0:N0} ms, best {1:N0} ms, worst {2:N0} ms over {3} runs' -f $sorted[[int][math]::Floor(($sorted.Count - 1) / 2)], $sorted[0], $sorted[-1], $sorted.Count)
    }
    exit 0
}

$arguments = $engine
if ($flags.Count -gt 0) { $arguments += @('--') + $flags }
$builder = Start-Process -FilePath $exe -ArgumentList $arguments -WorkingDirectory $project -PassThru
if ($Wait) {
    $builder.WaitForExit()
    exit $builder.ExitCode
}
exit 0
