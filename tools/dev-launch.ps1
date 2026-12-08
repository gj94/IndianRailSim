<#
.SYNOPSIS
Starts Train Game straight in a journey, with no menus: a save, or a service at a time,
in the view you ask for, with the AI or you driving (docs/dev-launcher.md).

.DESCRIPTION
The user, 5 Dec 2026: "a development launcher that jumps into a save or a service at a
given time under AI control without the UI". This script turns its parameters into the
game's --dev-* flags (game/dev_launch.gd) and starts the game from this project with the
GUI Godot (or, with -Package, the newest build in D:\Games), raised to AboveNormal
priority, out of Windows power throttling and in front. It uses your own profile: saves,
preferences and the game's log are the ones you play with.

Anything the game cannot do (a service that is not running at that time, a platform the
station does not have) comes back as a message on Home's card and a "DEVLAUNCH error"
line in the game's log; the game never hangs on it.

.EXAMPLE
tools/dev-launch.ps1 -Service V001 -Time 07:20 -View headout
The Vande Bharat running in to Ernakulam Junction at 07:20, head out of the driver's side, the AI driving.

.EXAMPLE
tools/dev-launch.ps1 -Service K1 -Drive
K1 standing at its origin, you at the controls (as "Drive this service").

.EXAMPLE
tools/dev-launch.ps1 -Time 18:30 -View platform:ERS:1 -Speed 4
Ernakulam Junction's platform 1 at 18:30, the railway at x4.

.EXAMPLE
tools/dev-launch.ps1 -Save latest -View seat:3:41
The newest save, in seat 41 of coach 3.

.EXAMPLE
tools/dev-launch.ps1 -Time 07:20 -View track:SOME_EDGE:250 -Shot pictures\edge.png
Beside a track at 07:20; once the scenery has loaded and 5 s have run, the game saves its picture and quits.
#>
param(
    # A service id (K1, V001, L045). Alone: its prepared start at the origin. With -Time: where it is then.
    [string]$Service = '',
    # The railway clock: HH:MM or HH:MM:SS; D2-HH:MM (or 24:00-31:45) for the second morning.
    [string]$Time = '',
    # A save: quick, 1-5, auto1-3, latest, a slot's backup (3:backup), or a .tgs file.
    [string]$Save = '',
    # cab | headout[:left|right][:back] | passenger[:first|middle|last] | seat:<coach>[:<seat>]
    # | platform:<station>[:<number>] | track:<edge>:<metres> | free | tied | outside[:close|far|tail] | desk
    [string]$View = '',
    # The AI drives (the default for a service or a time; a save keeps its own driver unless asked).
    [switch]$AI,
    # You drive (cab, headout, outside, tied, free or desk).
    [switch]$Drive,
    # Fast-forward from the start.
    [ValidateSet(0, 1, 2, 4, 8, 16, 32)][int]$Speed = 0,
    # Start paused, as a normal start does.
    [switch]$Paused,
    # Hide the HUD (F4).
    [switch]$Clean,
    # This run's weather and graphics preset (your saved preferences are not changed).
    [ValidateSet('', 'clear', 'hazy', 'overcast', 'light', 'medium', 'heavy', 'stormy', 'changing', 'monsoon')][string]$Weather = '',
    [ValidateSet('', 'Performance', 'Balanced', 'High', 'Epic')][string]$Graphics = '',
    # Save the game's own picture here once the place has loaded (after -ShotAfter seconds), then quit.
    [string]$Shot = '',
    [double]$ShotAfter = -1,
    # Run the newest packaged build in D:\Games instead of this project.
    [switch]$Package,
    # Run this TrainGame.exe or Godot exe instead.
    [string]$Executable = '',
    # Window size, e.g. 1600x900 (the size the UI is laid out for).
    [ValidatePattern('^(\d{3,4}x\d{3,4})?$')][string]$Resolution = '',
    # From source: the console Godot, so the game's output shows in its own window.
    [switch]$Console,
    # Wait for the game to close, show its DEVLAUNCH lines and exit with its exit code (-Shot waits anyway).
    [switch]$Wait,
    # Leave the window where Windows puts it instead of bringing it to the front (for runs while you work).
    [switch]$NoFront,
    # Engine options before the game's own, e.g. -EngineArgs '--rendering-driver','d3d12'.
    [string[]]$EngineArgs = @(),
    # More game flags after --, e.g. -Extra '--startup-trace'.
    [string[]]$Extra = @()
)
$ErrorActionPreference = 'Stop'
$project = Split-Path -Parent $PSScriptRoot

