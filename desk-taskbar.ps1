# Desk Taskbar glass: draws the real Windows taskbar as clear, frosted or acrylic glass. Original code, normal user program:
# no admin, no network, no registry writes, and it never injects anything into Explorer. It only asks Windows (the same call the
# widgets use for their glass) to give the taskbar window a transparent/blur background, and repeats that every half second because
# Explorer likes to put its own background back. Stop it and the taskbar returns to normal (if it ever looks stuck, press
# "Restart Explorer" on the dashboard's Taskbar page).
# Limit: on some Windows 11 builds the taskbar also has its own solid layer, so the result can be only partly see-through.
#
#   desk-taskbar.ps1          start (a second launch does nothing)
#   desk-taskbar.ps1 -Stop    stop and give the taskbar back
#   desk-taskbar.ps1 -Test    apply glass to the taskbar for a second, check that Windows accepted it, put it back, report
param([switch]$Stop, [switch]$Test)
$ErrorActionPreference = 'Stop'

if ($Stop) {
    try { $h = [Threading.EventWaitHandle]::OpenExisting('DeskTaskbar.Stop'); [void]$h.Set(); 'Stop signal sent.' }
    catch { 'Taskbar glass is not running.' }
    return
}

. (Join-Path $PSScriptRoot 'native.ps1')          # app and data folders, shared start-up helpers
Set-DeskPriority
Add-Type -TypeDefinition @"
using System; using System.Collections.Generic; using System.Runtime.InteropServices;
public class TaskbarGlass {
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr FindWindow(string c, string t);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr FindWindowEx(IntPtr p, IntPtr a, string c, string t);
    [StructLayout(LayoutKind.Sequential)] struct AccentPolicy { public int State; public int Flags; public uint Color; public int Anim; }
    [StructLayout(LayoutKind.Sequential)] struct WcaData { public int Attr; public IntPtr Data; public int Size; }
    [DllImport("user32.dll")] static extern int SetWindowCompositionAttribute(IntPtr h, ref WcaData d);

    public string Style = "Acrylic";      // Clear, Tinted, Frosted or Acrylic
    public uint Tint = 0x501B1614;        // alpha, blue, green, red (dark smoke)
    public bool NormalWhenMax;            // give the normal Windows look back while an app is maximized
    delegate bool EnumProc(IntPtr h, IntPtr l);
    [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc p, IntPtr l);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] static extern bool IsZoomed(IntPtr h);
    [DllImport("dwmapi.dll")] static extern int DwmGetWindowAttribute(IntPtr h, int a, out int v, int sz);
    public static bool AnyMaximized() {
        bool found = false;
        EnumWindows(delegate (IntPtr h, IntPtr l) {
            if (!IsWindowVisible(h) || !IsZoomed(h)) return true;
            int c = 0; DwmGetWindowAttribute(h, 14, out c, 4); if (c != 0) return true;      // cloaked (another virtual desktop, suspended app)
            found = true; return false;
        }, IntPtr.Zero);
        return found;
    }
    bool wasNormal;

    static bool Send(IntPtr h, int state, int flags, uint color) {
        AccentPolicy a = new AccentPolicy(); a.State = state; a.Flags = flags; a.Color = color; a.Anim = 0;
        int sz = Marshal.SizeOf(typeof(AccentPolicy)); IntPtr p = Marshal.AllocHGlobal(sz);
        try { Marshal.StructureToPtr(a, p, false); WcaData d = new WcaData(); d.Attr = 19; d.Data = p; d.Size = sz; return SetWindowCompositionAttribute(h, ref d) != 0; }
        finally { Marshal.FreeHGlobal(p); }
    }
    public static List<IntPtr> Bars() {
        List<IntPtr> l = new List<IntPtr>();
        IntPtr m = FindWindow("Shell_TrayWnd", null); if (m != IntPtr.Zero) l.Add(m);
        IntPtr s = IntPtr.Zero;
        while ((s = FindWindowEx(IntPtr.Zero, s, "Shell_SecondaryTrayWnd", null)) != IntPtr.Zero) l.Add(s);
        return l;
    }
    public int Apply() {
        int ok = 0;
        if (NormalWhenMax && AnyMaximized()) { if (!wasNormal) { Reset(); wasNormal = true; } return 0; }
        wasNormal = false;
        foreach (IntPtr h in Bars()) {
            bool r;
            if (Style == "Clear") r = Send(h, 2, 2, 0x00000000);              // transparent gradient with no colour = clear
            else if (Style == "Tinted") r = Send(h, 2, 2, Tint);              // see-through colour, no blur
            else if (Style == "Frosted") r = Send(h, 3, 0, 0);                // plain blur-behind
            else r = Send(h, 4, 0, Tint);                                     // acrylic with your tint
            if (r) ok++;
        }
        return ok;
    }
    public int Reset() { int ok = 0; foreach (IntPtr h in Bars()) if (Send(h, 0, 0, 0)) ok++; return ok; }
}
"@
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

