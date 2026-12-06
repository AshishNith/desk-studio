# Desk Dock: a floating, Mac-style Dock for Windows (original code).
#   - pinned apps + running apps, a dot under every running app, hover magnification, bounce on launch
#   - click: open the app, or jump to its window (click again to cycle through its windows)
#   - right-click an icon: new window / close / keep in Dock / move left or right / quit Dock
#   - drag an .exe or a shortcut onto the Dock to pin it
#   - Downloads and Recycle Bin at the end; hides itself while a full-screen app or game is in front
# Normal user program: no admin, no network, no registry writes. It only writes dock.json (your pinned apps)
# and desk-dock.log (errors) next to this script. It does not replace or change the Windows taskbar; if you want
# only the Dock, set the taskbar to auto-hide yourself (Settings > Personalization > Taskbar > Taskbar behaviors).
#
#   desk-dock.ps1                  start (a second launch does nothing)
#   desk-dock.ps1 -Stop            close the running Dock
#   desk-dock.ps1 -ResetDock       forget the pinned apps and rebuild the default set, then start
#   desk-dock.ps1 -Snapshot -SnapshotPath preview-dock.png    draw a preview image and exit
param([switch]$Stop, [switch]$Snapshot, [string]$SnapshotPath, [switch]$ResetDock)
$ErrorActionPreference = 'Stop'

if ($Stop) {
    try { $h = [Threading.EventWaitHandle]::OpenExisting('DeskDock.Stop'); [void]$h.Set(); 'Stop signal sent.' }
    catch { 'The Dock is not running.' }
    return
}

. (Join-Path $PSScriptRoot 'native.ps1')          # app and data folders, shared start-up helpers
Set-DeskPriority
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
Add-Type -TypeDefinition @"
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;

