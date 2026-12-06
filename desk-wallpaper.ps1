# Desk Wallpaper: a live wallpaper ("Night Camp") drawn behind your widgets and every normal window. Original code.
# Normal user program: no admin, no registry writes, no network. It only draws a full-screen window at the very back of the
# stacking order; your real wallpaper image is untouched and comes back the moment this program stops.
#
#   desk-wallpaper.ps1                 start (a second launch does nothing)
#   desk-wallpaper.ps1 -Stop           stop it (your normal wallpaper returns)
#   desk-wallpaper.ps1 -Fps 60         smoother, uses more GPU (default 30)
#   desk-wallpaper.ps1 -Seconds 20     run for 20 seconds, then stop by itself (for testing)
#   desk-wallpaper.ps1 -Snapshot -SnapshotPath preview-wallpaper.png    draw a still image and exit
#
# It pauses by itself while a full-screen app/game or a maximized window covers the desktop, so it costs almost nothing then.
# Note: it sits above the desktop layer, so desktop icons (if you have them switched on) are hidden under it but still work.
#   desk-wallpaper.ps1 -Scene Flow -Palette Ocean    pick the scene here instead of in the app (NightCamp, Flow, Video)
param([switch]$Stop, [switch]$Snapshot, [string]$SnapshotPath, [int]$Fps = 0, [int]$Seconds = 0, [double]$At = 14.0, [string]$Scene = '', [string]$Palette = '')
$ErrorActionPreference = 'Stop'

if ($Stop) {
    try { $h = [Threading.EventWaitHandle]::OpenExisting('DeskWallpaper.Stop'); [void]$h.Set(); 'Stop signal sent.' }
    catch { 'The live wallpaper is not running.' }
    return
}

. (Join-Path $PSScriptRoot 'native.ps1')          # app and data folders, shared start-up helpers
Set-DeskPriority
Add-Type -TypeDefinition @"
using System; using System.Text; using System.Runtime.InteropServices;
public static class WP {
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr FindWindow(string c, string t);
    [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr h, int i);
    [DllImport("user32.dll")] public static extern int SetWindowLong(IntPtr h, int i, int v);
    [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint f);
    [DllImport("user32.dll")] public static extern int GetSystemMetrics(int i);
    [DllImport("user32.dll")] static extern bool IsZoomed(IntPtr h);
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
    struct RECT { public int L, T, R, B; }
    // keep the wallpaper window at the very back, with the desktop layer (Progman) directly beneath it; the widgets keep
    // themselves above the wallpaper (see Update-ZOrder in desk-widgets.ps1)
    public static void KeepAtBack(IntPtr h) {
        SetWindowPos(h, new IntPtr(1), 0, 0, 0, 0, 0x13);                       // HWND_BOTTOM, no move/size/activate
        IntPtr pm = FindWindow("Progman", null);
        if (pm != IntPtr.Zero) SetWindowPos(pm, h, 0, 0, 0, 0, 0x13);          // Progman just below us
    }
    // mouse clicks fall through to the desktop underneath
    public static IntPtr Hook(IntPtr hwnd, int msg, IntPtr w, IntPtr l, ref bool handled) {
        if (msg == 0x84) { handled = true; return new IntPtr(-1); }              // WM_NCHITTEST -> HTTRANSPARENT
        return IntPtr.Zero;
    }
    // true while a maximized window or a full-screen app is in front (nothing of the wallpaper is visible then)
    public static bool Covered() {
        IntPtr h = GetForegroundWindow(); if (h == IntPtr.Zero) return false;
        StringBuilder c = new StringBuilder(80); GetClassName(h, c, 80); string cls = c.ToString();
        if (cls == "Progman" || cls == "WorkerW" || cls == "Shell_TrayWnd" || cls == "Shell_SecondaryTrayWnd") return false;
        if (IsZoomed(h)) return true;
        RECT r; if (!GetWindowRect(h, out r)) return false;
        return r.L <= 0 && r.T <= 0 && r.R >= GetSystemMetrics(0) && r.B >= GetSystemMetrics(1);
    }
}
"@
[void][WP]::SetProcessDPIAware()      # draw at the real screen resolution, not scaled up from a smaller one
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

