# Desk Studio: the customizer window (dot-sourced by desk-widgets.ps1 after the widget style).
# It gives the dashboard one quiet monochrome look whatever the widget style is: a grouped side bar, pages that fade in,
# no visible scroll bars (the mouse wheel still scrolls), pill buttons, segmented choices and colour swatches.
# The pages from dashboard.ps1 / taskbar-page.ps1 / island-page.ps1 / jarvis-page.ps1 are reused; Home, Clock and About are new,
# and Widgets, Wallpaper and Icons get richer versions here.

$script:ink = New-Brush '#FFF5F5F7'; $script:sub = New-Brush '#FF8E8E93'; $script:mute = New-Brush '#FF5C5C62'
$script:hair = New-Brush '#14FFFFFF'; $script:tileBg = New-Brush '#0AFFFFFF'
$script:iconFont = New-Object Windows.Media.FontFamily 'Segoe Fluent Icons, Segoe MDL2 Assets'
$script:dashBg = @('#EE111114', '#F00D0D10', '#F20B0B0D')

$dashXaml = @'
<ResourceDictionary xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml">
  <Style TargetType="TextBlock"><Setter Property="Foreground" Value="#FFF5F5F7"/><Setter Property="FontFamily" Value="Segoe UI Variable Text, Segoe UI"/></Style>
  <Style TargetType="Button">
    <Setter Property="Foreground" Value="#FFF5F5F7"/><Setter Property="Padding" Value="16,8"/><Setter Property="Cursor" Value="Hand"/><Setter Property="FontSize" Value="12.5"/>
    <Setter Property="FontFamily" Value="Segoe UI Variable Text, Segoe UI"/><Setter Property="FontWeight" Value="SemiBold"/>
    <Setter Property="Template"><Setter.Value>
      <ControlTemplate TargetType="Button">
        <Border x:Name="b" Background="#16FFFFFF" CornerRadius="17" Padding="{TemplateBinding Padding}">
          <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
        </Border>
        <ControlTemplate.Triggers>
          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#26FFFFFF"/></Trigger>
          <Trigger Property="IsPressed" Value="True"><Setter TargetName="b" Property="Background" Value="#33FFFFFF"/></Trigger>
          <Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.4"/></Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate>
    </Setter.Value></Setter>
  </Style>
  <Style x:Key="Primary" TargetType="Button">
    <Setter Property="Foreground" Value="#FF0C0C0E"/><Setter Property="Padding" Value="18,8"/><Setter Property="Cursor" Value="Hand"/><Setter Property="FontSize" Value="12.5"/>
    <Setter Property="FontFamily" Value="Segoe UI Variable Text, Segoe UI"/><Setter Property="FontWeight" Value="SemiBold"/>
    <Setter Property="Template"><Setter.Value>
      <ControlTemplate TargetType="Button">
        <Border x:Name="b" Background="#FFF5F5F7" CornerRadius="17" Padding="{TemplateBinding Padding}">
          <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
        </Border>
        <ControlTemplate.Triggers>
          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#FFDCDCE0"/></Trigger>
          <Trigger Property="IsPressed" Value="True"><Setter TargetName="b" Property="Background" Value="#FFC4C4C9"/></Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate>
    </Setter.Value></Setter>
  </Style>
  <Style TargetType="TextBox">
    <Setter Property="Foreground" Value="#FFF5F5F7"/><Setter Property="CaretBrush" Value="White"/><Setter Property="Padding" Value="10,7"/>
    <Setter Property="SelectionBrush" Value="#FF8E8E93"/><Setter Property="FontFamily" Value="Segoe UI Variable Text, Segoe UI"/>
    <Setter Property="Template"><Setter.Value>
      <ControlTemplate TargetType="TextBox">
        <Border x:Name="b" Background="#0FFFFFFF" BorderBrush="#1AFFFFFF" BorderThickness="1" CornerRadius="10">
          <ScrollViewer x:Name="PART_ContentHost" Margin="{TemplateBinding Padding}"/>
        </Border>
        <ControlTemplate.Triggers>
          <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="b" Property="BorderBrush" Value="#66FFFFFF"/></Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate>
    </Setter.Value></Setter>
  </Style>
  <Style TargetType="CheckBox">
    <Setter Property="Foreground" Value="#FFF5F5F7"/><Setter Property="Cursor" Value="Hand"/>
    <Setter Property="Template"><Setter.Value>
      <ControlTemplate TargetType="CheckBox">
        <StackPanel Orientation="Horizontal" Background="Transparent">
          <Grid Width="40" Height="22" Margin="0,0,12,0" VerticalAlignment="Center">
            <Border x:Name="track" CornerRadius="11" Background="#26FFFFFF"/>
            <Ellipse x:Name="thumb" Width="16" Height="16" Fill="#FFF5F5F7" HorizontalAlignment="Left" Margin="3,0,0,0"/>
          </Grid>
          <ContentPresenter VerticalAlignment="Center"/>
        </StackPanel>
        <ControlTemplate.Triggers>
          <Trigger Property="IsChecked" Value="True">
            <Setter TargetName="track" Property="Background" Value="#FFF5F5F7"/>
            <Setter TargetName="thumb" Property="Fill" Value="#FF0C0C0E"/>
            <Setter TargetName="thumb" Property="HorizontalAlignment" Value="Right"/>
            <Setter TargetName="thumb" Property="Margin" Value="0,0,3,0"/>
          </Trigger>
          <Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.4"/></Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate>
    </Setter.Value></Setter>
  </Style>
  <Style TargetType="ListBox">
    <Setter Property="Background" Value="#08FFFFFF"/><Setter Property="BorderBrush" Value="#14FFFFFF"/><Setter Property="Foreground" Value="#FFF5F5F7"/>
  </Style>
  <Style TargetType="ListBoxItem">
    <Setter Property="Padding" Value="10,7"/><Setter Property="Foreground" Value="#FFF5F5F7"/><Setter Property="Cursor" Value="Hand"/>
    <Setter Property="Template"><Setter.Value>
      <ControlTemplate TargetType="ListBoxItem">
        <Grid Margin="0,1">
          <Border x:Name="b" Background="Transparent" CornerRadius="9"/>
          <Border x:Name="ind" Width="3" Height="16" CornerRadius="1.5" Background="#FFF5F5F7" HorizontalAlignment="Left" Visibility="Collapsed"/>
          <ContentPresenter Margin="{TemplateBinding Padding}"/>
        </Grid>
        <ControlTemplate.Triggers>
          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#0DFFFFFF"/></Trigger>
          <Trigger Property="IsSelected" Value="True"><Setter TargetName="b" Property="Background" Value="#17FFFFFF"/><Setter TargetName="ind" Property="Visibility" Value="Visible"/></Trigger>
          <Trigger Property="IsEnabled" Value="False"><Setter TargetName="b" Property="Background" Value="Transparent"/><Setter Property="Cursor" Value="Arrow"/></Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate>
    </Setter.Value></Setter>
  </Style>
  <Style TargetType="ScrollBar">
    <Setter Property="Width" Value="0"/><Setter Property="MinWidth" Value="0"/><Setter Property="Height" Value="0"/><Setter Property="MinHeight" Value="0"/>
    <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ScrollBar"><Grid/></ControlTemplate></Setter.Value></Setter>
  </Style>
  <Style TargetType="Slider">
    <Setter Property="Cursor" Value="Hand"/>
    <Setter Property="Template"><Setter.Value>
      <ControlTemplate TargetType="Slider">
        <Grid Height="24">
          <Border Height="4" CornerRadius="2" Background="#26FFFFFF" VerticalAlignment="Center"/>
          <Track x:Name="PART_Track">
            <Track.DecreaseRepeatButton>
              <RepeatButton Command="{x:Static Slider.DecreaseLarge}" Focusable="False">
                <RepeatButton.Template><ControlTemplate TargetType="RepeatButton"><Border Height="4" CornerRadius="2" Background="#FFF5F5F7" VerticalAlignment="Center"/></ControlTemplate></RepeatButton.Template>
              </RepeatButton>
            </Track.DecreaseRepeatButton>
            <Track.IncreaseRepeatButton>
              <RepeatButton Command="{x:Static Slider.IncreaseLarge}" Focusable="False">
                <RepeatButton.Template><ControlTemplate TargetType="RepeatButton"><Border Background="Transparent"/></ControlTemplate></RepeatButton.Template>
              </RepeatButton>
            </Track.IncreaseRepeatButton>
            <Track.Thumb>
              <Thumb><Thumb.Template><ControlTemplate TargetType="Thumb"><Ellipse Width="16" Height="16" Fill="#FFF5F5F7"/></ControlTemplate></Thumb.Template></Thumb>
            </Track.Thumb>
          </Track>
        </Grid>
      </ControlTemplate>
    </Setter.Value></Setter>
  </Style>
  <Style TargetType="ToolTip">
    <Setter Property="Foreground" Value="#FFF5F5F7"/><Setter Property="Background" Value="#FF1C1C20"/><Setter Property="BorderBrush" Value="#22FFFFFF"/>
  </Style>
</ResourceDictionary>
'@

# ---------------------------------------------------------------- building blocks
function D-Text([string]$t, [double]$size = 13, [string]$weight = 'Normal', $brush = $null) {
    $x = New-Object Windows.Controls.TextBlock; $x.Text = $t; $x.FontSize = $size; $x.FontWeight = [Windows.FontWeights]::$weight; $x.TextWrapping = 'Wrap'
    if ($brush) { $x.Foreground = $brush }
    $x
}
function D-Panel($child, [double]$pad = 18) {
    $b = New-Object Windows.Controls.Border
    $b.Background = $script:tileBg; $b.BorderBrush = $script:hair; $b.BorderThickness = New-Object Windows.Thickness -ArgumentList 1
    $b.CornerRadius = New-Object Windows.CornerRadius -ArgumentList 16; $b.Padding = New-Object Windows.Thickness -ArgumentList $pad
    $b.Child = $child; $b
}
function D-Title([string]$title, [string]$sub) {
    $sp = New-Object Windows.Controls.StackPanel
    $t = D-Text $title 30 'SemiBold'; $t.FontFamily = New-Object Windows.Media.FontFamily 'Segoe UI Variable Display, Segoe UI'
    [void]$sp.Children.Add($t)
    if ($sub) { $s = D-Text $sub 13 'Normal' $script:sub; $s.Margin = New-Object Windows.Thickness -ArgumentList 0, 6, 0, 0; $s.MaxWidth = 680; $s.HorizontalAlignment = 'Left'; [void]$sp.Children.Add($s) }
    $sp.Margin = New-Object Windows.Thickness -ArgumentList 0, 0, 0, 24
    $sp
}
function D-Head([string]$title, [string]$sub = '') {          # a small section heading inside a page
    $sp = New-Object Windows.Controls.StackPanel; $sp.Margin = New-Object Windows.Thickness -ArgumentList 2, 26, 0, 10
    [void]$sp.Children.Add((D-Text $title 15 'SemiBold'))
    if ($sub) { $s = D-Text $sub 12 'Normal' $script:sub; $s.Margin = New-Object Windows.Thickness -ArgumentList 0, 3, 0, 0; [void]$sp.Children.Add($s) }
    $sp
}
function D-Primary([string]$text, $onClick) {
    $b = D-Btn $text $onClick
    if ($script:dashRes) { $b.Style = $script:dashRes['Primary'] }
    $b
}
function New-Glyph([int]$code, [double]$size = 16, $brush = $null) {
    $t = New-Object Windows.Controls.TextBlock; $t.Text = [string][char]$code; $t.FontFamily = $script:iconFont; $t.FontSize = $size
    $t.VerticalAlignment = 'Center'; if ($brush) { $t.Foreground = $brush }
    $t
}
function New-Grid2([int]$cols) { $g = New-Object Windows.Controls.Primitives.UniformGrid; $g.Columns = $cols; $g }
function Set-Margin($el, [double]$l, [double]$t, [double]$r, [double]$b) { $el.Margin = New-Object Windows.Thickness -ArgumentList $l, $t, $r, $b; $el }

