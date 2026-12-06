# Desk Jarvis: an Iron-Man style J.A.R.V.I.S HUD in the middle of the home-screen desktop, connected to your voice. Original code.
# Normal user program: no admin, no registry writes, no recording. It draws one transparent window in the desktop layer (above the
# wallpaper, below your app windows, so it only shows on the home screen).
#
# VOICE: off until you click the glowing core (or tick the box in the dashboard). While on, the microphone feeds the speech
# recognizer that ships with Windows - it runs on this PC, nothing is recorded, saved or sent. Say "Jarvis" and then a command
# ("Jarvis, open Chrome"). Say just "Jarvis" and it waits ~8 seconds for the command. It has no power commands (no shutdown/restart).
#
#   desk-jarvis.ps1                         start (a second launch does nothing)
#   desk-jarvis.ps1 -Stop                   stop it
#   desk-jarvis.ps1 -Snapshot               draw preview images (jarvis\preview-*.png) and exit
#   desk-jarvis.ps1 -Test                   self-test: compile, recognise spoken test phrases from a generated wave file (no microphone)
param([switch]$Stop, [switch]$Snapshot, [switch]$Test, [int]$Seconds = 0)
$ErrorActionPreference = 'Stop'

if ($Stop) {
    try { $h = [Threading.EventWaitHandle]::OpenExisting('DeskJarvis.Stop'); [void]$h.Set(); 'Stop signal sent.' }
    catch { 'Jarvis is not running.' }
    return
}
. (Join-Path $PSScriptRoot 'native.ps1')          # app and data folders, shared start-up helpers
Set-DeskPriority
if (-not ($Snapshot -or $Test)) {      # the Minimal widget style (the default) has no HUD in the middle: the clock lives there
    $look = ''; try { $look = [string](Get-Content (Join-Path $DataDir 'settings.json') -Raw | ConvertFrom-Json).Theme } catch { }
    if ($look -ne 'Jarvis' -and $look -ne 'Glass') { 'Jarvis is part of the Jarvis HUD style; the Minimal style is on.'; return }
}

Add-Type -TypeDefinition @"
using System; using System.Runtime.InteropServices;
public static class WJ {
    [StructLayout(LayoutKind.Sequential)] public struct PT { public int X, Y; }
    [StructLayout(LayoutKind.Sequential)] struct MEMSTAT { public uint Len, Load; public ulong TotalPhys, AvailPhys, TotalPage, AvailPage, TotalVirt, AvailVirt, AvailExt; }
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr FindWindow(string c, string t);
    [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr h, int i);
    [DllImport("user32.dll")] public static extern int SetWindowLong(IntPtr h, int i, int v);
    [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint f);
    [DllImport("user32.dll")] static extern IntPtr WindowFromPoint(PT p);
    [DllImport("user32.dll")] static extern IntPtr GetAncestor(IntPtr h, uint f);
    [DllImport("user32.dll")] static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
    [DllImport("kernel32.dll")] static extern bool GlobalMemoryStatusEx(ref MEMSTAT m);
    [StructLayout(LayoutKind.Sequential)] struct RC { public int L, T, R, B; }
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RC r);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
    // where one of our own widget cards is: x, y, width, height in real pixels; empty when it is not on screen
    public static int[] CardRect(string title) {
        IntPtr h = FindWindow(null, title); RC r;
        if (h == IntPtr.Zero || !IsWindowVisible(h) || !GetWindowRect(h, out r)) return new int[0];
        return new int[] { r.L, r.T, r.R - r.L, r.B - r.T };
    }
    // keep the HUD at the very back, with the desktop layer (Progman) directly beneath it (same as the live wallpaper does)
    public static void KeepAtBack(IntPtr h) {
        SetWindowPos(h, new IntPtr(1), 0, 0, 0, 0, 0x13);
        IntPtr pm = FindWindow("Progman", null);
        if (pm != IntPtr.Zero) SetWindowPos(pm, h, 0, 0, 0, 0, 0x13);
    }
    public static bool WidgetsRunning() { return FindWindow(null, "DeskWidget TopBar") != IntPtr.Zero; }
    // true when the window is what you see at (x, y): nothing is covering it
    public static bool VisibleAt(IntPtr h, int x, int y) {
        PT p; p.X = x; p.Y = y;
        IntPtr w = WindowFromPoint(p);
        if (w == IntPtr.Zero) return false;
        return GetAncestor(w, 2) == h;
    }
    public static void Key(byte vk, int times) {
        for (int i = 0; i < times; i++) { keybd_event(vk, 0, 0, UIntPtr.Zero); keybd_event(vk, 0, 2, UIntPtr.Zero); }
    }
    public static int MemoryPercent() { MEMSTAT m = new MEMSTAT(); m.Len = (uint)Marshal.SizeOf(typeof(MEMSTAT)); return GlobalMemoryStatusEx(ref m) ? (int)m.Load : 0; }
}
"@
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms
Add-Type -ReferencedAssemblies PresentationCore, PresentationFramework, WindowsBase, System.Xaml, System.Speech -Path (Join-Path $PSScriptRoot 'jarvis\JarvisHud.cs')

