// Mac-style window animations for Windows (original code): genie on minimize and restore, pop-in when a window opens, zoom when it
// maximizes or un-maximizes. Windows cannot animate other programs' windows differently, so this works by taking a picture of the
// window, playing the animation on a click-through overlay, and hiding the real window for those few frames.
// Safety: every window it hides is recorded in a recovery file, put back by a watchdog, and put back on exit.
using System;
using System.Collections;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Web.Script.Serialization;
using System.Windows;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Media.Media3D;
using System.Windows.Threading;

// a textured grid that can be bent into a genie shape or placed as a plain rectangle (pixel coordinates)
public class GhostView : System.Windows.Controls.Viewport3D
{
    const int Cols = 24, Rows = 36;
    MeshGeometry3D mesh = new MeshGeometry3D();
    ImageBrush brush = new ImageBrush();
    public delegate Point Mapper(double u, double v);

    public GhostView(double w, double h)
    {
        Camera = new OrthographicCamera(new Point3D(w / 2, -h / 2, 10), new Vector3D(0, 0, -1), new Vector3D(0, 1, 0), w);
        DiffuseMaterial mat = new DiffuseMaterial(brush);
        GeometryModel3D gm = new GeometryModel3D(mesh, mat); gm.BackMaterial = mat;
        Model3DGroup g = new Model3DGroup(); g.Children.Add(gm); g.Children.Add(new AmbientLight(Colors.White));
        ModelVisual3D mv = new ModelVisual3D(); mv.Content = g; Children.Add(mv);
        PointCollection tc = new PointCollection(); Int32Collection ix = new Int32Collection();
        for (int r = 0; r <= Rows; r++) for (int c = 0; c <= Cols; c++) tc.Add(new Point((double)c / Cols, (double)r / Rows));
        for (int r = 0; r < Rows; r++) for (int c = 0; c < Cols; c++)
        {
            int a = r * (Cols + 1) + c, b = a + 1, d = a + Cols + 1, e = d + 1;
            ix.Add(a); ix.Add(d); ix.Add(b); ix.Add(b); ix.Add(d); ix.Add(e);
        }
        mesh.TextureCoordinates = tc; mesh.TriangleIndices = ix;
        Apply(delegate (double u, double v) { return new Point(0, 0); });
    }
    public void SetImage(BitmapSource s) { brush.ImageSource = s; }
    void Apply(Mapper m)
    {
        Point3DCollection pts = new Point3DCollection((Rows + 1) * (Cols + 1));
        for (int r = 0; r <= Rows; r++) for (int c = 0; c <= Cols; c++)
        {
            Point p = m((double)c / Cols, (double)r / Rows);
            pts.Add(new Point3D(p.X, -p.Y, 0));
        }
        mesh.Positions = pts;
    }
    static double Clamp01(double x) { return x < 0 ? 0 : (x > 1 ? 1 : x); }
    public static double Ease(double t)
    {
        t = Clamp01(t);
        return t < 0.5 ? 4 * t * t * t : 1 - Math.Pow(-2 * t + 2, 3) / 2;
    }
    // p = 0: the window as it is; p = 1: squeezed into the target point
    public void Genie(Rect win, Point target, double p)
    {
        double k = 0.45; bool down = target.Y >= win.Y + win.Height / 2; double cx0 = win.X + win.Width / 2;
        Apply(delegate (double u, double v)
        {
            double lead = down ? v : 1 - v;
            double e = Ease(p * (1 + k) - (1 - lead) * k);
            double y0 = win.Y + v * win.Height;
            double y = y0 + (target.Y - y0) * e;
            double w = win.Width + (22 - win.Width) * Math.Pow(e, 0.8);
            double cx = cx0 + (target.X - cx0) * e * e;
            return new Point(cx + (u - 0.5) * w, y);
        });
    }
    public void Quad(Rect r) { Apply(delegate (double u, double v) { return new Point(r.X + u * r.Width, r.Y + v * r.Height); }); }
}

public class MotionEngine
{
    public bool Minimize = true, Open = true, Maximize = true, AllowOwnWindows = false;
    public double Speed = 1.0;
    public bool Paused;
    public string DockFile, RecoveryFile;
    public int Played, EventCount;
    public StringBuilder Log = new StringBuilder();

