# The top bar (dot-sourced by desk-widgets.ps1): a glass menu bar along the top of the home-screen desktop.
#   left:  your logo (click it: About, Settings, Control Center, Dashboard, Sleep, Restart, Shut Down, Lock, Sign Out) and "Home"
#   right: Control Center button, Wi-Fi, battery, sound, date and time
# It lives in the same layer as the widgets (above the wallpaper, below your app windows), so it only shows on the desktop.
# Power actions that lose work (Restart, Shut Down, Sign Out) always ask first.

$iconPaths['Sliders'] = 'M4,8 H12 M16,8 H20 M4,16 H8 M12,16 H20 M14,5 V11 M10,13 V19'
$iconPaths['Moon'] = 'M20,14.5 A8.5,8.5 0 1 1 9.5,4 A6.8,6.8 0 0 0 20,14.5 Z'
$iconPaths['Bluetooth'] = 'M7,7.5 L16.5,16.5 L12,21 V3 L16.5,7.5 L7,16.5'
$iconPaths['Display'] = 'M4,4.5 H20 V15.5 H4 Z M9,20 H15 M12,15.5 V20'
$iconPaths['Camera'] = 'M4,8 H8 L9.5,5.5 H14.5 L16,8 H20 V19 H4 Z M12,16.5 A3,3 0 1 0 12.01,16.5 Z'
$script:popup = $null
$script:cc = @{ Open = $false }
$script:ccDrag = $false
$logoFile = Join-Path $DataDir 'logo.png'                       # your own logo (chosen in the app: About > Top bar logo)
if (-not (Test-Path $logoFile)) { $logoFile = Join-Path $PSScriptRoot 'assets\app-mark-white.png' }

function Add-Hover($el) {
    $el.Add_MouseEnter({ param($s, $e) $s.Background = New-Brush '#40FFFFFF' })
    $el.Add_MouseLeave({ param($s, $e) $s.Background = [Windows.Media.Brushes]::Transparent })
}

