# Dashboard page "Taskbar" (dot-sourced by dashboard.ps1): Windows' own taskbar settings + the glass taskbar switch.
if (-not ('TaskbarTools' -as [type])) {
    Add-Type -TypeDefinition @"
using System; using System.Runtime.InteropServices;
public static class TaskbarTools {
    [StructLayout(LayoutKind.Sequential)] struct RECT { public int L, T, R, B; }
    [StructLayout(LayoutKind.Sequential)] struct APPBARDATA { public int cbSize; public IntPtr hWnd; public uint uCallbackMessage; public uint uEdge; public RECT rc; public IntPtr lParam; }
    [DllImport("shell32.dll")] static extern UIntPtr SHAppBarMessage(uint msg, ref APPBARDATA d);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr FindWindow(string c, string t);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr SendMessageTimeout(IntPtr h, uint msg, UIntPtr w, string l, uint flags, uint timeout, out UIntPtr res);
    static APPBARDATA Data() { APPBARDATA d = new APPBARDATA(); d.cbSize = Marshal.SizeOf(typeof(APPBARDATA)); d.hWnd = FindWindow("Shell_TrayWnd", null); return d; }
    static long State() { APPBARDATA d = Data(); return (long)SHAppBarMessage(4, ref d); }            // ABM_GETSTATE
    public static bool GetAutoHide() { return (State() & 1) != 0; }
    public static void SetAutoHide(bool on) {                                                         // ABM_SETSTATE (keeps the always-on-top bit)
        long s = State(); s = on ? (s | 1) : (s & ~1L);
        APPBARDATA d = Data(); d.lParam = (IntPtr)s; SHAppBarMessage(10, ref d);
    }
    public static void Broadcast() { UIntPtr r; SendMessageTimeout((IntPtr)0xFFFF, 0x1A, UIntPtr.Zero, "TraySettings", 2, 2000, out r); }
}
"@
}
$script:tbAdv = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
$script:tbSearch = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search'
# key -> title, registry path, value name, default, options (label, value)
$script:tbSpecs = [ordered]@{
    Align   = @{ Title = 'Icon position';        Path = $script:tbAdv;    Name = 'TaskbarAl';            Def = 1; Opts = @(@('Left', 0), @('Centre', 1)) }
    Size    = @{ Title = 'Taskbar size';         Path = $script:tbAdv;    Name = 'TaskbarSi';            Def = 1; Opts = @(@('Small', 0), @('Medium', 1), @('Large', 2)); Restart = $true }
    Search  = @{ Title = 'Search';               Path = $script:tbSearch; Name = 'SearchboxTaskbarMode'; Def = 1; Opts = @(@('Hidden', 0), @('Icon', 1), @('Search box', 2)) }
    View    = @{ Title = 'Task View button';     Path = $script:tbAdv;    Name = 'ShowTaskViewButton';   Def = 1; Opts = @(@('Hide', 0), @('Show', 1)) }
    Widget  = @{ Title = 'Widgets button';       Path = $script:tbAdv;    Name = 'TaskbarDa';            Def = 1; Opts = @(@('Hide', 0), @('Show', 1)) }
    Combine = @{ Title = 'Combine app buttons';  Path = $script:tbAdv;    Name = 'TaskbarGlomLevel';     Def = 0; Opts = @(@('Always', 0), @('When full', 1), @('Never', 2)) }
}
function Get-TbValue($spec) {
    try { $v = (Get-ItemProperty -Path $spec.Path -Name $spec.Name -ErrorAction Stop).($spec.Name); if ($null -ne $v) { return [int]$v } } catch { }
    [int]$spec.Def
}
function Build-PageTaskbar {
    $page = New-Object Windows.Controls.StackPanel
    [void]$page.Children.Add((D-Title 'Taskbar' 'Give the Windows taskbar your own look, and change how it is laid out.'))
    $script:dashUi.TbNote = D-Text '' 12 'Normal' $dim
    # ---- Windows' own settings
    $s1 = New-Object Windows.Controls.StackPanel
    [void]$s1.Children.Add((D-Text 'Layout' 13.5 'SemiBold'))
    foreach ($key in $script:tbSpecs.Keys) {
        $spec = $script:tbSpecs[$key]; $v = Get-TbValue $spec
        $row = New-Object Windows.Controls.Grid; $row.Margin = New-Object Windows.Thickness -ArgumentList 0, 14, 0, 0
        $rc0 = New-Object Windows.Controls.ColumnDefinition; $rc1 = New-Object Windows.Controls.ColumnDefinition; $rc1.Width = [Windows.GridLength]::Auto
        [void]$row.ColumnDefinitions.Add($rc0); [void]$row.ColumnDefinitions.Add($rc1)
        $t = D-Text $spec.Title 13 'Normal'; $t.VerticalAlignment = 'Center'
        $ch = New-Choice @($spec.Opts | ForEach-Object { , @($_[0], ("$key|" + $_[1])) }) ("$key|$v") { param($tag) Set-TbOption $tag }
        [Windows.Controls.Grid]::SetColumn($ch, 1)
        [void]$row.Children.Add($t); [void]$row.Children.Add($ch); [void]$s1.Children.Add($row)
    }
    $ah = D-Toggle 'Hide the taskbar automatically' 'The Dock can take its place' ([TaskbarTools]::GetAutoHide()) { param($on) try { [TaskbarTools]::SetAutoHide($on); $script:dashUi.TbNote.Text = 'Done.' } catch { $script:dashUi.TbNote.Text = 'Windows would not change that.' } }
    $ah.Margin = New-Object Windows.Thickness -ArgumentList 0, 18, 0, 0; $script:dashUi.TbAuto = $ah.Switch; [void]$s1.Children.Add($ah)
    $btns = D-Row @(
        (D-Btn 'Open Windows taskbar settings' { Start-Process 'ms-settings:taskbar' }),
        (D-Btn 'Restart Explorer' {
            $m = 'Restart Windows Explorer now?' + [Environment]::NewLine + [Environment]::NewLine + 'The taskbar and desktop reload and open folder windows close. Your other apps keep running. Some taskbar changes (like the size) only show after this.'
            if ([Windows.MessageBox]::Show($m, 'Restart Explorer', 'YesNo', 'Question') -eq 'Yes') { Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue; $script:dashUi.TbNote.Text = 'Explorer is restarting.' } })
    )
    [void]$s1.Children.Add((D-Gap $btns 16)); [void]$s1.Children.Add((D-Gap $script:dashUi.TbNote 10))
    [void]$page.Children.Add((D-Panel $s1))
    # ---- look (desk-taskbar.ps1 draws it; it reads these settings again within a second, so changes show at once)
    $s2 = New-Object Windows.Controls.StackPanel
    $tg = D-Toggle 'Custom taskbar look' 'Runs now and every time you sign in. Off gives the normal taskbar back.' (Test-Part 'Taskbar') { param($on) Set-PartOn 'Taskbar' $on; Update-TbPreview; Invoke-Later 2500 { Refresh-DashTaskbar } }
    $script:dashUi.TbOn = $tg.Switch; [void]$s2.Children.Add($tg)
    $script:dashUi.TbGlassStatus = D-Text '' 12 'Normal' $script:sub; [void]$s2.Children.Add((Set-Margin $script:dashUi.TbGlassStatus 0 4 0 0))
    [void]$s2.Children.Add((Set-Margin (D-Text 'Style' 13.5 'SemiBold') 0 20 0 8))
    $cur = $(if ($script:cfg.TaskbarStyle) { [string]$script:cfg.TaskbarStyle } else { 'Acrylic' })
    [void]$s2.Children.Add((New-Choice @(@('Clear', 'Clear'), @('Tinted', 'Tinted'), @('Frosted', 'Frosted'), @('Acrylic', 'Acrylic')) $cur { param($v) $script:cfg.TaskbarStyle = $v; Save-Settings; Show-TbHint }))
    [void]$s2.Children.Add((Set-Margin (D-Text 'Colour' 13.5 'SemiBold') 0 20 0 8))
    $col = $(if ($script:cfg.TaskbarColor) { [string]$script:cfg.TaskbarColor } else { '#14161B' })
    $sw = New-Swatches @(@('Black', '#000000', '#000000'), @('Graphite', '#14161B', '#14161B'), @('Slate', '#1E2530', '#1E2530'), @('Navy', '#0F1B33', '#0F1B33'),
                         @('Plum', '#2A1630', '#2A1630'), @('Forest', '#10261C', '#10261C'), @('Mist', '#9AA0AA', '#9AA0AA'), @('White', '#F2F2F2', '#F2F2F2')) $col { param($v) $script:cfg.TaskbarColor = $v; Save-Settings; Show-TbHint }
    [void]$s2.Children.Add($sw)
    $op = New-Object Windows.Controls.Grid
    $oc0 = New-Object Windows.Controls.ColumnDefinition; $oc0.Width = [Windows.GridLength]::Auto; $oc1 = New-Object Windows.Controls.ColumnDefinition; $oc2 = New-Object Windows.Controls.ColumnDefinition; $oc2.Width = New-Object Windows.GridLength -ArgumentList 48
    foreach ($c in $oc0, $oc1, $oc2) { [void]$op.ColumnDefinitions.Add($c) }
    $ol = D-Text 'Colour strength' 13.5 'SemiBold'; $ol.VerticalAlignment = 'Center'; $ol.Margin = New-Object Windows.Thickness -ArgumentList 0, 0, 18, 0
    $sl = New-Object Windows.Controls.Slider; $sl.Minimum = 0; $sl.Maximum = 100; $sl.IsMoveToPointEnabled = $true; $sl.VerticalAlignment = 'Center'
    $sl.Value = $(if ($null -ne $script:cfg.TaskbarOpacity) { [double]$script:cfg.TaskbarOpacity } else { 32 })
    $ov = D-Text ([string][int]$sl.Value + '%') 12 'Normal' $script:sub; $ov.VerticalAlignment = 'Center'; $ov.HorizontalAlignment = 'Right'
    $script:dashUi.TbOpText = $ov
    $sl.Add_ValueChanged({ param($s, $e)
        $script:dashUi.TbOpText.Text = [string][int]$s.Value + '%'; $script:cfg.TaskbarOpacity = [int]$s.Value; Update-TbPreview
        if (-not $script:dashUi.TbSave) {          # save a moment after the last move, not on every step
            $script:dashUi.TbSave = New-Object Windows.Threading.DispatcherTimer; $script:dashUi.TbSave.Interval = [TimeSpan]::FromMilliseconds(350)
            $script:dashUi.TbSave.Add_Tick({ param($t, $x) $t.Stop(); Save-Settings; Show-TbHint })
        }
        $script:dashUi.TbSave.Stop(); $script:dashUi.TbSave.Start() })
    [Windows.Controls.Grid]::SetColumn($sl, 1); [Windows.Controls.Grid]::SetColumn($ov, 2)
    foreach ($e in $ol, $sl, $ov) { [void]$op.Children.Add($e) }
    [void]$s2.Children.Add((Set-Margin $op 0 16 0 0))
    $mx = D-Toggle 'Normal taskbar while an app is maximized' 'Keeps it easy to read over full windows' ($script:cfg.TaskbarMaxNormal -eq $true) { param($on) $script:cfg.TaskbarMaxNormal = $on; Save-Settings; Show-TbHint }
    [void]$s2.Children.Add((Set-Margin $mx 0 18 0 0))
    [void]$s2.Children.Add((Set-Margin (D-Text 'Clear: fully see-through. Tinted: your colour, no blur. Frosted: blur only. Acrylic: blur with your colour (colour and strength apply to Tinted and Acrylic). On some Windows 11 versions the taskbar keeps a solid layer of its own, so the effect can be partial. If it ever looks stuck, switch the look off, or press Restart Explorer below.' 12 'Normal' $script:mute) 0 18 0 0))
    $look = D-Panel $s2
    $page.Children.Insert(1, (Set-Margin $look 0 0 0 12))
    $page
}
function Set-TbOption([string]$tag) {
    $key, $val = $tag -split '\|', 2; $spec = $script:tbSpecs[$key]
    try {
        if (-not (Test-Path $spec.Path)) { New-Item -Path $spec.Path -Force | Out-Null }
        Set-ItemProperty -Path $spec.Path -Name $spec.Name -Value ([int]$val) -Type DWord -ErrorAction Stop
        [TaskbarTools]::Broadcast()
        $script:dashUi.TbNote.Text = $(if ($spec.Restart) { 'Saved. Press Restart Explorer to see the new size.' } else { 'Done. If the taskbar did not change, press Restart Explorer.' })
    } catch { $script:dashUi.TbNote.Text = 'Windows blocked this change (it protects some taskbar settings). Use "Open Windows taskbar settings" instead.' }
    Refresh-DashTaskbar
}
function Refresh-DashTaskbar {
    try { $script:dashUi.TbAuto.IsChecked = [TaskbarTools]::GetAutoHide() } catch { }
    Update-TbPreview
    $running = Test-Part 'Taskbar'
    if ($script:dashUi.TbOn) { $script:dashUi.TbOn.IsChecked = $running }
    $script:dashUi.TbGlassStatus.Text = $(if ($running) { 'On: ' + $(if ($script:cfg.TaskbarStyle) { $script:cfg.TaskbarStyle } else { 'Acrylic' }) } else { 'Off: the normal Windows taskbar' })
}
function Show-TbHint { Update-TbPreview; $script:dashUi.TbGlassStatus.Text = $(if (Test-Part 'Taskbar') { 'Saved. The taskbar changes in a moment.' } else { 'Saved. Switch the custom look on to see it.' }) }