# a row: title and description on the left, a switch on the right. $onChange gets the new state.
function D-Toggle([string]$title, [string]$desc, [bool]$isOn, [scriptblock]$onChange, [string]$key = '') {
    $g = New-Object Windows.Controls.Grid
    $c0 = New-Object Windows.Controls.ColumnDefinition; $c1 = New-Object Windows.Controls.ColumnDefinition; $c1.Width = [Windows.GridLength]::Auto
    [void]$g.ColumnDefinitions.Add($c0); [void]$g.ColumnDefinitions.Add($c1)
    $sp = New-Object Windows.Controls.StackPanel; $sp.VerticalAlignment = 'Center'
    [void]$sp.Children.Add((D-Text $title 13.5 'SemiBold'))
    if ($desc) { $d = D-Text $desc 12 'Normal' $script:sub; $d.Margin = New-Object Windows.Thickness -ArgumentList 0, 2, 16, 0; [void]$sp.Children.Add($d) }
    $cb = New-Object Windows.Controls.CheckBox; $cb.IsChecked = $isOn; $cb.VerticalAlignment = 'Center'; $cb.Tag = @{ On = $onChange; Key = $key }
    $cb.Add_Click({ param($s, $e) try { & $s.Tag.On ([bool]$s.IsChecked) $s.Tag.Key } catch { Log-Error $_ } })
    [Windows.Controls.Grid]::SetColumn($cb, 1)
    [void]$g.Children.Add($sp); [void]$g.Children.Add($cb)
    $g | Add-Member -NotePropertyName Switch -NotePropertyValue $cb -Force
    $g
}

# segmented choice. $opts: @(@(label, value), ...). $pick gets the chosen value.
function Set-ChoiceLook($it) {
    $on = [bool]$it.Tag.On
    $it.Background = $(if ($on) { New-Brush '#FFF5F5F7' } elseif ($it.IsMouseOver) { New-Brush '#12FFFFFF' } else { [Windows.Media.Brushes]::Transparent })
    $it.Child.Foreground = $(if ($on) { New-Brush '#FF0C0C0E' } else { $script:ink })
}
function New-Choice([object[]]$opts, [string]$current, [scriptblock]$pick) {
    $box = New-Object Windows.Controls.Border; $box.Background = New-Brush '#0DFFFFFF'; $box.CornerRadius = New-Object Windows.CornerRadius -ArgumentList 12
    $box.Padding = New-Object Windows.Thickness -ArgumentList 3; $box.HorizontalAlignment = 'Left'
    $row = New-Object Windows.Controls.StackPanel; $row.Orientation = 'Horizontal'; $box.Child = $row
    $state = @{ Pick = $pick; Items = (New-Object Collections.ArrayList) }
    foreach ($o in $opts) {
        $it = New-Object Windows.Controls.Border; $it.CornerRadius = New-Object Windows.CornerRadius -ArgumentList 9
        $it.Padding = New-Object Windows.Thickness -ArgumentList 15, 6, 15, 7; $it.Cursor = [Windows.Input.Cursors]::Hand
        $it.Child = (D-Text ([string]$o[0]) 12.5 'SemiBold')
        $it.Tag = @{ Value = [string]$o[1]; State = $state; On = ([string]$o[1] -eq $current) }
        [void]$state.Items.Add($it); Set-ChoiceLook $it
        $it.Add_MouseEnter({ param($s, $e) Set-ChoiceLook $s }); $it.Add_MouseLeave({ param($s, $e) Set-ChoiceLook $s })
        $it.Add_MouseLeftButtonUp({ param($s, $e)
            $st = $s.Tag.State; foreach ($x in $st.Items) { $x.Tag.On = ($x -eq $s); Set-ChoiceLook $x }
            try { & $st.Pick $s.Tag.Value } catch { Log-Error $_ } })
        [void]$row.Children.Add($it)
    }
    $box
}
# colour dots. $opts: @(@(label, value, '#RRGGBB'), ...)
function Set-SwatchLook($it) { $it.Children[0].Stroke = $(if ($it.Tag.On) { $script:ink } elseif ($it.IsMouseOver) { New-Brush '#55FFFFFF' } else { [Windows.Media.Brushes]::Transparent }) }
function New-Swatches([object[]]$opts, [string]$current, [scriptblock]$pick) {
    $wrap = New-Object Windows.Controls.WrapPanel
    $state = @{ Pick = $pick; Items = (New-Object Collections.ArrayList) }
    foreach ($o in $opts) {
        $g = New-Object Windows.Controls.Grid; $g.Width = 36; $g.Height = 36; $g.Margin = New-Object Windows.Thickness -ArgumentList 0, 0, 8, 6
        $g.Cursor = [Windows.Input.Cursors]::Hand; $g.Background = [Windows.Media.Brushes]::Transparent; $g.ToolTip = [string]$o[0]
        $ring = New-Object Windows.Shapes.Ellipse; $ring.StrokeThickness = 2
        $dot = New-Object Windows.Shapes.Ellipse; $dot.Width = 26; $dot.Height = 26; $dot.Fill = New-Brush ([string]$o[2])
        $dot.Stroke = New-Brush '#22FFFFFF'; $dot.StrokeThickness = 1
        [void]$g.Children.Add($ring); [void]$g.Children.Add($dot)
        $g.Tag = @{ Value = [string]$o[1]; State = $state; On = ([string]$o[1] -eq $current) }
        [void]$state.Items.Add($g); Set-SwatchLook $g
        $g.Add_MouseEnter({ param($s, $e) Set-SwatchLook $s }); $g.Add_MouseLeave({ param($s, $e) Set-SwatchLook $s })
        $g.Add_MouseLeftButtonUp({ param($s, $e)
            $st = $s.Tag.State; foreach ($x in $st.Items) { $x.Tag.On = ($x -eq $s); Set-SwatchLook $x }
            try { & $st.Pick $s.Tag.Value } catch { Log-Error $_ } })
        [void]$wrap.Children.Add($g)
    }
    $wrap
}
# picture cards (scene, clock style, look). $cards: @(@{ Value; Visual; Label; Sub }, ...)
function Set-CardLook($c) {
    $c.BorderBrush = $(if ($c.Tag.On) { $script:ink } elseif ($c.IsMouseOver) { New-Brush '#33FFFFFF' } else { $script:hair })
}
function New-CardPicker([object[]]$cards, [string]$current, [scriptblock]$pick, [int]$cols = 3) {
    $grid = New-Grid2 $cols
    $state = @{ Pick = $pick; Items = (New-Object Collections.ArrayList) }
    foreach ($cd in $cards) {
        $c = New-Object Windows.Controls.Border; $c.CornerRadius = New-Object Windows.CornerRadius -ArgumentList 16; $c.BorderThickness = New-Object Windows.Thickness -ArgumentList 1.5
        $c.Background = $script:tileBg; $c.Padding = New-Object Windows.Thickness -ArgumentList 8; $c.Margin = New-Object Windows.Thickness -ArgumentList 0, 0, 12, 12
        $c.Cursor = [Windows.Input.Cursors]::Hand
        $sp = New-Object Windows.Controls.StackPanel
        if ($cd.Visual) { [void]$sp.Children.Add($cd.Visual) }
        $l = D-Text ([string]$cd.Label) 13.5 'SemiBold'; $l.Margin = New-Object Windows.Thickness -ArgumentList 6, 10, 6, 0; [void]$sp.Children.Add($l)
        if ($cd.Sub) { $u = D-Text ([string]$cd.Sub) 11.5 'Normal' $script:sub; $u.Margin = New-Object Windows.Thickness -ArgumentList 6, 2, 6, 6; [void]$sp.Children.Add($u) }
        $c.Child = $sp
        $c.Tag = @{ Value = [string]$cd.Value; State = $state; On = ([string]$cd.Value -eq $current) }
        [void]$state.Items.Add($c); Set-CardLook $c
        $c.Add_MouseEnter({ param($s, $e) Set-CardLook $s }); $c.Add_MouseLeave({ param($s, $e) Set-CardLook $s })
        $c.Add_MouseLeftButtonUp({ param($s, $e)
            $st = $s.Tag.State
            try { $ok = & $st.Pick $s.Tag.Value } catch { Log-Error $_; $ok = $false }
            if ($ok -ne $false) { foreach ($x in $st.Items) { $x.Tag.On = ($x -eq $s); Set-CardLook $x } } })
        [void]$grid.Children.Add($c)
    }
    $grid
}
function Select-Card($grid, [string]$value) { foreach ($x in $grid.Children) { $x.Tag.On = ($x.Tag.Value -eq $value); Set-CardLook $x } }
# a picture with rounded corners
function New-Thumb([string]$path, [double]$h = 120, [string]$fallback = '#FF1A1A1E') {
    $b = New-Object Windows.Controls.Border; $b.Height = $h; $b.CornerRadius = New-Object Windows.CornerRadius -ArgumentList 10
    if ($path -and (Test-Path -LiteralPath $path)) {
        try {
            $bi = New-Object Windows.Media.Imaging.BitmapImage
            $bi.BeginInit(); $bi.UriSource = New-Object Uri -ArgumentList $path; $bi.CacheOption = 'OnLoad'; $bi.DecodePixelWidth = 480; $bi.EndInit(); $bi.Freeze()
            $ib = New-Object Windows.Media.ImageBrush -ArgumentList $bi; $ib.Stretch = 'UniformToFill'; $b.Background = $ib
            return $b
        } catch { }
    }
    $b.Background = New-Brush $fallback; $b
}
function Invoke-Later([int]$ms, [scriptblock]$sb) {
    $t = New-Object Windows.Threading.DispatcherTimer; $t.Interval = [TimeSpan]::FromMilliseconds($ms); $t.Tag = $sb
    $t.Add_Tick({ param($s, $e) $s.Stop(); try { & $s.Tag } catch { Log-Error $_ } }); $t.Start()
}

# ---------------------------------------------------------------- the separate parts (each its own program)
$script:partInfo = [ordered]@{
    Wallpaper = @{ Script = 'desk-wallpaper.ps1'; Evt = 'DeskWallpaper.Stop'; Title = 'Live wallpaper'; Desc = 'Moving scenes or your own video'; Icon = 0xE91B; Page = 'Wallpaper' }
    Taskbar   = @{ Script = 'desk-taskbar.ps1'; Evt = 'DeskTaskbar.Stop'; Title = 'Taskbar style'; Desc = 'Clear, tinted or frosted taskbar'; Icon = 0xE7C4; Page = 'Taskbar' }
    Dock      = @{ Script = 'desk-dock.ps1'; Evt = 'DeskDock.Stop'; Title = 'Dock'; Desc = 'App dock at the bottom'; Icon = 0xE71D; Page = 'Dock' }
    Motion    = @{ Script = 'desk-motion.ps1'; Evt = 'DeskMotion.Stop'; Title = 'Window animations'; Desc = 'Genie, pop-in and zoom'; Icon = 0xE945; Page = 'Motion' }
    Glass     = @{ Script = 'desk-glass.ps1'; Evt = 'DeskGlass.Stop'; Title = 'App glass'; Desc = 'Frosted glass for Windows apps'; Icon = 0xE771; Page = 'Glass' }
}
function Test-Part([string]$p) { try { $h = [Threading.EventWaitHandle]::OpenExisting($script:partInfo[$p].Evt); $h.Dispose(); $true } catch { $false } }
# on = running now and started at every sign-in; off = stopped (it puts back what it changed) and not started
function Set-PartOn([string]$p, [bool]$on) {
    $i = $script:partInfo[$p]
    if ($on) { if (-not (Test-Part $p)) { Start-DeskScript $i.Script } } else { Start-DeskScript $i.Script '-Stop' }
    Set-AutoStart $p $on
}
# restart a running part so it picks up new settings (waits for the old one to close, without freezing the window)
function Restart-Part([string]$p) {
    if (-not (Test-Part $p)) { return }
    Start-DeskScript $script:partInfo[$p].Script '-Stop'
    $t = New-Object Windows.Threading.DispatcherTimer; $t.Interval = [TimeSpan]::FromMilliseconds(300)
    $t.Tag = @{ Part = $p; Until = (Get-Date).AddSeconds(10) }
    $t.Add_Tick({ param($s, $e)
        $p = $s.Tag.Part
        if (-not (Test-Part $p) -or (Get-Date) -gt $s.Tag.Until) { $s.Stop(); try { Start-DeskScript $script:partInfo[$p].Script } catch { Log-Error $_ } }
    })
    $t.Start()
}

