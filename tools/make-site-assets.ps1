# Draws the share picture (og.jpg) and the small icons for the website into site\. Run from anywhere:
#   powershell -ExecutionPolicy Bypass -File tools\make-site-assets.ps1
# The screenshots and wallpaper pictures on the site come from the app itself (see docs\WEBSITE.md); this only draws what the app cannot.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$root = Split-Path $PSScriptRoot -Parent
$site = Join-Path $root 'site'
[void][IO.Directory]::CreateDirectory($site)

function New-Canvas([int]$w, [int]$h) {
    $bmp = New-Object Drawing.Bitmap $w, $h
    $g = [Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = 'AntiAlias'; $g.InterpolationMode = 'HighQualityBicubic'; $g.TextRenderingHint = 'AntiAliasGridFit'; $g.PixelOffsetMode = 'HighQuality'
    @{ Bmp = $bmp; G = $g }
}
function Get-RoundRect([float]$x, [float]$y, [float]$w, [float]$h, [float]$r) {
    $p = New-Object Drawing.Drawing2D.GraphicsPath
    $d = $r * 2
    $p.AddArc($x, $y, $d, $d, 180, 90); $p.AddArc($x + $w - $d, $y, $d, $d, 270, 90)
    $p.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0, 90); $p.AddArc($x, $y + $h - $d, $d, $d, 90, 90); $p.CloseFigure(); $p
}
# the app mark: a dark rounded square with three sliders
function Draw-Mark($g, [float]$x, [float]$y, [float]$s) {
    $path = Get-RoundRect $x $y $s $s ($s * 0.24)
    $fill = New-Object Drawing.Drawing2D.LinearGradientBrush (New-Object Drawing.PointF $x, $y), (New-Object Drawing.PointF $x, ($y + $s)), ([Drawing.Color]::FromArgb(255, 34, 34, 38)), ([Drawing.Color]::FromArgb(255, 12, 12, 14))
    $g.FillPath($fill, $path)
    $pen = New-Object Drawing.Pen ([Drawing.Color]::FromArgb(70, 255, 255, 255)), ([Math]::Max(1, $s / 64)); $g.DrawPath($pen, $path)
    $lw = [Math]::Max(2, $s * 0.045)
    $line = New-Object Drawing.Pen ([Drawing.Color]::FromArgb(255, 245, 245, 247)), $lw; $line.StartCap = 'Round'; $line.EndCap = 'Round'
    $knob = New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb(255, 245, 245, 247)); $hole = New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb(255, 20, 20, 23))
    $rows = @(@(0.32, 0.36), @(0.50, 0.64), @(0.68, 0.46))
    foreach ($r in $rows) {
        $yy = $y + $s * $r[0]; $x1 = $x + $s * 0.22; $x2 = $x + $s * 0.78; $kx = $x + $s * $r[1]
        $g.DrawLine($line, $x1, $yy, $x2, $yy)
        $kr = $s * 0.075
        $g.FillEllipse($hole, $kx - $kr - $lw, $yy - $kr - $lw, ($kr + $lw) * 2, ($kr + $lw) * 2)
        $g.FillEllipse($knob, $kx - $kr, $yy - $kr, $kr * 2, $kr * 2)
    }
}
# text with space between the letters
function Draw-Spaced($g, [string]$text, $font, $brush, [float]$cx, [float]$y, [float]$spacing) {
    $fmt = [Drawing.StringFormat]::GenericTypographic
    # a space measures as zero width with GenericTypographic, so give it a width of its own
    $measure = { param($ch) if ($ch -eq ' ') { $font.Size * 0.34 } else { $g.MeasureString([string]$ch, $font, 1000, $fmt).Width } }
    $w = 0; foreach ($ch in $text.ToCharArray()) { $w += (& $measure $ch) + $spacing }; $w -= $spacing
    $x = $cx - $w / 2
    foreach ($ch in $text.ToCharArray()) { if ($ch -ne ' ') { $g.DrawString([string]$ch, $font, $brush, $x, $y, $fmt) }; $x += (& $measure $ch) + $spacing }
}

# ---- icons
foreach ($spec in @(@('apple-touch-icon.png', 180), @('favicon-32.png', 32), @('icon-512.png', 512))) {
    $c = New-Canvas $spec[1] $spec[1]; $c.G.Clear([Drawing.Color]::Transparent)
    Draw-Mark $c.G 0 0 $spec[1]
    $c.Bmp.Save((Join-Path $site $spec[0]), [Drawing.Imaging.ImageFormat]::Png); $c.G.Dispose(); $c.Bmp.Dispose()
}

# ---- share picture, 1200x630
$c = New-Canvas 1200 630; $g = $c.G
$g.Clear([Drawing.Color]::FromArgb(255, 8, 8, 10))
$bgSrc = Join-Path $root 'assets\wall-flow-midnight.png'
if (Test-Path $bgSrc) {
    $bg = [Drawing.Image]::FromFile($bgSrc)
    $g.DrawImage($bg, 0, 0, 1200, 675); $bg.Dispose()
}
$shade = New-Object Drawing.Drawing2D.LinearGradientBrush (New-Object Drawing.Point 0, 0), (New-Object Drawing.Point 0, 630), ([Drawing.Color]::FromArgb(120, 8, 8, 10)), ([Drawing.Color]::FromArgb(235, 8, 8, 10))
$g.FillRectangle($shade, 0, 0, 1200, 630)
Draw-Mark $g 552 96 96
$white = [Drawing.Brushes]::White
$muted = New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb(255, 170, 170, 180))
$f1 = New-Object Drawing.Font 'Segoe UI Light', 66, ([Drawing.FontStyle]::Regular), ([Drawing.GraphicsUnit]::Pixel)
$f2 = New-Object Drawing.Font 'Segoe UI', 30, ([Drawing.FontStyle]::Regular), ([Drawing.GraphicsUnit]::Pixel)
$f3 = New-Object Drawing.Font 'Segoe UI Semibold', 19, ([Drawing.FontStyle]::Regular), ([Drawing.GraphicsUnit]::Pixel)
Draw-Spaced $g 'DESK STUDIO' $f1 $white 600 232 14
$fmt = New-Object Drawing.StringFormat; $fmt.Alignment = 'Center'
$g.DrawString('Make Windows yours.', $f2, $muted, (New-Object Drawing.RectangleF 0, 342, 1200, 50), $fmt)
Draw-Spaced $g 'WIDGETS   -   LIVE WALLPAPER   -   ICONS   -   TASKBAR   -   DOCK' $f3 $muted 600 520 3
$g.DrawString('Free and open source', $f3, $white, (New-Object Drawing.RectangleF 0, 560, 1200, 30), $fmt)
$enc = [Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { $_.MimeType -eq 'image/jpeg' }
$ep = New-Object Drawing.Imaging.EncoderParameters 1; $ep.Param[0] = New-Object Drawing.Imaging.EncoderParameter ([Drawing.Imaging.Encoder]::Quality), 90L
$c.Bmp.Save((Join-Path $site 'og.jpg'), $enc, $ep); $g.Dispose(); $c.Bmp.Dispose()
'site assets written'