# ---------------------------------------------------------------- the bar
function Build-TopBar {
    $sw = [Windows.SystemParameters]::PrimaryScreenWidth
    $bar = New-Object Windows.Controls.Border
    $bar.Width = $sw; $bar.Height = 30; $bar.Background = $cardBg; $bar.BorderBrush = $cardEdge
    $bar.BorderThickness = New-Object Windows.Thickness -ArgumentList 0, 0, 0, 1
    $grid = New-Object Windows.Controls.Grid
    foreach ($w in 'Auto', '*', 'Auto') {
        $c = New-Object Windows.Controls.ColumnDefinition
        $c.Width = $(if ($w -eq 'Auto') { [Windows.GridLength]::Auto } else { New-Object Windows.GridLength -ArgumentList 1, ([Windows.GridUnitType]::Star) })
        [void]$grid.ColumnDefinitions.Add($c)
    }
    # left: logo + labels
    $left = New-Object Windows.Controls.StackPanel; $left.Orientation = 'Horizontal'; $left.VerticalAlignment = 'Center'; $left.Margin = New-Object Windows.Thickness -ArgumentList 6, 0, 0, 0
    $logo = New-Object Windows.Controls.Border; $logo.Background = [Windows.Media.Brushes]::Transparent; $logo.CornerRadius = New-Object Windows.CornerRadius -ArgumentList 6
    $logo.Padding = New-Object Windows.Thickness -ArgumentList 10, 4, 10, 4
    if (Test-Path $logoFile) {
        $bi = New-Object Windows.Media.Imaging.BitmapImage
        $bi.BeginInit(); $bi.UriSource = New-Object Uri -ArgumentList $logoFile; $bi.CacheOption = 'OnLoad'; $bi.EndInit(); $bi.Freeze()
        $img = New-Object Windows.Controls.Image; $img.Source = $bi; $img.Height = 15; $img.Stretch = 'Uniform'
        [Windows.Media.RenderOptions]::SetBitmapScalingMode($img, 'HighQuality')
        $logo.Child = $img
    } else { $logo.Child = (New-Text 'AR' 14 $white 'Bold') }
    Make-Clickable $logo 'top:appmenu'; Add-Hover $logo
    $homeLbl = New-Text 'Home' 13 $white 'Bold'; $homeLbl.VerticalAlignment = 'Center'; $homeLbl.Margin = New-Object Windows.Thickness -ArgumentList 8, 0, 14, 0
    $dash = New-Object Windows.Controls.Border; $dash.Background = [Windows.Media.Brushes]::Transparent; $dash.CornerRadius = New-Object Windows.CornerRadius -ArgumentList 6
    $dash.Padding = New-Object Windows.Thickness -ArgumentList 8, 4, 8, 4; $dash.Child = (New-Text 'Dashboard' 12.5 $dim 'Normal')
    Make-Clickable $dash 'top:dash'; Add-Hover $dash
    foreach ($e in $logo, $homeLbl, $dash) { [void]$left.Children.Add($e) }
    [Windows.Controls.Grid]::SetColumn($left, 0); [void]$grid.Children.Add($left)
    # right: status items
    $right = New-Object Windows.Controls.StackPanel; $right.Orientation = 'Horizontal'; $right.VerticalAlignment = 'Center'; $right.Margin = New-Object Windows.Thickness -ArgumentList 0, 0, 8, 0
    function New-BarItem($child, [string]$tag) {
        $b = New-Object Windows.Controls.Border; $b.Background = [Windows.Media.Brushes]::Transparent; $b.CornerRadius = New-Object Windows.CornerRadius -ArgumentList 6
        $b.Padding = New-Object Windows.Thickness -ArgumentList 8, 4, 8, 4; $b.Child = $child
        if ($tag) { Make-Clickable $b $tag; Add-Hover $b }
        $b
    }
    $cc = New-BarItem (New-Icon 'Sliders' 16 $white) 'top:cc'
    $wifi = New-BarItem (New-Icon 'Network' 16 $white) 'url:ms-settings:network-wifi'
    $batText = New-Text '' 12.5 $white 'Normal'; $batText.VerticalAlignment = 'Center'
    $batRow = New-Object Windows.Controls.StackPanel; $batRow.Orientation = 'Horizontal'
    $bolt = New-Icon 'Bolt' 14 $white; $bolt.VerticalAlignment = 'Center'; $bolt.Margin = New-Object Windows.Thickness -ArgumentList 0, 0, 4, 0
    [void]$batRow.Children.Add($bolt); [void]$batRow.Children.Add($batText)
    $bat = New-BarItem $batRow 'url:ms-settings:batterysaver'
    $vol = New-BarItem (New-Icon 'Volume' 16 $white) 'top:cc'
    $clock = New-Text '' 12.5 $white 'SemiBold'; $clock.VerticalAlignment = 'Center'
    $time = New-BarItem $clock 'url:ms-settings:dateandtime'
    foreach ($e in $cc, $wifi, $bat, $vol, $time) { [void]$right.Children.Add($e) }
    [Windows.Controls.Grid]::SetColumn($right, 2); [void]$grid.Children.Add($right)
    $bar.Child = $grid
    $ui.TopBar = @{ Clock = $clock; Bat = $batText }
    $bar
}
function Update-TopBar {
    $k = $ui.TopBar
    $k.Clock.Text = (Get-Date).ToString('ddd d MMM  HH:mm')
    $p = [DW]::Power()
    $k.Bat.Text = $(if ($p[0] -lt 0) { 'AC' } else { ('{0}%' -f $p[0]) })
    if ($script:popup -and -not $script:popup.IsActive -and ([DateTime]::UtcNow - $script:popupAt).TotalSeconds -gt 1.5) { Close-Popup }      # safety net if Windows did not hand it focus
    Update-ControlCenter
}

