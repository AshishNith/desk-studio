# Desk Glass: gives the windows of the built-in Windows apps (File Explorer, Notepad, Terminal, Paint, Task Manager ...)
# the same frosted glass look as the widgets. Original code, normal user program: no admin, no network, no registry writes.
#
# How it works: Windows 11 can draw a frosted "backdrop" (Acrylic or Mica) behind a window. This program asks Windows to do that
# for the windows of the apps you pick (the DwmSetWindowAttribute call) and nothing else. It never injects code into other
# programs and never changes their files. It is purely cosmetic: when you stop it every window is set back to how it was, and
# anything it missed goes back to normal as soon as that window is closed and opened again.
# Limit: an app that paints its own solid background (most classic Win32 content areas) keeps that background, so there you get
# glass on the title bar and frame; apps that draw transparently (Windows Terminal, parts of Explorer) show glass through.
#
#   desk-glass.ps1          start (a second launch does nothing)
#   desk-glass.ps1 -Stop    stop and put every window back
#   desk-glass.ps1 -Test    glass a test window of its own, check that Windows accepted it, put it back, report
param([switch]$Stop, [switch]$Test)
$ErrorActionPreference = 'Stop'

if ($Stop) {
    try { $h = [Threading.EventWaitHandle]::OpenExisting('DeskGlass.Stop'); [void]$h.Set(); 'Stop signal sent.' }
    catch { 'Glass for apps is not running.' }
    return
}

. (Join-Path $PSScriptRoot 'native.ps1')
Set-DeskPriority
$glassSrc = @"
using System; using System.Collections.Generic; using System.Diagnostics; using System.Runtime.InteropServices; using System.Text;
public class GlassEngine {
    delegate bool EnumProc(IntPtr h, IntPtr l);
    [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc p, IntPtr l);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] static extern bool IsWindow(IntPtr h);
    [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll")] static extern int GetWindowLong(IntPtr h, int i);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder s, int n);
    [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr h, int a, ref int v, int sz);
    [DllImport("dwmapi.dll")] static extern int DwmGetWindowAttribute(IntPtr h, int a, out int v, int sz);
    [StructLayout(LayoutKind.Sequential)] struct Margins { public int L, R, T, B; }
    [DllImport("dwmapi.dll")] static extern int DwmExtendFrameIntoClientArea(IntPtr h, ref Margins m);

    public HashSet<string> Apps = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
    public int Backdrop = 3;            // 2 = Mica, 3 = Acrylic, 4 = Mica Alt
    public bool Sheet = false;          // also extend the glass over the whole window (experimental)
    public bool Dark = true;            // dark title bar so it matches the widgets
    public bool AllowOwn = false;
    public int Count { get { return applied.Count; } }
    Dictionary<IntPtr, int[]> applied = new Dictionary<IntPtr, int[]>();    // window -> { original dark, original backdrop, sheet applied }
    Dictionary<uint, string> names = new Dictionary<uint, string>();
    int scans = 0;
    uint me = (uint)Process.GetCurrentProcess().Id;

    string NameOf(uint pid) {
        string n; if (names.TryGetValue(pid, out n)) return n;
        try { n = Process.GetProcessById((int)pid).ProcessName; } catch { n = ""; }
        names[pid] = n; return n;
    }
    public HashSet<string> KeepTheme = new HashSet<string>(StringComparer.OrdinalIgnoreCase);     // apps that keep their own light/dark title bar
    bool Eligible(IntPtr h, out string n) {
        n = "";
        if (!IsWindowVisible(h) || IsIconic(h)) return false;
        int st = GetWindowLong(h, -16), ex = GetWindowLong(h, -20);
        if ((st & 0x00C00000) != 0x00C00000) return false;           // only normal windows with a title bar
        if ((ex & 0x00000080) != 0) return false;                      // not tool windows
        int cloaked; if (DwmGetWindowAttribute(h, 14, out cloaked, 4) == 0 && cloaked != 0) return false;
        uint pid; GetWindowThreadProcessId(h, out pid);
        if (pid == me && !AllowOwn) return false;
        n = NameOf(pid); if (n.Length == 0 || !Apps.Contains(n)) return false;
        StringBuilder c = new StringBuilder(80); GetClassName(h, c, 80); string cls = c.ToString();
        if (cls == "Progman" || cls == "WorkerW" || cls == "Shell_TrayWnd" || cls == "Shell_SecondaryTrayWnd") return false;
        if (n.Equals("explorer", StringComparison.OrdinalIgnoreCase) && cls != "CabinetWClass") return false;      // folder windows only
        return true;
    }
    void Apply(IntPtr h, string app) {
        int g;
        if (!applied.ContainsKey(h)) {
            int od = 0, ob = 0; DwmGetWindowAttribute(h, 20, out od, 4); DwmGetWindowAttribute(h, 38, out ob, 4);
            applied[h] = new int[] { od, ob, 0 };
        }
        int[] rec = applied[h];
        int bd = Backdrop;
        if (DwmGetWindowAttribute(h, 38, out g, 4) != 0 || g != bd) DwmSetWindowAttribute(h, 38, ref bd, 4);
        int dk = Dark ? 1 : 0;
        if (!KeepTheme.Contains(app) && (DwmGetWindowAttribute(h, 20, out g, 4) != 0 || g != dk)) DwmSetWindowAttribute(h, 20, ref dk, 4);
        if (Sheet && rec[2] == 0) { Margins m = new Margins(); m.L = -1; m.R = -1; m.T = -1; m.B = -1; DwmExtendFrameIntoClientArea(h, ref m); rec[2] = 1; }
    }
    public void Scan() {
        scans++; if (scans % 120 == 0) names.Clear();
        Dictionary<IntPtr, string> found = new Dictionary<IntPtr, string>();
        EnumWindows(delegate(IntPtr h, IntPtr l) { string n; if (Eligible(h, out n)) found[h] = n; return true; }, IntPtr.Zero);
        foreach (KeyValuePair<IntPtr, string> kv in found) { try { Apply(kv.Key, kv.Value); } catch { } }
        List<IntPtr> dead = new List<IntPtr>();
        foreach (IntPtr k in applied.Keys) if (!IsWindow(k)) dead.Add(k);
        foreach (IntPtr k in dead) applied.Remove(k);
    }
    // what Windows reports for a window right now (for the self-test)
    public static int BackdropOf(IntPtr h) { int v; return DwmGetWindowAttribute(h, 38, out v, 4) == 0 ? v : -1; }
    public void RestoreAll() {
        foreach (KeyValuePair<IntPtr, int[]> kv in applied) {
            IntPtr h = kv.Key; if (!IsWindow(h)) continue;
            int[] rec = kv.Value; int ob = rec[1], od = rec[0];
            try {
                DwmSetWindowAttribute(h, 38, ref ob, 4); DwmSetWindowAttribute(h, 20, ref od, 4);
                if (rec[2] == 1) { Margins m = new Margins(); DwmExtendFrameIntoClientArea(h, ref m); }
            } catch { }
        }
        applied.Clear();
    }
}
"@
Import-Native 'glass' $glassSrc @('System.dll', 'System.Core.dll')
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

