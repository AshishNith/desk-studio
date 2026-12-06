# The ten extra widgets (dot-sourced by desk-widgets.ps1): Network, Now Playing, Notes, To-do, Pomodoro/timer,
# Top processes, Clipboard history, World clocks, Volume + brightness, Countdown.
# Everything here runs inside the widget process; slow things (media, process list, brightness) run on a background worker.

# ---------------------------------------------------------------- shared state
$script:sync = [hashtable]::Synchronized(@{
    Stop = $false; WantMedia = $false; WantProcs = $false; WantBri = $false
    Media = @{ Has = $false }; Procs = $null; Bri = $null; BriSet = $null; MediaCmd = $null
})
$todoFile = Join-Path $DataDir 'todo.json'
$notesFile = Join-Path $DataDir 'notes.txt'
$script:todo = @(); $script:todoVer = 0; $script:notes = ''; $script:notesVer = 0
try { if (Test-Path $todoFile) { $script:todo = @(Get-Content $todoFile -Raw | ConvertFrom-Json | ForEach-Object { @{ Text = [string]$_.Text; Done = [bool]$_.Done } }) } } catch { $script:todo = @() }
try { if (Test-Path $notesFile) { $script:notes = [string](Get-Content $notesFile -Raw -Encoding UTF8) } } catch { }
function Save-Todo {
    ConvertTo-Json -InputObject @($script:todo | ForEach-Object { [ordered]@{ Text = $_.Text; Done = $_.Done } }) | Set-Content -Path $todoFile -Encoding UTF8
    $script:todoVer++
}
function Save-Notes { Set-Content -Path $notesFile -Value $script:notes -Encoding UTF8; $script:notesVer++ }

# ---------------------------------------------------------------- button actions (every clickable thing has a tag)
$script:clip = New-Object 'Collections.Generic.List[string]'
$script:pomo = @{ Mode = 'Focus'; Remaining = 1500; Running = $false; End = [DateTime]::MinValue; Sessions = 0; Flash = 0 }
function Get-PomoSeconds([string]$mode) {
    switch ($mode) {
        'Focus' { return [int]$script:cfg.PomoFocus * 60 }
        'Break' { return [int]$script:cfg.PomoBreak * 60 }
        'Long'  { return [int]$script:cfg.PomoLong * 60 }
        default { return [int]$script:cfg.TimerMin * 60 }
    }
}
function Invoke-Action([string]$tag) {
    $kind, $arg = $tag -split ':', 2
    switch ($kind) {
        'pomo.toggle' {
            $p = $script:pomo
            if ($p.Running) { $p.Remaining = [int][Math]::Max(1, [Math]::Ceiling(($p.End - (Get-Date)).TotalSeconds)); $p.Running = $false }
            else { $p.End = (Get-Date).AddSeconds($p.Remaining); $p.Running = $true }
        }
        'pomo.reset' { $script:pomo.Running = $false; $script:pomo.Remaining = Get-PomoSeconds $script:pomo.Mode }
        'pomo.mode' {
            $order = 'Focus', 'Break', 'Long', 'Timer'
            $i = [Array]::IndexOf($order, $script:pomo.Mode)
            $script:pomo.Mode = $order[($i + 1) % $order.Count]
            $script:pomo.Running = $false; $script:pomo.Remaining = Get-PomoSeconds $script:pomo.Mode
        }
        'media.prev'   { $script:sync.MediaCmd = 'prev' }
        'media.toggle' { $script:sync.MediaCmd = 'toggle' }
        'media.next'   { $script:sync.MediaCmd = 'next' }
        'todo.add' {
            $t = Show-InputDialog 'Add to-do' 'What needs doing?' ''
            if ($t) { $script:todo += @{ Text = $t; Done = $false }; Save-Todo }
        }
        'todo.toggle' {
            $i = [int]$arg
            if ($i -ge 0 -and $i -lt $script:todo.Count) { $script:todo[$i].Done = -not $script:todo[$i].Done; Save-Todo }
        }
        'notes.edit' { Show-Dashboard 'Notes' }
        'procs.sort' { $script:cfg.ProcSort = $(if ($script:cfg.ProcSort -eq 'CPU') { 'Memory' } else { 'CPU' }); Save-Settings }
        'clip.copy' {
            $i = [int]$arg
            if ($i -ge 0 -and $i -lt $script:clip.Count) {
                try { [Windows.Clipboard]::SetText($script:clip[$i]); $script:clipSeqIgnore = [DW]::GetClipboardSequenceNumber() } catch { }
            }
        }
        'vol.mute' { $v = [AudioVol]::Read(); if ($v[0] -ge 0) { [AudioVol]::SetMute($v[1] -lt 0.5) } }
        'dash.open' { Show-Dashboard 'Overview' }
        'top' { Invoke-TopAction $arg }
        'url' { Close-Popup; Start-Process $arg }
    }
}