# ---------------------------------------------------------------- Home
function Get-Greeting { $h = (Get-Date).Hour; if ($h -lt 5) { 'Good night' } elseif ($h -lt 12) { 'Good morning' } elseif ($h -lt 17) { 'Good afternoon' } else { 'Good evening' } }
function Build-PageHome {
    $page = New-Object Windows.Controls.StackPanel
    $inv = [Globalization.CultureInfo]::InvariantCulture
    # hero
    $hero = New-Object Windows.Controls.Border; $hero.CornerRadius = New-Object Windows.CornerRadius -ArgumentList 20; $hero.Padding = New-Object Windows.Thickness -ArgumentList 28, 26, 28, 26
    $hero.Background = New-Grad @('#1FFFFFFF', '#08FFFFFF') @(0, 1) 0 0 1 1; $hero.BorderBrush = $script:hair; $hero.BorderThickness = New-Object Windows.Thickness -ArgumentList 1
    $hs = New-Object Windows.Controls.StackPanel
    $kick = D-Text ((Get-Date).ToString('dddd, d MMMM', $inv).ToUpper()) 11 'SemiBold' $script:sub
    $script:dashUi.HomeHello = D-Text '' 32 'SemiBold'; $script:dashUi.HomeHello.FontFamily = New-Object Windows.Media.FontFamily 'Segoe UI Variable Display, Segoe UI'
    $script:dashUi.HomeHello.Margin = New-Object Windows.Thickness -ArgumentList 0, 6, 0, 0
    $lead = $(if ($script:cfg.Welcomed) { 'Make your desktop yours. Everything here can be switched off again, and nothing is changed for good.' }
              else { 'Welcome to ' + $AppInfo.Name + '. Pick a look below, then switch on the parts you like. Everything can be switched off again, and nothing is changed for good.' })
    $ld = D-Text $lead 13.5 'Normal' $script:sub; $ld.Margin = New-Object Windows.Thickness -ArgumentList 0, 8, 0, 0; $ld.MaxWidth = 600; $ld.HorizontalAlignment = 'Left'
    $hb = D-Row @((D-Primary 'Widgets' { Select-Nav 'Overview' }), (D-Btn 'Wallpaper' { Select-Nav 'Wallpaper' }), (D-Btn 'Taskbar' { Select-Nav 'Taskbar' }))
    $hb.Margin = New-Object Windows.Thickness -ArgumentList 0, 20, 0, 0
    foreach ($e in $kick, $script:dashUi.HomeHello, $ld, $hb) { [void]$hs.Children.Add($e) }
    $hero.Child = $hs
    [void]$page.Children.Add($hero)
    # looks
    [void]$page.Children.Add((D-Head 'Look' 'The style of the widgets on your desktop. Changing it restarts the widgets (about 15 seconds).'))
    $looks = @(
        @{ Value = 'Minimal'; Label = 'Minimal'; Sub = 'Quiet white text, big clock, Dynamic Island'; Visual = (New-LookArt 'Minimal') },
        @{ Value = 'Glass'; Label = 'Glass'; Sub = 'Frosted glass cards'; Visual = (New-LookArt 'Glass') },
        @{ Value = 'Jarvis'; Label = 'Jarvis HUD'; Sub = 'Rings and an arc-reactor core'; Visual = (New-LookArt 'Jarvis') }
    )
    $script:dashUi.HomeLooks = New-CardPicker $looks $script:theme {
        param($v)
        if ($v -eq $script:theme) { return $true }
        $a = [Windows.MessageBox]::Show("Switch the widgets to the $v look?`n`nThe widgets restart and this window opens again in about 15 seconds.", $AppInfo.Name, 'YesNo', 'Question')
        if ($a -ne 'Yes') { return $false }
        $script:cfg.Welcomed = $true; Set-WidgetTheme $v; $true
    } 3
    [void]$page.Children.Add($script:dashUi.HomeLooks)
    # quick switches
    [void]$page.Children.Add((D-Head 'Desktop' 'Switch a part on to run it now and every time you sign in. Switching it off puts back what it changed.'))
    $grid = New-Grid2 2; $script:dashUi.HomeTiles = @{}
    foreach ($p in $script:partInfo.Keys) {
        $i = $script:partInfo[$p]
        $tile = New-Object Windows.Controls.Grid
        $c0 = New-Object Windows.Controls.ColumnDefinition; $c0.Width = [Windows.GridLength]::Auto
        $c1 = New-Object Windows.Controls.ColumnDefinition; $c2 = New-Object Windows.Controls.ColumnDefinition; $c2.Width = [Windows.GridLength]::Auto
        foreach ($c in $c0, $c1, $c2) { [void]$tile.ColumnDefinitions.Add($c) }
        $ic = New-Object Windows.Controls.Border; $ic.Width = 38; $ic.Height = 38; $ic.CornerRadius = New-Object Windows.CornerRadius -ArgumentList 11
        $ic.Background = New-Brush '#14FFFFFF'; $ic.Child = (New-Glyph $i.Icon 17 $script:ink); $ic.Child.HorizontalAlignment = 'Center'
        $tx = New-Object Windows.Controls.StackPanel; $tx.VerticalAlignment = 'Center'; $tx.Margin = New-Object Windows.Thickness -ArgumentList 14, 0, 8, 0
        $tt = D-Text $i.Title 13.5 'SemiBold'; $st = D-Text $i.Desc 11.5 'Normal' $script:sub
        [void]$tx.Children.Add($tt); [void]$tx.Children.Add($st)
        $tx.Cursor = [Windows.Input.Cursors]::Hand; $tx.Background = [Windows.Media.Brushes]::Transparent; $tx.Tag = $i.Page
        $tx.Add_MouseLeftButtonUp({ param($s, $e) Select-Nav ([string]$s.Tag) })
        $cb = New-Object Windows.Controls.CheckBox; $cb.VerticalAlignment = 'Center'; $cb.Tag = $p
        $cb.Add_Click({ param($s, $e)
            try { Set-PartOn ([string]$s.Tag) ([bool]$s.IsChecked); Invoke-Later 3000 { Refresh-DashHome } } catch { Log-Error $_ } })
        [Windows.Controls.Grid]::SetColumn($tx, 1); [Windows.Controls.Grid]::SetColumn($cb, 2)
        foreach ($e in $ic, $tx, $cb) { [void]$tile.Children.Add($e) }
        $panel = D-Panel $tile 14; $panel.Margin = New-Object Windows.Thickness -ArgumentList 0, 0, 12, 12
        $script:dashUi.HomeTiles[$p] = @{ Switch = $cb; Status = $st; Desc = $i.Desc }
        [void]$grid.Children.Add($panel)
    }
    # the island as the sixth tile (it belongs to the widgets)
    $isl = D-Toggle 'Dynamic Island' 'Music, volume and timers at the top' $false { param($on) $script:cfg.Island = $on; Save-Settings; if ($on) { Start-Island } else { Stop-Island } }
    $script:dashUi.HomeIsland = $isl.Switch
    $ip = D-Panel $isl 14; $ip.Margin = New-Object Windows.Thickness -ArgumentList 0, 0, 12, 12; [void]$grid.Children.Add($ip)
    [void]$page.Children.Add($grid)
    $tip = D-Text 'Tip: right-click a widget for its own options, and drag a widget to move it. Open this window any time from the Start menu.' 12 'Normal' $script:mute
    $tip.Margin = New-Object Windows.Thickness -ArgumentList 2, 10, 0, 0; [void]$page.Children.Add($tip)
    if (-not $script:cfg.Welcomed -and -not $Snapshot) { $script:cfg.Welcomed = $true; Save-Settings }
    $page
}
function Refresh-DashHome {
    if (-not $script:dashUi.HomeHello) { return }
    $script:dashUi.HomeHello.Text = Get-Greeting
    foreach ($p in $script:dashUi.HomeTiles.Keys) {
        $t = $script:dashUi.HomeTiles[$p]; $run = Test-Part $p
        $t.Switch.IsChecked = $run
        $t.Status.Text = $(if ($run) { 'On' + [char]0x2002 + [char]0x00B7 + [char]0x2002 + $t.Desc } else { $t.Desc })
    }
    $script:dashUi.HomeIsland.IsChecked = (Test-IslandRunning) -or ($script:cfg.Island -eq $true)
    Select-Card $script:dashUi.HomeLooks $script:theme
}
# small drawings for the three looks (no screenshots, so they work on any PC)
function New-LookArt([string]$look) {
    $b = New-Object Windows.Controls.Border; $b.Height = 118; $b.CornerRadius = New-Object Windows.CornerRadius -ArgumentList 10; $b.ClipToBounds = $true
    $b.Background = New-Grad @('#FF2B3445', '#FF141820', '#FF0C0D11') @(0, 0.6, 1) 0 0 1 1
    $cv = New-Object Windows.Controls.Canvas; $cv.Width = 220; $cv.Height = 118
    $vb = New-Object Windows.Controls.Viewbox; $vb.Stretch = 'UniformToFill'; $vb.Child = $cv; $b.Child = $vb
    function Add-At($el, [double]$x, [double]$y) { [Windows.Controls.Canvas]::SetLeft($el, $x); [Windows.Controls.Canvas]::SetTop($el, $y); [void]$cv.Children.Add($el) }
    switch ($look) {
        'Minimal' {
            $p = New-Object Windows.Shapes.Rectangle; $p.Width = 44; $p.Height = 8; $p.RadiusX = 4; $p.RadiusY = 4; $p.Fill = New-Brush '#FF000000'; Add-At $p 88 6
            $t = D-Text (((Get-Date).DayOfWeek.ToString().ToUpper().ToCharArray()) -join ' ') 13 'Light'; $t.Foreground = $script:ink; Add-At $t 56 40
            $d = D-Text '- 10:23 PM -' 6.5 'SemiBold'; $d.Foreground = $script:ink; Add-At $d 91 62
            foreach ($x in 12, 186) { $r = New-Object Windows.Shapes.Rectangle; $r.Width = 22; $r.Height = 3; $r.Fill = New-Brush '#88FFFFFF'; Add-At $r $x 96 }
        }
        'Glass' {
            foreach ($spec in @(@(12, 12, 60, 40), @(12, 58, 60, 46), @(148, 12, 60, 40), @(148, 58, 60, 46))) {
                $r = New-Object Windows.Shapes.Rectangle; $r.Width = $spec[2]; $r.Height = $spec[3]; $r.RadiusX = 7; $r.RadiusY = 7
                $r.Fill = New-Brush '#26FFFFFF'; $r.Stroke = New-Brush '#40FFFFFF'; $r.StrokeThickness = 0.6; Add-At $r $spec[0] $spec[1]
            }
            $t = D-Text '10:23' 20 'Light'; $t.Foreground = $script:ink; Add-At $t 86 42
        }
        'Jarvis' {
            foreach ($rr in 34, 26, 17) {
                $e = New-Object Windows.Shapes.Ellipse; $e.Width = $rr * 2; $e.Height = $rr * 2; $e.Stroke = New-Brush '#CCFFFFFF'; $e.StrokeThickness = $(if ($rr -eq 26) { 2.4 } else { 0.8 })
                if ($rr -eq 34) { $e.StrokeDashArray = New-Object Windows.Media.DoubleCollection -ArgumentList (,[double[]]@(3, 2)) }
                Add-At $e (110 - $rr) (59 - $rr)
            }
            $c = New-Object Windows.Shapes.Ellipse; $c.Width = 12; $c.Height = 12; $c.Fill = New-Brush '#FFFFFFFF'; Add-At $c 104 53
        }
    }
    $b
}

# ---------------------------------------------------------------- Widgets (switch tiles)
function Refresh-DashOverview {
    $list = $script:dashUi.OverviewList; $list.Children.Clear()
    $grid = New-Grid2 2
    foreach ($d in $script:defs) {
        $row = D-Toggle $d.Title $d.Desc ([bool]$d.Window) { param($on, $k) Set-WidgetEnabled $k $on } $d.Name
        $p = D-Panel $row 14; $p.Margin = New-Object Windows.Thickness -ArgumentList 0, 0, 12, 12; $p.MinHeight = 70
        [void]$grid.Children.Add($p)
    }
    [void]$list.Children.Add($grid)
}

