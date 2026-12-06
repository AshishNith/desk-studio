# Jarvis HUD look for the widgets (dot-sourced by desk-widgets.ps1 unless settings.json says Theme = 'Glass').
# It only changes how things are drawn: colours, font, card frames (cut corners, brackets, scan lines), segmented bars,
# a gauge version of the This PC card and a radar on the Weather card. The Windows blur behind the cards stays.
Add-Type -TypeDefinition @"
using System; using System.Runtime.InteropServices;
public static class JW {
    [StructLayout(LayoutKind.Sequential)] public struct PT { public int X, Y; }
    [DllImport("gdi32.dll")] static extern IntPtr CreatePolygonRgn(PT[] p, int n, int mode);
    [DllImport("user32.dll")] static extern int SetWindowRgn(IntPtr h, IntPtr rgn, bool redraw);
    static PT P(int x, int y) { PT p; p.X = x; p.Y = y; return p; }
    // window shape with the top-left and bottom-right corners cut off, in real pixels
    public static void Chamfer(IntPtr h, int w, int hh, int c) {
        PT[] pts = new PT[] { P(c, 0), P(w + 1, 0), P(w + 1, hh - c), P(w - c, hh + 1), P(0, hh + 1), P(0, c) };
        SetWindowRgn(h, CreatePolygonRgn(pts, pts.Length, 2), true);
    }
}
"@

# ---------------------------------------------------------------- palette and font
$white = New-Brush '#FFE6FBFF'; $dim = New-Brush '#CC9BE3F0'; $faint = New-Brush '#8A74C8D8'; $track = New-Brush '#2400E5FF'
$cyan = New-Brush '#FF00E5FF'; $cyanSoft = New-Brush '#3300E5FF'; $orange = New-Brush '#FFFFB020'
$accent2 = New-Brush '#FFFFB020'; $todayBg = New-Brush '#FF007C92'
$barBlue   = New-Grad @('#FF00A9CC', '#FF8CF6FF') @(0, 1) 0 0 1 0
$barPurple = New-Grad @('#FFFFB020', '#FFFF5E2E') @(0, 1) 0 0 1 0
$cardBg    = New-Grad @('#B8072131', '#A6040F1A', '#BC020A12') @(0, 0.55, 1) 0 0 1 1
$cardEdge  = New-Grad @('#E600E5FF', '#4000E5FF', '#B000E5FF') @(0, 0.5, 1) 0 0 1 1
$font = New-Object Windows.Media.FontFamily 'Bahnschrift, Segoe UI Variable Display, Segoe UI'