# options chosen in the app (settings.json); the command line wins
$opt = @{ Fps = 30; Aurora = $true; Meteors = $true; Fireflies = $true; Scene = 'NightCamp'; Palette = 'Midnight'; Video = '' }
$cfgFile = Join-Path $DataDir 'settings.json'
if (Test-Path $cfgFile) {
    try {
        $j = Get-Content $cfgFile -Raw | ConvertFrom-Json
        if ($j.WallFps) { $opt.Fps = [int]$j.WallFps }
        if ($null -ne $j.WallAurora) { $opt.Aurora = [bool]$j.WallAurora }
        if ($null -ne $j.WallMeteors) { $opt.Meteors = [bool]$j.WallMeteors }
        if ($null -ne $j.WallFireflies) { $opt.Fireflies = [bool]$j.WallFireflies }
        if ($j.WallScene) { $opt.Scene = [string]$j.WallScene }
        if ($j.WallPalette) { $opt.Palette = [string]$j.WallPalette }
        if ($j.WallVideo) { $opt.Video = [string]$j.WallVideo }
    } catch { }
}
if ($Fps -gt 0) { $opt.Fps = $Fps }
if ($Scene) { $opt.Scene = $Scene }
if ($Palette) { $opt.Palette = $Palette }
if ($opt.Scene -eq 'Video' -and -not ($opt.Video -and (Test-Path -LiteralPath $opt.Video))) { $opt.Scene = 'Flow' }   # no video chosen (or it was moved)
if (@('NightCamp', 'Flow', 'Video') -notcontains $opt.Scene) { $opt.Scene = 'NightCamp' }
$wpfRefs = @('System.dll', [Windows.UIElement].Assembly.Location, [Windows.Window].Assembly.Location, [Windows.Point].Assembly.Location, [Xaml.XamlReader].Assembly.Location)
function Load-Scene([string]$name) {
    $file = Join-Path $PSScriptRoot ('wallpaper\' + $name + '.cs')
    Import-Native ('wall-' + $name.ToLower()) ([IO.File]::ReadAllText($file)) $wpfRefs
}
if ($opt.Scene -eq 'NightCamp') { Load-Scene 'NightScene' }
if ($opt.Scene -eq 'Flow') { Load-Scene 'FlowScene' }

if ($Snapshot) {
    if (-not $SnapshotPath) { $SnapshotPath = Join-Path $DataDir 'preview-wallpaper.png' }
    if ($opt.Scene -eq 'Flow') { [FlowScene]::RenderPng($SnapshotPath, $opt.Palette, 1920, 1080, $At) }
    else { if (-not ('NightScene' -as [type])) { Load-Scene 'NightScene' }; [NightScene]::RenderPng($SnapshotPath, 1920, 1080, $At) }
    "Preview written to $SnapshotPath"
    return
}

$mutex = New-Object Threading.Mutex -ArgumentList $false, 'DeskWallpaper.Single'
if (-not $mutex.WaitOne(0)) { 'The live wallpaper is already running.'; return }
$stopEvt = New-Object Threading.EventWaitHandle -ArgumentList $false, ([Threading.EventResetMode]::ManualReset), 'DeskWallpaper.Stop'
$log = Join-Path $DataDir 'desk-wallpaper.log'

$w = [int][WP]::GetSystemMetrics(0); $h = [int][WP]::GetSystemMetrics(1)      # real pixels of the main screen
$fpsCap = [Math]::Max(10, [Math]::Min(60, $opt.Fps))
$media = $null
if ($opt.Scene -eq 'NightCamp') {
    $view = New-Object NightScene
    $view.Fps = $fpsCap; $view.Aurora = $opt.Aurora; $view.Meteors = $opt.Meteors; $view.Fireflies = $opt.Fireflies
} elseif ($opt.Scene -eq 'Flow') {
    $view = New-Object FlowScene -ArgumentList $opt.Palette
    $view.Fps = [Math]::Min($fpsCap, 30)
} else {
    # your own video, looped and muted (Windows plays it with its own video decoder)
    $media = New-Object Windows.Controls.MediaElement
    $media.LoadedBehavior = 'Manual'; $media.UnloadedBehavior = 'Manual'; $media.IsMuted = $true; $media.Volume = 0
    $media.Stretch = 'UniformToFill'; $media.Source = New-Object Uri -ArgumentList $opt.Video
    $media.Add_MediaEnded({ $media.Position = [TimeSpan]::Zero; $media.Play() })
    $media.Add_MediaFailed({ param($s, $e) Add-Content $log ("{0:s} video failed: {1}" -f (Get-Date), $e.ErrorException.Message) })
    $view = $media
}

$win = New-Object Windows.Window
$win.WindowStyle = 'None'; $win.ResizeMode = 'NoResize'; $win.ShowInTaskbar = $false; $win.ShowActivated = $false; $win.Topmost = $false
$win.Background = [Windows.Media.Brushes]::Black; $win.Title = 'DeskWallpaper'
$win.Left = 0; $win.Top = 0; $win.Width = 800; $win.Height = 600
$win.Content = $view
$win.Show()
if ($media) { $media.Play() }
$hwnd = (New-Object Windows.Interop.WindowInteropHelper -ArgumentList $win).Handle
$ex = [WP]::GetWindowLong($hwnd, -20)
[void][WP]::SetWindowLong($hwnd, -20, ($ex -bor 0x80 -bor 0x08000000))          # tool window (no Alt+Tab), never takes focus
$src = [Windows.Interop.HwndSource]::FromHwnd($hwnd)
$src.AddHook([Delegate]::CreateDelegate([Windows.Interop.HwndSourceHook], [WP].GetMethod('Hook')))   # clicks pass through
[void][WP]::SetWindowPos($hwnd, [IntPtr]1, 0, 0, $w, $h, 0x0010 -bor 0x0040)    # exact pixel size at 0,0, no activate, show
[WP]::KeepAtBack($hwnd)

$app = New-Object Windows.Application
$app.ShutdownMode = 'OnExplicitShutdown'
$started = Get-Date
$script:covered = $false
$timer = New-Object Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromMilliseconds(1000)
$timer.Add_Tick({
    try {
        [WP]::KeepAtBack($hwnd)
        $c = [WP]::Covered()
        if ($c -ne $script:covered) {
            $script:covered = $c
            if ($media) { if ($c) { $media.Pause() } else { $media.Play() } } else { $view.Paused = $c }
        }
        if ($stopEvt.WaitOne(0)) { $app.Shutdown() }
        if ($Seconds -gt 0 -and ((Get-Date) - $started).TotalSeconds -ge $Seconds) { $app.Shutdown() }
    } catch { Add-Content $log ("{0:s} {1}" -f (Get-Date), $_) }
})
$timer.Start()
[void]$app.Run()
$timer.Stop()
if ($media) { try { $media.Stop(); $media.Close() } catch { } }
try { $win.Close() } catch { }      # your normal wallpaper shows again
$mutex.ReleaseMutex()