# ---------------------------------------------------------------- popups (frosted glass, close when you click away)
function Close-Popup {
    $p = $script:popup; $script:popup = $null; $script:cc.Open = $false
    if ($p) { try { $p.Close() } catch { } }
    Update-Wants
}
function Open-GlassPopup($content, [double]$w, [double]$x, [double]$y) {
    Close-Popup
    $content.Measure((New-Object Windows.Size -ArgumentList $w, ([double]::PositiveInfinity)))
    $h = [Math]::Ceiling($content.DesiredSize.Height)
    $p = New-Object Windows.Window
    $p.WindowStyle = 'None'; $p.AllowsTransparency = $false; $p.Background = [Windows.Media.Brushes]::Transparent
    $chrome = New-Object System.Windows.Shell.WindowChrome
    $chrome.GlassFrameThickness = New-Object Windows.Thickness -ArgumentList -1; $chrome.CaptionHeight = 0
    $chrome.ResizeBorderThickness = New-Object Windows.Thickness -ArgumentList 0; $chrome.UseAeroCaptionButtons = $false
    [System.Windows.Shell.WindowChrome]::SetWindowChrome($p, $chrome)
    $p.ShowInTaskbar = $false; $p.ResizeMode = 'NoResize'; $p.Topmost = $true; $p.Title = 'DeskPopup'
    $p.Width = $w; $p.Height = $h; $p.Left = $x; $p.Top = $y; $p.Content = $content
    $p.Add_Deactivated({ param($s, $e) try { $s.Close() } catch { } })
    $p.Add_Closed({ param($s, $e) if ([object]::ReferenceEquals($script:popup, $s)) { $script:popup = $null; $script:cc.Open = $false; Update-Wants } })
    $script:popup = $p
    $script:popupAt = [DateTime]::UtcNow
    $p.Show()
    $hw = (New-Object Windows.Interop.WindowInteropHelper -ArgumentList $p).Handle
    [Windows.Interop.HwndSource]::FromHwnd($hw).CompositionTarget.BackgroundColor = [Windows.Media.Colors]::Transparent
    $sc = [Windows.Media.VisualTreeHelper]::GetDpi($p).DpiScaleX
    [DW]::Blur($hw); [DW]::RoundShape($hw, [int][Math]::Round($w * $sc), [int][Math]::Round($h * $sc), [int][Math]::Round(16 * $sc))
    [void]$p.Activate()
}
function New-GlassCard([double]$pad) {
    $b = New-Object Windows.Controls.Border
    $b.Background = $cardBg; $b.BorderBrush = $cardEdge; $b.BorderThickness = New-Object Windows.Thickness -ArgumentList 1.2
    $b.CornerRadius = New-Object Windows.CornerRadius -ArgumentList 16; $b.Padding = New-Object Windows.Thickness -ArgumentList $pad
    $b
}

# ---------------------------------------------------------------- the logo menu
function New-MenuItem([string]$text, [string]$tag, [string]$icon) {
    $b = New-Object Windows.Controls.Border; $b.Background = [Windows.Media.Brushes]::Transparent
    $b.CornerRadius = New-Object Windows.CornerRadius -ArgumentList 7; $b.Padding = New-Object Windows.Thickness -ArgumentList 12, 7, 12, 7
    $b.Margin = New-Object Windows.Thickness -ArgumentList 6, 1, 6, 1
    $row = New-Object Windows.Controls.StackPanel; $row.Orientation = 'Horizontal'
    $ic = New-Icon $icon 16 $white; $ic.VerticalAlignment = 'Center'; $ic.Margin = New-Object Windows.Thickness -ArgumentList 0, 0, 12, 0
    $tx = New-Text $text 13.5 $white 'Normal'; $tx.VerticalAlignment = 'Center'
    [void]$row.Children.Add($ic); [void]$row.Children.Add($tx); $b.Child = $row
    Make-Clickable $b $tag; Add-Hover $b
    $b
}
function New-MenuSep {
    $r = New-Object Windows.Shapes.Rectangle; $r.Height = 1; $r.Fill = New-Brush '#33FFFFFF'; $r.Margin = New-Object Windows.Thickness -ArgumentList 16, 6, 16, 6
    $r
}
function Build-AppMenu {
    $card = New-GlassCard 0; $card.Padding = New-Object Windows.Thickness -ArgumentList 0, 8, 0, 8; $card.Width = 250
    $sp = New-Object Windows.Controls.StackPanel
    $items = @(
        @('About This PC', 'top:about', 'Monitor'), @('System Settings...', 'top:settings', 'Gear'), @('Control Center...', 'top:cc', 'Sliders'),
        @('Open Dashboard...', 'top:dash', 'List'), @('Task Manager', 'top:taskmgr', 'Chip'), $null,
        @('Sleep', 'top:sleep', 'Moon'), @('Restart...', 'top:restart', 'Reset'), @('Shut Down...', 'top:shutdown', 'Bolt'), $null,
        @('Lock Screen', 'top:lock', 'Calendar'), @('Sign Out...', 'top:signout', 'Pin')
    )
    foreach ($i in $items) { if ($i) { [void]$sp.Children.Add((New-MenuItem $i[0] $i[1] $i[2])) } else { [void]$sp.Children.Add((New-MenuSep)) } }
    $card.Child = $sp
    $card
}
function Show-AppMenu { Open-GlassPopup (Build-AppMenu) 250 8 34 }