# ---------------------------------------------------------------- the card frame
$script:hudCut = 15.0
$script:hudCache = @{}
function Format-Num([double]$v) { $v.ToString('0.##', [Globalization.CultureInfo]::InvariantCulture) }
function Add-HudShape($group, [string]$data, $fill, [string]$stroke, [double]$thick) {
    $gd = New-Object Windows.Media.GeometryDrawing
    $gd.Geometry = [Windows.Media.Geometry]::Parse($data); $gd.Brush = $fill
    if ($stroke) { $gd.Pen = New-Object Windows.Media.Pen -ArgumentList (New-Brush $stroke), $thick }
    [void]$group.Children.Add($gd)
}
function New-HudBackground([double]$wd, [double]$ht) {
    $key = "$wd x $ht"
    if ($script:hudCache.ContainsKey($key)) { return $script:hudCache[$key] }
    $c = $script:hudCut
    $n = { param($v) Format-Num $v }
    $shape = "M $(& $n $c),0 L $(& $n $wd),0 L $(& $n $wd),$(& $n ($ht - $c)) L $(& $n ($wd - $c)),$(& $n $ht) L 0,$(& $n $ht) L 0,$(& $n $c) Z"
    $g = New-Object Windows.Media.DrawingGroup
    Add-HudShape $g $shape $cardBg '' 0
    $glow = New-Object Windows.Media.RadialGradientBrush
    $glow.Center = New-Object Windows.Point -ArgumentList 0.15, 0.05; $glow.GradientOrigin = $glow.Center; $glow.RadiusX = 0.9; $glow.RadiusY = 0.9
    [void]$glow.GradientStops.Add((New-Object Windows.Media.GradientStop -ArgumentList ([Windows.Media.ColorConverter]::ConvertFromString('#2E00E5FF')), 0.0))
    [void]$glow.GradientStops.Add((New-Object Windows.Media.GradientStop -ArgumentList ([Windows.Media.ColorConverter]::ConvertFromString('#0000E5FF')), 1.0))
    Add-HudShape $g $shape $glow '' 0
    # scan lines
    $lines = New-Object Text.StringBuilder
    for ($y = 4.5; $y -lt $ht - 2; $y += 4) {
        $x0 = $(if ($y -lt $c) { $c - $y + 1 } else { 1 }); $x1 = $(if ($y -gt $ht - $c) { $wd - ($y - ($ht - $c)) - 1 } else { $wd - 1 })
        [void]$lines.Append("M $(& $n $x0),$(& $n $y) L $(& $n $x1),$(& $n $y) ")
    }
    Add-HudShape $g $lines.ToString() $null '#0D7DF9FF' 1
    # thin outline, bright cut corners, brackets and tick marks
    $in = "M $(& $n $c),0.7 L $(& $n ($wd - 0.7)),0.7 L $(& $n ($wd - 0.7)),$(& $n ($ht - $c)) L $(& $n ($wd - $c)),$(& $n ($ht - 0.7)) L 0.7,$(& $n ($ht - 0.7)) L 0.7,$(& $n $c) Z"
    Add-HudShape $g $in $null '#5C00E5FF' 1
    Add-HudShape $g "M 1,$(& $n ($c + 12)) L 1,$(& $n $c) L $(& $n $c),1 L $(& $n ($c + 12)),1" $null '#FF00E5FF' 2
    Add-HudShape $g "M $(& $n ($wd - 1)),$(& $n ($ht - $c - 12)) L $(& $n ($wd - 1)),$(& $n ($ht - $c)) L $(& $n ($wd - $c)),$(& $n ($ht - 1)) L $(& $n ($wd - $c - 12)),$(& $n ($ht - 1))" $null '#FF00E5FF' 2
    Add-HudShape $g "M $(& $n ($wd - 18)),1 L $(& $n ($wd - 1)),1 L $(& $n ($wd - 1)),18" $null '#FF00E5FF' 2
    Add-HudShape $g "M 18,$(& $n ($ht - 1)) L 1,$(& $n ($ht - 1)) L 1,$(& $n ($ht - 18))" $null '#FF00E5FF' 2
    Add-HudShape $g "M $(& $n ($c + 24)),1.5 L $(& $n ($c + 66)),1.5" $null '#FF8CF6FF' 3
    Add-HudShape $g "M $(& $n ($c + 72)),1.5 L $(& $n ($c + 76)),1.5 M $(& $n ($c + 81)),1.5 L $(& $n ($c + 85)),1.5 M $(& $n ($c + 90)),1.5 L $(& $n ($c + 94)),1.5" $null '#9900E5FF' 3
    Add-HudShape $g "M 28,$(& $n ($ht - 2)) L 32,$(& $n ($ht - 6)) M 36,$(& $n ($ht - 2)) L 40,$(& $n ($ht - 6)) M 44,$(& $n ($ht - 2)) L 48,$(& $n ($ht - 6)) M 52,$(& $n ($ht - 2)) L 56,$(& $n ($ht - 6))" $null '#7700E5FF' 1.4
    $b = New-Object Windows.Media.DrawingBrush -ArgumentList $g
    $b.ViewboxUnits = 'Absolute'; $b.Viewbox = New-Object Windows.Rect -ArgumentList 0, 0, $wd, $ht
    $b.Freeze()
    $script:hudCache[$key] = $b
    $b
}
function New-Card([double]$w, [double]$h, [double]$pad) {
    $b = New-Object Windows.Controls.Border
    $b.Width = $w; $b.Height = $h
    $b.Background = New-HudBackground $w $h
    $b.Padding = New-Object Windows.Thickness -ArgumentList $pad
    $b
}
function Set-CardShape([IntPtr]$h, $d, [double]$sc) {
    if ($d.Bar) { [DW]::RoundShape($h, [int][Math]::Round($d.W * $sc), [int][Math]::Round($d.H * $sc), 0) }
    else { [JW]::Chamfer($h, [int][Math]::Round($d.W * $sc), [int][Math]::Round($d.H * $sc), [int][Math]::Round($script:hudCut * $sc)) }
}