$cfgFile = Join-Path $DataDir 'jarvis.json'
$logFile = Join-Path $DataDir 'desk-jarvis.log'
function Get-JCfg {
    $c = @{ Listen = $false; Speak = $true }
    if (Test-Path $cfgFile) { try { $j = Get-Content $cfgFile -Raw | ConvertFrom-Json; if ($null -ne $j.Listen) { $c.Listen = [bool]$j.Listen }; if ($null -ne $j.Speak) { $c.Speak = [bool]$j.Speak } } catch { } }
    $c
}
function Save-JCfg($c) { try { ([ordered]@{ Listen = [bool]$c.Listen; Speak = [bool]$c.Speak } | ConvertTo-Json) | Set-Content -Path $cfgFile -Encoding UTF8 } catch { } }

# ---------------------------------------------------------------- what Jarvis understands (all harmless)
$script:cmds = [ordered]@{}
function Add-Cmd([string[]]$phrases, [scriptblock]$do) { foreach ($p in $phrases) { $script:cmds[$p] = $do } }
function Open-It([string]$what) { try { Start-Process $what } catch { $script:lastErr = $_.Exception.Message } }
$jokes = @(
    'I would tell you a UDP joke, but you might not get it.',
    'Why do programmers prefer dark mode? Because light attracts bugs.',
    'There are ten kinds of people: those who understand binary, and those who do not.',
    'I told my computer I needed a break. Now it keeps sending me to sleep.'
)
Add-Cmd @('open dashboard', 'show dashboard', 'open the dashboard') { Start-DeskScript 'desk-widgets.ps1' '-Dashboard'; 'Opening the dashboard.' }
Add-Cmd @('open chrome', 'launch chrome') { Open-It 'chrome'; 'Opening Chrome.' }
Add-Cmd @('open notepad') { Open-It 'notepad'; 'Opening Notepad.' }
Add-Cmd @('open calculator') { Open-It 'calc'; 'Opening the calculator.' }
Add-Cmd @('open file explorer', 'open explorer', 'open this pc') { Open-It 'explorer.exe'; 'Opening File Explorer.' }
Add-Cmd @('open downloads') { Open-It 'shell:Downloads'; 'Opening your downloads.' }
Add-Cmd @('open settings') { Open-It 'ms-settings:'; 'Opening Settings.' }
Add-Cmd @('open task manager') { Open-It 'taskmgr'; 'Opening Task Manager.' }
Add-Cmd @('open terminal') { Open-It 'wt.exe'; 'Opening the terminal.' }
Add-Cmd @('open youtube') { Open-It 'https://www.youtube.com'; 'Opening YouTube.' }
Add-Cmd @('open google') { Open-It 'https://www.google.com'; 'Opening Google.' }
Add-Cmd @('what time is it', 'what is the time', 'tell me the time') { 'It is ' + (Get-Date).ToString('h:mm tt') + '.' }
Add-Cmd @('what is the date', 'what is today', 'what day is it', 'tell me the date') { 'Today is ' + (Get-Date).ToString('dddd, d MMMM') + '.' }
Add-Cmd @('battery status', 'how is the battery', 'what is the battery') {
    $p = [Windows.Forms.SystemInformation]::PowerStatus
    if ($p.BatteryChargeStatus -eq 'NoSystemBattery') { 'This PC has no battery. It is on mains power.' }
    else { 'Battery is at ' + [int]($p.BatteryLifePercent * 100) + ' percent' + $(if ($p.PowerLineStatus -eq 'Online') { ', and charging.' } else { '.' }) }
}
Add-Cmd @('system status', 'how is the system', 'how is the pc') {
    $cpu = 0; try { $cpu = [int]$script:cpuCounter.NextValue() } catch { }
    'Processor is at ' + $cpu + ' percent and memory is at ' + [WJ]::MemoryPercent() + ' percent.'
}
Add-Cmd @('volume up', 'louder') { [WJ]::Key(0xAF, 5); 'Volume up.' }
Add-Cmd @('volume down', 'quieter') { [WJ]::Key(0xAE, 5); 'Volume down.' }
Add-Cmd @('mute', 'unmute', 'toggle mute') { [WJ]::Key(0xAD, 1); 'Done.' }
Add-Cmd @('what is the weather', 'how is the weather', 'weather report') {
    try {
        $w = Get-Content (Join-Path $DataDir 'weather.json') -Raw | ConvertFrom-Json
        $r = Invoke-RestMethod -TimeoutSec 5 -Uri ('https://api.open-meteo.com/v1/forecast?latitude={0}&longitude={1}&current=temperature_2m,weather_code' -f $w.Lat.ToString([Globalization.CultureInfo]::InvariantCulture), $w.Lon.ToString([Globalization.CultureInfo]::InvariantCulture))
        $c = [int]$r.current.weather_code
        $desc = if ($c -eq 0) { 'clear' } elseif ($c -le 3) { 'partly cloudy' } elseif ($c -le 48) { 'foggy' } elseif ($c -le 67) { 'rainy' } elseif ($c -le 77) { 'snowy' } elseif ($c -le 82) { 'showery' } else { 'stormy' }
        'In ' + ($w.City -replace '[^\x20-\x7E]', '') + ' it is ' + [int][Math]::Round([double]$r.current.temperature_2m) + ' degrees and ' + $desc + '.'
    } catch { 'I could not reach the weather service.' }
}
Add-Cmd @('hello', 'good morning', 'good evening') {
    $h = (Get-Date).Hour; ($(if ($h -lt 12) { 'Good morning.' } elseif ($h -lt 18) { 'Good afternoon.' } else { 'Good evening.' })) + ' All systems are running.'
}
Add-Cmd @('how are you') { 'All systems are nominal.' }
Add-Cmd @('who are you', 'what are you') { 'I am Jarvis, your desktop assistant. Just another program on this PC.' }
Add-Cmd @('thank you', 'thanks') { 'Always a pleasure.' }
Add-Cmd @('tell me a joke') { Get-Random -InputObject $jokes }
Add-Cmd @('what can you do', 'help') { 'I can open apps and the dashboard, tell the time, date, weather, battery and system status, and change the volume. Say Jarvis first.' }
Add-Cmd @('stop listening', 'go to sleep', 'sleep mode') { $script:wantOff = $true; 'Going to standby. Click my core to wake me.' }
Add-Cmd @('be quiet', 'stop talking', 'shut up') { $script:voice.StopSpeaking(); '' }

