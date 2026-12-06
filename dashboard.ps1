# The dashboard window (dot-sourced by desk-widgets.ps1): switch widgets on and off, reset positions,
# and manage each widget's settings. It is a normal window, so you can type in it (the cards themselves cannot take keyboard focus).

$script:dash = $null
$script:dashUi = @{}
$script:dashPages = @{}
$script:dashBg = @('#9C0B0C0F', '#A614161B', '#A00D0E12')      # theme-minimal.ps1 makes it darker and flatter

$dashXaml = @'
<ResourceDictionary xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml">
  <Style TargetType="TextBlock"><Setter Property="Foreground" Value="#FFEAF3FF"/><Setter Property="FontFamily" Value="Segoe UI Variable Display, Segoe UI"/></Style>
  <Style TargetType="Button">
    <Setter Property="Foreground" Value="White"/><Setter Property="Padding" Value="14,7"/><Setter Property="Cursor" Value="Hand"/>
    <Setter Property="FontFamily" Value="Segoe UI Variable Display, Segoe UI"/>
    <Setter Property="Template"><Setter.Value>
      <ControlTemplate TargetType="Button">
        <Border x:Name="b" Background="#3A3A404C" BorderBrush="#66D8DEEA" BorderThickness="1" CornerRadius="9" Padding="{TemplateBinding Padding}">
          <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
        </Border>
        <ControlTemplate.Triggers>
          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#664B5362"/></Trigger>
          <Trigger Property="IsPressed" Value="True"><Setter TargetName="b" Property="Background" Value="#88596375"/></Trigger>
          <Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.4"/></Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate>
    </Setter.Value></Setter>
  </Style>
  <Style TargetType="TextBox">
    <Setter Property="Foreground" Value="White"/><Setter Property="CaretBrush" Value="White"/><Setter Property="Padding" Value="9,6"/>
    <Setter Property="SelectionBrush" Value="#FF1FA6F0"/><Setter Property="FontFamily" Value="Segoe UI Variable Display, Segoe UI"/>
    <Setter Property="Template"><Setter.Value>
      <ControlTemplate TargetType="TextBox">
        <Border Background="#4016181D" BorderBrush="#66D8DEEA" BorderThickness="1" CornerRadius="9">
          <ScrollViewer x:Name="PART_ContentHost" Margin="{TemplateBinding Padding}"/>
        </Border>
      </ControlTemplate>
    </Setter.Value></Setter>
  </Style>
  <Style TargetType="CheckBox">
    <Setter Property="Foreground" Value="#FFEAF3FF"/><Setter Property="Cursor" Value="Hand"/>
    <Setter Property="Template"><Setter.Value>
      <ControlTemplate TargetType="CheckBox">
        <StackPanel Orientation="Horizontal" Background="Transparent">
          <Grid Width="42" Height="24" Margin="0,0,10,0">
            <Border x:Name="track" CornerRadius="12" Background="#44FFFFFF"/>
            <Ellipse x:Name="thumb" Width="18" Height="18" Fill="White" HorizontalAlignment="Left" Margin="3,0,0,0"/>
          </Grid>
          <ContentPresenter VerticalAlignment="Center"/>
        </StackPanel>
        <ControlTemplate.Triggers>
          <Trigger Property="IsChecked" Value="True">
            <Setter TargetName="track" Property="Background" Value="#FF1FA6F0"/>
            <Setter TargetName="thumb" Property="HorizontalAlignment" Value="Right"/>
            <Setter TargetName="thumb" Property="Margin" Value="0,0,3,0"/>
          </Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate>
    </Setter.Value></Setter>
  </Style>
  <Style TargetType="ListBox">
    <Setter Property="Background" Value="#2616181D"/><Setter Property="BorderBrush" Value="#44D8DEEA"/><Setter Property="Foreground" Value="White"/>
  </Style>
  <Style TargetType="ListBoxItem">
    <Setter Property="Padding" Value="10,7"/><Setter Property="Foreground" Value="White"/>
    <Setter Property="Template"><Setter.Value>
      <ControlTemplate TargetType="ListBoxItem">
        <Border x:Name="b" Background="Transparent" Padding="{TemplateBinding Padding}" CornerRadius="8" Margin="2,1">
          <ContentPresenter/>
        </Border>
        <ControlTemplate.Triggers>
          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#22FFFFFF"/></Trigger>
          <Trigger Property="IsSelected" Value="True"><Setter TargetName="b" Property="Background" Value="#66606A7A"/></Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate>
    </Setter.Value></Setter>
  </Style>
</ResourceDictionary>
'@

# ---------------------------------------------------------------- small helpers
function D-Text([string]$t, [double]$size = 13, [string]$weight = 'Normal', $brush = $null) {
    $x = New-Object Windows.Controls.TextBlock; $x.Text = $t; $x.FontSize = $size; $x.FontWeight = [Windows.FontWeights]::$weight; $x.TextWrapping = 'Wrap'
    if ($brush) { $x.Foreground = $brush }
    $x
}
function D-Gap($el, [double]$top = 0, [double]$right = 0) { $el.Margin = New-Object Windows.Thickness -ArgumentList 0, $top, $right, 0; $el }
function D-Panel($child, [double]$pad = 16) {
    $b = New-Object Windows.Controls.Border
    $b.Background = New-Grad @('#661D1F25', '#66101116') @(0, 1) 0 0 1 1
    $b.BorderBrush = $cardEdge; $b.BorderThickness = New-Object Windows.Thickness -ArgumentList 1
    $b.CornerRadius = New-Object Windows.CornerRadius -ArgumentList 14; $b.Padding = New-Object Windows.Thickness -ArgumentList $pad
    $b.Child = $child; $b
}
function D-Row([object[]]$items) {
    $sp = New-Object Windows.Controls.StackPanel; $sp.Orientation = 'Horizontal'
    foreach ($i in $items) { [void]$sp.Children.Add($i) }
    $sp
}
function D-Btn([string]$text, $onClick) {
    $b = New-Object Windows.Controls.Button; $b.Content = $text; $b.Margin = New-Object Windows.Thickness -ArgumentList 0, 0, 8, 0
    $b.Add_Click($onClick); $b
}
function D-Title([string]$title, [string]$sub) {
    $sp = New-Object Windows.Controls.StackPanel
    [void]$sp.Children.Add((D-Text $title 24 'Bold'))
    if ($sub) { [void]$sp.Children.Add((D-Gap (D-Text $sub 13 'Normal' $dim) 4)) }
    D-Gap $sp 0 0 | Out-Null
    $sp.Margin = New-Object Windows.Thickness -ArgumentList 0, 0, 0, 18
    $sp
}

# ---------------------------------------------------------------- turning widgets on and off (the host provides Show-Widget / Hide-Widget)
function Set-WidgetEnabled([string]$name, [bool]$on) {
    $script:cfg.Enabled[$name] = $on
    Save-Settings
    $d = Get-Def $name
    Apply-AutoLayout $false                                   # refresh the symmetric slots for the new set of cards
    if ($on) { $d.Anchor = $d.DefAnchor; $d.X = $d.DefX; $d.Y = $d.DefY; Show-Widget $d; Save-Layout } else { Hide-Widget $d }
    Update-Wants
}