# ---------------------------------------------------------------- segmented bars and cyan headings
$segTile = New-Object Windows.Media.GeometryDrawing
$segTile.Brush = [Windows.Media.Brushes]::Black; $segTile.Geometry = [Windows.Media.Geometry]::Parse('M0,0 L4,0 L4,20 L0,20 Z')
$script:segMask = New-Object Windows.Media.DrawingBrush -ArgumentList $segTile
$script:segMask.TileMode = 'Tile'; $script:segMask.ViewportUnits = 'Absolute'; $script:segMask.ViewboxUnits = 'Absolute'
$script:segMask.Viewport = New-Object Windows.Rect -ArgumentList 0, 0, 6, 20; $script:segMask.Viewbox = New-Object Windows.Rect -ArgumentList 0, 0, 6, 20
$script:segMask.Freeze()
function New-Bar([double]$h) {
    $g = New-Object Windows.Controls.Grid; $g.Height = $h; $g.OpacityMask = $script:segMask
    $c1 = New-Object Windows.Controls.ColumnDefinition; $c2 = New-Object Windows.Controls.ColumnDefinition
    [void]$g.ColumnDefinitions.Add($c1); [void]$g.ColumnDefinitions.Add($c2)
    $t = New-Object Windows.Controls.Border; $t.Background = New-Brush '#3300E5FF'
    [Windows.Controls.Grid]::SetColumnSpan($t, 2)
    $f = New-Object Windows.Controls.Border
    [Windows.Controls.Grid]::SetColumn($f, 0)
    [void]$g.Children.Add($t); [void]$g.Children.Add($f)
    [pscustomobject]@{ Root = $g; C1 = $c1; C2 = $c2; Fill = $f }
}
function New-IconText([string]$icon, [string]$text, [double]$size, $textBrush, [string]$weight) {
    $sp = New-Object Windows.Controls.StackPanel; $sp.Orientation = 'Horizontal'
    $ic = New-Icon $icon ($size + 3) $cyan; $ic.VerticalAlignment = 'Center'; $ic.Margin = New-Object Windows.Thickness -ArgumentList 0, 0, 8, 0
    $tx = New-Text $text $size $(if ($weight -eq 'Bold') { $cyan } else { $textBrush }) $weight; $tx.VerticalAlignment = 'Center'
    [void]$sp.Children.Add($ic); [void]$sp.Children.Add($tx)
    [pscustomobject]@{ Root = $sp; Text = $tx }
}