$script:cpuCounter = $null
try { $script:cpuCounter = New-Object Diagnostics.PerformanceCounter 'Processor', '% Processor Time', '_Total'; [void]$script:cpuCounter.NextValue() } catch { }

function New-Hud {
    $v = New-Object JarvisVoice
    $v.Phrases = [string[]]@($script:cmds.Keys)
    $h = New-Object JarvisHud
    $h.Voice = $v
    $h.Scale = [Math]::Max(0.6, [Math]::Min(1.0, ([Windows.SystemParameters]::PrimaryScreenWidth - 876) / 620))
    $script:voice = $v
    $h
}

# ---------------------------------------------------------------- self-test (no window, no microphone)
if ($Test) {
    $hud = New-Hud
    "commands known: $($script:cmds.Count)"
    $wav = Join-Path ([IO.Path]::GetTempPath()) 'jarvis-selftest.wav'
    foreach ($phrase in 'jarvis open dashboard', 'jarvis what time is it', 'jarvis volume up', 'jarvis', 'open chrome') {
        "'$phrase' -> " + $script:voice.SelfTest($phrase, $wav)
    }
    Remove-Item $wav -ErrorAction SilentlyContinue
    "speech recognizers: " + (@([Speech.Recognition.SpeechRecognitionEngine]::InstalledRecognizers() | ForEach-Object { $_.Culture.Name }) -join ', ')
    return
}
if ($Snapshot) {
    $hud = New-Hud
    $out = Join-Path $PSScriptRoot 'jarvis'
    foreach ($m in 0..4) { [JarvisHud]::RenderPng((Join-Path $out "preview-$m.png"), $m, 40); "Preview written to $(Join-Path $out "preview-$m.png")" }
    $list = Join-Path $out 'preview-cards.json'                       # written by: desk-widgets.ps1 -Snapshot (default positions)
    if (Test-Path $list) {
        $cards = @((Get-Content $list -Raw | ConvertFrom-Json) | ForEach-Object { $_ })
        $names = [string[]]@($cards | ForEach-Object { $_.Name })
        $rects = [double[]]@($cards | ForEach-Object { $_.X; $_.Y; $_.W; $_.H })
        'wired: ' + [JarvisHud]::RenderLinkedPng((Join-Path $out 'preview-linked.png'), $names, $rects, (1536 / 2 - [JarvisHud]::CX), (864 / 2 - 20 - [JarvisHud]::CY), 'Weather')
    }
    return
}