# ---------------------------------------------------------------- Clock
function Build-PageClock {
    $page = New-Object Windows.Controls.StackPanel
    [void]$page.Children.Add((D-Title 'Clock' 'The day, date and time in the middle of your desktop, in plain white.'))
    if ($script:theme -ne 'Minimal' -or -not (Get-Command Build-BigClock -ErrorAction SilentlyContinue)) {
        $f = New-Object Windows.Controls.StackPanel
        [void]$f.Children.Add((D-Text 'The centre clock is part of the Minimal look.' 13.5 'SemiBold'))
        [void]$f.Children.Add((Set-Margin (D-Text 'Switch to Minimal on the Home page to use it.' 12 'Normal' $script:sub) 0 4 0 0))
        [void]$f.Children.Add((Set-Margin (D-Btn 'Go to Home' { Select-Nav 'Home' }) 0 14 0 0))
        $f.Children[2].HorizontalAlignment = 'Left'
        [void]$page.Children.Add((D-Panel $f))
        return $page
    }
    $show = D-Toggle 'Show the clock' 'In the middle of the desktop, behind your windows' (Test-Enabled 'BigClock') { param($on) Set-WidgetEnabled 'BigClock' $on }
    $script:dashUi.ClockShow = $show.Switch
    [void]$page.Children.Add((D-Panel $show 16))
    [void]$page.Children.Add((D-Head 'Style'))
    # a small live picture of each style
    $saveStyle = $script:cfg.ClockStyle; $saveK = $ui.BigClock
    $cards = @()
    foreach ($spec in @(@('Words', 'Words', 'The day in wide letters'), @('Rounded', 'Rounded', 'Big rounded numbers'), @('Thin', 'Thin', 'Big thin numbers'))) {
        $script:cfg.ClockStyle = $spec[0]
        $vis = New-Object Windows.Controls.Border; $vis.Height = 130; $vis.CornerRadius = New-Object Windows.CornerRadius -ArgumentList 10
        $vis.Background = New-Grad @('#FF4A6A8F', '#FF22324A', '#FF10141C') @(0, 0.55, 1) 0 0 0.6 1
        try {
            $clk = Build-BigClock; Update-BigClock
            $vb = New-Object Windows.Controls.Viewbox; $vb.Stretch = 'Uniform'; $vb.Margin = New-Object Windows.Thickness -ArgumentList 10; $vb.Child = $clk
            $vis.Child = $vb
        } catch { Log-Error $_ }
        $cards += @{ Value = $spec[0]; Label = $spec[1]; Sub = $spec[2]; Visual = $vis }
    }
    $script:cfg.ClockStyle = $saveStyle; $ui.BigClock = $saveK
    $script:dashUi.ClockCards = New-CardPicker $cards (Get-ClockStyle) { param($v) Set-ClockStyle $v; $true } 3
    [void]$page.Children.Add($script:dashUi.ClockCards)
    $n = D-Text 'It follows your PC''s 12 or 24 hour setting and always sits in the middle of the main screen.' 12 'Normal' $script:mute
    [void]$page.Children.Add((Set-Margin $n 2 6 0 0))
    $page
}
function Refresh-DashClock {
    if ($script:dashUi.ClockShow) { $script:dashUi.ClockShow.IsChecked = [bool](Get-Def 'BigClock').Window }
    if ($script:dashUi.ClockCards) { Select-Card $script:dashUi.ClockCards (Get-ClockStyle) }
}

# ---------------------------------------------------------------- Wallpaper
function Get-WallScene { $s = [string]$script:cfg.WallScene; if (@('NightCamp', 'Flow', 'Video') -contains $s) { $s } else { 'NightCamp' } }
function Get-WallPalette { $s = [string]$script:cfg.WallPalette; if ($s) { $s } else { 'Midnight' } }
function Set-WallOption([string]$key, $value) {
    $script:cfg[$key] = $value; Save-Settings
    if (Test-Part 'Wallpaper') { Restart-Part 'Wallpaper'; $script:dashUi.WallNote.Text = 'Applying...'; Invoke-Later 3500 { $script:dashUi.WallNote.Text = '' } }
}
function Build-PageWallpaper {
    $page = New-Object Windows.Controls.StackPanel
    [void]$page.Children.Add((D-Title 'Wallpaper' 'A moving wallpaper behind your widgets and windows. Your own wallpaper picture is never changed: switch this off and it is back.'))
    $tg = D-Toggle 'Live wallpaper' 'Runs now and every time you sign in' (Test-Part 'Wallpaper') { param($on) Set-PartOn 'Wallpaper' $on; Invoke-Later 2500 { Refresh-DashWallpaper } }
    $script:dashUi.WallOn = $tg.Switch
    $script:dashUi.WallNote = D-Text '' 12 'Normal' $script:sub
    $top = New-Object Windows.Controls.StackPanel; [void]$top.Children.Add($tg); [void]$top.Children.Add((Set-Margin $script:dashUi.WallNote 0 6 0 0))
    [void]$page.Children.Add((D-Panel $top 16))
    # scenes
    [void]$page.Children.Add((D-Head 'Scene'))
    $a = Join-Path $PSScriptRoot 'assets'
    $vid = [string]$script:cfg.WallVideo
    $script:dashUi.WallFlowThumb = New-Thumb (Join-Path $a ('wall-flow-' + (Get-WallPalette).ToLower() + '.png')) 120
    $vidThumb = New-Thumb '' 120 '#FF16161A'
    $vg = New-Glyph 0xE714 26 $script:sub; $vg.HorizontalAlignment = 'Center'; $vidThumb.Child = $vg
    $script:dashUi.WallVidSub = $(if ($vid) { [IO.Path]::GetFileName($vid) } else { 'Pick an MP4 or WMV file' })
    $cards = @(
        @{ Value = 'NightCamp'; Label = 'Night Camp'; Sub = 'Stars, aurora and a campfire'; Visual = (New-Thumb (Join-Path $a 'wall-nightcamp.png') 120) },
        @{ Value = 'Flow'; Label = 'Flow'; Sub = 'Soft drifting colour'; Visual = $script:dashUi.WallFlowThumb },
        @{ Value = 'Video'; Label = 'Your video'; Sub = $script:dashUi.WallVidSub; Visual = $vidThumb }
    )
    $script:dashUi.WallCards = New-CardPicker $cards (Get-WallScene) {
        param($v)
        if ($v -eq 'Video' -and -not ($script:cfg.WallVideo -and (Test-Path -LiteralPath ([string]$script:cfg.WallVideo)))) { return (Select-WallVideo) }
        Set-WallOption 'WallScene' $v; $true
    } 3
    [void]$page.Children.Add($script:dashUi.WallCards)
    # flow colours
    $fl = New-Object Windows.Controls.StackPanel
    [void]$fl.Children.Add((D-Text 'Flow colours' 13.5 'SemiBold'))
    $sw = New-Swatches @(@('Midnight', 'Midnight', '#2A2F6E'), @('Ocean', 'Ocean', '#0E7C86'), @('Sunset', 'Sunset', '#D9822B'), @('Aurora', 'Aurora', '#1E9E7A'), @('Mono', 'Mono', '#3B3B42')) (Get-WallPalette) {
        param($v)
        $p = Join-Path (Join-Path $PSScriptRoot 'assets') ('wall-flow-' + $v.ToLower() + '.png')
        if (Test-Path $p) { $n = New-Thumb $p 120; $script:dashUi.WallFlowThumb.Background = $n.Background }
        Set-WallOption 'WallPalette' $v
    }
    [void]$fl.Children.Add((Set-Margin $sw 0 12 0 0))
    # video
    [void]$fl.Children.Add((Set-Margin (D-Text 'Your video' 13.5 'SemiBold') 0 14 0 0))
    $script:dashUi.WallVidName = D-Text $(if ($vid) { $vid } else { 'No video chosen yet.' }) 12 'Normal' $script:sub
    [void]$fl.Children.Add((Set-Margin $script:dashUi.WallVidName 0 4 0 0))
    [void]$fl.Children.Add((Set-Margin (D-Row @((D-Btn 'Choose a video...' { [void](Select-WallVideo) }))) 0 12 0 0))
    [void]$page.Children.Add((Set-Margin (D-Panel $fl) 0 0 12 0))
    # night camp
    $nc = New-Object Windows.Controls.StackPanel
    [void]$nc.Children.Add((D-Text 'Night Camp' 13.5 'SemiBold'))
    foreach ($spec in @(@('WallAurora', 'Aurora curtains'), @('WallMeteors', 'Shooting stars'), @('WallFireflies', 'Fireflies'))) {
        $t = D-Toggle $spec[1] '' ($script:cfg[$spec[0]] -ne $false) { param($on, $k) Set-WallOption $k $on } $spec[0]
        [void]$nc.Children.Add((Set-Margin $t 0 12 0 0))
    }
    [void]$nc.Children.Add((Set-Margin (D-Text 'Smoothness' 13.5 'SemiBold') 0 18 0 8))
    $fps = $(if ([int]$script:cfg.WallFps -ge 60) { '60' } else { '30' })
    [void]$nc.Children.Add((New-Choice @(@('Light (30 fps)', '30'), @('Smooth (60 fps)', '60')) $fps { param($v) Set-WallOption 'WallFps' ([int]$v) }))
    [void]$page.Children.Add((Set-Margin (D-Panel $nc) 0 12 12 0))
    $n = D-Text 'It pauses by itself while an app is maximized or full screen, so games and videos are not slowed down. Desktop icons sit under it (they still work).' 12 'Normal' $script:mute
    [void]$page.Children.Add((Set-Margin $n 2 12 0 0))
    $page
}
function Select-WallVideo {
    Add-Type -AssemblyName System.Windows.Forms
    $d = New-Object Windows.Forms.OpenFileDialog; $d.Title = 'Choose a video for the wallpaper'
    $d.Filter = 'Videos (*.mp4;*.wmv;*.mov;*.m4v;*.avi)|*.mp4;*.wmv;*.mov;*.m4v;*.avi'
    $d.InitialDirectory = [Environment]::GetFolderPath('MyVideos')
    if ($d.ShowDialog() -ne 'OK') { return $false }
    $script:cfg.WallVideo = $d.FileName; $script:dashUi.WallVidName.Text = $d.FileName
    Select-Card $script:dashUi.WallCards 'Video'
    $card = @($script:dashUi.WallCards.Children | Where-Object { $_.Tag.Value -eq 'Video' })[0]
    if ($card) { $card.Child.Children[2].Text = [IO.Path]::GetFileName($d.FileName) }
    Set-WallOption 'WallScene' 'Video'
    $true
}
function Refresh-DashWallpaper {
    if ($script:dashUi.WallOn) { $script:dashUi.WallOn.IsChecked = Test-Part 'Wallpaper' }
}