# ---------------------------------------------------------------- This PC as two reactor gauges
function Get-HudArc([double]$cx, [double]$cy, [double]$r, [double]$frac) {
    $frac = [Math]::Max(0.001, [Math]::Min(0.999, $frac)); $a = $frac * 2 * [Math]::PI
    $x = $cx + $r * [Math]::Sin($a); $y = $cy - $r * [Math]::Cos($a)
    [Windows.Media.Geometry]::Parse("M $(Format-Num $cx),$(Format-Num ($cy - $r)) A $(Format-Num $r),$(Format-Num $r) 0 $(if ($frac -gt 0.5) { 1 } else { 0 }) 1 $(Format-Num $x),$(Format-Num $y)")
}
function Add-Ring($canvas, [double]$size, [double]$at, $stroke, [double]$thick, [double[]]$dash = $null) {
    $e = New-Object Windows.Shapes.Ellipse; $e.Width = $size; $e.Height = $size; $e.Stroke = $stroke; $e.StrokeThickness = $thick
    if ($dash) { $e.StrokeDashArray = New-Object Windows.Media.DoubleCollection (, $dash) }
    [Windows.Controls.Canvas]::SetLeft($e, $at); [Windows.Controls.Canvas]::SetTop($e, $at); [void]$canvas.Children.Add($e)
}
function New-Gauge([string]$label) {
    $cv = New-Object Windows.Controls.Canvas; $cv.Width = 108; $cv.Height = 108
    Add-Ring $cv 108 0 (New-Brush '#7700E5FF') 3 @(0.35, 1.25)
    Add-Ring $cv 92 8 $track 8
    Add-Ring $cv 70 19 (New-Brush '#6600E5FF') 1
    Add-Ring $cv 62 23 (New-Brush '#3300E5FF') 3 @(4, 2)
    $arc = New-Object Windows.Shapes.Path; $arc.Stroke = $barBlue; $arc.StrokeThickness = 8
    $arc.Data = Get-HudArc 54 54 42 0.001
    [void]$cv.Children.Add($arc)
    $val = New-Text '0%' 21 $white 'Normal'; $val.HorizontalAlignment = 'Center'
    $cap = New-Text $label 9 $cyan 'SemiBold'; $cap.HorizontalAlignment = 'Center'
    $mid = New-Object Windows.Controls.StackPanel; $mid.VerticalAlignment = 'Center'; $mid.HorizontalAlignment = 'Center'
    [void]$mid.Children.Add($val); [void]$mid.Children.Add($cap)
    $g = New-Object Windows.Controls.Grid; $g.Width = 108; $g.Height = 108
    [void]$g.Children.Add($cv); [void]$g.Children.Add($mid)
    [pscustomobject]@{ Root = $g; Arc = $arc; Val = $val }
}
function New-Readout([string]$label, $into) {
    $l = New-Text $label 9 $cyan 'SemiBold'; Margin-Top $l 5
    $v = New-Text '' 11.5 $white 'Normal'
    [void]$into.Children.Add($l); [void]$into.Children.Add($v)
    $v
}
function Build-Stats {
    $card = New-Card 416 190 16
    $root = New-Object Windows.Controls.StackPanel
    $title = New-IconText 'Monitor' 'SYSTEM CORE' 12 $cyan 'Bold'
    $pc = New-Text $env:COMPUTERNAME 11 $dim 'Normal'; $pc.HorizontalAlignment = 'Right'; $pc.VerticalAlignment = 'Center'
    $head = New-Object Windows.Controls.Grid; $head.Margin = New-Object Windows.Thickness -ArgumentList 6, 0, 6, 0
    [void]$head.Children.Add($title.Root); [void]$head.Children.Add($pc)
    $body = New-Object Windows.Controls.StackPanel; $body.Orientation = 'Horizontal'; Margin-Top $body 14
    $cpu = New-Gauge 'CPU'; $mem = New-Gauge 'MEMORY'
    $mem.Root.Margin = New-Object Windows.Thickness -ArgumentList 12, 0, 16, 0
    $info = New-Object Windows.Controls.StackPanel; $info.Width = 140; $info.VerticalAlignment = 'Center'
    $proc = New-Readout 'PROCESSOR' $info; $proc.Text = $cpuName
    $memText = New-Readout 'MEMORY IN USE' $info
    $upText = New-Readout 'UPTIME' $info
    $batText = New-Readout 'POWER' $info
    foreach ($e in $cpu.Root, $mem.Root, $info) { [void]$body.Children.Add($e) }
    [void]$root.Children.Add($head); [void]$root.Children.Add($body)
    $card.Child = $root
    $ui.Stats = @{ Cpu = $cpu; Mem = $mem; MemText = $memText; Up = $upText; Bat = $batText }
    $card
}
function Update-Stats {
    $k = $ui.Stats
    $c = [DW]::Cpu() / 100
    $k.Cpu.Val.Text = ('{0:0}%' -f ($c * 100)); $k.Cpu.Arc.Data = Get-HudArc 54 54 42 $c; $k.Cpu.Arc.Stroke = Level-Brush $c
    $m = [DW]::Mem(); $f = $m[2] / 100
    $k.Mem.Val.Text = ('{0:0}%' -f $m[2]); $k.Mem.Arc.Data = Get-HudArc 54 54 42 $f; $k.Mem.Arc.Stroke = Level-Brush $f
    $k.MemText.Text = ('{0:0.0} / {1:0.0} GB' -f $m[0], $m[1])
    $up = [TimeSpan]::FromMilliseconds([double][DW]::GetTickCount64())
    $k.Up.Text = $(if ($up.Days -gt 0) { '{0}d {1}h {2}m' -f $up.Days, $up.Hours, $up.Minutes } else { '{0}h {1}m' -f $up.Hours, $up.Minutes })
    $p = [DW]::Power()
    $k.Bat.Text = $(if ($p[0] -lt 0) { 'Mains power' } else { ('{0}%{1}' -f $p[0], $(if ($p[2] -eq 1) { ' charging' } elseif ($p[1] -eq 1) { ' plugged in' } else { '' })) })
}