# ---------------------------------------------------------------- Control Center
function New-Tile([string]$icon, [string]$label, [string]$tag) {
    $b = New-Object Windows.Controls.Border; $b.Background = New-Brush '#26FFFFFF'; $b.CornerRadius = New-Object Windows.CornerRadius -ArgumentList 12
    $b.Padding = New-Object Windows.Thickness -ArgumentList 12, 10, 12, 10; $b.Margin = New-Object Windows.Thickness -ArgumentList 3
    $sp = New-Object Windows.Controls.StackPanel
    $ic = New-Icon $icon 20 $white; $ic.HorizontalAlignment = 'Left'
    $tx = New-Text $label 12.5 $white 'SemiBold'; $tx.Margin = New-Object Windows.Thickness -ArgumentList 0, 8, 0, 0
    [void]$sp.Children.Add($ic); [void]$sp.Children.Add($tx); $b.Child = $sp
    Make-Clickable $b $tag
    $b.Add_MouseEnter({ param($s, $e) $s.Background = New-Brush '#3CFFFFFF' }); $b.Add_MouseLeave({ param($s, $e) $s.Background = New-Brush '#26FFFFFF' })
    $b
}
function New-CcSlider([string]$icon, [string]$key) {
    $bar = New-Bar 38
    $bar.Root.Background = [Windows.Media.Brushes]::Transparent; $bar.Root.Tag = $key; $bar.Root.Cursor = [Windows.Input.Cursors]::Hand
    $ic = New-Icon $icon 18 $white; $ic.HorizontalAlignment = 'Left'; $ic.VerticalAlignment = 'Center'; $ic.Margin = New-Object Windows.Thickness -ArgumentList 12, 0, 0, 0; $ic.IsHitTestVisible = $false
    [Windows.Controls.Grid]::SetColumnSpan($ic, 2); [void]$bar.Root.Children.Add($ic)
    $bar.Root.Add_MouseLeftButtonDown({ param($s, $e) $e.Handled = $true; [void]$s.CaptureMouse(); Cc-Slide $s $e $false })
    $bar.Root.Add_MouseMove({ param($s, $e) if ($s.IsMouseCaptured) { Cc-Slide $s $e $false } })
    $bar.Root.Add_MouseLeftButtonUp({ param($s, $e) if ($s.IsMouseCaptured) { Cc-Slide $s $e $true; $s.ReleaseMouseCapture() }; $e.Handled = $true })
    $bar
}
function Cc-Slide($s, $e, [bool]$final) {
    $f = [Math]::Max(0.0, [Math]::Min(1.0, $e.GetPosition($s).X / [Math]::Max(1, $s.ActualWidth)))
    $script:ccDrag = -not $final
    if ($s.Tag -eq 'cc.vol') { [AudioVol]::SetVolume([float]$f); Set-Bar $script:cc.Vol $f $barBlue }
    else { Set-Bar $script:cc.Bri $f $barBlue; if ($final) { $script:sync.BriSet = [int]($f * 100) } }
}
function Build-ControlCenter {
    $card = New-GlassCard 12; $card.Width = 340
    $sp = New-Object Windows.Controls.StackPanel
    $title = New-Text 'Control Center' 12 $dim 'Bold'; $title.Margin = New-Object Windows.Thickness -ArgumentList 6, 2, 0, 8
    [void]$sp.Children.Add($title)
    $grid = New-Object Windows.Controls.Primitives.UniformGrid; $grid.Columns = 2
    foreach ($t in @(@('Network', 'Wi-Fi', 'url:ms-settings:network-wifi'), @('Bluetooth', 'Bluetooth', 'url:ms-settings:bluetooth'),
                     @('Moon', 'Focus', 'url:ms-settings:quietmomentshome'), @('Sun', 'Night light', 'url:ms-settings:nightlight'))) {
        [void]$grid.Children.Add((New-Tile $t[0] $t[1] $t[2]))
    }
    [void]$sp.Children.Add($grid)
    # sliders
    $vol = New-CcSlider 'Volume' 'cc.vol'; $bri = New-CcSlider 'Sun' 'cc.bri'
    $vol.Root.Margin = New-Object Windows.Thickness -ArgumentList 3, 8, 3, 0; $bri.Root.Margin = New-Object Windows.Thickness -ArgumentList 3, 8, 3, 0
    $script:cc.Vol = $vol; $script:cc.Bri = $bri
    $r = [AudioVol]::Read(); Set-Bar $vol $(if ($r[0] -ge 0) { $r[0] } else { 0.5 }) $barBlue
    $b0 = $script:sync.Bri; Set-Bar $bri $(if ($null -ne $b0 -and $b0 -ge 0) { $b0 / 100.0 } else { 0.5 }) $barBlue
    [void]$sp.Children.Add((New-Text 'Sound' 11.5 $dim 'SemiBold')); $sp.Children[$sp.Children.Count - 1].Margin = New-Object Windows.Thickness -ArgumentList 8, 10, 0, 0
    [void]$sp.Children.Add($vol.Root)
    [void]$sp.Children.Add((New-Text 'Display' 11.5 $dim 'SemiBold')); $sp.Children[$sp.Children.Count - 1].Margin = New-Object Windows.Thickness -ArgumentList 8, 10, 0, 0
    [void]$sp.Children.Add($bri.Root)
    # now playing
    $np = New-Object Windows.Controls.Border; $np.Background = New-Brush '#26FFFFFF'; $np.CornerRadius = New-Object Windows.CornerRadius -ArgumentList 12
    $np.Padding = New-Object Windows.Thickness -ArgumentList 12, 8, 6, 8; $np.Margin = New-Object Windows.Thickness -ArgumentList 3, 12, 3, 3
    $g = New-Object Windows.Controls.Grid
    $c0 = New-Object Windows.Controls.ColumnDefinition; $c0.Width = New-Object Windows.GridLength -ArgumentList 1, ([Windows.GridUnitType]::Star)
    $c1 = New-Object Windows.Controls.ColumnDefinition; $c1.Width = [Windows.GridLength]::Auto
    [void]$g.ColumnDefinitions.Add($c0); [void]$g.ColumnDefinitions.Add($c1)
    $txt = New-Object Windows.Controls.StackPanel; $txt.VerticalAlignment = 'Center'
    $mt = New-Text 'Nothing playing' 13 $white 'SemiBold'; $ma = New-Text '' 11.5 $dim 'Normal'
    [void]$txt.Children.Add($mt); [void]$txt.Children.Add($ma)
    $ctl = New-Object Windows.Controls.StackPanel; $ctl.Orientation = 'Horizontal'
    $prev = New-IconButton 'Prev' 16 'media.prev' $white; $play = New-IconButton 'Play' 18 'media.toggle' $white
    $pause = New-IconButton 'Pause' 18 'media.toggle' $white; $pause.Visibility = 'Collapsed'; $next = New-IconButton 'Next' 16 'media.next' $white
    foreach ($e in $prev, $play, $pause, $next) { [void]$ctl.Children.Add($e) }
    [Windows.Controls.Grid]::SetColumn($ctl, 1); [void]$g.Children.Add($txt); [void]$g.Children.Add($ctl); $np.Child = $g
    $script:cc.MTitle = $mt; $script:cc.MArtist = $ma; $script:cc.Play = $play; $script:cc.Pause = $pause
    [void]$sp.Children.Add($np)
    # shortcuts
    $grid2 = New-Object Windows.Controls.Primitives.UniformGrid; $grid2.Columns = 3
    foreach ($t in @(@('Display', 'Display', 'url:ms-settings:display'), @('Volume', 'Sound', 'url:ms-settings:sound'), @('Camera', 'Screenshot', 'url:ms-screenclip:'))) {
        [void]$grid2.Children.Add((New-Tile $t[0] $t[1] $t[2]))
    }
    [void]$sp.Children.Add($grid2)
    $card.Child = $sp
    $card
}
function Show-ControlCenter {
    Open-GlassPopup (Build-ControlCenter) 340 ([Windows.SystemParameters]::PrimaryScreenWidth - 350) 34
    $script:cc.Open = $true
    $script:sync.WantMedia = $true; $script:sync.WantBri = $true          # live song and brightness while it is open
}
function Update-ControlCenter {
    if (-not $script:popup -or -not $script:cc.Open) { return }
    if (-not $script:ccDrag) {
        $r = [AudioVol]::Read(); if ($r[0] -ge 0) { Set-Bar $script:cc.Vol $(if ($r[1] -ge 0.5) { 0.001 } else { $r[0] }) $barBlue }
        $b = $script:sync.Bri; if ($null -ne $b -and $b -ge 0) { Set-Bar $script:cc.Bri ($b / 100.0) $barBlue }
    }
    $m = $script:sync.Media
    if ($m -and $m.Has -and $m.Title) {
        $script:cc.MTitle.Text = [string]$m.Title; $script:cc.MArtist.Text = [string]$m.Artist
        $playing = ($m.Status -eq 'Playing')
        $script:cc.Play.Visibility = $(if ($playing) { 'Collapsed' } else { 'Visible' }); $script:cc.Pause.Visibility = $(if ($playing) { 'Visible' } else { 'Collapsed' })
    } else { $script:cc.MTitle.Text = 'Nothing playing'; $script:cc.MArtist.Text = ''; $script:cc.Play.Visibility = 'Visible'; $script:cc.Pause.Visibility = 'Collapsed' }
}

