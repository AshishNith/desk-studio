# Minimal look (the default; dot-sourced by desk-widgets.ps1): a big digital clock in the middle, three quiet cards on each side,
# a bare top bar, and the Dynamic Island (own process, desk-island.ps1). Monochrome: numbers, thin lines, small charts.

# ---------------------------------------------------------------- palette and font
$white = New-Brush '#FFF4F4F6'; $dim = New-Brush '#B3FFFFFF'; $faint = New-Brush '#73FFFFFF'; $track = New-Brush '#1FFFFFFF'
$cyan = New-Brush '#FFF4F4F6'; $cyanSoft = New-Brush '#22FFFFFF'; $orange = New-Brush '#FFE9BC78'
$accent2 = New-Brush '#FF8F9098'; $todayBg = New-Brush '#3DFFFFFF'
$barBlue = New-Brush '#D9FFFFFF'; $barPurple = New-Brush '#FFE9BC78'; $barOrange = New-Brush '#FFE9BC78'; $barRed = New-Brush '#FFFF7A70'
$cardBg = New-Brush '#4D0E0F12'; $cardEdge = New-Brush '#14FFFFFF'
$font = New-Object Windows.Media.FontFamily 'Segoe UI Variable Display, Segoe UI'
$script:ghost = New-Brush '#01000000'          # invisible but still clickable on see-through windows

# ---------------------------------------------------------------- quiet cards and headings
function New-Card([double]$w, [double]$h, [double]$pad) {
    $b = New-Object Windows.Controls.Border
    $b.Width = $w; $b.Height = $h; $b.Background = $cardBg
    $b.CornerRadius = New-Object Windows.CornerRadius -ArgumentList 18
    $b.Padding = New-Object Windows.Thickness -ArgumentList $pad
    $b
}
function Set-CardShape([IntPtr]$h, $d, [double]$sc) {
    [DW]::RoundShape($h, [int][Math]::Round($d.W * $sc), [int][Math]::Round($d.H * $sc), [int][Math]::Round(18 * $sc))
}
# headings are small quiet words without an icon
function New-IconText([string]$icon, [string]$text, [double]$size, $textBrush, [string]$weight) {
    $sp = New-Object Windows.Controls.StackPanel; $sp.Orientation = 'Horizontal'
    if ($weight -ne 'Bold') {
        $ic = New-Icon $icon ($size + 1) $faint; $ic.VerticalAlignment = 'Center'; $ic.Margin = New-Object Windows.Thickness -ArgumentList 0, 0, 6, 0
        [void]$sp.Children.Add($ic)
        $tx = New-Text $text $size $textBrush $weight
    } else { $tx = New-Text $text 10.5 $faint 'SemiBold' }
    $tx.VerticalAlignment = 'Center'; [void]$sp.Children.Add($tx)
    [pscustomobject]@{ Root = $sp; Text = $tx }
}
function New-Head([string]$title, $right) {
    $g = New-Object Windows.Controls.Grid
    $t = New-Text $title 10.5 $faint 'SemiBold'
    [void]$g.Children.Add($t)
    if ($right) { $right.HorizontalAlignment = 'Right'; $right.VerticalAlignment = 'Center'; [void]$g.Children.Add($right) }
    [pscustomobject]@{ Root = $g; Text = $t }
}

