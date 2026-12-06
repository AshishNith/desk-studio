# Dashboard page "Island and style" (dot-sourced by dashboard.ps1): the Dynamic Island switches and the widget style.
$script:islandFile = Join-Path $DataDir 'island.json'
function Get-IslandCfg {
    $c = @{ OverApps = 'tuck'; Volume = $true; Copied = $true; Track = $true; Swipe = $true; PageNow = $true; PageToday = $true; PageMixer = $true; PageQuick = $true }
    if (Test-Path $script:islandFile) { try { $j = Get-Content $script:islandFile -Raw | ConvertFrom-Json; foreach ($k in @($c.Keys)) { if ($null -ne $j.$k) { $c[$k] = $j.$k } } } catch { } }
    $c
}
function Set-IslandCfg($c) {
    ([ordered]@{ OverApps = [string]$c.OverApps; Volume = [bool]$c.Volume; Copied = [bool]$c.Copied; Track = [bool]$c.Track
        Swipe = [bool]$c.Swipe; PageNow = [bool]$c.PageNow; PageToday = [bool]$c.PageToday; PageMixer = [bool]$c.PageMixer; PageQuick = [bool]$c.PageQuick } | ConvertTo-Json) | Set-Content -Path $script:islandFile -Encoding UTF8
}
function Test-IslandRunning { try { $h = [Threading.EventWaitHandle]::OpenExisting('DeskIsland.Stop'); $h.Dispose(); $true } catch { $false } }
function Get-StyleName { switch ($script:theme) { 'Jarvis' { 'Jarvis HUD' } 'Glass' { 'Pure glass' } default { 'Minimal' } } }
function Set-WidgetTheme([string]$name) {
    if ($name -ne 'Minimal' -and $script:cfg.MiniSet) {          # give back the cards the minimal look had put away
        foreach ($n in @($script:cfg.MiniHid)) { if ($n) { $script:cfg.Enabled[[string]$n] = $true } }
        $script:cfg.MiniSet = $false; $script:cfg.MiniHid = @()
    }
    $script:cfg.Theme = $name; Save-Settings
    if ($name -ne 'Jarvis') { Start-DeskScript 'desk-jarvis.ps1' '-Stop' }
    if ($name -eq 'Jarvis') { Start-DeskScript 'desk-jarvis.ps1' }
    Start-DeskScript 'desk.ps1' '-Restart -Open'
}
function Build-PageIsland {
    $page = New-Object Windows.Controls.StackPanel
    [void]$page.Children.Add((D-Title 'Island and style' 'The Dynamic Island at the top of the screen shows your music, volume, battery and timers. Point at it to open it.'))
    # ---- on / off
    $s1 = New-Object Windows.Controls.StackPanel
    $on = New-Object Windows.Controls.CheckBox; $on.Content = (D-Text 'Show the Dynamic Island' 14 'SemiBold')
    $on.Add_Click({ param($s, $e)
        $script:cfg.Island = [bool]$s.IsChecked; Save-Settings
        if ($s.IsChecked) { Start-Island; $script:dashUi.IsStatus.Text = 'Starting...' } else { Stop-Island; $script:dashUi.IsStatus.Text = 'Island: off' } })
    $script:dashUi.IsOn = $on; [void]$s1.Children.Add($on)
    $script:dashUi.IsStatus = D-Text '' 12 'Normal' $dim; [void]$s1.Children.Add((D-Gap $script:dashUi.IsStatus 8))
    [void]$page.Children.Add((D-Panel $s1))
    # ---- over apps
    $s2 = New-Object Windows.Controls.StackPanel
    [void]$s2.Children.Add((D-Text 'When an app fills the screen' 14 'SemiBold'))
    $set = { param([string]$v) $c = Get-IslandCfg; $c.OverApps = $v; Set-IslandCfg $c; Refresh-DashIsland }
    $script:dashUi.IsSet = $set
    $row = D-Row @(
        (D-Btn 'Shrink to a thin pill' { & $script:dashUi.IsSet 'tuck' }),
        (D-Btn 'Stay as it is' { & $script:dashUi.IsSet 'show' }),
        (D-Btn 'Only on the desktop' { & $script:dashUi.IsSet 'home' })
    )
    [void]$s2.Children.Add((D-Gap $row 10))
    $script:dashUi.IsOver = D-Text '' 12 'Normal' $dim; [void]$s2.Children.Add((D-Gap $script:dashUi.IsOver 10))
    [void]$s2.Children.Add((D-Gap (D-Text 'It always hides during full-screen videos, games and presentations.' 12 'Normal' $dim) 4))
    [void]$page.Children.Add((D-Gap (D-Panel $s2) 12))
    # ---- pop-ups
    $s3 = New-Object Windows.Controls.StackPanel
    [void]$s3.Children.Add((D-Text 'Short pop-ups' 14 'SemiBold'))
    $script:dashUi.IsPops = @{}
    foreach ($spec in @(@('Track', 'A new song starts'), @('Volume', 'The volume changes'), @('Copied', 'Something is copied (what you copied is never read)'))) {
        $cb = New-Object Windows.Controls.CheckBox; $cb.Content = (D-Text $spec[1] 13); $cb.Tag = $spec[0]; $cb.Margin = New-Object Windows.Thickness -ArgumentList 0, 10, 0, 0
        $cb.Add_Click({ param($s, $e) $c = Get-IslandCfg; $c[[string]$s.Tag] = [bool]$s.IsChecked; Set-IslandCfg $c })
        $script:dashUi.IsPops[$spec[0]] = $cb; [void]$s3.Children.Add($cb)
    }
    [void]$page.Children.Add((D-Gap (D-Panel $s3) 12))
    # ---- screens (swipe)
    $s5 = New-Object Windows.Controls.StackPanel
    [void]$s5.Children.Add((D-Text 'Screens of the open island' 14 'SemiBold'))
    [void]$s5.Children.Add((D-Gap (D-Text 'Open the island and swipe sideways to change screen: two fingers left or right on the touchpad, the mouse wheel, or drag with the mouse or a finger. The dots at the bottom show where you are.' 12 'Normal' $dim) 4))
    $script:dashUi.IsPages = @{}
    foreach ($spec in @(
            @('Swipe', 'Swipe or scroll to change screen'),
            @('PageNow', 'Music: song, buttons and main volume'),
            @('PageToday', 'Today: clock, processor, memory, battery and timers'),
            @('PageMixer', 'Volume: a slider and mute button for every app that makes sound'),
            @('PageQuick', 'Quick: screenshot, lock, dashboard, sound settings'))) {
        $cb = New-Object Windows.Controls.CheckBox; $cb.Content = (D-Text $spec[1] 13); $cb.Tag = $spec[0]; $cb.Margin = New-Object Windows.Thickness -ArgumentList 0, 10, 0, 0
        $cb.Add_Click({ param($s, $e)
            $c = Get-IslandCfg; $c[[string]$s.Tag] = [bool]$s.IsChecked
            if (-not ($c.PageNow -or $c.PageToday -or $c.PageMixer -or $c.PageQuick)) { $c.PageNow = $true }      # at least one screen stays
            Set-IslandCfg $c; Refresh-DashIsland })
        $script:dashUi.IsPages[$spec[0]] = $cb; [void]$s5.Children.Add($cb)
    }
    [void]$s5.Children.Add((D-Gap (D-Text 'The volume screen only asks Windows which apps are playing sound and what their volume is (the same list as the Windows Volume Mixer). It stays on this PC, needs no administrator rights, and never hears or records any sound.' 12 'Normal' $dim) 10))
    [void]$page.Children.Add((D-Gap (D-Panel $s5) 12))
    # ---- style
    $s4 = New-Object Windows.Controls.StackPanel
    [void]$s4.Children.Add((D-Text 'Widget style' 14 'SemiBold'))
    [void]$s4.Children.Add((D-Gap (D-Text ('Now: ' + (Get-StyleName)) 12 'Normal' $dim) 6))
    $sty = D-Row @(
        (D-Btn 'Minimal' { Set-WidgetTheme 'Minimal' }),
        (D-Btn 'Jarvis HUD' { Set-WidgetTheme 'Jarvis' }),
        (D-Btn 'Pure glass' { Set-WidgetTheme 'Glass' })
    )
    [void]$s4.Children.Add((D-Gap $sty 10))
    [void]$s4.Children.Add((D-Gap (D-Text 'Changing the style restarts the widgets and reopens this dashboard after about 15 seconds. Each style remembers its own card positions.' 12 'Normal' $dim) 10))
    [void]$page.Children.Add((D-Gap (D-Panel $s4) 12))
    $page
}
function Refresh-DashIsland {
    $c = Get-IslandCfg
    $want = ($script:cfg.Island -eq $true) -or ($script:theme -eq 'Minimal' -and $script:cfg.Island -ne $false)
    $script:dashUi.IsOn.IsChecked = $want
    $script:dashUi.IsStatus.Text = 'Island: ' + $(if (Test-IslandRunning) { 'running' } else { 'not running' })
    $script:dashUi.IsOver.Text = 'Now: ' + $(switch ([string]$c.OverApps) { 'show' { 'it stays as it is' } 'home' { 'it shows only on the desktop' } default { 'it shrinks to a thin pill' } })
    foreach ($k in @($script:dashUi.IsPops.Keys)) { $script:dashUi.IsPops[$k].IsChecked = [bool]$c[$k] }
    foreach ($k in @($script:dashUi.IsPages.Keys)) { $script:dashUi.IsPages[$k].IsChecked = [bool]$c[$k] }
}