# ---------------------------------------------------------------- small shared builders
function New-Header([string]$icon, [string]$title, $rightElement) {
    $left = New-IconText $icon $title 12 $white 'Bold'
    if ($rightElement) {
        $dock = New-Object Windows.Controls.DockPanel
        [Windows.Controls.DockPanel]::SetDock($rightElement, 'Right')
        [void]$dock.Children.Add($rightElement); [void]$dock.Children.Add($left.Root)
        return [pscustomobject]@{ Root = $dock; Text = $left.Text }
    }
    [pscustomobject]@{ Root = $left.Root; Text = $left.Text }
}
function New-Slider([string]$icon, [string]$tag) {
    $bar = New-Bar 34
    $bar.Root.Background = [Windows.Media.Brushes]::Transparent
    $bar.Root.Tag = $tag; $bar.Root.Cursor = [Windows.Input.Cursors]::Hand
    $ic = New-Icon $icon 17 $white; $ic.HorizontalAlignment = 'Left'; $ic.VerticalAlignment = 'Center'; $ic.Margin = New-Object Windows.Thickness -ArgumentList 10, 0, 0, 0; $ic.IsHitTestVisible = $false
    [Windows.Controls.Grid]::SetColumnSpan($ic, 2)
    [void]$bar.Root.Children.Add($ic)
    $bar.Root.Add_MouseLeftButtonDown({ param($s, $e) $e.Handled = $true; [void]$s.CaptureMouse(); Slider-Move $s $e $false })
    $bar.Root.Add_MouseMove({ param($s, $e) if ($s.IsMouseCaptured) { Slider-Move $s $e $false } })
    $bar.Root.Add_MouseLeftButtonUp({ param($s, $e) if ($s.IsMouseCaptured) { Slider-Move $s $e $true; $s.ReleaseMouseCapture() }; $e.Handled = $true })
    $bar
}
function Slider-Move($s, $e, [bool]$final) {
    $x = $e.GetPosition($s).X
    if ($s.Tag -eq 'vol' -and $x -lt 34 -and -not $final -and -not $script:sliderDrag) { Invoke-Action 'vol.mute'; $s.ReleaseMouseCapture(); return }
    $script:sliderDrag = -not $final
    $f = [Math]::Max(0.0, [Math]::Min(1.0, $x / [Math]::Max(1, $s.ActualWidth)))
    if ($s.Tag -eq 'vol') { [AudioVol]::SetVolume([float]$f); $script:vol.Level = $f; Set-Bar $script:vol.Bar $f $barBlue }
    else { Set-Bar $script:vol.BriBar $f $barBlue; if ($final) { $script:sync.BriSet = [int]($f * 100) } }
}

