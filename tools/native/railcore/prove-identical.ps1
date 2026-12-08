# Identical-result proof for the native core (docs/native-core-brief.md, proof 1).
# Runs tools/compare_state_hash.gd at each clock, flag off and on, at both step
# sizes (the audit's 2 s calls and the game's own step, 1/30 s since R78), always
# with --sync, and prints one row per pair. Exit code 0 = every
# pair of hashes matches.
# Usage: powershell -NoProfile -ExecutionPolicy Bypass -File tools/native/railcore/prove-identical.ps1 [-Minutes 15] [-Parallel 3] [-Verify]
# -Verify uses --native-core-verify (every native answer checked against the script; slower).
param(
    [int]$Minutes = 15,
    [ValidateRange(1,16)][int]$Parallel = 3,
    [string[]]$Clocks = @('08:00','13:00','18:00'),
    [switch]$Verify,
    # The fine step, in steps a second: 30 is the game's (main.SIMULATION_HZ); 60 was R77's.
    [int]$FineHz = 30
)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
$godot = Join-Path $root '.local/godot/Godot_v4.7.2-stable_win64_console.exe'
$logs = Join-Path $root '.local/native-proof'
New-Item -ItemType Directory -Force $logs | Out-Null
$nativeFlag = if ($Verify) { '--native-core-verify' } else { '--native-core' }
$env:TRAIN_GAME_NATIVE_CORE = ''

$jobs = @()
foreach ($clock in $Clocks) {
    foreach ($step in 'default','fine') {
        foreach ($flag in 'off','on') {
            $name = "{0}-{1}-{2}" -f $clock.Replace(':',''), $step, $flag
            $arguments = @('--headless','--path',"`"$root`"",'--script','res://tools/compare_state_hash.gd','--',
                "--clock=$clock","--minutes=$Minutes","--label=$name",'--sync')
            if ($step -eq 'fine') { $arguments += "--hz=$FineHz" }
            # (The native core is the default since 7 Dec 2026: the script side asks for itself.)
            $arguments += $(if ($flag -eq 'on') { $nativeFlag } else { '--script-core' })
            $jobs += @{ name = $name; clock = $clock; step = $step; flag = $flag; arguments = $arguments }
        }
    }
}
$running = @()
foreach ($job in $jobs) {
    while (@($running | Where-Object { -not $_.HasExited }).Count -ge $Parallel) { Start-Sleep -Seconds 2 }
    $running += Start-Process -FilePath $godot -PassThru -NoNewWindow -ArgumentList $job.arguments `
        -RedirectStandardOutput (Join-Path $logs "$($job.name).out") -RedirectStandardError (Join-Path $logs "$($job.name).err")
}
$running | Wait-Process

function Read-Run($name) {
    $out = Join-Path $logs "$name.out"
    $ab = Select-String -Path $out -Pattern '^AB .* mean_ms=([\d.]+) .* events=(\d+) sha=([0-9a-f]+)' | Select-Object -Last 1
    $native = Select-String -Path $out -Pattern '^NATIVE .* flag=(\w+) mirror=(\w+) verify=(\w+) mismatches=(\d+)' | Select-Object -Last 1
    if (-not $ab -or -not $native) { return $null }
    return @{ mean = $ab.Matches[0].Groups[1].Value; events = $ab.Matches[0].Groups[2].Value; sha = $ab.Matches[0].Groups[3].Value
        mirror = $native.Matches[0].Groups[2].Value; mismatches = [int]$native.Matches[0].Groups[4].Value }
}
$bad = 0
Write-Output "clock  step     sha off           sha on            same   mirror  mismatches  events off/on  mean ms off/on"
foreach ($clock in $Clocks) {
    foreach ($step in 'default','fine') {
        $base = "{0}-{1}" -f $clock.Replace(':',''), $step
        $off = Read-Run "$base-off"; $on = Read-Run "$base-on"
        if (-not $off -or -not $on) { Write-Output "$clock  $step  run failed (see $logs)"; $bad++; continue }
        $same = $off.sha -eq $on.sha
        if (-not $same -or $on.mirror -ne 'true' -or $off.mirror -ne 'false' -or $on.mismatches -ne 0) { $bad++ }
        Write-Output ("{0}  {1,-7}  {2}  {3}  {4,-5}  {5,-6}  {6,-10}  {7}/{8}            {9}/{10}" -f $clock, $step, $off.sha, $on.sha, $same, $on.mirror, $on.mismatches, $off.events, $on.events, $off.mean, $on.mean)
    }
}
if ($bad -gt 0) { Write-Output "FAILED: $bad pair(s) differ or did not run with the expected path"; exit 1 }
Write-Output "All pairs identical ($Minutes simulated minutes each)."
exit 0