# ---------------------------------------------------------------- console layout: two mirrored columns wired to the Jarvis core
# Left column = this PC (system, storage, tasks, network). Right column = the world (clocks, weather, date, media).
# Network and Now Playing become wide cards so both sides have exactly the same shape.
foreach ($d in $extraDefs) { if ($d.Name -eq 'Network' -or $d.Name -eq 'NowPlaying') { $d.W = 416 } }

# Returns $false when the cards cannot fit this way (small screen, too many cards); the plain symmetric grid is used then.
function Apply-HudLayout($enabled, [bool]$moveCurrent) {
    $sw = [Windows.SystemParameters]::PrimaryScreenWidth; $sh = [Windows.SystemParameters]::PrimaryScreenHeight; $wa = [Windows.SystemParameters]::WorkArea
    $cx = $sw / 2; $cy = $sh / 2 - 20                    # the same centre desk-jarvis.ps1 uses for the core
    $edge = 330.0; $gap = 16.0                           # distance from the centre to the inner edge of each column
    if ($cx - $edge - 416 -lt 8) { return $false }
    # per side: three rows; inside a row the first name sits next to the core
    $pref = @{ L = @('Stats', 'Storage,TopProcs', 'Network'); R = @('WorldClocks', 'Weather,Calendar', 'NowPlaying') }
    $rows = @{ L = (New-Object Collections.ArrayList); R = (New-Object Collections.ArrayList) }
    $used = @{}
    foreach ($s in 'L', 'R') {
        foreach ($spec in $pref[$s]) {
            $row = New-Object Collections.ArrayList
            foreach ($n in ($spec -split ',')) { $d = @($enabled | Where-Object { $_.Name -eq $n }); if ($d.Count) { [void]$row.Add($d[0]); $used[$n] = $true } }
            [void]$rows[$s].Add($row)
        }
    }
    foreach ($d in @($enabled | Where-Object { -not $used.ContainsKey($_.Name) })) {     # any other card the user switches on
        $units = $(if ($d.W -gt 300) { 2 } else { 1 }); $home_ = $null
        for ($i = 0; $i -lt 3 -and -not $home_; $i++) {
            foreach ($s in 'L', 'R') {
                $have = 0; foreach ($x in $rows[$s][$i]) { $have += $(if ($x.W -gt 300) { 2 } else { 1 }) }
                if ($have + $units -le 2) { $home_ = $rows[$s][$i]; break }
            }
        }
        if (-not $home_) {
            $s = $(if ($rows.L.Count -le $rows.R.Count) { 'L' } else { 'R' })
            $last = $rows[$s][$rows[$s].Count - 1]; $have = 0; foreach ($x in $last) { $have += $(if ($x.W -gt 300) { 2 } else { 1 }) }
            if ($rows[$s].Count -gt 3 -and $have + $units -le 2) { $home_ = $last } else { $home_ = New-Object Collections.ArrayList; [void]$rows[$s].Add($home_) }
        }
        [void]$home_.Add($d)
    }
    $plan = @()
    foreach ($s in 'L', 'R') {
        $list = @($rows[$s] | Where-Object { $_.Count -gt 0 })
        $n = $list.Count
        if ($n -eq 0) { continue }
        if ($n -gt 4) { return $false }
        $vg = $(if ($n -ge 4) { 8.0 } else { $gap })
        $total = $n * 190 + ($n - 1) * $vg
        $top = [Math]::Max(34.0, $cy - $total / 2)
        if ($top + $total -gt $wa.Bottom - 4) { return $false }
        for ($i = 0; $i -lt $n; $i++) {
            $y = $top + $i * (190 + $vg); $off = $edge
            foreach ($d in $list[$i]) {
                $x = $(if ($s -eq 'L') { $cx - $off - $d.W } else { $cx + $off })
                $anchor = 'T' + $s
                $ax = $(if ($s -eq 'L') { $x - $wa.Left } else { $wa.Right - $x - $d.W })
                $plan += , @($d, $anchor, [Math]::Round($ax), [Math]::Round($y - $wa.Top))
                $off += $d.W + $gap
            }
        }
    }
    foreach ($p in $plan) { Set-Slot $p[0] $p[1] $p[2] $p[3] $moveCurrent }
    $true
}