$cfgFile = Join-Path $DataDir 'settings.json'
$engine = New-Object TaskbarGlass
# settings: TaskbarStyle, TaskbarColor (#RRGGBB), TaskbarOpacity (0-100), TaskbarMaxNormal; read again whenever the file changes
function Read-TaskbarSettings {
    $o = @{ Style = 'Acrylic'; Color = '#14161B'; Opacity = 32; Max = $false }
    if (Test-Path $cfgFile) {
        try {
            $j = Get-Content $cfgFile -Raw | ConvertFrom-Json
            if ($j.TaskbarStyle) { $o.Style = [string]$j.TaskbarStyle }
            if ($j.TaskbarColor -match '^#[0-9A-Fa-f]{6}$') { $o.Color = [string]$j.TaskbarColor }
            if ($null -ne $j.TaskbarOpacity) { $o.Opacity = [Math]::Max(0, [Math]::Min(100, [int]$j.TaskbarOpacity)) }
            $o.Max = ($j.TaskbarMaxNormal -eq $true)
        } catch { }
    }
    $engine.Style = $(if ($o.Style -in 'Clear', 'Tinted', 'Frosted', 'Acrylic') { $o.Style } else { 'Acrylic' })
    $r = [Convert]::ToUInt32($o.Color.Substring(1, 2), 16); $g = [Convert]::ToUInt32($o.Color.Substring(3, 2), 16); $b = [Convert]::ToUInt32($o.Color.Substring(5, 2), 16)
    $a = [uint32][Math]::Round($o.Opacity * 2.55)
    $engine.Tint = [uint32](($a -shl 24) -bor ($b -shl 16) -bor ($g -shl 8) -bor $r)
    $engine.NormalWhenMax = $o.Max
}
Read-TaskbarSettings
$script:cfgStamp = $(if (Test-Path $cfgFile) { (Get-Item $cfgFile).LastWriteTimeUtc } else { [DateTime]::MinValue })
$log = Join-Path $DataDir 'desk-taskbar.log'

if ($Test) {
    $n = [TaskbarGlass]::Bars().Count
    $ok = $engine.Apply()
    Start-Sleep -Milliseconds 800
    $back = $engine.Reset()
    "taskbar windows found=$n, accepted glass=$ok, accepted reset=$back, style=$($engine.Style)"
    return
}

$mutex = New-Object Threading.Mutex -ArgumentList $false, 'DeskTaskbar.Single'
if (-not $mutex.WaitOne(0)) { 'Taskbar glass is already running.'; return }
$stopEvt = New-Object Threading.EventWaitHandle -ArgumentList $false, ([Threading.EventResetMode]::ManualReset), 'DeskTaskbar.Stop'
$app = New-Object Windows.Application
$app.ShutdownMode = 'OnExplicitShutdown'
$timer = New-Object Windows.Threading.DispatcherTimer; $timer.Interval = [TimeSpan]::FromMilliseconds(500)
$timer.Add_Tick({
    try {
        if (Test-Path $cfgFile) { $st = (Get-Item $cfgFile).LastWriteTimeUtc; if ($st -ne $script:cfgStamp) { $script:cfgStamp = $st; Read-TaskbarSettings; [void]$engine.Reset() } }
        [void]$engine.Apply()
        if ($stopEvt.WaitOne(0)) { $app.Shutdown() }
    } catch { Add-Content $log ("{0:s} {1}" -f (Get-Date), $_) }
})
$timer.Start()
try { [void]$app.Run() } finally { $timer.Stop(); try { [void]$engine.Reset() } catch { }; $mutex.ReleaseMutex() }
