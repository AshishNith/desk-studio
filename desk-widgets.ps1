# Desk Widgets v3: glass cards with a cyan accent, managed from a dashboard.
#   This PC, Calendar, Clock, Storage, Weather, Network, Now Playing, Notes, To-do, Pomodoro/timer, Top processes,
#   Clipboard history, World clocks, Volume + brightness, Countdown.
# Original code. Cards sit just above the wallpaper and below every normal window; drag them anywhere.
#
# Safe by design: one normal user process, no admin, no registry writes, no startup entry of its own.
# Network: only the weather card, and only after you pick a city (see the weather section below).
# Clipboard history is kept in memory only (never written to disk) and is skipped for password-manager copies.
# Files it writes next to this script: layout.json (card positions), settings.json (what is switched on, timers, clocks),
# weather.json (your city), todo.json, notes.txt, desk-widgets.log (errors).
#
#   desk-widgets.ps1                 start (a second launch does nothing)
#   desk-widgets.ps1 -Dashboard      start if needed and open the dashboard
#   desk-widgets.ps1 -Stop           close the running widgets
#   desk-widgets.ps1 -ResetLayout    forget saved positions, then start
#   desk-widgets.ps1 -Snapshot -SnapshotPath preview.png    draw preview images (widgets + dashboard) and exit
#
# Drag a card to move it. Right-click a card: Open dashboard / Set weather city / Refresh weather / Reset layout / Quit.
param([switch]$Stop, [switch]$Snapshot, [string]$SnapshotPath, [switch]$ResetLayout, [switch]$Dashboard)
$ErrorActionPreference = 'Stop'

if ($Stop) {
    try { $h = [Threading.EventWaitHandle]::OpenExisting('DeskWidgets.Stop'); [void]$h.Set(); 'Stop signal sent.' }
    catch { 'Widgets are not running.' }
    return
}
if ($Dashboard) {
    try { $h = [Threading.EventWaitHandle]::OpenExisting('DeskWidgets.Dashboard'); [void]$h.Set(); return } catch { }   # already running: just ask it to open the dashboard
}

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
. (Join-Path $PSScriptRoot 'native.ps1')
Set-DeskPriority
$nativeSrc = @'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Windows.Threading;
public static class DW {
    public delegate bool EnumProc(IntPtr h, IntPtr l);
    [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc p, IntPtr l);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr FindWindowEx(IntPtr parent, IntPtr after, string cls, string title);
    [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);
    [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr h, int i);
    [DllImport("user32.dll")] public static extern int SetWindowLong(IntPtr h, int i, int v);
    [DllImport("kernel32.dll")] static extern bool GetSystemTimes(out long idle, out long kernel, out long user);
    [DllImport("kernel32.dll")] public static extern ulong GetTickCount64();
    [StructLayout(LayoutKind.Sequential)] struct MEM { public uint len; public uint load; public ulong totalPhys; public ulong availPhys; public ulong totalPage; public ulong availPage; public ulong totalVirt; public ulong availVirt; public ulong availExt; }
    [DllImport("kernel32.dll")] static extern bool GlobalMemoryStatusEx(ref MEM m);
    [StructLayout(LayoutKind.Sequential)] struct PWR { public byte ac; public byte flag; public byte pct; public byte saver; public uint life; public uint full; }
    [DllImport("kernel32.dll")] static extern bool GetSystemPowerStatus(out PWR p);
    [DllImport("user32.dll")] public static extern uint GetClipboardSequenceNumber();
    static long pi, pk, pu; static bool have;
    // CPU load in percent since the previous call
    public static double Cpu() {
        long i, k, u;
        if (!GetSystemTimes(out i, out k, out u)) return 0;
        double r = 0;
        if (have) { long di = i - pi, dk = k - pk, du = u - pu, tot = dk + du; if (tot > 0) r = (double)(tot - di) / tot; }
        pi = i; pk = k; pu = u; have = true;
        return r * 100.0;
    }
    // { used GB, total GB, used percent }
    public static double[] Mem() {
        MEM m = new MEM(); m.len = (uint)Marshal.SizeOf(typeof(MEM));
        if (!GlobalMemoryStatusEx(ref m)) return new double[] { 0, 0, 0 };
        double t = m.totalPhys / 1073741824.0, a = m.availPhys / 1073741824.0;
        return new double[] { t - a, t, m.load };
    }
    // { battery percent (-1 none), on AC (1/0), charging (1/0) }
    public static int[] Power() {
        PWR p; if (!GetSystemPowerStatus(out p)) return new int[] { -1, 1, 0 };
        bool none = (p.flag & 128) != 0 || p.pct == 255;
        return new int[] { none ? -1 : p.pct, p.ac == 1 ? 1 : 0, (p.flag & 8) != 0 ? 1 : 0 };
    }
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr FindWindow(string c, string t);
    public static IntPtr FindByTitle(string t) { return FindWindow(null, t); }

    // ---- frosted glass: the wallpaper behind the window shows through, blurred (Windows' own blur-behind)
    [StructLayout(LayoutKind.Sequential)] struct AccentPolicy { public int State; public int Flags; public int Color; public int Anim; }
    [StructLayout(LayoutKind.Sequential)] struct WcaData { public int Attr; public IntPtr Data; public int Size; }
    [DllImport("user32.dll")] static extern int SetWindowCompositionAttribute(IntPtr h, ref WcaData d);
    [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr h, int attr, ref int v, int size);
    [DllImport("gdi32.dll")] static extern IntPtr CreateRoundRectRgn(int l, int t, int r, int b, int w, int h);
    [DllImport("user32.dll")] static extern int SetWindowRgn(IntPtr h, IntPtr rgn, bool redraw);
    public static void Blur(IntPtr h) {
        AccentPolicy a = new AccentPolicy(); a.State = 3; a.Flags = 0; a.Color = 0; a.Anim = 0;      // ACCENT_ENABLE_BLURBEHIND
        int sz = Marshal.SizeOf(typeof(AccentPolicy)); IntPtr p = Marshal.AllocHGlobal(sz); Marshal.StructureToPtr(a, p, false);
        WcaData d = new WcaData(); d.Attr = 19; d.Data = p; d.Size = sz;                              // WCA_ACCENT_POLICY
        SetWindowCompositionAttribute(h, ref d); Marshal.FreeHGlobal(p);
        int none = unchecked((int)0xFFFFFFFE); DwmSetWindowAttribute(h, 34, ref none, 4);              // no system border colour
        int noRound = 1; DwmSetWindowAttribute(h, 33, ref noRound, 4);                                 // we cut our own rounded shape
    }
    public static void RoundShape(IntPtr h, int w, int hh, int radius) {
        SetWindowRgn(h, CreateRoundRectRgn(0, 0, w + 1, hh + 1, radius * 2, radius * 2), true);
    }
    // a normal window (the dashboard): dark title bar + acrylic backdrop behind the whole window
    [StructLayout(LayoutKind.Sequential)] struct Margins { public int L, R, T, B; }
    [DllImport("dwmapi.dll")] static extern int DwmExtendFrameIntoClientArea(IntPtr h, ref Margins m);
    public static void WindowAcrylic(IntPtr h) {
        int dark = 1; DwmSetWindowAttribute(h, 20, ref dark, 4);                                      // dark title bar
        int acrylic = 3; DwmSetWindowAttribute(h, 38, ref acrylic, 4);                                // DWMSBT_TRANSIENTWINDOW (acrylic)
        Margins m = new Margins(); m.L = -1; m.R = -1; m.T = -1; m.B = -1; DwmExtendFrameIntoClientArea(h, ref m);
    }
    // the window that hosts the desktop icons (Progman or a WorkerW)
    public static IntPtr DesktopHost() {
        IntPtr found = IntPtr.Zero;
        EnumWindows(delegate (IntPtr h, IntPtr l) {
            if (FindWindowEx(h, IntPtr.Zero, "SHELLDLL_DefView", null) != IntPtr.Zero) { found = h; return false; }
            return true;
        }, IntPtr.Zero);
        return found;
    }
}