# ---------------------------------------------------------------- wide Network and Now Playing
function Build-Network {
    $card = New-Card 416 190 16
    $sp = New-Object Windows.Controls.StackPanel
    $head = New-Header 'Network' 'NETWORK UPLINK' $null
    $body = New-Object Windows.Controls.StackPanel; $body.Orientation = 'Horizontal'; Margin-Top $body 10
    $left = New-Object Windows.Controls.StackPanel; $left.Width = 128
    $rows = @{}
    foreach ($spec in @(@('Down', 'Download', $cyan), @('Up', 'Upload', $accent2))) {
        $row = New-Object Windows.Controls.StackPanel; $row.Orientation = 'Horizontal'; Margin-Top $row 8
        $ic = New-Icon $spec[0] 18 $spec[2]; $ic.VerticalAlignment = 'Center'; $ic.Margin = New-Object Windows.Thickness -ArgumentList 0, 0, 10, 0
        $col = New-Object Windows.Controls.StackPanel
        $val = New-Text '0 KB/s' 17 $white 'SemiBold'
        [void]$col.Children.Add((New-Text $spec[1] 10.5 $dim 'Normal')); [void]$col.Children.Add($val)
        [void]$row.Children.Add($ic); [void]$row.Children.Add($col)
        $rows[$spec[0]] = $val; [void]$left.Children.Add($row)
    }
    $box = New-Object Windows.Controls.Border; $box.Width = 250; $box.Height = 112; $box.BorderThickness = New-Object Windows.Thickness -ArgumentList 1, 0, 0, 1
    $box.BorderBrush = New-Brush '#6600E5FF'; $box.Margin = New-Object Windows.Thickness -ArgumentList 4, 6, 0, 0
    $cv = New-Object Windows.Controls.Canvas; $cv.Width = 244; $cv.Height = 108
    foreach ($y in 27, 54, 81) {
        $l = New-Object Windows.Shapes.Line; $l.X1 = 0; $l.X2 = 244; $l.Y1 = $y; $l.Y2 = $y; $l.Stroke = New-Brush '#2600E5FF'; $l.StrokeThickness = 1
        [void]$cv.Children.Add($l)
    }
    $pd = New-Object Windows.Shapes.Polyline; $pd.Stroke = $cyan; $pd.StrokeThickness = 1.8; $pd.StrokeLineJoin = 'Round'
    $pu = New-Object Windows.Shapes.Polyline; $pu.Stroke = $accent2; $pu.StrokeThickness = 1.8; $pu.StrokeLineJoin = 'Round'
    [void]$cv.Children.Add($pd); [void]$cv.Children.Add($pu); $box.Child = $cv
    [void]$body.Children.Add($left); [void]$body.Children.Add($box)
    [void]$sp.Children.Add($head.Root); [void]$sp.Children.Add($body)
    $card.Child = $sp
    $ui.Network = @{ Down = $rows.Down; Up = $rows.Up; PD = $pd; PU = $pu; GW = 244.0; GH = 108.0 }
    $card
}
function Build-NowPlaying {
    $card = New-Card 416 190 16
    $sp = New-Object Windows.Controls.StackPanel
    $head = New-Header 'Music' 'MEDIA CHANNEL' $null
    $title = New-Text 'Nothing playing' 20 $white 'SemiBold'; Margin-Top $title 14; $title.HorizontalAlignment = 'Center'
    $artist = New-Text '' 12.5 $dim 'Normal'; Margin-Top $artist 4; $artist.HorizontalAlignment = 'Center'
    $app = New-Text '' 10.5 $faint 'Normal'; Margin-Top $app 2; $app.HorizontalAlignment = 'Center'
    $ctl = New-Object Windows.Controls.StackPanel; $ctl.Orientation = 'Horizontal'; $ctl.HorizontalAlignment = 'Center'; Margin-Top $ctl 12
    $prev = New-IconButton 'Prev' 22 'media.prev' $white
    $play = New-IconButton 'Play' 28 'media.toggle' $white
    $pause = New-IconButton 'Pause' 28 'media.toggle' $white; $pause.Visibility = 'Collapsed'
    $next = New-IconButton 'Next' 22 'media.next' $white
    foreach ($e in $prev, $play, $pause, $next) { $e.Margin = New-Object Windows.Thickness -ArgumentList 14, 0, 14, 0; [void]$ctl.Children.Add($e) }
    foreach ($e in $head.Root, $title, $artist, $app, $ctl) { [void]$sp.Children.Add($e) }
    $card.Child = $sp
    $ui.NowPlaying = @{ Title = $title; Artist = $artist; App = $app; Play = $play; Pause = $pause }
    $card
}