# Kept at full speed behind other windows, as tools/benchmark-windows.ps1 keeps the benchmark:
# raised to AboveNormal, opted out of power throttling, and brought to the front.
if (-not ('DevLaunchWindow' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class DevLaunchWindow {
    [StructLayout(LayoutKind.Sequential)] struct Throttling { public uint Version; public uint ControlMask; public uint StateMask; }
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool SetProcessInformation(IntPtr process, int kind, ref Throttling info, int size);
    [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr window);
    [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr window, int command);
    public static bool FullSpeed(IntPtr process) {
        // ProcessPowerThrottling (4): execution speed (1) and timer resolution (4) never throttled.
        var info = new Throttling { Version = 1, ControlMask = 5, StateMask = 0 };
        return SetProcessInformation(process, 4, ref info, Marshal.SizeOf(typeof(Throttling)));
    }
    public static bool ToFront(IntPtr window) { ShowWindow(window, 9); return SetForegroundWindow(window); }
}
'@
}

function Resolve-Godot([bool]$ConsoleBuild) {
    $suffix = if ($ConsoleBuild) { '_console.exe' } else { '.exe' }
    $packages = Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Packages'
    $found = @(Get-ChildItem -Path $packages -Filter "Godot_v4.7.2-stable_win64$suffix" -Recurse -ErrorAction SilentlyContinue)
    if ($found.Count -eq 0) { $found = @(Get-ChildItem -Path $packages -Filter "Godot_v4*-stable_win64$suffix" -Recurse -ErrorAction SilentlyContinue | Sort-Object Name -Descending) }
    if ($found.Count -eq 0) { throw "Godot 4.7.2 was not found under $packages. Pass -Executable with its path." }
    return $found[0].FullName
}

function Resolve-Package {
    $builds = @(Get-ChildItem -Path 'D:\Games' -Directory -Filter 'TrainGame-*-Windows' -ErrorAction SilentlyContinue | Where-Object { Test-Path (Join-Path $_.FullName 'TrainGame.exe') })
    if ($builds.Count -eq 0) { throw 'No build in D:\Games (TrainGame-*-Windows\TrainGame.exe). Pass -Executable with its path.' }
    # Newest by its release number (R110 after R99), then by date.
    $newest = $builds | Sort-Object @{ Expression = { if ($_.Name -match '-R(\d+)-') { [int]$Matches[1] } else { 0 } } }, LastWriteTime | Select-Object -Last 1
    return (Join-Path $newest.FullName 'TrainGame.exe')
}

# The game's flags (game/dev_launch.gd checks them and says what is wrong).
$flags = [Collections.Generic.List[string]]::new()
if ($Service) { $flags.Add("--dev-service=$Service") }
if ($Time) { $flags.Add("--dev-time=$Time") }
if ($Save) {
    $slot = $Save
    # A file is passed with its full path; slot names pass as they are.
    if (($Save -match '[\\/]' -or $Save -match '\.tgs(\.bak)?$') -and (Test-Path -LiteralPath $Save -PathType Leaf)) { $slot = (Resolve-Path -LiteralPath $Save).Path }
    $flags.Add("--dev-save=$slot")
}
if ($View) { $flags.Add("--dev-view=$View") }
if ($AI) { $flags.Add('--dev-ai') }
if ($Drive) { $flags.Add('--dev-drive') }
if ($Speed -gt 0) { $flags.Add("--dev-speed=$Speed") }
if ($Paused) { $flags.Add('--dev-paused') }
if ($Clean) { $flags.Add('--dev-clean') }
if ($Weather) { $flags.Add("--dev-weather=$Weather") }
if ($Graphics) { $flags.Add("--dev-graphics=$Graphics") }
if ($Shot) {
    $picture = if ([IO.Path]::IsPathRooted($Shot)) { $Shot } else { Join-Path (Get-Location).Path $Shot }
    $picture = [IO.Path]::GetFullPath($picture)
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $picture) | Out-Null
    $flags.Add("--dev-shot=$($picture.Replace('\', '/'))")
    if ($ShotAfter -ge 0) { $flags.Add("--dev-shot-after=$ShotAfter") }
    $Wait = $true
}
foreach ($flag in $Extra) { $flags.Add($flag) }
# The script simulation stutters about once a second on the full day (7 Dec 2026: dispatcher
# steps of 130-250 ms against 8 ms). The native core is the game's default now
# (sim/native_core.gd); a source run still says so. -Extra '--script-core' turns it off.
if (-not $Package -and $flags -notcontains '--script-core' -and $flags -notcontains '--native-core') { $flags.Add('--native-core') }
if (-not ($Service -or $Time -or $Save -or $View)) { Write-Warning 'No -Service, -Time, -Save or -View: the game opens on Home.' }