# ---------------------------------------------------------------- Network
$script:net = @{ LastRx = -1L; LastTx = -1L; LastT = [DateTime]::MinValue; Down = 0.0; Up = 0.0; HistD = New-Object 'Collections.Generic.List[double]'; HistU = New-Object 'Collections.Generic.List[double]'; TotRx = 0.0; TotTx = 0.0 }
function Get-NetBytes {
    # listing the adapters is the slow part, so the list of connected ones is kept for 20 seconds
    if (-not $script:nics -or ([DateTime]::UtcNow - $script:nicsAt).TotalSeconds -gt 20) {
        $script:nics = @([Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces() | Where-Object { $_.OperationalStatus -eq 'Up' -and $_.NetworkInterfaceType -ne 'Loopback' -and $_.NetworkInterfaceType -ne 'Tunnel' })
        $script:nicsAt = [DateTime]::UtcNow; $script:net.LastRx = -1L          # a changed list would read as a burst of traffic
    }
    $rx = 0L; $tx = 0L
    foreach ($n in $script:nics) { try { $s = $n.GetIPStatistics(); $rx += $s.BytesReceived; $tx += $s.BytesSent } catch { $script:nics = $null } }
    @($rx, $tx)
}
function Format-Speed([double]$bps) {
    if ($script:cfg.NetUnit -eq 'Mbit') { return ('{0:0.0} Mbps' -f ($bps * 8 / 1e6)) }
    if ($bps -ge 1MB) { return ('{0:0.0} MB/s' -f ($bps / 1MB)) }
    '{0:0} KB/s' -f ($bps / 1KB)
}
function Build-Network {
    $card = New-Card 200 190 16
    $sp = New-Object Windows.Controls.StackPanel
    $head = New-Header 'Network' 'NETWORK' $null
    $rows = @{}
    foreach ($spec in @(@('Down', 'Download', $cyan), @('Up', 'Upload', $accent2))) {
        $row = New-Object Windows.Controls.StackPanel; $row.Orientation = 'Horizontal'; Margin-Top $row 8
        $ic = New-Icon $spec[0] 18 $spec[2]; $ic.VerticalAlignment = 'Center'; $ic.Margin = New-Object Windows.Thickness -ArgumentList 0, 0, 10, 0
        $col = New-Object Windows.Controls.StackPanel
        $val = New-Text '0 KB/s' 18 $white 'SemiBold'
        [void]$col.Children.Add((New-Text $spec[1] 10.5 $dim 'Normal')); [void]$col.Children.Add($val)
        [void]$row.Children.Add($ic); [void]$row.Children.Add($col)
        $rows[$spec[0]] = $val; [void]$sp.Children.Add($row)
    }
    $sp.Children.Insert(0, $head.Root)
    $cv = New-Object Windows.Controls.Canvas; $cv.Width = 168; $cv.Height = 28; Margin-Top $cv 8
    $pd = New-Object Windows.Shapes.Polyline; $pd.Stroke = $cyan; $pd.StrokeThickness = 1.6; $pd.StrokeLineJoin = 'Round'
    $pu = New-Object Windows.Shapes.Polyline; $pu.Stroke = $accent2; $pu.StrokeThickness = 1.6; $pu.StrokeLineJoin = 'Round'
    [void]$cv.Children.Add($pd); [void]$cv.Children.Add($pu); [void]$sp.Children.Add($cv)
    $card.Child = $sp
    $ui.Network = @{ Down = $rows.Down; Up = $rows.Up; PD = $pd; PU = $pu; GW = 168.0; GH = 28.0 }
    $card
}
function Update-Network {
    $n = $script:net; $k = $ui.Network
    $b = Get-NetBytes; $now = Get-Date           # Get-NetBytes may reset LastRx, so it comes first
    if ($n.LastRx -ge 0) {
        $dt = ($now - $n.LastT).TotalSeconds
        if ($dt -gt 0.2) {
            $n.Down = [Math]::Max(0.0, ($b[0] - $n.LastRx) / $dt); $n.Up = [Math]::Max(0.0, ($b[1] - $n.LastTx) / $dt)
            $n.HistD.Add($n.Down); $n.HistU.Add($n.Up)
            while ($n.HistD.Count -gt 50) { $n.HistD.RemoveAt(0); $n.HistU.RemoveAt(0) }
        }
    }
    $n.LastRx = $b[0]; $n.LastTx = $b[1]; $n.LastT = $now
    $k.Down.Text = Format-Speed $n.Down; $k.Up.Text = Format-Speed $n.Up
    $max = 100KB; foreach ($v in $n.HistD) { if ($v -gt $max) { $max = $v } }; foreach ($v in $n.HistU) { if ($v -gt $max) { $max = $v } }
    foreach ($pair in @(@($k.PD, $n.HistD), @($k.PU, $n.HistU))) {
        $pl = $pair[0]; $h = $pair[1]; $c = $h.Count
        $pts = [Windows.Media.PointCollection]::new($c); $step = $k.GW / 49; $base = $k.GH - 1; $rise = ($k.GH - 3) / $max      # New-Object per point is slow
        for ($i = 0; $i -lt $c; $i++) { $pts.Add([Windows.Point]::new($i * $step, $base - $rise * $h[$i])) }
        $pl.Points = $pts
    }
}

# ---------------------------------------------------------------- Now Playing (Windows media session; works with Spotify, browsers, etc.)
function Build-NowPlaying {
    $card = New-Card 200 190 16
    $sp = New-Object Windows.Controls.StackPanel
    $head = New-Header 'Music' 'NOW PLAYING' $null
    $title = New-Text 'Nothing playing' 15 $white 'Bold'; Margin-Top $title 10; $title.TextWrapping = 'Wrap'; $title.MaxHeight = 40; $title.TextTrimming = 'WordEllipsis'
    $artist = New-Text '' 12 $dim 'Normal'; Margin-Top $artist 3
    $app = New-Text '' 10.5 $faint 'Normal'; Margin-Top $app 2
    $ctl = New-Object Windows.Controls.StackPanel; $ctl.Orientation = 'Horizontal'; $ctl.HorizontalAlignment = 'Center'; Margin-Top $ctl 10
    $prev = New-IconButton 'Prev' 22 'media.prev' $white
    $play = New-IconButton 'Play' 28 'media.toggle' $white
    $pause = New-IconButton 'Pause' 28 'media.toggle' $white; $pause.Visibility = 'Collapsed'
    $next = New-IconButton 'Next' 22 'media.next' $white
    foreach ($e in $prev, $play, $pause, $next) { [void]$ctl.Children.Add($e) }
    foreach ($e in $head.Root, $title, $artist, $app, $ctl) { [void]$sp.Children.Add($e) }
    $card.Child = $sp
    $ui.NowPlaying = @{ Title = $title; Artist = $artist; App = $app; Play = $play; Pause = $pause }
    $card
}
function Update-NowPlaying {
    $m = $script:sync.Media; $k = $ui.NowPlaying
    if ($m -and $m.Has -and $m.Title) {
        $k.Title.Text = [string]$m.Title; $k.Artist.Text = [string]$m.Artist
        $a = [string]$m.App; $k.App.Text = ($a -replace '!.*$', '' -replace '\.exe$', '' -replace '^.*\.', '')
        $playing = ($m.Status -eq 'Playing')
        $k.Play.Visibility = $(if ($playing) { 'Collapsed' } else { 'Visible' }); $k.Pause.Visibility = $(if ($playing) { 'Visible' } else { 'Collapsed' })
    } else {
        $k.Title.Text = 'Nothing playing'; $k.Artist.Text = 'Start music or a video'; $k.App.Text = ''
        $k.Play.Visibility = 'Visible'; $k.Pause.Visibility = 'Collapsed'
    }
}

# ---------------------------------------------------------------- Notes
function Build-Notes {
    $card = New-Card 200 190 16
    $sp = New-Object Windows.Controls.StackPanel
    $edit = New-IconButton 'Edit' 15 'notes.edit'
    $head = New-Header 'Notes' 'NOTES' $edit
    $body = New-Text '' 12.5 $white 'Normal'; Margin-Top $body 10
    $body.TextWrapping = 'Wrap'; $body.TextTrimming = 'WordEllipsis'; $body.MaxHeight = 110
    [void]$sp.Children.Add($head.Root); [void]$sp.Children.Add($body)
    $card.Child = $sp
    $ui.Notes = @{ Body = $body; Ver = -1 }
    $card
}
function Update-Notes {
    $k = $ui.Notes
    if ($k.Ver -eq $script:notesVer) { return }
    $k.Ver = $script:notesVer
    $t = ([string]$script:notes).Trim()
    if ($t) { $k.Body.Text = $t; $k.Body.Foreground = $white } else { $k.Body.Text = 'Click the pencil to write a note. It is saved in notes.txt.'; $k.Body.Foreground = $dim }
}

# ---------------------------------------------------------------- To-do
function Build-Todo {
    $card = New-Card 200 190 16
    $sp = New-Object Windows.Controls.StackPanel
    $add = New-IconButton 'Plus' 15 'todo.add'
    $head = New-Header 'Check' 'TO-DO' $add
    $list = New-Object Windows.Controls.StackPanel; Margin-Top $list 6
    [void]$sp.Children.Add($head.Root); [void]$sp.Children.Add($list)
    $card.Child = $sp
    $ui.Todo = @{ List = $list; Ver = -1 }
    $card
}
function Update-Todo {
    $k = $ui.Todo
    if ($k.Ver -eq $script:todoVer) { return }
    $k.Ver = $script:todoVer
    $k.List.Children.Clear()
    $open = @($script:todo | Where-Object { -not $_.Done }).Count
    if ($script:todo.Count -eq 0) { $t = New-Text 'Nothing to do. Click + to add a task.' 12 $dim 'Normal'; $t.TextWrapping = 'Wrap'; Margin-Top $t 8; [void]$k.List.Children.Add($t); return }
    $shown = 0
    for ($i = 0; $i -lt $script:todo.Count -and $shown -lt 5; $i++) {
        $item = $script:todo[$i]
        $row = New-Object Windows.Controls.StackPanel; $row.Orientation = 'Horizontal'; $row.Background = [Windows.Media.Brushes]::Transparent
        $row.Margin = New-Object Windows.Thickness -ArgumentList 0, 5, 0, 0
        $box = New-Object Windows.Controls.Border; $box.Width = 16; $box.Height = 16; $box.CornerRadius = New-Object Windows.CornerRadius -ArgumentList 8
        $box.BorderThickness = New-Object Windows.Thickness -ArgumentList 1.5; $box.VerticalAlignment = 'Center'; $box.Margin = New-Object Windows.Thickness -ArgumentList 0, 0, 9, 0
        if ($item.Done) { $box.Background = $cyan; $box.BorderBrush = $cyan; $box.Child = (New-Icon 'Check' 12 $white) } else { $box.BorderBrush = $dim }
        $tx = New-Text $item.Text 12.5 $(if ($item.Done) { $faint } else { $white }) 'Normal'
        $tx.MaxWidth = 140; $tx.VerticalAlignment = 'Center'
        if ($item.Done) { $tx.TextDecorations = [Windows.TextDecorations]::Strikethrough }
        [void]$row.Children.Add($box); [void]$row.Children.Add($tx)
        Make-Clickable $row ('todo.toggle:' + $i)
        [void]$k.List.Children.Add($row); $shown++
    }
    if ($script:todo.Count -gt $shown) { $m = New-Text ('+ ' + ($script:todo.Count - $shown) + ' more in the dashboard') 10.5 $faint 'Normal'; Margin-Top $m 6; [void]$k.List.Children.Add($m) }
}

# ---------------------------------------------------------------- Pomodoro + timer
function Build-Pomodoro {
    $card = New-Card 200 190 16
    $sp = New-Object Windows.Controls.StackPanel
    $mode = New-Text 'FOCUS' 11 $cyan 'Bold'; $mode.VerticalAlignment = 'Center'; $mode.Margin = New-Object Windows.Thickness -ArgumentList 0, 0, 2, 0
    $modeBtn = New-Object Windows.Controls.Border; $modeBtn.Background = [Windows.Media.Brushes]::Transparent; $modeBtn.Child = $mode; Make-Clickable $modeBtn 'pomo.mode'
    $head = New-Header 'Timer' 'POMODORO' $modeBtn
    $time = New-Text '25:00' 42 $white 'Light'; $time.HorizontalAlignment = 'Center'; Margin-Top $time 10
    $ctl = New-Object Windows.Controls.StackPanel; $ctl.Orientation = 'Horizontal'; $ctl.HorizontalAlignment = 'Center'; Margin-Top $ctl 6
    $play = New-IconButton 'Play' 26 'pomo.toggle' $white
    $pause = New-IconButton 'Pause' 26 'pomo.toggle' $white; $pause.Visibility = 'Collapsed'
    $reset = New-IconButton 'Reset' 22 'pomo.reset'
    foreach ($e in $play, $pause, $reset) { [void]$ctl.Children.Add($e) }
    $count = New-Text '' 10.5 $dim 'Normal'; $count.HorizontalAlignment = 'Center'; Margin-Top $count 4
    foreach ($e in $head.Root, $time, $ctl, $count) { [void]$sp.Children.Add($e) }
    $card.Child = $sp
    $ui.Pomodoro = @{ Mode = $mode; Time = $time; Play = $play; Pause = $pause; Count = $count; Card = $card }
    $card
}
function Update-Pomodoro {
    $p = $script:pomo; $k = $ui.Pomodoro
    if ($p.Running) {
        $rem = [int][Math]::Ceiling(($p.End - (Get-Date)).TotalSeconds)
        if ($rem -le 0) {
            $p.Running = $false
            if ($script:cfg.PomoSound) { try { [Media.SystemSounds]::Exclamation.Play() } catch { } }
            if ($p.Mode -eq 'Focus') { $p.Sessions++; $p.Mode = $(if ($p.Sessions % 4 -eq 0) { 'Long' } else { 'Break' }) }
            elseif ($p.Mode -eq 'Timer') { $p.Mode = 'Timer' } else { $p.Mode = 'Focus' }
            $p.Remaining = Get-PomoSeconds $p.Mode; $p.Flash = 6
            $rem = $p.Remaining
        } else { $p.Remaining = $rem }
    }
    $k.Time.Text = ('{0:00}:{1:00}' -f [Math]::Floor($p.Remaining / 60), ($p.Remaining % 60))
    $k.Mode.Text = @{ Focus = 'FOCUS'; Break = 'BREAK'; Long = 'LONG BREAK'; Timer = 'TIMER' }[$p.Mode]
    $k.Play.Visibility = $(if ($p.Running) { 'Collapsed' } else { 'Visible' }); $k.Pause.Visibility = $(if ($p.Running) { 'Visible' } else { 'Collapsed' })
    $k.Count.Text = ('Sessions today: {0}' -f $p.Sessions)
    if ($p.Flash -gt 0) { $p.Flash--; $k.Card.BorderBrush = $(if ($p.Flash % 2 -eq 0) { $cyan } else { $cardEdge }) } elseif ($p.Flash -eq 0) { $k.Card.BorderBrush = $cardEdge; $p.Flash = -1 }
}

# ---------------------------------------------------------------- Top processes (list comes from the background worker)
function Build-TopProcs {
    $card = New-Card 200 190 16
    $sp = New-Object Windows.Controls.StackPanel
    $sort = New-Text 'CPU' 11 $cyan 'Bold'; $sort.VerticalAlignment = 'Center'
    $sortBtn = New-Object Windows.Controls.Border; $sortBtn.Background = [Windows.Media.Brushes]::Transparent; $sortBtn.Child = $sort; Make-Clickable $sortBtn 'procs.sort'
    $head = New-Header 'List' 'TOP PROCESSES' $sortBtn
    [void]$sp.Children.Add($head.Root)
    $rows = @()
    foreach ($i in 0..4) {
        $name = New-Text '' 11.5 $white 'SemiBold'; $val = New-Text '' 11 $dim 'Normal'
        $r = New-Row $name $val; Margin-Top $r 6
        $bar = New-Bar 3; Margin-Top $bar.Root 2
        [void]$sp.Children.Add($r); [void]$sp.Children.Add($bar.Root)
        $rows += [pscustomobject]@{ Name = $name; Val = $val; Bar = $bar; Row = $r }
    }
    $card.Child = $sp
    $ui.TopProcs = @{ Sort = $sort; Rows = $rows }
    $card
}
function Update-TopProcs {
    $k = $ui.TopProcs; $pr = $script:sync.Procs
    $k.Sort.Text = $script:cfg.ProcSort.ToUpperInvariant()
    if (-not $pr) { return }
    $list = @($(if ($script:cfg.ProcSort -eq 'CPU') { $pr.Cpu } else { $pr.Mem }))
    $max = 0.0; foreach ($x in $list) { $v = $(if ($script:cfg.ProcSort -eq 'CPU') { $x.Cpu } else { $x.Mem }); if ($v -gt $max) { $max = $v } }
    if ($max -le 0) { $max = 1 }
    for ($i = 0; $i -lt 5; $i++) {
        $r = $k.Rows[$i]
        if ($i -lt $list.Count) {
            $x = $list[$i]; $v = $(if ($script:cfg.ProcSort -eq 'CPU') { $x.Cpu } else { $x.Mem })
            $r.Name.Text = $x.Name
            $r.Val.Text = $(if ($script:cfg.ProcSort -eq 'CPU') { ('{0:0.0}%' -f $x.Cpu) } else { ('{0:0} MB' -f $x.Mem) })
            Set-Bar $r.Bar ($v / $max) $barBlue
        } else { $r.Name.Text = ''; $r.Val.Text = ''; Set-Bar $r.Bar 0.001 $barBlue }
    }
}

# ---------------------------------------------------------------- Clipboard history (memory only, last 20)
$script:clipSeq = 0; $script:clipSeqIgnore = 0; $script:clipVer = 0
function Poll-Clipboard {
    if ($script:cfg.ClipPaused) { return }
    $seq = [DW]::GetClipboardSequenceNumber()
    if ($seq -eq $script:clipSeq) { return }
    if ($seq -eq $script:clipSeqIgnore) { $script:clipSeq = $seq; return }
    try {
        if ([Windows.Clipboard]::ContainsData('ExcludeClipboardContentFromMonitorProcessing')) { $script:clipSeq = $seq; return }   # password managers set this
        if ([Windows.Clipboard]::ContainsData('CanIncludeInClipboardHistory')) {
            $ms = [Windows.Clipboard]::GetData('CanIncludeInClipboardHistory')
            if ($ms -is [IO.MemoryStream]) { $b = $ms.ToArray(); if ($b.Length -ge 4 -and [BitConverter]::ToUInt32($b, 0) -eq 0) { $script:clipSeq = $seq; return } }
        }
        if ([Windows.Clipboard]::ContainsText()) {
            $t = [Windows.Clipboard]::GetText()
            if ($t -and $t.Trim()) {
                if ($t.Length -gt 5000) { $t = $t.Substring(0, 5000) }
                [void]$script:clip.Remove($t); $script:clip.Insert(0, $t)
                while ($script:clip.Count -gt 20) { $script:clip.RemoveAt(20) }
                $script:clipVer++
            }
        }
        $script:clipSeq = $seq
    } catch { }      # clipboard busy: try again next second
}
function Build-Clipboard {
    $card = New-Card 200 190 16
    $sp = New-Object Windows.Controls.StackPanel
    $count = New-Text '' 10.5 $dim 'Normal'; $count.VerticalAlignment = 'Center'
    $head = New-Header 'Clip' 'CLIPBOARD' $count
    [void]$sp.Children.Add($head.Root)
    $rows = @()
    foreach ($i in 0..3) {
        $b = New-Object Windows.Controls.Border; $b.Background = New-Brush '#1AFFFFFF'; $b.CornerRadius = New-Object Windows.CornerRadius -ArgumentList 8
        $b.Padding = New-Object Windows.Thickness -ArgumentList 8, 5, 8, 5; $b.Margin = New-Object Windows.Thickness -ArgumentList 0, 6, 0, 0
        $t = New-Text '' 11.5 $white 'Normal'; $b.Child = $t
        Make-Clickable $b ('clip.copy:' + $i)
        [void]$sp.Children.Add($b); $rows += [pscustomobject]@{ Box = $b; Text = $t }
    }
    $card.Child = $sp
    $ui.Clipboard = @{ Count = $count; Rows = $rows; Ver = -1 }
    $card
}
function Update-Clipboard {
    Poll-Clipboard
    $k = $ui.Clipboard
    if ($k.Ver -eq $script:clipVer) { return }
    $k.Ver = $script:clipVer
    $k.Count.Text = ('{0} of 20' -f $script:clip.Count)
    for ($i = 0; $i -lt 4; $i++) {
        $r = $k.Rows[$i]
        if ($i -lt $script:clip.Count) {
            $line = (($script:clip[$i] -split "`r?`n" | Where-Object { $_.Trim() } | Select-Object -First 1)); if (-not $line) { $line = '(blank)' }
            $r.Text.Text = $line.Trim(); $r.Box.Visibility = 'Visible'
        } else { $r.Box.Visibility = 'Hidden' }
    }
}

# ---------------------------------------------------------------- World clocks
function Build-WorldClocks {
    $card = New-Card 416 190 16
    $sp = New-Object Windows.Controls.StackPanel
    $head = New-Header 'Globe' 'WORLD CLOCKS' $null
    $grid = New-Object Windows.Controls.Primitives.UniformGrid; $grid.Rows = 1; $grid.Columns = 4; Margin-Top $grid 30
    [void]$sp.Children.Add($head.Root); [void]$sp.Children.Add($grid)
    $card.Child = $sp
    $ui.WorldClocks = @{ Grid = $grid; Cells = @(); Ver = -1 }
    $card
}
function Update-WorldClocks {
    $k = $ui.WorldClocks
    if ($k.Ver -ne $script:cfgVer) {
        $k.Ver = $script:cfgVer; $k.Grid.Children.Clear(); $k.Cells = @()
        foreach ($c in @($script:cfg.Clocks | Select-Object -First 4)) {
            $tz = $null; try { $tz = [TimeZoneInfo]::FindSystemTimeZoneById($c.Tz) } catch { }
            $sp = New-Object Windows.Controls.StackPanel
            $nm = New-Text $c.Name 11.5 $dim 'SemiBold'; $tm = New-Text '--:--' 26 $white 'SemiBold'; $sb = New-Text '' 10.5 $faint 'Normal'
            foreach ($e in $nm, $tm, $sb) { [void]$sp.Children.Add($e) }
            [void]$k.Grid.Children.Add($sp); $k.Cells += [pscustomobject]@{ Tz = $tz; Time = $tm; Sub = $sb }
        }
        if (@($script:cfg.Clocks).Count -eq 0) { $t = New-Text 'Add cities in the dashboard.' 12 $dim 'Normal'; [void]$k.Grid.Children.Add($t) }
    }
    $utc = [DateTime]::UtcNow; $local = [TimeZoneInfo]::Local
    foreach ($c in $k.Cells) {
        if (-not $c.Tz) { $c.Time.Text = '??'; continue }
        $t = [TimeZoneInfo]::ConvertTime($utc, $c.Tz)
        $c.Time.Text = $t.ToString('HH:mm')
        $diff = $c.Tz.GetUtcOffset($utc) - $local.GetUtcOffset($utc)
        $day = $(if ($t.Date -gt (Get-Date).Date) { ' tmrw' } elseif ($t.Date -lt (Get-Date).Date) { ' yest' } else { '' })
        $sign = $(if ($diff -lt [TimeSpan]::Zero) { '-' } else { '+' }); $a = $diff.Duration()
        $c.Sub.Text = ('{0}{1}h{2:00}{3}' -f $sign, [int][Math]::Floor($a.TotalHours), $a.Minutes, $day)
    }
}

# ---------------------------------------------------------------- Volume + brightness
$script:vol = @{ Level = 0.5; Bar = $null; BriBar = $null; Icon = $null; Muted = $null; BriRow = $null; Note = $null }
function Build-Volume {
    $card = New-Card 200 190 16
    $sp = New-Object Windows.Controls.StackPanel
    $head = New-Header 'Volume' 'SOUND & DISPLAY' $null
    $v = New-Slider 'Volume' 'vol'; Margin-Top $v.Root 22
    $b = New-Slider 'Sun' 'bri'; Margin-Top $b.Root 16
    $note = New-Text '' 10.5 $faint 'Normal'; Margin-Top $note 4
    foreach ($e in $head.Root, $v.Root, $b.Root, $note) { [void]$sp.Children.Add($e) }
    $card.Child = $sp
    $script:vol.Bar = $v; $script:vol.BriBar = $b; $script:vol.Note = $note
    $ui.Volume = @{ Row = $b.Root }
    $card
}
function Update-Volume {
    if (-not $script:sliderDrag) {
        $r = [AudioVol]::Read()
        if ($r[0] -ge 0) { $script:vol.Level = $r[0]; Set-Bar $script:vol.Bar $(if ($r[1] -ge 0.5) { 0.001 } else { $r[0] }) $barBlue }
        $bri = $script:sync.Bri
        if ($null -ne $bri -and $bri -ge 0) { Set-Bar $script:vol.BriBar ($bri / 100.0) $barBlue; $script:vol.Note.Text = '' }
        elseif ($null -ne $bri) { $ui.Volume.Row.Opacity = 0.35; $script:vol.Note.Text = 'Brightness control not available on this display' }
    }
}

# ---------------------------------------------------------------- Countdown
function Build-Countdown {
    $card = New-Card 200 190 14
    $sp = New-Object Windows.Controls.StackPanel
    $head = New-Header 'Flag' 'COUNTDOWN' $null
    $days = New-Text '--' 46 $cyan 'Light'; $days.HorizontalAlignment = 'Center'; Margin-Top $days 12
    $unit = New-Text 'days left' 11 $dim 'Normal'; $unit.HorizontalAlignment = 'Center'
    $label = New-Text '' 12.5 $white 'SemiBold'; $label.HorizontalAlignment = 'Center'; Margin-Top $label 8
    $date = New-Text '' 10.5 $faint 'Normal'; $date.HorizontalAlignment = 'Center'
    foreach ($e in $head.Root, $days, $unit, $label, $date) { [void]$sp.Children.Add($e) }
    $card.Child = $sp
    $ui.Countdown = @{ Days = $days; Unit = $unit; Label = $label; Date = $date; Ver = -1; Day = -1 }
    $card
}
function Update-Countdown {
    $k = $ui.Countdown; $today = (Get-Date).Date
    if ($k.Ver -eq $script:cfgVer -and $k.Day -eq $today.DayOfYear) { return }
    $k.Ver = $script:cfgVer; $k.Day = $today.DayOfYear
    $d = [DateTime]::MinValue
    if ($script:cfg.CdDate -and [DateTime]::TryParseExact([string]$script:cfg.CdDate, 'yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture, 'None', [ref]$d)) {
        $n = [int](($d.Date - $today).TotalDays)
        $k.Days.Text = [string][Math]::Abs($n)
        $k.Unit.Text = $(if ($n -eq 0) { 'today!' } elseif ($n -gt 0) { $(if ($n -eq 1) { 'day left' } else { 'days left' }) } else { 'days ago' })
        $k.Label.Text = [string]$script:cfg.CdLabel; $k.Date.Text = $d.ToString('d MMM yyyy')
    } else { $k.Days.Text = '--'; $k.Unit.Text = 'no date set'; $k.Label.Text = 'Set one in the dashboard'; $k.Date.Text = '' }
}

# ---------------------------------------------------------------- background worker (media, process list, brightness)
$script:workerScript = @'
$ErrorActionPreference = 'SilentlyContinue'
Add-Type -AssemblyName System.Runtime.WindowsRuntime
$null = [Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager, Windows.Media.Control, ContentType=WindowsRuntime]
$asTask = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]
function Await($op, [Type]$t) { $task = $asTask.MakeGenericMethod($t).Invoke($null, @($op)); if ($task.Wait(1500)) { $task.Result } }
$mgr = $null
$lastProcs = [DateTime]::MinValue; $lastBri = [DateTime]::MinValue
while (-not $sync.Stop) {
    try {
        if ($sync.WantMedia) {
            if (-not $mgr) { $mgr = Await ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager]::RequestAsync()) ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager]) }
            if ($mgr) {
                $s = $mgr.GetCurrentSession()
                $cmd = $sync.MediaCmd; $sync.MediaCmd = $null
                if ($s -and $cmd) { switch ($cmd) { 'toggle' { [void]$s.TryTogglePlayPauseAsync() } 'next' { [void]$s.TrySkipNextAsync() } 'prev' { [void]$s.TrySkipPreviousAsync() } }; Start-Sleep -Milliseconds 300 }
                if ($s) {
                    $p = Await ($s.TryGetMediaPropertiesAsync()) ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionMediaProperties])
                    $sync.Media = @{ Has = $true; Title = $p.Title; Artist = $p.Artist; Status = $s.GetPlaybackInfo().PlaybackStatus.ToString(); App = $s.SourceAppUserModelId }
                } else { $sync.Media = @{ Has = $false } }
            }
        }
        if ($sync.WantProcs -and -not $sync.Paused -and (([DateTime]::UtcNow - $lastProcs).TotalSeconds -ge 3)) {
            $lastProcs = [DateTime]::UtcNow
            $top = [ProcList]::Top()
            if ($top) { $sync.Procs = @{ Cpu = $top[0]; Mem = $top[1] } }
        }
        if ($null -ne $sync.BriSet) {
            $v = [int]$sync.BriSet; $sync.BriSet = $null
            Get-CimInstance -Namespace root/wmi -ClassName WmiMonitorBrightnessMethods | Invoke-CimMethod -MethodName WmiSetBrightness -Arguments @{ Timeout = [uint32]1; Brightness = [byte]$v } | Out-Null
            $sync.Bri = $v
        }
        if ($sync.WantBri -and (([DateTime]::UtcNow - $lastBri).TotalSeconds -ge 20)) {
            $lastBri = [DateTime]::UtcNow
            $b = Get-CimInstance -Namespace root/wmi -ClassName WmiMonitorBrightness | Select-Object -First 1
            $sync.Bri = $(if ($b) { [int]$b.CurrentBrightness } else { -1 })
        }
    } catch { }
    Start-Sleep -Milliseconds 700
}
'@
function Start-Worker {
    $rs = [runspacefactory]::CreateRunspace(); $rs.ApartmentState = 'MTA'; $rs.Open()
    $rs.SessionStateProxy.SetVariable('sync', $script:sync)
    $ps = [powershell]::Create(); $ps.Runspace = $rs
    [void]$ps.AddScript($script:workerScript)
    $script:worker = @{ PS = $ps; RS = $rs; Handle = $ps.BeginInvoke() }
}
function Stop-Worker { $script:sync.Stop = $true }
function Update-Wants {
    $script:sync.WantMedia = [bool](Get-Def 'NowPlaying').Window
    $script:sync.WantProcs = [bool](Get-Def 'TopProcs').Window
    $script:sync.WantBri = [bool](Get-Def 'Volume').Window
}
function Get-Def([string]$name) { $script:defs | Where-Object { $_.Name -eq $name } | Select-Object -First 1 }