# ---------------------------------------------------------------- Icons: folder colour on top of the existing page
$script:origIconsPage = ${function:Build-PageIcons}
function Build-PageIcons {
    $page = & $script:origIconsPage
    $f = New-Object Windows.Controls.StackPanel
    [void]$f.Children.Add((D-Text 'Folder colour' 13.5 'SemiBold'))
    [void]$f.Children.Add((Set-Margin (D-Text 'Colours the folder icons of the theme. If the theme is applied, the new colour is applied too.' 12 'Normal' $script:sub) 0 3 0 0))
    $cur = $(if ($script:cfg.IconColor) { [string]$script:cfg.IconColor } else { 'Blue' })
    $sw = New-Swatches @(@('Blue', 'Blue', '#2F82EC'), @('Graphite', 'Graphite', '#6B717C'), @('Purple', 'Purple', '#7650E0'), @('Pink', 'Pink', '#DE5891'),
                         @('Green', 'Green', '#36AE58'), @('Orange', 'Orange', '#E9862A'), @('Yellow', 'Yellow', '#DFB042')) $cur { param($v) Set-IconColor $v }
    [void]$f.Children.Add((Set-Margin $sw 0 12 0 0))
    $script:dashUi.IconColorNote = D-Text '' 12 'Normal' $script:sub; [void]$f.Children.Add((Set-Margin $script:dashUi.IconColorNote 0 4 0 0))
    $at = $(if ($page.Children.Count -gt 2) { 2 } else { 1 })
    $page.Children.Insert($at, (Set-Margin (D-Panel $f) 0 12 0 0))
    $page
}
function Set-IconColor([string]$color) {
    $script:dashUi.IconColorNote.Text = 'Drawing the icons...'
    $script:dash.Dispatcher.Invoke([Action]{ }, [Windows.Threading.DispatcherPriority]::Render)
    $mk = Join-Path $PSScriptRoot 'icon-theme\make-icons.ps1'
    $p = Start-Process -FilePath "$env:windir\System32\WindowsPowerShell\v1.0\powershell.exe" -WindowStyle Hidden -Wait -PassThru `
        -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -File "' + $mk + '" -Color ' + $color)
    if ($p.ExitCode -ne 0) { $script:dashUi.IconColorNote.Text = 'The icons could not be drawn.'; return }
    $script:cfg.IconColor = $color; Save-Settings
    # show the new sheet
    $sheet = Join-Path $PSScriptRoot 'icon-theme\icons\sheet.png'
    foreach ($c in $script:dashPages['Icons'].Children) {
        if ($c -is [Windows.Controls.Border] -and $c.Child -is [Windows.Controls.Image]) {
            $bi = New-Object Windows.Media.Imaging.BitmapImage
            $bi.BeginInit(); $bi.UriSource = New-Object Uri -ArgumentList $sheet; $bi.CacheOption = 'OnLoad'; $bi.CreateOptions = 'IgnoreImageCache'; $bi.EndInit(); $bi.Freeze()
            $c.Child.Source = $bi
        }
    }
    if (Test-Path (Join-Path $DataDir 'icon-theme-backup.json')) {
        $script:dashUi.IconResult.Text = Run-IconScript '-Apply'
        $script:dashUi.IconColorNote.Text = $color + ' applied. Press "Refresh icons" to see it everywhere.'
    } else { $script:dashUi.IconColorNote.Text = $color + ' is ready. Apply the icon theme to use it.' }
}
function Refresh-DashIcons {
    $applied = Test-Path (Join-Path $DataDir 'icon-theme-backup.json')
    $script:dashUi.IconStatus.Text = 'Icon theme: ' + $(if ($applied) { 'applied' } else { 'not applied (your original icons)' })
}

# ---------------------------------------------------------------- About
function Test-SignInTask {
    try { $svc = New-Object -ComObject Schedule.Service; $svc.Connect(); [void]$svc.GetFolder([string][char]92).GetTask($AppInfo.Name); $true } catch { $false }
}
function Build-PageAbout {
    $page = New-Object Windows.Controls.StackPanel
    [void]$page.Children.Add((D-Title 'About' ''))
    $g = New-Object Windows.Controls.StackPanel; $g.Orientation = 'Horizontal'
    [void]$g.Children.Add((New-AppMark 56))
    $tx = New-Object Windows.Controls.StackPanel; $tx.VerticalAlignment = 'Center'; $tx.Margin = New-Object Windows.Thickness -ArgumentList 16, 0, 0, 0
    [void]$tx.Children.Add((D-Text $AppInfo.Name 20 'SemiBold'))
    [void]$tx.Children.Add((D-Text ('Version ' + $AppInfo.Version + $(if ($AppInfo.Installed) { '' } else { '  ' + [char]0x00B7 + '  development copy' })) 12 'Normal' $script:sub))
    [void]$tx.Children.Add((Set-Margin (D-Text 'Widgets, live wallpaper, icons, taskbar, dock and window effects for Windows 11.' 12 'Normal' $script:sub) 0 4 0 0))
    [void]$g.Children.Add($tx)
    [void]$page.Children.Add((D-Panel $g 20))
    # start-up
    [void]$page.Children.Add((D-Head 'General'))
    $gen = New-Object Windows.Controls.StackPanel
    $st = D-Toggle ('Start ' + $AppInfo.Name + ' when I sign in') 'The widgets and every part you switched on start by themselves' (Test-SignInTask) {
        param($on)
        $out = Join-Path $env:TEMP 'desk-studio-task.txt'
        $p = Start-Process -FilePath "$env:windir\System32\WindowsPowerShell\v1.0\powershell.exe" -WindowStyle Hidden -Wait -PassThru -RedirectStandardOutput $out `
            -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -File "' + (Join-Path $PSScriptRoot 'desk.ps1') + '" ' + $(if ($on) { '-EnableStartup' } else { '-DisableStartup' }))
        $script:dashUi.AboutStart.IsChecked = Test-SignInTask
    }
    $script:dashUi.AboutStart = $st.Switch
    [void]$gen.Children.Add($st)
    # top bar logo
    $lg = New-Object Windows.Controls.Grid
    $c0 = New-Object Windows.Controls.ColumnDefinition; $c1 = New-Object Windows.Controls.ColumnDefinition; $c1.Width = [Windows.GridLength]::Auto
    [void]$lg.ColumnDefinitions.Add($c0); [void]$lg.ColumnDefinitions.Add($c1)
    $lt = New-Object Windows.Controls.StackPanel
    [void]$lt.Children.Add((D-Text 'Top bar logo' 13.5 'SemiBold'))
    [void]$lt.Children.Add((Set-Margin (D-Text 'The picture at the left of the top bar (Minimal look). A white PNG on a clear background looks best.' 12 'Normal' $script:sub) 0 2 16 0))
    $lb = D-Row @((D-Btn 'Choose...' { Set-TopLogo $true }), (D-Btn 'Default' { Set-TopLogo $false }))
    $lb.VerticalAlignment = 'Center'; [Windows.Controls.Grid]::SetColumn($lb, 1)
    [void]$lg.Children.Add($lt); [void]$lg.Children.Add($lb)
    [void]$gen.Children.Add((Set-Margin $lg 0 18 0 0))
    [void]$page.Children.Add((D-Panel $gen 16))
    # maintenance
    [void]$page.Children.Add((D-Head 'Maintenance'))
    $m = New-Object Windows.Controls.StackPanel
    $r1 = D-Row @(
        (D-Btn 'Restart widgets' { Start-DeskScript 'desk.ps1' '-Restart -Open' }),
        (D-Btn 'Open settings folder' { Start-Process -FilePath "$env:windir\explorer.exe" -ArgumentList ('"' + $DataDir + '"') }),
        (D-Btn 'Open log' { $l = Join-Path $DataDir 'desk-widgets.log'; if (Test-Path $l) { Start-Process notepad.exe -ArgumentList ('"' + $l + '"') } else { [void][Windows.MessageBox]::Show('No problems were logged.', $AppInfo.Name) } }),
        (D-Btn 'Stop everything' {
            if ([Windows.MessageBox]::Show("Stop $($AppInfo.Name) completely?`n`nEvery part closes and puts back what it changed. Open the app from the Start menu to start again.", $AppInfo.Name, 'YesNo', 'Question') -eq 'Yes') { Start-DeskScript 'desk.ps1' '-StopAll' } })
    )
    [void]$m.Children.Add($r1)
    [void]$m.Children.Add((Set-Margin (D-Text ('Settings folder: ' + $DataDir) 11.5 'Normal' $script:mute) 0 14 0 0))
    [void]$page.Children.Add((D-Panel $m 16))
    # uninstall
    $u = New-Object Windows.Controls.StackPanel
    [void]$u.Children.Add((D-Text 'Uninstall' 13.5 'SemiBold'))
    if ($AppInfo.Installed) {
        [void]$u.Children.Add((Set-Margin (D-Text 'Puts back the taskbar, icons and window animations, then removes the app. You can keep your settings.' 12 'Normal' $script:sub) 0 2 0 12))
        $ub = D-Btn ('Uninstall ' + $AppInfo.Name + '...') { Start-Process -FilePath (Join-Path $AppDir 'DeskStudio.exe') -ArgumentList '--uninstall' }; $ub.HorizontalAlignment = 'Left'
        [void]$u.Children.Add($ub)
    } else {
        [void]$u.Children.Add((Set-Margin (D-Text 'This copy runs from its own folder. Install it with Setup to get Start menu and uninstall entries.' 12 'Normal' $script:sub) 0 2 0 0))
    }
    [void]$page.Children.Add((Set-Margin (D-Panel $u 16) 0 12 0 0))
    $page
}
function Refresh-DashAbout { if ($script:dashUi.AboutStart) { $script:dashUi.AboutStart.IsChecked = Test-SignInTask } }
function Set-TopLogo([bool]$choose) {
    $dst = Join-Path $DataDir 'logo.png'
    if ($choose) {
        Add-Type -AssemblyName System.Windows.Forms
        $d = New-Object Windows.Forms.OpenFileDialog; $d.Title = 'Choose a logo'; $d.Filter = 'Pictures (*.png;*.jpg;*.jpeg)|*.png;*.jpg;*.jpeg'
        if ($d.ShowDialog() -ne 'OK') { return }
        Copy-Item -LiteralPath $d.FileName -Destination $dst -Force
    } elseif (Test-Path $dst) { Remove-Item $dst -Force }
    if ([Windows.MessageBox]::Show('Saved. Restart the widgets now to show it?', $AppInfo.Name, 'YesNo', 'Question') -eq 'Yes') { Start-DeskScript 'desk.ps1' '-Restart -Open' }
}
function New-AppMark([double]$size) {
    $png = Join-Path $PSScriptRoot 'assets\app-mark.png'
    if (Test-Path $png) {
        $img = New-Object Windows.Controls.Image; $img.Width = $size; $img.Height = $size
        $bi = New-Object Windows.Media.Imaging.BitmapImage; $bi.BeginInit(); $bi.UriSource = New-Object Uri -ArgumentList $png; $bi.CacheOption = 'OnLoad'; $bi.EndInit(); $bi.Freeze()
        $img.Source = $bi; return $img
    }
    $b = New-Object Windows.Controls.Border; $b.Width = $size; $b.Height = $size; $b.CornerRadius = New-Object Windows.CornerRadius -ArgumentList ($size * 0.28)
    $b.Background = New-Brush '#FFF5F5F7'; $t = D-Text 'D' ($size * 0.5) 'Bold' (New-Brush '#FF0C0C0E'); $t.HorizontalAlignment = 'Center'; $t.VerticalAlignment = 'Center'; $b.Child = $t
    $b
}