# ---------------------------------------------------------------- center clock: three styles, all plain white (customizer > Clock)
#   Words   : the day name in wide open letters, the date and the time small underneath
#   Rounded : big rounded numerals
#   Thin    : big thin numerals
$script:clockStyles = @('Words', 'Rounded', 'Thin')
function Get-ClockStyle { $s = [string]$script:cfg.ClockStyle; if ($script:clockStyles -contains $s) { $s } else { 'Words' } }
function Get-Frozen([string]$path) { $g = [Windows.Media.Geometry]::Parse($path); $g.Freeze(); $g }
# rounded numerals, one line each on a 100 x 170 grid
$script:digitGeo = @{}
foreach ($pair in @(
    @('0', 'M8,50 A42,42 0 0 1 92,50 V120 A42,42 0 0 1 8,120 Z'),
    @('1', 'M26,42 L60,8 V162'),
    @('2', 'M10,50 A41,42 0 0 1 92,50 C92,74 78,88 58,106 L10,152 V162 H92'),
    @('3', 'M13,28 C21,15 34,8 50,8 C74,8 89,23 89,45 C89,68 72,82 46,82 C74,82 92,97 92,122 C92,146 74,162 49,162 C31,162 17,154 10,140'),
    @('4', 'M70,162 V8 L8,118 H94'),
    @('5', 'M85,8 H20 L14,84 C23,73 37,67 52,67 C77,67 92,86 92,114 C92,142 74,162 49,162 C32,162 18,155 10,142'),
    @('6', 'M82,20 C74,12 64,8 53,8 C25,8 8,40 8,98 V116 M8,116 A42,46 0 1 0 92,116 A42,46 0 1 0 8,116 Z'),
    @('7', 'M8,8 H92 L40,162'),
    @('8', 'M15,45 A35,37 0 1 0 85,45 A35,37 0 1 0 15,45 Z M8,122 A42,40 0 1 0 92,122 A42,40 0 1 0 8,122 Z'),
    @('9', 'M92,54 A42,46 0 1 0 8,54 A42,46 0 1 0 92,54 Z M92,54 V72 C92,130 75,162 47,162 C36,162 26,158 18,150'))) {
    $script:digitGeo[$pair[0]] = Get-Frozen $pair[1]
}
# wide open capitals (only the letters of the day names), width and outline on a 100-high grid
$script:letterGeo = @{}
foreach ($spec in @(
    @('A', 100, 'M0,100 L50,0 L100,100'),
    @('D', 100, 'M0,0 V100 H50 A50,50 0 0 0 50,0 Z'),
    @('E', 88, 'M0,0 H88 M0,50 H88 M0,100 H88'),
    @('F', 88, 'M0,100 V0 H88 M0,50 H70'),
    @('H', 100, 'M0,0 V100 M100,0 V100 M20,50 H80'),
    @('I', 0, 'M0,0 V100'),
    @('M', 120, 'M0,100 V0 L60,76 L120,0 V100'),
    @('N', 100, 'M0,100 V0 L100,100 V0'),
    @('O', 100, 'M50,0 A50,50 0 1 1 49.99,0 Z'),
    @('R', 96, 'M0,100 V0 H62 A34,25 0 0 1 62,50 H0 M54,50 L96,100'),
    @('S', 100, 'M100,0 H27 A27,25 0 0 0 27,50 H73 A27,25 0 0 1 73,100 H0'),
    @('T', 100, 'M0,0 H100 M50,20 V100'),
    @('U', 100, 'M0,0 V50 A50,50 0 0 0 100,50 V0'),
    @('W', 120, 'M0,0 V100 L60,24 L120,100 V0'),
    @('Y', 100, 'M0,0 L50,54 L100,0 M50,54 V100'))) {
    $script:letterGeo[$spec[0]] = @{ W = [double]$spec[1]; G = (Get-Frozen $spec[2]) }
}
function New-ClockShadow([double]$blur, [double]$opacity) {
    $fx = New-Object Windows.Media.Effects.DropShadowEffect; $fx.BlurRadius = $blur; $fx.ShadowDepth = 1; $fx.Opacity = $opacity; $fx.Color = [Windows.Media.Colors]::Black; $fx
}
function Get-Spaced([string]$t) { ($t.ToCharArray() -join [string][char]0x200A) }
function Build-BigClock {
    $style = Get-ClockStyle
    $root = New-Object Windows.Controls.Grid; $root.Width = 900; $root.Height = 260
    $sp = New-Object Windows.Controls.StackPanel; $sp.VerticalAlignment = 'Center'; $sp.HorizontalAlignment = 'Center'
    $k = @{ Style = $style; Shown = '' }
    if ($style -eq 'Words') {
        $word = New-Object Windows.Controls.StackPanel; $word.Orientation = 'Horizontal'
        $box = New-Object Windows.Controls.Viewbox; $box.Height = 58; $box.MaxWidth = 860; $box.Stretch = 'Uniform'; $box.Child = $word
        $box.Effect = New-ClockShadow 14 0.35
        $date = New-Text '' 15 $white 'SemiBold'; $date.HorizontalAlignment = 'Center'; Margin-Top $date 26; $date.Effect = New-ClockShadow 8 0.5
        $time = New-Text '' 15 $white 'SemiBold'; $time.HorizontalAlignment = 'Center'; Margin-Top $time 16; $time.Effect = New-ClockShadow 8 0.5
        foreach ($e in $box, $date, $time) { [void]$sp.Children.Add($e) }
        $k.Word = $word; $k.Date = $date; $k.Time = $time
    } elseif ($style -eq 'Rounded') {
        $row = New-Object Windows.Controls.StackPanel; $row.Orientation = 'Horizontal'; $row.HorizontalAlignment = 'Center'
        $digits = @()
        foreach ($i in 0..3) {
            $cv = New-Object Windows.Controls.Canvas; $cv.Width = 100; $cv.Height = 170; $cv.Margin = New-Object Windows.Thickness -ArgumentList 9, 0, 9, 0
            $shade = New-Object Windows.Shapes.Path; $shade.Stroke = New-Brush '#30000000'; $shade.StrokeThickness = 19; $shade.RenderTransform = [Windows.Media.TranslateTransform]::new(0, 4)
            $line = New-Object Windows.Shapes.Path; $line.Stroke = $white; $line.StrokeThickness = 15
            foreach ($p in $shade, $line) { $p.StrokeStartLineCap = 'Round'; $p.StrokeEndLineCap = 'Round'; $p.StrokeLineJoin = 'Round'; [void]$cv.Children.Add($p) }
            $digits += [pscustomobject]@{ Root = $cv; Line = $line; Shade = $shade }
            if ($i -eq 1) {
                $colon = New-Object Windows.Controls.Canvas; $colon.Width = 30; $colon.Height = 170
                foreach ($y in 62, 120) { $dot = New-Object Windows.Shapes.Ellipse; $dot.Width = 16; $dot.Height = 16; $dot.Fill = $white; [Windows.Controls.Canvas]::SetLeft($dot, 7); [Windows.Controls.Canvas]::SetTop($dot, $y - 8); [void]$colon.Children.Add($dot) }
                [void]$row.Children.Add($cv); [void]$row.Children.Add($colon); continue
            }
            [void]$row.Children.Add($cv)
        }
        $row.LayoutTransform = [Windows.Media.ScaleTransform]::new(0.84, 0.84)
        $ap = New-Text '' 20 $dim 'SemiBold'; $ap.VerticalAlignment = 'Bottom'; $ap.Margin = New-Object Windows.Thickness -ArgumentList 10, 0, 0, 8
        $top = New-Object Windows.Controls.StackPanel; $top.Orientation = 'Horizontal'; $top.HorizontalAlignment = 'Center'
        [void]$top.Children.Add($row); [void]$top.Children.Add($ap)
        $date = New-Text '' 13.5 $white 'SemiBold'; $date.HorizontalAlignment = 'Center'; Margin-Top $date 20; $date.Effect = New-ClockShadow 8 0.5
        [void]$sp.Children.Add($top); [void]$sp.Children.Add($date)
        $k.Digits = $digits; $k.AmPm = $ap; $k.Date = $date
    } else {
        $time = New-Text '' 150 $white 'Thin'; $time.HorizontalAlignment = 'Center'; $time.LineHeight = 160; $time.LineStackingStrategy = 'BlockLineHeight'
        [Windows.Documents.Typography]::SetNumeralAlignment($time, 'Tabular'); $time.Effect = New-ClockShadow 18 0.35
        $date = New-Text '' 13.5 $white 'SemiBold'; $date.HorizontalAlignment = 'Center'; Margin-Top $date 10; $date.Effect = New-ClockShadow 8 0.5
        [void]$sp.Children.Add($time); [void]$sp.Children.Add($date)
        $k.Time = $time; $k.Date = $date
    }
    [void]$root.Children.Add($sp)
    $ui.BigClock = $k
    $root
}
function Update-BigClock {
    $n = Get-Date; $k = $ui.BigClock
    $stamp = $n.ToString('yyyyMMddHHmm')
    if ($k.Shown -eq $stamp) { return }              # everything shown changes once a minute
    $k.Shown = $stamp
    $inv = [Globalization.CultureInfo]::InvariantCulture
    $twelve = [Globalization.CultureInfo]::CurrentCulture.DateTimeFormat.ShortTimePattern -cmatch 'h'
    $hm = $(if ($twelve) { $n.ToString('h:mm', $inv) } else { $n.ToString('HH:mm', $inv) })
    $ampm = $(if ($twelve) { ' ' + $n.ToString('tt', $inv) } else { '' })
    $longDate = (Get-Spaced ($n.ToString('dddd', $inv).ToUpper() + '  ' + [char]0x2022 + '  ' + $n.ToString('d MMMM', $inv).ToUpper()))
    switch ($k.Style) {
        'Words' {
            $day = $n.ToString('dddd', $inv).ToUpper()
            if ($k.Day -ne $day) {
                $k.Day = $day; $k.Word.Children.Clear(); $first = $true
                foreach ($c in $day.ToCharArray()) {
                    $l = $script:letterGeo[[string]$c]; if (-not $l) { continue }
                    $cv = New-Object Windows.Controls.Canvas; $cv.Width = $l.W; $cv.Height = 100
                    $cv.Margin = New-Object Windows.Thickness -ArgumentList $(if ($first) { 4 } else { 64 }), 4, 4, 4; $first = $false
                    $p = New-Object Windows.Shapes.Path; $p.Data = $l.G; $p.Stroke = $white; $p.StrokeThickness = 7.5
                    $p.StrokeLineJoin = 'Miter'; $p.StrokeMiterLimit = 1.6
                    [void]$cv.Children.Add($p); [void]$k.Word.Children.Add($cv)
                }
            }
            $k.Date.Text = Get-Spaced ($n.ToString('d MMMM, yyyy', $inv).ToUpper() + '.')
            $k.Time.Text = Get-Spaced ('-  ' + $hm + $ampm + '  -')
        }
        'Rounded' {
            $text = $(if ($twelve) { $n.ToString('hh', $inv) } else { $n.ToString('HH', $inv) }) + $n.ToString('mm', $inv)
            for ($i = 0; $i -lt 4; $i++) {
                $d = $k.Digits[$i]; $geo = $script:digitGeo[[string]$text[$i]]; $d.Line.Data = $geo; $d.Shade.Data = $geo
                $d.Root.Visibility = $(if ($i -eq 0 -and $twelve -and $text[0] -eq [char]'0') { 'Collapsed' } else { 'Visible' })
            }
            $k.AmPm.Text = $ampm.Trim(); $k.Date.Text = $longDate
        }
        default { $k.Time.Text = $hm; $k.Date.Text = $longDate }
    }
}
# switch the style while running (from the customizer)
function Set-ClockStyle([string]$style) {
    $script:cfg.ClockStyle = $style; Save-Settings
    $d = Get-Def 'BigClock'
    if ($d -and $d.Window) { Hide-Widget $d; Show-Widget $d }
}