    // ---------------------------------------------------------------- Win32
    delegate void WinEventProc(IntPtr hook, uint ev, IntPtr hwnd, int idObj, int idChild, uint thread, uint time);
    [DllImport("user32.dll")] static extern IntPtr SetWinEventHook(uint min, uint max, IntPtr mod, WinEventProc cb, uint pid, uint tid, uint flags);
    [DllImport("user32.dll")] static extern bool UnhookWinEvent(IntPtr h);
    [DllImport("user32.dll")] static extern bool IsWindow(IntPtr h);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll")] static extern bool IsZoomed(IntPtr h);
    [DllImport("user32.dll")] static extern int GetWindowLong(IntPtr h, int i);
    [DllImport("user32.dll")] static extern int SetWindowLong(IntPtr h, int i, int v);
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] static extern IntPtr GetWindow(IntPtr h, uint cmd);
    [DllImport("user32.dll")] static extern int GetWindowTextLength(IntPtr h);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr FindWindowEx(IntPtr p, IntPtr a, string c, string t);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr FindWindow(string c, string t);
    [DllImport("user32.dll")] static extern bool PrintWindow(IntPtr h, IntPtr dc, uint f);
    [DllImport("user32.dll")] static extern IntPtr GetDC(IntPtr h);
    [DllImport("user32.dll")] static extern int ReleaseDC(IntPtr h, IntPtr dc);
    [DllImport("user32.dll", SetLastError = true)] static extern bool SetLayeredWindowAttributes(IntPtr h, uint key, byte alpha, uint flags);
    [DllImport("user32.dll")] static extern bool GetLayeredWindowAttributes(IntPtr h, out uint key, out byte alpha, out uint flags);
    [DllImport("user32.dll")] static extern bool RedrawWindow(IntPtr h, IntPtr rect, IntPtr rgn, uint flags);
    [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint f);
    [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc p, IntPtr l);
    [DllImport("user32.dll")] static extern int GetSystemMetrics(int i);
    [DllImport("user32.dll")] static extern bool SystemParametersInfo(uint a, uint b, ref ANIMATIONINFO c, uint d);
    [DllImport("gdi32.dll")] static extern IntPtr CreateCompatibleDC(IntPtr dc);
    [DllImport("gdi32.dll")] static extern IntPtr CreateCompatibleBitmap(IntPtr dc, int w, int h);
    [DllImport("gdi32.dll")] static extern IntPtr SelectObject(IntPtr dc, IntPtr o);
    [DllImport("gdi32.dll")] static extern bool DeleteDC(IntPtr dc);
    [DllImport("gdi32.dll")] static extern bool DeleteObject(IntPtr o);
    [DllImport("dwmapi.dll")] static extern int DwmGetWindowAttribute(IntPtr h, int attr, out RECT r, int size);
    [DllImport("dwmapi.dll")] static extern int DwmGetWindowAttribute(IntPtr h, int attr, out int v, int size);
    [DllImport("kernel32.dll")] static extern IntPtr OpenProcess(uint acc, bool inh, uint pid);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern bool QueryFullProcessImageName(IntPtr h, uint f, StringBuilder s, ref uint n);
    delegate bool EnumProc(IntPtr h, IntPtr l);
    [StructLayout(LayoutKind.Sequential)] struct RECT { public int L, T, R, B; }
    [StructLayout(LayoutKind.Sequential)] struct ANIMATIONINFO { public uint cbSize; public int iMinAnimate; }

    // ---------------------------------------------------------------- state
    class HideInfo { public bool HadLayered, ForRestore; public byte OldAlpha; public DateTime Since; }
    class WinState { public bool Zoomed; public Rect Rect; }
    Dictionary<IntPtr, HideInfo> hidden = new Dictionary<IntPtr, HideInfo>();
    Dictionary<IntPtr, WinState> track = new Dictionary<IntPtr, WinState>();
    HashSet<IntPtr> seen = new HashSet<IntPtr>();
    IntPtr hookA, hookB, hookC, hookD, hookE;
    uint locationPid;
    IntPtr lastFront; DateTime lastShot; long unfreed;
    [StructLayout(LayoutKind.Sequential)] struct LASTINPUT { public uint cbSize; public uint dwTime; }
    [DllImport("user32.dll")] static extern bool GetLastInputInfo(ref LASTINPUT i);
    WinEventProc proc;
    DispatcherTimer watchdog;
    System.Windows.Window overlay; GhostView ghost;
    class Snap { public BitmapSource Bmp; public Rect Frame; public DateTime At; }
    Dictionary<IntPtr, Snap> cache = new Dictionary<IntPtr, Snap>();
    DispatcherTimer snapTimer;
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    int screenW, screenH, oldMinAnimate = 1;
    bool busy, started;
    uint ownPid;

    void Note(string s) { if (Log.Length < 4000) Log.AppendLine(DateTime.Now.ToString("HH:mm:ss.fff") + " " + s); }

    // ---------------------------------------------------------------- start / stop
    public void Start()
    {
        if (started) return;
        started = true; ownPid = (uint)Process.GetCurrentProcess().Id;
        screenW = GetSystemMetrics(0); screenH = GetSystemMetrics(1);
        Recover(RecoveryFile);
        // Windows' own minimize/maximize animation is switched off for this session while we run (not saved; restored on exit)
        ANIMATIONINFO ai = new ANIMATIONINFO(); ai.cbSize = (uint)Marshal.SizeOf(typeof(ANIMATIONINFO));
        if (SystemParametersInfo(0x48, ai.cbSize, ref ai, 0)) { oldMinAnimate = ai.iMinAnimate; ai.iMinAnimate = 0; SystemParametersInfo(0x49, ai.cbSize, ref ai, 2); }
        // overlay window: full screen, click-through, never takes focus
        overlay = new System.Windows.Window();
        overlay.WindowStyle = WindowStyle.None; overlay.AllowsTransparency = true; overlay.Background = Brushes.Transparent;
        overlay.ShowInTaskbar = false; overlay.ShowActivated = false; overlay.Topmost = true; overlay.ResizeMode = ResizeMode.NoResize;
        overlay.Title = "DeskMotionOverlay"; overlay.Left = 0; overlay.Top = 0; overlay.Width = 300; overlay.Height = 200;
        ghost = new GhostView(screenW, screenH);
        overlay.Content = ghost;
        overlay.Show();
        IntPtr oh = new WindowInteropHelper(overlay).Handle;
        SetWindowLong(oh, -20, GetWindowLong(oh, -20) | 0x80 | 0x08000000 | 0x20);
        SetWindowPos(oh, new IntPtr(-1), 0, 0, screenW, screenH, 0x0010);
        overlay.Hide();
        // seed the list of windows we know about, then listen
        EnumWindows(delegate (IntPtr h, IntPtr l) { if (Eligible(h)) { seen.Add(h); track[h] = NewState(h); } return true; }, IntPtr.Zero);
        proc = OnEvent;
        hookA = SetWinEventHook(0x16, 0x17, IntPtr.Zero, proc, 0, 0, 0);        // minimize start / end
        hookB = SetWinEventHook(0x8002, 0x8002, IntPtr.Zero, proc, 0, 0, 0);    // object shown
        WatchLocation(GetForegroundWindow());                                   // location changed: only for the app in front
        hookE = SetWinEventHook(0x3, 0x3, IntPtr.Zero, proc, 0, 0, 0);          // another window came to the front
        hookD = SetWinEventHook(0x8001, 0x8001, IntPtr.Zero, proc, 0, 0, 0);    // object destroyed
        watchdog = new DispatcherTimer(); watchdog.Interval = TimeSpan.FromMilliseconds(500);
        watchdog.Tick += delegate { Watchdog(); };
        watchdog.Start();
        snapTimer = new DispatcherTimer(); snapTimer.Interval = TimeSpan.FromMilliseconds(500);
        snapTimer.Tick += delegate { try { Snapshot(); } catch (Exception) { } };
        snapTimer.Start();
        Note("started " + screenW + "x" + screenH + "; hooks " + hookA.ToInt64() + "/" + hookB.ToInt64() + "/" + hookC.ToInt64() + "/" + hookD.ToInt64() + "; windows known " + seen.Count);
    }
    public void Stop()
    {
        if (!started) return;
        started = false;
        if (hookA != IntPtr.Zero) UnhookWinEvent(hookA);
        if (hookB != IntPtr.Zero) UnhookWinEvent(hookB);
        if (hookC != IntPtr.Zero) UnhookWinEvent(hookC);
        if (hookD != IntPtr.Zero) UnhookWinEvent(hookD);
        if (hookE != IntPtr.Zero) UnhookWinEvent(hookE);
        if (watchdog != null) watchdog.Stop();
        if (snapTimer != null) snapTimer.Stop();
        foreach (IntPtr h in new List<IntPtr>(hidden.Keys)) ShowAlpha(h);
        try { overlay.Close(); } catch (Exception) { }
        ANIMATIONINFO ai = new ANIMATIONINFO(); ai.cbSize = (uint)Marshal.SizeOf(typeof(ANIMATIONINFO)); ai.iMinAnimate = oldMinAnimate;
        SystemParametersInfo(0x49, ai.cbSize, ref ai, 2);
    }

    // ---------------------------------------------------------------- hiding a window for the length of its animation
    bool HideAlpha(IntPtr h, bool forRestore)
    {
        if (hidden.ContainsKey(h)) { hidden[h].ForRestore = hidden[h].ForRestore || forRestore; return true; }
        int ex = GetWindowLong(h, -20); bool had = (ex & 0x80000) != 0; byte alpha = 255;
        if (had) { uint key, flags; if (!GetLayeredWindowAttributes(h, out key, out alpha, out flags)) return false; if ((flags & 2) == 0) alpha = 255; }
        else SetWindowLong(h, -20, ex | 0x80000);
        if (!SetLayeredWindowAttributes(h, 0, 0, 2)) { Note("hide failed, win32 error " + Marshal.GetLastWin32Error() + " had=" + had + " cls=" + Cls(h)); if (!had) SetWindowLong(h, -20, ex); return false; }
        HideInfo i = new HideInfo(); i.HadLayered = had; i.OldAlpha = alpha; i.ForRestore = forRestore; i.Since = DateTime.Now;
        hidden[h] = i; SaveRecovery();
        return true;
    }
    void ShowAlpha(IntPtr h)
    {
        HideInfo i;
        if (!hidden.TryGetValue(h, out i)) return;
        hidden.Remove(h);
        if (IsWindow(h))
        {
            SetLayeredWindowAttributes(h, 0, i.OldAlpha, 2);
            if (!i.HadLayered)
            {
                SetWindowLong(h, -20, GetWindowLong(h, -20) & ~0x80000);
                RedrawWindow(h, IntPtr.Zero, IntPtr.Zero, 0x0001 | 0x0004 | 0x0080 | 0x0100 | 0x0400);
            }
        }
        SaveRecovery();
    }
    void SaveRecovery()
    {
        if (RecoveryFile == null) return;
        try
        {
            if (hidden.Count == 0) { if (File.Exists(RecoveryFile)) File.Delete(RecoveryFile); return; }
            StringBuilder sb = new StringBuilder();
            foreach (KeyValuePair<IntPtr, HideInfo> kv in hidden) sb.AppendLine(kv.Key.ToInt64() + "," + (kv.Value.HadLayered ? 1 : 0) + "," + kv.Value.OldAlpha);
            File.WriteAllText(RecoveryFile, sb.ToString());
        }
        catch (Exception) { }
    }
    // puts back any window a previous run left hidden (crash, kill)
    public static int Recover(string file)
    {
        int n = 0;
        if (file == null || !File.Exists(file)) return 0;
        try
        {
            foreach (string line in File.ReadAllLines(file))
            {
                string[] p = line.Split(',');
                if (p.Length < 3) continue;
                IntPtr h = new IntPtr(long.Parse(p[0]));
                if (!IsWindow(h)) continue;
                SetLayeredWindowAttributes(h, 0, byte.Parse(p[2]), 2);
                if (p[1] == "0") { SetWindowLong(h, -20, GetWindowLong(h, -20) & ~0x80000); RedrawWindow(h, IntPtr.Zero, IntPtr.Zero, 0x0001 | 0x0004 | 0x0080 | 0x0100 | 0x0400); }
                n++;
            }
            File.Delete(file);
        }
        catch (Exception) { }
        return n;
    }
    void Watchdog()
    {
        foreach (IntPtr h in new List<IntPtr>(hidden.Keys))
        {
            HideInfo i = hidden[h];
            if (!IsWindow(h)) { hidden.Remove(h); SaveRecovery(); continue; }
            if (!i.ForRestore && (DateTime.Now - i.Since).TotalSeconds > 2.5) { ShowAlpha(h); Note("watchdog showed a window"); }
            if (i.ForRestore && !IsIconic(h) && !busy) { ShowAlpha(h); Note("watchdog released a restored window"); }
        }
    }

    // ---------------------------------------------------------------- which windows take part
    static string Cls(IntPtr h) { StringBuilder s = new StringBuilder(80); GetClassName(h, s, 80); return s.ToString(); }
    static readonly string[] Skip = { "Progman", "WorkerW", "Shell_TrayWnd", "Shell_SecondaryTrayWnd", "#32768", "tooltips_class32", "TaskListThumbnailWnd",
        "XamlExplorerHostIslandWindow", "TopLevelWindowForOverflowXamlIsland", "NotifyIconOverflowWindow", "Windows.UI.Core.CoreWindow",
        "ForegroundStaging", "MultitaskingViewFrame", "Shell_InputSwitchTopLevelWindow", "ApplicationManager_DesktopShellWindow", "TaskSwitcherWnd" };
    bool Eligible(IntPtr h)
    {
        if (h == IntPtr.Zero || !IsWindow(h)) return false;
        int style = GetWindowLong(h, -16), ex = GetWindowLong(h, -20);
        if ((style & 0x40000000) != 0) return false;                                  // child window
        if ((style & 0x00C00000) == 0 && (style & 0x00040000) == 0) return false;     // needs a title bar or a sizing frame
        if ((ex & 0x80) != 0 && (ex & 0x40000) == 0) return false;                    // tool window
        if (GetWindow(h, 4) != IntPtr.Zero) return false;                             // owned window (dialog)
        if (GetWindowTextLength(h) == 0) return false;
        string cls = Cls(h);
        foreach (string s in Skip) if (cls == s) return false;
        uint pid; GetWindowThreadProcessId(h, out pid);
        if (pid == ownPid && !AllowOwnWindows) return false;
        StringBuilder t = new StringBuilder(40); GetWindowText(h, t, 40);
        if (t.ToString().StartsWith("Desk")) return false;                            // our own widgets, Dock and wallpaper
        int cloaked = 0; DwmGetWindowAttribute(h, 14, out cloaked, 4);
        if (cloaked != 0) return false;
        RECT r; if (!GetWindowRect(h, out r)) return false;
        if (!IsIconic(h) && (r.R - r.L < 160 || r.B - r.T < 100)) return false;
        return true;
    }
    WinState NewState(IntPtr h)
    {
        WinState s = new WinState(); s.Zoomed = IsZoomed(h); RECT r; GetWindowRect(h, out r);
        s.Rect = new Rect(r.L, r.T, r.R - r.L, r.B - r.T); return s;
    }

    // ---------------------------------------------------------------- events
    void OnEvent(IntPtr hook, uint ev, IntPtr hwnd, int idObj, int idChild, uint thread, uint time)
    {
        EventCount++; if (EventCount < 25) Note("event " + ev.ToString("X") + " obj " + idObj + " cls " + Cls(hwnd));
        if (idObj != 0 || idChild != 0) return;
        try
        {
            switch (ev)
            {
                case 0x3: WatchLocation(hwnd); break;
                case 0x16: OnMinimizeStart(hwnd); break;
                case 0x17: OnMinimizeEnd(hwnd); break;
                case 0x8002: OnShow(hwnd); break;
                case 0x800B: OnLocation(hwnd); break;
                case 0x8001: seen.Remove(hwnd); track.Remove(hwnd); cache.Remove(hwnd); break;
            }
        }
        catch (Exception ex) { Note("error " + ev.ToString("X") + ": " + ex.Message); busy = false; }
    }
    // Windows reports every mouse movement as a "location changed" event, so listen only to the program in front (for maximize)
    void WatchLocation(IntPtr front)
    {
        if (front == IntPtr.Zero) return;
        uint pid; GetWindowThreadProcessId(front, out pid);
        if (pid == 0 || pid == locationPid) return;
        if (hookC != IntPtr.Zero) UnhookWinEvent(hookC);
        hookC = SetWinEventHook(0x800B, 0x800B, IntPtr.Zero, proc, pid, 0, 0);
        locationPid = pid;
    }
    // keeps a picture of the window you are working in, so it can be animated the moment you minimize it. A picture costs a
    // full redraw of that app, so: one shortly after a window comes to the front, then one every few seconds while you are active.
    void Snapshot()
    {
        if (!started || Paused || busy || !Minimize) return;
        IntPtr fg = GetForegroundWindow();
        if (fg == IntPtr.Zero || IsIconic(fg) || !IsWindowVisible(fg) || hidden.ContainsKey(fg) || !Eligible(fg)) { lastFront = IntPtr.Zero; return; }
        if (fg != lastFront) { lastFront = fg; lastShot = DateTime.MinValue; return; }          // let it settle for one tick
        Snap had; bool known = cache.TryGetValue(fg, out had);
        if (known && (DateTime.Now - lastShot).TotalSeconds < 5)
        {
            RECT now; if (!GetWindowRect(fg, out now)) return;
            if (Math.Abs(had.Frame.Width - (now.R - now.L)) < 40 && Math.Abs(had.Frame.Height - (now.B - now.T)) < 40) return;
        }
        LASTINPUT li = new LASTINPUT(); li.cbSize = 8;
        if (known && GetLastInputInfo(ref li) && unchecked((uint)Environment.TickCount - li.dwTime) > 20000) return;      // nobody at the PC
        lastShot = DateTime.Now;
        Rect frame; BitmapSource b = Capture(fg, out frame);
        if (b == null || !OnPrimary(frame)) return;
        Snap s = new Snap(); s.Bmp = b; s.Frame = frame; s.At = DateTime.Now; cache[fg] = s;
        while (cache.Count > 3)
        {
            IntPtr oldest = IntPtr.Zero; DateTime t = DateTime.MaxValue;
            foreach (KeyValuePair<IntPtr, Snap> kv in cache) if (kv.Value.At < t) { t = kv.Value.At; oldest = kv.Key; }
            cache.Remove(oldest);
        }
        // the pictures live outside .NET's own memory count, so it would not clean up old ones by itself
        unfreed += (long)(frame.Width * frame.Height * 8);
        if (unfreed > 40000000) { unfreed = 0; GC.Collect(); GC.WaitForPendingFinalizers(); GC.Collect(); }
    }
    void OnMinimizeStart(IntPtr h)
    {
        if (!Eligible(h)) { Note("min: not eligible " + Cls(h)); return; }
        seen.Add(h);
        if (!Minimize || Paused || busy) { Note("min: skipped min=" + Minimize + " paused=" + Paused + " busy=" + busy); return; }
        // Windows has already minimized the window by the time we hear about it, so use the picture taken while it was in front
        Snap snap;
        if (!cache.TryGetValue(h, out snap) || (DateTime.Now - snap.At).TotalSeconds > 45) { Note("min: no recent picture of " + Cls(h)); return; }
        Rect frame = snap.Frame; BitmapSource bmp = snap.Bmp;
        Point target = FindTarget(h);
        HideAlpha(h, true);                                    // best effort: keeps it invisible until its restore animation
        ShowOverlay(bmp);
        Note("minimize " + Cls(h));
        Run(430 * Speed, delegate (double p) { ghost.Genie(frame, target, p); }, delegate { HideOverlay(); });
    }
    void OnMinimizeEnd(IntPtr h)
    {
        if (!Minimize || Paused || busy || !Eligible(h)) { ShowAlpha(h); return; }
        if (!hidden.ContainsKey(h) && !HideAlpha(h, true)) { Note("restore: this window cannot be hidden, skipping its animation"); return; }
        Rect frame; BitmapSource bmp = Capture(h, out frame);
        if (bmp == null || !OnPrimary(frame)) { ShowAlpha(h); return; }
        Point target = FindTarget(h);
        ShowOverlay(bmp);
        Note("restore " + Cls(h));
        Run(430 * Speed, delegate (double p) { ghost.Genie(frame, target, 1 - p); }, delegate { ShowAlpha(h); HideOverlay(); });
        track[h] = NewState(h);
    }
    void OnShow(IntPtr h)
    {
        if (seen.Contains(h)) return;
        if (!Eligible(h) || IsIconic(h)) return;
        seen.Add(h); track[h] = NewState(h);
        if (!Open || Paused || busy || IsZoomed(h)) return;
        if (!HideAlpha(h, false)) return;
        DispatcherTimer d = new DispatcherTimer(); d.Interval = TimeSpan.FromMilliseconds(90);
        d.Tick += delegate
        {
            d.Stop();
            try
            {
                Rect frame; BitmapSource bmp = Capture(h, out frame);
                if (bmp == null || busy || !OnPrimary(frame)) { ShowAlpha(h); return; }
                ShowOverlay(bmp);
                Note("open " + Cls(h));
                Point c = new Point(frame.X + frame.Width / 2, frame.Y + frame.Height / 2);
                Run(230 * Speed, delegate (double p)
                {
                    double e = GhostView.Ease(p), s = 0.9 + 0.1 * e;
                    ghost.Quad(new Rect(c.X - frame.Width * s / 2, c.Y - frame.Height * s / 2, frame.Width * s, frame.Height * s));
                    overlay.Opacity = e;
                }, delegate { ShowAlpha(h); HideOverlay(); });
            }
            catch (Exception ex) { ShowAlpha(h); Note("open error " + ex.Message); }
        };
        d.Start();
    }
    void OnLocation(IntPtr h)
    {
        WinState st;
        if (!track.TryGetValue(h, out st) || IsIconic(h)) return;
        bool z = IsZoomed(h); RECT r; GetWindowRect(h, out r);
        Rect now = new Rect(r.L, r.T, r.R - r.L, r.B - r.T);
        if (z != st.Zoomed)
        {
            Rect from = st.Rect; st.Zoomed = z; st.Rect = now;
            if (!Maximize || Paused || busy || !OnPrimary(now) || !HideAlpha(h, false)) return;
            Rect frame; BitmapSource bmp = Capture(h, out frame);
            if (bmp == null) { ShowAlpha(h); return; }
            ShowOverlay(bmp);
            Note((z ? "maximize " : "unmaximize ") + Cls(h));
            Run(260 * Speed, delegate (double p)
            {
                double e = GhostView.Ease(p);
                ghost.Quad(new Rect(from.X + (frame.X - from.X) * e, from.Y + (frame.Y - from.Y) * e, from.Width + (frame.Width - from.Width) * e, from.Height + (frame.Height - from.Height) * e));
            }, delegate { ShowAlpha(h); HideOverlay(); });
        }
        else st.Rect = now;
    }
    bool OnPrimary(Rect r) { return r.Left > -50 && r.Top > -50 && r.Right < screenW + 50 && r.Bottom < screenH + 50 && r.Width > 10 && r.Height > 10; }

    // ---------------------------------------------------------------- overlay + animation loop
    void ShowOverlay(BitmapSource bmp)
    {
        ghost.SetImage(bmp); overlay.Opacity = 1;
        ghost.Quad(new Rect(0, 0, 1, 1));
        overlay.Show();
        IntPtr oh = new WindowInteropHelper(overlay).Handle;
        SetWindowPos(oh, new IntPtr(-1), 0, 0, screenW, screenH, 0x0010 | 0x0040);
    }
    void HideOverlay() { overlay.Hide(); Played++; }
    void Run(double ms, Action<double> frame, Action done)
    {
        busy = true; Stopwatch sw = Stopwatch.StartNew();
        DispatcherTimer t = new DispatcherTimer(DispatcherPriority.Render); t.Interval = TimeSpan.FromMilliseconds(8);
        t.Tick += delegate
        {
            try
            {
                double p = sw.Elapsed.TotalMilliseconds / ms;
                if (p >= 1) { t.Stop(); frame(1); done(); busy = false; }
                else frame(p);
            }
            catch (Exception ex) { t.Stop(); busy = false; try { done(); } catch (Exception) { } Note("animation error " + ex.Message); }
        };
        t.Start();
    }

    // ---------------------------------------------------------------- picture of a window
    BitmapSource Capture(IntPtr h, out Rect frame)
    {
        frame = Rect.Empty;
        RECT wr; if (!GetWindowRect(h, out wr)) return null;
        RECT fb; if (DwmGetWindowAttribute(h, 9, out fb, Marshal.SizeOf(typeof(RECT))) != 0) fb = wr;
        int w = wr.R - wr.L, hh = wr.B - wr.T;
        if (w <= 0 || hh <= 0 || w > 8000 || hh > 8000) return null;
        IntPtr sdc = GetDC(IntPtr.Zero), mdc = CreateCompatibleDC(sdc), bm = CreateCompatibleBitmap(sdc, w, hh);
        IntPtr old = SelectObject(mdc, bm);
        bool ok = PrintWindow(h, mdc, 2);
        SelectObject(mdc, old); DeleteDC(mdc); ReleaseDC(IntPtr.Zero, sdc);
        BitmapSource res = null;
        if (ok)
        {
            BitmapSource src = Imaging.CreateBitmapSourceFromHBitmap(bm, IntPtr.Zero, Int32Rect.Empty, BitmapSizeOptions.FromEmptyOptions());
            FormatConvertedBitmap opaque = new FormatConvertedBitmap(src, PixelFormats.Bgr32, null, 0);
            int ox = fb.L - wr.L, oy = fb.T - wr.T, fw = fb.R - fb.L, fh = fb.B - fb.T;
            if (ox >= 0 && oy >= 0 && fw > 0 && fh > 0 && ox + fw <= w && oy + fh <= hh && (ox != 0 || oy != 0 || fw != w || fh != hh))
            { CroppedBitmap c = new CroppedBitmap(opaque, new Int32Rect(ox, oy, fw, fh)); c.Freeze(); res = c; frame = new Rect(fb.L, fb.T, fw, fh); }
            else { opaque.Freeze(); res = opaque; frame = new Rect(wr.L, wr.T, w, hh); }
        }
        DeleteObject(bm);
        return res;
    }

    // ---------------------------------------------------------------- where the window flies to (its Dock icon)
    static string ExeOf(IntPtr h)
    {
        IntPtr target = h;
        if (Cls(h) == "ApplicationFrameWindow") { IntPtr core = FindWindowEx(h, IntPtr.Zero, "Windows.UI.Core.CoreWindow", null); if (core != IntPtr.Zero) target = core; }
        uint pid; GetWindowThreadProcessId(target, out pid);
        IntPtr p = OpenProcess(0x1000, false, pid); if (p == IntPtr.Zero) return "";
        StringBuilder sb = new StringBuilder(1024); uint n = 1024; string s = "";
        if (QueryFullProcessImageName(p, 0, sb, ref n)) s = sb.ToString();
        CloseHandle(p); return s;
    }
    Point FindTarget(IntPtr h)
    {
        Point fallback = new Point(screenW / 2.0, screenH - 30);
        try
        {
            if (DockFile == null || !File.Exists(DockFile) || FindWindow(null, "DeskDock") == IntPtr.Zero) return fallback;
            JavaScriptSerializer js = new JavaScriptSerializer();
            Dictionary<string, object> d = js.Deserialize<Dictionary<string, object>>(File.ReadAllText(DockFile));
            double sw = Convert.ToDouble(d["ScreenW"]), scale = screenW / sw;
            Point best = new Point(Convert.ToDouble(d["DockCX"]) * scale, Convert.ToDouble(d["DockTopY"]) * scale + 10);
            string exe = ExeOf(h), file = Path.GetFileName(exe);
            foreach (object o in (ArrayList)d["Items"])
            {
                Dictionary<string, object> it = (Dictionary<string, object>)o;
                string pkg = Convert.ToString(it["Pkg"]), match = Convert.ToString(it["Match"]);
                bool hit = (pkg.Length > 0 && exe.IndexOf("\\WindowsApps\\" + pkg + "_", StringComparison.OrdinalIgnoreCase) >= 0)
                        || (match.Length > 0 && string.Equals(file, match, StringComparison.OrdinalIgnoreCase));
                if (hit) return new Point(Convert.ToDouble(it["CX"]) * scale, Convert.ToDouble(it["TopY"]) * scale + 12);
            }
            return best;
        }
        catch (Exception) { return fallback; }
    }

    // ---------------------------------------------------------------- a still strip of the genie, for checking the shape
    public static void PreviewGenie(string path)
    {
        DrawingVisual win = new DrawingVisual();
        using (DrawingContext dc = win.RenderOpen())
        {
            dc.DrawRoundedRectangle(new LinearGradientBrush(Color.FromRgb(250, 252, 255), Color.FromRgb(225, 232, 245), 90), null, new Rect(0, 0, 640, 420), 10, 10);
            dc.DrawRoundedRectangle(new SolidColorBrush(Color.FromRgb(43, 58, 103)), null, new Rect(0, 0, 640, 38), 10, 10);
            for (int i = 0; i < 3; i++) dc.DrawEllipse(new SolidColorBrush(Color.FromRgb((byte)(255 - i * 20), (byte)(95 + i * 60), 90)), null, new Point(20 + i * 22, 19), 6, 6);
            for (int i = 0; i < 8; i++) dc.DrawRoundedRectangle(new SolidColorBrush(Color.FromRgb(120, 140, 185)), null, new Rect(40, 70 + i * 34, 300 + (i * 37) % 200, 12), 6, 6);
            dc.DrawRoundedRectangle(new SolidColorBrush(Color.FromRgb(46, 160, 255)), null, new Rect(380, 250, 220, 130), 12, 12);
        }
        RenderTargetBitmap tex = new RenderTargetBitmap(640, 420, 96, 96, PixelFormats.Pbgra32); tex.Render(win); tex.Freeze();
        double[] ps = { 0, 0.18, 0.36, 0.54, 0.72, 0.9 };
        DrawingVisual sheet = new DrawingVisual();
        using (DrawingContext dc = sheet.RenderOpen())
        {
            dc.DrawRectangle(new SolidColorBrush(Color.FromRgb(12, 18, 44)), null, new Rect(0, 0, 1350, 760));
            for (int i = 0; i < ps.Length; i++)
            {
                GhostView gv = new GhostView(900, 700); gv.SetImage(tex);
                gv.Genie(new Rect(130, 40, 640, 420), new Point(540, 660), ps[i]);
                gv.Measure(new Size(900, 700)); gv.Arrange(new Rect(0, 0, 900, 700)); gv.UpdateLayout();
                RenderTargetBitmap rt = new RenderTargetBitmap(900, 700, 96, 96, PixelFormats.Pbgra32); rt.Render(gv);
                dc.DrawImage(rt, new Rect((i % 3) * 450, (i / 3) * 380, 450, 350));
            }
        }
        RenderTargetBitmap all = new RenderTargetBitmap(1350, 760, 96, 96, PixelFormats.Pbgra32); all.Render(sheet);
        PngBitmapEncoder enc = new PngBitmapEncoder(); enc.Frames.Add(BitmapFrame.Create(all));
        using (FileStream fs = File.Create(path)) enc.Save(fs);
    }
}
