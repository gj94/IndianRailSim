param(
    [switch]$SkipTests,
    [ValidatePattern('^[A-Za-z0-9_-]+$')][string]$BuildName = 'TrainGame-Windows',
    [switch]$SkipZip,
    [switch]$FullDownloadOnly,
    [ValidateRange(0,2147483647)][int]$UpdateSequence = 0,
    # Default is a local, ready-to-play folder only. -Publish also builds the
    # full ZIP (unless -SkipZip) and the Update & Play release for other PCs.
    [switch]$Publish,
    # The engine's shader baker (export preset `shader_baker/enabled`) only runs with a real
    # renderer: `--headless` has none, so a headless export bakes nothing (R105 did).
    # -BakeShaders exports with a window instead; it appears for the length of the export.
    [switch]$BakeShaders
)
$ErrorActionPreference = 'Stop'
if (!$Publish -and !$FullDownloadOnly) { $SkipZip = $true; $UpdateSequence = 0 }
if ($FullDownloadOnly -and $SkipZip) { throw 'A full-download-only release requires a full ZIP.' }
# Streaming .NET hashing also works in hosts where Get-FileHash autoloading is
# unavailable. The PCK can be close to 2 GB; never load it into a byte array.
function Get-PortableSha256([string]$Path) {
    $stream=[IO.File]::OpenRead($Path)
    $algorithm=[Security.Cryptography.SHA256]::Create()
    try { return [BitConverter]::ToString($algorithm.ComputeHash($stream)).Replace('-','').ToLowerInvariant() }
    finally { $algorithm.Dispose();$stream.Dispose() }
}
$projectRoot = Split-Path $PSScriptRoot -Parent
$engine = Join-Path $projectRoot '.local/godot/Godot_v4.7.2-stable_win64_console.exe'
$template = Join-Path $projectRoot '.local/export-templates/windows_release_x86_64.exe'
if (-not (Test-Path $engine) -or -not (Test-Path $template)) {
    throw 'Install the matching Godot engine and verified Windows templates. See docs/builds.md.'
}
$buildRoot = Join-Path $projectRoot "export/$BuildName"
$archivePath = Join-Path $projectRoot "export/$BuildName.zip"
# Signed block URLs are immutable, including while another PC is downloading.
if (Test-Path -LiteralPath (Join-Path $projectRoot "export/updates/$BuildName.json")) {
    throw 'This build is published for incremental updates. Use a new BuildName and increasing UpdateSequence.'
}
# Reusing a failed export can nest recursively copied guides and retain stale
# packs. Preserve it for inspection, rather than silently producing a mixed ZIP.
if ((Test-Path -LiteralPath $buildRoot) -and
    @((Get-ChildItem -LiteralPath $buildRoot -Force)).Count -gt 0) {
    throw 'The build directory is not empty. Inspect and remove the unpublished staging directory, or use a new BuildName, before exporting.'
}
if ($UpdateSequence -gt 0 -and !(Test-Path -LiteralPath (Join-Path $projectRoot '.local/update-signing-private.pem'))) {
    throw 'Restore the update signing key before publishing. See docs/incremental-updates.md.'
}
# The download page treats the checksum as the completion marker. A rebuild
# must not advertise the old ZIP while export/compression is still in progress.
if (Test-Path -LiteralPath ($archivePath + '.sha256')) {
    Remove-Item -LiteralPath ($archivePath + '.sha256')
}
New-Item -ItemType Directory -Path $buildRoot -Force | Out-Null
New-Item -ItemType Directory -Path (Join-Path $buildRoot 'guides') -Force | Out-Null
$exportLog = Join-Path $projectRoot '.local/windows-export.log'
Push-Location $projectRoot
try {
    & node.exe (Join-Path $PSScriptRoot 'verify-road-surfaces.mjs')
    if ($LASTEXITCODE -ne 0) { throw 'Road elevations are stale or invalid. Regenerate render-only road surfaces before exporting.' }
    # Every operating day the game offers must be in the package: its prepared starts and
    # time states are data files the export only takes when export_presets.cfg names them
    # (R97's first build left the new day out while the source checks all passed).
    $presets = [IO.File]::ReadAllText((Join-Path $projectRoot 'export_presets.cfg'))
    $days = [IO.File]::ReadAllText((Join-Path $projectRoot 'persistence/operating_days.gd'))
    foreach ($match in [regex]::Matches($days, 'res://(data/timetables/[A-Za-z0-9_]+)/(starts|times)')) {
        $folder = $match.Groups[1].Value + '/' + $match.Groups[2].Value
        foreach ($kind in @('*.json', '*.bin')) {
            if (-not $presets.Contains("$folder/$kind")) { throw "export_presets.cfg does not package $folder/$kind (an operating day in persistence/operating_days.gd)." }
        }
    }
    # Only the latest timetable ships (Kerala Round the Clock, Predictive V2). The
    # Standard-day verifiers (service starts, railway times, traffic) retired
    # with that day; the variant check covers the shipped day's starts, times
    # and traffic preview. Its seal (docs/day-seal.md): railway data as the day was made,
    # simulation sources as made or as last resealed by replay. After an exact sim/ or
    # native change, `node tools/reseal-day.mjs` (about 5 minutes) reseals it.
    & node.exe (Join-Path $PSScriptRoot 'verify-timetable-variants.mjs') '--day=round_the_clock'
    if ($LASTEXITCODE -ne 0) { throw 'Round the Clock timetable is missing, stale or not fully validated. If only the code changed, run node tools/reseal-day.mjs (docs/day-seal.md); if it fails, the day needs a real re-make.' }
    if (-not $SkipTests) {
        # Unit tests in parallel processes (about 1 minute instead of 8).
        & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'run-tests-parallel.ps1')
        if ($LASTEXITCODE -ne 0) { throw 'Unit tests failed. See .local/test-shards.' }
        foreach ($script in @('tools/check_controller_playable.gd', 'tools/check_track.gd', 'tools/check_fleet_finish.gd', 'tools/check_ported_assets.gd', 'tools/check_wap7_detail.gd', 'tools/check_wap7_controls.gd', 'tools/check_motion_playable.gd', 'tools/check_body_v2_audio.gd', 'tools/check_platform_audio.gd', 'tools/check_audio_routing.gd', 'tools/check_platform_integration.gd', 'tools/check_qol.gd', 'tools/check_traffic_playable.gd', 'tools/check_corridor_playable.gd', 'tools/check_ported_playable.gd', 'tools/check_scenery_playable.gd')) {
            $checkLog = Join-Path $projectRoot ('.local/build-check-' + [IO.Path]::GetFileNameWithoutExtension($script) + '.log')
            & $engine --headless --path $projectRoot --script "res://$script" *> $checkLog
            $checkExit = $LASTEXITCODE
            Get-Content -LiteralPath $checkLog -Tail 4
            if ($checkExit -ne 0 -or (Select-String -LiteralPath $checkLog -Pattern '^(SCRIPT ERROR:|SHADER ERROR:|ERROR:|FAIL[: ])' -Quiet)) {
                throw "Verification failed: $script. See $checkLog"
            }
        }
    }
    # The railway and scenery laid out beforehand, made from exactly what is packaged, and read
    # back against what the game works out itself (docs/load-time.md). A packaged game trusts
    # these files, so a stale copy must never ship: they are always made anew here.
    foreach ($name in @('railway.bin', 'scenery.bin', 'train_shapes.bin', 'train_shadows.bin', 'custom_roads.bin')) {
        $old = Join-Path $projectRoot "data/prepared/$name"
        if (Test-Path -LiteralPath $old) { Remove-Item -LiteralPath $old }
    }
    $prepareLog = Join-Path $projectRoot '.local/build-prepare.log'
    & $engine --headless --path $projectRoot --script res://tools/prepare_railway.gd *> $prepareLog
    if ($LASTEXITCODE -ne 0) { throw "The prepared railway was not made. See $prepareLog" }
    foreach ($name in @('railway.bin', 'scenery.bin', 'train_shapes.bin', 'train_shadows.bin', 'custom_roads.bin')) {
        if (!(Test-Path -LiteralPath (Join-Path $projectRoot "data/prepared/$name"))) { throw "data/prepared/$name was not made. See $prepareLog" }
    }
    $env:TRAIN_GAME_BUILD = '1'  # (a stale or missing file fails these tests instead of being passed over)
    & $engine --headless --path $projectRoot --script res://tests/run_tests.gd -- --filter=test_prepared_ *> $prepareLog
    $env:TRAIN_GAME_BUILD = $null
    if ($LASTEXITCODE -ne 0) { throw "The prepared railway or scenery differs from what the game works out. See $prepareLog" }
    foreach ($name in @('read-ahead.txt', 'pipelines.res')) {
        if (!(Test-Path -LiteralPath (Join-Path $projectRoot "data/prepared/$name"))) { throw "data/prepared/$name is missing. Run node tools/gather-shader-cache.mjs." }
    }
    if ($BakeShaders) {
        & $engine --path $projectRoot --export-release 'Windows Portable' (Join-Path $buildRoot 'TrainGame.exe') *> $exportLog
    } else {
        & $engine --headless --path $projectRoot --export-release 'Windows Portable' (Join-Path $buildRoot 'TrainGame.exe') *> $exportLog
    }
    if ($LASTEXITCODE -ne 0 -or (Select-String -Path $exportLog -Pattern 'SCRIPT ERROR:|ERROR:' -Quiet)) {
        Get-Content $exportLog -Tail 60
        throw "Export failed. See $exportLog"
    }
    # Preserve exact exported resource bytes, but isolate stable bulk assets
    # from scripts/UI. The bootstrap mounts only the packs in its own index.
    # The unsplit pack is ~8 GB. Stage it on the system temp drive so the
    # project drive needs room for only one copy of the build.
    $sourcePack = Join-Path ([IO.Path]::GetTempPath()) "split-source-$BuildName.pck"
    Move-Item -LiteralPath (Join-Path $buildRoot 'TrainGame.pck') -Destination $sourcePack -Force
    # Started as its own process: in a run without a console window, `& node.exe` here
    # failed once with SetConsoleWindowTitle before node even ran (R89, 2 December 2026).
    $splitArguments = @(('"{0}"' -f (Join-Path $PSScriptRoot 'updater/split-packs.mjs')), ('"{0}"' -f $sourcePack), ('"{0}"' -f $buildRoot))
    # The shaders compiled beforehand (docs/first-start.md): without them the first start on a
    # PC compiles every one, about a minute with all cores busy.
    $shaderFiles = Join-Path $projectRoot '.local/shader-cache/files'
    if (Test-Path -LiteralPath $shaderFiles) { $splitArguments += ('"--shaders={0}"' -f $shaderFiles) }
    & node.exe (Join-Path $PSScriptRoot 'gather-shader-cache.mjs') '--check'
    if ($LASTEXITCODE -ne 0) { Write-Warning 'The compiled shaders are missing or older than the shader sources: the first start will compile what has changed. Run node tools/gather-shader-cache.mjs (it opens the game several times, about ten minutes) and build again.' }
    $split = Start-Process -FilePath 'node.exe' -NoNewWindow -Wait -PassThru -ArgumentList $splitArguments
    if ($split.ExitCode -ne 0) { throw "Stable pack partitioning failed. Original export remains at $sourcePack." }
    Remove-Item -LiteralPath $sourcePack
    & $engine --headless --path $projectRoot --script res://tools/write_export_notices.gd -- "res://export/$BuildName/ENGINE-LICENSES.txt"
    if ($LASTEXITCODE -ne 0) { throw 'Writing engine notices failed.' }
    Copy-Item -LiteralPath (Join-Path $projectRoot 'docs/portable-readme.txt') -Destination (Join-Path $buildRoot 'README.txt')
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'benchmark-windows.ps1') -Destination (Join-Path $buildRoot 'Benchmark.ps1')
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'run-performance-benchmark.cmd') -Destination (Join-Path $buildRoot 'Run Performance Benchmark.cmd')
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'play-with-direct3d-12.cmd') -Destination (Join-Path $buildRoot 'Play with Direct3D 12.cmd')
    Copy-Item -LiteralPath (Join-Path $projectRoot 'docs/assets.md') -Destination (Join-Path $buildRoot 'ASSET-SOURCES.md')
    Copy-Item -LiteralPath (Join-Path $projectRoot 'docs/streaming-and-passenger-qol.md') -Destination (Join-Path $buildRoot 'guides/streaming-and-passenger-qol.md')
    Copy-Item -LiteralPath (Join-Path $projectRoot 'docs/journey-library.md') -Destination (Join-Path $buildRoot 'guides/journey-library.md')
    Copy-Item -LiteralPath (Join-Path $projectRoot 'docs/map-refinement.md') -Destination (Join-Path $buildRoot 'guides/map-refinement.md')
    Copy-Item -LiteralPath (Join-Path $projectRoot 'assets/models/ported/station-notices') -Destination $buildRoot -Recurse -Force
    Copy-Item -LiteralPath (Join-Path $projectRoot 'assets/models/trackside/notices') -Destination (Join-Path $buildRoot 'guides/trackside-notices') -Recurse -Force
    foreach ($guide in @('r116-release-notes.md', 'r115-release-notes.md', 'yards.md', 'r114-release-notes.md', 'weather.md', 'wet-weather.md', 'windshield-rain.md', 'weather-sounds.md', 'r113-release-notes.md', 'ride-dynamics.md', 'train-sounds.md', 'night-effects.md', 'r112-release-notes.md', 'signal-siting.md', 'on-foot.md', 'r111-release-notes.md', 'dev-launcher.md', 'road-traffic.md', 'yard-scenery.md', 'palakkad-gap-scenery.md', 'train-ends.md', 'lineside-clearance.md', 'r110-release-notes.md', 'r109-release-notes.md', 'junctions-research.md', 'kayamkulam-junction.md', 'r108-release-notes.md', 'map-edges.md', 'regional-loading.md', 'track-kinks.md', 'r107-release-notes.md', 'tamil-nadu-look.md', 'ghat-works.md', 'regional-scenery.md', 'new-lines-lineside.md', 'r106-release-notes.md', 'new-day.md', 'reversing.md', 'night.md', 'horn-practice.md', 'r105-release-notes.md', 'detail-hand-over.md', 'r104-release-notes.md', 'r103-release-notes.md', 'r102-release-notes.md', 'doors.md', 'day-seal.md', 'r98-release-notes.md', 'kerala-canopy.md', 'station-buildings.md', 'r61-release-notes.md', 'r60-release-notes.md', 'r59-release-notes.md', 'r58-release-notes.md', 'r57-release-notes.md', 'r56-release-notes.md', 'r55-release-notes.md', 'r54-release-notes.md', 'r53-release-notes.md', 'r52-release-notes.md', 'r51-release-notes.md', 'r50-release-notes.md', 'overtakes-day.md', 'r49-release-notes.md', 'r48-release-notes.md', 'r47-release-notes.md', 'predictive-dispatcher.md', 'menu-qol.md', 'event-skip.md', 'journey-audio-and-comfort.md', 'service-selection.md', 'intensive-timetable.md', 'day-night.md', 'busy-timetable.md', 'map-corrections.md', 'dispatcher-capacity.md', 'graphics-settings.md', 'extreme-visuals.md', 'performance.md', 'corridor-rendering-2026-10-10.md', 'crowded-benchmark-2026-10-10.md', 'save-load.md', 'passengers.md', 'depot-workings.md', 'station-model-port.md', 'station-surroundings.md', 'speed-boards.md', 'kerala-scenery.md', 'trackside-collection.md')) {
        Copy-Item -LiteralPath (Join-Path $projectRoot "docs/$guide") -Destination (Join-Path $buildRoot "guides/$guide")
    }
    # Keep the portable operator guide's evidence links usable without copying
    # the large development audit archive into every release.
    $predictiveGuide = Join-Path $buildRoot 'guides/predictive-dispatcher.md'
    [IO.File]::WriteAllText($predictiveGuide, [IO.File]::ReadAllText($predictiveGuide).Replace('(dispatcher-v2-work-2026-10-24.md)', '(https://github.com/gj94/Train-Game/blob/2006a4d/docs/dispatcher-v2-work-2026-10-24.md)').Replace('../art/performance/dispatcher-v2-2026-10-24/', 'https://github.com/gj94/Train-Game/blob/2006a4d/art/performance/dispatcher-v2-2026-10-24/'))
    Copy-Item -LiteralPath (Join-Path $projectRoot 'art/performance/timetable-2026-10-10') -Destination (Join-Path $buildRoot 'guides/timetable-evidence') -Recurse -Force
    $timetableGuide = Join-Path $buildRoot 'guides/busy-timetable.md'
    [IO.File]::WriteAllText($timetableGuide, [IO.File]::ReadAllText($timetableGuide).Replace('../art/performance/timetable-2026-10-10/', 'timetable-evidence/'))
    Copy-Item -LiteralPath (Join-Path $projectRoot 'art/performance/timetable-through-2026-10-10') -Destination (Join-Path $buildRoot 'guides/timetable-through-evidence') -Recurse -Force
    Copy-Item -LiteralPath (Join-Path $projectRoot 'art/performance/map-2026-10-11') -Destination (Join-Path $buildRoot 'guides/map-evidence') -Recurse -Force
    foreach ($guideName in @('map-corrections.md', 'busy-timetable.md')) {
        $mapGuide = Join-Path $buildRoot "guides/$guideName"
        [IO.File]::WriteAllText($mapGuide, [IO.File]::ReadAllText($mapGuide).Replace('../art/performance/map-2026-10-11/', 'map-evidence/'))
    }
    # Portable guides contain playable packs, not development selection evidence.
    $timetableCopies = Join-Path $buildRoot 'guides/timetables'
    New-Item -ItemType Directory -Path $timetableCopies -Force | Out-Null
    Get-ChildItem -LiteralPath (Join-Path $projectRoot 'art/timetables') -File |
        Where-Object { $_.Name -notin @('kerala-coast-network-service-selection.json', 'kerala-coast-network-departure-overrides.json', 'kerala-coast-network.json') } |
        Copy-Item -Destination $timetableCopies
    [IO.File]::WriteAllText($timetableGuide, [IO.File]::ReadAllText($timetableGuide).Replace('../art/performance/timetable-through-2026-10-10/', 'timetable-through-evidence/').Replace('../art/timetables/', 'timetables/'))
    Copy-Item -LiteralPath (Join-Path $projectRoot 'art/performance/crowded-2026-10-10') -Destination (Join-Path $buildRoot 'guides/crowded-benchmark-evidence') -Recurse -Force
    Copy-Item -LiteralPath (Join-Path $projectRoot 'docs/train-fidelity.md') -Destination (Join-Path $buildRoot 'guides/train-fidelity.md')
    Copy-Item -LiteralPath (Join-Path $projectRoot 'art/performance/train-fidelity-2026-10-14') -Destination (Join-Path $buildRoot 'guides/train-fidelity-evidence') -Recurse -Force
    $fidelityGuide = Join-Path $buildRoot 'guides/train-fidelity.md'
    [IO.File]::WriteAllText($fidelityGuide, [IO.File]::ReadAllText($fidelityGuide).Replace('../art/performance/train-fidelity-2026-10-14/', 'train-fidelity-evidence/'))
    $fidelityGallery = Join-Path $buildRoot 'guides/train-fidelity-evidence/gallery.html'
    [IO.File]::WriteAllText($fidelityGallery, [IO.File]::ReadAllText($fidelityGallery).Replace('../../../docs/train-fidelity.md', '../train-fidelity.md'))
    $crowdedGuide = Join-Path $buildRoot 'guides/crowded-benchmark-2026-10-10.md'
    [IO.File]::WriteAllText($crowdedGuide, [IO.File]::ReadAllText($crowdedGuide).Replace('../art/performance/crowded-2026-10-10/', 'crowded-benchmark-evidence/'))
    Copy-Item -LiteralPath (Join-Path $projectRoot 'art/performance/corridor-2026-10-10') -Destination (Join-Path $buildRoot 'guides/corridor-rendering-evidence') -Recurse -Force
    $corridorGuide = Join-Path $buildRoot 'guides/corridor-rendering-2026-10-10.md'
    [IO.File]::WriteAllText($corridorGuide, [IO.File]::ReadAllText($corridorGuide).Replace('../art/performance/corridor-2026-10-10/', 'corridor-rendering-evidence/'))
    # The project's own licence (PolyForm Noncommercial 1.0.0 with its Required Notice line):
    # it must travel with every copy.
    Copy-Item -LiteralPath (Join-Path $projectRoot 'LICENSE') -Destination (Join-Path $buildRoot 'LICENSE.txt')
    Copy-Item -LiteralPath (Join-Path $projectRoot 'data/routes/kerala_coast/README.md') -Destination (Join-Path $buildRoot 'MAP-DATA-LICENSE.md')
    # The second line's scenery database (R71) has its own notice: ship both.
    Add-Content -LiteralPath (Join-Path $buildRoot 'MAP-DATA-LICENSE.md') -Value ("`n---`n`n" + [IO.File]::ReadAllText((Join-Path $projectRoot 'data/routes/kerala_inland/README.md'))) -Encoding utf8
    # So has the scenery of the line north of Ernakulam (R73).
    Add-Content -LiteralPath (Join-Path $buildRoot 'MAP-DATA-LICENSE.md') -Value ("`n---`n`n" + [IO.File]::ReadAllText((Join-Path $projectRoot 'data/routes/kerala_north/README.md'))) -Encoding utf8
    # And the five lines of 5 December 2026 (Palakkad, Nilambur, Guruvayur).
    foreach ($root in @('kerala_palakkad', 'kerala_nilambur', 'kerala_guruvayur', 'kerala_chennai')) {
        Add-Content -LiteralPath (Join-Path $buildRoot 'MAP-DATA-LICENSE.md') -Value ("`n---`n`n" + [IO.File]::ReadAllText((Join-Path $projectRoot "data/routes/$root/README.md"))) -Encoding utf8
    }
    # The houses and trees from open data (docs/open-trackside-data.md): CC BY 4.0 asks for the credit.
    Add-Content -LiteralPath (Join-Path $buildRoot 'MAP-DATA-LICENSE.md') -Value ("`n---`n`n" + [IO.File]::ReadAllText((Join-Path $projectRoot 'data/scenery/open_trackside/README.md'))) -Encoding utf8
    Add-Content -LiteralPath (Join-Path $buildRoot 'MAP-DATA-LICENSE.md') -Value ("`n---`n`n" + [IO.File]::ReadAllText((Join-Path $projectRoot 'assets/open_trackside/README.md'))) -Encoding utf8
    Add-Content -LiteralPath (Join-Path $buildRoot 'MAP-DATA-LICENSE.md') -Value ("`n---`n`n" + [IO.File]::ReadAllText((Join-Path $projectRoot 'assets/open_trackside_chennai/README.md'))) -Encoding utf8
    Copy-Item -LiteralPath (Join-Path $projectRoot 'art/scenery/coastal-fidelity') -Destination (Join-Path $buildRoot 'guides') -Recurse -Force
    Copy-Item -LiteralPath (Join-Path $projectRoot 'art/scenery/kerala-variety') -Destination (Join-Path $buildRoot 'guides') -Recurse -Force
    foreach ($guide in @('kerala-coast.md', 'kottayam-line.md', 'kozhikode-line.md', 'passenger-stock.md', 'dispatcher-map.md', 'line-ahead-card.md', 'coach-doors.md', 'station-audit-2026-12-01.md', 'station-fixes-2026-12-01.md', 'r97-release-notes.md', 'round-the-clock-timetable.md', 'real-bridges.md', 'r96-release-notes.md', 'r95-release-notes.md', 'r94-release-notes.md', 'r93-release-notes.md', 'r92-release-notes.md', 'r91-release-notes.md', 'r90-release-notes.md', 'r89-release-notes.md', 'r88-release-notes.md', 'r87-release-notes.md', 'r86-release-notes.md', 'r85-release-notes.md', 'r84-release-notes.md', 'r83-release-notes.md', 'r82-release-notes.md', 'r81-release-notes.md', 'r80-release-notes.md', 'r79-release-notes.md', 'r78-release-notes.md', 'r77-release-notes.md', 'r76-release-notes.md', 'r75-release-notes.md', 'r74-release-notes.md', 'r73-release-notes.md', 'benchmark-2026-11-30.md', 'kerala-station-audit.md', 'kerala-station-browser-audit.md', 'dispatcher-overhaul.md', 'ride-dynamics.md', 'rakes.md', 'coach-detail.md', 'walking.md', 'controllers.md', 'dispatching.md', 'timetables.md', 'services.md', 'lhb.md', 'wap7.md', 'wap7-detail.md', 'stations.md', 'visual-fidelity.md', 'imported-fleet.md', 'track.md', 'body-v2-audio.md', 'enhanced-audio.md')) {
        Copy-Item -LiteralPath (Join-Path $projectRoot "docs/$guide") -Destination (Join-Path $buildRoot "guides/$guide")
    }
    $gitRoot = $projectRoot.Replace("\", "/")
    $revision = & git -c safe.directory=D:/ClaudeWS/train-game -c "safe.directory=$gitRoot" rev-parse --short HEAD
    if ($LASTEXITCODE -ne 0 -or !$revision) { throw "Cannot identify release source revision." }
    $dirty = & git -c safe.directory=D:/ClaudeWS/train-game -c "safe.directory=$gitRoot" status --porcelain --untracked-files=no
    if ($LASTEXITCODE -ne 0) { throw "Cannot verify release source status." }
    @("Build: $BuildName", "Built: $(Get-Date -Format o)", "Godot: 4.7.2 stable; Windows x86-64 release", "Source base: $revision", "Uncommitted tracked changes included: $([bool]$dirty)") |
        Set-Content -LiteralPath (Join-Path $buildRoot 'BUILD.txt') -Encoding utf8
    # The native simulation library, when it has been built on this PC
    # (tools/native/railcore/build.bat). A packaged game that has it uses it
    # (sim/native_core.gd loads it from beside the executable) unless started
    # with --script-core after --, or TRAIN_GAME_NATIVE_CORE=0.
    $nativeNames = @()
    $nativeLibrary = Join-Path $projectRoot '.local/native_bin/railcore.dll'
    if (Test-Path -LiteralPath $nativeLibrary) {
        # Brought up to date with its source first: an incremental build, seconds when nothing changed.
        $nativeBuild = Start-Process -FilePath cmd.exe -ArgumentList '/c', ('"' + [IO.Path]::Combine($PSScriptRoot, 'native', 'railcore', 'build.bat') + '"') -PassThru -NoNewWindow `
            -RedirectStandardOutput (Join-Path $projectRoot '.local/railcore-build.log') -RedirectStandardError (Join-Path $projectRoot '.local/railcore-build.err')
        # Not -Wait: that also waits for the compiler's telemetry helper, which lingers for minutes.
        $null = $nativeBuild.Handle   # keeps the exit code readable after it ends
        $nativeBuild.WaitForExit()
        if ($nativeBuild.ExitCode -ne 0) { throw "The native library did not build: see .local/railcore-build.log." }
        Copy-Item -LiteralPath $nativeLibrary -Destination (Join-Path $buildRoot 'railcore.dll')
        @('[configuration]', 'entry_symbol = "railcore_library_init"', 'compatibility_minimum = "4.7"', '', '[libraries]', 'windows.x86_64 = "railcore.dll"') |
            Set-Content -LiteralPath (Join-Path $buildRoot 'railcore.gdextension') -Encoding ascii
        $nativeNames = @('railcore.dll', 'railcore.gdextension')
        Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'play-with-script-simulation.cmd') -Destination (Join-Path $buildRoot 'Play with script simulation.cmd')
    }
    Add-Content -LiteralPath (Join-Path $buildRoot 'BUILD.txt') -Encoding utf8 -Value "Native simulation library: $(if ($nativeNames.Count) { 'included (used unless started with -- --script-core)' } else { 'not built on this PC; the script simulation runs' })"
    $hashNames = @('TrainGame.exe', 'TrainGame.pck') + $nativeNames + @(Get-ChildItem -LiteralPath (Join-Path $buildRoot 'packs') -File | Sort-Object Name | ForEach-Object { 'packs/' + $_.Name })
    $hashes = foreach ($name in $hashNames) {
        $file = Join-Path $buildRoot $name
        if (-not (Test-Path $file)) { throw "Missing build file: $file" }
        "$(Get-PortableSha256 $file)  $name"
    }
    $hashes | Set-Content -LiteralPath (Join-Path $buildRoot 'SHA256SUMS.txt') -Encoding ascii
    if ($UpdateSequence -gt 0 -or $FullDownloadOnly) {
        & (Join-Path $PSScriptRoot 'updater/build-launcher.ps1')
        foreach ($launcherFile in @('Update and Play.exe', 'UPDATER-README.txt')) {
            Copy-Item -LiteralPath (Join-Path $projectRoot "export/updater/$launcherFile") -Destination (Join-Path $buildRoot $launcherFile) -Force
        }
    }
    if (!$SkipZip) {
        # Stream large packs: Compress-Archive's per-file 2 GiB limit is too low
        # once the prepared railway states are included. ZipFile supports ZIP64.
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $temporaryArchive = $archivePath + '.tmp'
        if (Test-Path -LiteralPath $temporaryArchive) { Remove-Item -LiteralPath $temporaryArchive }
        [IO.Compression.ZipFile]::CreateFromDirectory($buildRoot, $temporaryArchive, [IO.Compression.CompressionLevel]::Optimal, $true)
        Move-Item -LiteralPath $temporaryArchive -Destination $archivePath -Force
        "$(Get-PortableSha256 $archivePath)  $BuildName.zip" |
            Set-Content -LiteralPath ($archivePath + '.sha256') -Encoding ascii
        Get-Item $archivePath | Select-Object FullName, Length
    }
    if ($UpdateSequence -gt 0) {
        $publishArgs = @("--build=$BuildName", "--sequence=$UpdateSequence")
        if ($SkipZip) { $publishArgs += '--no-archive' }
        & node.exe (Join-Path $PSScriptRoot 'updater/publish.mjs') @publishArgs
        if ($LASTEXITCODE -ne 0) { throw 'Incremental publication failed; previous release remains available.' }
    }
    # Publish the download choice last, after all advertised files are complete.
    # Local builds never change what the LAN share advertises.
    if ($Publish -or $FullDownloadOnly) {
        $releasePolicy = Join-Path $projectRoot 'export/download-release.json'
        $policyJson = @{format=1;build=$BuildName;incremental=($UpdateSequence -gt 0 -and !$FullDownloadOnly);updaterVersion=4} | ConvertTo-Json
        [IO.File]::WriteAllText(($releasePolicy + '.tmp'), $policyJson, [Text.UTF8Encoding]::new($false))
        Move-Item -LiteralPath ($releasePolicy + '.tmp') -Destination $releasePolicy -Force
    } else {
        Write-Output "Local build ready: $(Join-Path $buildRoot 'TrainGame.exe')"
    }
} finally {
    Pop-Location
}