# ---------------------------------------------------------------- system core: two thin rings
function Get-ArcGeo([double]$c, [double]$r, [double]$frac) {
    $frac = [Math]::Max(0.001, [Math]::Min(0.999, $frac)); $a = $frac * 2 * [Math]::PI
    $inv = [Globalization.CultureInfo]::InvariantCulture
    $x = ($c + $r * [Math]::Sin($a)).ToString('0.##', $inv); $y = ($c - $r * [Math]::Cos($a)).ToString('0.##', $inv)
    [Windows.Media.Geometry]::Parse(('M {0},{1} A {2},{2} 0 {3} 1 {4},{5}' -f $c, ($c - $r), $r, $(if ($frac -gt 0.5) { 1 } else { 0 }), $x, $y))
}
function New-Ring([string]$label) {
    $g = New-Object Windows.Controls.Grid; $g.Width = 96; $g.Height = 96
    $cv = New-Object Windows.Controls.Canvas; $cv.Width = 96; $cv.Height = 96
    $e = New-Object Windows.Shapes.Ellipse; $e.Width = 88; $e.Height = 88; $e.Stroke = $track; $e.StrokeThickness = 4
    [Windows.Controls.Canvas]::SetLeft($e, 4); [Windows.Controls.Canvas]::SetTop($e, 4)
    $inner = New-Object Windows.Shapes.Ellipse; $inner.Width = 70; $inner.Height = 70; $inner.Stroke = New-Brush '#30FFFFFF'; $inner.StrokeThickness = 1
    $inner.StrokeDashArray = New-Object Windows.Media.DoubleCollection (, [double[]]@(1, 3))
    [Windows.Controls.Canvas]::SetLeft($inner, 13); [Windows.Controls.Canvas]::SetTop($inner, 13)
    $arc = New-Object Windows.Shapes.Path; $arc.Stroke = $barBlue; $arc.StrokeThickness = 4; $arc.StrokeStartLineCap = 'Round'; $arc.StrokeEndLineCap = 'Round'
    $arc.Data = Get-ArcGeo 48 42 0.001
    foreach ($x in $e, $inner, $arc) { [void]$cv.Children.Add($x) }
    $mid = New-Object Windows.Controls.StackPanel; $mid.VerticalAlignment = 'Center'; $mid.HorizontalAlignment = 'Center'
    $val = New-Text '0%' 21 $white 'Light'; $val.HorizontalAlignment = 'Center'
    $cap = New-Text $label 9 $faint 'SemiBold'; $cap.HorizontalAlignment = 'Center'
    [void]$mid.Children.Add($val); [void]$mid.Children.Add($cap)
    [void]$g.Children.Add($cv); [void]$g.Children.Add($mid)
    [pscustomobject]@{ Root = $g; Arc = $arc; Val = $val }
}
function Build-Stats {
    $card = New-Card 264 190 16
    $sp = New-Object Windows.Controls.StackPanel
    $head = New-Head 'SYSTEM' (New-Text $env:COMPUTERNAME 10.5 $faint 'Normal')
    $rings = New-Object Windows.Controls.StackPanel; $rings.Orientation = 'Horizontal'; $rings.HorizontalAlignment = 'Center'; Margin-Top $rings 12
    $cpu = New-Ring 'CPU'; $mem = New-Ring 'RAM'; $mem.Root.Margin = New-Object Windows.Thickness -ArgumentList 26, 0, 0, 0
    [void]$rings.Children.Add($cpu.Root); [void]$rings.Children.Add($mem.Root)
    $memText = New-Text '' 11 $dim 'Normal'; $up = New-Text '' 11 $dim 'Normal'
    $foot = New-Row $up $memText; Margin-Top $foot 14
    foreach ($e in $head.Root, $rings, $foot) { [void]$sp.Children.Add($e) }
    $card.Child = $sp
    $ui.Stats = @{ Cpu = $cpu; Mem = $mem; MemText = $memText; Up = $up }
    $card
}
function Update-Stats {
    $k = $ui.Stats
    $c = [DW]::Cpu() / 100
    $k.Cpu.Val.Text = ('{0:0}%' -f ($c * 100)); $k.Cpu.Arc.Data = Get-ArcGeo 48 42 $c; $k.Cpu.Arc.Stroke = Level-Brush $c
    $m = [DW]::Mem(); $f = $m[2] / 100
    $k.Mem.Val.Text = ('{0:0}%' -f $m[2]); $k.Mem.Arc.Data = Get-ArcGeo 48 42 $f; $k.Mem.Arc.Stroke = Level-Brush $f
    $k.MemText.Text = ('{0:0.0} of {1:0.0} GB' -f $m[0], $m[1])
    $t = [TimeSpan]::FromMilliseconds([double][DW]::GetTickCount64())
    $k.Up.Text = $(if ($t.Days -gt 0) { 'Up {0}d {1}h' -f $t.Days, $t.Hours } else { 'Up {0}h {1}m' -f $t.Hours, $t.Minutes })
}

