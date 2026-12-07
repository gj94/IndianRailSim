# Runs the headless test suite split over several Godot processes.
# Usage: powershell -NoProfile -ExecutionPolicy Bypass -File tools/run-tests-parallel.ps1 [-Jobs 12] [-Filter name]
# Exit code 0 = all pass. Per-process logs: .local/test-shards/<n>.out / .err
# With .local/test-timings.json (written by run_tests.gd --timings=...), files
# are balanced by measured time; otherwise they are dealt round-robin.
param(
    [ValidateRange(1,64)][int]$Jobs = 12,
    [string]$Filter = ''
)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$godot = Join-Path $root '.local/godot/Godot_v4.7.2-stable_win64_console.exe'
# Elsewhere than .local/godot: the GODOT environment variable (the console exe).
if ($env:GODOT -and -not (Test-Path -LiteralPath $godot)) { $godot = $env:GODOT }
$logs = Join-Path $root '.local/test-shards'
New-Item -ItemType Directory -Force $logs | Out-Null
Get-ChildItem $logs -File | Remove-Item -Force

$files = Get-ChildItem (Join-Path $root 'tests') -Filter 'test_*.gd' | ForEach-Object Name | Sort-Object
if ($Filter) { $files = $files | Where-Object { $_ -like "*$Filter*" } }
$cost = @{}
foreach ($f in $files) { $cost[$f] = 1.0 }
$timingPath = Join-Path $root '.local/test-timings.json'
if (Test-Path $timingPath) {
    foreach ($entry in (Get-Content $timingPath -Raw | ConvertFrom-Json)) {
        $name = ($entry.test -split '::')[0]
        if ($cost.ContainsKey($name)) { $cost[$name] += [double]$entry.seconds }
    }
}
# Longest-processing-time-first: each file goes to the least-loaded shard.
$shards = @(); for ($i = 0; $i -lt $Jobs; $i++) { $shards += ,@{ load = 0.0; files = New-Object System.Collections.ArrayList } }
foreach ($f in ($files | Sort-Object { -$cost[$_] })) {
    $target = $shards | Sort-Object { $_.load } | Select-Object -First 1
    [void]$target.files.Add($f); $target.load += $cost[$f]
}

$started = Get-Date
$processes = @()
for ($i = 0; $i -lt $Jobs; $i++) {
    if ($shards[$i].files.Count -eq 0) { continue }
    $list = ($shards[$i].files -join ',')
    $processes += Start-Process -FilePath $godot -PassThru -NoNewWindow `
        -ArgumentList @('--headless', '--path', "`"$root`"", '--script', 'res://tests/run_tests.gd', '--', "--files=$list") `
        -RedirectStandardOutput (Join-Path $logs "$i.out") -RedirectStandardError (Join-Path $logs "$i.err")
}
# Started from a background shell these land on the efficiency cores of a hybrid
# processor at reduced speed (1.5 GHz against 3.5 GHz on an i9-13980HX, measured
# 30 Nov 2026): the suite took over ten minutes. Above-normal priority keeps them
# on the fast cores. The engine itself is a child of the console wrapper.
Start-Sleep -Seconds 3
Get-Process -Name 'Godot*' -ErrorAction SilentlyContinue | Where-Object { $_.StartTime -ge $started.AddSeconds(-1) } | ForEach-Object { try { $_.PriorityClass = 'AboveNormal' } catch {} }
$processes | Wait-Process

$passed = 0; $failed = 0; $missing = 0
for ($i = 0; $i -lt $Jobs; $i++) {
    $out = Join-Path $logs "$i.out"
    if (-not (Test-Path $out)) { continue }
    $summary = Select-String -Path $out -Pattern 'Tests: (\d+) passed, (\d+) failed' | Select-Object -Last 1
    if ($summary) {
        $passed += [int]$summary.Matches[0].Groups[1].Value
        $failed += [int]$summary.Matches[0].Groups[2].Value
    } else {
        $missing++
        Write-Output "Shard $i produced no summary (crash?). See $out"
    }
    Select-String -Path (Join-Path $logs "$i.err") -Pattern '^FAIL ' -ErrorAction SilentlyContinue | ForEach-Object { Write-Output $_.Line }
}
$seconds = [math]::Round(((Get-Date) - $started).TotalSeconds)
Write-Output "Tests: $passed passed, $failed failed ($Jobs processes, $seconds s)"
if ($failed -gt 0 -or $missing -gt 0) { exit 1 }
exit 0