// Keeps the cards sitting directly on the desktop, and puts them back the moment "Show desktop" covers them.
// It only listens for "another window came to the front" (an ordinary out-of-process Windows event) and re-orders windows.
public static class DeskLayer {
    delegate void WinEventProc(IntPtr hook, uint ev, IntPtr hwnd, int idObj, int idChild, uint thread, uint time);
    [DllImport("user32.dll")] static extern IntPtr SetWinEventHook(uint min, uint max, IntPtr mod, WinEventProc cb, uint pid, uint tid, uint flags);
    [DllImport("user32.dll")] static extern bool UnhookWinEvent(IntPtr h);
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern IntPtr GetWindow(IntPtr h, uint cmd);
    [DllImport("user32.dll")] static extern bool IsWindow(IntPtr h);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] static extern bool IsZoomed(IntPtr h);
    [StructLayout(LayoutKind.Sequential)] struct RECT { public int L, T, R, B; }
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] static extern int GetSystemMetrics(int i);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder s, int n);
    [DllImport("dwmapi.dll")] static extern int DwmGetWindowAttribute(IntPtr h, int attr, out int v, int size);

    static IntPtr[] cards = new IntPtr[0];
    static IntPtr host;
    static WinEventProc proc;
    static IntPtr hook;
    static DispatcherTimer burst, watch;
    static int burstLeft, logged;
    static uint eventAt;
    static string logPath;
    public static bool Covered;                 // an app fills the screen, so nothing on the desktop can be seen
    public static event Action Uncovered;       // the desktop became visible again

    public static void SetCards(IntPtr[] h) { cards = h == null ? new IntPtr[0] : h; }
    public static void Start(string log) {
        if (hook != IntPtr.Zero) return;
        logPath = log;
        try { if (logPath != null && File.Exists(logPath)) File.Delete(logPath); } catch (Exception) { }
        proc = OnForeground;
        hook = SetWinEventHook(3, 3, IntPtr.Zero, proc, 0, 0, 0);                    // EVENT_SYSTEM_FOREGROUND, out of context
        burst = new DispatcherTimer(DispatcherPriority.Send); burst.Interval = TimeSpan.FromMilliseconds(15);
        burst.Tick += delegate { if (Arrange()) Note("again"); if (--burstLeft <= 0) burst.Stop(); };
        watch = new DispatcherTimer(DispatcherPriority.Send); watch.Interval = TimeSpan.FromMilliseconds(200);
        watch.Tick += delegate { try { IntPtr fg = GetForegroundWindow(); Cover(fg); if (IsDesktop(fg) && Arrange()) { eventAt = 0; Note("watch"); } } catch (Exception) { } };
        watch.Start();
    }
    public static void Stop() {
        if (hook != IntPtr.Zero) { UnhookWinEvent(hook); hook = IntPtr.Zero; }
        if (burst != null) burst.Stop();
        if (watch != null) watch.Stop();
    }
    static void OnForeground(IntPtr h, uint ev, IntPtr hwnd, int idObj, int idChild, uint thread, uint time) {
        try {
            if (IsDesktop(hwnd)) {
                eventAt = time; host = IntPtr.Zero;
                if (Arrange()) Note("at once");
                burstLeft = 50; burst.Start();           // Explorer can finish raising the desktop a moment after the event
            }
            Cover(hwnd);
        } catch (Exception) { }
    }
    static void Note(string how) {
        if (logPath == null || logged >= 40) return;
        logged++;
        string ms = eventAt == 0 ? "-" : unchecked((uint)Environment.TickCount - eventAt).ToString();
        try { File.AppendAllText(logPath, DateTime.Now.ToString("HH:mm:ss.fff") + " desktop shown, cards put back (" + how + "), " + ms + " ms after Windows reported it\r\n"); } catch (Exception) { }
    }
    static string Cls(IntPtr h) { StringBuilder s = new StringBuilder(64); GetClassName(h, s, 64); return s.ToString(); }
    static bool IsDesktop(IntPtr h) { if (h == IntPtr.Zero) return false; string c = Cls(h); return c == "Progman" || c == "WorkerW"; }
    static void Cover(IntPtr fg) {
        bool c = false;
        if (fg != IntPtr.Zero && !IsDesktop(fg) && Cls(fg) != "Shell_TrayWnd" && Array.IndexOf(cards, fg) < 0) {
            if (IsZoomed(fg)) c = true;
            else { RECT r; if (GetWindowRect(fg, out r)) c = r.L <= 0 && r.T <= 0 && r.R >= GetSystemMetrics(0) && r.B >= GetSystemMetrics(1); }
        }
        if (c == Covered) return;
        Covered = c;
        if (!c && Uncovered != null) { try { Uncovered(); } catch (Exception) { } }
    }
    static bool Showing(IntPtr h) {
        if (!IsWindowVisible(h)) return false;
        int cloaked = 0; DwmGetWindowAttribute(h, 14, out cloaked, 4); if (cloaked != 0) return false;
        RECT r; return GetWindowRect(h, out r) && r.R - r.L > 1 && r.B - r.T > 1;
    }
    // are all the cards directly above the desktop window, with no other visible window in between?
    static bool InPlace(IntPtr jarvis, IntPtr wall) {
        int found = 0, guard = 0;
        IntPtr h = GetWindow(host, 3);                                               // GW_HWNDPREV: the window just above
        while (h != IntPtr.Zero && found < cards.Length && guard++ < 300) {
            if (Array.IndexOf(cards, h) >= 0) found++;
            else if (h != jarvis && h != wall && Showing(h)) return false;
            h = GetWindow(h, 3);
        }
        return found == cards.Length;
    }
    // cards just above the wallpaper/desktop icons and below all other windows; returns true when something had to be moved
    public static bool Arrange() {
        if (cards.Length == 0) return false;
        if (host == IntPtr.Zero || !IsWindow(host)) host = DW.DesktopHost();
        if (host == IntPtr.Zero) return false;
        IntPtr jarvis = DW.FindByTitle("DeskJarvis"), wall = DW.FindByTitle("DeskWallpaper");
        if (InPlace(jarvis, wall)) return false;
        host = DW.DesktopHost(); if (host == IntPtr.Zero) return false;
        IntPtr last = IntPtr.Zero;
        foreach (IntPtr c in cards) { DW.SetWindowPos(c, new IntPtr(1), 0, 0, 0, 0, 0x13); last = c; }      // HWND_BOTTOM, no move/size/activate
        // the Jarvis HUD (own process) goes just under the lowest card, then the live wallpaper, then the desktop
        if (jarvis != IntPtr.Zero) { DW.SetWindowPos(jarvis, last, 0, 0, 0, 0, 0x13); last = jarvis; }
        if (wall != IntPtr.Zero) { DW.SetWindowPos(wall, last, 0, 0, 0, 0, 0x13); last = wall; }
        DW.SetWindowPos(host, last, 0, 0, 0, 0, 0x13);
        return true;
    }
}

// every process's CPU time and memory in one cheap call (asking each process separately is slow and fails for protected ones)
public static class ProcList {
    [DllImport("ntdll.dll")] static extern int NtQuerySystemInformation(int cls, IntPtr buf, int len, out int ret);
    public class Item { public string Name; public double Cpu; public double Mem; }
    static Dictionary<long, long> prev = new Dictionary<long, long>();
    static long prevStamp;
    static int size = 1 << 20;
    // returns two lists of five: the busiest by CPU, and the largest by memory
    public static Item[][] Top() {
        IntPtr buf = Marshal.AllocHGlobal(size);
        try {
            int need = 0; int st = NtQuerySystemInformation(5, buf, size, out need);
            for (int tries = 0; st == unchecked((int)0xC0000004) && tries < 5; tries++) {
                size = need + (1 << 18); Marshal.FreeHGlobal(buf); buf = Marshal.AllocHGlobal(size);
                st = NtQuerySystemInformation(5, buf, size, out need);
            }
            if (st != 0 || IntPtr.Size != 8) return null;
            long now = Stopwatch.GetTimestamp();
            double span = prevStamp == 0 ? 0 : (now - prevStamp) / (double)Stopwatch.Frequency;
            prevStamp = now;
            Dictionary<long, long> seen = new Dictionary<long, long>();
            Dictionary<string, Item> by = new Dictionary<string, Item>(StringComparer.OrdinalIgnoreCase);
            long off = 0;
            while (true) {
                IntPtr p = new IntPtr(buf.ToInt64() + off);
                int next = Marshal.ReadInt32(p, 0);
                long pid = Marshal.ReadInt64(p, 80);
                if (pid > 4) {
                    int len = Marshal.ReadInt16(p, 56) / 2; IntPtr np = Marshal.ReadIntPtr(p, 64);
                    string n = np == IntPtr.Zero || len <= 0 ? "?" : Marshal.PtrToStringUni(np, len);
                    if (n.EndsWith(".exe", StringComparison.OrdinalIgnoreCase)) n = n.Substring(0, n.Length - 4);
                    if (n.Length > 0) n = char.ToUpper(n[0]) + n.Substring(1);
                    long cpu = Marshal.ReadInt64(p, 40) + Marshal.ReadInt64(p, 48);
                    long key = pid * 397 ^ Marshal.ReadInt64(p, 32);
                    seen[key] = cpu;
                    Item it; if (!by.TryGetValue(n, out it)) { it = new Item(); it.Name = n; by[n] = it; }
                    it.Mem += Marshal.ReadInt64(p, 144) / 1048576.0;
                    long was; if (span > 0 && prev.TryGetValue(key, out was)) it.Cpu += Math.Max(0, cpu - was) / 10000000.0 / span / Environment.ProcessorCount * 100.0;
                }
                if (next == 0) break;
                off += next;
            }
            prev = seen;
            List<Item> a = new List<Item>(by.Values), b = new List<Item>(by.Values);
            a.Sort(delegate (Item x, Item y) { return y.Cpu.CompareTo(x.Cpu); });
            b.Sort(delegate (Item x, Item y) { return y.Mem.CompareTo(x.Mem); });
            return new Item[][] { a.GetRange(0, Math.Min(5, a.Count)).ToArray(), b.GetRange(0, Math.Min(5, b.Count)).ToArray() };
        } finally { Marshal.FreeHGlobal(buf); }
    }
}