# options chosen in the dashboard (settings.json)
$defaultApps = 'explorer', 'notepad', 'WindowsTerminal', 'mspaint', 'Taskmgr', 'SnippingTool', 'chrome', 'Code'
$opt = @{ Apps = $defaultApps; Style = 'Acrylic'; Sheet = $false; Dark = $true }
$cfgFile = Join-Path $DataDir 'settings.json'
if (Test-Path $cfgFile) {
    try {
        $j = Get-Content $cfgFile -Raw | ConvertFrom-Json
        if ($null -ne $j.GlassApps) { $opt.Apps = @($j.GlassApps | ForEach-Object { [string]$_ }) }
        if ($j.GlassStyle) { $opt.Style = [string]$j.GlassStyle }
        if ($null -ne $j.GlassSheet) { $opt.Sheet = [bool]$j.GlassSheet }
        if ($null -ne $j.GlassDark) { $opt.Dark = [bool]$j.GlassDark }
    } catch { }
}
function New-Engine {
    $e = New-Object GlassEngine
    foreach ($a in $opt.Apps) { [void]$e.Apps.Add($a) }
    foreach ($a in 'chrome', 'Code', 'msedge') { [void]$e.KeepTheme.Add($a) }          # browsers and editors keep their own title bar colour
    $e.Backdrop = $(switch ($opt.Style) { 'Mica' { 2 } 'MicaAlt' { 4 } default { 3 } })
    $e.Sheet = $opt.Sheet; $e.Dark = $opt.Dark
    $e
}
$log = Join-Path $DataDir 'desk-glass.log'

if ($Test) {
    # a Windows Forms window of this very process: glass it, ask Windows what it applied, put it back, close it
    Add-Type -AssemblyName System.Windows.Forms
    $opt.Apps = @('powershell')
    $engine = New-Engine; $engine.AllowOwn = $true
    $w = New-Object Windows.Forms.Form
    $w.Text = 'Glass test window'; $w.Width = 520; $w.Height = 320; $w.StartPosition = 'Manual'; $w.Location = New-Object Drawing.Point 300, 200
    $w.Show(); [Windows.Forms.Application]::DoEvents()
    $before = [GlassEngine]::BackdropOf($w.Handle)
    $engine.Scan(); [Windows.Forms.Application]::DoEvents()
    $after = [GlassEngine]::BackdropOf($w.Handle)
    $count = $engine.Count
    $engine.RestoreAll(); [Windows.Forms.Application]::DoEvents()
    $restored = [GlassEngine]::BackdropOf($w.Handle)
    $w.Close()
    "backdrop before=$before, with glass=$after (3 = acrylic), after restore=$restored, windows touched=$count"
    return
}

$mutex = New-Object Threading.Mutex -ArgumentList $false, 'DeskGlass.Single'
if (-not $mutex.WaitOne(0)) { 'Glass for apps is already running.'; return }
$stopEvt = New-Object Threading.EventWaitHandle -ArgumentList $false, ([Threading.EventResetMode]::ManualReset), 'DeskGlass.Stop'
$engine = New-Engine
$app = New-Object Windows.Application
$app.ShutdownMode = 'OnExplicitShutdown'
$timer = New-Object Windows.Threading.DispatcherTimer; $timer.Interval = [TimeSpan]::FromMilliseconds(1200)
$timer.Add_Tick({
    try {
        $engine.Scan()
        if ($stopEvt.WaitOne(0)) { $app.Shutdown() }
    } catch { Add-Content $log ("{0:s} {1}" -f (Get-Date), $_) }
})
$timer.Start()
try { [void]$app.Run() } finally { $timer.Stop(); try { $engine.RestoreAll() } catch { }; $mutex.ReleaseMutex() }