[ComImport, Guid("bcc18b79-ba16-442f-80c4-8a59c30c463b"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IShellItemImageFactory { [PreserveSig] int GetImage(SIZE size, int flags, out IntPtr phbm); }
[StructLayout(LayoutKind.Sequential)] struct SIZE { public int cx, cy; }

public class WinInfo { public long H; public uint Pid; public string Exe; public string Title; public string Cls; }

public static class DK {
    delegate bool EP(IntPtr h, IntPtr l);
    [DllImport("user32.dll")] static extern bool EnumWindows(EP p, IntPtr l);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll")] static extern int GetWindowTextLength(IntPtr h);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll")] static extern IntPtr GetWindow(IntPtr h, uint cmd);
    [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr h, int i);
    [DllImport("user32.dll")] public static extern int SetWindowLong(IntPtr h, int i, int v);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr FindWindowEx(IntPtr p, IntPtr a, string c, string t);
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr h, int cmd);
    [DllImport("user32.dll")] static extern bool PostMessage(IntPtr h, uint msg, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint f);
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] static extern IntPtr MonitorFromWindow(IntPtr h, uint flags);
    [DllImport("user32.dll")] static extern bool GetMonitorInfo(IntPtr m, ref MONITORINFO mi);
    [DllImport("dwmapi.dll")] static extern int DwmGetWindowAttribute(IntPtr h, int attr, out int v, int size);
    [DllImport("kernel32.dll")] static extern IntPtr OpenProcess(uint acc, bool inh, uint pid);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern bool QueryFullProcessImageName(IntPtr h, uint flags, StringBuilder s, ref uint size);
    [DllImport("gdi32.dll")] public static extern bool DeleteObject(IntPtr o);
    [DllImport("shell32.dll", CharSet = CharSet.Unicode, PreserveSig = false)]
    static extern void SHCreateItemFromParsingName(string path, IntPtr pbc, ref Guid riid, [MarshalAs(UnmanagedType.Interface)] out IShellItemImageFactory ppv);
    struct RECT { public int L, T, R, B; }
    struct MONITORINFO { public int cb; public RECT mon; public RECT work; public uint flags; }

    static Dictionary<uint, string> exeCache = new Dictionary<uint, string>();
    static string ExeOf(uint pid) {
        string s;
        if (exeCache.TryGetValue(pid, out s)) return s;
        s = null;
        IntPtr p = OpenProcess(0x1000, false, pid);
        if (p != IntPtr.Zero) {
            StringBuilder sb = new StringBuilder(1024); uint n = 1024;
            if (QueryFullProcessImageName(p, 0, sb, ref n)) s = sb.ToString();
            CloseHandle(p);
        }
        if (exeCache.Count > 500) exeCache.Clear();
        exeCache[pid] = s;
        return s;
    }

    // visible, uncloaked, un-owned top-level windows that would show up in Alt+Tab, newest (top of z-order) first
    public static List<WinInfo> Windows(uint selfPid) {
        List<WinInfo> res = new List<WinInfo>();
        EnumWindows(delegate (IntPtr h, IntPtr l) {
            if (!IsWindowVisible(h)) return true;
            if (GetWindowTextLength(h) == 0) return true;
            int ex = GetWindowLong(h, -20);
            if ((ex & 0x80) != 0 && (ex & 0x40000) == 0) return true;      // tool window that is not an app window
            if (GetWindow(h, 4) != IntPtr.Zero) return true;               // has an owner
            int cloaked = 0; DwmGetWindowAttribute(h, 14, out cloaked, 4);
            if (cloaked != 0) return true;
            StringBuilder c = new StringBuilder(80); GetClassName(h, c, 80);
            string cls = c.ToString();
            if (cls == "Progman" || cls == "WorkerW" || cls == "Shell_TrayWnd" || cls == "Shell_SecondaryTrayWnd") return true;
            IntPtr target = h;
            if (cls == "ApplicationFrameWindow") {
                IntPtr core = FindWindowEx(h, IntPtr.Zero, "Windows.UI.Core.CoreWindow", null);
                if (core != IntPtr.Zero) target = core;
            }
            uint pid; GetWindowThreadProcessId(target, out pid);
            if (pid == selfPid) return true;
            string exe = ExeOf(pid);
            if (exe == null) return true;
            StringBuilder t = new StringBuilder(256); GetWindowText(h, t, 256);
            WinInfo w = new WinInfo(); w.H = h.ToInt64(); w.Pid = pid; w.Exe = exe; w.Title = t.ToString(); w.Cls = cls;
            res.Add(w);
            return true;
        }, IntPtr.Zero);
        return res;
    }
    public static long Foreground() { return GetForegroundWindow().ToInt64(); }
    public static void Activate(long h) {
        IntPtr w = new IntPtr(h);
        if (IsIconic(w)) ShowWindow(w, 9);
        SetForegroundWindow(w);
    }
    public static void Close(long h) { PostMessage(new IntPtr(h), 0x10, IntPtr.Zero, IntPtr.Zero); }

    // true when the window in front covers a whole monitor (a game, a full-screen video)
    public static bool FullscreenForeground() {
        IntPtr h = GetForegroundWindow(); if (h == IntPtr.Zero) return false;
        StringBuilder c = new StringBuilder(80); GetClassName(h, c, 80);
        string cls = c.ToString();
        if (cls == "Progman" || cls == "WorkerW" || cls == "Shell_TrayWnd") return false;
        if ((GetWindowLong(h, -16) & 0x00C00000) != 0) return false;       // has a title bar/border (even maximized): not full-screen
        RECT r; if (!GetWindowRect(h, out r)) return false;
        IntPtr m = MonitorFromWindow(h, 2);
        MONITORINFO mi = new MONITORINFO(); mi.cb = Marshal.SizeOf(typeof(MONITORINFO));
        if (!GetMonitorInfo(m, ref mi)) return false;
        return r.L <= mi.mon.L && r.T <= mi.mon.T && r.R >= mi.mon.R && r.B >= mi.mon.B;
    }

    // ---- frosted glass behind the pill: Windows' own blur-behind on a plain (non-layered) window, cut to a rounded shape
    [StructLayout(LayoutKind.Sequential)] struct AccentPolicy { public int State; public int Flags; public int Color; public int Anim; }
    [StructLayout(LayoutKind.Sequential)] struct WcaData { public int Attr; public IntPtr Data; public int Size; }
    [DllImport("user32.dll")] static extern int SetWindowCompositionAttribute(IntPtr h, ref WcaData d);
    [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr h, int attr, ref int v, int size);
    [DllImport("gdi32.dll")] static extern IntPtr CreateRoundRectRgn(int l, int t, int r, int b, int w, int h);
    [DllImport("user32.dll")] static extern int SetWindowRgn(IntPtr h, IntPtr rgn, bool redraw);
    public static void Blur(IntPtr h) {
        AccentPolicy a = new AccentPolicy(); a.State = 3; a.Flags = 0; a.Color = 0; a.Anim = 0;      // ACCENT_ENABLE_BLURBEHIND
        int sz = Marshal.SizeOf(typeof(AccentPolicy)); IntPtr p = Marshal.AllocHGlobal(sz); Marshal.StructureToPtr(a, p, false);
        WcaData d = new WcaData(); d.Attr = 19; d.Data = p; d.Size = sz;
        SetWindowCompositionAttribute(h, ref d); Marshal.FreeHGlobal(p);
        int none = unchecked((int)0xFFFFFFFE); DwmSetWindowAttribute(h, 34, ref none, 4);
        int noRound = 1; DwmSetWindowAttribute(h, 33, ref noRound, 4);
    }
    public static void RoundShape(IntPtr h, int w, int hh, int radius) {
        SetWindowRgn(h, CreateRoundRectRgn(0, 0, w + 1, hh + 1, radius * 2, radius * 2), true);
    }

    // icon of a file, folder, shell: path or app (HBITMAP with alpha); IntPtr.Zero when it fails
    public static IntPtr Icon(string path, int size) {
        try {
            Guid g = new Guid("bcc18b79-ba16-442f-80c4-8a59c30c463b");
            IShellItemImageFactory f;
            SHCreateItemFromParsingName(path, IntPtr.Zero, ref g, out f);
            SIZE s; s.cx = size; s.cy = size; IntPtr hbm;
            int hr = f.GetImage(s, 0x4, out hbm);          // SIIGBF_ICONONLY
            Marshal.ReleaseComObject(f);
            return hr == 0 ? hbm : IntPtr.Zero;
        } catch { return IntPtr.Zero; }
    }
}
"@

# ---------------------------------------------------------------- look + layout numbers (WPF units)
$base = 40.0       # icon size
$gap = 11.0        # space between icons
$padX = 14.0       # pill padding left/right
$dotH = 9.0        # room under an icon for the running dot
$padTop = 9.0
$mag = 1.7         # biggest magnification
$sigma = 58.0      # how wide the magnification spreads
$pillH = $base + $dotH + $padTop
$headroom = $base * ($mag - 1) + 38     # room above the pill for magnified icons and the label
function New-Brush([string]$hex) { $b = New-Object Windows.Media.SolidColorBrush ([Windows.Media.ColorConverter]::ConvertFromString($hex)); $b.Freeze(); $b }
function New-Grad([string[]]$colors, [double[]]$offsets, [double]$x1, [double]$y1, [double]$x2, [double]$y2) {
    $g = New-Object Windows.Media.LinearGradientBrush
    $g.StartPoint = New-Object Windows.Point -ArgumentList $x1, $y1; $g.EndPoint = New-Object Windows.Point -ArgumentList $x2, $y2
    for ($i = 0; $i -lt $colors.Count; $i++) { [void]$g.GradientStops.Add((New-Object Windows.Media.GradientStop -ArgumentList ([Windows.Media.ColorConverter]::ConvertFromString($colors[$i])), $offsets[$i])) }
    $g.Freeze(); $g
}
# glass look shared with the widgets: navy translucent fill, cyan-blue edge, cyan running dots
$pillBrush = New-Grad @('#34FFFFFF', '#10FFFFFF', '#1C000000') @(0, 0.5, 1) 0 0 1 1
$edgeBrush = New-Grad @('#CCFFFFFF', '#30FFFFFF', '#88FFFFFF') @(0, 0.5, 1) 0 0 1 1
$dotBrush = New-Brush '#FF28BFFF'
$sepBrush = New-Brush '#44FFFFFF'; $labelBg = New-Brush '#D00E0F12'; $white = New-Brush '#FFFFFFFF'
$font = New-Object Windows.Media.FontFamily 'Segoe UI Variable Display, Segoe UI'