# ---------------------------------------------------------------- run
$mutex = New-Object Threading.Mutex -ArgumentList $false, 'DeskJarvis.Single'
if (-not $mutex.WaitOne(0)) { 'Jarvis is already running.'; return }
$stopEvt = New-Object Threading.EventWaitHandle -ArgumentList $false, ([Threading.EventResetMode]::ManualReset), 'DeskJarvis.Stop'
$hud = New-Hud
$cfg = Get-JCfg
$script:armedUntil = [DateTime]::MinValue
$script:wantOff = $false

$win = New-Object Windows.Window
$win.WindowStyle = 'None'; $win.AllowsTransparency = $true; $win.Background = [Windows.Media.Brushes]::Transparent
$win.ResizeMode = 'NoResize'; $win.ShowInTaskbar = $false; $win.ShowActivated = $false; $win.Topmost = $false
$win.SizeToContent = 'WidthAndHeight'; $win.Title = 'DeskJarvis'; $win.Content = $hud
$win.Left = -10000; $win.Top = -10000
$win.Show()
$hwnd = (New-Object Windows.Interop.WindowInteropHelper -ArgumentList $win).Handle
$ex = [WJ]::GetWindowLong($hwnd, -20)
[void][WJ]::SetWindowLong($hwnd, -20, ($ex -bor 0x80 -bor 0x08000000))       # tool window (no Alt+Tab), never takes focus
$sc = [Windows.Media.VisualTreeHelper]::GetDpi($win).DpiScaleX
$sw = [Windows.SystemParameters]::PrimaryScreenWidth; $sh = [Windows.SystemParameters]::PrimaryScreenHeight
$win.Left = ($sw - [JarvisHud]::W * $hud.Scale) / 2
$win.Top = $sh / 2 - 20 - [JarvisHud]::CY * $hud.Scale                         # core in the middle (a little high, clear of the Dock); the widgets' console layout uses the same centre
[WJ]::KeepAtBack($hwnd)
$hud.StartAnimation()

function Say([string]$text) {
    if (-not $text) { return }
    $hud.Line2 = 'JARVIS: ' + $text
    if ($cfg.Speak) { $script:voice.Speak($text) }
}
function Set-Listening([bool]$on, [bool]$announce) {
    if ($on) {
        $err = $script:voice.Start()
        if ($err) { $hud.Listening = $false; $cfg.Listen = $false; $hud.Line1 = ''; $hud.Line2 = 'Microphone unavailable: ' + $err; Save-JCfg $cfg; return }
        $hud.Listening = $true; $cfg.Listen = $true
        $hud.Line1 = 'Say "Jarvis", then a command'
        if ($announce) { Say 'Voice online. Say Jarvis, then a command.' }
    } else {
        $script:voice.StopSpeaking(); $script:voice.Stop()
        $hud.Listening = $false; $hud.Armed = $false; $cfg.Listen = $false; $script:armedUntil = [DateTime]::MinValue
        $hud.Line1 = ''
    }
    Save-JCfg $cfg
}
$hud.Add_CoreClick({ try { Set-Listening (-not $hud.Listening) $true } catch { Add-Content $logFile ("{0:s} {1}" -f (Get-Date), $_) } })

