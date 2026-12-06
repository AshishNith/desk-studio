# Draws the app's own pictures into assets\ (used by build.ps1; safe to run any time, changes nothing else):
#   app.ico             the program icon (16 to 256 pixels)
#   app-mark.png        the mark shown in the app window (256 px)
#   app-mark-white.png  the white mark for the top bar when you have not picked a logo
#   wall-*.png          small pictures of the wallpaper scenes for the Wallpaper page
param([switch]$NoWallpapers)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationCore, PresentationFramework, WindowsBase, System.Drawing
$root = Split-Path $PSScriptRoot -Parent
$assets = Join-Path $root 'assets'
[void][IO.Directory]::CreateDirectory($assets)

function New-Brush([string]$hex) { $b = New-Object Windows.Media.SolidColorBrush ([Windows.Media.ColorConverter]::ConvertFromString($hex)); $b.Freeze(); $b }
# the mark: three slider lines with knobs at different places ("tune your desktop")
function Draw-Mark($dc, [double]$s, [bool]$tile, [string]$ink) {
    if ($tile) {
        $g = New-Object Windows.Media.LinearGradientBrush; $g.StartPoint = '0,0'; $g.EndPoint = '0,1'
        $g.GradientStops.Add((New-Object Windows.Media.GradientStop ([Windows.Media.ColorConverter]::ConvertFromString('#FF2E2E33')), 0))
        $g.GradientStops.Add((New-Object Windows.Media.GradientStop ([Windows.Media.ColorConverter]::ConvertFromString('#FF0E0E10')), 1))
        $pen = New-Object Windows.Media.Pen (New-Brush '#30FFFFFF'), ([Math]::Max(1, $s / 128))
        $r = $s * 0.225
        $dc.DrawRoundedRectangle($g, $pen, (New-Object Windows.Rect ($s * 0.02), ($s * 0.02), ($s * 0.96), ($s * 0.96)), $r, $r)
    }
    $line = New-Object Windows.Media.Pen (New-Brush $ink), ($s * 0.062); $line.StartLineCap = 'Round'; $line.EndLineCap = 'Round'
    $pad = $(if ($tile) { $s * 0.25 } else { $s * 0.12 })
    $x0 = $pad; $x1 = $s - $pad
    $ys = @(0.32, 0.5, 0.68); $knob = @(0.66, 0.30, 0.54)
    if (-not $tile) { $ys = @(0.22, 0.5, 0.78) }
    for ($i = 0; $i -lt 3; $i++) {
        $y = $s * $ys[$i]; $kx = $x0 + ($x1 - $x0) * $knob[$i]
        $dc.DrawLine($line, (New-Object Windows.Point $x0, $y), (New-Object Windows.Point $x1, $y))
        $kr = $s * $(if ($tile) { 0.075 } else { 0.1 })
        $bg = $(if ($tile) { New-Brush '#FF1A1A1E' } else { [Windows.Media.Brushes]::Transparent })
        $ring = New-Object Windows.Media.Pen (New-Brush $ink), ($s * 0.05)
        if ($tile) { $dc.DrawEllipse($bg, $ring, (New-Object Windows.Point $kx, $y), $kr, $kr) }
        else { $dc.DrawEllipse((New-Brush $ink), $null, (New-Object Windows.Point $kx, $y), $kr, $kr) }
    }
}
function Render-Png([int]$size, [bool]$tile, [string]$ink) {
    $dv = New-Object Windows.Media.DrawingVisual
    $dc = $dv.RenderOpen(); Draw-Mark $dc $size $tile $ink; $dc.Close()
    $rtb = New-Object Windows.Media.Imaging.RenderTargetBitmap $size, $size, 96, 96, ([Windows.Media.PixelFormats]::Pbgra32)
    $rtb.Render($dv)
    $enc = New-Object Windows.Media.Imaging.PngBitmapEncoder; $enc.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($rtb))
    $ms = New-Object IO.MemoryStream; $enc.Save($ms); $ms.ToArray()
}
[IO.File]::WriteAllBytes((Join-Path $assets 'app-mark.png'), (Render-Png 256 $true '#FFF5F5F7'))
[IO.File]::WriteAllBytes((Join-Path $assets 'app-mark-white.png'), (Render-Png 64 $false '#FFFFFFFF'))
# icon file: PNG frames inside an .ico container
$sizes = 16, 20, 24, 32, 40, 48, 64, 128, 256
$frames = @($sizes | ForEach-Object { , (Render-Png $_ $true '#FFF5F5F7') })
$ms = New-Object IO.MemoryStream; $bw = New-Object IO.BinaryWriter $ms
$bw.Write([uint16]0); $bw.Write([uint16]1); $bw.Write([uint16]$sizes.Count)
$offset = 6 + 16 * $sizes.Count
for ($i = 0; $i -lt $sizes.Count; $i++) {
    $sz = $sizes[$i]; $b = $(if ($sz -ge 256) { 0 } else { $sz })
    $bw.Write([byte]$b); $bw.Write([byte]$b); $bw.Write([byte]0); $bw.Write([byte]0)
    $bw.Write([uint16]1); $bw.Write([uint16]32); $bw.Write([uint32]$frames[$i].Length); $bw.Write([uint32]$offset)
    $offset += $frames[$i].Length
}
foreach ($f in $frames) { $bw.Write([byte[]]$f) }
$bw.Flush(); [IO.File]::WriteAllBytes((Join-Path $assets 'app.ico'), $ms.ToArray())
'app icon written'

if (-not $NoWallpapers) {
    # small pictures of the scenes (drawn by the wallpaper program itself, then shrunk)
    $tmp = Join-Path $env:TEMP 'desk-studio-thumbs'; [void][IO.Directory]::CreateDirectory($tmp)
    $ps = Join-Path ([Environment]::SystemDirectory) 'WindowsPowerShell\v1.0\powershell.exe'
    $wp = Join-Path $root 'desk-wallpaper.ps1'
    $jobs = New-Object Collections.ArrayList; [void]$jobs.Add(@('nightcamp', '-Scene NightCamp'))
    foreach ($p in 'Midnight', 'Ocean', 'Sunset', 'Aurora', 'Mono') { [void]$jobs.Add(@(('flow-' + $p.ToLower()), "-Scene Flow -Palette $p")) }
    foreach ($j in $jobs) {
        $big = Join-Path $tmp ($j[0] + '.png')
        & $ps -NoProfile -ExecutionPolicy Bypass -Command "& '$wp' -Snapshot $($j[1]) -SnapshotPath '$big'" | Out-Null
        $src = [Drawing.Image]::FromFile($big)
        $dst = New-Object Drawing.Bitmap 480, 270
        $g = [Drawing.Graphics]::FromImage($dst); $g.InterpolationMode = 'HighQualityBicubic'; $g.DrawImage($src, 0, 0, 480, 270)
        $g.Dispose(); $src.Dispose()
        $dst.Save((Join-Path $assets ('wall-' + $j[0] + '.png')), [Drawing.Imaging.ImageFormat]::Png); $dst.Dispose()
        Remove-Item $big -Force
    }
    'wallpaper pictures written'
}