$dockFile = Join-Path $DataDir 'dock.json'
$logFile = Join-Path $DataDir 'desk-dock.log'
$script:errors = 0
function Log-Error($e) { if ($script:errors -lt 20) { $script:errors++; Add-Content -Path $logFile -Value ("{0:s} {1}" -f (Get-Date), $e) } }

# ---------------------------------------------------------------- pinned apps (dock.json)
function New-DockItem([string]$name, [string]$target, [string]$match, [string]$pkg, [string]$args_) {
    @{ Name = $name; Target = $target; Match = $match; Pkg = $pkg; Args = $args_; Special = $false; Open = $null }
}
function New-AppsFolderItem([string]$name, [string]$appId) {
    $match = ''; $pkg = ''
    if ($appId -match '^([^\\!]+)_[a-z0-9]{13}!') {
        $pkg = $Matches[1]
        if ($pkg -like 'windows.immersivecontrolpanel*') { $pkg = ''; $match = 'SystemSettings.exe' }
    } elseif ($appId -match '\.exe$') { $match = [IO.Path]::GetFileName($appId) }
    elseif ($name -eq 'Microsoft Edge') { $match = 'msedge.exe' }
    New-DockItem $name ('shell:AppsFolder\' + $appId) $match $pkg ''
}
function Get-DefaultPins {
    $pins = @()
    $pins += New-DockItem 'File Explorer' "$env:windir\explorer.exe" 'explorer.exe' '' ''
    $want = 'Microsoft Edge', 'Google Chrome', 'Claude', 'WhatsApp', 'Discord', 'Spotify', 'Visual Studio Code', 'Terminal', 'Windows Terminal', 'Notepad', 'Calculator', 'Settings'
    $apps = @()
    try { $apps = @(Get-StartApps) } catch { }
    foreach ($n in $want) {
        $a = $apps | Where-Object { $_.Name -eq $n } | Select-Object -First 1
        if ($a -and -not ($pins | Where-Object { $_.Target -like ('*' + $a.AppID) })) { $pins += New-AppsFolderItem $a.Name $a.AppID }
    }
    $pins
}
function Convert-Pin($o) {
    @{ Name = [string]$o.Name; Target = [string]$o.Target; Match = [string]$o.Match; Pkg = [string]$o.Pkg; Args = [string]$o.Args; Special = $false; Open = $null }
}
function Save-Dock {
    $list = @($script:pins | ForEach-Object { [ordered]@{ Name = $_.Name; Target = $_.Target; Match = $_.Match; Pkg = $_.Pkg; Args = $_.Args } })
    ([ordered]@{ Items = $list } | ConvertTo-Json -Depth 4) | Set-Content -Path $dockFile -Encoding UTF8
}
if ($ResetDock -and (Test-Path $dockFile)) { Remove-Item $dockFile }
$script:pins = @()
if (Test-Path $dockFile) {
    try { $script:pins = @((Get-Content $dockFile -Raw | ConvertFrom-Json).Items | ForEach-Object { Convert-Pin $_ }) } catch { $script:pins = @() }
}
if ($script:pins.Count -eq 0) { $script:pins = @(Get-DefaultPins); if (-not $Snapshot) { Save-Dock } }

$script:specials = @(
    @{ Name = 'Downloads'; Target = "$env:USERPROFILE\Downloads"; Match = ''; Pkg = ''; Args = ''; Special = $true; Open = "$env:USERPROFILE\Downloads" },
    @{ Name = 'Recycle Bin'; Target = '::{645FF040-5081-101B-9F08-00AA002F954E}'; Match = ''; Pkg = ''; Args = ''; Special = $true; Open = 'shell:RecycleBinFolder' }
)

# ---------------------------------------------------------------- icons
$script:iconCache = @{}
# The icon the Windows taskbar itself shows for a Store/packaged app: the flat "unplated" image from the app's own package
# (the shell's generic icon call returns the colored Start-menu tile instead).
function Get-UnplatedIcon([string]$pkg) {
    try {
        $p = Get-AppxPackage -Name $pkg | Select-Object -First 1
        if (-not $p) { return $null }
        [xml]$mf = Get-Content (Join-Path $p.InstallLocation 'AppxManifest.xml') -Raw
        $logo = @($mf.Package.Applications.Application)[0].VisualElements.Square44x44Logo
        $dir = Split-Path (Join-Path $p.InstallLocation $logo)
        $stem = [IO.Path]::GetFileNameWithoutExtension($logo)
        foreach ($size in 256, 96, 64, 48) {
            $f = Join-Path $dir ("${stem}.targetsize-${size}_altform-unplated.png")
            if (Test-Path $f) { return $f }
        }
    } catch { }
    $null
}
function Get-IconSource($item) {
    $key = $item.Target
    if ($script:iconCache.ContainsKey($key)) { return $script:iconCache[$key] }
    $src = $null
    if ($item.Pkg) {
        $png = Get-UnplatedIcon $item.Pkg
        if ($png) {
            try {
                $bi = New-Object Windows.Media.Imaging.BitmapImage
                $bi.BeginInit(); $bi.UriSource = New-Object Uri -ArgumentList $png; $bi.CacheOption = 'OnLoad'; $bi.EndInit(); $bi.Freeze()
                $src = $bi
            } catch { $src = $null }
        }
        if ($src) { $script:iconCache[$key] = $src; return $src }
    }
    $tries = @($item.Target, ('shell:' + $item.Target))
    foreach ($t in $tries) {
        $hb = [DK]::Icon($t, 128)
        if ($hb -ne [IntPtr]::Zero) {
            $src = [Windows.Interop.Imaging]::CreateBitmapSourceFromHBitmap($hb, [IntPtr]::Zero, [Windows.Int32Rect]::Empty, [Windows.Media.Imaging.BitmapSizeOptions]::FromEmptyOptions())
            $src.Freeze(); [void][DK]::DeleteObject($hb); break
        }
    }
    $script:iconCache[$key] = $src
    $src
}

# ---------------------------------------------------------------- what to show (pins + running apps + specials)
function Test-Match($it, [string]$exe) {
    if ($it.Pkg) { return ($exe -like ('*\WindowsApps\' + $it.Pkg + '_*')) }
    if ($it.Match) { return ([IO.Path]::GetFileName($exe) -ieq $it.Match) }
    $false
}
$hostExes = 'textinputhost.exe', 'searchhost.exe', 'startmenuexperiencehost.exe', 'shellexperiencehost.exe', 'lockapp.exe', 'applicationframehost.exe', 'widgets.exe', 'systemsettingsbroker.exe'
$script:descCache = @{}
function Get-AppName([string]$exe) {
    if ($script:descCache.ContainsKey($exe)) { return $script:descCache[$exe] }
    $n = ''
    try { $n = (Get-Item $exe).VersionInfo.FileDescription } catch { }
    if (-not $n) { $n = [IO.Path]::GetFileNameWithoutExtension($exe) }
    $script:descCache[$exe] = $n
    $n
}
function Get-Display {
    $wins = @()
    if (-not $Snapshot -or $true) { try { $wins = @([DK]::Windows([uint32]$PID)) } catch { $wins = @() } }
    $wins = @($wins | Where-Object {
        $leaf = [IO.Path]::GetFileName($_.Exe).ToLower()
        ($hostExes -notcontains $leaf) -and ($leaf -ne 'explorer.exe' -or $_.Cls -eq 'CabinetWClass')
    })
    $claimed = @{}
    $out = @()
    foreach ($p in $script:pins) {
        $mine = @($wins | Where-Object { Test-Match $p $_.Exe })
        foreach ($m in $mine) { $claimed[$m.H] = $true }
        $out += @{ Kind = 'app'; Item = $p; Pin = $p; Running = ($mine.Count -gt 0); Hwnds = @($mine | ForEach-Object { $_.H }) }
    }
    $extras = @{}
    foreach ($w in $wins) {
        if ($claimed.ContainsKey($w.H)) { continue }
        $k = $w.Exe.ToLower()
        if (-not $extras.ContainsKey($k)) {
            $extras[$k] = @{ Kind = 'app'; Item = (New-DockItem (Get-AppName $w.Exe) $w.Exe ([IO.Path]::GetFileName($w.Exe)) '' ''); Pin = $null; Running = $true; Hwnds = @() }
            $out += $extras[$k]
        }
        $extras[$k].Hwnds += $w.H
    }
    $out += @{ Kind = 'sep'; Item = $null; Pin = $null; Running = $false; Hwnds = @() }
    foreach ($s in $script:specials) { $out += @{ Kind = 'special'; Item = $s; Pin = $null; Running = $false; Hwnds = @() } }
    foreach ($d in $out) { $d.Key = $d.Kind + ':' + $(if ($d.Item) { $d.Item.Target } else { '' }) + ':' + $d.Running }
    $out
}

# ---------------------------------------------------------------- drawing
$script:canvas = New-Object Windows.Controls.Canvas
$script:cw = 100.0; $script:ch = $headroom + $pillH
$script:disp = @(); $script:cur = @(); $script:tgt = @(); $script:hot = -1; $script:sig = ''
$script:pill = $null; $script:label = $null; $script:labelText = $null

function Build-Ui {
    $cv = $script:canvas; $cv.Children.Clear()
    $nat = 0.0
    foreach ($d in $script:disp) { $nat += $(if ($d.Kind -eq 'sep') { 12.0 } else { $base + $gap }) }
    $script:cw = $nat + 2 * $padX + 2 * ($base * ($mag - 1)) + 40
    $script:ch = $headroom + $pillH
    $cv.Width = $script:cw; $cv.Height = $script:ch
    $pill = New-Object Windows.Controls.Border
    $pill.Height = $pillH; $pill.Background = $pillBrush; $pill.BorderBrush = $edgeBrush
    $pill.BorderThickness = New-Object Windows.Thickness -ArgumentList 1
    $pill.CornerRadius = New-Object Windows.CornerRadius -ArgumentList 20
    [Windows.Controls.Canvas]::SetTop($pill, $script:ch - $pillH)
    [void]$cv.Children.Add($pill); $script:pill = $pill
    $i = 0
    foreach ($d in $script:disp) {
        if ($d.Kind -eq 'sep') {
            $r = New-Object Windows.Shapes.Rectangle; $r.Width = 1; $r.Height = $base * 0.8; $r.Fill = $sepBrush; $r.IsHitTestVisible = $false
            [Windows.Controls.Canvas]::SetTop($r, $script:ch - $dotH - $base * 0.9)
            [void]$cv.Children.Add($r); $d.Rect = $r
        } else {
            $img = New-Object Windows.Controls.Image
            [Windows.Media.RenderOptions]::SetBitmapScalingMode($img, 'HighQuality')
            $src = Get-IconSource $d.Item
            if ($src) { $img.Source = $src }
            $img.Width = $base; $img.Height = $base; $img.Tag = $i
            $img.RenderTransform = New-Object Windows.Media.TranslateTransform
            [void]$cv.Children.Add($img); $d.Img = $img
            $dot = New-Object Windows.Shapes.Ellipse; $dot.Width = 4; $dot.Height = 4; $dot.Fill = $dotBrush; $dot.IsHitTestVisible = $false
            $dot.Visibility = $(if ($d.Running) { 'Visible' } else { 'Collapsed' })
            [Windows.Controls.Canvas]::SetTop($dot, $script:ch - 8)
            [void]$cv.Children.Add($dot); $d.Dot = $dot
        }
        $i++
    }
    $lab = New-Object Windows.Controls.Border; $lab.Background = $labelBg; $lab.BorderBrush = $edgeBrush
    $lab.BorderThickness = New-Object Windows.Thickness -ArgumentList 1
    $lab.CornerRadius = New-Object Windows.CornerRadius -ArgumentList 8; $lab.Padding = New-Object Windows.Thickness -ArgumentList 10, 4, 10, 4
    $lab.Visibility = 'Collapsed'; $lab.IsHitTestVisible = $false
    $lt = New-Object Windows.Controls.TextBlock; $lt.Foreground = $white; $lt.FontSize = 13; $lt.FontFamily = $font
    $lab.Child = $lt; [void]$cv.Children.Add($lab); $script:label = $lab; $script:labelText = $lt
    $n = $script:disp.Count
    $script:cur = @(1.0) * $n; $script:tgt = @(1.0) * $n; $script:hot = -1
    Layout-Dock
}
function Layout-Dock {
    $n = $script:disp.Count; if ($n -eq 0) { return }
    $total = 0.0
    for ($i = 0; $i -lt $n; $i++) { $total += $(if ($script:disp[$i].Kind -eq 'sep') { 12.0 } else { $base * $script:cur[$i] + $gap }) }
    $inner = $total - $gap
    $x0 = ($script:cw - $inner) / 2
    [Windows.Controls.Canvas]::SetLeft($script:pill, $x0 - $padX)
    $script:pill.Width = $inner + 2 * $padX
    $x = $x0
    for ($i = 0; $i -lt $n; $i++) {
        $d = $script:disp[$i]
        if ($d.Kind -eq 'sep') { [Windows.Controls.Canvas]::SetLeft($d.Rect, $x + 5.5); $x += 12; continue }
        $size = $base * $script:cur[$i]
        $d.Img.Width = $size; $d.Img.Height = $size
        [Windows.Controls.Canvas]::SetLeft($d.Img, $x); [Windows.Controls.Canvas]::SetTop($d.Img, $script:ch - $dotH - $size)
        [Windows.Controls.Canvas]::SetLeft($d.Dot, $x + $size / 2 - 2)
        $d.CenterX = $x + $size / 2; $d.TopY = $script:ch - $dotH - $size
        $x += $size + $gap
    }
    if ($script:hot -ge 0 -and $script:hot -lt $n -and $script:disp[$script:hot].Kind -ne 'sep') {
        $d = $script:disp[$script:hot]
        $script:labelText.Text = $d.Item.Name
        $script:label.Visibility = 'Visible'
        $script:label.Measure((New-Object Windows.Size -ArgumentList ([double]::PositiveInfinity), ([double]::PositiveInfinity)))
        $lw = $script:label.DesiredSize.Width; $lh = $script:label.DesiredSize.Height
        [Windows.Controls.Canvas]::SetLeft($script:label, [Math]::Max(0, [Math]::Min($script:cw - $lw, $d.CenterX - $lw / 2)))
        [Windows.Controls.Canvas]::SetTop($script:label, [Math]::Max(0, $d.TopY - $lh - 6))
    } else { $script:label.Visibility = 'Collapsed' }
    Update-Glass
}
function Set-Hover([double]$mx) {
    $n = $script:disp.Count
    $nat = 0.0
    foreach ($d in $script:disp) { $nat += $(if ($d.Kind -eq 'sep') { 12.0 } else { $base + $gap }) }
    $x = ($script:cw - ($nat - $gap)) / 2
    $best = -1; $bestDist = 1e9
    for ($i = 0; $i -lt $n; $i++) {
        $d = $script:disp[$i]
        if ($d.Kind -eq 'sep') { $script:tgt[$i] = 1.0; $x += 12; continue }
        $dist = $mx - ($x + $base / 2)
        $script:tgt[$i] = 1.0 + ($mag - 1.0) * [Math]::Exp(-($dist * $dist) / (2 * $sigma * $sigma))
        if ([Math]::Abs($dist) -lt $bestDist) { $bestDist = [Math]::Abs($dist); $best = $i }
        $x += $base + $gap
    }
    $script:hot = $(if ($bestDist -lt ($base * 0.9)) { $best } else { -1 })
}
function Clear-Hover { for ($i = 0; $i -lt $script:tgt.Count; $i++) { $script:tgt[$i] = 1.0 }; $script:hot = -1 }
function Refresh-Dock {
    $disp = @(Get-Display)
    $sig = ($disp | ForEach-Object { $_.Key }) -join '|'
    if ($sig -eq $script:sig) {
        # same icons: just keep the window lists current for click handling
        for ($i = 0; $i -lt $disp.Count; $i++) { $script:disp[$i].Hwnds = $disp[$i].Hwnds }
        return $false
    }
    $script:sig = $sig; $script:disp = $disp
    Build-Ui
    $true
}

# ---------------------------------------------------------------- snapshot (preview image, no window)
if ($Snapshot) {
    if (-not $SnapshotPath) { $SnapshotPath = Join-Path $PSScriptRoot 'preview-dock.png' }
    [void](Refresh-Dock)
    # demo: the 4th app is hovered; the first two show as running
    $k = 0; foreach ($d in $script:disp) { if ($d.Kind -eq 'app') { $d.Dot.Visibility = $(if ($k -lt 2) { 'Visible' } else { $d.Dot.Visibility }); $k++ } }
    $demo = [Math]::Min(3, $script:disp.Count - 1)
    $nat = 0.0; $cx = 0.0
    foreach ($d in $script:disp) { $nat += $(if ($d.Kind -eq 'sep') { 12.0 } else { $base + $gap }) }
    $x = ($script:cw - ($nat - $gap)) / 2
    for ($i = 0; $i -lt $demo; $i++) { $x += $(if ($script:disp[$i].Kind -eq 'sep') { 12.0 } else { $base + $gap }) }
    Set-Hover ($x + $base / 2)
    for ($i = 0; $i -lt $script:cur.Count; $i++) { $script:cur[$i] = $script:tgt[$i] }
    Layout-Dock
    $cw = [int][Math]::Ceiling($script:cw); $chh = [int][Math]::Ceiling($script:ch) + 60
    $root = New-Object Windows.Controls.Canvas; $root.Width = $cw; $root.Height = $chh
    $bg = New-Object Windows.Media.LinearGradientBrush
    $bg.StartPoint = New-Object Windows.Point -ArgumentList 0, 0; $bg.EndPoint = New-Object Windows.Point -ArgumentList 1, 1
    [void]$bg.GradientStops.Add((New-Object Windows.Media.GradientStop -ArgumentList ([Windows.Media.ColorConverter]::ConvertFromString('#FF3A4A7C')), 0))
    [void]$bg.GradientStops.Add((New-Object Windows.Media.GradientStop -ArgumentList ([Windows.Media.ColorConverter]::ConvertFromString('#FF8A5A9E')), 1))
    $root.Background = $bg
    [Windows.Controls.Canvas]::SetTop($script:canvas, 40)
    [void]$root.Children.Add($script:canvas)
    $root.Measure((New-Object Windows.Size -ArgumentList $cw, $chh)); $root.Arrange((New-Object Windows.Rect -ArgumentList 0, 0, $cw, $chh)); $root.UpdateLayout()
    $rtb = New-Object Windows.Media.Imaging.RenderTargetBitmap -ArgumentList ($cw * 2), ($chh * 2), 192, 192, ([Windows.Media.PixelFormats]::Pbgra32)
    $rtb.Render($root)
    $enc = New-Object Windows.Media.Imaging.PngBitmapEncoder
    [void]$enc.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($rtb))
    $fs = [IO.File]::Create($SnapshotPath); $enc.Save($fs); $fs.Close()
    "Preview written to $SnapshotPath  ($($script:disp.Count) entries)"
    return
}

# ---------------------------------------------------------------- run
$mutex = New-Object Threading.Mutex -ArgumentList $false, 'DeskDock.Single'
if (-not $mutex.WaitOne(0)) { 'The Dock is already running.'; return }
$stopEvt = New-Object Threading.EventWaitHandle -ArgumentList $false, ([Threading.EventResetMode]::ManualReset), 'DeskDock.Stop'
$app = New-Object Windows.Application
$app.ShutdownMode = 'OnExplicitShutdown'

# where each icon sits at rest, written for the window animations (desk-motion.ps1) so windows fly into their own Dock icon
$script:layoutText = ''
function Write-DockLayout {
    try {
        $items = @(); $nat = 0.0
        foreach ($d in $script:disp) { $nat += $(if ($d.Kind -eq 'sep') { 12.0 } else { $base + $gap }) }
        $x = ($script:cw - ($nat - $gap)) / 2
        foreach ($d in $script:disp) {
            if ($d.Kind -eq 'sep') { $x += 12; continue }
            $items += [ordered]@{ Name = $d.Item.Name; Match = [string]$d.Item.Match; Pkg = [string]$d.Item.Pkg; CX = [Math]::Round($script:win.Left + $x + $base / 2, 1); TopY = [Math]::Round($script:win.Top + $script:ch - $dotH - $base, 1) }
            $x += $base + $gap
        }
        $o = [ordered]@{ ScreenW = [Windows.SystemParameters]::PrimaryScreenWidth; DockCX = [Math]::Round($script:win.Left + $script:cw / 2, 1); DockTopY = [Math]::Round($script:win.Top + $script:ch - $pillH, 1); Items = $items }
        $text = $o | ConvertTo-Json -Depth 4 -Compress
        if ($text -ne $script:layoutText) { $script:layoutText = $text; Set-Content -Path (Join-Path $DataDir 'dock-layout.json') -Value $text -Encoding UTF8 }
    } catch { Log-Error $_ }
}
$script:glassHwnd = [IntPtr]::Zero; $script:glassW = -1; $script:glassH = -1; $script:dpiScale = 1.0
# the frosted-glass pill sits in its own window just below the icon window and follows the pill as it widens
function Update-Glass {
    if ($script:glassHwnd -eq [IntPtr]::Zero -or $script:disp.Count -eq 0) { return }
    $total = 0.0
    for ($i = 0; $i -lt $script:disp.Count; $i++) { $total += $(if ($script:disp[$i].Kind -eq 'sep') { 12.0 } else { $base * $script:cur[$i] + $gap }) }
    $sc = $script:dpiScale                                                                        # WPF units -> real screen pixels (125% -> 1.25)
    $pw = [int][Math]::Round(($total - $gap + 2 * $padX) * $sc); $ph = [int][Math]::Round($pillH * $sc)
    $px = [int][Math]::Round(($script:win.Left + ($script:cw - ($total - $gap)) / 2 - $padX) * $sc)
    $py = [int][Math]::Round(($script:win.Top + $script:ch - $pillH) * $sc)
    [void][DK]::SetWindowPos($script:glassHwnd, $script:iconHwnd, $px, $py, $pw, $ph, 0x10)      # no activate; directly below the icon window
    if ($pw -ne $script:glassW -or $ph -ne $script:glassH) { $script:glassW = $pw; $script:glassH = $ph; [DK]::RoundShape($script:glassHwnd, $pw, $ph, [int][Math]::Round(20 * $sc)) }
}
function Place-Window {
    $wa = [Windows.SystemParameters]::WorkArea
    $script:win.Left = $wa.Left + ($wa.Width - $script:cw) / 2
    $script:win.Top = $wa.Bottom - $script:ch - 6
    Write-DockLayout
    Update-Glass
}
function Start-Item($d) {
    $it = $d.Item
    try {
        if ($it.Special) { Start-Process -FilePath "$env:windir\explorer.exe" -ArgumentList $it.Open }
        elseif ($it.Target -like 'shell:*') { Start-Process -FilePath "$env:windir\explorer.exe" -ArgumentList $it.Target }
        elseif ($it.Args) { Start-Process -FilePath $it.Target -ArgumentList $it.Args }
        else { Start-Process -FilePath $it.Target }
    } catch { Log-Error $_ }
}
function Bounce($d) {
    if (-not $d.Img) { return }
    $a = New-Object Windows.Media.Animation.DoubleAnimation
    $a.From = 0; $a.To = -16
    $a.Duration = New-Object Windows.Duration -ArgumentList ([TimeSpan]::FromMilliseconds(220))
    $a.AutoReverse = $true
    $a.RepeatBehavior = New-Object Windows.Media.Animation.RepeatBehavior -ArgumentList 3.0
    $d.Img.RenderTransform.BeginAnimation([Windows.Media.TranslateTransform]::YProperty, $a)
}
function Click-Item($d) {
    if ($d.Hwnds.Count -gt 0) {
        $fg = [DK]::Foreground(); $idx = [Array]::IndexOf(@($d.Hwnds), [long]$fg)
        $next = $(if ($idx -ge 0) { $d.Hwnds[($idx + 1) % $d.Hwnds.Count] } else { $d.Hwnds[0] })
        [DK]::Activate([long]$next)
    } else { Bounce $d; Start-Item $d }
}
function Add-Pin($item) {
    if ($script:pins | Where-Object { $_.Target -eq $item.Target }) { return }
    $script:pins += $item; Save-Dock; $script:sig = ''; [void](Refresh-Dock); Place-Window
}
function Add-Path([string]$f) {
    try {
        if ($f -like '*.lnk') {
            $l = (New-Object -ComObject WScript.Shell).CreateShortcut($f)
            if (-not $l.TargetPath) { return }
            $name = [IO.Path]::GetFileNameWithoutExtension($f)
            Add-Pin (New-DockItem $name $l.TargetPath ([IO.Path]::GetFileName($l.TargetPath)) '' $l.Arguments)
        } elseif ($f -like '*.exe') {
            Add-Pin (New-DockItem (Get-AppName $f) $f ([IO.Path]::GetFileName($f)) '' '')
        }
    } catch { Log-Error $_ }
}
function Move-Pin($pin, [int]$dir) {
    $i = -1; for ($k = 0; $k -lt $script:pins.Count; $k++) { if ([object]::ReferenceEquals($script:pins[$k], $pin)) { $i = $k } }
    $j = $i + $dir
    if ($i -lt 0 -or $j -lt 0 -or $j -ge $script:pins.Count) { return }
    $t = $script:pins[$i]; $script:pins[$i] = $script:pins[$j]; $script:pins[$j] = $t
    Save-Dock; $script:sig = ''; [void](Refresh-Dock); Place-Window
}
function Invoke-Action($tag) {
    $d = $tag.Item
    switch ($tag.Action) {
        'open'   { Bounce $d; Start-Item $d }
        'close'  { foreach ($h in $d.Hwnds) { [DK]::Close([long]$h) } }
        'pin'    { Add-Pin (New-DockItem $d.Item.Name $d.Item.Target $d.Item.Match $d.Item.Pkg $d.Item.Args) }
        'unpin'  { $script:pins = @($script:pins | Where-Object { -not [object]::ReferenceEquals($_, $d.Pin) }); Save-Dock; $script:sig = ''; [void](Refresh-Dock); Place-Window }
        'left'   { Move-Pin $d.Pin -1 }
        'right'  { Move-Pin $d.Pin 1 }
        'quit'   { $app.Shutdown() }
    }
}
function Show-Menu($d, $target) {
    $m = New-Object Windows.Controls.ContextMenu
    $add = {
        param([string]$text, [string]$action)
        $mi = New-Object Windows.Controls.MenuItem; $mi.Header = $text; $mi.Tag = @{ Action = $action; Item = $d }
        $mi.Add_Click({ param($s, $e) try { Invoke-Action $s.Tag } catch { Log-Error $_ } })
        [void]$m.Items.Add($mi)
    }
    if ($d.Kind -eq 'special') { & $add 'Open' 'open' }
    else {
        & $add 'Open new window' 'open'
        if ($d.Running) { & $add 'Close' 'close' }
        [void]$m.Items.Add((New-Object Windows.Controls.Separator))
        if ($d.Pin) { & $add 'Remove from Dock' 'unpin'; & $add 'Move left' 'left'; & $add 'Move right' 'right' }
        else { & $add 'Keep in Dock' 'pin' }
    }
    [void]$m.Items.Add((New-Object Windows.Controls.Separator))
    & $add 'Quit Dock' 'quit'
    $m.PlacementTarget = $target; $m.Placement = 'Top'; $m.IsOpen = $true
}

# the window
$w = New-Object Windows.Window
$script:win = $w
$w.WindowStyle = 'None'; $w.AllowsTransparency = $true; $w.Background = [Windows.Media.Brushes]::Transparent
$w.ShowInTaskbar = $false; $w.ResizeMode = 'NoResize'; $w.SizeToContent = 'WidthAndHeight'
$w.ShowActivated = $false; $w.Topmost = $true; $w.Title = 'DeskDock'; $w.AllowDrop = $true
$w.Content = $script:canvas

$anim = New-Object Windows.Threading.DispatcherTimer
$anim.Interval = [TimeSpan]::FromMilliseconds(16)
$anim.Add_Tick({
    $moving = $false
    for ($i = 0; $i -lt $script:cur.Count; $i++) {
        $diff = $script:tgt[$i] - $script:cur[$i]
        if ([Math]::Abs($diff) -gt 0.003) { $script:cur[$i] += $diff * 0.35; $moving = $true } else { $script:cur[$i] = $script:tgt[$i] }
    }
    Layout-Dock
    if (-not $moving) { $anim.Stop() }
})
$w.Add_MouseMove({ param($s, $e) $p = $e.GetPosition($script:canvas); Set-Hover $p.X; $anim.Start() })
$w.Add_MouseLeave({ Clear-Hover; $anim.Start() })
$w.Add_MouseLeftButtonUp({ param($s, $e)
    $src = $e.OriginalSource
    if ($src -is [Windows.Controls.Image] -and $null -ne $src.Tag) { try { Click-Item $script:disp[[int]$src.Tag] } catch { Log-Error $_ } }
})
$w.Add_MouseRightButtonUp({ param($s, $e)
    $src = $e.OriginalSource
    if ($src -is [Windows.Controls.Image] -and $null -ne $src.Tag) { try { Show-Menu $script:disp[[int]$src.Tag] $src } catch { Log-Error $_ } }
})
$w.Add_DragOver({ param($s, $e) $e.Effects = 'Copy'; $e.Handled = $true })
$w.Add_Drop({ param($s, $e)
    if ($e.Data.GetDataPresent([Windows.DataFormats]::FileDrop)) { foreach ($f in $e.Data.GetData([Windows.DataFormats]::FileDrop)) { Add-Path $f } }
})

[void](Refresh-Dock)
# the glass window: a plain (non-layered) window so Windows can blur the wallpaper behind it
$gw = New-Object Windows.Window
$gw.WindowStyle = 'None'; $gw.AllowsTransparency = $false; $gw.Background = [Windows.Media.Brushes]::Transparent
$gchrome = New-Object System.Windows.Shell.WindowChrome
$gchrome.GlassFrameThickness = New-Object Windows.Thickness -ArgumentList -1; $gchrome.CaptionHeight = 0
$gchrome.ResizeBorderThickness = New-Object Windows.Thickness -ArgumentList 0; $gchrome.UseAeroCaptionButtons = $false
[System.Windows.Shell.WindowChrome]::SetWindowChrome($gw, $gchrome)
$gw.ShowInTaskbar = $false; $gw.ResizeMode = 'NoResize'; $gw.ShowActivated = $false; $gw.Topmost = $true; $gw.Title = 'DeskDockGlass'
$gw.Width = 100; $gw.Height = 60; $gw.Left = -10000; $gw.Top = -10000
$tint = New-Object Windows.Controls.Border; $tint.Background = New-Brush '#2E14161B'; $gw.Content = $tint      # light smoke over the blur: reads as clear glass on white pages too, still smoky on dark ones
$gw.Show()
$ghwnd = (New-Object Windows.Interop.WindowInteropHelper -ArgumentList $gw).Handle
$gex = [DK]::GetWindowLong($ghwnd, -20)
[void][DK]::SetWindowLong($ghwnd, -20, ($gex -bor 0x80 -bor 0x08000000 -bor 0x20))   # tool window, never takes focus, clicks pass through
[Windows.Interop.HwndSource]::FromHwnd($ghwnd).CompositionTarget.BackgroundColor = [Windows.Media.Colors]::Transparent
[DK]::Blur($ghwnd)
$script:glassHwnd = $ghwnd

$w.Left = -10000; $w.Top = -10000
$w.Show()
$hwnd = (New-Object Windows.Interop.WindowInteropHelper -ArgumentList $w).Handle
$script:iconHwnd = $hwnd
$script:dpiScale = [Windows.Media.VisualTreeHelper]::GetDpi($w).DpiScaleX
$ex = [DK]::GetWindowLong($hwnd, -20)
[void][DK]::SetWindowLong($hwnd, -20, ($ex -bor 0x80 -bor 0x08000000))   # tool window (no Alt+Tab entry) + never takes focus
Place-Window

$script:lastWa = [Windows.SystemParameters]::WorkArea
$script:tick = 0
$timer = New-Object Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromMilliseconds(700)
$timer.Add_Tick({
    try {
        $script:tick++
        if ([DK]::FullscreenForeground()) { if ($w.IsVisible) { $w.Hide(); $gw.Hide() } }
        else {
            if (-not $w.IsVisible) { $w.Show(); $gw.Show(); Place-Window }
            if (Refresh-Dock) { Place-Window }
            if ($script:tick % 3 -eq 0) {
                [void][DK]::SetWindowPos($hwnd, [IntPtr](-1), 0, 0, 0, 0, 0x13)       # stay on top
                Update-Glass                                                          # and keep the glass directly beneath it
                $wa = [Windows.SystemParameters]::WorkArea
                if ($wa -ne $script:lastWa) { $script:lastWa = $wa; Place-Window }
            }
        }
        if ($stopEvt.WaitOne(0)) { $app.Shutdown() }
    } catch { Log-Error $_ }
})
$timer.Start()
[void]$app.Run()
$timer.Stop(); $anim.Stop()
try { $gw.Close() } catch { }
$mutex.ReleaseMutex()