# right-click on the core: a small menu
$menu = New-Object Windows.Controls.ContextMenu
$miListen = New-Object Windows.Controls.MenuItem; $miListen.Header = 'Listen to my voice'; $miListen.IsCheckable = $true
$miSpeak = New-Object Windows.Controls.MenuItem; $miSpeak.Header = 'Speak replies out loud'; $miSpeak.IsCheckable = $true
$miDash = New-Object Windows.Controls.MenuItem; $miDash.Header = 'Open dashboard...'
$miQuit = New-Object Windows.Controls.MenuItem; $miQuit.Header = 'Close Jarvis'
foreach ($m in $miListen, $miSpeak, (New-Object Windows.Controls.Separator), $miDash, $miQuit) { [void]$menu.Items.Add($m) }
$hud.ContextMenu = $menu
$menu.Add_Opened({ $miListen.IsChecked = $hud.Listening; $miSpeak.IsChecked = [bool]$cfg.Speak })
$miListen.Add_Click({ try { Set-Listening ([bool]$miListen.IsChecked) $false } catch { Add-Content $logFile ("{0:s} {1}" -f (Get-Date), $_) } })
$miSpeak.Add_Click({ $cfg.Speak = [bool]$miSpeak.IsChecked; Save-JCfg $cfg })
$miDash.Add_Click({ Start-DeskScript 'desk-widgets.ps1' '-Dashboard' })