// system volume through the Windows Core Audio COM interfaces
[ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")] class MMDevEnumComObject { }
[ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IMMDeviceEnumerator { int EnumAudioEndpoints(int f, int m, out IntPtr d); int GetDefaultAudioEndpoint(int f, int r, out IMMDevice dev); }
[ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IMMDevice { int Activate(ref Guid iid, int ctx, IntPtr p, [MarshalAs(UnmanagedType.IUnknown)] out object o); }
[ComImport, Guid("5CDF2C82-841E-4546-9722-0CF74078229A"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IAudioEndpointVolume {
    int _0(IntPtr n); int _1(IntPtr n); int _2(out uint c); int _3(float l, ref Guid g);
    int SetMasterVolumeLevelScalar(float l, ref Guid g); int _5(out float l); int GetMasterVolumeLevelScalar(out float l);
    int _7(uint ch, float l, ref Guid g); int _8(uint ch, float l, ref Guid g); int _9(uint ch, out float l); int _10(uint ch, out float l);
    int SetMute([MarshalAs(UnmanagedType.Bool)] bool m, ref Guid g); int GetMute([MarshalAs(UnmanagedType.Bool)] out bool m);
}
public static class AudioVol {
    static IAudioEndpointVolume Get() {
        IMMDeviceEnumerator e = (IMMDeviceEnumerator)new MMDevEnumComObject();
        IMMDevice d; e.GetDefaultAudioEndpoint(0, 1, out d);
        Guid iid = new Guid("5CDF2C82-841E-4546-9722-0CF74078229A"); object o;
        d.Activate(ref iid, 23, IntPtr.Zero, out o);
        return (IAudioEndpointVolume)o;
    }
    // { volume 0..1 (-1 when unavailable), muted 1/0 }
    public static float[] Read() {
        try { IAudioEndpointVolume v = Get(); float l; v.GetMasterVolumeLevelScalar(out l); bool m; v.GetMute(out m); return new float[] { l, m ? 1f : 0f }; }
        catch { return new float[] { -1f, 0f }; }
    }
    public static void SetVolume(float x) { try { IAudioEndpointVolume v = Get(); Guid g = Guid.Empty; v.SetMasterVolumeLevelScalar(x, ref g); } catch { } }
    public static void SetMute(bool m) { try { IAudioEndpointVolume v = Get(); Guid g = Guid.Empty; v.SetMute(m, ref g); } catch { } }
}
'@
Import-Native 'widgets' $nativeSrc @('System.dll', 'System.Core.dll', [Windows.Threading.Dispatcher].Assembly.Location)

# ---------------------------------------------------------------- look: glass + cyan accent
function New-Brush([string]$hex) { $b = New-Object Windows.Media.SolidColorBrush ([Windows.Media.ColorConverter]::ConvertFromString($hex)); $b.Freeze(); $b }
function New-Grad([string[]]$colors, [double[]]$offsets, [double]$x1, [double]$y1, [double]$x2, [double]$y2) {
    $g = New-Object Windows.Media.LinearGradientBrush
    $g.StartPoint = New-Object Windows.Point -ArgumentList $x1, $y1; $g.EndPoint = New-Object Windows.Point -ArgumentList $x2, $y2
    for ($i = 0; $i -lt $colors.Count; $i++) { [void]$g.GradientStops.Add((New-Object Windows.Media.GradientStop -ArgumentList ([Windows.Media.ColorConverter]::ConvertFromString($colors[$i])), $offsets[$i])) }
    $g.Freeze(); $g
}
$white = New-Brush '#FFFFFFFF'; $dim = New-Brush '#A6FFFFFF'; $faint = New-Brush '#66FFFFFF'; $track = New-Brush '#2EFFFFFF'
$cyan = New-Brush '#FF28BFFF'; $cyanSoft = New-Brush '#3328BFFF'; $orange = New-Brush '#FFFFB020'
$barBlue   = New-Grad @('#FF1FC6FF', '#FF3A7BFF') @(0, 1) 0 0 1 0
$barPurple = New-Grad @('#FFC084FF', '#FF7C3AED') @(0, 1) 0 0 1 0
$barOrange = New-Grad @('#FFFFC24A', '#FFFF7A00') @(0, 1) 0 0 1 0
$barRed    = New-Grad @('#FFFF7A6A', '#FFFF2D3A') @(0, 1) 0 0 1 0
$cardBg    = New-Grad @('#5C40434D', '#66181A20', '#72101116') @(0, 0.5, 1) 0 0 1 1
$cardEdge  = New-Grad @('#CCFFFFFF', '#30FFFFFF', '#77FFFFFF') @(0, 0.5, 1) 0 0 1 1
$font = New-Object Windows.Media.FontFamily 'Segoe UI Variable Display, Segoe UI'
$accent2 = New-Brush '#FFC084FF'; $todayBg = $cyan        # theme-jarvis.ps1 overrides these and the look above
$ui = @{}
function Set-CardShape([IntPtr]$h, $d, [double]$sc) {     # frosted glass in the card's rounded shape
    [DW]::RoundShape($h, [int][Math]::Round($d.W * $sc), [int][Math]::Round($d.H * $sc), [int][Math]::Round($(if ($d.Bar) { 0 } else { 22 }) * $sc))
}

function New-Text([string]$t, [double]$size, $brush, [string]$weight = 'Normal') {
    $x = New-Object Windows.Controls.TextBlock
    $x.Text = $t; $x.FontSize = $size; $x.Foreground = $brush; $x.FontFamily = $font
    $x.FontWeight = [Windows.FontWeights]::$weight
    $x.TextTrimming = 'CharacterEllipsis'
    $x
}
function New-Card([double]$w, [double]$h, [double]$pad) {
    $b = New-Object Windows.Controls.Border
    $b.Width = $w; $b.Height = $h
    $b.CornerRadius = New-Object Windows.CornerRadius -ArgumentList 22
    $b.Background = $cardBg; $b.BorderBrush = $cardEdge
    $b.BorderThickness = New-Object Windows.Thickness -ArgumentList 1.2
    $b.Padding = New-Object Windows.Thickness -ArgumentList $pad
    $b
}
# line icons drawn from SVG-style paths on a 24 x 24 grid
$iconPaths = @{
    Monitor  = 'M4,4 H20 A1,1 0 0 1 21,5 V15 A1,1 0 0 1 20,16 H4 A1,1 0 0 1 3,15 V5 A1,1 0 0 1 4,4 Z M8,20 H16 M12,16 V20'
    Chip     = 'M7,7 H17 V17 H7 Z M10,10 H14 V14 H10 Z M9,3 V7 M12,3 V7 M15,3 V7 M9,17 V21 M12,17 V21 M15,17 V21 M3,9 H7 M3,12 H7 M3,15 H7 M17,9 H21 M17,12 H21 M17,15 H21'
    Ram      = 'M2,8 H22 V16 H2 Z M5,11 V13 M8,11 V13 M11,11 V13 M14,11 V13 M17,11 V13 M4,16 V19 M8,16 V19 M12,16 V19 M16,16 V19 M20,16 V19'
    Calendar = 'M5,5 H19 A1,1 0 0 1 20,6 V19 A1,1 0 0 1 19,20 H5 A1,1 0 0 1 4,19 V6 A1,1 0 0 1 5,5 Z M4,10 H20 M8,3 V7 M16,3 V7'
    Storage  = 'M4,6 C4,3.5 20,3.5 20,6 V18 C20,20.5 4,20.5 4,18 Z M4,12 C4,14.5 20,14.5 20,12 M4,6 C4,8.5 20,8.5 20,6'
    Pin      = 'M12,21 C7,15 5.5,12 5.5,9 A6.5,6.5 0 0 1 18.5,9 C18.5,12 17,15 12,21 Z M12,6.5 A2.5,2.5 0 1 0 12.01,6.5 Z'
    Clock    = 'M12,3 A9,9 0 1 0 12.01,3 Z M12,7 V12 L15,14'
    Bolt     = 'M13,2 L5,13 H11 L10,22 L18,11 H12 Z'
    Network  = 'M12,20 A1.5,1.5 0 1 0 12.01,20 Z M8,16 A6,6 0 0 1 16,16 M5,12.5 A10.5,10.5 0 0 1 19,12.5 M2.5,9 A15,15 0 0 1 21.5,9'
    Down     = 'M12,4 V18 M6,12 L12,18 L18,12'
    Up       = 'M12,20 V6 M6,12 L12,6 L18,12'
    Music    = 'M9,18 V5 L20,3 V16 M9,18 A3,3 0 1 1 8.99,18 Z M20,16 A3,3 0 1 1 19.99,16 Z'
    Play     = 'M8,5 L19,12 L8,19 Z'
    Pause    = 'M8,5 H11 V19 H8 Z M14,5 H17 V19 H14 Z'
    Prev     = 'M6,5 V19 M18,5 L9,12 L18,19 Z'
    Next     = 'M18,5 V19 M6,5 L15,12 L6,19 Z'
    Notes    = 'M6,3 H15 L19,7 V21 H6 Z M14,3 V8 H19 M9,12 H16 M9,16 H16'
    Check    = 'M4,12 L9,17 L20,6'
    Plus     = 'M12,5 V19 M5,12 H19'
    Edit     = 'M4,20 H8 L19,9 L15,5 L4,16 Z M13,7 L17,11'
    Timer    = 'M12,6 A8,8 0 1 0 12.01,6 Z M12,10 V14 L14.5,16 M9,2 H15'
    Reset    = 'M4,4 V10 H10 M5.6,15 A8,8 0 1 0 6.6,6.6'
    List     = 'M4,6 H20 M4,12 H20 M4,18 H14'
    Clip     = 'M8,4 H16 V7 H8 Z M6,5.5 H8 M16,5.5 H18 V21 H6 V5.5'
    Globe    = 'M12,3 A9,9 0 1 0 12.01,3 Z M3,12 H21 M12,3 C8,7 8,17 12,21 M12,3 C16,7 16,17 12,21'
    Volume   = 'M4,9 H8 L13,5 V19 L8,15 H4 Z M16,8 C18,10 18,14 16,16 M18.5,5.5 C22,9 22,15 18.5,18.5'
    Muted    = 'M4,9 H8 L13,5 V19 L8,15 H4 Z M16,9 L21,15 M21,9 L16,15'
    Sun      = 'M12,8 A4,4 0 1 0 12.01,8 Z M12,2 V4.5 M12,19.5 V22 M2,12 H4.5 M19.5,12 H22 M5,5 L6.8,6.8 M17.2,17.2 L19,19 M5,19 L6.8,17.2 M17.2,6.8 L19,5'
    Flag     = 'M5,21 V4 M5,5 H18 L15,9 L18,13 H5'
    Gear     = 'M12,9 A3,3 0 1 0 12.01,9 Z M12,2 V5 M12,19 V22 M2,12 H5 M19,12 H22 M4.9,4.9 L7,7 M17,17 L19.1,19.1 M4.9,19.1 L7,17 M17,7 L19.1,4.9'
    Trash    = 'M5,7 H19 M9,7 V4 H15 V7 M7,7 L8,21 H16 L17,7'
}
function New-Icon([string]$name, [double]$size, $brush, $fill = $null) {
    $p = New-Object Windows.Shapes.Path
    $p.Data = [Windows.Media.Geometry]::Parse($iconPaths[$name])
    if ($fill) { $p.Fill = $fill }
    $p.Stroke = $brush; $p.StrokeThickness = 1.7
    $p.StrokeLineJoin = 'Round'; $p.StrokeStartLineCap = 'Round'; $p.StrokeEndLineCap = 'Round'
    $cv = New-Object Windows.Controls.Canvas; $cv.Width = 24; $cv.Height = 24
    [void]$cv.Children.Add($p)
    $vb = New-Object Windows.Controls.Viewbox; $vb.Width = $size; $vb.Height = $size; $vb.Child = $cv
    $vb
}
function New-Bar([double]$h) {
    $g = New-Object Windows.Controls.Grid; $g.Height = $h
    $c1 = New-Object Windows.Controls.ColumnDefinition; $c2 = New-Object Windows.Controls.ColumnDefinition
    [void]$g.ColumnDefinitions.Add($c1); [void]$g.ColumnDefinitions.Add($c2)
    $t = New-Object Windows.Controls.Border; $t.Background = $track
    $t.CornerRadius = New-Object Windows.CornerRadius -ArgumentList ($h / 2)
    [Windows.Controls.Grid]::SetColumnSpan($t, 2)
    $f = New-Object Windows.Controls.Border
    $f.CornerRadius = New-Object Windows.CornerRadius -ArgumentList ($h / 2)
    [Windows.Controls.Grid]::SetColumn($f, 0)
    [void]$g.Children.Add($t); [void]$g.Children.Add($f)
    [pscustomobject]@{ Root = $g; C1 = $c1; C2 = $c2; Fill = $f }
}
function Set-Bar($bar, [double]$frac, $brush) {
    $frac = [Math]::Max(0.001, [Math]::Min(0.999, $frac))
    $bar.C1.Width = New-Object Windows.GridLength -ArgumentList $frac, ([Windows.GridUnitType]::Star)
    $bar.C2.Width = New-Object Windows.GridLength -ArgumentList (1 - $frac), ([Windows.GridUnitType]::Star)
    $bar.Fill.Background = $brush
}
function New-Row($left, $right) {
    $g = New-Object Windows.Controls.Grid
    $c1 = New-Object Windows.Controls.ColumnDefinition; $c1.Width = New-Object Windows.GridLength -ArgumentList 1, ([Windows.GridUnitType]::Star)
    $c2 = New-Object Windows.Controls.ColumnDefinition; $c2.Width = [Windows.GridLength]::Auto
    [void]$g.ColumnDefinitions.Add($c1); [void]$g.ColumnDefinitions.Add($c2)
    [Windows.Controls.Grid]::SetColumn($right, 1)
    [void]$g.Children.Add($left); [void]$g.Children.Add($right)
    $g
}
function New-IconText([string]$icon, [string]$text, [double]$size, $textBrush, [string]$weight) {
    $sp = New-Object Windows.Controls.StackPanel; $sp.Orientation = 'Horizontal'
    $ic = New-Icon $icon ($size + 3) $white; $ic.VerticalAlignment = 'Center'; $ic.Margin = New-Object Windows.Thickness -ArgumentList 0, 0, 8, 0
    $tx = New-Text $text $size $textBrush $weight; $tx.VerticalAlignment = 'Center'
    [void]$sp.Children.Add($ic); [void]$sp.Children.Add($tx)
    [pscustomobject]@{ Root = $sp; Text = $tx }
}
function Level-Brush([double]$used) { if ($used -gt 0.9) { $barRed } elseif ($used -gt 0.75) { $barOrange } else { $barBlue } }
function Margin-Top($el, [double]$top) { $el.Margin = New-Object Windows.Thickness -ArgumentList 0, $top, 0, 0 }

# ---------------------------------------------------------------- This PC
$cpuName = try { ((Get-ItemProperty 'HKLM:\HARDWARE\DESCRIPTION\System\CentralProcessor\0').ProcessorNameString) -replace '\(R\)|\(TM\)|CPU|@.*$', '' -replace '\s+', ' ' } catch { 'Processor' }
$cpuName = $cpuName.Trim()
function New-Metric([string]$icon, [string]$label, [string]$sub) {
    $g = New-Object Windows.Controls.Grid
    $c0 = New-Object Windows.Controls.ColumnDefinition; $c0.Width = New-Object Windows.GridLength -ArgumentList 34
    $c1 = New-Object Windows.Controls.ColumnDefinition; $c1.Width = New-Object Windows.GridLength -ArgumentList 1, ([Windows.GridUnitType]::Star)
    [void]$g.ColumnDefinitions.Add($c0); [void]$g.ColumnDefinitions.Add($c1)
    $ic = New-Icon $icon 22 $white; $ic.HorizontalAlignment = 'Left'; $ic.VerticalAlignment = 'Center'
    $val = New-Text '' 13 $white 'SemiBold'
    $row = New-Row (New-Text $label 13 $white 'SemiBold') $val
    $bar = New-Bar 6; Margin-Top $bar.Root 5
    $sp = New-Object Windows.Controls.StackPanel
    [void]$sp.Children.Add($row); [void]$sp.Children.Add($bar.Root)
    if ($sub) { $s = New-Text $sub 10 $faint 'Normal'; Margin-Top $s 4; [void]$sp.Children.Add($s) }
    [Windows.Controls.Grid]::SetColumn($sp, 1)
    [void]$g.Children.Add($ic); [void]$g.Children.Add($sp)
    [pscustomobject]@{ Root = $g; Val = $val; Bar = $bar }
}
function Build-Stats {
    $card = New-Card 416 190 16
    $grid = New-Object Windows.Controls.Grid
    foreach ($h in 'Auto', '*', 'Auto') {
        $r = New-Object Windows.Controls.RowDefinition
        $r.Height = $(if ($h -eq 'Auto') { [Windows.GridLength]::Auto } else { New-Object Windows.GridLength -ArgumentList 1, ([Windows.GridUnitType]::Star) })
        [void]$grid.RowDefinitions.Add($r)
    }
    # title: monitor icon + THIS PC ...... dot + computer name
    $title = New-IconText 'Monitor' 'THIS PC' 12 $white 'Bold'
    $dot = New-Object Windows.Shapes.Ellipse; $dot.Width = 7; $dot.Height = 7; $dot.Fill = $cyan; $dot.Margin = New-Object Windows.Thickness -ArgumentList 0, 0, 7, 0; $dot.VerticalAlignment = 'Center'
    $pc = New-Text $env:COMPUTERNAME 11.5 $dim 'Normal'; $pc.VerticalAlignment = 'Center'
    $right = New-Object Windows.Controls.StackPanel; $right.Orientation = 'Horizontal'; $right.HorizontalAlignment = 'Right'
    [void]$right.Children.Add($dot); [void]$right.Children.Add($pc)
    $dock = New-Object Windows.Controls.DockPanel
    [Windows.Controls.DockPanel]::SetDock($right, 'Right')
    [void]$dock.Children.Add($right); [void]$dock.Children.Add($title.Root)
    [Windows.Controls.Grid]::SetRow($dock, 0); [void]$grid.Children.Add($dock)
    # CPU + memory
    $cpu = New-Metric 'Chip' 'CPU' $cpuName
    $mem = New-Metric 'Ram' 'Memory' ''
    Margin-Top $mem.Root 14
    $mid = New-Object Windows.Controls.StackPanel; $mid.VerticalAlignment = 'Center'
    [void]$mid.Children.Add($cpu.Root); [void]$mid.Children.Add($mem.Root)
    [Windows.Controls.Grid]::SetRow($mid, 1); [void]$grid.Children.Add($mid)
    # uptime ...... battery
    $up = New-IconText 'Clock' '' 11 $dim 'Normal'
    $bat = New-IconText 'Bolt' '' 11 $dim 'Normal'
    $bat.Root.HorizontalAlignment = 'Right'
    $bottom = New-Object Windows.Controls.Grid
    foreach ($i in 0, 1) { $c = New-Object Windows.Controls.ColumnDefinition; $c.Width = New-Object Windows.GridLength -ArgumentList 1, ([Windows.GridUnitType]::Star); [void]$bottom.ColumnDefinitions.Add($c) }
    [Windows.Controls.Grid]::SetColumn($bat.Root, 1)
    [void]$bottom.Children.Add($up.Root); [void]$bottom.Children.Add($bat.Root)
    [Windows.Controls.Grid]::SetRow($bottom, 2); [void]$grid.Children.Add($bottom)
    $card.Child = $grid
    $ui.Stats = @{ Cpu = $cpu; Mem = $mem; Up = $up.Text; Bat = $bat.Text }
    $card
}
function Update-Stats {
    $k = $ui.Stats
    $c = [DW]::Cpu()
    $k.Cpu.Val.Text = ('{0:0}%' -f $c); Set-Bar $k.Cpu.Bar ($c / 100) (Level-Brush ($c / 100))
    $m = [DW]::Mem()
    $k.Mem.Val.Text = ('{0:0.0} / {1:0.0} GB' -f $m[0], $m[1]); Set-Bar $k.Mem.Bar ($m[2] / 100) (Level-Brush ($m[2] / 100))
    $up = [TimeSpan]::FromMilliseconds([double][DW]::GetTickCount64())
    $k.Up.Text = $(if ($up.Days -gt 0) { 'Up {0}d {1}h {2}m' -f $up.Days, $up.Hours, $up.Minutes } else { 'Up {0}h {1}m' -f $up.Hours, $up.Minutes })
    $p = [DW]::Power()
    if ($p[0] -lt 0) { $k.Bat.Text = 'No battery' }
    else { $k.Bat.Text = ('Battery {0}%{1}' -f $p[0], $(if ($p[2] -eq 1) { ' (charging)' } elseif ($p[1] -eq 1) { ' (plugged in)' } else { '' })) }
}

# ---------------------------------------------------------------- Calendar
function Build-Calendar {
    $card = New-Card 200 190 14
    $sp = New-Object Windows.Controls.StackPanel
    $hd = New-Object Windows.Controls.StackPanel; $hd.Orientation = 'Horizontal'
    $ic = New-Icon 'Calendar' 16 $white; $ic.VerticalAlignment = 'Center'; $ic.Margin = New-Object Windows.Thickness -ArgumentList 0, 0, 8, 0
    $mon = New-Text '' 12 $white 'Bold'; $yr = New-Text '' 12 $cyan 'Bold'; $yr.Margin = New-Object Windows.Thickness -ArgumentList 6, 0, 0, 0
    foreach ($e in $ic, $mon, $yr) { [void]$hd.Children.Add($e) }
    $grid = New-Object Windows.Controls.Primitives.UniformGrid
    $grid.Rows = 7; $grid.Columns = 7; $grid.Height = 126; Margin-Top $grid 8
    [void]$sp.Children.Add($hd); [void]$sp.Children.Add($grid)
    $card.Child = $sp
    $ui.Calendar = @{ Mon = $mon; Yr = $yr; Grid = $grid; Day = -1 }
    $card
}
function Update-Calendar {
    $n = Get-Date; $k = $ui.Calendar
    if ($k.Day -eq $n.Day) { return }
    $k.Day = $n.Day
    $k.Mon.Text = $n.ToString('MMMM').ToUpperInvariant(); $k.Yr.Text = $n.ToString('yyyy')
    $k.Grid.Children.Clear()
    function Add-Cell([string]$text, $brush, [bool]$today, [string]$weight) {
        $b = New-Object Windows.Controls.Border
        $b.Width = 18; $b.Height = 18; $b.HorizontalAlignment = 'Center'; $b.VerticalAlignment = 'Center'
        $b.CornerRadius = New-Object Windows.CornerRadius -ArgumentList 9
        if ($today) { $b.Background = $todayBg }
        $t = New-Text $text 10.5 $brush $weight
        $t.HorizontalAlignment = 'Center'; $t.VerticalAlignment = 'Center'
        $b.Child = $t
        [void]$k.Grid.Children.Add($b)
    }
    foreach ($l in 'M', 'T', 'W', 'T', 'F', 'S', 'S') { Add-Cell $l $faint $false 'SemiBold' }
    $first = Get-Date -Year $n.Year -Month $n.Month -Day 1
    $offset = ([int]$first.DayOfWeek + 6) % 7
    for ($j = 0; $j -lt $offset; $j++) { Add-Cell '' $white $false 'Normal' }
    $days = [DateTime]::DaysInMonth($n.Year, $n.Month)
    for ($d = 1; $d -le $days; $d++) {
        $isToday = ($d -eq $n.Day)
        Add-Cell ([string]$d) $(if ($isToday) { $white } else { $dim }) $isToday $(if ($isToday) { 'Bold' } else { 'Normal' })
    }
}

# ---------------------------------------------------------------- Clock
function Build-Clock {
    $card = New-Card 200 190 14
    $sp = New-Object Windows.Controls.StackPanel
    $sp.HorizontalAlignment = 'Center'; $sp.VerticalAlignment = 'Center'
    $S = 124.0; $mid = $S / 2
    $cv = New-Object Windows.Controls.Canvas; $cv.Width = $S; $cv.Height = $S
    $glow = New-Object Windows.Shapes.Ellipse; $glow.Width = $S; $glow.Height = $S; $glow.Stroke = $cyanSoft; $glow.StrokeThickness = 7
    $ring = New-Object Windows.Shapes.Ellipse; $ring.Width = $S - 2; $ring.Height = $S - 2; $ring.Stroke = $cyan; $ring.StrokeThickness = 1.6
    [Windows.Controls.Canvas]::SetLeft($ring, 1); [Windows.Controls.Canvas]::SetTop($ring, 1)
    $face = New-Object Windows.Shapes.Ellipse; $face.Width = $S - 8; $face.Height = $S - 8; $face.Fill = (New-Brush '#66000000')
    [Windows.Controls.Canvas]::SetLeft($face, 4); [Windows.Controls.Canvas]::SetTop($face, 4)
    foreach ($e in $face, $glow, $ring) { [void]$cv.Children.Add($e) }
    foreach ($i in 0..59) {
        $a = $i * [Math]::PI / 30; $big = ($i % 5 -eq 0)
        $r1 = $(if ($big) { 51 } else { 55 }); $r2 = 59
        $t = New-Object Windows.Shapes.Line
        $t.X1 = $mid + $r1 * [Math]::Sin($a); $t.Y1 = $mid - $r1 * [Math]::Cos($a)
        $t.X2 = $mid + $r2 * [Math]::Sin($a); $t.Y2 = $mid - $r2 * [Math]::Cos($a)
        $t.Stroke = $(if ($big) { $dim } else { $faint }); $t.StrokeThickness = $(if ($big) { 1.6 } else { 0.8 })
        [void]$cv.Children.Add($t)
    }
    $hands = @{}
    foreach ($spec in @(@('Hour', 29, 3.6, $white), @('Min', 44, 2.6, $white), @('Sec', 50, 1.2, $cyan))) {
        $l = New-Object Windows.Shapes.Line
        $l.X1 = $mid; $l.Y1 = $mid + $(if ($spec[0] -eq 'Sec') { 10 } else { 0 }); $l.X2 = $mid; $l.Y2 = $mid - $spec[1]
        $l.Stroke = $spec[3]; $l.StrokeThickness = $spec[2]
        $l.StrokeStartLineCap = 'Round'; $l.StrokeEndLineCap = 'Round'
        $l.RenderTransform = New-Object Windows.Media.RotateTransform -ArgumentList 0, $mid, $mid
        [void]$cv.Children.Add($l); $hands[$spec[0]] = $l
    }
    $dot = New-Object Windows.Shapes.Ellipse; $dot.Width = 7; $dot.Height = 7; $dot.Fill = $cyan
    [Windows.Controls.Canvas]::SetLeft($dot, $mid - 3.5); [Windows.Controls.Canvas]::SetTop($dot, $mid - 3.5)
    [void]$cv.Children.Add($dot)
    $date = New-Text '' 12.5 $white 'SemiBold'; $date.HorizontalAlignment = 'Center'; Margin-Top $date 12
    [void]$sp.Children.Add($cv); [void]$sp.Children.Add($date)
    $card.Child = $sp
    $ui.Clock = @{ Hands = $hands; Date = $date }
    $card
}
function Update-Clock {
    $n = Get-Date; $k = $ui.Clock
    $k.Hands.Hour.RenderTransform.Angle = (($n.Hour % 12) + $n.Minute / 60.0) * 30
    $k.Hands.Min.RenderTransform.Angle = ($n.Minute + $n.Second / 60.0) * 6
    $k.Hands.Sec.RenderTransform.Angle = $n.Second * 6
    $k.Date.Text = $n.ToString('ddd d MMM')
}

# ---------------------------------------------------------------- Storage
function Build-Storage {
    $card = New-Card 200 190 16
    $sp = New-Object Windows.Controls.StackPanel
    $title = New-IconText 'Storage' 'STORAGE' 12 $white 'Bold'
    $list = New-Object Windows.Controls.StackPanel
    [void]$sp.Children.Add($title.Root); [void]$sp.Children.Add($list)
    $card.Child = $sp
    $ui.Storage = @{ List = $list }
    $card
}
function Format-Size([double]$bytes) { if ($bytes -ge 1TB) { '{0:0.0} TB' -f ($bytes / 1TB) } else { '{0:0.0} GB' -f ($bytes / 1GB) } }
function Update-Storage {
    $list = $ui.Storage.List
    $list.Children.Clear()
    $drives = @([IO.DriveInfo]::GetDrives() | Where-Object { $_.DriveType -eq 'Fixed' -and $_.IsReady } | Select-Object -First 4)
    foreach ($d in $drives) {
        $used = 1 - ($d.AvailableFreeSpace / [double]$d.TotalSize)
        $row = New-Row (New-Text ($d.Name.TrimEnd('\')) 11.5 $white 'Bold') (New-Text ((Format-Size $d.AvailableFreeSpace) + ' free') 10.5 $dim 'Normal')
        Margin-Top $row 9
        $bar = New-Bar 4; Margin-Top $bar.Root 4
        Set-Bar $bar $used $(if ($d.AvailableFreeSpace -lt 10GB) { $barPurple } else { Level-Brush $used })
        [void]$list.Children.Add($row); [void]$list.Children.Add($bar.Root)
    }
}

# ---------------------------------------------------------------- Weather (Open-Meteo, no account or key)
# Nothing is sent anywhere until you pick a city (right-click a card > Set weather city). Then, every 15 minutes, only that
# city's latitude and longitude go to api.open-meteo.com. The city search sends just the text you type to geocoding-api.open-meteo.com.
$weatherFile = Join-Path $DataDir 'weather.json'
$script:wx = @{ City = $null; Lat = 0.0; Lon = 0.0; Temp = $null; Code = 0; IsDay = 1; Hi = $null; Lo = $null; Hours = @(); Next = [DateTime]::MinValue; Pending = $null; Offline = $false }
if (Test-Path $weatherFile) {
    try { $j = Get-Content $weatherFile -Raw | ConvertFrom-Json; if ($j.City) { $script:wx.City = [string]$j.City; $script:wx.Lat = [double]$j.Lat; $script:wx.Lon = [double]$j.Lon } } catch { }
}
function Save-Weather {
    ([ordered]@{ City = $script:wx.City; Lat = $script:wx.Lat; Lon = $script:wx.Lon } | ConvertTo-Json) | Set-Content -Path $weatherFile -Encoding UTF8
}
$inv = [Globalization.CultureInfo]::InvariantCulture
function Get-WxInfo([int]$code, [int]$isDay) {
    switch ($code) {
        0 { if ($isDay) { return @('Clear', [string][char]0x2600, $orange) } else { return @('Clear night', [string][char]0x263E, $white) } }
        { $_ -in 1, 2 } { return @('Partly cloudy', [string][char]0x26C5, $white) }
        3 { return @('Overcast', [string][char]0x2601, $white) }
        { $_ -in 45, 48 } { return @('Fog', [string][char]0x2601, $dim) }
        { $_ -in 51, 53, 55, 56, 57 } { return @('Drizzle', [string][char]0x2602, $cyan) }
        { $_ -in 61, 63, 65, 66, 67 } { return @('Rain', [string][char]0x2602, $cyan) }
        { $_ -in 71, 73, 75, 77, 85, 86 } { return @('Snow', [string][char]0x2744, $white) }
        { $_ -in 80, 81, 82 } { return @('Showers', [string][char]0x2602, $cyan) }
        { $_ -in 95, 96, 99 } { return @('Thunderstorm', [string][char]0x26C8, $orange) }
        default { return @('Weather', [string][char]0x2601, $dim) }
    }
}
function Build-Weather {
    $w = 200.0; $h = 190.0
    $card = New-Card $w $h 0
    $root = New-Object Windows.Controls.Grid
    $root.Clip = New-Object Windows.Media.RectangleGeometry -ArgumentList (New-Object Windows.Rect -ArgumentList 0, 0, ($w - 2.4), ($h - 2.4)), 21, 21
    # mountains along the bottom edge
    $land = New-Object Windows.Controls.Canvas; $land.Width = $w; $land.Height = 52; $land.VerticalAlignment = 'Bottom'; $land.IsHitTestVisible = $false
    $back = New-Object Windows.Shapes.Polygon
    $back.Points = [Windows.Media.PointCollection]::Parse('0,30 28,18 52,26 88,6 124,24 150,15 184,27 200,20 200,52 0,52')
    $back.Fill = New-Grad @('#555F6485', '#44262838') @(0, 1) 0 0 0 1
    $front = New-Object Windows.Shapes.Polygon
    $front.Points = [Windows.Media.PointCollection]::Parse('0,38 36,30 70,36 112,22 150,34 182,28 200,34 200,52 0,52')
    $front.Fill = New-Grad @('#776E6490', '#99101218') @(0, 1) 0 0 0 1
    [void]$land.Children.Add($back); [void]$land.Children.Add($front)
    [void]$root.Children.Add($land)
    # text on top
    $sp = New-Object Windows.Controls.StackPanel; $sp.Margin = New-Object Windows.Thickness -ArgumentList 16
    $city = New-IconText 'Pin' 'WEATHER' 12 $white 'Bold'
    $row = New-Object Windows.Controls.StackPanel; $row.Orientation = 'Horizontal'; Margin-Top $row 9
    $icon = New-Text ([string][char]0x2601) 36 $white 'Normal'; $icon.FontFamily = New-Object Windows.Media.FontFamily 'Segoe UI Symbol'
    $icon.VerticalAlignment = 'Center'; $icon.Margin = New-Object Windows.Thickness -ArgumentList 0, 0, 12, 0
    $temp = New-Text '--' 40 $white 'Light'; $temp.VerticalAlignment = 'Center'
    [void]$row.Children.Add($icon); [void]$row.Children.Add($temp)
    $cond = New-Text 'Set your city' 14.5 $white 'SemiBold'; Margin-Top $cond 8
    $hilo = New-Text 'Right-click this card, then Set weather city' 11.5 $dim 'Normal'; Margin-Top $hilo 3
    $hilo.TextWrapping = 'Wrap'; $hilo.TextTrimming = 'None'
    foreach ($e in $city.Root, $row, $cond, $hilo) { [void]$sp.Children.Add($e) }
    [void]$root.Children.Add($sp)
    $card.Child = $root
    $ui.Weather = @{ City = $city.Text; Icon = $icon; Temp = $temp; Cond = $cond; HiLo = $hilo }
    $card
}
function Start-WxFetch {
    $w = $script:wx
    $u = 'https://api.open-meteo.com/v1/forecast?current=temperature_2m,weather_code,is_day&daily=temperature_2m_max,temperature_2m_min&timezone=auto&forecast_days=1' +
         '&hourly=temperature_2m&latitude=' + $w.Lat.ToString($inv) + '&longitude=' + $w.Lon.ToString($inv)
    $ps = [powershell]::Create()
    [void]$ps.AddScript({ param($url) [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12; Invoke-RestMethod -Uri $url -TimeoutSec 15 -UserAgent 'DeskWidgets/1.0' })
    [void]$ps.AddArgument($u)
    $w.Pending = @{ PS = $ps; Handle = $ps.BeginInvoke() }
    $w.Next = (Get-Date).AddMinutes(15)
}
function Update-Weather {
    $w = $script:wx; $k = $ui.Weather
    if (-not $script:NoNet -and $w.City) {
        if ($w.Pending -and $w.Pending.Handle.IsCompleted) {
            try {
                $res = $w.Pending.PS.EndInvoke($w.Pending.Handle)
                if ($w.Pending.PS.HadErrors -or -not $res) { throw 'fetch failed' }
                $r = $res[0]
                $w.Temp = [double]$r.current.temperature_2m; $w.Code = [int]$r.current.weather_code; $w.IsDay = [int]$r.current.is_day
                $w.Hi = [double]$r.daily.temperature_2m_max[0]; $w.Lo = [double]$r.daily.temperature_2m_min[0]; $w.Offline = $false
                $w.Hours = @($r.hourly.temperature_2m | ForEach-Object { [double]$_ })
            } catch { $w.Offline = $true; $w.Next = (Get-Date).AddMinutes(2) }
            $w.Pending.PS.Dispose(); $w.Pending = $null
        }
        if (-not $w.Pending -and (Get-Date) -ge $w.Next) { Start-WxFetch }
    }
    if (-not $w.City) { return }
    $k.City.Text = $w.City.ToUpperInvariant()
    if ($null -eq $w.Temp) { $k.Cond.Text = $(if ($w.Offline) { 'Offline' } else { 'Loading...' }); $k.HiLo.Text = ''; return }
    $info = Get-WxInfo $w.Code $w.IsDay
    $k.Icon.Text = $info[1]; $k.Icon.Foreground = $info[2]
    $k.Temp.Text = ('{0:0}' -f $w.Temp) + [string][char]0x00B0
    $k.Cond.Text = $info[0] + $(if ($w.Offline) { ' (offline)' } else { '' })
    $k.HiLo.Text = ('H {0:0}{2}   L {1:0}{2}' -f $w.Hi, $w.Lo, [char]0x00B0)
}

# small input windows: city search and profile name
function Show-CityDialog {
    $win = New-Object Windows.Window
    $win.Title = 'Weather city'; $win.Width = 400; $win.Height = 380; $win.ResizeMode = 'NoResize'
    $win.WindowStartupLocation = 'CenterScreen'; $win.Topmost = $true
    $sp = New-Object Windows.Controls.StackPanel; $sp.Margin = New-Object Windows.Thickness -ArgumentList 14
    $lbl = New-Object Windows.Controls.TextBlock; $lbl.TextWrapping = 'Wrap'
    $lbl.Text = 'Type a city and press Search. Only the text you type is sent to open-meteo.com.'
    $dock = New-Object Windows.Controls.DockPanel; $dock.Margin = New-Object Windows.Thickness -ArgumentList 0, 10, 0, 0
    $btn = New-Object Windows.Controls.Button; $btn.Content = 'Search'; $btn.Width = 70; $btn.Margin = New-Object Windows.Thickness -ArgumentList 8, 0, 0, 0
    [Windows.Controls.DockPanel]::SetDock($btn, 'Right')
    $box = New-Object Windows.Controls.TextBox; $box.Height = 26; $box.VerticalContentAlignment = 'Center'
    [void]$dock.Children.Add($btn); [void]$dock.Children.Add($box)
    $list = New-Object Windows.Controls.ListBox; $list.Height = 170; $list.Margin = New-Object Windows.Thickness -ArgumentList 0, 10, 0, 0
    $status = New-Object Windows.Controls.TextBlock; $status.Margin = New-Object Windows.Thickness -ArgumentList 0, 8, 0, 0; $status.Foreground = [Windows.Media.Brushes]::Gray
    $bar = New-Object Windows.Controls.StackPanel; $bar.Orientation = 'Horizontal'; $bar.HorizontalAlignment = 'Right'; $bar.Margin = New-Object Windows.Thickness -ArgumentList 0, 10, 0, 0
    $ok = New-Object Windows.Controls.Button; $ok.Content = 'Use this city'; $ok.Width = 100; $ok.Margin = New-Object Windows.Thickness -ArgumentList 0, 0, 8, 0
    $cancel = New-Object Windows.Controls.Button; $cancel.Content = 'Cancel'; $cancel.Width = 70
    [void]$bar.Children.Add($ok); [void]$bar.Children.Add($cancel)
    foreach ($e in $lbl, $dock, $list, $status, $bar) { [void]$sp.Children.Add($e) }
    $win.Content = $sp
    $script:cd = @{ Win = $win; Box = $box; List = $list; Status = $status; Results = @() }
    $script:cd.Search = {
        $q = $script:cd.Box.Text.Trim(); if (-not $q) { return }
        $script:cd.Status.Text = 'Searching...'
        try {
            $r = Invoke-RestMethod -Uri ('https://geocoding-api.open-meteo.com/v1/search?count=8&language=en&format=json&name=' + [Uri]::EscapeDataString($q)) -TimeoutSec 10 -UserAgent 'DeskWidgets/1.0'
            $script:cd.List.Items.Clear()
            $script:cd.Results = @(); if ($r.results) { $script:cd.Results = @($r.results) }
            foreach ($x in $script:cd.Results) { [void]$script:cd.List.Items.Add((@($x.name, $x.admin1, $x.country) | Where-Object { $_ }) -join ', ') }
            $script:cd.Status.Text = $(if ($script:cd.Results.Count) { 'Pick a result, then Use this city.' } else { 'No match. Try another spelling.' })
        } catch { $script:cd.Status.Text = 'Could not reach the search service.' }
    }
    $script:cd.Choose = {
        $i = $script:cd.List.SelectedIndex
        if ($i -lt 0) { $script:cd.Status.Text = 'Select a city in the list first.'; return }
        $x = $script:cd.Results[$i]
        $script:wx.City = [string]$x.name; $script:wx.Lat = [double]$x.latitude; $script:wx.Lon = [double]$x.longitude
        $script:wx.Temp = $null; $script:wx.Offline = $false; $script:wx.Next = [DateTime]::MinValue
        Save-Weather
        $script:cd.Win.DialogResult = $true
    }
    $btn.Add_Click({ & $script:cd.Search })
    $box.Add_KeyDown({ param($s, $e) if ($e.Key -eq 'Return') { & $script:cd.Search } })
    $ok.Add_Click({ & $script:cd.Choose })
    $list.Add_MouseDoubleClick({ & $script:cd.Choose })
    $cancel.Add_Click({ $script:cd.Win.DialogResult = $false })
    [void]$box.Focus()
    [void]$win.ShowDialog()
}

# one-line input window (used for adding to-do items)
function Show-InputDialog([string]$title, [string]$label, [string]$current) {
    $win = New-Object Windows.Window
    $win.Title = $title; $win.Width = 340; $win.Height = 160; $win.ResizeMode = 'NoResize'
    $win.WindowStartupLocation = 'CenterScreen'; $win.Topmost = $true
    $sp = New-Object Windows.Controls.StackPanel; $sp.Margin = New-Object Windows.Thickness -ArgumentList 14
    $lbl = New-Object Windows.Controls.TextBlock; $lbl.Text = $label
    $box = New-Object Windows.Controls.TextBox; $box.Text = $current; $box.Height = 26; $box.Margin = New-Object Windows.Thickness -ArgumentList 0, 8, 0, 0; $box.VerticalContentAlignment = 'Center'
    $bar = New-Object Windows.Controls.StackPanel; $bar.Orientation = 'Horizontal'; $bar.HorizontalAlignment = 'Right'; $bar.Margin = New-Object Windows.Thickness -ArgumentList 0, 14, 0, 0
    $ok = New-Object Windows.Controls.Button; $ok.Content = 'OK'; $ok.Width = 70; $ok.Margin = New-Object Windows.Thickness -ArgumentList 0, 0, 8, 0; $ok.IsDefault = $true
    $cancel = New-Object Windows.Controls.Button; $cancel.Content = 'Cancel'; $cancel.Width = 70; $cancel.IsCancel = $true
    [void]$bar.Children.Add($ok); [void]$bar.Children.Add($cancel)
    foreach ($e in $lbl, $box, $bar) { [void]$sp.Children.Add($e) }
    $win.Content = $sp
    $script:nd = @{ Win = $win; Box = $box }
    $ok.Add_Click({ $script:nd.Win.DialogResult = $true })
    [void]$box.Focus(); [void]$box.SelectAll()
    if ($win.ShowDialog()) { return $script:nd.Box.Text.Trim() }
    $null
}

# ---------------------------------------------------------------- settings (settings.json)
$settingsFile = Join-Path $DataDir 'settings.json'
$script:cfg = @{
    Enabled = @{}; PomoFocus = 25; PomoBreak = 5; PomoLong = 15; TimerMin = 10; PomoSound = $true
    NetUnit = 'MB'; ClipPaused = $false; ProcSort = 'CPU'; CdLabel = ''; CdDate = ''
    Clocks = @(@{ Name = 'London'; Tz = 'GMT Standard Time' }, @{ Name = 'New York'; Tz = 'Eastern Standard Time' }, @{ Name = 'Dubai'; Tz = 'Arabian Standard Time' }, @{ Name = 'Tokyo'; Tz = 'Tokyo Standard Time' })
}
$script:cfgVer = 0
if (Test-Path $settingsFile) {
    try {
        $j = Get-Content $settingsFile -Raw | ConvertFrom-Json
        foreach ($p in $j.PSObject.Properties) {
            if ($p.Name -eq 'Enabled') { foreach ($q in $p.Value.PSObject.Properties) { $script:cfg.Enabled[$q.Name] = [bool]$q.Value } }
            elseif ($p.Name -eq 'Clocks') { $script:cfg.Clocks = @($p.Value | ForEach-Object { @{ Name = [string]$_.Name; Tz = [string]$_.Tz } }) }
            else { $script:cfg[$p.Name] = $p.Value }
        }
    } catch { }
}
function Save-Settings { ($script:cfg | ConvertTo-Json -Depth 5) | Set-Content -Path $settingsFile -Encoding UTF8; $script:cfgVer++ }
function Test-Enabled([string]$name) { if ($script:cfg.Enabled.ContainsKey($name)) { [bool]$script:cfg.Enabled[$name] } else { $true } }

# ---------------------------------------------------------------- clickable bits (cards never take keyboard focus, but mouse clicks work)
function Make-Clickable($el, [string]$tag) {
    $el.Tag = $tag; $el.Cursor = [Windows.Input.Cursors]::Hand
    $el.Add_MouseLeftButtonDown({ param($s, $e) $e.Handled = $true })        # so pressing it never starts a card drag
    $el.Add_MouseLeftButtonUp({ param($s, $e) $e.Handled = $true; try { Invoke-Action $s.Tag } catch { Log-Error $_ } })
}
function New-IconButton([string]$icon, [double]$size, [string]$tag, $fill = $null) {
    $b = New-Object Windows.Controls.Border; $b.Background = [Windows.Media.Brushes]::Transparent
    $b.Padding = New-Object Windows.Thickness -ArgumentList 5
    $b.Child = New-Icon $icon $size $white $fill
    Make-Clickable $b $tag
    $b
}
$script:errors = 0
$logFile = Join-Path $DataDir 'desk-widgets.log'
function Log-Error($e) { if ($script:errors -lt 20) { $script:errors++; Add-Content -Path $logFile -Value ("{0:s} {1}" -f (Get-Date), $e) } }

# the new widgets and the dashboard live in their own files
. (Join-Path $PSScriptRoot 'widgets-extra.ps1')
. (Join-Path $PSScriptRoot 'dashboard.ps1')
. (Join-Path $PSScriptRoot 'topbar.ps1')
# the look: Minimal (default), Jarvis HUD, or the plain Glass cards
$script:theme = [string]$script:cfg.Theme
if ($script:theme -ne 'Glass' -and $script:theme -ne 'Jarvis') { $script:theme = 'Minimal' }
$themeDefs = @()
if ($script:theme -eq 'Jarvis') { . (Join-Path $PSScriptRoot 'theme-jarvis.ps1') }
if ($script:theme -eq 'Minimal') {
    . (Join-Path $PSScriptRoot 'theme-minimal.ps1')
    if (-not $script:cfg.MiniSet) {          # first time: the island shows the music, so those two cards start switched off
        $hid = @('NowPlaying', 'WorldClocks' | Where-Object { Test-Enabled $_ })
        foreach ($n in $hid) { $script:cfg.Enabled[$n] = $false }
        $script:cfg.MiniSet = $true; $script:cfg.MiniHid = $hid
        if (-not $Snapshot) { Save-Settings }
    }
}
# the customizer window (Desk Studio): one look for every widget style
. (Join-Path $PSScriptRoot 'studio.ps1')

# name, title + description (for the dashboard), size (WPF units), default anchor corner (TL/TR/BL/BR) and offsets from that corner,
# update every N seconds
$defs = @(
    @{ Name = 'Stats';    Title = 'This PC';          Desc = 'CPU, memory, uptime and battery';              W = 416; H = 190; Anchor = 'TL'; X = 33; Y = 40;  Every = 1;  Build = { Build-Stats };    Update = { Update-Stats } },
    @{ Name = 'Calendar'; Title = 'Calendar';         Desc = 'This month with today highlighted';            W = 200; H = 190; Anchor = 'TL'; X = 33; Y = 246; Every = 1;  Build = { Build-Calendar }; Update = { Update-Calendar } },
    @{ Name = 'Clock';    Title = 'Clock';            Desc = 'Analog clock with the date';                   W = 200; H = 190; Anchor = 'TL'; X = 249; Y = 246; Every = 1;  Build = { Build-Clock };    Update = { Update-Clock } },
    @{ Name = 'Storage';  Title = 'Storage';          Desc = 'Free space on each drive';                     W = 200; H = 190; Anchor = 'TL'; X = 249; Y = 452;  Every = 30; Build = { Build-Storage };  Update = { Update-Storage } },
    @{ Name = 'Weather';  Title = 'Weather';          Desc = 'Temperature for the city you pick';            W = 200; H = 190; Anchor = 'TR'; X = 33; Y = 246; Every = 1;  Build = { Build-Weather };  Update = { Update-Weather } }
) + $extraDefs + $topDefs + $themeDefs
foreach ($d in $defs) { $d.DefAnchor = $d.Anchor; $d.DefX = $d.X; $d.DefY = $d.Y; $d.Window = $null }

# ---------------------------------------------------------------- positions (free placement, saved per corner)
# Symmetric default layout for whichever cards are switched on: wide cards on the top row (one per side), the rest dealt out
# left, right, left, right... in rows of two, a lone last card centered under its pair, both sides mirrored.
function Set-Slot($d, [string]$anchor, [double]$x, [double]$y, [bool]$moveCurrent) {
    $d.DefAnchor = $anchor; $d.DefX = $x; $d.DefY = $y
    if ($moveCurrent) { $d.Anchor = $anchor; $d.X = $x; $d.Y = $y }
}
function Apply-AutoLayout([bool]$moveCurrent = $true) {
    $en = @($script:defs | Where-Object { (-not $_.Bar) -and (-not $_.Fixed) -and (Test-Enabled $_.Name) })      # the top bar and the clock have fixed places
    if ((Get-Command Apply-HudLayout -ErrorAction SilentlyContinue) -and (Apply-HudLayout $en $moveCurrent)) { return }   # Jarvis theme: console around the core
    $wide = @($en | Where-Object { $_.W -gt 300 }); $small = @($en | Where-Object { $_.W -le 300 })
    $startRow = @{ L = 0; R = 0 }
    if ($wide.Count -ge 1) { Set-Slot $wide[0] 'TL' 33 40 $moveCurrent; $startRow.L = 1 }
    if ($wide.Count -ge 2) { Set-Slot $wide[1] 'TR' 33 40 $moveCurrent; $startRow.R = 1 }
    $side = @{ L = @(); R = @() }
    for ($i = 0; $i -lt $small.Count; $i++) { if ($i % 2 -eq 0) { $side.L += $small[$i] } else { $side.R += $small[$i] } }
    foreach ($s in 'L', 'R') {
        $list = @($side[$s]); $anchor = $(if ($s -eq 'L') { 'TL' } else { 'TR' })
        for ($i = 0; $i -lt $list.Count; $i++) {
            $row = $startRow[$s] + [Math]::Floor($i / 2)
            $lone = ($i -eq $list.Count - 1) -and ($list.Count % 2 -eq 1)
            $x = $(if ($lone) { 141 } elseif ($i % 2 -eq 0) { 33 } else { 249 })
            Set-Slot $list[$i] $anchor $x (40 + $row * 206) $moveCurrent
        }
    }
}
Apply-AutoLayout $true
function Reset-Layout {
    Apply-AutoLayout $true
    foreach ($d in $script:defs) { if ($d.Window) { Place-Window $d.Window } }
    Save-Layout
}
$layoutFile = Join-Path $DataDir $(if ($script:theme -eq 'Minimal') { 'layout-minimal.json' } else { 'layout.json' })      # each look keeps its own positions
if ($ResetLayout -and (Test-Path $layoutFile)) { Remove-Item $layoutFile }
if (Test-Path $layoutFile) {
    try {
        $saved = Get-Content $layoutFile -Raw | ConvertFrom-Json
        foreach ($d in $defs) { $s = $saved.($d.Name); if ($s -and $s.Anchor) { $d.Anchor = [string]$s.Anchor; $d.X = [double]$s.X; $d.Y = [double]$s.Y } }
    } catch { }
}
function Save-Layout {
    $o = [ordered]@{}
    foreach ($d in $defs) { $o[$d.Name] = @{ Anchor = $d.Anchor; X = $d.X; Y = $d.Y } }
    ($o | ConvertTo-Json -Depth 3) | Set-Content -Path $layoutFile -Encoding UTF8
}
function Get-Pos($d, $wa) {
    if ($d.Bar) { return @(0, 0) }          # the top bar hugs the very top-left of the screen
    if ($d.Fixed) { return @([Math]::Round($wa.Left + ($wa.Width - $d.W) / 2), [Math]::Round($wa.Top + ($wa.Height - $d.H) / 2 - 20)) }      # the centre clock
    $x = $(if ($d.Anchor -like '*L') { $wa.Left + $d.X } else { $wa.Right - $d.X - $d.W })
    $y = $(if ($d.Anchor -like 'T*') { $wa.Top + $d.Y } else { $wa.Bottom - $d.Y - $d.H })
    @($x, $y)
}
function Place-Window($w) {
    $d = $w.Tag.Def; $p = Get-Pos $d ([Windows.SystemParameters]::WorkArea)
    $w.Left = $p[0]; $w.Top = $p[1]
}

# ---------------------------------------------------------------- snapshot (preview images, no windows)
function Save-Visual($visual, [int]$w, [int]$h, [string]$path) {
    $visual.Measure((New-Object Windows.Size -ArgumentList $w, $h)); $visual.Arrange((New-Object Windows.Rect -ArgumentList 0, 0, $w, $h)); $visual.UpdateLayout()
    $rtb = New-Object Windows.Media.Imaging.RenderTargetBitmap -ArgumentList $w, $h, 96, 96, ([Windows.Media.PixelFormats]::Pbgra32)
    $rtb.Render($visual)
    $enc = New-Object Windows.Media.Imaging.PngBitmapEncoder
    [void]$enc.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($rtb))
    $fs = [IO.File]::Create($path); $enc.Save($fs); $fs.Close()
}
if ($Snapshot) {
    if (-not $SnapshotPath) { $SnapshotPath = Join-Path $PSScriptRoot 'preview.png' }
    $W = 1536; $H = 864
    $wa = New-Object Windows.Rect -ArgumentList 0, 0, $W, $H
    $cv = New-Object Windows.Controls.Canvas; $cv.Width = $W; $cv.Height = $H
    $cv.Background = New-Grad @('#FF050A1C', '#FF0A1433', '#FF1A1A3E', '#FF5A2F45') @(0, 0.55, 0.8, 1) 0 0 0 1
    if ($env:DESK_PREVIEW_WALLPAPER -and (Test-Path $env:DESK_PREVIEW_WALLPAPER)) {   # previews can use a stock picture instead of the built-in gradient
        $bi = New-Object Windows.Media.Imaging.BitmapImage; $bi.BeginInit(); $bi.CacheOption = 'OnLoad'; $bi.UriSource = New-Object Uri $env:DESK_PREVIEW_WALLPAPER; $bi.EndInit()
        $ib = New-Object Windows.Media.ImageBrush; $ib.ImageSource = $bi; $ib.Stretch = 'UniformToFill'; $cv.Background = $ib
        $sh = New-Object Windows.Shapes.Rectangle; $sh.Width = $W; $sh.Height = $H; $sh.Fill = New-Object Windows.Media.SolidColorBrush ([Windows.Media.Color]::FromArgb(105, 10, 10, 34)); [void]$cv.Children.Add($sh)   # soft shade so the white text stays readable
    }
    $script:NoNet = $true
    $script:wx.Hours = @(12.1, 11.8, 11.5, 11.2, 11.0, 11.1, 11.6, 12.4, 13.6, 14.9, 16.4, 17.8, 18.9, 19.7, 20.2, 20.0, 19.1, 17.8, 16.4, 15.2, 14.4, 13.8, 13.2, 12.7); $script:wx.City = 'Sample city'; $script:wx.Temp = 14.4; $script:wx.Code = 3; $script:wx.IsDay = 1; $script:wx.Hi = 20.2; $script:wx.Lo = 12.1
    Set-DemoData
    foreach ($d in $defs) { $d.Anchor = $d.DefAnchor; $d.X = $d.DefX; $d.Y = $d.DefY }   # previews always use the built-in layout
    $cardList = @($defs | Where-Object { (-not $_.Bar) -and (-not $_.Fixed) -and (Test-Enabled $_.Name) } | ForEach-Object { $p = Get-Pos $_ $wa; [pscustomobject]@{ Name = $_.Name; X = $p[0]; Y = $p[1]; W = $_.W; H = $_.H } })
    ConvertTo-Json -InputObject $cardList | Set-Content -Path (Join-Path $PSScriptRoot 'jarvis\preview-cards.json') -Encoding UTF8
    $hudPng = Join-Path $PSScriptRoot 'jarvis\preview-linked.png'                          # drawn by: desk-jarvis.ps1 -Snapshot
    if ($script:theme -eq 'Jarvis' -and (Test-Path $hudPng)) {
        $img = New-Object Windows.Controls.Image; $bmp = New-Object Windows.Media.Imaging.BitmapImage
        $bmp.BeginInit(); $bmp.CacheOption = 'OnLoad'; $bmp.CreateOptions = 'IgnoreImageCache'; $bmp.UriSource = New-Object Uri $hudPng; $bmp.EndInit()
        $img.Source = $bmp; $img.Width = $bmp.PixelWidth; $img.Height = $bmp.PixelHeight
        [Windows.Controls.Canvas]::SetLeft($img, $W / 2 - $bmp.PixelWidth / 2); [Windows.Controls.Canvas]::SetTop($img, $H / 2 - 20 - 300); [void]$cv.Children.Add($img)
    }
    foreach ($d in $defs) {
        if (-not (Test-Enabled $d.Name)) { continue }          # preview shows only what is switched on
        $root = & $d.Build; & $d.Update
        $p = Get-Pos $d $wa
        [Windows.Controls.Canvas]::SetLeft($root, $p[0]); [Windows.Controls.Canvas]::SetTop($root, $p[1])
        [void]$cv.Children.Add($root)
    }
    Save-Visual $cv $W $H $SnapshotPath
    "Preview written to $SnapshotPath"
    # dashboard pages
    foreach ($d in $defs) { $d.Window = $true }          # pretend everything is switched on
    $base = Join-Path (Split-Path $SnapshotPath -Parent) ([IO.Path]::GetFileNameWithoutExtension($SnapshotPath))
    foreach ($pg in 'Home', 'Taskbar', 'Glass', 'Motion', 'Wallpaper', 'Clock', 'About') {
        $root = New-DashboardContent
        Select-Nav $pg
        $out = "$base-dashboard-$pg.png"
        Save-Visual $root 1120 760 $out
        "Dashboard preview written to $out"
    }
    # the logo menu and the Control Center, drawn under the bar on the same backdrop
    $cv2 = New-Object Windows.Controls.Canvas; $cv2.Width = $W; $cv2.Height = 560; $cv2.Background = $cv.Background
    $menuCard = Build-AppMenu; $ccCard = Build-ControlCenter
    foreach ($pair in @(@($menuCard, 8), @($ccCard, ($W - 350)))) {
        [Windows.Controls.Canvas]::SetLeft($pair[0], $pair[1]); [Windows.Controls.Canvas]::SetTop($pair[0], 34); [void]$cv2.Children.Add($pair[0])
    }
    $bar2 = Build-TopBar; Update-TopBar; [void]$cv2.Children.Add($bar2)
    $out2 = "$base-popups.png"; Save-Visual $cv2 $W 560 $out2; "Popup preview written to $out2"
    return
}

# ---------------------------------------------------------------- run
$mutex = New-Object Threading.Mutex -ArgumentList $false, 'DeskWidgets.Single'
if (-not $mutex.WaitOne(0)) { 'Widgets are already running.'; return }
$stopEvt = New-Object Threading.EventWaitHandle -ArgumentList $false, ([Threading.EventResetMode]::ManualReset), 'DeskWidgets.Stop'
$dashEvt = New-Object Threading.EventWaitHandle -ArgumentList $false, ([Threading.EventResetMode]::ManualReset), 'DeskWidgets.Dashboard'
$app = New-Object Windows.Application
$app.ShutdownMode = 'OnExplicitShutdown'

$menu = New-Object Windows.Controls.ContextMenu
$miDash = New-Object Windows.Controls.MenuItem; $miDash.Header = 'Open dashboard...'
$miCity = New-Object Windows.Controls.MenuItem; $miCity.Header = 'Set weather city...'
$miRefresh = New-Object Windows.Controls.MenuItem; $miRefresh.Header = 'Refresh weather'
$miReset = New-Object Windows.Controls.MenuItem; $miReset.Header = 'Reset layout'
$miQuit = New-Object Windows.Controls.MenuItem; $miQuit.Header = 'Quit widgets'
[void]$menu.Items.Add($miDash); [void]$menu.Items.Add((New-Object Windows.Controls.Separator))
[void]$menu.Items.Add($miCity); [void]$menu.Items.Add($miRefresh); [void]$menu.Items.Add((New-Object Windows.Controls.Separator))
[void]$menu.Items.Add($miReset); [void]$menu.Items.Add($miQuit)
$script:windows = @()
$miQuit.Add_Click({ $app.Shutdown() })
$miDash.Add_Click({ try { Show-Dashboard 'Overview' } catch { Log-Error $_ } })
$miCity.Add_Click({ try { Show-CityDialog } catch { Log-Error $_ } })
$miRefresh.Add_Click({ $script:wx.Next = [DateTime]::MinValue })
$miReset.Add_Click({ try { Reset-Layout } catch { Log-Error $_ } })

function Attach-Drag($w) {
    $w.Add_MouseLeftButtonDown({ param($s, $e) $s.Tag.Drag = $true; $s.Tag.Off = $e.GetPosition($s); [void]$s.CaptureMouse() })
    $w.Add_MouseMove({ param($s, $e)
        if ($s.Tag.Drag) { $p = $e.GetPosition($s); $s.Left += $p.X - $s.Tag.Off.X; $s.Top += $p.Y - $s.Tag.Off.Y }
    })
    $w.Add_MouseLeftButtonUp({ param($s, $e)
        if (-not $s.Tag.Drag) { return }
        $s.Tag.Drag = $false; $s.ReleaseMouseCapture()
        $d = $s.Tag.Def; $wa = [Windows.SystemParameters]::WorkArea
        $isLeft = ($s.Left + $d.W / 2) -lt ($wa.Left + $wa.Width / 2)
        $isTop = ($s.Top + $d.H / 2) -lt ($wa.Top + $wa.Height / 2)
        $x = $(if ($isLeft) { $s.Left - $wa.Left } else { $wa.Right - ($s.Left + $d.W) })
        $y = $(if ($isTop) { $s.Top - $wa.Top } else { $wa.Bottom - ($s.Top + $d.H) })
        $d.X = [Math]::Round([Math]::Max(0, [Math]::Min($wa.Width - $d.W, $x)))
        $d.Y = [Math]::Round([Math]::Max(0, [Math]::Min($wa.Height - $d.H, $y)))
        $d.Anchor = $(if ($isTop) { 'T' } else { 'B' }) + $(if ($isLeft) { 'L' } else { 'R' })
        Save-Layout
        Place-Window $s
    })
}

function Show-Widget($d) {
    if ($d.Window) { return }
    $root = & $d.Build
    $w = New-Object Windows.Window
    $w.WindowStyle = 'None'; $w.Background = [Windows.Media.Brushes]::Transparent
    if ($d.Plain) { $w.AllowsTransparency = $true }          # see-through: only what is drawn shows, the rest clicks through to the desktop
    else {
        # not a layered window: that is what lets Windows blur the wallpaper behind it (frosted glass)
        $w.AllowsTransparency = $false
        $chrome = New-Object System.Windows.Shell.WindowChrome
        $chrome.GlassFrameThickness = New-Object Windows.Thickness -ArgumentList -1; $chrome.CaptionHeight = 0
        $chrome.ResizeBorderThickness = New-Object Windows.Thickness -ArgumentList 0; $chrome.UseAeroCaptionButtons = $false
        [System.Windows.Shell.WindowChrome]::SetWindowChrome($w, $chrome)
    }
    $w.ShowInTaskbar = $false; $w.ResizeMode = 'NoResize'; $w.SizeToContent = 'WidthAndHeight'
    $w.ShowActivated = $false; $w.Topmost = $false; $w.Title = 'DeskWidget ' + $d.Name
    $w.Content = $root; $w.ContextMenu = $menu
    $w.Tag = @{ Def = $d; Drag = $false; Off = $null }
    if (-not ($d.Bar -or $d.Fixed)) { Attach-Drag $w }
    $w.Left = -10000; $w.Top = -10000          # place after the first layout pass
    $w.Show()
    $h = (New-Object Windows.Interop.WindowInteropHelper -ArgumentList $w).Handle
    $ex = [DW]::GetWindowLong($h, -20)
    [void][DW]::SetWindowLong($h, -20, ($ex -bor 0x80 -bor 0x08000000))   # tool window (no Alt+Tab) + never takes focus
    $w.Tag.Handle = $h
    if (-not $d.Plain) {
        [Windows.Interop.HwndSource]::FromHwnd($h).CompositionTarget.BackgroundColor = [Windows.Media.Colors]::Transparent
        $sc = [Windows.Media.VisualTreeHelper]::GetDpi($w).DpiScaleX              # screen scaling (125% -> 1.25): window shapes are in real pixels
        [DW]::Blur($h); Set-CardShape $h $d $sc
    }
    Place-Window $w
    $d.Window = $w; $script:windows += $w
    try { & $d.Update } catch { Log-Error $_ }
    Update-ZOrder
}
function Hide-Widget($d) {
    if (-not $d.Window) { return }
    $w = $d.Window
    $script:windows = @($script:windows | Where-Object { -not [object]::ReferenceEquals($_, $w) })
    $d.Window = $null
    $w.Close()
    Update-ZOrder
}

# keep the cards just above the wallpaper/desktop icons and below all other windows (DeskLayer does the work, instantly on Show desktop)
function Update-ZOrder {
    $h = [IntPtr[]]@($script:windows | ForEach-Object { $_.Tag.Handle })
    [DeskLayer]::SetCards($h)
    [void][DeskLayer]::Arrange()
}

# the Dynamic Island is its own small process (desk-island.ps1); it comes and goes with the widgets
function Start-Island { try { Start-DeskScript 'desk-island.ps1' } catch { Log-Error $_ } }
function Stop-Island { try { $h = [Threading.EventWaitHandle]::OpenExisting('DeskIsland.Stop'); [void]$h.Set(); $h.Dispose() } catch { } }
foreach ($d in $defs) { if (Test-Enabled $d.Name) { Show-Widget $d } }
Update-Wants
Start-Worker
[DeskLayer]::Start((Join-Path $DataDir 'desk-layer.log'))
Update-ZOrder
$script:keepFresh = @('BigClock', 'Network', 'Pomodoro')      # these keep going while an app covers the desktop
[DeskLayer]::add_Uncovered([Action]{
    try { $script:sync.Paused = $false; foreach ($d in $defs) { if ($d.Window -and $script:keepFresh -notcontains $d.Name) { try { & $d.Update } catch { Log-Error $_ } } } } catch { Log-Error $_ }
})
$script:lastWa = [Windows.SystemParameters]::WorkArea
$script:tick = 0
$script:dashClipVer = -1
$timer = New-Object Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromSeconds(1)
$timer.Add_Tick({
    try {
        $script:tick++
        $covered = [DeskLayer]::Covered -and -not $script:popup
        $script:sync.Paused = $covered
        foreach ($d in $defs) {
            if (-not $d.Window -or ($script:tick % $d.Every -ne 0)) { continue }
            if ($covered -and $script:keepFresh -notcontains $d.Name) { continue }
            try { & $d.Update } catch { Log-Error $_ }
        }
        if ($script:tick % 2 -eq 0) {
            Update-ZOrder
            $wa = [Windows.SystemParameters]::WorkArea
            if ($wa -ne $script:lastWa) { $script:lastWa = $wa; foreach ($w in $script:windows) { Place-Window $w } }
        }
        if ($dashEvt.WaitOne(0)) { [void]$dashEvt.Reset(); Show-Dashboard 'Overview' }
        if ($script:dash -and $script:dashPages.Clipboard -and $script:dashPages.Clipboard.Visibility -eq 'Visible' -and $script:dashClipVer -ne $script:clipVer) { $script:dashClipVer = $script:clipVer; Refresh-DashClipboard }
        if ($stopEvt.WaitOne(0)) { $app.Shutdown() }
    } catch { Log-Error $_ }
})
$timer.Start()
if (Get-Command Start-JarvisLink -ErrorAction SilentlyContinue) { Start-JarvisLink $app }    # Jarvis can light up the card it is talking about
if ($Dashboard) { Show-Dashboard 'Overview' }
if (($script:cfg.Island -eq $true) -or ($script:theme -eq 'Minimal' -and $script:cfg.Island -ne $false)) { Start-Island }
[void]$app.Run()
Stop-Island
[DeskLayer]::Stop()
$timer.Stop(); Stop-Worker; $mutex.ReleaseMutex()