# What to run.
$arguments = [Collections.Generic.List[string]]::new()
if ($Executable) {
    $exe = (Resolve-Path -LiteralPath $Executable).Path
    if ((Split-Path -Leaf $exe) -like 'Godot*') { $arguments.Add('--path'); $arguments.Add('"' + $project + '"') }
} elseif ($Package) {
    $exe = Resolve-Package
} else {
    $exe = Resolve-Godot $Console.IsPresent
    $arguments.Add('--path'); $arguments.Add('"' + $project + '"')
}
if ($Resolution) { $arguments.Add('--resolution'); $arguments.Add($Resolution) }
foreach ($arg in $EngineArgs) { $arguments.Add($arg) }
if ($flags.Count -gt 0) {
    $arguments.Add('--')
    # Quoted, so a station name with spaces stays one flag.
    foreach ($flag in $flags) { $arguments.Add($(if ($flag -match '\s') { '"' + $flag + '"' } else { $flag })) }
}

Write-Host ('Starting: "' + $exe + '" ' + ($arguments -join ' '))
$started = Get-Date
$folder = if ($arguments -contains '--path') { $project } else { Split-Path -Parent $exe }
$game = Start-Process -FilePath $exe -ArgumentList $arguments -WorkingDirectory $folder -PassThru
$null = $game.Handle # keep the native handle: ExitCode stays readable
try { $game.PriorityClass = 'AboveNormal' } catch { Write-Warning ('Could not raise the game to AboveNormal: ' + $_.Exception.Message) }
try { if (-not [DevLaunchWindow]::FullSpeed($game.Handle)) { Write-Warning 'Windows kept power throttling on for the game.' } } catch { Write-Warning ('Power throttling could not be turned off: ' + $_.Exception.Message) }
# In front once its window is up (Windows may refuse; the two above still hold).
$timer = [Diagnostics.Stopwatch]::StartNew()
while (-not $NoFront -and -not $game.HasExited -and $timer.Elapsed.TotalSeconds -lt 60) {
    $game.Refresh()
    if ($game.MainWindowHandle -ne [IntPtr]::Zero) { [DevLaunchWindow]::ToFront($game.MainWindowHandle) | Out-Null; break }
    Start-Sleep -Milliseconds 250
}
Write-Host "Game process $($game.Id): AboveNormal, unthrottled$(if (-not $NoFront) { ', in front' })."
if (-not $Wait) { exit 0 }

$game.WaitForExit()
$code = $game.ExitCode
# The game's own log (source runs and the package share the user folder): its DEVLAUNCH lines.
$log = Join-Path $env:APPDATA 'Godot\app_userdata\Train Game\logs\godot.log'
if ((Test-Path -LiteralPath $log) -and (Get-Item -LiteralPath $log).LastWriteTime -ge $started) {
    Get-Content -LiteralPath $log | Where-Object { $_ -match 'DEVLAUNCH' } | ForEach-Object { Write-Host $_ }
} else {
    Write-Host "No log from this run at $log"
}
if ($Shot) {
    if (Test-Path -LiteralPath $picture) { Write-Host "Picture: $picture" } else { Write-Warning "No picture was saved at $picture" }
}
exit $code