# ---------------------------------------------------------------- the window
# key, label, icon (a key of '-' is a group heading)
$script:studioNav = @(
    @('-', 'PERSONALIZE'), @('Home', 'Home', 0xE80F), @('Overview', 'Widgets', 0xECA5), @('Clock', 'Clock', 0xE121), @('Island', 'Style and island', 0xE790),
    @('-', 'DESKTOP'), @('Wallpaper', 'Wallpaper', 0xE91B), @('Icons', 'Icons', 0xE8B7), @('Taskbar', 'Taskbar', 0xE7C4), @('Dock', 'Dock', 0xE71D), @('Motion', 'Animations', 0xE945), @('Glass', 'App glass', 0xE771),
    @('-', 'WIDGET SETTINGS'), @('Weather', 'Weather', 0xE706), @('Notes', 'Notes', 0xE70B), @('Todo', 'To-do', 0xE73A), @('Pomodoro', 'Focus timer', 0xE916), @('Clocks', 'World clocks', 0xE774),
    @('Countdown', 'Countdown', 0xE787), @('Clipboard', 'Clipboard', 0xE77F), @('Network', 'Network', 0xE839),
    @('-', 'APP'), @('Jarvis', 'Jarvis', 0xE720), @('About', 'About', 0xE946)
)
$script:dashRefresh = @{
    Home = { Refresh-DashHome }; Overview = { Refresh-DashOverview }; Clock = { Refresh-DashClock }; Island = { Refresh-DashIsland }; Wallpaper = { Refresh-DashWallpaper }
    Icons = { Refresh-DashIcons }; Taskbar = { Refresh-DashTaskbar }; Dock = { Refresh-DashDock }; Motion = { Refresh-DashMotion }; Glass = { Refresh-DashGlass }
    Weather = { Refresh-DashWeather }; Todo = { Refresh-DashTodo }; Clocks = { Refresh-DashClocks }; Clipboard = { Refresh-DashClipboard }; Network = { Refresh-DashNetwork }
    Jarvis = { Refresh-DashJarvis }; About = { Refresh-DashAbout }
}
function Select-Nav([string]$key) {
    foreach ($it in $script:dashUi.Nav.Items) { if ([string]$it.Tag -eq $key) { $script:dashUi.Nav.SelectedItem = $it; return } }
}
function Show-DashPage([string]$key) {
    if (-not $script:dashBuilders.ContainsKey($key)) { $key = 'Home' }
    if (-not $script:dashPages.ContainsKey($key)) {          # a page is built the first time it is opened
        try { $pg = & $script:dashBuilders[$key] } catch { Log-Error $_; $pg = D-Text 'This page could not be opened. Details are in desk-widgets.log.' 13 }
        $script:dashPages[$key] = $pg; [void]$script:dashHost.Children.Add($pg)
    }
    foreach ($k in $script:dashPages.Keys) { $script:dashPages[$k].Visibility = $(if ($k -eq $key) { 'Visible' } else { 'Collapsed' }) }
    if ($script:dashRefresh.ContainsKey($key)) { try { & $script:dashRefresh[$key] } catch { Log-Error $_ } }
    $script:dashUi.Scroll.ScrollToTop()
    # soft fade and rise
    if ($Snapshot) { return }
    $pg = $script:dashPages[$key]
    $ease = New-Object Windows.Media.Animation.CubicEase; $ease.EasingMode = 'EaseOut'
    $dur = New-Object Windows.Duration -ArgumentList ([TimeSpan]::FromMilliseconds(280))
    $fade = New-Object Windows.Media.Animation.DoubleAnimation -ArgumentList ([double]0), ([double]1), $dur; $fade.EasingFunction = $ease
    $tt = New-Object Windows.Media.TranslateTransform -ArgumentList 0, 12; $pg.RenderTransform = $tt
    $rise = New-Object Windows.Media.Animation.DoubleAnimation -ArgumentList ([double]12), ([double]0), $dur; $rise.EasingFunction = $ease
    $pg.BeginAnimation([Windows.UIElement]::OpacityProperty, $fade)
    $tt.BeginAnimation([Windows.Media.TranslateTransform]::YProperty, $rise)
}
function New-DashboardContent {
    $root = New-Object Windows.Controls.Grid
    $root.Resources = [Windows.Markup.XamlReader]::Parse($dashXaml); $script:dashRes = $root.Resources
    $root.Background = New-Grad $script:dashBg @(0, 0.6, 1) 0 0 1 1
    $c0 = New-Object Windows.Controls.ColumnDefinition; $c0.Width = New-Object Windows.GridLength -ArgumentList 252
    $c1 = New-Object Windows.Controls.ColumnDefinition; $c1.Width = New-Object Windows.GridLength -ArgumentList 1, ([Windows.GridUnitType]::Star)
    [void]$root.ColumnDefinitions.Add($c0); [void]$root.ColumnDefinitions.Add($c1)
    # ---- side bar
    $side = New-Object Windows.Controls.Grid; $side.Background = New-Brush '#24000000'
    $r0 = New-Object Windows.Controls.RowDefinition; $r0.Height = [Windows.GridLength]::Auto; $r1 = New-Object Windows.Controls.RowDefinition
    [void]$side.RowDefinitions.Add($r0); [void]$side.RowDefinitions.Add($r1)
    $edge = New-Object Windows.Controls.Border; $edge.Width = 1; $edge.HorizontalAlignment = 'Right'; $edge.Background = $script:hair
    [Windows.Controls.Grid]::SetRowSpan($edge, 2); [void]$side.Children.Add($edge)
    $brand = New-Object Windows.Controls.StackPanel; $brand.Orientation = 'Horizontal'; $brand.Margin = New-Object Windows.Thickness -ArgumentList 22, 22, 16, 18
    [void]$brand.Children.Add((New-AppMark 34))
    $bt = New-Object Windows.Controls.StackPanel; $bt.VerticalAlignment = 'Center'; $bt.Margin = New-Object Windows.Thickness -ArgumentList 12, 0, 0, 0
    [void]$bt.Children.Add((D-Text $AppInfo.Name 15 'SemiBold')); [void]$bt.Children.Add((D-Text ('Version ' + $AppInfo.Version) 11 'Normal' $script:sub))
    [void]$brand.Children.Add($bt)
    [void]$side.Children.Add($brand)
    $nav = New-Object Windows.Controls.ListBox; $nav.Background = [Windows.Media.Brushes]::Transparent; $nav.BorderThickness = New-Object Windows.Thickness -ArgumentList 0
    $nav.Margin = New-Object Windows.Thickness -ArgumentList 12, 0, 12, 16
    [Windows.Controls.ScrollViewer]::SetVerticalScrollBarVisibility($nav, 'Hidden'); [Windows.Controls.ScrollViewer]::SetHorizontalScrollBarVisibility($nav, 'Disabled')
    $first = $true
    foreach ($n in $script:studioNav) {
        $it = New-Object Windows.Controls.ListBoxItem
        if ($n[0] -eq '-') {
            $h = D-Text $n[1] 10.5 'SemiBold' $script:mute; $h.Margin = New-Object Windows.Thickness -ArgumentList 0, $(if ($first) { 0 } else { 14 }), 0, 0
            $it.Content = $h; $it.IsEnabled = $false; $it.Focusable = $false; $first = $false
        } else {
            $row = New-Object Windows.Controls.StackPanel; $row.Orientation = 'Horizontal'
            $g = New-Glyph $n[2] 14.5; $g.Width = 22; [void]$row.Children.Add($g)
            $l = D-Text $n[1] 13 'Normal'; $l.Margin = New-Object Windows.Thickness -ArgumentList 10, 0, 0, 0; $l.VerticalAlignment = 'Center'; [void]$row.Children.Add($l)
            $it.Content = $row; $it.Tag = $n[0]
        }
        [void]$nav.Items.Add($it)
    }
    $nav.Add_SelectionChanged({ param($s, $e) if ($s.SelectedItem -and $s.SelectedItem.Tag) { Show-DashPage ([string]$s.SelectedItem.Tag) } })
    [Windows.Controls.Grid]::SetRow($nav, 1); [void]$side.Children.Add($nav)
    [Windows.Controls.Grid]::SetColumn($side, 0); [void]$root.Children.Add($side)
    # ---- pages
    $scroll = New-Object Windows.Controls.ScrollViewer; $scroll.VerticalScrollBarVisibility = 'Hidden'; $scroll.HorizontalScrollBarVisibility = 'Disabled'
    $host_ = New-Object Windows.Controls.Grid; $host_.Margin = New-Object Windows.Thickness -ArgumentList 40, 34, 40, 34; $host_.MaxWidth = 900; $host_.HorizontalAlignment = 'Left'
    $script:dashPages = @{}
    $script:dashBuilders = @{ Home = { Build-PageHome }; Overview = { Build-PageOverview }; Clock = { Build-PageClock }; Island = { Build-PageIsland }; Weather = { Build-PageWeather }
                   Notes = { Build-PageNotes }; Todo = { Build-PageTodo }; Pomodoro = { Build-PagePomodoro }; Clocks = { Build-PageClocks }; Countdown = { Build-PageCountdown }
                   Clipboard = { Build-PageClipboard }; Network = { Build-PageNetwork }; Icons = { Build-PageIcons }; Motion = { Build-PageMotion }; Glass = { Build-PageGlass }
                   Wallpaper = { Build-PageWallpaper }; Dock = { Build-PageDock }; Taskbar = { Build-PageTaskbar }; Jarvis = { Build-PageJarvis }; About = { Build-PageAbout } }
    $script:dashHost = $host_
    $scroll.Content = $host_; $script:dashUi.Scroll = $scroll; $script:dashUi.Nav = $nav
    [Windows.Controls.Grid]::SetColumn($scroll, 1); [void]$root.Children.Add($scroll)
    $root
}
function Show-Dashboard([string]$page = 'Home') {
    if ($page -eq 'Overview' -or -not $page) { $page = 'Home' }          # the tray / top bar "Dashboard" opens on Home
    if ($script:dash -and $script:dash.IsLoaded) {
        $script:dash.Activate(); if ($script:dash.WindowState -eq 'Minimized') { $script:dash.WindowState = 'Normal' }
    } else {
        $w = New-Object Windows.Window
        $w.Title = $AppInfo.Name; $w.Width = 1120; $w.Height = 760; $w.MinWidth = 900; $w.MinHeight = 560
        $sa = [Windows.SystemParameters]::WorkArea
        if ($w.Height -gt $sa.Height - 40) { $w.Height = [Math]::Max(560, $sa.Height - 40) }
        if ($w.Width -gt $sa.Width - 40) { $w.Width = [Math]::Max(900, $sa.Width - 40) }
        $w.WindowStartupLocation = 'CenterScreen'; $w.Background = [Windows.Media.Brushes]::Transparent
        $ico = Join-Path $PSScriptRoot 'assets\app.ico'
        if (Test-Path $ico) { try { $w.Icon = [Windows.Media.Imaging.BitmapFrame]::Create((New-Object Uri -ArgumentList $ico)) } catch { } }
        $w.Content = New-DashboardContent
        $w.Add_Closed({ $script:dash = $null })
        $script:dash = $w
        $w.Show(); [void]$w.Activate()
        $dh = (New-Object Windows.Interop.WindowInteropHelper -ArgumentList $w).Handle
        [Windows.Interop.HwndSource]::FromHwnd($dh).CompositionTarget.BackgroundColor = [Windows.Media.Colors]::Transparent
        [DW]::WindowAcrylic($dh)
    }
    Select-Nav $page
}

# ---------------------------------------------------------------- live previews (a small picture of your desktop that redraws as you change an option)
function Get-DesktopBrush {
    if ($script:deskBrush) { return $script:deskBrush }
    $cands = @()
    if ($env:DESK_PREVIEW_WALLPAPER) { $cands += $env:DESK_PREVIEW_WALLPAPER }      # lets screenshots for the website use a stock picture instead of your own wallpaper
    try { $wp = (Get-ItemProperty 'HKCU:\Control Panel\Desktop' -Name WallPaper -ErrorAction Stop).WallPaper; if ($wp) { $cands += $wp } } catch { }
    $cands += (Join-Path $env:APPDATA 'Microsoft\Windows\Themes\TranscodedWallpaper'), (Join-Path $PSScriptRoot 'assets\wall-nightcamp.png')
    foreach ($p in $cands) {
        if (-not ($p -and (Test-Path -LiteralPath $p))) { continue }
        try {
            $bi = New-Object Windows.Media.Imaging.BitmapImage
            $bi.BeginInit(); $bi.StreamSource = New-Object IO.MemoryStream -ArgumentList (, [IO.File]::ReadAllBytes($p)); $bi.CacheOption = 'OnLoad'; $bi.DecodePixelWidth = 900; $bi.EndInit(); $bi.Freeze()
            $b = New-Object Windows.Media.ImageBrush -ArgumentList $bi; $b.Stretch = 'UniformToFill'; $b.Freeze()
            $script:deskBrush = $b; return $b
        } catch { }
    }
    $script:deskBrush = New-Grad @('#FF2B3445', '#FF0C0D11') @(0, 1) 0 0 1 1; $script:deskBrush
}
function New-Stage([double]$w, [double]$h) {
    $cv = New-Object Windows.Controls.Canvas; $cv.Width = $w; $cv.Height = $h
    $cv.Clip = New-Object Windows.Media.RectangleGeometry -ArgumentList (New-Object Windows.Rect -ArgumentList 0, 0, $w, $h), 12, 12
    $bg = New-Object Windows.Shapes.Rectangle; $bg.Width = $w; $bg.Height = $h; $bg.Fill = Get-DesktopBrush
    [void]$cv.Children.Add($bg)
    $vb = New-Object Windows.Controls.Viewbox; $vb.Stretch = 'Uniform'; $vb.Child = $cv; $vb.HorizontalAlignment = 'Stretch'
    @{ Root = $vb; Canvas = $cv; Bg = $bg; W = $w; H = $h }
}
# a blurred copy of the stage's background behind (x, y, w, h): what "glass" looks like
function New-BlurPatch($stage, [double]$x, [double]$y, [double]$w, [double]$h, [double]$radius = 18, [double]$corner = 0) {
    $m = $radius
    $g = New-Object Windows.Controls.Canvas; $g.Width = $w; $g.Height = $h
    $g.Clip = New-Object Windows.Media.RectangleGeometry -ArgumentList (New-Object Windows.Rect -ArgumentList 0, 0, $w, $h), $corner, $corner
    $vbr = New-Object Windows.Media.VisualBrush -ArgumentList $stage.Bg; $vbr.ViewboxUnits = 'Absolute'; $vbr.Stretch = 'Fill'
    $vbr.Viewbox = New-Object Windows.Rect -ArgumentList ($x - $m), ($y - $m), ($w + 2 * $m), ($h + 2 * $m)
    $r = New-Object Windows.Shapes.Rectangle; $r.Width = $w + 2 * $m; $r.Height = $h + 2 * $m; $r.Fill = $vbr
    $fx = New-Object Windows.Media.Effects.BlurEffect; $fx.Radius = $radius; $fx.KernelType = 'Gaussian'; $r.Effect = $fx
    [Windows.Controls.Canvas]::SetLeft($r, -$m); [Windows.Controls.Canvas]::SetTop($r, -$m); [void]$g.Children.Add($r)
    $g
}
function New-Fill([double]$w, [double]$h, $brush, [double]$corner = 0) {
    $r = New-Object Windows.Shapes.Rectangle; $r.Width = $w; $r.Height = $h; $r.Fill = $brush; $r.RadiusX = $corner; $r.RadiusY = $corner; $r
}
function Set-At($el, [double]$x, [double]$y) { [Windows.Controls.Canvas]::SetLeft($el, $x); [Windows.Controls.Canvas]::SetTop($el, $y); $el }
function Get-Tint([string]$hex, [int]$percent) {
    $c = [Windows.Media.ColorConverter]::ConvertFromString($hex); $c.A = [byte][Math]::Round([Math]::Max(0, [Math]::Min(100, $percent)) * 2.55)
    $b = New-Object Windows.Media.SolidColorBrush -ArgumentList $c; $b.Freeze(); $b
}
function New-PreviewPanel($stageRoot, [string]$caption) {
    $sp = New-Object Windows.Controls.StackPanel
    $hd = New-Object Windows.Controls.StackPanel; $hd.Orientation = 'Horizontal'; $hd.Margin = New-Object Windows.Thickness -ArgumentList 2, 0, 0, 10
    [void]$hd.Children.Add((New-Glyph 0xE7B3 13 $script:sub))
    $t = D-Text ('  ' + $caption) 12 'SemiBold' $script:sub; $t.VerticalAlignment = 'Center'; [void]$hd.Children.Add($t)
    [void]$sp.Children.Add($hd); [void]$sp.Children.Add($stageRoot)
    Set-Margin (D-Panel $sp 12) 0 0 0 12
}