# ---------------------------------------------------------------- network: two numbers and a line chart
function Build-Network {
    $card = New-Card 264 190 16
    $sp = New-Object Windows.Controls.StackPanel
    $head = New-Head 'NETWORK' $null
    $nums = New-Object Windows.Controls.Primitives.UniformGrid; $nums.Columns = 2; $nums.Rows = 1; Margin-Top $nums 10
    $vals = @{}
    foreach ($spec in @(@('Down', 'Download'), @('Up', 'Upload'))) {
        $col = New-Object Windows.Controls.StackPanel
        $v = New-Text '0 KB/s' 20 $white 'Light'
        $l = New-Text $spec[1] 10.5 $(if ($spec[0] -eq 'Up') { $accent2 } else { $dim }) 'Normal'
        [void]$col.Children.Add($v); [void]$col.Children.Add($l); [void]$nums.Children.Add($col); $vals[$spec[0]] = $v
    }
    $cv = New-Object Windows.Controls.Canvas; $cv.Width = 232; $cv.Height = 72; Margin-Top $cv 14
    $base = New-Object Windows.Shapes.Line; $base.X1 = 0; $base.X2 = 232; $base.Y1 = 71.5; $base.Y2 = 71.5; $base.Stroke = $track; $base.StrokeThickness = 1
    $pd = New-Object Windows.Shapes.Polyline; $pd.Stroke = $white; $pd.StrokeThickness = 1.4; $pd.StrokeLineJoin = 'Round'
    $pu = New-Object Windows.Shapes.Polyline; $pu.Stroke = $accent2; $pu.StrokeThickness = 1.2; $pu.StrokeLineJoin = 'Round'
    foreach ($e in $base, $pu, $pd) { [void]$cv.Children.Add($e) }
    foreach ($e in $head.Root, $nums, $cv) { [void]$sp.Children.Add($e) }
    $card.Child = $sp
    $ui.Network = @{ Down = $vals.Down; Up = $vals.Up; PD = $pd; PU = $pu; GW = 232.0; GH = 72.0 }
    $card
}

