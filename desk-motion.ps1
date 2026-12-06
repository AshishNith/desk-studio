# Desk Motion: Mac-style window animations (genie on minimize and restore, pop when a window opens, zoom on maximize). Original code.
# Normal user program: no admin, no network, no registry writes. While it runs, Windows' own minimize/maximize animation is turned
# off for this session only (not saved) and put back when it stops. Every window it briefly hides is recorded and always put back.
#
#   desk-motion.ps1                   start (a second launch does nothing)
#   desk-motion.ps1 -Stop             stop it (animations return to normal Windows)
#   desk-motion.ps1 -Recover          make visible any window a crashed run left hidden
#   desk-motion.ps1 -Preview file.png draw a still strip of the genie shape and exit
#   desk-motion.ps1 -Test             open a test window of its own, minimize and restore it, report what happened
param([switch]$Stop, [switch]$Recover, [switch]$Test, [string]$Preview)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'native.ps1')          # app and data folders, shared start-up helpers
$recovery = Join-Path $DataDir 'motion-recovery.txt'

if ($Stop) {
    try { $h = [Threading.EventWaitHandle]::OpenExisting('DeskMotion.Stop'); [void]$h.Set(); 'Stop signal sent.' }
    catch { 'Window animations are not running.' }
    return
}

Add-Type -TypeDefinition 'using System.Runtime.InteropServices; public static class MP { [DllImport("user32.dll")] public static extern bool SetProcessDPIAware(); }'
[void][MP]::SetProcessDPIAware()
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
Set-DeskPriority
Import-Native 'motion' ([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'motion\MotionEngine.cs'))) @('System.dll', 'System.Core.dll', [Windows.UIElement].Assembly.Location, [Windows.Window].Assembly.Location, [Windows.Point].Assembly.Location, [Xaml.XamlReader].Assembly.Location, [Reflection.Assembly]::Load('System.Web.Extensions, Version=4.0.0.0, Culture=neutral, PublicKeyToken=31bf3856ad364e35').Location)

if ($Recover) { "Windows put back: " + [MotionEngine]::Recover($recovery); return }
if ($Preview) { [MotionEngine]::PreviewGenie($Preview); "Preview written to $Preview"; return }

# options chosen in the dashboard (settings.json)
$opt = @{ Min = $true; Open = $true; Max = $true; Speed = 1.0 }
$cfgFile = Join-Path $DataDir 'settings.json'
if (Test-Path $cfgFile) {
    try {
        $j = Get-Content $cfgFile -Raw | ConvertFrom-Json
        if ($null -ne $j.MotionMin) { $opt.Min = [bool]$j.MotionMin }
        if ($null -ne $j.MotionOpen) { $opt.Open = [bool]$j.MotionOpen }
        if ($null -ne $j.MotionMax) { $opt.Max = [bool]$j.MotionMax }
        if ($j.MotionSpeed -eq 'fast') { $opt.Speed = 0.7 } elseif ($j.MotionSpeed -eq 'slow') { $opt.Speed = 1.5 }
    } catch { }
}

if (-not $Test) {
    $mutex = New-Object Threading.Mutex -ArgumentList $false, 'DeskMotion.Single'
    if (-not $mutex.WaitOne(0)) { 'Window animations are already running.'; return }
    $stopEvt = New-Object Threading.EventWaitHandle -ArgumentList $false, ([Threading.EventResetMode]::ManualReset), 'DeskMotion.Stop'
}
$log = Join-Path $DataDir 'desk-motion.log'
$engine = New-Object MotionEngine
$engine.Minimize = $opt.Min; $engine.Open = $opt.Open; $engine.Maximize = $opt.Max; $engine.Speed = $opt.Speed
$engine.DockFile = Join-Path $DataDir 'dock-layout.json'
$engine.RecoveryFile = $recovery
$app = New-Object Windows.Application
$app.ShutdownMode = 'OnExplicitShutdown'

if ($Test) {
    # a window of our own: show it, minimize it, restore it, maximize it, close it; the engine must react to each
    $engine.AllowOwnWindows = $true
    $engine.Start()
    # a standard Win32 (Windows Forms) window: WPF windows cannot be hidden by the layered-window trick, ordinary apps can
    Add-Type -AssemblyName System.Windows.Forms
    $w = New-Object Windows.Forms.Form
    $w.Text = 'Motion test window'; $w.Width = 640; $w.Height = 420; $w.StartPosition = 'Manual'; $w.Location = New-Object Drawing.Point 300, 160
    $w.BackColor = [Drawing.Color]::SteelBlue
    $lb = New-Object Windows.Forms.Label; $lb.Text = 'Motion test'; $lb.Font = New-Object Drawing.Font 'Segoe UI', 32; $lb.ForeColor = [Drawing.Color]::White; $lb.AutoSize = $true; $lb.Location = New-Object Drawing.Point 180, 150
    $w.Controls.Add($lb)
    $script:step = 0
    $timer = New-Object Windows.Threading.DispatcherTimer; $timer.Interval = [TimeSpan]::FromMilliseconds(1500)
    $timer.Add_Tick({
        $script:step++
        switch ($script:step) {
            1 { $w.WindowState = 'Minimized' }
            2 { $w.WindowState = 'Normal' }
            3 { $w.WindowState = 'Maximized' }
            4 { $w.WindowState = 'Normal' }
            5 { $w.Close(); $timer.Stop(); $engine.Stop(); $app.Shutdown() }
        }
    })
    $w.Show(); $timer.Start()
    [void]$app.Run()
    "animations played: " + $engine.Played
    "hidden windows left over: " + (Test-Path $recovery)
    $engine.Log.ToString()
    return
}

$engine.Start()
$timer = New-Object Windows.Threading.DispatcherTimer; $timer.Interval = [TimeSpan]::FromMilliseconds(700)
$timer.Add_Tick({
    try {
        $engine.Paused = [DK2]::FullscreenForeground()
        if ($stopEvt.WaitOne(0)) { $app.Shutdown() }
    } catch { Add-Content $log ("{0:s} {1}" -f (Get-Date), $_) }
})
Add-Type -TypeDefinition @"
using System; using System.Text; using System.Runtime.InteropServices;
public static class DK2 {
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] static extern int GetSystemMetrics(int i);
    [DllImport("user32.dll")] static extern int GetWindowLong(IntPtr h, int i);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder s, int n);
    struct RECT { public int L, T, R, B; }
    // a borderless window covering the whole screen (a game, a full-screen video)
    public static bool FullscreenForeground() {
        IntPtr h = GetForegroundWindow(); if (h == IntPtr.Zero) return false;
        StringBuilder c = new StringBuilder(80); GetClassName(h, c, 80); string cls = c.ToString();
        if (cls == "Progman" || cls == "WorkerW" || cls == "Shell_TrayWnd") return false;
        if ((GetWindowLong(h, -16) & 0x00C00000) != 0) return false;
        RECT r; if (!GetWindowRect(h, out r)) return false;
        return r.L <= 0 && r.T <= 0 && r.R >= GetSystemMetrics(0) && r.B >= GetSystemMetrics(1);
    }
}
"@
$timer.Start()
try { [void]$app.Run() } finally { $timer.Stop(); $engine.Stop(); $mutex.ReleaseMutex() }