# ---- taskbar
function Build-TbPreview { $st = New-Stage 640 190; $script:tbPrev = @{ Stage = $st; Bar = $null }; New-PreviewPanel $st.Root 'Preview: how your taskbar will look' }
function Update-TbPreview {
    $p = $script:tbPrev; if (-not $p) { return }
    $st = $p.Stage; $cv = $st.Canvas; $W = $st.W; $H = $st.H
    if ($p.Bar) { $cv.Children.Remove($p.Bar) }
    $size = Get-TbValue $script:tbSpecs.Size; $bh = @(30, 36, 42)[[Math]::Max(0, [Math]::Min(2, $size))]
    $on = $(if ($script:dashUi.TbOn) { [bool]$script:dashUi.TbOn.IsChecked } else { Test-Part 'Taskbar' })
    $style = $(if ($script:cfg.TaskbarStyle) { [string]$script:cfg.TaskbarStyle } else { 'Acrylic' })
    $hex = $(if ($script:cfg.TaskbarColor) { [string]$script:cfg.TaskbarColor } else { '#14161B' })
    $op = $(if ($null -ne $script:cfg.TaskbarOpacity) { [int]$script:cfg.TaskbarOpacity } else { 32 })
    $bar = New-Object Windows.Controls.Canvas; $bar.Width = $W; $bar.Height = $bh; Set-At $bar 0 ($H - $bh) | Out-Null
    switch ($style) {
        'Normal'  { [void]$bar.Children.Add((New-Fill $W $bh (New-Brush '#F51C1C1F'))) }
        'Clear'   { }
        'Tinted'  { [void]$bar.Children.Add((New-Fill $W $bh (Get-Tint $hex $op))) }
        'Frosted' { [void]$bar.Children.Add((New-BlurPatch $st 0 ($H - $bh) $W $bh 14)); [void]$bar.Children.Add((New-Fill $W $bh (New-Brush '#1A000000'))) }
        default   { [void]$bar.Children.Add((New-BlurPatch $st 0 ($H - $bh) $W $bh 22)); [void]$bar.Children.Add((New-Fill $W $bh (Get-Tint $hex ([Math]::Max($op, 12))))) }
    }
    if ($style -ne 'Clear') { [void]$bar.Children.Add((New-Fill $W 1 (New-Brush '#1FFFFFFF'))) }
    # buttons
    $ic = $bh * 0.56
    $row = New-Object Windows.Controls.StackPanel; $row.Orientation = 'Horizontal'
    $logo = New-Object Windows.Controls.Primitives.UniformGrid; $logo.Columns = 2; $logo.Width = $ic * 0.78; $logo.Height = $ic * 0.78; $logo.Margin = New-Object Windows.Thickness -ArgumentList 6, 0, 6, 0
    foreach ($i in 1..4) { $q = New-Fill 1 1 (New-Brush '#FF5FC4FF'); $q.Width = [double]::NaN; $q.Height = [double]::NaN; $q.Margin = New-Object Windows.Thickness -ArgumentList 0.6; [void]$logo.Children.Add($q) }
    [void]$row.Children.Add($logo)
    switch (Get-TbValue $script:tbSpecs.Search) {
        1 { $g = New-Glyph 0xE721 ($ic * 0.62) $script:ink; $g.Margin = New-Object Windows.Thickness -ArgumentList 6, 0, 6, 0; [void]$row.Children.Add($g) }
        2 { $sb = New-Object Windows.Controls.Border; $sb.Width = 120; $sb.Height = $ic * 1.05; $sb.CornerRadius = New-Object Windows.CornerRadius -ArgumentList ($ic * 0.52)
            $sb.Background = New-Brush '#26FFFFFF'; $sb.Margin = New-Object Windows.Thickness -ArgumentList 4, 0, 6, 0
            $si = New-Object Windows.Controls.StackPanel; $si.Orientation = 'Horizontal'; $si.Margin = New-Object Windows.Thickness -ArgumentList 9, 0, 0, 0
            [void]$si.Children.Add((New-Glyph 0xE721 ($ic * 0.5) $script:ink)); $tx = D-Text '  Search' ($ic * 0.5) 'Normal' $script:sub; $tx.VerticalAlignment = 'Center'; [void]$si.Children.Add($tx)
            $sb.Child = $si; [void]$row.Children.Add($sb) }
    }
    if ((Get-TbValue $script:tbSpecs.View) -eq 1) { $g = New-Glyph 0xE7C4 ($ic * 0.62) $script:ink; $g.Margin = New-Object Windows.Thickness -ArgumentList 6, 0, 6, 0; [void]$row.Children.Add($g) }
    foreach ($c in '#E8C25A', '#4C9BE8', '#5AC48B', '#E06C6C', '#B9B9C0') {
        $a = New-Fill $ic $ic (New-Brush $c) ($ic * 0.24); $a.Margin = New-Object Windows.Thickness -ArgumentList 5, 0, 5, 0; [void]$row.Children.Add($a)
    }
    $row.Measure((New-Object Windows.Size -ArgumentList ([double]::PositiveInfinity), ([double]::PositiveInfinity)))
    $centre = (Get-TbValue $script:tbSpecs.Align) -eq 1
    $rx = $(if ($centre) { ($W - $row.DesiredSize.Width) / 2 } else { 8 })
    [void]$bar.Children.Add((Set-At $row $rx (($bh - $row.DesiredSize.Height) / 2)))
    if ((Get-TbValue $script:tbSpecs.Widget) -eq 1 -and $centre) {
        $wd = D-Text ([string][char]0x2601 + ' 24' + [char]0x00B0) ($ic * 0.55) 'SemiBold' $script:ink; [void]$bar.Children.Add((Set-At $wd 12 ($bh / 2 - $ic * 0.4)))
    }
    $clk = New-Object Windows.Controls.StackPanel
    $inv = [Globalization.CultureInfo]::InvariantCulture
    foreach ($s in (Get-Date).ToString('h:mm tt', $inv), (Get-Date).ToString('dd-MM-yyyy', $inv)) { $x = D-Text $s ($bh * 0.27) 'Normal' $script:ink; $x.HorizontalAlignment = 'Right'; [void]$clk.Children.Add($x) }
    $clk.Measure((New-Object Windows.Size -ArgumentList 200, 200))
    [void]$bar.Children.Add((Set-At $clk ($W - $clk.DesiredSize.Width - 12) (($bh - $clk.DesiredSize.Height) / 2)))
    [void]$cv.Children.Add($bar); $p.Bar = $bar
    Set-StageNote $p $(if ($on) { '' } else { 'Switch on "Custom taskbar look" to use this' })
}
# a small dark label in the corner of a preview (for "switched off" hints)
function Set-StageNote($p, [string]$text) {
    if ($p.Note) { $p.Stage.Canvas.Children.Remove($p.Note); $p.Note = $null }
    if (-not $text) { return }
    $b = New-Object Windows.Controls.Border; $b.Background = New-Brush '#B3101012'; $b.CornerRadius = New-Object Windows.CornerRadius -ArgumentList 9
    $b.Padding = New-Object Windows.Thickness -ArgumentList 10, 4, 10, 5; $b.Child = (D-Text $text 11 'SemiBold' $script:ink)
    [void]$p.Stage.Canvas.Children.Add((Set-At $b 12 12)); $p.Note = $b
}
$script:origTbPage = ${function:Build-PageTaskbar}
function Build-PageTaskbar {
    $page = & $script:origTbPage
    $page.Children.Insert(1, (Build-TbPreview))
    Update-TbPreview
    $page
}

# ---- app glass
function Build-GlassPreview { $st = New-Stage 640 210; $script:glPrev = @{ Stage = $st; Win = $null }; New-PreviewPanel $st.Root 'Preview: an app window with glass' }
function Update-GlassPreview {
    $p = $script:glPrev; if (-not $p) { return }
    $st = $p.Stage; $cv = $st.Canvas
    if ($p.Win) { $cv.Children.Remove($p.Win) }
    $on = [bool]$script:dashUi.GlOn.IsChecked
    $mica = ([string]$script:cfg.GlassStyle -eq 'Mica'); $dark = ($script:cfg.GlassDark -ne $false); $sheet = ($script:cfg.GlassSheet -eq $true)
    $x = 140; $y = 22; $w = 360; $h = 168; $th = 30
    $win = New-Object Windows.Controls.Canvas; $win.Width = $w; $win.Height = $h; Set-At $win $x $y | Out-Null
    $win.Clip = New-Object Windows.Media.RectangleGeometry -ArgumentList (New-Object Windows.Rect -ArgumentList 0, 0, $w, $h), 8, 8
    $sh = New-Object Windows.Media.Effects.DropShadowEffect; $sh.BlurRadius = 24; $sh.ShadowDepth = 4; $sh.Opacity = 0.45
    $glassTop = $(if ($dark) { $(if ($mica) { '#E61F1F23' } else { '#8C1C1C20' }) } else { $(if ($mica) { '#E6F3F3F3' } else { '#99F3F3F3' }) })
    $solidTop = $(if ($dark) { '#FF202020' } else { '#FFF3F3F3' })
    $live = $on; $on = $true          # always show the chosen look; say so when it is switched off
    if ($on) { [void]$win.Children.Add((New-BlurPatch $st $x $y $w $(if ($sheet) { $h } else { $th }) $(if ($mica) { 40 } else { 22 }))) }
    [void]$win.Children.Add((New-Fill $w $th (New-Brush $(if ($on) { $glassTop } else { $solidTop }))))
    $bodyBrush = $(if ($on -and $sheet) { New-Brush $(if ($mica) { '#E6191A1D' } else { '#99151518' }) } else { New-Brush '#FF191919' })
    [void]$win.Children.Add((Set-At (New-Fill $w ($h - $th) $bodyBrush) 0 $th))
    $fg = $(if ($dark) { $script:ink } else { New-Brush '#FF1B1B1B' })
    $title = D-Text 'File Explorer' 11 'Normal' $fg; [void]$win.Children.Add((Set-At $title 12 7))
    $cx = $w - 96
    foreach ($gl in 0xE921, 0xE922, 0xE8BB) { $g = New-Glyph $gl 9 $fg; [void]$win.Children.Add((Set-At $g ($cx + 10) 10)); $cx += 32 }
    # a few folder rows
    for ($i = 0; $i -lt 4; $i++) {
        $ry = $th + 16 + $i * 28
        [void]$win.Children.Add((Set-At (New-Fill 18 14 (New-Brush '#FFE8C25A') 3) 16 $ry))
        [void]$win.Children.Add((Set-At (New-Fill (120 - $i * 14) 6 (New-Brush '#55FFFFFF') 3) 44 ($ry + 4)))
        [void]$win.Children.Add((Set-At (New-Fill 60 6 (New-Brush '#26FFFFFF') 3) 250 ($ry + 4)))
    }
    $holder = New-Object Windows.Controls.Border; $holder.Effect = $sh; $holder.Child = $win; $holder.CornerRadius = New-Object Windows.CornerRadius -ArgumentList 8
    Set-At $holder $x $y | Out-Null; [Windows.Controls.Canvas]::SetLeft($win, 0); [Windows.Controls.Canvas]::SetTop($win, 0)
    [void]$cv.Children.Add($holder); $p.Win = $holder
    Set-StageNote $p $(if ($live) { '' } else { 'Switch on "App glass" to use this' })
}
function Set-GlassOption([string]$key, $value) { $script:cfg[$key] = $value; Save-Settings; Update-GlassPreview; if (Test-Part 'Glass') { Restart-Part 'Glass' } }
function Build-PageGlass {
    $page = New-Object Windows.Controls.StackPanel
    [void]$page.Children.Add((D-Title 'App glass' 'Gives Windows apps a frosted glass backdrop like the widgets. It never touches the apps or their files, and switching it off puts everything back.'))
    $tg = D-Toggle 'App glass' 'Runs now and every time you sign in' (Test-Part 'Glass') { param($on) Set-PartOn 'Glass' $on; Update-GlassPreview }
    $script:dashUi.GlOn = $tg.Switch
    [void]$page.Children.Add((Build-GlassPreview))
    [void]$page.Children.Add((Set-Margin (D-Panel $tg 16) 0 0 0 0))
    [void]$page.Children.Add((D-Head 'Look'))
    $lk = New-Object Windows.Controls.StackPanel
    $cur = $(if ([string]$script:cfg.GlassStyle -eq 'Mica') { 'Mica' } else { 'Acrylic' })
    [void]$lk.Children.Add((New-Choice @(@('Acrylic (most glass)', 'Acrylic'), @('Mica (soft)', 'Mica')) $cur { param($v) Set-GlassOption 'GlassStyle' $v }))
    [void]$lk.Children.Add((Set-Margin (D-Toggle 'Dark title bars' '' ($script:cfg.GlassDark -ne $false) { param($on) Set-GlassOption 'GlassDark' $on }) 0 16 0 0))
    [void]$lk.Children.Add((Set-Margin (D-Toggle 'Glass over the whole window' 'Experimental: dark text in some older apps can look see-through' ($script:cfg.GlassSheet -eq $true) { param($on) Set-GlassOption 'GlassSheet' $on }) 0 14 0 0))
    [void]$page.Children.Add((D-Panel $lk 16))
    [void]$page.Children.Add((D-Head 'Apps' 'Which apps get glass.'))
    $grid = New-Grid2 2; $cur = Get-GlassApps
    foreach ($spec in @(@('explorer', 'File Explorer'), @('notepad', 'Notepad'), @('WindowsTerminal', 'Windows Terminal'), @('mspaint', 'Paint'),
                        @('Taskmgr', 'Task Manager'), @('SnippingTool', 'Snipping Tool'), @('chrome', 'Google Chrome'), @('Code', 'Visual Studio Code'), @('msedge', 'Microsoft Edge'), @('ApplicationFrameHost', 'Store apps (experimental)'))) {
        $t = D-Toggle $spec[1] '' ($cur -contains $spec[0]) {
            param($on, $k)
            $list = @(Get-GlassApps | Where-Object { $_ -ne $k }); if ($on) { $list += $k }
            $script:cfg.GlassApps = @($list); Save-Settings; if (Test-Part 'Glass') { Restart-Part 'Glass' }
        } $spec[0]
        $pn = D-Panel $t 12; $pn.Margin = New-Object Windows.Thickness -ArgumentList 0, 0, 12, 12; [void]$grid.Children.Add($pn)
    }
    [void]$page.Children.Add($grid)
    [void]$page.Children.Add((Set-Margin (D-Text 'Apps that paint their own solid background keep it, so you get glass on the title bar and frame there. Apps opened as administrator are left alone. Changes apply by themselves in a few seconds; windows already open may need to be reopened.' 12 'Normal' $script:mute) 2 4 0 0))
    $page
}
function Refresh-DashGlass { if ($script:dashUi.GlOn) { $script:dashUi.GlOn.IsChecked = Test-Part 'Glass' }; Update-GlassPreview }