# ---------------------------------------------------------------- pages
function Build-PageOverview {
    $page = New-Object Windows.Controls.StackPanel
    [void]$page.Children.Add((D-Title 'Widgets' 'Switch cards on or off. Drag a card on the desktop to move it.'))
    $bar = D-Row @(
        (D-Btn 'Turn all on' { foreach ($d in $script:defs) { Set-WidgetEnabled $d.Name $true }; Refresh-DashOverview }),
        (D-Btn 'Turn all off' { foreach ($d in $script:defs) { Set-WidgetEnabled $d.Name $false }; Refresh-DashOverview }),
        (D-Btn 'Arrange symmetrically' { Reset-Layout })
    )
    [void]$page.Children.Add($bar)
    $list = New-Object Windows.Controls.StackPanel; $list.Margin = New-Object Windows.Thickness -ArgumentList 0, 14, 0, 0
    [void]$page.Children.Add($list)
    $script:dashUi.OverviewList = $list
    $page
}
function Refresh-DashOverview {
    $list = $script:dashUi.OverviewList; $list.Children.Clear()
    foreach ($d in $script:defs) {
        $g = New-Object Windows.Controls.Grid
        foreach ($w in 'Star', 'Auto') { $c = New-Object Windows.Controls.ColumnDefinition; $c.Width = $(if ($w -eq 'Star') { New-Object Windows.GridLength -ArgumentList 1, ([Windows.GridUnitType]::Star) } else { [Windows.GridLength]::Auto }); [void]$g.ColumnDefinitions.Add($c) }
        $sp = New-Object Windows.Controls.StackPanel
        $cb = New-Object Windows.Controls.CheckBox; $cb.Tag = $d.Name; $cb.IsChecked = [bool]$d.Window
        $head = D-Text $d.Title 14 'SemiBold'; $cb.Content = $head
        [void]$sp.Children.Add($cb)
        $desc = D-Text $d.Desc 12 'Normal' $dim; $desc.Margin = New-Object Windows.Thickness -ArgumentList 52, 2, 0, 0
        [void]$sp.Children.Add($desc)
        $cb.Add_Checked({ param($s, $e) Set-WidgetEnabled $s.Tag $true })
        $cb.Add_Unchecked({ param($s, $e) Set-WidgetEnabled $s.Tag $false })
        $reset = New-Object Windows.Controls.Button; $reset.Content = 'Reset position'; $reset.Tag = $d.Name; $reset.VerticalAlignment = 'Center'
        $reset.Add_Click({ param($s, $e) $dd = Get-Def $s.Tag; $dd.Anchor = $dd.DefAnchor; $dd.X = $dd.DefX; $dd.Y = $dd.DefY; if ($dd.Window) { Place-Window $dd.Window }; Save-Layout })
        [Windows.Controls.Grid]::SetColumn($reset, 1)
        [void]$g.Children.Add($sp); [void]$g.Children.Add($reset)
        $p = D-Panel $g 12; $p.Margin = New-Object Windows.Thickness -ArgumentList 0, 0, 0, 8
        [void]$list.Children.Add($p)
    }
}

function Build-PageWeather {
    $page = New-Object Windows.Controls.StackPanel
    [void]$page.Children.Add((D-Title 'Weather' 'Pick the city shown on the weather card. Free service: open-meteo.com, no account.'))
    $city = D-Text '' 16 'SemiBold'; $script:dashUi.WxCity = $city
    $note = D-Text 'Only the typed city name is sent when you search, and only the chosen latitude and longitude when the card updates (every 15 minutes).' 12 'Normal' $dim
    $btns = D-Row @((D-Btn 'Change city...' { try { Show-CityDialog; Refresh-DashWeather } catch { Log-Error $_ } }), (D-Btn 'Refresh now' { $script:wx.Next = [DateTime]::MinValue }))
    foreach ($e in (D-Panel (D-Text 'Current city' 11 'Bold' $dim)), $city, (D-Gap $btns 14), (D-Gap $note 12)) { [void]$page.Children.Add($e) }
    $page
}
function Refresh-DashWeather { $script:dashUi.WxCity.Text = $(if ($script:wx.City) { $script:wx.City } else { 'No city chosen yet' }) }

function Build-PageNotes {
    $page = New-Object Windows.Controls.StackPanel
    [void]$page.Children.Add((D-Title 'Notes' 'Saved automatically in notes.txt. The Notes card shows what you write here.'))
    $tb = New-Object Windows.Controls.TextBox; $tb.AcceptsReturn = $true; $tb.TextWrapping = 'Wrap'; $tb.Height = 430; $tb.FontSize = 14
    $tb.VerticalScrollBarVisibility = 'Auto'; $tb.VerticalContentAlignment = 'Top'
    $tb.Text = [string]$script:notes
    $t = New-Object Windows.Threading.DispatcherTimer; $t.Interval = [TimeSpan]::FromMilliseconds(600)
    $t.Add_Tick({ $script:notesTimer.Stop(); $script:notes = $script:dashUi.NotesBox.Text; Save-Notes })
    $script:notesTimer = $t
    $tb.Add_TextChanged({ $script:notesTimer.Stop(); $script:notesTimer.Start() })
    $script:dashUi.NotesBox = $tb
    [void]$page.Children.Add($tb)
    $page
}

function Build-PageTodo {
    $page = New-Object Windows.Controls.StackPanel
    [void]$page.Children.Add((D-Title 'To-do' 'Tasks saved in todo.json. You can also tick them off on the desktop card.'))
    $box = New-Object Windows.Controls.TextBox; $box.Width = 420; $box.Margin = New-Object Windows.Thickness -ArgumentList 0, 0, 8, 0
    $add = { $t = $script:dashUi.TodoBox.Text.Trim(); if ($t) { $script:todo += @{ Text = $t; Done = $false }; Save-Todo; $script:dashUi.TodoBox.Text = ''; Refresh-DashTodo } }
    $box.Add_KeyDown({ param($s, $e) if ($e.Key -eq 'Return') { $t = $s.Text.Trim(); if ($t) { $script:todo += @{ Text = $t; Done = $false }; Save-Todo; $s.Text = ''; Refresh-DashTodo } } })
    $script:dashUi.TodoBox = $box
    $row = D-Row @($box, (D-Btn 'Add' $add), (D-Btn 'Clear completed' { $script:todo = @($script:todo | Where-Object { -not $_.Done }); Save-Todo; Refresh-DashTodo }))
    [void]$page.Children.Add($row)
    $list = New-Object Windows.Controls.StackPanel; $list.Margin = New-Object Windows.Thickness -ArgumentList 0, 14, 0, 0
    $script:dashUi.TodoList = $list; [void]$page.Children.Add($list)
    $page
}
function Refresh-DashTodo {
    $list = $script:dashUi.TodoList; $list.Children.Clear()
    if ($script:todo.Count -eq 0) { [void]$list.Children.Add((D-Text 'No tasks yet.' 13 'Normal' $dim)); return }
    for ($i = 0; $i -lt $script:todo.Count; $i++) {
        $it = $script:todo[$i]
        $g = New-Object Windows.Controls.Grid
        $c0 = New-Object Windows.Controls.ColumnDefinition; $c0.Width = New-Object Windows.GridLength -ArgumentList 1, ([Windows.GridUnitType]::Star)
        $c1 = New-Object Windows.Controls.ColumnDefinition; $c1.Width = [Windows.GridLength]::Auto
        [void]$g.ColumnDefinitions.Add($c0); [void]$g.ColumnDefinitions.Add($c1)
        $cb = New-Object Windows.Controls.CheckBox; $cb.IsChecked = $it.Done; $cb.Tag = $i
        $tx = D-Text $it.Text 14 'Normal' $(if ($it.Done) { $faint } else { $white }); if ($it.Done) { $tx.TextDecorations = [Windows.TextDecorations]::Strikethrough }
        $cb.Content = $tx
        $cb.Add_Click({ param($s, $e) $script:todo[[int]$s.Tag].Done = [bool]$s.IsChecked; Save-Todo; Refresh-DashTodo })
        $rm = New-Object Windows.Controls.Button; $rm.Content = 'Remove'; $rm.Tag = $i; $rm.Padding = New-Object Windows.Thickness -ArgumentList 10, 4, 10, 4
        $rm.Add_Click({ param($s, $e) $n = [int]$s.Tag; $script:todo = @(for ($k = 0; $k -lt $script:todo.Count; $k++) { if ($k -ne $n) { $script:todo[$k] } }); Save-Todo; Refresh-DashTodo })
        [Windows.Controls.Grid]::SetColumn($rm, 1)
        [void]$g.Children.Add($cb); [void]$g.Children.Add($rm)
        $p = D-Panel $g 10; $p.Margin = New-Object Windows.Thickness -ArgumentList 0, 0, 0, 6
        [void]$list.Children.Add($p)
    }
}