# ---------------------------------------------------------------- storage
function Build-Storage {
    $card = New-Card 264 172 16
    $sp = New-Object Windows.Controls.StackPanel
    $head = New-Head 'STORAGE' $null
    $list = New-Object Windows.Controls.StackPanel
    [void]$sp.Children.Add($head.Root); [void]$sp.Children.Add($list)
    $card.Child = $sp
    $ui.Storage = @{ List = $list }
    $card
}

function Update-Storage {
    $list = $ui.Storage.List
    $list.Children.Clear()
    foreach ($d in @([IO.DriveInfo]::GetDrives() | Where-Object { $_.DriveType -eq 'Fixed' -and $_.IsReady } | Select-Object -First 4)) {
        $used = 1 - ($d.AvailableFreeSpace / [double]$d.TotalSize)
        $row = New-Row (New-Text ($d.Name.TrimEnd('\')) 11.5 $white 'Normal') (New-Text ((Format-Size $d.AvailableFreeSpace) + ' free') 10.5 $dim 'Normal')
        Margin-Top $row 8
        $bar = New-Bar 3; Margin-Top $bar.Root 3
        Set-Bar $bar $used $(if ($d.AvailableFreeSpace -lt 10GB) { $barOrange } else { Level-Brush $used })
        [void]$list.Children.Add($row); [void]$list.Children.Add($bar.Root)
    }
}

# ---------------------------------------------------------------- weather: temperature and today's curve
$script:coreWeather = ${function:Update-Weather}
function Build-Weather {
    $card = New-Card 264 190 16
    $sp = New-Object Windows.Controls.StackPanel
    $head = New-Head 'WEATHER' $null
    $row = New-Object Windows.Controls.Grid; Margin-Top $row 6
    $temp = New-Text '--' 40 $white 'Light'
    $side = New-Object Windows.Controls.StackPanel; $side.HorizontalAlignment = 'Right'; $side.VerticalAlignment = 'Center'
    $cond = New-Text 'Set your city' 13 $white 'Normal'; $cond.HorizontalAlignment = 'Right'
    $hilo = New-Text 'Right-click a card' 11 $dim 'Normal'; $hilo.HorizontalAlignment = 'Right'; Margin-Top $hilo 2
    [void]$side.Children.Add($cond); [void]$side.Children.Add($hilo)
    [void]$row.Children.Add($temp); [void]$row.Children.Add($side)
    $cv = New-Object Windows.Controls.Canvas; $cv.Width = 232; $cv.Height = 48; Margin-Top $cv 10
    $line = New-Object Windows.Shapes.Polyline; $line.Stroke = $white; $line.StrokeThickness = 1.4; $line.StrokeLineJoin = 'Round'
    $dot = New-Object Windows.Shapes.Ellipse; $dot.Width = 7; $dot.Height = 7; $dot.Fill = $white; $dot.Visibility = 'Collapsed'
    [void]$cv.Children.Add($line); [void]$cv.Children.Add($dot)
    $axis = New-Object Windows.Controls.Primitives.UniformGrid; $axis.Rows = 1; $axis.Columns = 4; Margin-Top $axis 4
    foreach ($h in '00', '06', '12', '18') { [void]$axis.Children.Add((New-Text $h 9.5 $faint 'Normal')) }
    foreach ($e in $head.Root, $row, $cv, $axis) { [void]$sp.Children.Add($e) }
    $card.Child = $sp
    $icon = New-Text '' 1 $white 'Normal'                       # the shared weather code writes an icon; this look does not show it
    $ui.Weather = @{ City = $head.Text; Icon = $icon; Temp = $temp; Cond = $cond; HiLo = $hilo; Line = $line; Dot = $dot; Drawn = '' }
    $card
}
function Update-Weather {
    & $script:coreWeather
    $k = $ui.Weather; $h = @($script:wx.Hours)
    if (-not $script:wx.City -or $h.Count -lt 2 -or $null -eq $h[0]) { return }
    $key = '{0}|{1}|{2}' -f $h[0], $h[-1], (Get-Date).Hour
    if ($k.Drawn -eq $key) { return }
    $k.Drawn = $key
    $min = ($h | Measure-Object -Minimum).Minimum; $max = ($h | Measure-Object -Maximum).Maximum; $span = [Math]::Max(1.0, $max - $min)
    $k.Line.Points.Clear(); $now = [Math]::Min($h.Count - 1, (Get-Date).Hour)
    for ($i = 0; $i -lt $h.Count; $i++) {
        $x = 232.0 * $i / ($h.Count - 1); $y = 44 - 40 * ($h[$i] - $min) / $span
        [void]$k.Line.Points.Add((New-Object Windows.Point -ArgumentList $x, $y))
        if ($i -eq $now) { [Windows.Controls.Canvas]::SetLeft($k.Dot, $x - 3.5); [Windows.Controls.Canvas]::SetTop($k.Dot, $y - 3.5); $k.Dot.Visibility = 'Visible' }
    }
}

# ---------------------------------------------------------------- calendar
function Build-Calendar {
    $card = New-Card 264 190 16
    $sp = New-Object Windows.Controls.StackPanel
    $hd = New-Object Windows.Controls.StackPanel; $hd.Orientation = 'Horizontal'
    $mon = New-Text '' 10.5 $faint 'SemiBold'; $yr = New-Text '' 10.5 $faint 'Normal'; $yr.Margin = New-Object Windows.Thickness -ArgumentList 5, 0, 0, 0
    [void]$hd.Children.Add($mon); [void]$hd.Children.Add($yr)
    $grid = New-Object Windows.Controls.Primitives.UniformGrid; $grid.Rows = 7; $grid.Columns = 7; $grid.Height = 136; Margin-Top $grid 8
    [void]$sp.Children.Add($hd); [void]$sp.Children.Add($grid)
    $card.Child = $sp
    $ui.Calendar = @{ Mon = $mon; Yr = $yr; Grid = $grid; Day = -1 }
    $card
}

# ---------------------------------------------------------------- top processes
function Build-TopProcs {
    $card = New-Card 264 172 16
    $sp = New-Object Windows.Controls.StackPanel
    $sort = New-Text 'CPU' 10.5 $dim 'SemiBold'
    $sortBtn = New-Object Windows.Controls.Border; $sortBtn.Background = [Windows.Media.Brushes]::Transparent; $sortBtn.Child = $sort; Make-Clickable $sortBtn 'procs.sort'
    $head = New-Head 'PROCESSES' $sortBtn
    [void]$sp.Children.Add($head.Root)
    $rows = @()
    foreach ($i in 0..4) {
        $name = New-Text '' 11.5 $white 'Normal'; $val = New-Text '' 11 $dim 'Normal'
        $r = New-Row $name $val; Margin-Top $r 6
        $bar = New-Bar 2; Margin-Top $bar.Root 1
        [void]$sp.Children.Add($r); [void]$sp.Children.Add($bar.Root)
        $rows += [pscustomobject]@{ Name = $name; Val = $val; Bar = $bar; Row = $r }
    }
    $card.Child = $sp
    $ui.TopProcs = @{ Sort = $sort; Rows = $rows }
    $card
}

# ---------------------------------------------------------------- a bare top bar: your logo on the left, a few status icons on the right
function Add-Hover($el) {
    $el.Add_MouseEnter({ param($s, $e) $s.Background = New-Brush '#26FFFFFF' })
    $el.Add_MouseLeave({ param($s, $e) $s.Background = $script:ghost })
}
function Build-TopBar {
    $sw = [Windows.SystemParameters]::PrimaryScreenWidth
    $bar = New-Object Windows.Controls.Grid; $bar.Width = $sw; $bar.Height = 30
    function New-Item_($child, [string]$tag) {
        $b = New-Object Windows.Controls.Border; $b.Background = $script:ghost; $b.CornerRadius = New-Object Windows.CornerRadius -ArgumentList 7
        $b.Padding = New-Object Windows.Thickness -ArgumentList 8, 4, 8, 4; $b.Child = $child; $b.VerticalAlignment = 'Center'
        Make-Clickable $b $tag; Add-Hover $b
        $b
    }
    if (Test-Path $logoFile) {
        $bi = New-Object Windows.Media.Imaging.BitmapImage
        $bi.BeginInit(); $bi.UriSource = New-Object Uri -ArgumentList $logoFile; $bi.CacheOption = 'OnLoad'; $bi.EndInit(); $bi.Freeze()
        $mark = New-Object Windows.Controls.Image; $mark.Source = $bi; $mark.Height = 14; $mark.Stretch = 'Uniform'
        [Windows.Media.RenderOptions]::SetBitmapScalingMode($mark, 'HighQuality')
    } else { $mark = New-Text 'AR' 14 $white 'Bold' }
    $left = New-Item_ $mark 'top:appmenu'; $left.HorizontalAlignment = 'Left'; $left.Margin = New-Object Windows.Thickness -ArgumentList 10, 0, 0, 0
    $right = New-Object Windows.Controls.StackPanel; $right.Orientation = 'Horizontal'; $right.HorizontalAlignment = 'Right'; $right.Margin = New-Object Windows.Thickness -ArgumentList 0, 0, 10, 0
    $batText = New-Text '' 11.5 $white 'Normal'
    foreach ($e in (New-Item_ (New-Icon 'List' 14 $white) 'top:dash'), (New-Item_ (New-Icon 'Network' 14 $white) 'url:ms-settings:network-wifi'),
                   (New-Item_ $batText 'url:ms-settings:batterysaver'), (New-Item_ (New-Icon 'Sliders' 14 $white) 'top:cc')) { [void]$right.Children.Add($e) }
    $fx = New-Object Windows.Media.Effects.DropShadowEffect; $fx.BlurRadius = 6; $fx.ShadowDepth = 0; $fx.Opacity = 0.6; $fx.Color = [Windows.Media.Colors]::Black
    $left.Effect = $fx; $right.Effect = $fx.Clone()
    [void]$bar.Children.Add($left); [void]$bar.Children.Add($right)
    $ui.TopBar = @{ Clock = (New-Object Windows.Controls.TextBlock); Bat = $batText }
    $bar
}
function New-GlassCard([double]$pad) {
    $b = New-Object Windows.Controls.Border
    $b.Background = New-Brush '#C4101114'; $b.BorderBrush = $cardEdge; $b.BorderThickness = New-Object Windows.Thickness -ArgumentList 1
    $b.CornerRadius = New-Object Windows.CornerRadius -ArgumentList 16; $b.Padding = New-Object Windows.Thickness -ArgumentList $pad
    $b
}
# Control Center sliders: the fill is white here, so their little icons are grey
function New-CcSlider([string]$icon, [string]$key) {
    $bar = New-Bar 38
    $bar.Root.Background = [Windows.Media.Brushes]::Transparent; $bar.Root.Tag = $key; $bar.Root.Cursor = [Windows.Input.Cursors]::Hand
    $ic = New-Icon $icon 18 (New-Brush '#FF85868E'); $ic.HorizontalAlignment = 'Left'; $ic.VerticalAlignment = 'Center'; $ic.Margin = New-Object Windows.Thickness -ArgumentList 12, 0, 0, 0; $ic.IsHitTestVisible = $false
    [Windows.Controls.Grid]::SetColumnSpan($ic, 2); [void]$bar.Root.Children.Add($ic)
    $bar.Root.Add_MouseLeftButtonDown({ param($s, $e) $e.Handled = $true; [void]$s.CaptureMouse(); Cc-Slide $s $e $false })
    $bar.Root.Add_MouseMove({ param($s, $e) if ($s.IsMouseCaptured) { Cc-Slide $s $e $false } })
    $bar.Root.Add_MouseLeftButtonUp({ param($s, $e) if ($s.IsMouseCaptured) { Cc-Slide $s $e $true; $s.ReleaseMouseCapture() }; $e.Handled = $true })
    $bar
}
$topDefs[0].Plain = $true
$topDefs[0].Desc = 'Your logo menu (power options) and status icons on the home screen'
$themeDefs = @(
    @{ Name = 'BigClock'; Title = 'Center clock'; Desc = 'Day, date and time in the middle of the screen (style: Clock page)'; W = 900; H = 260; Anchor = 'TL'; X = 0; Y = 0; Every = 1; Fixed = $true; Plain = $true; Build = { Build-BigClock }; Update = { Update-BigClock } }
)

# ---------------------------------------------------------------- layout: two quiet columns at the screen edges, the clock between them
$script:miniSize = @{ Stats = @(264, 190); Network = @(264, 190); Storage = @(264, 172); Weather = @(264, 190); Calendar = @(264, 190); TopProcs = @(264, 172) }
function Apply-HudLayout($enabled, [bool]$moveCurrent) {
    foreach ($d in $script:defs) { if ($script:miniSize.ContainsKey($d.Name)) { $d.W = $script:miniSize[$d.Name][0]; $d.H = $script:miniSize[$d.Name][1] } }
    $wa = [Windows.SystemParameters]::WorkArea
    $edge = 28.0; $gap = 14.0
    $main = 190 + 190 + 172 + 2 * $gap
    $top = [Math]::Max(40.0, [Math]::Round([Windows.SystemParameters]::PrimaryScreenHeight / 2 - 20 - $main / 2) - $wa.Top)
    $order = @{ L = @('Stats', 'Network', 'Storage'); R = @('Weather', 'Calendar', 'TopProcs') }
    $side = @{ L = @(); R = @() }; $used = @{}
    foreach ($s in 'L', 'R') { foreach ($n in $order[$s]) { $d = @($enabled | Where-Object { $_.Name -eq $n }); if ($d.Count) { $side[$s] += $d[0]; $used[$n] = $true } } }
    foreach ($d in @($enabled | Where-Object { -not $used.ContainsKey($_.Name) })) { if ($side.L.Count -le $side.R.Count) { $side.L += $d } else { $side.R += $d } }
    foreach ($s in 'L', 'R') {
        $x = $edge; $y = $top; $wide = 0.0
        foreach ($d in $side[$s]) {
            if ($y + $d.H -gt $wa.Height - 8 -and $y -gt $top) { $x += $wide + $gap; $y = $top; $wide = 0.0 }      # a further column, toward the middle
            Set-Slot $d ('T' + $s) $x $y $moveCurrent
            $y += $d.H + $gap; $wide = [Math]::Max($wide, $d.W)
        }
    }
    $true
}

# ---------------------------------------------------------------- the dashboard in the same quiet style
$script:dashBg = @('#D60B0B0D', '#D60C0C0F', '#D60A0A0C')
$dashXaml = $dashXaml.Replace('#FF1FA6F0', '#FF34C759').Replace('Background="#3A3A404C" BorderBrush="#66D8DEEA" BorderThickness="1"', 'Background="#17FFFFFF" BorderThickness="0"').Replace('#664B5362', '#26FFFFFF').Replace('#88596375', '#33FFFFFF').Replace('Background="#4016181D" BorderBrush="#66D8DEEA"', 'Background="#12FFFFFF" BorderBrush="#1FFFFFFF"').Replace('#66606A7A', '#1FFFFFFF')
function D-Panel($child, [double]$pad = 16) {
    $b = New-Object Windows.Controls.Border
    $b.Background = New-Brush '#0DFFFFFF'
    $b.CornerRadius = New-Object Windows.CornerRadius -ArgumentList 12; $b.Padding = New-Object Windows.Thickness -ArgumentList $pad
    $b.Child = $child; $b
}
function D-Title([string]$title, [string]$sub) {
    $sp = New-Object Windows.Controls.StackPanel
    [void]$sp.Children.Add((D-Text $title 26 'Light'))
    if ($sub) { [void]$sp.Children.Add((D-Gap (D-Text $sub 12.5 'Normal' $dim) 4)) }
    $sp.Margin = New-Object Windows.Thickness -ArgumentList 0, 0, 0, 18
    $sp
}
# widgets as a tidy two-column grid of switches
function Refresh-DashOverview {
    $list = $script:dashUi.OverviewList; $list.Children.Clear()
    $grid = New-Object Windows.Controls.Primitives.UniformGrid; $grid.Columns = 2
    foreach ($d in $script:defs) {
        $sp = New-Object Windows.Controls.StackPanel
        $cb = New-Object Windows.Controls.CheckBox; $cb.Tag = $d.Name; $cb.IsChecked = [bool]$d.Window; $cb.Content = (D-Text $d.Title 13.5 'SemiBold')
        $desc = D-Text $d.Desc 11.5 'Normal' $faint; $desc.Margin = New-Object Windows.Thickness -ArgumentList 52, 3, 0, 0
        [void]$sp.Children.Add($cb); [void]$sp.Children.Add($desc)
        $cb.Add_Checked({ param($s, $e) Set-WidgetEnabled $s.Tag $true })
        $cb.Add_Unchecked({ param($s, $e) Set-WidgetEnabled $s.Tag $false })
        $p = D-Panel $sp 12; $p.Margin = New-Object Windows.Thickness -ArgumentList 0, 0, 8, 8; $p.MinHeight = 74
        [void]$grid.Children.Add($p)
    }
    [void]$list.Children.Add($grid)
}
