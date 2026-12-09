# Contact sheets of a weather story (tools/weather_story.gd): one sheet per view, the pictures in
# time order, four across, each with its label, clock and the weather at the camera under it
# (rain shown / the field's rain; wetness and standing water shown / the field's history; the
# ground map's r g b a once it exists).
#   powershell -NoProfile -ExecutionPolicy Bypass -File tools/weather_story_sheet.ps1 -Story <folder with frames.json> [-Out <folder>] [-Tile 640] [-Columns 4]
param(
    [Parameter(Mandatory = $true)][string]$Story,
    [string]$Out = '',
    [int]$Tile = 640,
    [int]$Columns = 4
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$index = Get-Content -Raw (Join-Path $Story 'frames.json') | ConvertFrom-Json
if ($Out -eq '') { $Out = Join-Path (Split-Path -Parent $Story) 'sheets' }
New-Item -ItemType Directory -Force $Out | Out-Null
$frames = @($index.frames)
$tw = $Tile; $th = [int]($Tile * 9 / 16); $cap = 46; $hh = 44; $pad = 4
$rows = [math]::Ceiling($frames.Count / $Columns)
$font = New-Object System.Drawing.Font('Segoe UI', 11, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
$small = New-Object System.Drawing.Font('Consolas', 11, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)
$big = New-Object System.Drawing.Font('Segoe UI', 17, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
$white = [System.Drawing.Brushes]::White
$grey = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(190, 190, 196))
$gold = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(245, 200, 60))
# The views the pictures were taken in (a standing film keeps several in each frame).
$views = @($frames[0].shots | ForEach-Object { $_.view })
if ($views.Count -eq 0) { $views = @($index.views) }
foreach ($view in $views) {
    $W = $Columns * ($tw + $pad) + $pad; $H = $hh + $rows * ($th + $cap + $pad) + $pad
    $sheet = New-Object System.Drawing.Bitmap $W, $H
    $g = [System.Drawing.Graphics]::FromImage($sheet)
    $g.Clear([System.Drawing.Color]::FromArgb(22, 22, 25))
    $g.InterpolationMode = 'HighQualityBicubic'
    $g.TextRenderingHint = 'ClearTypeGridFit'
    $title = "$($index.place) - $($index.when) - view '$view' - $($index.preset) seed $($index.seed) - commit $($index.commit) - taken $($index.taken)"
    $g.DrawString($title, $big, $white, 8, 10)
    for ($i = 0; $i -lt $frames.Count; $i++) {
        $f = $frames[$i]
        $shot = @($f.shots | Where-Object { $_.view -eq $view })[0]
        $x = $pad + ($i % $Columns) * ($tw + $pad); $y = $hh + [math]::Floor($i / $Columns) * ($th + $cap + $pad)
        if ($shot -and (Test-Path $shot.file)) {
            $img = [System.Drawing.Image]::FromFile($shot.file)
            $g.DrawImage($img, $x, $y, $tw, $th)
            $img.Dispose()
        }
        $line1 = "$($f.label)  $($f.time)   $($f.level)"
        $g.DrawString($line1, $font, $gold, $x + 2, $y + $th + 2)
        $line2 = ('rain {0:0.00}/{1:0.00}  1h {2:0.00}  wet {3:0.00}/{4:0.00}  pud {5:0.00}/{6:0.00}  dark {7:0.00}' -f $f.rain, $f.field_rain, $f.rain_1h, $f.wetness, $f.field_wet, $f.puddles, $f.field_puddles, $f.darkness)
        $g.DrawString($line2, $small, $grey, $x + 2, $y + $th + 17)
        if ($f.ground) { $g.DrawString(('map wet {0:0.00} soil {1:0.00} water {2:0.00} rain {3:0.00}' -f $f.ground[0], $f.ground[1], $f.ground[2], $f.ground[3]), $small, $grey, $x + 2, $y + $th + 30) }
    }
    $file = Join-Path $Out ("{0}-{1}-{2}.png" -f $index.place, $index.when, $view)
    if ($index.PSObject.Properties.Name -contains "speed") { $file = Join-Path $Out ("{0}-film-{1}.png" -f $index.place, $view) }
    $sheet.Save($file, [System.Drawing.Imaging.ImageFormat]::Png)
    $g.Dispose(); $sheet.Dispose()
    Write-Host "SHEET $file"
}