function Build-PagePomodoro {
    $page = New-Object Windows.Controls.StackPanel
    [void]$page.Children.Add((D-Title 'Pomodoro and timer' 'Lengths in minutes. Click the mode name on the card to switch between Focus, Break, Long break and Timer.'))
    $fields = @{}
    $grid = New-Object Windows.Controls.StackPanel
    foreach ($spec in @(@('PomoFocus', 'Focus'), @('PomoBreak', 'Short break'), @('PomoLong', 'Long break (every 4th)'), @('TimerMin', 'Custom timer'))) {
        $tb = New-Object Windows.Controls.TextBox; $tb.Width = 70; $tb.Text = [string]$script:cfg[$spec[0]]
        $lbl = D-Text $spec[1] 13 'Normal'; $lbl.Width = 190; $lbl.VerticalAlignment = 'Center'
        $r = D-Row @($lbl, $tb); $r.Margin = New-Object Windows.Thickness -ArgumentList 0, 0, 0, 10
        [void]$grid.Children.Add($r); $fields[$spec[0]] = $tb
    }
    $snd = New-Object Windows.Controls.CheckBox; $snd.Content = (D-Text 'Play a sound when a session ends' 13); $snd.IsChecked = [bool]$script:cfg.PomoSound
    $script:dashUi.PomoFields = $fields; $script:dashUi.PomoSound = $snd
    $save = D-Btn 'Save' {
        foreach ($k in $script:dashUi.PomoFields.Keys) { $n = 0; if ([int]::TryParse($script:dashUi.PomoFields[$k].Text, [ref]$n) -and $n -ge 1 -and $n -le 240) { $script:cfg[$k] = $n } }
        $script:cfg.PomoSound = [bool]$script:dashUi.PomoSound.IsChecked
        Save-Settings
        if (-not $script:pomo.Running) { $script:pomo.Remaining = Get-PomoSeconds $script:pomo.Mode }
        foreach ($k in $script:dashUi.PomoFields.Keys) { $script:dashUi.PomoFields[$k].Text = [string]$script:cfg[$k] }
    }
    foreach ($e in (D-Panel $grid), (D-Gap $snd 14), (D-Gap $save 14)) { [void]$page.Children.Add($e) }
    $page
}

function Build-PageClocks {
    $page = New-Object Windows.Controls.StackPanel
    [void]$page.Children.Add((D-Title 'World clocks' 'The card shows up to 4 cities side by side.'))
    $list = New-Object Windows.Controls.StackPanel; $script:dashUi.ClockList = $list; [void]$page.Children.Add($list)
    $name = New-Object Windows.Controls.TextBox; $name.Width = 200; $script:dashUi.ClockName = $name
    $filter = New-Object Windows.Controls.TextBox; $filter.Width = 300; $script:dashUi.ClockFilter = $filter
    $tzList = New-Object Windows.Controls.ListBox; $tzList.Height = 180; $script:dashUi.ClockTz = $tzList
    $script:allTz = @([TimeZoneInfo]::GetSystemTimeZones())
    function Fill-TzUnused([string]$f) {
        $script:dashUi.ClockTz.Items.Clear()
        foreach ($z in $script:allTz) { if (-not $f -or $z.DisplayName -like "*$f*" -or $z.Id -like "*$f*") { $it = New-Object Windows.Controls.ListBoxItem; $it.Content = $z.DisplayName; $it.Tag = $z.Id; [void]$script:dashUi.ClockTz.Items.Add($it) } }
    }
    Fill-Tz ''
    $filter.Add_TextChanged({ Fill-Tz $script:dashUi.ClockFilter.Text.Trim() })
    $add = D-Btn 'Add city' {
        $sel = $script:dashUi.ClockTz.SelectedItem
        if (-not $sel) { return }
        if (@($script:cfg.Clocks).Count -ge 4) { return }
        $n = $script:dashUi.ClockName.Text.Trim(); if (-not $n) { $n = (($sel.Content -replace '^\(.*?\)\s*', '') -split '[,\s]')[0] }
        $script:cfg.Clocks = @($script:cfg.Clocks) + @(@{ Name = $n; Tz = [string]$sel.Tag })
        Save-Settings; $script:dashUi.ClockName.Text = ''; Refresh-DashClocks
    }
    $form = New-Object Windows.Controls.StackPanel
    $nm = D-Row @((D-Text 'Name on the card' 12 'Normal' $dim), (D-Gap $name 0 0))
    $name.Margin = New-Object Windows.Thickness -ArgumentList 12, 0, 0, 0
    foreach ($e in (D-Text 'Add a city' 14 'SemiBold'), (D-Gap $nm 10), (D-Gap (D-Row @((D-Text 'Search time zones' 12 'Normal' $dim), $filter)) 10), (D-Gap $tzList 10), (D-Gap $add 12)) { [void]$form.Children.Add($e) }
    $filter.Margin = New-Object Windows.Thickness -ArgumentList 12, 0, 0, 0
    [void]$page.Children.Add((D-Gap (D-Panel $form) 14))
    $page
}
function Refresh-DashClocks {
    $list = $script:dashUi.ClockList; $list.Children.Clear()
    $i = 0
    foreach ($c in @($script:cfg.Clocks)) {
        $g = New-Object Windows.Controls.Grid
        $c0 = New-Object Windows.Controls.ColumnDefinition; $c0.Width = New-Object Windows.GridLength -ArgumentList 1, ([Windows.GridUnitType]::Star)
        $c1 = New-Object Windows.Controls.ColumnDefinition; $c1.Width = [Windows.GridLength]::Auto
        [void]$g.ColumnDefinitions.Add($c0); [void]$g.ColumnDefinitions.Add($c1)
        $sp = New-Object Windows.Controls.StackPanel
        [void]$sp.Children.Add((D-Text $c.Name 14 'SemiBold')); [void]$sp.Children.Add((D-Text $c.Tz 11.5 'Normal' $dim))
        $rm = New-Object Windows.Controls.Button; $rm.Content = 'Remove'; $rm.Tag = $i; $rm.VerticalAlignment = 'Center'
        $rm.Add_Click({ param($s, $e) $n = [int]$s.Tag; $script:cfg.Clocks = @(for ($k = 0; $k -lt @($script:cfg.Clocks).Count; $k++) { if ($k -ne $n) { @($script:cfg.Clocks)[$k] } }); Save-Settings; Refresh-DashClocks })
        [Windows.Controls.Grid]::SetColumn($rm, 1)
        [void]$g.Children.Add($sp); [void]$g.Children.Add($rm)
        $p = D-Panel $g 10; $p.Margin = New-Object Windows.Thickness -ArgumentList 0, 0, 0, 6
        [void]$list.Children.Add($p); $i++
    }
}