# ---- window animations
function Build-MotionPreview {
    $st = New-Stage 640 220; $cv = $st.Canvas
    $dock = New-Object Windows.Controls.Border; $dock.Width = 196; $dock.Height = 34; $dock.CornerRadius = New-Object Windows.CornerRadius -ArgumentList 11; $dock.Background = New-Brush '#38FFFFFF'
    $dr = New-Object Windows.Controls.StackPanel; $dr.Orientation = 'Horizontal'; $dr.HorizontalAlignment = 'Center'; $dr.VerticalAlignment = 'Center'
    foreach ($c in '#E8C25A', '#4C9BE8', '#D9D9DE', '#5AC48B', '#E06C6C') { $a = New-Fill 24 24 (New-Brush $c) 6; $a.Margin = New-Object Windows.Thickness -ArgumentList 6, 0, 6, 0; [void]$dr.Children.Add($a) }
    $dock.Child = $dr; [void]$cv.Children.Add((Set-At $dock 222 180))
    $win = New-Object Windows.Controls.Border; $win.CornerRadius = New-Object Windows.CornerRadius -ArgumentList 7; $win.Background = New-Brush '#F21E1F24'; $win.ClipToBounds = $true
    $wsp = New-Object Windows.Controls.DockPanel
    $tb = New-Object Windows.Controls.Border; $tb.Height = 18; $tb.Background = New-Brush '#FF2A2B30'; [Windows.Controls.DockPanel]::SetDock($tb, 'Top'); [void]$wsp.Children.Add($tb)
    $body = New-Object Windows.Controls.StackPanel; $body.Margin = New-Object Windows.Thickness -ArgumentList 12
    foreach ($wd in 140, 100, 120) { $l = New-Fill $wd 6 (New-Brush '#40FFFFFF') 3; $l.HorizontalAlignment = 'Left'; $l.Margin = New-Object Windows.Thickness -ArgumentList 0, 0, 0, 9; [void]$body.Children.Add($l) }
    [void]$wsp.Children.Add($body); $win.Child = $wsp
    [void]$cv.Children.Add($win)
    $lbl = D-Text '' 11 'SemiBold' $script:ink; [void]$cv.Children.Add((Set-At $lbl 14 10))
    $script:motPrev = @{ Win = $win; Label = $lbl; Clock = [Diagnostics.Stopwatch]::StartNew() }
    Set-MotionFrame 200 30 240 140 1
    $t = New-Object Windows.Threading.DispatcherTimer; $t.Interval = [TimeSpan]::FromMilliseconds(16)
    $t.Add_Tick({ param($s, $e) if (-not $script:dash) { $s.Stop(); return }; try { Step-MotionPreview } catch { $s.Stop(); Log-Error $_ } })
    if (-not $Snapshot) { $t.Start() }
    New-PreviewPanel $st.Root 'Preview: the effects you picked, at your speed'
}
function Set-MotionFrame([double]$x, [double]$y, [double]$w, [double]$h, [double]$o) {
    $win = $script:motPrev.Win; $win.Width = [Math]::Max(4, $w); $win.Height = [Math]::Max(3, $h); $win.Opacity = $o
    [Windows.Controls.Canvas]::SetLeft($win, $x); [Windows.Controls.Canvas]::SetTop($win, $y)
}
function Step-MotionPreview {
    $p = $script:motPrev
    if (-not $p.Win.IsVisible) { return }
    $on = [bool]$script:dashUi.MoOn.IsChecked
    $d = switch ([string]$script:cfg.MotionSpeed) { 'fast' { 0.22 } 'slow' { 0.6 } default { 0.36 } }
    $fx = @()
    if ($on -and $script:cfg.MotionOpen -ne $false) { $fx += 'open' }
    if ($on -and $script:cfg.MotionMax -ne $false) { $fx += 'max' }
    if ($on -and $script:cfg.MotionMin -ne $false) { $fx += 'min' }
    $n = @{ X = 200; Y = 30; W = 240; H = 140 }
    if (-not $fx.Count) { Set-MotionFrame $n.X $n.Y $n.W $n.H 1; $p.Label.Text = $(if ($on) { 'All effects are off' } else { 'Animations are off' }); return }
    # each effect: out (d), hold, back (d), hold
    $hold = 0.7; $seg = 2 * $d + 2 * $hold; $total = $seg * $fx.Count
    $t = $p.Clock.Elapsed.TotalSeconds % $total
    $i = [int][Math]::Floor($t / $seg); $u = $t - $i * $seg
    $name = $fx[$i]
    $k = $(if ($u -lt $d) { $u / $d } elseif ($u -lt $d + $hold) { 1 } elseif ($u -lt 2 * $d + $hold) { 1 - ($u - $d - $hold) / $d } else { 0 })
    $e = 1 - [Math]::Pow(1 - [Math]::Max(0, [Math]::Min(1, $k)), 3)          # ease out
    switch ($name) {
        'open' { $p.Label.Text = 'Opening a window'; $s = 0.82 + 0.18 * $e; $w = $n.W * $s; $h = $n.H * $s
                 Set-MotionFrame (320 - $w / 2) (100 - $h / 2) $w $h $e }
        'max'  { $p.Label.Text = 'Maximize'; Set-MotionFrame ($n.X * (1 - $e)) ($n.Y * (1 - $e)) ($n.W + (640 - $n.W) * $e) ($n.H + (176 - $n.H) * $e) 1 }
        'min'  { $p.Label.Text = 'Minimize to the Dock'; $tx = 320 - 12; $ty = 185
                 Set-MotionFrame ($n.X + ($tx - $n.X) * $e) ($n.Y + ($ty - $n.Y) * $e) ($n.W + (24 - $n.W) * $e) ($n.H + (16 - $n.H) * $e) (1 - 0.6 * $e) }
    }
}
function Set-MotionOption([string]$key, $value) { $script:cfg[$key] = $value; Save-Settings; if (Test-Part 'Motion') { Restart-Part 'Motion' } }
function Build-PageMotion {
    $page = New-Object Windows.Controls.StackPanel
    [void]$page.Children.Add((D-Title 'Animations' 'Mac-style motion: windows shrink into the Dock when you minimize and come back out, pop in when they open, and zoom when they maximize.'))
    $tg = D-Toggle 'Window animations' 'Runs now and every time you sign in' (Test-Part 'Motion') { param($on) Set-PartOn 'Motion' $on }
    $script:dashUi.MoOn = $tg.Switch
    [void]$page.Children.Add((Build-MotionPreview))
    [void]$page.Children.Add((D-Panel $tg 16))
    [void]$page.Children.Add((D-Head 'Effects'))
    $fx = New-Object Windows.Controls.StackPanel
    $first = $true
    foreach ($spec in @(@('MotionMin', 'Minimize and restore', 'The window flows into its Dock icon and back'), @('MotionOpen', 'Open', 'New windows pop in'), @('MotionMax', 'Maximize', 'Windows zoom to full size and back'))) {
        $t = D-Toggle $spec[1] $spec[2] ($script:cfg[$spec[0]] -ne $false) { param($on, $k) Set-MotionOption $k $on } $spec[0]
        if (-not $first) { $t.Margin = New-Object Windows.Thickness -ArgumentList 0, 14, 0, 0 }; $first = $false
        [void]$fx.Children.Add($t)
    }
    [void]$fx.Children.Add((Set-Margin (D-Text 'Speed' 13.5 'SemiBold') 0 20 0 8))
    $sp = $(if (@('fast', 'slow') -contains [string]$script:cfg.MotionSpeed) { [string]$script:cfg.MotionSpeed } else { 'normal' })
    [void]$fx.Children.Add((New-Choice @(@('Fast', 'fast'), @('Normal', 'normal'), @('Slow', 'slow')) $sp { param($v) Set-MotionOption 'MotionSpeed' $v }))
    [void]$page.Children.Add((D-Panel $fx 16))
    $safe = New-Object Windows.Controls.Grid
    $c0 = New-Object Windows.Controls.ColumnDefinition; $c1 = New-Object Windows.Controls.ColumnDefinition; $c1.Width = [Windows.GridLength]::Auto
    [void]$safe.ColumnDefinitions.Add($c0); [void]$safe.ColumnDefinitions.Add($c1)
    $st = New-Object Windows.Controls.StackPanel
    [void]$st.Children.Add((D-Text 'If a window ever stays invisible' 13.5 'SemiBold'))
    [void]$st.Children.Add((Set-Margin (D-Text 'Puts back any window the animations had hidden.' 12 'Normal' $script:sub) 0 2 0 0))
    $b = D-Btn 'Fix invisible windows' { Start-DeskScript 'desk-motion.ps1' '-Recover' }; $b.VerticalAlignment = 'Center'; [Windows.Controls.Grid]::SetColumn($b, 1)
    [void]$safe.Children.Add($st); [void]$safe.Children.Add($b)
    [void]$page.Children.Add((Set-Margin (D-Panel $safe 16) 0 12 0 0))
    [void]$page.Children.Add((Set-Margin (D-Text 'While the animations run, the built-in Windows minimize animation is paused, and it comes back when they stop. Games and full-screen videos are left alone.' 12 'Normal' $script:mute) 2 12 0 0))
    $page
}
function Refresh-DashMotion { if ($script:dashUi.MoOn) { $script:dashUi.MoOn.IsChecked = Test-Part 'Motion' } }
