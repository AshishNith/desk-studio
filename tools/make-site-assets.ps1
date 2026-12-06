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

# ---- share picture, 1200x630 (light, like the website)
$c = New-Canvas 1200 630; $g = $c.G
$g.Clear([Drawing.Color]::FromArgb(255, 238, 241, 244))
# two soft colour washes
foreach ($w in @(@(980, 120, 520, 120, 106, 76, 255), @(160, 520, 520, 110, 70, 170, 255))) {
    $path = New-Object Drawing.Drawing2D.GraphicsPath; $path.AddEllipse($w[0] - $w[2] / 2, $w[1] - $w[2] / 2, $w[2], $w[2])
    $pb = New-Object Drawing.Drawing2D.PathGradientBrush $path
    $pb.CenterColor = [Drawing.Color]::FromArgb($w[3], $w[4], $w[5], $w[6]); $pb.SurroundColors = @([Drawing.Color]::FromArgb(0, $w[4], $w[5], $w[6]))
    $g.FillPath($pb, $path)
}
# white card
$card = Get-RoundRect 60 60 1080 510 44
$g.FillPath([Drawing.Brushes]::White, $card)
$g.DrawPath((New-Object Drawing.Pen ([Drawing.Color]::FromArgb(30, 15, 23, 42)), 2), $card)
Draw-Mark $g 552 112 96
$ink = New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb(255, 11, 12, 16))
$accent = New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb(255, 106, 76, 255))
$muted = New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb(255, 93, 100, 114))
$f1 = New-Object Drawing.Font 'Segoe UI Semibold', 84, ([Drawing.FontStyle]::Regular), ([Drawing.GraphicsUnit]::Pixel)
$f2 = New-Object Drawing.Font 'Segoe UI', 30, ([Drawing.FontStyle]::Regular), ([Drawing.GraphicsUnit]::Pixel)
$f3 = New-Object Drawing.Font 'Segoe UI Semibold', 19, ([Drawing.FontStyle]::Regular), ([Drawing.GraphicsUnit]::Pixel)
$fmt = New-Object Drawing.StringFormat; $fmt.Alignment = 'Center'
$g.DrawString('Desk Studio', $f1, $ink, (New-Object Drawing.RectangleF 0, 232, 1200, 110), $fmt)
$g.DrawString('Make Windows yours.', $f2, $accent, (New-Object Drawing.RectangleF 0, 350, 1200, 50), $fmt)
Draw-Spaced $g 'WIDGETS   -   LIVE WALLPAPER   -   ICONS   -   TASKBAR   -   DOCK' $f3 $muted 600 450 3
$g.DrawString('Free and open source', $f3, $ink, (New-Object Drawing.RectangleF 0, 500, 1200, 30), $fmt)
$enc = [Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { $_.MimeType -eq 'image/jpeg' }
$ep = New-Object Drawing.Imaging.EncoderParameters 1; $ep.Param[0] = New-Object Drawing.Imaging.EncoderParameter ([Drawing.Imaging.Encoder]::Quality), 90L
$c.Bmp.Save((Join-Path $site 'og.jpg'), $enc, $ep); $g.Dispose(); $c.Bmp.Dispose()
'site assets written'