# ---------------------------------------------------------------- what the menu items do
function Confirm-Power([string]$title, [string]$text) { [Windows.MessageBox]::Show($text, $title, 'YesNo', 'Warning') -eq 'Yes' }
function Invoke-TopAction([string]$name) {
    if ($name -eq 'appmenu' -or $name -eq 'cc') {
        $same = $script:popup -and ($script:popupKind -eq $name)
        Close-Popup
        if (-not $same) { if ($name -eq 'appmenu') { Show-AppMenu } else { Show-ControlCenter }; $script:popupKind = $name }
        return
    }
    Close-Popup
    switch ($name) {
        'about'    { Start-Process 'ms-settings:about' }
        'settings' { Start-Process 'ms-settings:' }
        'dash'     { Show-Dashboard 'Overview' }
        'taskmgr'  { Start-Process 'taskmgr.exe' }
        'sleep'    { Add-Type -AssemblyName System.Windows.Forms; [void][Windows.Forms.Application]::SetSuspendState('Suspend', $false, $false) }
        'lock'     { Start-Process 'rundll32.exe' -ArgumentList 'user32.dll,LockWorkStation' }
        'restart'  { if (Confirm-Power 'Restart' "Restart this PC now?`n`nOpen apps are asked to close and may ask you to save. Anything unsaved can be lost.") { Start-Process 'shutdown.exe' -ArgumentList '/r /t 0' } }
        'shutdown' { if (Confirm-Power 'Shut Down' "Shut down this PC now?`n`nOpen apps are asked to close and may ask you to save. Anything unsaved can be lost.") { Start-Process 'shutdown.exe' -ArgumentList '/s /t 0' } }
        'signout'  { if (Confirm-Power 'Sign Out' "Sign out of Windows now?`n`nOpen apps are asked to close and may ask you to save. Anything unsaved can be lost.") { Start-Process 'shutdown.exe' -ArgumentList '/l' } }
    }
}

# the bar is registered like a widget so the dashboard can switch it on and off (it is not draggable and ignores the grid layout)
$topDefs = @(
    @{ Name = 'TopBar'; Title = 'Top bar'; Desc = 'Menu bar on the home-screen desktop: logo menu (power options) and Control Center'; W = [Windows.SystemParameters]::PrimaryScreenWidth; H = 30; Anchor = 'TL'; X = 0; Y = 0; Every = 1; Bar = $true; Build = { Build-TopBar }; Update = { Update-TopBar } }
)