# ---------------------------------------------------------------- Jarvis points at a card: its frame lights up amber for a few seconds
$script:focusCards = @{}
function Set-CardFocus([string]$name, [bool]$on) {
    $d = @($script:defs | Where-Object { $_.Name -eq $name })
    if (-not $d.Count -or -not $d[0].Window) { return }
    $root = $d[0].Window.Content
    if ($on) { $root.BorderBrush = $orange; $root.BorderThickness = New-Object Windows.Thickness -ArgumentList 2 }
    else { $root.BorderThickness = New-Object Windows.Thickness -ArgumentList 0; $root.BorderBrush = $null }
}
function Start-JarvisLink($application) {
    $script:focusEvt = New-Object Threading.EventWaitHandle -ArgumentList $false, ([Threading.EventResetMode]::AutoReset), 'DeskJarvis.Focus'
    $t = New-Object Windows.Threading.DispatcherTimer
    $t.Interval = [TimeSpan]::FromMilliseconds(200)
    $t.Add_Tick({
        try {
            if ($script:focusEvt.WaitOne(0)) {
                $file = Join-Path $DataDir 'jarvis-focus.txt'
                foreach ($n in ((Get-Content $file -Raw).Trim() -split ',')) { if ($n) { Set-CardFocus $n $true; $script:focusCards[$n] = (Get-Date).AddSeconds(4) } }
            }
            foreach ($n in @($script:focusCards.Keys)) { if ((Get-Date) -ge $script:focusCards[$n]) { Set-CardFocus $n $false; $script:focusCards.Remove($n) } }
        } catch { Log-Error $_ }
    })
    $t.Start()
    $script:linkTimer = $t
}

# ---------------------------------------------------------------- Weather: a radar instead of the mountains
$script:glassWeather = ${function:Build-Weather}
function Build-Weather {
    $card = & $script:glassWeather
    $root = $card.Child
    $root.Clip = $null
    $root.Children[0].Visibility = 'Collapsed'
    $cv = New-Object Windows.Controls.Canvas; $cv.IsHitTestVisible = $false
    foreach ($r in 18, 32, 46) {
        $e = New-Object Windows.Shapes.Ellipse; $e.Width = 2 * $r; $e.Height = 2 * $r; $e.Stroke = New-Brush '#4400E5FF'; $e.StrokeThickness = 1
        [Windows.Controls.Canvas]::SetLeft($e, 146 - $r); [Windows.Controls.Canvas]::SetTop($e, 70 - $r); [void]$cv.Children.Add($e)
    }
    $x = New-Object Windows.Shapes.Path; $x.Stroke = New-Brush '#3300E5FF'; $x.StrokeThickness = 1
    $x.Data = [Windows.Media.Geometry]::Parse('M96,70 L196,70 M146,20 L146,120')
    $sweep = New-Object Windows.Shapes.Path; $sweep.Stroke = New-Brush '#CC00E5FF'; $sweep.StrokeThickness = 1.6
    $sweep.Data = [Windows.Media.Geometry]::Parse('M146,70 L180,39')
    [void]$cv.Children.Add($x); [void]$cv.Children.Add($sweep)
    $root.Children.Insert(1, $cv)
    $card
}