# ---------------------------------------------------------------- registry of the new widgets (merged into $defs by the core)
$extraDefs = @(
    @{ Name = 'Network';    Title = 'Network';            Desc = 'Live download and upload speed';                  W = 200; H = 190; Anchor = 'TR'; X = 249; Y = 246;  Every = 1;  Build = { Build-Network };    Update = { Update-Network } },
    @{ Name = 'NowPlaying'; Title = 'Now Playing';        Desc = 'Current song with play, pause and skip';          W = 200; H = 190; Anchor = 'TR'; X = 33; Y = 452; Every = 1;  Build = { Build-NowPlaying }; Update = { Update-NowPlaying } },
    @{ Name = 'Notes';      Title = 'Notes';              Desc = 'Quick notes, saved in notes.txt';                 W = 200; H = 190; Anchor = 'TL'; X = 33; Y = 658; Every = 1;  Build = { Build-Notes };      Update = { Update-Notes } },
    @{ Name = 'TopProcs';   Title = 'Top processes';      Desc = 'Apps using the most CPU or memory';               W = 200; H = 190; Anchor = 'TR'; X = 249; Y = 452;  Every = 1;  Build = { Build-TopProcs };   Update = { Update-TopProcs } },
    @{ Name = 'Clipboard';  Title = 'Clipboard history';  Desc = 'Your last 20 copies (kept in memory only)';       W = 200; H = 190; Anchor = 'TR'; X = 33; Y = 658; Every = 1;  Build = { Build-Clipboard };  Update = { Update-Clipboard } },
    @{ Name = 'Todo';       Title = 'To-do';              Desc = 'Tasks you can tick off, saved in todo.json';      W = 200; H = 190; Anchor = 'TL'; X = 249; Y = 658; Every = 1;  Build = { Build-Todo };       Update = { Update-Todo } },
    @{ Name = 'Volume';     Title = 'Volume + brightness'; Desc = 'Sliders like Control Center';                    W = 200; H = 190; Anchor = 'TR'; X = 249; Y = 658; Every = 1;  Build = { Build-Volume };     Update = { Update-Volume } },
    @{ Name = 'Pomodoro';   Title = 'Pomodoro + timer';   Desc = 'Focus and break timer with a session count';     W = 200; H = 190; Anchor = 'TL'; X = 33; Y = 452; Every = 1;  Build = { Build-Pomodoro };   Update = { Update-Pomodoro } },
    @{ Name = 'Countdown';  Title = 'Countdown';          Desc = 'Days until a date you pick';                      W = 200; H = 190; Anchor = 'TL'; X = 465; Y = 40; Every = 1;  Build = { Build-Countdown };  Update = { Update-Countdown } },
    @{ Name = 'WorldClocks'; Title = 'World clocks';      Desc = 'A few cities side by side';                       W = 416; H = 190; Anchor = 'TR'; X = 33; Y = 40; Every = 1;  Build = { Build-WorldClocks }; Update = { Update-WorldClocks } }
)