function Build-PageCountdown {
    $page = New-Object Windows.Controls.StackPanel
    [void]$page.Children.Add((D-Title 'Countdown' 'Days until a date you pick. Dates are written year-month-day, for example 2027-01-26.'))
    $label = New-Object Windows.Controls.TextBox; $label.Width = 260; $label.Text = [string]$script:cfg.CdLabel
    $date = New-Object Windows.Controls.TextBox; $date.Width = 140; $date.Text = [string]$script:cfg.CdDate
    $status = D-Text '' 12 'Normal' $dim
    $script:dashUi.CdLabel = $label; $script:dashUi.CdDate = $date; $script:dashUi.CdStatus = $status
    $form = New-Object Windows.Controls.StackPanel
    $r1 = D-Row @((D-Text 'Label' 13 'Normal'), $label); $r2 = D-Row @((D-Text 'Date' 13 'Normal'), $date)
    $label.Margin = New-Object Windows.Thickness -ArgumentList 60, 0, 0, 0; $date.Margin = New-Object Windows.Thickness -ArgumentList 66, 0, 0, 0
    $quick = D-Row @(
        (D-Btn '+7 days' { $script:dashUi.CdDate.Text = (Get-Date).AddDays(7).ToString('yyyy-MM-dd') }),
        (D-Btn '+30 days' { $script:dashUi.CdDate.Text = (Get-Date).AddDays(30).ToString('yyyy-MM-dd') }),
        (D-Btn '+100 days' { $script:dashUi.CdDate.Text = (Get-Date).AddDays(100).ToString('yyyy-MM-dd') })
    )
    $save = D-Btn 'Save' {
        $d = [DateTime]::MinValue
        if ([DateTime]::TryParseExact($script:dashUi.CdDate.Text.Trim(), 'yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture, 'None', [ref]$d)) {
            $script:cfg.CdDate = $d.ToString('yyyy-MM-dd'); $script:cfg.CdLabel = $script:dashUi.CdLabel.Text.Trim(); Save-Settings; $script:dashUi.CdStatus.Text = 'Saved.'
        } else { $script:dashUi.CdStatus.Text = 'Use the form year-month-day, for example 2027-01-26.' }
    }
    $clear = D-Btn 'Clear' { $script:cfg.CdDate = ''; $script:cfg.CdLabel = ''; Save-Settings; $script:dashUi.CdDate.Text = ''; $script:dashUi.CdLabel.Text = ''; $script:dashUi.CdStatus.Text = 'Cleared.' }
    foreach ($e in $r1, (D-Gap $r2 10), (D-Gap $quick 12), (D-Gap (D-Row @($save, $clear)) 12), (D-Gap $status 10)) { [void]$form.Children.Add($e) }
    [void]$page.Children.Add((D-Panel $form))
    $page
}

function Build-PageClipboard {
    $page = New-Object Windows.Controls.StackPanel
    [void]$page.Children.Add((D-Title 'Clipboard history' 'Your last 20 copied texts. They are kept in memory only: closing the widgets erases them, and nothing is written to disk. Copies from password managers are skipped.'))
    $pause = New-Object Windows.Controls.CheckBox; $pause.Content = (D-Text 'Pause recording' 13); $pause.IsChecked = [bool]$script:cfg.ClipPaused
    $pause.Add_Click({ param($s, $e) $script:cfg.ClipPaused = [bool]$s.IsChecked; Save-Settings })
    $list = New-Object Windows.Controls.ListBox; $list.Height = 330; $script:dashUi.ClipList = $list
    $btns = D-Row @(
        (D-Btn 'Copy selected back' { $i = $script:dashUi.ClipList.SelectedIndex; if ($i -ge 0) { Invoke-Action ('clip.copy:' + $i) } }),
        (D-Btn 'Clear history' { $script:clip.Clear(); $script:clipVer++; Refresh-DashClipboard })
    )
    foreach ($e in $pause, (D-Gap $list 12), (D-Gap $btns 12)) { [void]$page.Children.Add($e) }
    $page
}
function Refresh-DashClipboard {
    $l = $script:dashUi.ClipList; $sel = $l.SelectedIndex; $l.Items.Clear()
    foreach ($t in $script:clip) {
        $line = (($t -split "`r?`n" | Where-Object { $_.Trim() } | Select-Object -First 1)); if (-not $line) { $line = '(blank)' }
        if ($line.Length -gt 110) { $line = $line.Substring(0, 110) + '...' }
        $it = New-Object Windows.Controls.ListBoxItem; $it.Content = $line; $it.ToolTip = $(if ($t.Length -gt 600) { $t.Substring(0, 600) + '...' } else { $t })
        [void]$l.Items.Add($it)
    }
    if ($sel -ge 0 -and $sel -lt $l.Items.Count) { $l.SelectedIndex = $sel }
}

function Build-PageNetwork {
    $page = New-Object Windows.Controls.StackPanel
    [void]$page.Children.Add((D-Title 'Network and processes' 'Units for the network card and the sort order of the top-processes card.'))
    $net = D-Text '' 13 'SemiBold'; $proc = D-Text '' 13 'SemiBold'
    $script:dashUi.NetNow = $net; $script:dashUi.ProcNow = $proc
    $b1 = D-Row @((D-Btn 'Megabytes per second (MB/s)' { $script:cfg.NetUnit = 'MB'; Save-Settings; Refresh-DashNetwork }), (D-Btn 'Megabits per second (Mbps)' { $script:cfg.NetUnit = 'Mbit'; Save-Settings; Refresh-DashNetwork }))
    $b2 = D-Row @((D-Btn 'Sort by CPU' { $script:cfg.ProcSort = 'CPU'; Save-Settings; Refresh-DashNetwork }), (D-Btn 'Sort by memory' { $script:cfg.ProcSort = 'Memory'; Save-Settings; Refresh-DashNetwork }))
    $f1 = New-Object Windows.Controls.StackPanel
    foreach ($e in (D-Text 'Network speed unit' 14 'SemiBold'), (D-Gap $net 4), (D-Gap $b1 10)) { [void]$f1.Children.Add($e) }
    $f2 = New-Object Windows.Controls.StackPanel
    foreach ($e in (D-Text 'Top processes order' 14 'SemiBold'), (D-Gap $proc 4), (D-Gap $b2 10)) { [void]$f2.Children.Add($e) }
    [void]$page.Children.Add((D-Panel $f1)); [void]$page.Children.Add((D-Gap (D-Panel $f2) 12))
    $page
}
function Refresh-DashNetwork {
    $script:dashUi.NetNow.Text = 'Now showing: ' + $(if ($script:cfg.NetUnit -eq 'Mbit') { 'megabits per second' } else { 'megabytes per second' })
    $script:dashUi.ProcNow.Text = 'Now sorted by: ' + $script:cfg.ProcSort
}

function Build-PageDock {
    $page = New-Object Windows.Controls.StackPanel
    [void]$page.Children.Add((D-Title 'Dock and tools' 'The Dock is a separate program from the widgets.'))
    $status = D-Text '' 13 'SemiBold'; $script:dashUi.DockStatus = $status
    $btns = D-Row @(
        (D-Btn 'Start Dock' { Start-DeskScript 'desk-dock.ps1'; Start-Sleep -Milliseconds 1500; Refresh-DashDock }),
        (D-Btn 'Stop Dock' { Start-DeskScript 'desk-dock.ps1' '-Stop'; Start-Sleep -Milliseconds 1500; Refresh-DashDock }),
        (D-Btn 'Open the widgets folder' { Start-Process -FilePath "$env:windir\explorer.exe" -ArgumentList ('"' + $PSScriptRoot + '"') })
    )
    $tip = D-Text 'To pin an app, drag its .exe or shortcut onto the Dock. Right-click a Dock icon for Keep in Dock, Move left or right, and Quit Dock. To show only the Dock, turn on Settings > Personalization > Taskbar > Taskbar behaviors > Automatically hide the taskbar.' 12.5 'Normal' $dim
    $f = New-Object Windows.Controls.StackPanel
    foreach ($e in $status, (D-Gap $btns 12), (D-Gap (New-StartupToggle 'DeskDock' 'launch-dock.vbs' 'Start the Dock at sign-in') 16), (D-Gap $tip 14)) { [void]$f.Children.Add($e) }
    [void]$page.Children.Add((D-Panel $f))
    $page
}
function Refresh-DashDock {
    $running = $false; try { [void][Threading.EventWaitHandle]::OpenExisting('DeskDock.Stop'); $running = $true } catch { }
    $script:dashUi.DockStatus.Text = 'Dock status: ' + $(if ($running) { 'running' } else { 'not running' })
}

# ---------------------------------------------------------------- window
$script:dashNav = @(
    @('Overview', 'Widgets', { Refresh-DashOverview }), @('Island', 'Island and style', { Refresh-DashIsland }), @('Weather', 'Weather', { Refresh-DashWeather }), @('Notes', 'Notes', { }), @('Todo', 'To-do', { Refresh-DashTodo }),
    @('Pomodoro', 'Pomodoro', { }), @('Clocks', 'World clocks', { Refresh-DashClocks }), @('Countdown', 'Countdown', { }),
    @('Clipboard', 'Clipboard', { Refresh-DashClipboard }), @('Network', 'Network and processes', { Refresh-DashNetwork }), @('Icons', 'System icons', { Refresh-DashIcons }), @('Motion', 'Window animations', { Refresh-DashMotion }), @('Glass', 'Glass for apps', { Refresh-DashGlass }), @('Wallpaper', 'Live wallpaper', { Refresh-DashWallpaper }), @('Taskbar', 'Taskbar', { Refresh-DashTaskbar }), @('Jarvis', 'Jarvis (voice HUD)', { Refresh-DashJarvis }), @('Dock', 'Dock and tools', { Refresh-DashDock })
)
function Show-DashPage([string]$key) {
    if (-not $script:dashPages.ContainsKey($key)) {          # a page is built the first time it is opened, so the dashboard opens at once
        try { $pg = & $script:dashBuilders[$key] } catch { Log-Error $_; $pg = D-Text 'This page could not be opened. Details are in desk-widgets.log.' 13 }
        $script:dashPages[$key] = $pg; [void]$script:dashHost.Children.Add($pg)
    }
    foreach ($k in $script:dashPages.Keys) { $script:dashPages[$k].Visibility = $(if ($k -eq $key) { 'Visible' } else { 'Collapsed' }) }
    foreach ($n in $script:dashNav) { if ($n[0] -eq $key) { & $n[2] } }
    $script:dashUi.Scroll.ScrollToTop()
}
function New-DashboardContent {
    $root = New-Object Windows.Controls.Grid
    $root.Resources = [Windows.Markup.XamlReader]::Parse($dashXaml)
    $root.Background = New-Grad $script:dashBg @(0, 0.6, 1) 0 0 1 1
    $c0 = New-Object Windows.Controls.ColumnDefinition; $c0.Width = New-Object Windows.GridLength -ArgumentList 220
    $c1 = New-Object Windows.Controls.ColumnDefinition; $c1.Width = New-Object Windows.GridLength -ArgumentList 1, ([Windows.GridUnitType]::Star)
    [void]$root.ColumnDefinitions.Add($c0); [void]$root.ColumnDefinitions.Add($c1)
    # side navigation
    $side = New-Object Windows.Controls.StackPanel; $side.Margin = New-Object Windows.Thickness -ArgumentList 16, 20, 8, 16
    $logo = D-Text 'Desk Widgets' 18 'Bold'; $logo.Margin = New-Object Windows.Thickness -ArgumentList 8, 0, 0, 16
    $nav = New-Object Windows.Controls.ListBox; $nav.Background = [Windows.Media.Brushes]::Transparent; $nav.BorderThickness = New-Object Windows.Thickness -ArgumentList 0
    foreach ($n in $script:dashNav) { $it = New-Object Windows.Controls.ListBoxItem; $it.Content = (D-Text $n[1] 13.5 'Normal'); $it.Tag = $n[0]; [void]$nav.Items.Add($it) }
    $nav.Add_SelectionChanged({ param($s, $e) if ($s.SelectedItem) { Show-DashPage ([string]$s.SelectedItem.Tag) } })
    [void]$side.Children.Add($logo); [void]$side.Children.Add($nav)
    [Windows.Controls.Grid]::SetColumn($side, 0); [void]$root.Children.Add($side)
    # pages
    $scroll = New-Object Windows.Controls.ScrollViewer; $scroll.VerticalScrollBarVisibility = 'Auto'
    $host_ = New-Object Windows.Controls.Grid; $host_.Margin = New-Object Windows.Thickness -ArgumentList 12, 22, 28, 22
    $script:dashPages = @{}
    $script:dashBuilders = @{ Overview = { Build-PageOverview }; Island = { Build-PageIsland }; Weather = { Build-PageWeather }; Notes = { Build-PageNotes }; Todo = { Build-PageTodo }; Pomodoro = { Build-PagePomodoro }
                   Clocks = { Build-PageClocks }; Countdown = { Build-PageCountdown }; Clipboard = { Build-PageClipboard }; Network = { Build-PageNetwork }; Icons = { Build-PageIcons }; Motion = { Build-PageMotion }; Glass = { Build-PageGlass }; Wallpaper = { Build-PageWallpaper }; Dock = { Build-PageDock }; Taskbar = { Build-PageTaskbar }; Jarvis = { Build-PageJarvis } }
    $script:dashHost = $host_
    $scroll.Content = $host_; $script:dashUi.Scroll = $scroll; $script:dashUi.Nav = $nav
    [Windows.Controls.Grid]::SetColumn($scroll, 1); [void]$root.Children.Add($scroll)
    $root
}
function Show-Dashboard([string]$page = 'Overview') {
    if ($script:dash -and $script:dash.IsLoaded) {
        $script:dash.Activate(); $script:dash.WindowState = 'Normal'
    } else {
        $w = New-Object Windows.Window
        $w.Title = 'Desk Widgets - Dashboard'; $w.Width = 960; $w.Height = 680; $w.MinWidth = 760; $w.MinHeight = 520
        $w.WindowStartupLocation = 'CenterScreen'; $w.Background = [Windows.Media.Brushes]::Transparent
        $w.Content = New-DashboardContent
        $w.Add_Closed({ $script:dash = $null })
        $script:dash = $w
        $w.Show(); [void]$w.Activate()
        $dh = (New-Object Windows.Interop.WindowInteropHelper -ArgumentList $w).Handle
        [Windows.Interop.HwndSource]::FromHwnd($dh).CompositionTarget.BackgroundColor = [Windows.Media.Colors]::Transparent
        [DW]::WindowAcrylic($dh)                                   # acrylic (frosted) backdrop behind the whole dashboard
    }
    $i = 0; foreach ($n in $script:dashNav) { if ($n[0] -eq $page) { $script:dashUi.Nav.SelectedIndex = $i }; $i++ }
}

# time-zone list for the World clocks page (filled and re-filtered as you type)
function Fill-Tz([string]$f) {
    $script:dashUi.ClockTz.Items.Clear()
    foreach ($z in $script:allTz) {
        if (-not $f -or $z.DisplayName -like "*$f*" -or $z.Id -like "*$f*") {
            $it = New-Object Windows.Controls.ListBoxItem; $it.Content = $z.DisplayName; $it.Tag = $z.Id
            [void]$script:dashUi.ClockTz.Items.Add($it)
        }
    }
}

# ---------------------------------------------------------------- start-at-sign-in switches (scheduled tasks, current user, no admin)
# start-at-sign-in: one sign-in task starts the app, which then starts the parts switched on here (settings AutoStart)
$script:taskToPart = @{ DeskDock = 'Dock'; DeskWallpaper = 'Wallpaper'; DeskMotion = 'Motion'; DeskGlass = 'Glass'; DeskTaskbar = 'Taskbar'; DeskJarvis = 'Jarvis' }
function Get-AutoStart([string]$part) {
    $a = $script:cfg.AutoStart
    if ($a -is [hashtable]) { return [bool]$a[$part] }
    if ($a -and $null -ne $a.$part) { return [bool]$a.$part }
    $false
}
function Set-AutoStart([string]$part, [bool]$on) {
    $a = @{}
    if ($script:cfg.AutoStart -is [hashtable]) { $a = $script:cfg.AutoStart } elseif ($script:cfg.AutoStart) { foreach ($p in $script:cfg.AutoStart.PSObject.Properties) { $a[$p.Name] = [bool]$p.Value } }
    $a[$part] = $on; $script:cfg.AutoStart = $a; Save-Settings
}
function New-StartupToggle([string]$task, [string]$vbs, [string]$label) {
    $part = $script:taskToPart[$task]; if (-not $part) { $part = $task }
    $cb = New-Object Windows.Controls.CheckBox; $cb.Content = (D-Text $label 13); $cb.IsChecked = (Get-AutoStart $part); $cb.Tag = $part
    $cb.Add_Click({ param($s, $e) try { Set-AutoStart ([string]$s.Tag) ([bool]$s.IsChecked) } catch { Log-Error $_ } })
    $cb
}

# ---------------------------------------------------------------- live wallpaper page
function Build-PageWallpaper {
    $page = New-Object Windows.Controls.StackPanel
    [void]$page.Children.Add((D-Title 'Live wallpaper' '"Night Camp": a starry sky with a Milky Way, aurora, shooting stars, fireflies and a campfire. It plays on the main screen behind your widgets and windows.'))
    $status = D-Text '' 13 'SemiBold'; $script:dashUi.WallStatus = $status
    $note = D-Text '' 12 'Normal' $dim; $script:dashUi.WallNote = $note
    $vbs = { param([string]$arg) Start-DeskScript 'desk-wallpaper.ps1' $(if ($arg -eq 'stop') { '-Stop' } else { '' }) }
    $script:dashUi.WallVbs = $vbs
    $btns = D-Row @(
        (D-Btn 'Start' { & $script:dashUi.WallVbs ''; Start-Sleep -Milliseconds 2500; Refresh-DashWallpaper }),
        (D-Btn 'Stop' { & $script:dashUi.WallVbs 'stop'; Start-Sleep -Milliseconds 1800; Refresh-DashWallpaper }),
        (D-Btn 'Restart' { & $script:dashUi.WallVbs 'stop'; Start-Sleep -Milliseconds 2500; & $script:dashUi.WallVbs ''; Start-Sleep -Milliseconds 2500; Refresh-DashWallpaper })
    )
    $f = New-Object Windows.Controls.StackPanel
    foreach ($e in $status, (D-Gap $btns 12), (D-Gap (New-StartupToggle 'DeskWallpaper' 'launch-wallpaper.vbs' 'Start the live wallpaper at sign-in') 16)) { [void]$f.Children.Add($e) }
    [void]$page.Children.Add((D-Panel $f))
    # effects
    $fx = New-Object Windows.Controls.StackPanel
    [void]$fx.Children.Add((D-Text 'Effects' 14 'SemiBold'))
    foreach ($spec in @(@('WallAurora', 'Aurora curtains'), @('WallMeteors', 'Shooting stars'), @('WallFireflies', 'Fireflies'))) {
        $cb = New-Object Windows.Controls.CheckBox; $cb.Content = (D-Text $spec[1] 13); $cb.Tag = $spec[0]
        $cb.IsChecked = ($script:cfg[$spec[0]] -ne $false); $cb.Margin = New-Object Windows.Thickness -ArgumentList 0, 10, 0, 0
        $cb.Add_Click({ param($s, $e) $script:cfg[[string]$s.Tag] = [bool]$s.IsChecked; Save-Settings; $script:dashUi.WallNote.Text = 'Saved. Press Restart to apply.' })
        [void]$fx.Children.Add($cb)
    }
    $fps = D-Row @(
        (D-Btn '30 frames per second (lightest)' { $script:cfg.WallFps = 30; Save-Settings; $script:dashUi.WallNote.Text = 'Saved: 30 fps. Press Restart to apply.' }),
        (D-Btn '60 frames per second (smoother)' { $script:cfg.WallFps = 60; Save-Settings; $script:dashUi.WallNote.Text = 'Saved: 60 fps. Press Restart to apply.' })
    )
    [void]$fx.Children.Add((D-Gap (D-Text 'Frame rate' 14 'SemiBold') 18)); [void]$fx.Children.Add((D-Gap $fps 8)); [void]$fx.Children.Add((D-Gap $note 12))
    [void]$page.Children.Add((D-Gap (D-Panel $fx) 12))
    [void]$page.Children.Add((D-Gap (D-Text 'It pauses by itself while a full-screen app or a maximized window covers the desktop, and uses very little CPU. Your normal wallpaper image is never changed: stop the live wallpaper and it is back.' 12 'Normal' $dim) 12))
    $page
}
function Refresh-DashWallpaper {
    $running = $false; try { [void][Threading.EventWaitHandle]::OpenExisting('DeskWallpaper.Stop'); $running = $true } catch { }
    $script:dashUi.WallStatus.Text = 'Live wallpaper: ' + $(if ($running) { 'running' } else { 'not running' })
}

# ---------------------------------------------------------------- system icons page (macOS-style icon theme)
function Run-IconScript([string]$scriptArgs) {
    $out = Join-Path $env:TEMP 'desk-icons-out.txt'
    $script_ = Join-Path $PSScriptRoot 'icon-theme\apply-icons.ps1'
    $p = Start-Process -FilePath "$env:windir\System32\WindowsPowerShell\v1.0\powershell.exe" -WindowStyle Hidden -Wait -PassThru `
        -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -File "' + $script_ + '" ' + $scriptArgs) -RedirectStandardOutput $out -RedirectStandardError ($out + '.err')
    $lines = @(Get-Content $out -Encoding UTF8 -ErrorAction SilentlyContinue) + @(Get-Content ($out + '.err') -Encoding UTF8 -ErrorAction SilentlyContinue)
    $summary = @($lines | Where-Object { $_ } | Select-Object -Last 6) -join "`n"
    if ($p.ExitCode -ne 0 -and -not $summary) { $summary = 'The icon script reported an error (exit code ' + $p.ExitCode + ').' }
    $summary
}
function Build-PageIcons {
    $page = New-Object Windows.Controls.StackPanel
    [void]$page.Children.Add((D-Title 'Icons' 'A macOS-style icon theme for the parts of Windows that are not apps: folders, drives, This PC, Recycle Bin, Network and the file types Windows owns.'))
    $sheet = Join-Path $PSScriptRoot 'icon-theme\icons\sheet.png'
    if (Test-Path $sheet) {
        $bi = New-Object Windows.Media.Imaging.BitmapImage
        $bi.BeginInit(); $bi.UriSource = New-Object Uri -ArgumentList $sheet; $bi.CacheOption = 'OnLoad'; $bi.EndInit(); $bi.Freeze()
        $img = New-Object Windows.Controls.Image; $img.Source = $bi; $img.MaxHeight = 300; $img.Stretch = 'Uniform'; $img.HorizontalAlignment = 'Left'
        [void]$page.Children.Add((D-Panel $img 8))
    }
    $status = D-Text '' 13 'SemiBold'; $script:dashUi.IconStatus = $status
    $result = D-Text '' 12 'Normal' $dim; $script:dashUi.IconResult = $result
    $btns = D-Row @(
        (D-Btn 'Apply the icon theme' {
            $ans = [Windows.MessageBox]::Show("This changes the icons of folders, drives, This PC, the Recycle Bin, Network and some file types for your Windows user. A backup is saved first and the Restore button undoes everything. Your app icons are not touched.`n`nApply the theme?", 'System icons', 'YesNo', 'Question')
            if ($ans -eq 'Yes') { $script:dashUi.IconResult.Text = Run-IconScript '-Apply'; Refresh-DashIcons }
        }),
        (D-Btn 'Restore the original icons' { $script:dashUi.IconResult.Text = Run-IconScript '-Restore'; Refresh-DashIcons }),
        (D-Btn 'Preview the changes' { $script:dashUi.IconResult.Text = (Run-IconScript '-Apply -DryRun') })
    )
    $f = New-Object Windows.Controls.StackPanel
    $btns2 = D-Row @(
        (D-Btn 'Check what was applied' { $script:dashUi.IconResult.Text = Run-IconScript '-Check' }),
        (D-Btn 'Refresh icons (restarts Explorer)' {
            $ans = [Windows.MessageBox]::Show("This clears Windows' icon cache and restarts File Explorer. The taskbar and open File Explorer windows flicker or close for a few seconds. Your other programs are not affected.`n`nContinue?", 'Refresh icons', 'YesNo', 'Question')
            if ($ans -eq 'Yes') { $script:dashUi.IconResult.Text = Run-IconScript '-RefreshCache' }
        })
    )
    foreach ($e in $status, (D-Gap $btns 12), (D-Gap $btns2 8), (D-Gap $result 12)) { [void]$f.Children.Add($e) }
    [void]$page.Children.Add((D-Gap (D-Panel $f) 12))
    [void]$page.Children.Add((D-Gap (D-Text 'Only your own Windows user is changed (no administrator rights). Icons of installed apps stay as they are. Folders synced by OneDrive are skipped. If some icons look unchanged, sign out and back in, or press Ctrl+F5 in File Explorer.' 12 'Normal' $dim) 12))
    $page
}
function Refresh-DashIcons {
    $applied = Test-Path (Join-Path $PSScriptRoot 'icon-theme\backup.json')
    $script:dashUi.IconStatus.Text = 'Icon theme: ' + $(if ($applied) { 'applied' } else { 'not applied (your original icons)' })
}

# ---------------------------------------------------------------- window animations page (Mac-style genie, pop, zoom)
function Build-PageMotion {
    $page = New-Object Windows.Controls.StackPanel
    [void]$page.Children.Add((D-Title 'Window animations' 'Mac-style motion: windows genie into their Dock icon when you minimize and flow back out when you restore, pop in when they open, and zoom when they maximize.'))
    $status = D-Text '' 13 'SemiBold'; $script:dashUi.MotionStatus = $status
    $note = D-Text '' 12 'Normal' $dim; $script:dashUi.MotionNote = $note
    $vbs = { param([string]$arg) Start-DeskScript 'desk-motion.ps1' $(if ($arg -eq 'stop') { '-Stop' } else { '' }) }
    $script:dashUi.MotionVbs = $vbs
    $btns = D-Row @(
        (D-Btn 'Start' { & $script:dashUi.MotionVbs ''; Start-Sleep -Milliseconds 2500; Refresh-DashMotion }),
        (D-Btn 'Stop' { & $script:dashUi.MotionVbs 'stop'; Start-Sleep -Milliseconds 1800; Refresh-DashMotion }),
        (D-Btn 'Restart' { & $script:dashUi.MotionVbs 'stop'; Start-Sleep -Milliseconds 2500; & $script:dashUi.MotionVbs ''; Start-Sleep -Milliseconds 2500; Refresh-DashMotion })
    )
    $f = New-Object Windows.Controls.StackPanel
    foreach ($e in $status, (D-Gap $btns 12), (D-Gap (New-StartupToggle 'DeskMotion' 'launch-motion.vbs' 'Start the window animations at sign-in') 16)) { [void]$f.Children.Add($e) }
    [void]$page.Children.Add((D-Panel $f))
    $fx = New-Object Windows.Controls.StackPanel
    [void]$fx.Children.Add((D-Text 'Effects' 14 'SemiBold'))
    foreach ($spec in @(@('MotionMin', 'Genie on minimize and restore'), @('MotionOpen', 'Pop-in when a window opens'), @('MotionMax', 'Zoom on maximize and un-maximize'))) {
        $cb = New-Object Windows.Controls.CheckBox; $cb.Content = (D-Text $spec[1] 13); $cb.Tag = $spec[0]
        $cb.IsChecked = ($script:cfg[$spec[0]] -ne $false); $cb.Margin = New-Object Windows.Thickness -ArgumentList 0, 10, 0, 0
        $cb.Add_Click({ param($s, $e) $script:cfg[[string]$s.Tag] = [bool]$s.IsChecked; Save-Settings; $script:dashUi.MotionNote.Text = 'Saved. Press Restart to apply.' })
        [void]$fx.Children.Add($cb)
    }
    $spd = D-Row @(
        (D-Btn 'Fast' { $script:cfg.MotionSpeed = 'fast'; Save-Settings; $script:dashUi.MotionNote.Text = 'Saved: fast. Press Restart to apply.' }),
        (D-Btn 'Normal' { $script:cfg.MotionSpeed = 'normal'; Save-Settings; $script:dashUi.MotionNote.Text = 'Saved: normal. Press Restart to apply.' }),
        (D-Btn 'Slow' { $script:cfg.MotionSpeed = 'slow'; Save-Settings; $script:dashUi.MotionNote.Text = 'Saved: slow. Press Restart to apply.' })
    )
    [void]$fx.Children.Add((D-Gap (D-Text 'Speed' 14 'SemiBold') 18)); [void]$fx.Children.Add((D-Gap $spd 8)); [void]$fx.Children.Add((D-Gap $note 12))
    [void]$page.Children.Add((D-Gap (D-Panel $fx) 12))
    $safe = New-Object Windows.Controls.StackPanel
    [void]$safe.Children.Add((D-Text 'If a window ever stays invisible' 14 'SemiBold'))
    [void]$safe.Children.Add((D-Gap (D-Text 'The animations hide a window for a fraction of a second. This should never go wrong, but if a window stays invisible after the animations crashed, press this and it is put back.' 12 'Normal' $dim) 4))
    [void]$safe.Children.Add((D-Gap (D-Btn 'Fix invisible windows' { & $script:dashUi.MotionVbs 'recover'; $script:dashUi.MotionNote.Text = 'Done: any hidden window was put back.' }) 10))
    [void]$page.Children.Add((D-Gap (D-Panel $safe) 12))
    [void]$page.Children.Add((D-Gap (D-Text 'While the animations run, the built-in Windows minimize/maximize animation is switched off for this session (not saved), and it comes back when they stop. Windows of some programs (those built with WPF or as Store apps) cannot be animated and simply behave normally. Games and full-screen videos are left alone.' 12 'Normal' $dim) 12))
    $page
}
function Refresh-DashMotion {
    $running = $false; try { [void][Threading.EventWaitHandle]::OpenExisting('DeskMotion.Stop'); $running = $true } catch { }
    $script:dashUi.MotionStatus.Text = 'Window animations: ' + $(if ($running) { 'running' } else { 'not running' })
}

# ---------------------------------------------------------------- glass for the built-in Windows apps
$script:glassDefaults = @('explorer', 'notepad', 'WindowsTerminal', 'mspaint', 'Taskmgr', 'SnippingTool', 'chrome', 'Code')
function Get-GlassApps { if ($null -ne $script:cfg.GlassApps) { @($script:cfg.GlassApps | ForEach-Object { [string]$_ }) } else { @($script:glassDefaults) } }
function Build-PageGlass {
    $page = New-Object Windows.Controls.StackPanel
    [void]$page.Children.Add((D-Title 'Glass for apps' 'Gives the windows of the built-in Windows apps the same frosted glass as the widgets. It only asks Windows to draw a glass backdrop; it never touches the apps or their files, and everything goes back to normal when you stop it.'))
    $status = D-Text '' 13 'SemiBold'; $script:dashUi.GlassStatus = $status
    $note = D-Text '' 12 'Normal' $dim; $script:dashUi.GlassNote = $note
    $vbs = { param([string]$arg) Start-DeskScript 'desk-glass.ps1' $(if ($arg -eq 'stop') { '-Stop' } else { '' }) }
    $script:dashUi.GlassVbs = $vbs
    $btns = D-Row @(
        (D-Btn 'Start' { & $script:dashUi.GlassVbs ''; Start-Sleep -Milliseconds 2500; Refresh-DashGlass }),
        (D-Btn 'Stop' { & $script:dashUi.GlassVbs 'stop'; Start-Sleep -Milliseconds 1800; Refresh-DashGlass }),
        (D-Btn 'Restart' { & $script:dashUi.GlassVbs 'stop'; Start-Sleep -Milliseconds 2500; & $script:dashUi.GlassVbs ''; Start-Sleep -Milliseconds 2500; Refresh-DashGlass })
    )
    $f = New-Object Windows.Controls.StackPanel
    foreach ($e in $status, (D-Gap $btns 12), (D-Gap (New-StartupToggle 'DeskGlass' 'launch-glass.vbs' 'Start glass for apps at sign-in') 16)) { [void]$f.Children.Add($e) }
    [void]$page.Children.Add((D-Panel $f))
    # which apps
    $ap = New-Object Windows.Controls.StackPanel
    [void]$ap.Children.Add((D-Text 'Apps that get glass' 14 'SemiBold'))
    $cur = Get-GlassApps
    foreach ($spec in @(@('explorer', 'File Explorer (and Control Panel folders)'), @('notepad', 'Notepad'), @('WindowsTerminal', 'Windows Terminal'), @('mspaint', 'Paint'),
                        @('Taskmgr', 'Task Manager'), @('SnippingTool', 'Snipping Tool'), @('chrome', 'Google Chrome'), @('Code', 'Visual Studio Code'), @('msedge', 'Microsoft Edge'), @('ApplicationFrameHost', 'Store apps such as Calculator and Photos (experimental)'))) {
        $cb = New-Object Windows.Controls.CheckBox; $cb.Content = (D-Text $spec[1] 13); $cb.Tag = $spec[0]
        $cb.IsChecked = ($cur -contains $spec[0]); $cb.Margin = New-Object Windows.Thickness -ArgumentList 0, 10, 0, 0
        $cb.Add_Click({ param($s, $e)
            $list = @(Get-GlassApps | Where-Object { $_ -ne [string]$s.Tag })
            if ($s.IsChecked) { $list += [string]$s.Tag }
            $script:cfg.GlassApps = @($list); Save-Settings; $script:dashUi.GlassNote.Text = 'Saved. Press Restart to apply.' })
        [void]$ap.Children.Add($cb)
    }
    [void]$page.Children.Add((D-Gap (D-Panel $ap) 12))
    # look
    $lk = New-Object Windows.Controls.StackPanel
    [void]$lk.Children.Add((D-Text 'Look' 14 'SemiBold'))
    $sty = D-Row @(
        (D-Btn 'Acrylic (most glass)' { $script:cfg.GlassStyle = 'Acrylic'; Save-Settings; $script:dashUi.GlassNote.Text = 'Saved: Acrylic. Press Restart to apply.' }),
        (D-Btn 'Mica (soft)' { $script:cfg.GlassStyle = 'Mica'; Save-Settings; $script:dashUi.GlassNote.Text = 'Saved: Mica. Press Restart to apply.' })
    )
    [void]$lk.Children.Add((D-Gap $sty 10))
    $dk = New-Object Windows.Controls.CheckBox; $dk.Content = (D-Text 'Dark title bars' 13); $dk.IsChecked = ($script:cfg.GlassDark -ne $false); $dk.Margin = New-Object Windows.Thickness -ArgumentList 0, 14, 0, 0
    $dk.Add_Click({ param($s, $e) $script:cfg.GlassDark = [bool]$s.IsChecked; Save-Settings; $script:dashUi.GlassNote.Text = 'Saved. Press Restart to apply.' })
    $sh = New-Object Windows.Controls.CheckBox; $sh.Content = (D-Text 'Glass over the whole window, not just the title bar (experimental: dark text in some older apps can look see-through)' 13); $sh.IsChecked = ($script:cfg.GlassSheet -eq $true); $sh.Margin = New-Object Windows.Thickness -ArgumentList 0, 10, 0, 0
    $sh.Add_Click({ param($s, $e) $script:cfg.GlassSheet = [bool]$s.IsChecked; Save-Settings; $script:dashUi.GlassNote.Text = 'Saved. Press Restart to apply (windows already open need to be reopened to go back).' })
    [void]$lk.Children.Add($dk); [void]$lk.Children.Add($sh); [void]$lk.Children.Add((D-Gap $note 12))
    [void]$page.Children.Add((D-Gap (D-Panel $lk) 12))
    [void]$page.Children.Add((D-Gap (D-Text 'Good to know: apps that paint their own solid background keep it, so you get glass on the title bar and frame there; apps that draw transparently (Windows Terminal, parts of Explorer) show glass through. Windows only does this for apps running as you, so apps opened as administrator are left alone. If anything looks wrong, press Stop, or close and reopen that window.' 12 'Normal' $dim) 12))
    $page
}
function Refresh-DashGlass {
    $running = $false; try { [void][Threading.EventWaitHandle]::OpenExisting('DeskGlass.Stop'); $running = $true } catch { }
    $script:dashUi.GlassStatus.Text = 'Glass for apps: ' + $(if ($running) { 'running' } else { 'not running' })
}

. (Join-Path $PSScriptRoot 'taskbar-page.ps1')

. (Join-Path $PSScriptRoot 'jarvis-page.ps1')

. (Join-Path $PSScriptRoot 'island-page.ps1')