function Handle-Heard([string]$raw) {
    $parts = $raw -split '\|'
    $conf = 0.0; [void][double]::TryParse($parts[1], [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$conf)
    $t = $parts[0].ToLowerInvariant().Trim()
    $prefixed = [bool]($t -match '^(hey )?jarvis\b')
    $cmd = ($t -replace '^(hey )?jarvis\s*', '').Trim()
    if (-not $cmd) {                                              # only the wake word
        if ($conf -ge 0.6) { $script:armedUntil = (Get-Date).AddSeconds(8); $hud.Armed = $true; $hud.Line1 = ''; Say 'At your service.' }
        return
    }
    $armed = ((Get-Date) -lt $script:armedUntil)
    if (-not $prefixed -and -not $armed) { return }              # a command without the wake word is ignored unless it just woke up
    if ($conf -lt 0.55) { return }
    $do = $script:cmds[$cmd]
    if (-not $do) { return }
    $hud.Line1 = [string][char]0x201C + $cmd + [char]0x201D
    $hud.Busy = $true
    $reply = ''
    try { $reply = [string](& $do) } catch { $reply = 'Sorry, that did not work.'; Add-Content $logFile ("{0:s} {1}" -f (Get-Date), $_) }
    $hud.Busy = $false
    $script:armedUntil = (Get-Date).AddSeconds(8); $hud.Armed = $true
    Show-Focus $cmd
    Say $reply
}

# ---------------------------------------------------------------- wiring to the widget cards
$cardNames = 'Stats', 'Calendar', 'Clock', 'Storage', 'Weather', 'Network', 'NowPlaying', 'Notes', 'Todo', 'Pomodoro', 'TopProcs', 'Clipboard', 'WorldClocks', 'Volume', 'Countdown'
$focusFile = Join-Path $DataDir 'jarvis-focus.txt'
$statusFile = Join-Path $DataDir 'jarvis-status.txt'
$focusEvt = New-Object Threading.EventWaitHandle -ArgumentList $false, ([Threading.EventResetMode]::AutoReset), 'DeskJarvis.Focus'
$script:wired = $null
# which cards a command is about: their traces turn amber and the cards' frames light up
function Show-Focus([string]$cmd) {
    $names = switch -Regex ($cmd) {
        'time|date|today|day is' { 'WorldClocks,Calendar'; break }
        'weather'                { 'Weather'; break }
        'battery'                { 'Stats'; break }
        'system|how is the pc'   { 'Stats,TopProcs'; break }
        'volume|louder|quieter|mute' { 'NowPlaying'; break }
        'chrome|youtube|google'  { 'Network'; break }
        'explorer|downloads|this pc' { 'Storage'; break }
        'task manager'           { 'TopProcs'; break }
        '^(open|show|launch)'    { 'Stats'; break }
    }
    if (-not $names) { return }
    $hud.Focus($names, 4.0)
    try { Set-Content -Path $focusFile -Value $names -Encoding ASCII; [void]$focusEvt.Set() } catch { }
}
function Update-Links {
    $names = New-Object Collections.Generic.List[string]; $rects = New-Object Collections.Generic.List[double]
    foreach ($n in $cardNames) {
        $r = [WJ]::CardRect('DeskWidget ' + $n)
        if ($r.Count -ne 4) { continue }
        $names.Add($n); foreach ($v in $r) { $rects.Add($v / $sc) }
    }
    $wired = $hud.SetCards($names.ToArray(), $rects.ToArray(), $win.Left, $win.Top)
    if ($wired -ne $script:wired) { $script:wired = $wired; Set-Content -Path $statusFile -Value ('cards wired to the core: ' + $wired) -Encoding UTF8 }
}

# commands arrive from the recognizer thread through a queue; they run here on the window thread
$cmdTimer = New-Object Windows.Threading.DispatcherTimer
$cmdTimer.Interval = [TimeSpan]::FromMilliseconds(150)
$cmdTimer.Add_Tick({
    try {
        $item = $null
        while ($script:voice.Heard.TryDequeue([ref]$item)) { Handle-Heard $item }
        if ($script:wantOff) { $script:wantOff = $false; Start-Sleep -Milliseconds 100; Set-Listening $false $false }
        if ($hud.Armed -and (Get-Date) -ge $script:armedUntil) { $hud.Armed = $false; $hud.Line1 = $(if ($hud.Listening) { 'Say "Jarvis", then a command' } else { '' }) }
    } catch { Add-Content $logFile ("{0:s} {1}" -f (Get-Date), $_) }
})
$cmdTimer.Start()

# once a second: readouts, keep at the back, pause drawing while covered, follow the dashboard switch, stop signal
$script:tick = 0; $script:cfgStamp = $(if (Test-Path $cfgFile) { (Get-Item $cfgFile).LastWriteTimeUtc } else { [DateTime]::MinValue })
$started = Get-Date
$timer = New-Object Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromSeconds(1)
$timer.Add_Tick({
    try {
        $script:tick++
        if (-not [WJ]::WidgetsRunning()) { [WJ]::KeepAtBack($hwnd) }       # with the widgets running, they place this window (just under their lowest card)
        $cx =[int](($win.Left + [JarvisHud]::CX * $hud.Scale) * $sc); $cy = [int](($win.Top + [JarvisHud]::CY * $hud.Scale) * $sc)
        $hud.SetIdle(-not [WJ]::VisibleAt($hwnd, $cx, $cy))
        Update-Links                                                       # follow the cards wherever they are
        if ($script:tick % 2 -eq 1) {
            $cpu = 0; try { $cpu = [int]$script:cpuCounter.NextValue() } catch { }
            $ps = [Windows.Forms.SystemInformation]::PowerStatus
            $pw = $(if ($ps.BatteryChargeStatus -eq 'NoSystemBattery') { 'AC' } else { [string][int]($ps.BatteryLifePercent * 100) + '%' })
            $hud.Tags = [string[]]@(('CPU|{0}%' -f $cpu), ('MEMORY|{0}%' -f [WJ]::MemoryPercent()), ('POWER|' + $pw), ('TIME|' + (Get-Date).ToString('HH:mm')))
        }
        if ($script:tick % 2 -eq 0 -and (Test-Path $cfgFile)) {            # the dashboard changed the voice switch
            $stamp = (Get-Item $cfgFile).LastWriteTimeUtc
            if ($stamp -ne $script:cfgStamp) {
                $script:cfgStamp = $stamp; $new = Get-JCfg; $cfg.Speak = $new.Speak
                if ($new.Listen -ne $hud.Listening) { Set-Listening $new.Listen $false }
            }
        }
        if ($stopEvt.WaitOne(0)) { $app.Shutdown() }
        if ($Seconds -gt 0 -and ((Get-Date) - $started).TotalSeconds -ge $Seconds) { $app.Shutdown() }
    } catch { Add-Content $logFile ("{0:s} {1}" -f (Get-Date), $_) }
})
$app = New-Object Windows.Application
$app.ShutdownMode = 'OnExplicitShutdown'
$miQuit.Add_Click({ $app.Shutdown() })
$timer.Start()
if ($cfg.Listen) { Set-Listening $true $false }          # the voice switch is remembered
[void]$app.Run()
$timer.Stop(); $cmdTimer.Stop(); $hud.StopAnimation()
try { $script:voice.StopSpeaking(); $script:voice.Stop() } catch { }
try { $win.Close() } catch { }
$mutex.ReleaseMutex()