# fake values so the preview image shows every card filled in
function Set-DemoData {
    $script:net.Down = 2.4MB; $script:net.Up = 310KB
    1..50 | ForEach-Object { $script:net.HistD.Add([Math]::Abs([Math]::Sin($_ / 5.0)) * 2.4MB + 200KB); $script:net.HistU.Add([Math]::Abs([Math]::Cos($_ / 7.0)) * 300KB + 20KB) }
    $script:net.LastRx = -1L
    $script:sync.Media = @{ Has = $true; Title = 'Blinding Lights'; Artist = 'The Weeknd'; Status = 'Playing'; App = 'Spotify.exe' }
    $script:sync.Procs = @{
        Cpu = @(@{ Name = 'Chrome'; Cpu = 14.2; Mem = 2100 }, @{ Name = 'Claude'; Cpu = 6.8; Mem = 640 }, @{ Name = 'Code'; Cpu = 3.1; Mem = 900 }, @{ Name = 'Dwm'; Cpu = 1.9; Mem = 120 }, @{ Name = 'Explorer'; Cpu = 0.8; Mem = 210 })
        Mem = @(@{ Name = 'Chrome'; Cpu = 14.2; Mem = 2100 }, @{ Name = 'Code'; Cpu = 3.1; Mem = 900 }, @{ Name = 'Claude'; Cpu = 6.8; Mem = 640 }, @{ Name = 'Explorer'; Cpu = 0.8; Mem = 210 }, @{ Name = 'Dwm'; Cpu = 1.9; Mem = 120 })
    }
    $script:sync.Bri = 70
    $script:todo = @(@{ Text = 'Reply to Aman'; Done = $true }, @{ Text = 'Finish the dashboard'; Done = $false }, @{ Text = 'Back up photos'; Done = $false }, @{ Text = 'Pay electricity bill'; Done = $false }); $script:todoVer++
    $script:notes = "Ideas for the weekend`nBuy USB-C cable`nCall the bank on Monday"; $script:notesVer++
    foreach ($t in 'git commit -m "update widgets"', 'https://open-meteo.com', 'Meeting at 4 pm', 'name@example.com', 'ipconfig /all') { $script:clip.Add($t) }; $script:clipVer++
    $script:pomo.Remaining = 1347; $script:pomo.Sessions = 2
    $script:cfg.CdLabel = 'Trip to Goa'; $script:cfg.CdDate = (Get-Date).AddDays(19).ToString('yyyy-MM-dd')
}
