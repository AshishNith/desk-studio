// Dynamic Island for the top of the Windows screen: now playing (art, controls, seek), volume, battery, network,
// clipboard and timer live activities, quick actions. Original code. Compiled by desk-island.ps1 with the C# 5 compiler
// that ships with Windows (no ?. and no string interpolation below).
// Event driven: Windows tells it when the song changes; the only polling is a light 120 ms tick for volume and window checks.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Net.NetworkInformation;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Media.Effects;
using System.Windows.Media.Imaging;
using System.Windows.Shapes;
using System.Windows.Threading;
using Windows.Foundation;
using Windows.Media.Control;
using Windows.Storage.Streams;
using Path = System.Windows.Shapes.Path;

// ---------------------------------------------------------------- Windows calls
internal static class Win
{
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
    [StructLayout(LayoutKind.Sequential)] struct MEM { public uint len; public uint load; public ulong a, b, c, d, e, f, g; }
    [StructLayout(LayoutKind.Sequential)] public struct PWR { public byte ac, flag, pct, saver; public uint life, full; }
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetClassName(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] public static extern bool IsZoomed(IntPtr h);
    [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr h, int i);
    [DllImport("user32.dll")] public static extern int SetWindowLong(IntPtr h, int i, int v);
    [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint f);
    [DllImport("user32.dll")] public static extern bool AddClipboardFormatListener(IntPtr h);
    [DllImport("user32.dll")] public static extern bool LockWorkStation();
    [DllImport("dwmapi.dll")] public static extern int DwmGetWindowAttribute(IntPtr h, int attr, out int v, int size);
    [DllImport("shell32.dll")] public static extern int SHQueryUserNotificationState(out int state);
    [DllImport("kernel32.dll")] static extern bool GetSystemTimes(out long idle, out long kernel, out long user);
    [DllImport("kernel32.dll")] static extern bool GlobalMemoryStatusEx(ref MEM m);
    [DllImport("kernel32.dll")] public static extern bool GetSystemPowerStatus(out PWR p);
    static long pi, pk, pu;
    public static int Cpu()
    {
        long i, k, u; if (!GetSystemTimes(out i, out k, out u)) return 0;
        long di = i - pi, tot = (k - pk) + (u - pu); pi = i; pk = k; pu = u;
        return tot > 0 ? (int)Math.Max(0, Math.Min(100, 100.0 * (tot - di) / tot)) : 0;
    }
    public static int Ram() { MEM m = new MEM(); m.len = (uint)Marshal.SizeOf(typeof(MEM)); return GlobalMemoryStatusEx(ref m) ? (int)m.load : 0; }
}

// ---------------------------------------------------------------- system volume (Core Audio)
[ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")] internal class IslandEnumerator { }
[ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
internal interface IIslandDevices { int EnumAudioEndpoints(int f, int m, out IntPtr d); int GetDefaultAudioEndpoint(int f, int r, out IIslandDevice dev); }
[ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
internal interface IIslandDevice { int Activate(ref Guid iid, int ctx, IntPtr p, [MarshalAs(UnmanagedType.IUnknown)] out object o); }
[ComImport, Guid("5CDF2C82-841E-4546-9722-0CF74078229A"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
internal interface IIslandVolume
{
    int _0(IntPtr n); int _1(IntPtr n); int _2(out uint c); int _3(float l, ref Guid g);
    int SetMasterVolumeLevelScalar(float l, ref Guid g); int _5(out float l); int GetMasterVolumeLevelScalar(out float l);
    int _7(uint ch, float l, ref Guid g); int _8(uint ch, float l, ref Guid g); int _9(uint ch, out float l); int _10(uint ch, out float l);
    int SetMute([MarshalAs(UnmanagedType.Bool)] bool m, ref Guid g); int GetMute([MarshalAs(UnmanagedType.Bool)] out bool m);
}
internal static class Vol
{
    static IIslandVolume cached; static int born;
    static IIslandVolume Get()
    {
        if (cached != null && unchecked(Environment.TickCount - born) < 3000) return cached;      // look again now and then: headphones plugged in
        IIslandDevices e = (IIslandDevices)new IslandEnumerator();
        IIslandDevice d; e.GetDefaultAudioEndpoint(0, 1, out d);
        Guid iid = new Guid("5CDF2C82-841E-4546-9722-0CF74078229A"); object o; d.Activate(ref iid, 23, IntPtr.Zero, out o);
        cached = (IIslandVolume)o; born = Environment.TickCount; return cached;
    }
    public static bool Read(out float level, out bool mute)
    {
        level = 0; mute = false;
        try { IIslandVolume v = Get(); v.GetMasterVolumeLevelScalar(out level); v.GetMute(out mute); return true; }
        catch { cached = null; return false; }
    }
    public static void Set(float x) { try { Guid g = Guid.Empty; Get().SetMasterVolumeLevelScalar(Math.Max(0, Math.Min(1, x)), ref g); } catch { cached = null; } }
    public static void Mute(bool m) { try { Guid g = Guid.Empty; Get().SetMute(m, ref g); } catch { cached = null; } }
}

// ---------------------------------------------------------------- volume per app (Core Audio sessions: local only, no admin rights)
// Windows keeps one "audio session" for every app that opens a sound stream. We read their names and volumes and set them,
// the same thing the Windows Volume Mixer does. Nothing is recorded; no sound data is ever read, only the volume numbers.
[ComImport, Guid("77AA99A0-1BD6-484F-8BC7-2C654C9A9B6F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
internal interface IIslandSessionManager
{
    [PreserveSig] int _0(); [PreserveSig] int _1();                                   // GetAudioSessionControl, GetSimpleAudioVolume (not used)
    [PreserveSig] int GetSessionEnumerator(out IIslandSessionList list);
}
[ComImport, Guid("E2F5BB11-0570-40CA-ACDD-3AA01277DEE8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
internal interface IIslandSessionList
{
    [PreserveSig] int GetCount(out int n);
    [PreserveSig] int GetSession(int i, [MarshalAs(UnmanagedType.IUnknown)] out object s);
}
[ComImport, Guid("BFB7FF88-7239-4FC9-8FA2-07C950BE9C6D"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
internal interface IIslandSession                                                      // IAudioSessionControl2
{
    [PreserveSig] int GetState(out int state);                                         // 0 idle, 1 playing, 2 expired
    [PreserveSig] int GetDisplayName([MarshalAs(UnmanagedType.LPWStr)] out string name);
    [PreserveSig] int _2(); [PreserveSig] int _3(); [PreserveSig] int _4(); [PreserveSig] int _5(); [PreserveSig] int _6();
    [PreserveSig] int _7(); [PreserveSig] int _8(); [PreserveSig] int _9(); [PreserveSig] int _10();
    [PreserveSig] int GetProcessId(out uint pid);
    [PreserveSig] int IsSystemSoundsSession();                                         // 0 = yes
}
[ComImport, Guid("87CE5498-68D6-44E5-9215-6DA47EF883D8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
internal interface IIslandAppVolume                                                    // ISimpleAudioVolume
{
    [PreserveSig] int SetMasterVolume(float level, ref Guid ctx); [PreserveSig] int GetMasterVolume(out float level);
    [PreserveSig] int SetMute([MarshalAs(UnmanagedType.Bool)] bool mute, ref Guid ctx); [PreserveSig] int GetMute([MarshalAs(UnmanagedType.Bool)] out bool mute);
}
public class MixApp
{
    public string Key = "", Name = ""; public float Level; public bool Mute, Active, IsSystem; public ImageSource Icon;
    internal List<IIslandAppVolume> Vols = new List<IIslandAppVolume>();               // one app can own several sessions (a browser): all move together
}
internal static class Mixer
{
    [DllImport("kernel32.dll")] static extern IntPtr OpenProcess(uint access, bool inherit, uint pid);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern bool QueryFullProcessImageName(IntPtr h, int flags, StringBuilder s, ref int n);
    public static uint OwnPid; public static int LastHr;
    const int HoldMs = 90000;                                                          // an app that went quiet stays listed for a minute and a half
    static readonly Dictionary<string, string> names = new Dictionary<string, string>();
    static readonly Dictionary<string, ImageSource> icons = new Dictionary<string, ImageSource>();
    static readonly Dictionary<string, int> seen = new Dictionary<string, int>();

    static void Rel(object o) { try { if (o != null) Marshal.FinalReleaseComObject(o); } catch { } }
    static string PathOf(uint pid)
    {
        IntPtr h = OpenProcess(0x1000, false, pid);                                    // PROCESS_QUERY_LIMITED_INFORMATION: works without admin rights
        if (h == IntPtr.Zero) return "";
        try { StringBuilder sb = new StringBuilder(520); int n = sb.Capacity; return QueryFullProcessImageName(h, 0, sb, ref n) ? sb.ToString() : ""; }
        finally { CloseHandle(h); }
    }
    static string NameOf(string key, string path, IIslandSession s, bool sys)
    {
        if (sys) return "System sounds";
        string n;
        if (names.TryGetValue(key, out n)) return n;
        n = "";
        try { if (path.Length > 0) n = FileVersionInfo.GetVersionInfo(path).FileDescription; } catch { }
        if (string.IsNullOrEmpty(n)) { try { string d; if (s.GetDisplayName(out d) == 0 && !string.IsNullOrEmpty(d) && d[0] != '@') n = d; } catch { } }
        if (string.IsNullOrEmpty(n) && path.Length > 0) n = System.IO.Path.GetFileNameWithoutExtension(path);
        if (string.IsNullOrEmpty(n)) n = "App";
        n = n.Trim(); if (n.Length > 0) n = char.ToUpperInvariant(n[0]) + n.Substring(1);
        names[key] = n; return n;
    }
    static ImageSource IconOf(string key, string path)
    {
        ImageSource img;
        if (icons.TryGetValue(key, out img)) return img;
        img = null;
        try
        {
            if (path.Length > 0)
                using (System.Drawing.Icon ic = System.Drawing.Icon.ExtractAssociatedIcon(path))
                {
                    BitmapSource bs = System.Windows.Interop.Imaging.CreateBitmapSourceFromHIcon(ic.Handle, Int32Rect.Empty, BitmapSizeOptions.FromWidthAndHeight(32, 32));
                    bs.Freeze(); img = bs;
                }
        }
        catch { img = null; }
        icons[key] = img; return img;
    }

    // the apps that make sound now (or did a moment ago), one entry per program
    public static List<MixApp> Read()
    {
        List<MixApp> result = new List<MixApp>();
        Dictionary<string, MixApp> by = new Dictionary<string, MixApp>();
        object enumObj = null, dev = null, mgr = null, list = null;
        try
        {
            IIslandDevices e = (IIslandDevices)new IslandEnumerator(); enumObj = e;
            IIslandDevice d; e.GetDefaultAudioEndpoint(0, 1, out d); dev = d;
            Guid iid = new Guid("77AA99A0-1BD6-484F-8BC7-2C654C9A9B6F"); object o; d.Activate(ref iid, 23, IntPtr.Zero, out o); mgr = o;
            IIslandSessionList l; if (((IIslandSessionManager)o).GetSessionEnumerator(out l) != 0 || l == null) return result; list = l;
            int n; l.GetCount(out n);
            int now = Environment.TickCount;
            for (int i = 0; i < n; i++)
            {
                object so; if (l.GetSession(i, out so) != 0 || so == null) continue;
                bool keep = false;
                try
                {
                    IIslandSession s = (IIslandSession)so; IIslandAppVolume v = so as IIslandAppVolume;
                    int st; if (v == null || s.GetState(out st) != 0 || st == 2) continue;
                    uint pid; s.GetProcessId(out pid);
                    bool sys = s.IsSystemSoundsSession() == 0;
                    if (!sys && pid == OwnPid) continue;                               // our own timer chime
                    string path = sys ? "" : PathOf(pid);
                    string key = sys ? "system" : (path.Length > 0 ? path.ToLowerInvariant() : "pid" + pid);
                    if (st == 1) seen[key] = now;
                    int when; if (st != 1 && !(seen.TryGetValue(key, out when) && unchecked(now - when) < HoldMs)) continue;
                    float lv; bool mu; v.GetMasterVolume(out lv); v.GetMute(out mu);
                    MixApp a;
                    if (!by.TryGetValue(key, out a))
                    {
                        a = new MixApp(); a.Key = key; a.IsSystem = sys; a.Name = NameOf(key, path, s, sys); a.Icon = sys ? null : IconOf(key, path);
                        a.Level = lv; a.Mute = mu; by[key] = a; result.Add(a);
                    }
                    else if (st == 1 && !a.Active) { a.Level = lv; a.Mute = mu; }          // a session that plays now speaks for the program, not an idle one
                    else if (st == 1 || !a.Active) { a.Level = Math.Max(a.Level, lv); a.Mute = a.Mute && mu; }
                    if (st == 1) a.Active = true;
                    a.Vols.Add(v); keep = true;
                }
                catch { }
                finally { if (!keep) Rel(so); }
            }
        }
        catch { }
        finally { Rel(list); Rel(mgr); Rel(dev); Rel(enumObj); }
        result.Sort(delegate(MixApp x, MixApp y)
        {
            if (x.Active != y.Active) return x.Active ? -1 : 1;
            return string.Compare(x.Name, y.Name, StringComparison.CurrentCultureIgnoreCase);
        });
        return result;
    }
    public static void Release(List<MixApp> apps)                                      // let go of the sessions of an old reading
    {
        if (apps == null) return;
        foreach (MixApp a in apps) { foreach (IIslandAppVolume v in a.Vols) Rel(v); a.Vols.Clear(); }
    }
    public static void SetLevel(MixApp a, float f)
    {
        Guid g = Guid.Empty; f = Math.Max(0, Math.Min(1, f)); a.Level = f;
        foreach (IIslandAppVolume v in a.Vols) { try { LastHr = v.SetMasterVolume(f, ref g); if (a.Mute && f > 0) v.SetMute(false, ref g); } catch (Exception ex) { LastHr = ex.HResult; } }
        if (f > 0) a.Mute = false;
    }
    public static void SetMute(MixApp a, bool m)
    {
        Guid g = Guid.Empty; a.Mute = m;
        foreach (IIslandAppVolume v in a.Vols) { try { v.SetMute(m, ref g); } catch { } }
    }
    // made-up apps for the preview picture
    public static List<MixApp> Demo()
    {
        List<MixApp> l = new List<MixApp>();
        string[] n = { "Spotify", "Google Chrome", "Discord", "VLC media player" }; float[] v = { 0.72f, 0.45f, 0.9f, 0.3f };
        for (int i = 0; i < n.Length; i++) { MixApp a = new MixApp(); a.Key = "demo" + i; a.Name = n[i]; a.Level = v[i]; a.Active = i < 3; a.Mute = i == 2; l.Add(a); }
        return l;
    }
}

// ---------------------------------------------------------------- what is playing (Windows media session: Spotify, browsers, players)
public class MediaState
{
    public bool Has, Playing, CanNext, CanPrev, CanSeek;
    public string Title = "", Artist = "", App = "";
    public TimeSpan Position, Duration;
    public DateTime Stamp;                                   // UTC time the position was true
    public byte[] Art;
    public TimeSpan Now()
    {
        TimeSpan p = Position;
        if (Playing) p += DateTime.UtcNow - Stamp;
        if (Duration > TimeSpan.Zero && p > Duration) p = Duration;
        return p < TimeSpan.Zero ? TimeSpan.Zero : p;
    }
}
internal class MediaWatcher
{
    public event Action<MediaState> Changed;
    GlobalSystemMediaTransportControlsSessionManager manager;
    GlobalSystemMediaTransportControlsSession session;
    TypedEventHandler<GlobalSystemMediaTransportControlsSession, MediaPropertiesChangedEventArgs> onProps;
    TypedEventHandler<GlobalSystemMediaTransportControlsSession, PlaybackInfoChangedEventArgs> onPlay;
    TypedEventHandler<GlobalSystemMediaTransportControlsSession, TimelinePropertiesChangedEventArgs> onTime;
    readonly object gate = new object();
    int queued = 0;
    string artKey = ""; byte[] art;
    public string LogPath;

    static T Await<T>(IAsyncOperation<T> op)
    {
        ManualResetEvent ev = new ManualResetEvent(false);
        op.Completed = delegate { ev.Set(); };
        if (!ev.WaitOne(2500)) throw new TimeoutException();
        return op.GetResults();
    }
    void Log(string s) { try { if (LogPath != null) File.AppendAllText(LogPath, DateTime.Now.ToString("s") + " media: " + s + Environment.NewLine); } catch { } }

    public void Start()
    {
        ThreadPool.QueueUserWorkItem(delegate
        {
            try
            {
                manager = Await(GlobalSystemMediaTransportControlsSessionManager.RequestAsync());
                manager.CurrentSessionChanged += delegate { Refresh(); };
                manager.SessionsChanged += delegate { Refresh(); };
                Refresh();
            }
            catch (Exception ex) { Log(ex.Message); }
        });
    }
    // several events arrive together: only one refresh waits behind the one running
    public void Refresh()
    {
        if (manager == null || Interlocked.Exchange(ref queued, 1) == 1) return;
        ThreadPool.QueueUserWorkItem(delegate { lock (gate) { Interlocked.Exchange(ref queued, 0); try { Read(); } catch (Exception ex) { Log(ex.Message); } } });
    }
    void Hook(GlobalSystemMediaTransportControlsSession s)
    {
        if (session != null) { try { session.MediaPropertiesChanged -= onProps; session.PlaybackInfoChanged -= onPlay; session.TimelinePropertiesChanged -= onTime; } catch { } }
        session = s; artKey = ""; art = null;
        if (s == null) return;
        onProps = delegate { artKey = ""; Refresh(); };
        onPlay = delegate { Refresh(); };
        onTime = delegate { Refresh(); };
        s.MediaPropertiesChanged += onProps; s.PlaybackInfoChanged += onPlay; s.TimelinePropertiesChanged += onTime;
    }
    void Read()
    {
        GlobalSystemMediaTransportControlsSession cur = manager.GetCurrentSession();
        if (cur == null) { if (session != null) Hook(null); Raise(new MediaState()); return; }
        if (session == null || session.SourceAppUserModelId != cur.SourceAppUserModelId) Hook(cur);
        GlobalSystemMediaTransportControlsSessionMediaProperties p = Await(cur.TryGetMediaPropertiesAsync());
        GlobalSystemMediaTransportControlsSessionPlaybackInfo info = cur.GetPlaybackInfo();
        GlobalSystemMediaTransportControlsSessionTimelineProperties tl = cur.GetTimelineProperties();
        MediaState m = new MediaState();
        m.Title = p.Title == null ? "" : p.Title; m.Artist = p.Artist == null ? "" : p.Artist;
        m.Has = m.Title.Length > 0;
        m.App = Friendly(cur.SourceAppUserModelId);
        m.Playing = info.PlaybackStatus == GlobalSystemMediaTransportControlsSessionPlaybackStatus.Playing;
        m.CanNext = info.Controls.IsNextEnabled; m.CanPrev = info.Controls.IsPreviousEnabled; m.CanSeek = info.Controls.IsPlaybackPositionEnabled;
        m.Duration = tl.EndTime - tl.StartTime; m.Position = tl.Position - tl.StartTime;
        DateTime when = tl.LastUpdatedTime.UtcDateTime;
        m.Stamp = (DateTime.UtcNow - when).TotalHours > 12 || when > DateTime.UtcNow.AddSeconds(5) ? DateTime.UtcNow : when;
        string key = m.Title + "|" + m.Artist + "|" + m.App;
        if (key != artKey || art == null)
        {
            artKey = key; art = null;
            try
            {
                if (p.Thumbnail != null)
                {
                    IRandomAccessStreamWithContentType st = Await(p.Thumbnail.OpenReadAsync());
                    uint size = (uint)Math.Min(4000000UL, st.Size);
                    if (size > 0)
                    {
                        DataReader r = new DataReader(st.GetInputStreamAt(0));
                        DataReaderLoadOperation load = r.LoadAsync(size);
                        ManualResetEvent ev = new ManualResetEvent(false); load.Completed = delegate { ev.Set(); };
                        if (ev.WaitOne(2500)) { byte[] b = new byte[load.GetResults()]; r.ReadBytes(b); art = b; }
                        r.Dispose();
                    }
                }
            }
            catch (Exception ex) { Log("art: " + ex.Message); }
        }
        m.Art = art;
        Raise(m);
    }
    void Raise(MediaState m) { Action<MediaState> h = Changed; if (h != null) h(m); }
    static string Friendly(string id)
    {
        if (string.IsNullOrEmpty(id)) return "";
        string s = id; int bang = s.IndexOf('!'); if (bang > 0) s = s.Substring(0, bang);
        int us = s.IndexOf('_'); if (us > 0) s = s.Substring(0, us);
        if (s.EndsWith(".exe", StringComparison.OrdinalIgnoreCase)) s = s.Substring(0, s.Length - 4);
        int dot = s.LastIndexOf('.'); if (dot >= 0 && dot < s.Length - 1) s = s.Substring(dot + 1);
        if (s.Length > 22 || s.Length == 0) return "Media";
        return char.ToUpperInvariant(s[0]) + s.Substring(1);
    }
    public void Command(string what, TimeSpan seek)
    {
        ThreadPool.QueueUserWorkItem(delegate
        {
            try
            {
                GlobalSystemMediaTransportControlsSession s = session; if (s == null) return;
                if (what == "toggle") Await(s.TryTogglePlayPauseAsync());
                else if (what == "next") Await(s.TrySkipNextAsync());
                else if (what == "prev") Await(s.TrySkipPreviousAsync());
                else if (what == "seek") Await(s.TryChangePlaybackPositionAsync(seek.Ticks));
                Refresh();
            }
            catch (Exception ex) { Log(ex.Message); }
        });
    }
}

// ---------------------------------------------------------------- the island
public class Island : Window
{
    const double WinW = 560, WinH = 360, ExpW = 430;
    enum Mode { None, Hidden, Tucked, Idle, Compact, Volume, Note, Track, Expanded }

    public string OverApps = "tuck";                 // tuck = small line over apps, show = always full, home = only on the desktop
    public bool ShowVolume = true, ShowCopied = true, ShowTrack = true;
    public string BaseDir = "", LogPath;
    public string PageList = "now,today,mixer,quick";  // the screens of the open island, in this order (dashboard switches)
    public bool Swipe = true;                          // two-finger swipe / mouse wheel / touch drag changes the screen
    static readonly bool Trace = Environment.GetEnvironmentVariable("DESKISLAND_TRACE") == "1";   // test runs only: log screen changes

    static readonly Brush White = Frozen("#FFFFFFFF"), Dim = Frozen("#A6FFFFFF"), Faint = Frozen("#66FFFFFF"), Soft = Frozen("#1CFFFFFF"),
                          Track_ = Frozen("#2EFFFFFF"), Green = Frozen("#FF34C759"), Red = Frozen("#FFFF453A"), Orange = Frozen("#FFFF9F0A");
    static readonly FontFamily Font = new FontFamily("Segoe UI Variable Display, Segoe UI");

    static Brush Frozen(string hex) { SolidColorBrush b = new SolidColorBrush((Color)ColorConverter.ConvertFromString(hex)); b.Freeze(); return b; }

    // elements
    Grid root; Border pill; Grid layers;
    FrameworkElement idleView, compactView, volumeView, noteView, trackView; Grid expandedView;
    TextBlock idleTime, idleBattery;
    Border cArt, tArt, eArt; ImageBrush cImg, tImg, eImg;
    TextBlock cText, tTitle, tArtist, noteText, noteSub, vPct;
    Border noteDot; Grid vBar; Border vFill; Path vIcon;
    StackPanel cRight; Rectangle[] cEq, eEq; Path cRing; Grid cRingBox;
    // expanded
    FrameworkElement eMedia, ePlaceholder; TextBlock eTitle, eArtist, eApp, ePos, eDur, eDate, eClock; Border eFill; Grid eSeek; Path ePlayIcon;
    Border ePrev, eNext; StackPanel eTimers; Border eCancel; TextBlock eTimerText; Grid eProgressRow;
    // screens of the open island
    class IslandPage { public string Id, Title; public StackPanel Host, Body; public Action Shown; }
    class VolUi { public Grid Row, Bar; public Border Fill; public TextBlock Pct; public Path Icon; }
    class StatUi { public TextBlock Value; public Grid Bar; public Border Fill; }
    class MixRow { public MixApp App; public bool Master, Drag; public Grid Row, Bar; public Border Fill, IconBox; public TextBlock Name, Pct, Letter; public Path MuteIcon; public Image Img; }
    List<IslandPage> catalog = new List<IslandPage>(), pages = new List<IslandPage>();   // every screen that exists, the ones switched on
    List<VolUi> masters = new List<VolUi>();
    Grid pager; StackPanel dotsBox; int cur = 0;
    FrameworkElement leaving;                                     // the screen sliding out
    bool swipeDown, swiping; double swipeX0; int swipeT0, dragNb = -1, wheelAt, wheelAcc, switchAt, closedAt; bool wheelLocked;
    StatUi stCpu, stRam, stBat;
    MixRow mixMaster; StackPanel mixList; TextBlock mixEmpty, mixMore; Dictionary<string, MixRow> mixRows = new Dictionary<string, MixRow>();
    List<MixApp> mixApps; string mixKeys = ""; bool demoMix;
    const double PageW = ExpW - 2;

    Mode mode = Mode.None;
    MediaState media = new MediaState();
    MediaWatcher watcher;
    DispatcherTimer fast, enter, leave;
    bool expanded, dragging, home = true, full, tucked, live = true;
    DateTime activityUntil = DateTime.MinValue, pausedSince = DateTime.MinValue;
    Mode activity = Mode.None;
    float lastVol = -1; bool lastMute; int tick = 0, lastAc = -1; bool warnedLow;
    DateTime timerEnd = DateTime.MinValue; TimeSpan timerLen; bool timerDone;
    string trackKey = ""; bool firstMedia = true; Color accent = Color.FromRgb(120, 220, 140);
    IntPtr hwnd; uint ownPid; int clipAt = 0, cpuNow = 0; bool eqCompact, eqExpanded;

    public Island()
    {
        Title = "DeskIsland"; WindowStyle = WindowStyle.None; AllowsTransparency = true; Background = Brushes.Transparent;
        ResizeMode = ResizeMode.NoResize; ShowInTaskbar = false; ShowActivated = false; Topmost = true;
        Width = WinW; Height = WinH; Left = (SystemParameters.PrimaryScreenWidth - WinW) / 2; Top = 0;
        UseLayoutRounding = true; FontFamily = Font;
        TextOptions.SetTextFormattingMode(this, TextFormattingMode.Ideal);
        Build();
    }

    // ------------------------------------------------------------ building blocks
    static TextBlock Text(string t, double size, Brush b, FontWeight w)
    {
        TextBlock x = new TextBlock(); x.Text = t; x.FontSize = size; x.Foreground = b; x.FontFamily = Font; x.FontWeight = w;
        x.TextTrimming = TextTrimming.CharacterEllipsis; x.VerticalAlignment = VerticalAlignment.Center; return x;
    }
    static Path Icon(string data, double size, Brush fill)
    {
        Path p = new Path(); p.Data = Geometry.Parse(data); p.Fill = fill; p.Stretch = Stretch.Uniform; p.Width = size; p.Height = size;
        p.VerticalAlignment = VerticalAlignment.Center; p.HorizontalAlignment = HorizontalAlignment.Center; return p;
    }
    const string PlayData = "M7,4 L20,12 L7,20 Z", PauseData = "M6,4 H10.5 V20 H6 Z M13.5,4 H18 V20 H13.5 Z",
                 PrevData = "M4,5 H7 V19 H4 Z M20,5 L8,12 L20,19 Z", NextData = "M17,5 H20 V19 H17 Z M4,5 L16,12 L4,19 Z",
                 SpeakerData = "M3,9 H7 L12,4.5 V19.5 L7,15 H3 Z M15,8.5 C17,10.5 17,13.5 15,15.5 L16.5,17 C19.5,14 19.5,10 16.5,7 Z",
                 MutedData = "M3,9 H7 L12,4.5 V19.5 L7,15 H3 Z M14.5,9.5 L16,8 L18,10 L20,8 L21.500,9.5 L19.5,12 L21.500,14.5 L20,16 L18,14 L16,16 L14.5,14.5 L16.500,12 Z";

    static Border ArtBox(double size, double radius, out ImageBrush img)
    {
        Border b = new Border(); b.Width = size; b.Height = size; b.CornerRadius = new CornerRadius(radius); b.Background = Soft; b.VerticalAlignment = VerticalAlignment.Center;
        Border inner = new Border(); inner.CornerRadius = new CornerRadius(radius);
        img = new ImageBrush(); img.Stretch = Stretch.UniformToFill; inner.Background = img;
        RenderOptions.SetBitmapScalingMode(inner, BitmapScalingMode.HighQuality);
        Grid g = new Grid();
        Path note = Icon("M9,18 V5 L20,3 V16 H18.5 V7 L10.5,8.5 V18 A3,3 0 1 1 9,15.5 Z M20,16 A3,3 0 1 1 18.5,13.5 Z", size * 0.45, Faint);
        g.Children.Add(note); g.Children.Add(inner); b.Child = g; return b;
    }
    static Rectangle[] Equalizer(out StackPanel host, double h)
    {
        host = new StackPanel(); host.Orientation = Orientation.Horizontal; host.Height = h; host.VerticalAlignment = VerticalAlignment.Center;
        Rectangle[] r = new Rectangle[4];
        for (int i = 0; i < 4; i++)
        {
            Rectangle x = new Rectangle(); x.Width = 2.6; x.Height = h; x.RadiusX = 1.3; x.RadiusY = 1.3; x.Margin = new Thickness(1.2, 0, 1.2, 0);
            x.RenderTransformOrigin = new Point(0.5, 0.5); x.RenderTransform = new ScaleTransform(1, 0.25); r[i] = x; host.Children.Add(x);
        }
        return r;
    }
    static readonly double[] EqMs = { 330, 270, 390, 300 };
    static readonly double[] EqTo = { 0.75, 1.0, 0.6, 0.9 };
    void Eq(Rectangle[] bars, bool on)
    {
        for (int i = 0; i < bars.Length; i++)
        {
            ScaleTransform s = (ScaleTransform)bars[i].RenderTransform;
            if (on)
            {
                DoubleAnimation a = new DoubleAnimation(0.2, EqTo[i], TimeSpan.FromMilliseconds(EqMs[i]));
                a.AutoReverse = true; a.RepeatBehavior = RepeatBehavior.Forever; a.EasingFunction = new SineEase();
                a.BeginTime = TimeSpan.FromMilliseconds(i * 70); Timeline.SetDesiredFrameRate(a, 30);
                s.BeginAnimation(ScaleTransform.ScaleYProperty, a);
            }
            else { s.BeginAnimation(ScaleTransform.ScaleYProperty, null); s.ScaleY = 0.25; }
        }
    }
    Border Button_(UIElement child, double w, double h, Action click)
    {
        Border b = new Border(); b.Width = w; b.Height = h; b.CornerRadius = new CornerRadius(h / 2); b.Background = Brushes.Transparent; b.Child = child; b.Cursor = Cursors.Hand;
        b.MouseEnter += delegate { b.Background = Soft; }; b.MouseLeave += delegate { b.Background = Brushes.Transparent; b.Opacity = 1; };
        b.MouseLeftButtonDown += delegate(object s, MouseButtonEventArgs e) { e.Handled = true; b.Opacity = 0.55; };
        b.MouseLeftButtonUp += delegate(object s, MouseButtonEventArgs e) { e.Handled = true; b.Opacity = 1; Safe(click); };
        return b;
    }
    Border Chip(string label, Action click)
    {
        TextBlock t = Text(label, 11.5, White, FontWeights.Normal); t.HorizontalAlignment = HorizontalAlignment.Center;
        Border b = new Border(); b.CornerRadius = new CornerRadius(13); b.Height = 26; b.Padding = new Thickness(12, 0, 12, 0); b.Margin = new Thickness(0, 0, 6, 0);
        b.Background = Soft; b.Child = t; b.Cursor = Cursors.Hand;
        b.MouseEnter += delegate { b.Background = Track_; }; b.MouseLeave += delegate { b.Background = Soft; };
        b.MouseLeftButtonDown += delegate(object s, MouseButtonEventArgs e) { e.Handled = true; };
        b.MouseLeftButtonUp += delegate(object s, MouseButtonEventArgs e) { e.Handled = true; Safe(click); };
        return b;
    }
    static Grid Slider_(double h, out Border fill)
    {
        Grid g = new Grid(); g.Height = 16; g.Background = Brushes.Transparent; g.Cursor = Cursors.Hand; g.VerticalAlignment = VerticalAlignment.Center;
        Border t = new Border(); t.Height = h; t.CornerRadius = new CornerRadius(h / 2); t.Background = Track_; t.VerticalAlignment = VerticalAlignment.Center;
        fill = new Border(); fill.Height = h; fill.CornerRadius = new CornerRadius(h / 2); fill.Background = White; fill.VerticalAlignment = VerticalAlignment.Center; fill.HorizontalAlignment = HorizontalAlignment.Left; fill.Width = 0;
        g.Tag = 0.0; Border fl = fill; g.SizeChanged += delegate { if (g.ActualWidth > 0) fl.Width = (double)g.Tag * g.ActualWidth; };   // a bar that gets its width later still shows its value
        g.Children.Add(t); g.Children.Add(fill); return g;
    }
    static void SetFill(Grid g, Border fill, double f)
    {
        f = Math.Max(0, Math.Min(1, f)); g.Tag = f;
        double w = g.ActualWidth > 0 ? g.ActualWidth : g.Width; if (double.IsNaN(w) || w <= 0) return; fill.Width = f * w;
    }
    static Grid Cols(params object[] widths)
    {
        Grid g = new Grid();
        foreach (object w in widths)
        {
            ColumnDefinition c = new ColumnDefinition();
            c.Width = w is string ? ((string)w == "*" ? new GridLength(1, GridUnitType.Star) : GridLength.Auto) : new GridLength(Convert.ToDouble(w));
            g.ColumnDefinitions.Add(c);
        }
        return g;
    }
    static void Put(Grid g, UIElement e, int col) { Grid.SetColumn(e, col); g.Children.Add(e); }

    void Build()
    {
        root = new Grid(); root.Width = WinW; root.Height = WinH;
        pill = new Border(); pill.Background = Frozen("#FA050506"); pill.BorderBrush = Frozen("#24FFFFFF"); pill.BorderThickness = new Thickness(1);
        pill.HorizontalAlignment = HorizontalAlignment.Center; pill.VerticalAlignment = VerticalAlignment.Top; pill.Margin = new Thickness(0, 2, 0, 0);
        pill.Width = 150; pill.Height = 28; pill.CornerRadius = new CornerRadius(14);
        layers = new Grid();
        layers.SizeChanged += delegate { Round(); };
        pill.SizeChanged += delegate { Round(); };
        pill.Child = layers; root.Children.Add(pill); Content = root;

        // idle: time and battery
        Grid idle = Cols("*", "Auto"); idle.Width = 150; idle.Margin = new Thickness(0);
        idleTime = Text("", 12.5, White, FontWeights.SemiBold); idleTime.Margin = new Thickness(14, 0, 0, 0);
        idleBattery = Text("", 11.5, Dim, FontWeights.Normal); idleBattery.Margin = new Thickness(0, 0, 14, 0);
        Put(idle, idleTime, 0); Put(idle, idleBattery, 1); idleView = idle;

        // compact: art, title, equalizer or timer ring
        Grid comp = Cols(34.0, "*", "Auto"); comp.Width = 300;
        cArt = ArtBox(22, 6, out cImg); cArt.Margin = new Thickness(6, 0, 0, 0); cArt.HorizontalAlignment = HorizontalAlignment.Left;
        cText = Text("", 12, White, FontWeights.Normal); cText.Margin = new Thickness(6, 0, 8, 0); cText.HorizontalAlignment = HorizontalAlignment.Center;
        cRight = new StackPanel(); cRight.Orientation = Orientation.Horizontal; cRight.Margin = new Thickness(0, 0, 12, 0); cRight.VerticalAlignment = VerticalAlignment.Center;
        StackPanel eqHost; cEq = Equalizer(out eqHost, 14);
        cRingBox = new Grid(); cRingBox.Width = 16; cRingBox.Height = 16; cRingBox.Margin = new Thickness(0, 0, 8, 0);
        Ellipse rb = new Ellipse(); rb.Stroke = Track_; rb.StrokeThickness = 2.4; cRing = new Path(); cRing.Stroke = Orange; cRing.StrokeThickness = 2.4;
        cRingBox.Children.Add(rb); cRingBox.Children.Add(cRing);
        cRight.Children.Add(cRingBox); cRight.Children.Add(eqHost);
        Put(comp, cArt, 0); Put(comp, cText, 1); Put(comp, cRight, 2); compactView = comp;

        // volume
        Grid vg = Cols(38.0, "*", 44.0); vg.Width = 290;
        vIcon = Icon(SpeakerData, 15, White); vBar = Slider_(5, out vFill); vBar.Width = 200; vPct = Text("", 12, White, FontWeights.SemiBold); vPct.HorizontalAlignment = HorizontalAlignment.Center;
        Put(vg, vIcon, 0); Put(vg, vBar, 1); Put(vg, vPct, 2); volumeView = vg;

        // short note
        Grid ng = Cols(30.0, "*", "Auto"); ng.Width = 280;
        noteDot = new Border(); noteDot.Width = 8; noteDot.Height = 8; noteDot.CornerRadius = new CornerRadius(4); noteDot.Margin = new Thickness(14, 0, 0, 0); noteDot.HorizontalAlignment = HorizontalAlignment.Left;
        noteText = Text("", 12.5, White, FontWeights.SemiBold); noteSub = Text("", 12, Dim, FontWeights.Normal); noteSub.Margin = new Thickness(8, 0, 14, 0);
        Put(ng, noteDot, 0); Put(ng, noteText, 1); Put(ng, noteSub, 2); noteView = ng;

        // new track
        Grid tg = Cols(54.0, "*"); tg.Width = 340;
        tArt = ArtBox(36, 9, out tImg); tArt.Margin = new Thickness(10, 0, 0, 0); tArt.HorizontalAlignment = HorizontalAlignment.Left;
        StackPanel ts = new StackPanel(); ts.VerticalAlignment = VerticalAlignment.Center; ts.Margin = new Thickness(6, 0, 16, 0);
        tTitle = Text("", 12.5, White, FontWeights.SemiBold); tArtist = Text("", 11, Dim, FontWeights.Normal); ts.Children.Add(tTitle); ts.Children.Add(tArtist);
        Put(tg, tArt, 0); Put(tg, ts, 1); trackView = tg;

        BuildExpanded();

        foreach (FrameworkElement v in new FrameworkElement[] { idleView, compactView, volumeView, noteView, trackView, expandedView })
        {
            v.HorizontalAlignment = HorizontalAlignment.Center; v.VerticalAlignment = v == expandedView ? VerticalAlignment.Stretch : VerticalAlignment.Center;
            v.Opacity = 0; v.Visibility = Visibility.Collapsed; layers.Children.Add(v);
        }

        enter = new DispatcherTimer(); enter.Interval = TimeSpan.FromMilliseconds(60);
        enter.Tick += delegate { enter.Stop(); if (pill.IsMouseOver) Open(); };
        leave = new DispatcherTimer(); leave.Interval = TimeSpan.FromMilliseconds(260);
        leave.Tick += delegate { leave.Stop(); if (!pill.IsMouseOver && !dragging) Collapse(); };
        pill.MouseEnter += delegate { leave.Stop(); if (!expanded) enter.Start(); };
        pill.MouseLeave += delegate { enter.Stop(); if (expanded) leave.Start(); };
        pill.MouseLeftButtonUp += delegate { if (timerDone) { timerDone = false; activityUntil = DateTime.MinValue; Apply(true); } else if (!expanded) Open(); };
    }

    // ------------------------------------------------------------ the screens of the open island
    // To add a screen: write a Build...() that returns its content, add one AddPage(...) line in BuildExpanded, add its id to PageList.
    void AddPage(string id, string title, StackPanel body, Action shown)
    {
        IslandPage p = new IslandPage(); p.Id = id; p.Title = title; p.Body = body; p.Shown = shown;
        p.Host = new StackPanel(); p.Host.Width = PageW; p.Host.VerticalAlignment = VerticalAlignment.Top; p.Host.Background = Brushes.Transparent;
        p.Host.RenderTransform = new TranslateTransform(); p.Host.Visibility = Visibility.Collapsed; p.Host.Children.Add(body);
        catalog.Add(p); pager.Children.Add(p.Host);
    }

    void BuildExpanded()
    {
        expandedView = new Grid(); expandedView.Width = PageW; expandedView.Background = Brushes.Transparent;
        pager = new Grid(); pager.VerticalAlignment = VerticalAlignment.Top; pager.ClipToBounds = true; expandedView.Children.Add(pager);
        dotsBox = new StackPanel(); dotsBox.Orientation = Orientation.Horizontal; dotsBox.HorizontalAlignment = HorizontalAlignment.Center; dotsBox.VerticalAlignment = VerticalAlignment.Bottom;
        dotsBox.Margin = new Thickness(0, 0, 0, 5); expandedView.Children.Add(dotsBox);

        AddPage("now", "Music", BuildNow(), null);
        AddPage("today", "Today", BuildToday(), null);
        AddPage("mixer", "Volume", BuildMixer(), delegate { RefreshMixer(); });
        AddPage("quick", "Quick", BuildQuick(), null);

        // swipe with the mouse or a finger: drag sideways on any empty part of the open island
        expandedView.MouseLeftButtonDown += delegate(object s, MouseButtonEventArgs e) { SwipeBegin(e.GetPosition(expandedView).X); };
        expandedView.MouseMove += delegate(object s, MouseEventArgs e) { SwipeMove(e.GetPosition(expandedView).X); };
        expandedView.MouseLeftButtonUp += delegate(object s, MouseButtonEventArgs e) { SwipeEnd(e.GetPosition(expandedView).X); };
        expandedView.LostMouseCapture += delegate { if (swiping) SwipeEnd(swipeX0); };
        ConfigurePages();
    }

    // ---- Music: art, title, seek, buttons, and the main volume
    StackPanel BuildNow()
    {
        StackPanel body = new StackPanel(); body.Margin = new Thickness(18, 14, 18, 14);
        StackPanel mediaBlock = new StackPanel(); eMedia = mediaBlock;
        Grid head = Cols(76.0, "*", "Auto");
        eArt = ArtBox(64, 14, out eImg); eArt.HorizontalAlignment = HorizontalAlignment.Left;
        StackPanel names = new StackPanel(); names.VerticalAlignment = VerticalAlignment.Center;
        eTitle = Text("", 15, White, FontWeights.SemiBold); eArtist = Text("", 12.5, Dim, FontWeights.Normal); eApp = Text("", 10.5, Faint, FontWeights.Normal);
        eArtist.Margin = new Thickness(0, 2, 0, 0); eApp.Margin = new Thickness(0, 3, 0, 0);
        names.Children.Add(eTitle); names.Children.Add(eArtist); names.Children.Add(eApp);
        StackPanel eqHost; eEq = Equalizer(out eqHost, 20); eqHost.Margin = new Thickness(10, 0, 0, 0);
        Put(head, eArt, 0); Put(head, names, 1); Put(head, eqHost, 2); mediaBlock.Children.Add(head);
        eProgressRow = Cols(42.0, "*", 42.0); eProgressRow.Margin = new Thickness(0, 10, 0, 0);
        ePos = Text("0:00", 10.5, Dim, FontWeights.Normal); eDur = Text("0:00", 10.5, Dim, FontWeights.Normal); eDur.HorizontalAlignment = HorizontalAlignment.Right;
        eSeek = Slider_(4, out eFill); eSeek.Width = PageW - 36 - 84;
        eSeek.MouseLeftButtonDown += delegate(object s, MouseButtonEventArgs e) { e.Handled = true; };
        eSeek.MouseLeftButtonUp += delegate(object s, MouseButtonEventArgs e)
        {
            e.Handled = true;
            if (!media.CanSeek || media.Duration <= TimeSpan.Zero || watcher == null) return;
            double f = Math.Max(0, Math.Min(1, e.GetPosition(eSeek).X / eSeek.ActualWidth));
            TimeSpan to = TimeSpan.FromTicks((long)(media.Duration.Ticks * f));
            media.Position = to; media.Stamp = DateTime.UtcNow; Progress(); watcher.Command("seek", to);
        };
        Put(eProgressRow, ePos, 0); Put(eProgressRow, eSeek, 1); Put(eProgressRow, eDur, 2); mediaBlock.Children.Add(eProgressRow);
        StackPanel ctl = new StackPanel(); ctl.Orientation = Orientation.Horizontal; ctl.HorizontalAlignment = HorizontalAlignment.Center; ctl.Margin = new Thickness(0, 4, 0, 2);
        ePrev = Button_(Icon(PrevData, 15, White), 40, 40, delegate { if (watcher != null) watcher.Command("prev", TimeSpan.Zero); });
        ePlayIcon = Icon(PlayData, 19, White);
        Border play = Button_(ePlayIcon, 46, 46, delegate
        {
            if (watcher == null) return;
            media.Position = media.Now(); media.Stamp = DateTime.UtcNow; media.Playing = !media.Playing; Fill(); watcher.Command("toggle", TimeSpan.Zero);   // answer at once; Windows confirms right after
        });
        eNext = Button_(Icon(NextData, 15, White), 40, 40, delegate { if (watcher != null) watcher.Command("next", TimeSpan.Zero); });
        ePrev.Margin = new Thickness(0, 0, 18, 0); eNext.Margin = new Thickness(18, 0, 0, 0);
        ctl.Children.Add(ePrev); ctl.Children.Add(play); ctl.Children.Add(eNext); mediaBlock.Children.Add(ctl);
        Rectangle sep = new Rectangle(); sep.Height = 1; sep.Fill = Soft; sep.Margin = new Thickness(0, 6, 0, 0); mediaBlock.Children.Add(sep);
        body.Children.Add(mediaBlock);

        // nothing is playing
        Grid none = Cols(40.0, "*"); none.Margin = new Thickness(0, 2, 0, 0);
        none.Children.Add(Icon("M9,18 V5 L20,3 V16 H18.5 V7 L10.5,8.5 V18 A3,3 0 1 1 9,15.5 Z M20,16 A3,3 0 1 1 18.5,13.5 Z", 20, Faint));
        StackPanel nt = new StackPanel(); nt.VerticalAlignment = VerticalAlignment.Center;
        nt.Children.Add(Text("Nothing is playing", 14, White, FontWeights.SemiBold)); nt.Children.Add(Text("Start a song or a video and it shows up here.", 11.5, Dim, FontWeights.Normal));
        Put(none, nt, 1); ePlaceholder = none; body.Children.Add(none);

        body.Children.Add(NewMaster().Row);
        return body;
    }

    // the main volume: speaker button, bar, percent
    VolUi NewMaster()
    {
        VolUi u = new VolUi();
        u.Row = Cols(30.0, "*", 40.0); u.Row.Margin = new Thickness(0, 8, 0, 0);
        u.Icon = Icon(SpeakerData, 14, White);
        Border mute = Button_(u.Icon, 26, 26, delegate { ToggleMasterMute(); }); mute.HorizontalAlignment = HorizontalAlignment.Left;
        u.Bar = Slider_(6, out u.Fill); u.Bar.Margin = new Thickness(4, 0, 0, 0);
        Grid bar = u.Bar;
        bar.MouseLeftButtonDown += delegate(object s, MouseButtonEventArgs e) { e.Handled = true; dragging = true; bar.CaptureMouse(); Drag(e.GetPosition(bar).X, bar); };
        bar.MouseMove += delegate(object s, MouseEventArgs e) { if (dragging && bar.IsMouseCaptured) Drag(e.GetPosition(bar).X, bar); };
        bar.MouseLeftButtonUp += delegate(object s, MouseButtonEventArgs e) { e.Handled = true; dragging = false; bar.ReleaseMouseCapture(); if (!pill.IsMouseOver) leave.Start(); };
        bar.LostMouseCapture += delegate { dragging = false; };
        u.Pct = Text("", 11.5, Dim, FontWeights.Normal); u.Pct.HorizontalAlignment = HorizontalAlignment.Right;
        Put(u.Row, mute, 0); Put(u.Row, u.Bar, 1); Put(u.Row, u.Pct, 2);
        masters.Add(u); return u;
    }
    void ToggleMasterMute() { float l; bool m; if (Vol.Read(out l, out m)) { Vol.Mute(!m); lastMute = !m; Volume(l, !m); } }

    // ---- Today: clock, date, computer load, battery, timers
    StatUi NewStat(string label, Grid host, int col)
    {
        StatUi s = new StatUi();
        StackPanel p = new StackPanel(); p.Margin = new Thickness(col == 0 ? 0 : 8, 0, col == 2 ? 0 : 8, 0);
        TextBlock l = Text(label, 10.5, Faint, FontWeights.Normal);
        s.Value = Text("", 16, White, FontWeights.SemiBold); s.Value.Margin = new Thickness(0, 1, 0, 3);
        s.Bar = Slider_(3, out s.Fill); s.Bar.Height = 6;
        p.Children.Add(l); p.Children.Add(s.Value); p.Children.Add(s.Bar); Put(host, p, col); return s;
    }
    StackPanel BuildToday()
    {
        StackPanel body = new StackPanel(); body.Margin = new Thickness(18, 14, 18, 14);
        StackPanel when = new StackPanel(); when.Orientation = Orientation.Horizontal; when.HorizontalAlignment = HorizontalAlignment.Left;
        eClock = Text("", 34, White, FontWeights.Light); eDate = Text("", 12.5, Dim, FontWeights.Normal); eDate.Margin = new Thickness(12, 12, 0, 0);
        when.Children.Add(eClock); when.Children.Add(eDate); body.Children.Add(when);
        Grid stats = Cols("*", "*", "*"); stats.Margin = new Thickness(0, 10, 0, 0);
        stCpu = NewStat("Processor", stats, 0); stRam = NewStat("Memory", stats, 1); stBat = NewStat("Battery", stats, 2); body.Children.Add(stats);
        Rectangle sep = new Rectangle(); sep.Height = 1; sep.Fill = Soft; sep.Margin = new Thickness(0, 14, 0, 0); body.Children.Add(sep);

        eTimers = new StackPanel(); eTimers.Orientation = Orientation.Horizontal;
        TextBlock tl = Text("Timer", 11.5, Faint, FontWeights.Normal); tl.Margin = new Thickness(0, 0, 8, 0); eTimers.Children.Add(tl);
        foreach (int m in new int[] { 5, 15, 25 }) { int mins = m; eTimers.Children.Add(Chip(mins + "m", delegate { StartTimer(TimeSpan.FromMinutes(mins)); })); }
        eTimerText = Text("", 13, Orange, FontWeights.SemiBold); eTimerText.Width = 62;
        StackPanel running = new StackPanel(); running.Orientation = Orientation.Horizontal; running.Children.Add(eTimerText);
        running.Children.Add(Chip("Cancel", delegate { timerEnd = DateTime.MinValue; timerDone = false; Fill(); Apply(true); }));
        eCancel = new Border(); eCancel.Child = running;
        Grid leftBox = new Grid(); leftBox.HorizontalAlignment = HorizontalAlignment.Left; leftBox.Margin = new Thickness(0, 12, 0, 0);
        leftBox.Children.Add(eTimers); leftBox.Children.Add(eCancel); body.Children.Add(leftBox);
        return body;
    }

    // ---- Volume: main volume and one slider with a mute button for each app that makes sound
    StackPanel BuildMixer()
    {
        StackPanel body = new StackPanel(); body.Margin = new Thickness(18, 12, 18, 14);
        mixMaster = NewMixRow(true); mixMaster.Name.Text = "Main volume"; body.Children.Add(mixMaster.Row);
        Rectangle sep = new Rectangle(); sep.Height = 1; sep.Fill = Soft; sep.Margin = new Thickness(0, 6, 0, 6); body.Children.Add(sep);
        mixList = new StackPanel(); body.Children.Add(mixList);
        mixEmpty = Text("No app is playing sound right now.", 12, Dim, FontWeights.Normal); mixEmpty.Margin = new Thickness(2, 6, 0, 4); body.Children.Add(mixEmpty);
        mixMore = Text("", 11, Faint, FontWeights.Normal); mixMore.Margin = new Thickness(2, 2, 0, 0); mixMore.Visibility = Visibility.Collapsed; body.Children.Add(mixMore);
        return body;
    }
    MixRow NewMixRow(bool master)
    {
        MixRow r = new MixRow(); r.Master = master;
        r.Row = Cols(30.0, 116.0, "*", 36.0, 30.0); r.Row.Height = 32;
        r.IconBox = new Border(); r.IconBox.Width = 22; r.IconBox.Height = 22; r.IconBox.CornerRadius = new CornerRadius(6); r.IconBox.HorizontalAlignment = HorizontalAlignment.Left; r.IconBox.VerticalAlignment = VerticalAlignment.Center;
        Grid ig = new Grid();
        r.Letter = Text("", 11, White, FontWeights.SemiBold); r.Letter.HorizontalAlignment = HorizontalAlignment.Center; r.IconBox.Background = Soft; ig.Children.Add(r.Letter);
        r.Img = new Image(); r.Img.Stretch = Stretch.Uniform; r.Img.Margin = new Thickness(1); RenderOptions.SetBitmapScalingMode(r.Img, BitmapScalingMode.HighQuality); ig.Children.Add(r.Img);
        if (master) { r.Letter.Visibility = Visibility.Collapsed; ig.Children.Add(Icon(SpeakerData, 13, White)); }
        r.IconBox.Child = ig;
        r.Name = Text("", 12, White, FontWeights.Normal); r.Name.Margin = new Thickness(0, 0, 8, 0);
        r.Bar = Slider_(5, out r.Fill); r.Bar.Margin = new Thickness(0, 0, 8, 0);
        r.Pct = Text("", 11, Dim, FontWeights.Normal); r.Pct.HorizontalAlignment = HorizontalAlignment.Right; r.Pct.Margin = new Thickness(0, 0, 4, 0);
        r.MuteIcon = Icon(SpeakerData, 13, White);
        MixRow me = r;
        Border mute = Button_(r.MuteIcon, 26, 26, delegate
        {
            if (me.Master) ToggleMasterMute();
            else if (me.App != null) { Mixer.SetMute(me.App, !me.App.Mute); ShowRow(me, me.App.Level, me.App.Mute, me.App.Active); }
        });
        mute.HorizontalAlignment = HorizontalAlignment.Right;
        Grid bar = r.Bar;
        bar.MouseLeftButtonDown += delegate(object s, MouseButtonEventArgs e) { e.Handled = true; dragging = true; me.Drag = true; bar.CaptureMouse(); SetRow(me, e.GetPosition(bar).X); };
        bar.MouseMove += delegate(object s, MouseEventArgs e) { if (me.Drag && bar.IsMouseCaptured) SetRow(me, e.GetPosition(bar).X); };
        bar.MouseLeftButtonUp += delegate(object s, MouseButtonEventArgs e) { e.Handled = true; me.Drag = false; dragging = false; bar.ReleaseMouseCapture(); if (!pill.IsMouseOver) leave.Start(); };
        bar.LostMouseCapture += delegate { me.Drag = false; dragging = false; };
        Put(r.Row, r.IconBox, 0); Put(r.Row, r.Name, 1); Put(r.Row, r.Bar, 2); Put(r.Row, r.Pct, 3); Put(r.Row, mute, 4);
        return r;
    }
    void ShowRow(MixRow r, float level, bool mute, bool active)
    {
        SetFill(r.Bar, r.Fill, mute ? 0 : level); r.Pct.Text = mute ? "Mute" : (int)Math.Round(level * 100) + "%";
        r.MuteIcon.Data = Geometry.Parse(mute ? MutedData : SpeakerData); r.Name.Opacity = active || r.Master ? 1 : 0.55;
    }
    void SetRow(MixRow r, double x)
    {
        float f = (float)Math.Max(0, Math.Min(1, x / Math.Max(1, r.Bar.ActualWidth)));
        if (r.Master) { Vol.Mute(false); Vol.Set(f); lastVol = f; lastMute = false; ExpandedVolume(f, false); return; }
        if (r.App == null) return;
        Mixer.SetLevel(r.App, f); ShowRow(r, f, false, r.App.Active);
        if (Trace) Log("app volume " + (int)Math.Round(f * 100));
    }
    // looks at the apps again (about twice a second while this screen is open)
    void RefreshMixer()
    {
        List<MixApp> apps = demoMix ? Mixer.Demo() : Mixer.Read();
        List<MixApp> old = mixApps; mixApps = apps;
        const int Max = 5;
        int shown = Math.Min(Max, apps.Count);
        string keys = ""; for (int i = 0; i < shown; i++) keys += apps[i].Key + "|";
        for (int i = 0; i < shown; i++)
        {
            MixApp a = apps[i]; MixRow r;
            if (!mixRows.TryGetValue(a.Key, out r)) { r = NewMixRow(false); mixRows[a.Key] = r; }
            if (r.Drag && r.App != null)                           // the finger is still on this bar: keep the sessions it is using
            {
                Mixer.Release(new List<MixApp> { a }); apps[i] = r.App; if (old != null) old.Remove(r.App);
            }
            else
            {
                r.App = a;
                r.Name.Text = a.Name; r.Letter.Text = a.Name.Length > 0 ? a.Name.Substring(0, 1).ToUpperInvariant() : "?";
                r.Img.Source = a.Icon; r.Letter.Visibility = a.Icon == null ? Visibility.Visible : Visibility.Collapsed;
                ShowRow(r, a.Level, a.Mute, a.Active);
            }
        }
        Mixer.Release(old);
        if (keys != mixKeys)
        {
            mixKeys = keys; mixList.Children.Clear();
            for (int i = 0; i < shown; i++) mixList.Children.Add(mixRows[apps[i].Key].Row);
        }
        mixEmpty.Visibility = shown == 0 ? Visibility.Visible : Visibility.Collapsed;
        mixMore.Visibility = apps.Count > Max ? Visibility.Visible : Visibility.Collapsed;
        mixMore.Text = "+" + (apps.Count - Max) + " more";
        float vl; bool mu; if (!dragging && Vol.Read(out vl, out mu)) ExpandedVolume(vl, mu);
    }

    // ---- Quick: small tiles
    StackPanel BuildQuick()
    {
        StackPanel body = new StackPanel(); body.Margin = new Thickness(18, 14, 18, 14);
        Grid g = Cols("*", "*", "*", "*");
        Put(g, Tile("F0 M3,3 H9 V5 H5 V9 H3 Z M15,3 H21 V9 H19 V5 H15 Z M3,15 H5 V19 H9 V21 H3 Z M19,15 H21 V21 H15 V19 H19 Z", "Snip", delegate { Collapse(); Process.Start("ms-screenclip:"); }, 0), 0);
        Put(g, Tile("F0 M7,10 V7 A5,5 0 0 1 17,7 V10 H19 V21 H5 V10 Z M9,10 H15 V7 A3,3 0 0 0 9,7 Z", "Lock", delegate { Collapse(); Win.LockWorkStation(); }, 1), 1);
        Put(g, Tile("M3,3 H11 V11 H3 Z M13,3 H21 V11 H13 Z M3,13 H11 V21 H3 Z M13,13 H21 V21 H13 Z", "Dashboard", delegate { Collapse(); Dashboard(); }, 2), 2);
        Put(g, Tile(SpeakerData, "Sound", delegate { Collapse(); Process.Start("ms-settings:sound"); }, 3), 3);
        body.Children.Add(g);
        return body;
    }
    Border Tile(string icon, string label, Action click, int col)
    {
        StackPanel p = new StackPanel(); p.HorizontalAlignment = HorizontalAlignment.Center; p.VerticalAlignment = VerticalAlignment.Center;
        Path ic = Icon(icon, 20, White); ic.Margin = new Thickness(0, 0, 0, 6); p.Children.Add(ic);
        TextBlock t = Text(label, 11.5, White, FontWeights.Normal); t.HorizontalAlignment = HorizontalAlignment.Center; p.Children.Add(t);
        Border b = new Border(); b.Height = 70; b.CornerRadius = new CornerRadius(14); b.Background = Soft; b.Child = p; b.Cursor = Cursors.Hand; b.Margin = new Thickness(col == 0 ? 0 : 4, 0, col == 3 ? 0 : 4, 0);
        b.MouseEnter += delegate { b.Background = Track_; }; b.MouseLeave += delegate { b.Background = Soft; b.Opacity = 1; };
        b.MouseLeftButtonDown += delegate(object s, MouseButtonEventArgs e) { e.Handled = true; b.Opacity = 0.6; };
        b.MouseLeftButtonUp += delegate(object s, MouseButtonEventArgs e) { e.Handled = true; b.Opacity = 1; Safe(click); };
        return b;
    }

    // ------------------------------------------------------------ switching screens
    bool SwipeOn() { return Swipe && pages.Count > 1; }
    string CurId() { return pages.Count > 0 ? pages[cur].Id : ""; }
    TranslateTransform TX(IslandPage p) { return (TranslateTransform)p.Host.RenderTransform; }

    // which screens are on (PageList from the dashboard), and the little dots under them
    void ConfigurePages()
    {
        string was = CurId();
        pages.Clear();
        string[] want = (PageList ?? "").Split(',');
        foreach (IslandPage p in catalog) if (Array.IndexOf(want, p.Id) >= 0) pages.Add(p);
        if (pages.Count == 0) pages.Add(catalog[0]);
        foreach (IslandPage p in catalog) { p.Host.BeginAnimation(OpacityProperty, null); p.Host.Opacity = 1; TX(p).BeginAnimation(TranslateTransform.XProperty, null); TX(p).X = 0; }
        leaving = null; dragNb = -1; cur = 0;
        for (int i = 0; i < pages.Count; i++) if (pages[i].Id == was) cur = i;
        foreach (IslandPage p in catalog)
        {
            p.Host.Visibility = p == pages[cur] ? Visibility.Visible : Visibility.Collapsed;
            p.Body.Margin = new Thickness(18, p.Id == "mixer" ? 12 : 14, 18, pages.Count > 1 ? 24 : 14);
        }
        BuildDots(); UpdateDots(false);
    }
    void BuildDots()
    {
        dotsBox.Children.Clear();
        dotsBox.Visibility = pages.Count > 1 ? Visibility.Visible : Visibility.Collapsed;
        for (int i = 0; i < pages.Count; i++)
        {
            int to = i;
            Border hit = new Border(); hit.Background = Brushes.Transparent; hit.Padding = new Thickness(3, 3, 3, 2); hit.Cursor = Cursors.Hand;
            Border dot = new Border(); dot.Width = 5; dot.Height = 5; dot.CornerRadius = new CornerRadius(2.5); dot.Background = Faint; hit.Child = dot;
            hit.MouseLeftButtonDown += delegate(object s, MouseButtonEventArgs e) { e.Handled = true; };
            hit.MouseLeftButtonUp += delegate(object s, MouseButtonEventArgs e) { e.Handled = true; GoTo(to); };
            dotsBox.Children.Add(hit);
        }
    }
    void UpdateDots(bool animate)
    {
        for (int i = 0; i < dotsBox.Children.Count; i++)
        {
            Border dot = (Border)((Border)dotsBox.Children[i]).Child; bool on = i == cur;
            dot.Background = on ? White : Faint;
            double w = on ? 14 : 5;
            if (animate) dot.BeginAnimation(WidthProperty, new DoubleAnimation(w, TimeSpan.FromMilliseconds(180)) { EasingFunction = new CubicEase { EasingMode = EasingMode.EaseOut } });
            else { dot.BeginAnimation(WidthProperty, null); dot.Width = w; }
        }
    }
    void Reset(IslandPage p, bool hide)
    {
        p.Host.BeginAnimation(OpacityProperty, null); p.Host.Opacity = 1;
        TX(p).BeginAnimation(TranslateTransform.XProperty, null); TX(p).X = 0;
        if (hide) p.Host.Visibility = Visibility.Collapsed;
    }
    void FinishSlide()                                            // whatever was sliding stops where it should be
    {
        foreach (IslandPage p in catalog) if (p.Host == leaving) Reset(p, true);
        leaving = null;
        if (dragNb >= 0 && dragNb < pages.Count && dragNb != cur) Reset(pages[dragNb], true);
        dragNb = -1;
        if (pages.Count > 0) Reset(pages[cur], false);
    }
    void Slide(FrameworkElement el, double from, double to, double fadeFrom, double fadeTo, int ms, int delay)
    {
        TranslateTransform t = (TranslateTransform)el.RenderTransform;
        IEasingFunction ease = new CubicEase { EasingMode = EasingMode.EaseOut };
        t.BeginAnimation(TranslateTransform.XProperty, new DoubleAnimation(from, to, TimeSpan.FromMilliseconds(ms)) { EasingFunction = ease });
        el.BeginAnimation(OpacityProperty, new DoubleAnimation(fadeFrom, fadeTo, TimeSpan.FromMilliseconds(Math.Max(60, ms - delay))) { BeginTime = TimeSpan.FromMilliseconds(delay) });
    }
    void Settle(FrameworkElement gone, int ms)
    {
        DispatcherTimer t = new DispatcherTimer(); t.Interval = TimeSpan.FromMilliseconds(ms);
        t.Tick += delegate { t.Stop(); if (leaving == gone) FinishSlide(); };
        t.Start();
    }
    void GoTo(int to) { SlideTo(to, 0, double.NaN, 1, 0); }
    void Step(int dir) { GoTo(cur + dir); }
    // the open screen slides out and the next one slides in (also finishes a drag: outFrom / inFrom are where they are now)
    void SlideTo(int to, double outFrom, double inFrom, double outOpacity, double inOpacity)
    {
        if (to < 0 || to >= pages.Count || to == cur) return;
        FinishSlide();
        IslandPage a = pages[cur], b = pages[to]; int dir = to > cur ? 1 : -1;
        if (double.IsNaN(inFrom)) inFrom = dir * PageW;
        cur = to; switchAt = Environment.TickCount;
        if (Trace) Log("page " + b.Id);
        b.Host.Visibility = Visibility.Visible; leaving = a.Host;
        Slide(a.Host, outFrom, -dir * PageW, outOpacity, 0, 300, 0);
        Slide(b.Host, inFrom, 0, inOpacity, 1, 300, 40);
        Settle(a.Host, 330);
        UpdateDots(true);
        if (b.Shown != null) Safe(b.Shown);
        Fill(); Apply(true);
    }
    void ShowPage(string id)                                      // at once, no animation (when the island opens, preview)
    {
        for (int i = 0; i < pages.Count; i++)
            if (pages[i].Id == id)
            {
                FinishSlide(); foreach (IslandPage p in catalog) p.Host.Visibility = Visibility.Collapsed;
                cur = i; pages[i].Host.Visibility = Visibility.Visible; UpdateDots(false); if (pages[i].Shown != null) Safe(pages[i].Shown); return;
            }
    }
    void HomePage()                                               // the screen the island opens on after it was closed for a while
    {
        string[] order = media.Has ? new string[] { "now", "today", "mixer", "quick" } : new string[] { "today", "now", "mixer", "quick" };
        foreach (string id in order) foreach (IslandPage p in pages) if (p.Id == id) { ShowPage(id); return; }
    }

    // ---- dragging with a finger or the mouse: the screen follows, and the next one comes in beside it
    void SwipeBegin(double px) { if (!SwipeOn()) return; swipeDown = true; swiping = false; swipeX0 = px; swipeT0 = Environment.TickCount; }
    void SwipeMove(double px)
    {
        if (!swipeDown) return;
        double dx = px - swipeX0;
        if (!swiping)
        {
            if (Math.Abs(dx) < 8) return;
            swiping = true; dragging = true; FinishSlide(); if (live) expandedView.CaptureMouse();
        }
        double W = PageW; int nb = dx < 0 ? cur + 1 : cur - 1; bool ok = nb >= 0 && nb < pages.Count;
        double x = ok ? Math.Max(-W, Math.Min(W, dx)) : dx * 0.25;                // past the first or last screen it only stretches a little
        if (dragNb != nb && dragNb >= 0 && dragNb < pages.Count && dragNb != cur) Reset(pages[dragNb], true);
        dragNb = ok ? nb : -1;
        IslandPage c = pages[cur];
        c.Host.BeginAnimation(OpacityProperty, null); TX(c).BeginAnimation(TranslateTransform.XProperty, null);
        TX(c).X = x; c.Host.Opacity = Math.Max(0.15, 1 - 0.85 * Math.Abs(x) / W);
        if (ok)
        {
            IslandPage n = pages[nb]; n.Host.Visibility = Visibility.Visible;
            n.Host.BeginAnimation(OpacityProperty, null); TX(n).BeginAnimation(TranslateTransform.XProperty, null);
            TX(n).X = x + (dx < 0 ? W : -W); n.Host.Opacity = Math.Max(0.15, Math.Abs(x) / W);
        }
    }
    void SwipeEnd(double upX)
    {
        bool was = swiping; swipeDown = false; swiping = false;
        if (!was) return;
        dragging = false; if (expandedView.IsMouseCaptured) expandedView.ReleaseMouseCapture();
        if (!pill.IsMouseOver) leave.Start();
        double W = PageW; IslandPage c = pages[cur]; double dx = TX(c).X;
        double ms = Math.Max(1, unchecked(Environment.TickCount - swipeT0)), speed = Math.Abs(upX - swipeX0) / ms;
        int nb = dragNb; bool ok = nb >= 0 && nb < pages.Count && nb != cur;
        bool commit = ok && (Math.Abs(dx) > 70 || (speed > 0.5 && Math.Abs(dx) > 24));
        if (commit)
        {
            double nbX = TX(pages[nb]).X, o1 = c.Host.Opacity, o2 = pages[nb].Host.Opacity; dragNb = -1;
            SlideTo(nb, dx, nbX, o1, o2); return;
        }
        Slide(c.Host, dx, 0, c.Host.Opacity, 1, 220, 0);                          // not far enough: it springs back
        if (ok)
        {
            IslandPage n = pages[nb]; dragNb = -1; leaving = n.Host;
            Slide(n.Host, TX(n).X, dx < 0 ? W : -W, n.Host.Opacity, 0, 220, 0); Settle(n.Host, 250);
        }
    }
    // touchpad: two fingers sideways = horizontal wheel; a mouse wheel turns the screens too. One step per gesture.
    void Wheel(int delta, bool horizontal)
    {
        if (!expanded || !SwipeOn() || swiping) return;
        int now = Environment.TickCount;
        if (unchecked(now - wheelAt) > 220) { wheelAcc = 0; wheelLocked = false; }
        wheelAt = now;
        int d = horizontal ? delta : -delta;                       // right, or wheel down = next
        if (Math.Abs(delta) >= 120)                                // one notch of a real wheel = one screen, not faster than 6 a second
        {
            if (unchecked(now - switchAt) > 160) Step(d > 0 ? 1 : -1);
            return;
        }
        if (wheelLocked) return;                                   // the rest of the same swipe (it keeps rolling a moment)
        wheelAcc += d;
        if (Math.Abs(wheelAcc) >= 60) { Step(wheelAcc > 0 ? 1 : -1); wheelAcc = 0; wheelLocked = true; }
    }

    void Round()
    {
        double h = pill.ActualHeight > 0 ? pill.ActualHeight : pill.Height, w = pill.ActualWidth > 0 ? pill.ActualWidth : pill.Width;
        double r = Math.Min(h / 2, 30);
        pill.CornerRadius = new CornerRadius(r);
        layers.Clip = new RectangleGeometry(new Rect(0, 0, Math.Max(0, w - 2), Math.Max(0, h - 2)), Math.Max(0, r - 1), Math.Max(0, r - 1));
    }
    void Safe(Action a) { try { a(); } catch (Exception ex) { Log(ex.Message); } }
    void Log(string s) { try { if (LogPath != null) File.AppendAllText(LogPath, DateTime.Now.ToString("s") + " " + s + Environment.NewLine); } catch { } }
    void Dashboard()
    {
        try { EventWaitHandle.OpenExisting("DeskWidgets.Dashboard").Set(); }
        catch { Process.Start(Environment.GetFolderPath(Environment.SpecialFolder.System) + "\\wscript.exe", "\"" + System.IO.Path.Combine(BaseDir, "launch-dashboard.vbs") + "\""); }
    }

    // ------------------------------------------------------------ state
    void Open()
    {
        if (expanded) return;
        if (unchecked(Environment.TickCount - closedAt) > 8000) HomePage();           // closed for a while: start again on the first screen
        expanded = true; Fill();
        IslandPage p = pages[cur]; if (p.Shown != null) Safe(p.Shown);
        Apply(true);
    }
    void Collapse()
    {
        if (expanded) { closedAt = Environment.TickCount; Mixer.Release(mixApps); mixApps = null; mixKeys = ""; }     // let go of the audio sessions while closed
        expanded = false; Apply(true);
    }
    bool TimerRunning() { return timerEnd > DateTime.MinValue; }
    void StartTimer(TimeSpan len) { timerLen = len; timerEnd = DateTime.UtcNow + len; timerDone = false; Fill(); Apply(true); }

    bool ShowsMedia() { return media.Has && (media.Playing || (DateTime.UtcNow - pausedSince).TotalSeconds < 30); }

    Mode Decide()
    {
        if (full && !expanded) return Mode.Hidden;
        if (OverApps == "home" && !home && !expanded) return Mode.Hidden;
        if (expanded) return Mode.Expanded;
        if (timerDone) return Mode.Note;
        if (DateTime.UtcNow < activityUntil) return activity;
        if (tucked && OverApps == "tuck") return Mode.Tucked;
        if (ShowsMedia() || TimerRunning()) return Mode.Compact;
        return Mode.Idle;
    }

    FrameworkElement ViewOf(Mode m)
    {
        if (m == Mode.Idle) return idleView; if (m == Mode.Compact) return compactView; if (m == Mode.Volume) return volumeView;
        if (m == Mode.Note) return noteView; if (m == Mode.Track) return trackView; if (m == Mode.Expanded) return expandedView; return null;
    }
    Size SizeOf(Mode m)
    {
        if (m == Mode.Tucked) return new Size(112, 7);
        if (m == Mode.Compact) return new Size(302, 32);
        if (m == Mode.Volume) return new Size(292, 34);
        if (m == Mode.Note) return new Size(282, 34);
        if (m == Mode.Track) return new Size(342, 52);
        if (m == Mode.Expanded)
        {
            expandedView.Visibility = Visibility.Visible; FrameworkElement pg = pages[cur].Host;       // as tall as the screen that is open
            pg.Measure(new Size(PageW, double.PositiveInfinity)); return new Size(ExpW, Math.Ceiling(pg.DesiredSize.Height) + 2);
        }
        return new Size(152, 28);
    }

    void Apply(bool animate)
    {
        Mode m = Decide();
        Size s = SizeOf(m);
        bool same = (m == mode);
        if (same && Math.Abs(s.Height - target.Height) < 0.5 && Math.Abs(s.Width - target.Width) < 0.5) { Animations(); return; }
        Mode was = mode; mode = m; target = s;
        if (m == Mode.Hidden) { if (live) Visibility = Visibility.Hidden; Animations(); return; }
        if (live && was == Mode.Hidden) Visibility = Visibility.Visible;
        bool grow = s.Width * s.Height > pill.ActualWidth * pill.ActualHeight;
        if (animate)
        {
            IEasingFunction ease = grow ? (IEasingFunction)new BackEase { Amplitude = 0.28, EasingMode = EasingMode.EaseOut } : new CubicEase { EasingMode = EasingMode.EaseOut };
            TimeSpan d = TimeSpan.FromMilliseconds(grow ? 260 : 190);
            pill.BeginAnimation(WidthProperty, new DoubleAnimation(s.Width, d) { EasingFunction = ease });
            pill.BeginAnimation(HeightProperty, new DoubleAnimation(s.Height, d) { EasingFunction = ease });
        }
        else { pill.BeginAnimation(WidthProperty, null); pill.BeginAnimation(HeightProperty, null); pill.Width = s.Width; pill.Height = s.Height; }
        if (!same)
        {
            FrameworkElement show = ViewOf(m);
            foreach (FrameworkElement v in new FrameworkElement[] { idleView, compactView, volumeView, noteView, trackView, expandedView })
            {
                v.BeginAnimation(OpacityProperty, null);
                if (v == show)
                {
                    v.Visibility = Visibility.Visible;
                    if (animate) { v.Opacity = 0; v.BeginAnimation(OpacityProperty, new DoubleAnimation(0, 1, TimeSpan.FromMilliseconds(150)) { BeginTime = TimeSpan.FromMilliseconds(40) }); v.Opacity = 0; }
                    else v.Opacity = 1;
                    v.IsHitTestVisible = true;
                }
                else { v.Opacity = 0; v.Visibility = Visibility.Collapsed; v.IsHitTestVisible = false; }
            }
            pill.BorderBrush = m == Mode.Tucked ? (media.Playing ? new SolidColorBrush(accent) : Track_) : Frozen("#24FFFFFF");
        }
        if (m == Mode.Expanded && !animate) { }
        Animations();
    }
    Size target = new Size(0, 0);

    // the equalizers move only while something plays and they are on screen
    void Animations()
    {
        bool c = mode == Mode.Compact && media.Playing, e = mode == Mode.Expanded && media.Playing;
        if (c != eqCompact) { eqCompact = c; Eq(cEq, c); }
        if (e != eqExpanded) { eqExpanded = e; Eq(eEq, e); }
    }

    static string Clock(TimeSpan t) { return t.TotalHours >= 1 ? string.Format("{0}:{1:00}:{2:00}", (int)t.TotalHours, t.Minutes, t.Seconds) : string.Format("{0}:{1:00}", (int)t.TotalMinutes, t.Seconds); }

    void Progress()
    {
        bool has = media.Duration.TotalSeconds > 1;
        ePos.Text = has ? Clock(media.Now()) : "--:--"; eDur.Text = has ? Clock(media.Duration) : "--:--";
        SetFill(eSeek, eFill, has ? media.Now().TotalSeconds / media.Duration.TotalSeconds : 0);
    }

    void Fill()
    {
        DateTime n = DateTime.Now;
        string time = n.ToString(CultureInfo.CurrentCulture.DateTimeFormat.ShortTimePattern);
        idleTime.Text = time; eClock.Text = time; eDate.Text = n.ToString("dddd, d MMMM");
        Win.PWR p; bool ok = Win.GetSystemPowerStatus(out p);
        bool battery = ok && (p.flag & 128) == 0 && p.pct <= 100;
        idleBattery.Text = battery ? p.pct + "%" : ""; idleBattery.Foreground = battery && p.ac == 1 ? Green : battery && p.pct <= 20 ? Red : Dim;
        if (expanded)
        {
            int ram = Win.Ram();
            stCpu.Value.Text = cpuNow + "%"; SetFill(stCpu.Bar, stCpu.Fill, cpuNow / 100.0);
            stRam.Value.Text = ram + "%"; SetFill(stRam.Bar, stRam.Fill, ram / 100.0);
            stBat.Value.Text = battery ? p.pct + "%" : "Plugged in"; stBat.Bar.Visibility = battery ? Visibility.Visible : Visibility.Hidden;
            stBat.Value.Foreground = battery && p.ac == 1 ? Green : battery && p.pct <= 20 ? Red : White; SetFill(stBat.Bar, stBat.Fill, battery ? p.pct / 100.0 : 0);
        }

        eMedia.Visibility = media.Has ? Visibility.Visible : Visibility.Collapsed; ePlaceholder.Visibility = media.Has ? Visibility.Collapsed : Visibility.Visible;
        eTitle.Text = media.Title; eArtist.Text = media.Artist.Length > 0 ? media.Artist : media.App; eApp.Text = media.Artist.Length > 0 ? media.App : "";
        ePlayIcon.Data = Geometry.Parse(media.Playing ? PauseData : PlayData);
        ePrev.Opacity = media.CanPrev ? 1 : 0.35; eNext.Opacity = media.CanNext ? 1 : 0.35;
        tTitle.Text = media.Title; tArtist.Text = media.Artist.Length > 0 ? media.Artist : media.App;
        Progress();

        TimeSpan left = TimerRunning() ? timerEnd - DateTime.UtcNow : TimeSpan.Zero;
        if (left < TimeSpan.Zero) left = TimeSpan.Zero;
        string tleft = Clock(TimeSpan.FromSeconds(Math.Ceiling(left.TotalSeconds)));
        eTimers.Visibility = TimerRunning() ? Visibility.Hidden : Visibility.Visible; eCancel.Visibility = TimerRunning() ? Visibility.Visible : Visibility.Collapsed;
        eTimerText.Text = tleft;
        cRingBox.Visibility = TimerRunning() ? Visibility.Visible : Visibility.Collapsed;
        if (TimerRunning()) cRing.Data = Ring(8, 8, 6.8, timerLen.TotalSeconds > 0 ? left.TotalSeconds / timerLen.TotalSeconds : 0);
        bool m = ShowsMedia();
        cArt.Visibility = m ? Visibility.Visible : Visibility.Hidden;
        ((FrameworkElement)cRight.Children[1]).Visibility = m ? Visibility.Visible : Visibility.Collapsed;
        cText.Text = TimerRunning() ? (m ? tleft + "  ·  " + media.Title : "Timer  " + tleft) : media.Title;
        if (timerDone) { noteDot.Background = Orange; noteText.Text = "Timer finished"; noteSub.Text = "click to close"; }

        float vl; bool mu; if (expanded && !dragging && Vol.Read(out vl, out mu)) ExpandedVolume(vl, mu);
        Animations();
    }
    static Geometry Ring(double cx, double cy, double r, double f)
    {
        f = Math.Max(0.001, Math.Min(0.999, f)); double a = f * 2 * Math.PI;
        StreamGeometry g = new StreamGeometry();
        using (StreamGeometryContext c = g.Open()) { c.BeginFigure(new Point(cx, cy - r), false, false); c.ArcTo(new Point(cx + r * Math.Sin(a), cy - r * Math.Cos(a)), new Size(r, r), 0, f > 0.5, SweepDirection.Clockwise, true, false); }
        g.Freeze(); return g;
    }

    void ExpandedVolume(float level, bool mute)
    {
        foreach (VolUi u in masters)
        {
            SetFill(u.Bar, u.Fill, mute ? 0 : level); u.Pct.Text = mute ? "Mute" : (int)Math.Round(level * 100) + "%";
            u.Icon.Data = Geometry.Parse(mute ? MutedData : SpeakerData);
        }
        if (mixMaster != null) ShowRow(mixMaster, level, mute, true);
    }
    void Volume(float level, bool mute)
    {
        vIcon.Data = Geometry.Parse(mute ? MutedData : SpeakerData); vPct.Text = mute ? "Mute" : (int)Math.Round(level * 100) + "%";
        SetFill(vBar, vFill, mute ? 0 : level); ExpandedVolume(level, mute);
    }
    void Drag(double x, Grid bar)
    {
        float f = (float)Math.Max(0, Math.Min(1, x / Math.Max(1, bar.ActualWidth)));
        Vol.Mute(false); Vol.Set(f); lastVol = f; lastMute = false; ExpandedVolume(f, false);
    }

    void Show(Mode kind, double seconds) { activity = kind; activityUntil = DateTime.UtcNow.AddSeconds(seconds); Apply(true); }
    void Note(string text, string sub, Brush dot, double seconds) { if (timerDone) return; noteText.Text = text; noteSub.Text = sub; noteDot.Background = dot; Show(Mode.Note, seconds); }

    // ------------------------------------------------------------ media
    void OnMedia(MediaState m)
    {
        bool wasPlaying = media.Playing;
        if (wasPlaying && !m.Playing) pausedSince = DateTime.UtcNow;
        byte[] old = media.Art;
        media = m;
        if (!ReferenceEquals(old, m.Art)) SetArt(m.Art);
        string key = m.Has ? m.Title + "|" + m.Artist : "";
        bool changed = key != trackKey; trackKey = key;
        Fill();
        if (changed && !firstMedia && m.Has && m.Playing && ShowTrack && !expanded) Show(Mode.Track, 3.2); else Apply(true);
        firstMedia = false;
    }
    void SetArt(byte[] data)
    {
        BitmapImage bi = null;
        if (data != null && data.Length > 0)
        {
            try { bi = new BitmapImage(); bi.BeginInit(); bi.CacheOption = BitmapCacheOption.OnLoad; bi.DecodePixelWidth = 160; bi.StreamSource = new MemoryStream(data); bi.EndInit(); bi.Freeze(); }
            catch { bi = null; }
        }
        cImg.ImageSource = bi; tImg.ImageSource = bi; eImg.ImageSource = bi;
        accent = Accent(bi);
        SolidColorBrush b = new SolidColorBrush(accent); b.Freeze();
        foreach (Rectangle r in cEq) r.Fill = b; foreach (Rectangle r in eEq) r.Fill = b;
    }
    // a bright tint taken from the album art
    static Color Accent(BitmapSource bi)
    {
        Color fallback = Color.FromRgb(120, 220, 140);
        if (bi == null) return fallback;
        try
        {
            FormatConvertedBitmap f = new FormatConvertedBitmap(bi, PixelFormats.Bgra32, null, 0);
            int w = f.PixelWidth, h = f.PixelHeight; byte[] px = new byte[w * h * 4]; f.CopyPixels(px, w * 4, 0);
            double r = 0, g = 0, b = 0, n = 0;
            for (int i = 0; i < px.Length; i += 4 * 7)
            {
                double mx = Math.Max(px[i], Math.Max(px[i + 1], px[i + 2])), mn = Math.Min(px[i], Math.Min(px[i + 1], px[i + 2]));
                double wgt = (mx - mn) * (mx - mn) + 1; b += px[i] * wgt; g += px[i + 1] * wgt; r += px[i + 2] * wgt; n += wgt;
            }
            r /= n; g /= n; b /= n; double top = Math.Max(r, Math.Max(g, b)); if (top < 1) return fallback;
            double k = 255 / top; r *= k; g *= k; b *= k;
            return Color.FromRgb((byte)(r * 0.8 + 51), (byte)(g * 0.8 + 51), (byte)(b * 0.8 + 51));
        }
        catch { return fallback; }
    }

    // ------------------------------------------------------------ running
    protected override void OnSourceInitialized(EventArgs e)
    {
        base.OnSourceInitialized(e);
        hwnd = new WindowInteropHelper(this).Handle;
        int ex = Win.GetWindowLong(hwnd, -20);
        Win.SetWindowLong(hwnd, -20, ex | 0x80 | 0x08000000);              // tool window (not in Alt+Tab), never takes focus
        HwndSource.FromHwnd(hwnd).AddHook(Hook);
        Win.AddClipboardFormatListener(hwnd);
    }
    IntPtr Hook(IntPtr h, int msg, IntPtr w, IntPtr l, ref bool handled)
    {
        if (msg == 0x031D && ShowCopied && !expanded)                       // something was copied (the content is never read)
        {
            if (unchecked(Environment.TickCount - clipAt) > 900) Safe(delegate { Note("Copied", "to clipboard", Green, 1.2); });
            clipAt = Environment.TickCount;
        }
        if ((msg == 0x020A || msg == 0x020E) && expanded && SwipeOn() && pill.IsMouseOver)         // mouse wheel / sideways touchpad swipe
        {
            int delta = unchecked((short)((w.ToInt64() >> 16) & 0xFFFF));
            Safe(delegate { Wheel(delta, msg == 0x020E); }); handled = true;
        }
        return IntPtr.Zero;
    }

    public void Begin()
    {
        ownPid = (uint)Process.GetCurrentProcess().Id; Mixer.OwnPid = ownPid; Win.Cpu(); ConfigurePages();
        clipAt = Environment.TickCount;
        float l; bool m; if (Vol.Read(out l, out m)) { lastVol = l; lastMute = m; }
        Fill(); Apply(false);
        Show();
        watcher = new MediaWatcher(); watcher.LogPath = LogPath;
        watcher.Changed += delegate(MediaState s) { Dispatcher.BeginInvoke(new Action(delegate { Safe(delegate { OnMedia(s); }); })); };
        watcher.Start();
        NetworkChange.NetworkAvailabilityChanged += delegate(object s, NetworkAvailabilityEventArgs e)
        {
            bool up = e.IsAvailable;
            Dispatcher.BeginInvoke(new Action(delegate { Safe(delegate { Note(up ? "Back online" : "Offline", "network", up ? Green : Red, 2.5); }); }));
        };
        fast = new DispatcherTimer(); fast.Interval = TimeSpan.FromMilliseconds(120);
        fast.Tick += delegate { Safe(Tick); };
        fast.Start();
    }
    public void End() { if (fast != null) fast.Stop(); Close(); }
    public void Settings(string overApps, bool volume, bool copied, bool track, string pageList, bool swipe)
    {
        OverApps = overApps; ShowVolume = volume; ShowCopied = copied; ShowTrack = track; Swipe = swipe;
        if (pageList != PageList) { PageList = pageList; ConfigurePages(); }
        mode = Mode.None; Apply(true);
    }

    void Tick()
    {
        tick++;
        float l; bool m;
        if (!dragging && Vol.Read(out l, out m))
        {
            if (lastVol >= 0 && (Math.Abs(l - lastVol) > 0.004 || m != lastMute)) { Volume(l, m); if (ShowVolume && !expanded && !timerDone) Show(Mode.Volume, 1.4); }
            lastVol = l; lastMute = m;
        }
        if (tick % 2 == 0) Surroundings();
        if (tick % 8 == 2) cpuNow = Win.Cpu();
        if (TimerRunning() && DateTime.UtcNow >= timerEnd) { timerEnd = DateTime.MinValue; timerDone = true; System.Media.SystemSounds.Asterisk.Play(); Fill(); }
        if (tick % 4 == 0 && (expanded || TimerRunning())) Fill();
        if (expanded && tick % 5 == 1 && CurId() == "mixer" && !swiping) RefreshMixer();
        if (tick % 8 == 0) { if (!expanded && !TimerRunning()) Fill(); Power(); }
        if (tick % 16 == 0 && watcher != null && media.Has) watcher.Refresh();      // some players forget to announce changes
        if (tick % 8 == 4 && mode != Mode.Hidden) Win.SetWindowPos(hwnd, new IntPtr(-1), 0, 0, 0, 0, 0x13);      // stay on top
        if (expanded && !pill.IsMouseOver && !dragging && !leave.IsEnabled) leave.Start();
        Apply(true);
    }

    void Power()
    {
        Win.PWR p; if (!Win.GetSystemPowerStatus(out p) || (p.flag & 128) != 0 || p.pct > 100) return;
        if (lastAc >= 0 && p.ac != lastAc) Note(p.ac == 1 ? "Charging" : "On battery", p.pct + "%", p.ac == 1 ? Green : Orange, 2.5);
        lastAc = p.ac;
        if (p.ac == 0 && p.pct <= 20 && !warnedLow) { warnedLow = true; Note("Battery low", p.pct + "%", Red, 5); }
        if (p.ac == 1 || p.pct > 25) warnedLow = false;
    }

    // is the desktop in front, is an app under the island, or is something full screen?
    void Surroundings()
    {
        IntPtr h = Win.GetForegroundWindow();
        bool nowHome = true, nowFull = false, nowTuck = false;
        int q; if (Win.SHQueryUserNotificationState(out q) == 0 && (q == 3 || q == 4)) nowFull = true;
        if (h != IntPtr.Zero)
        {
            uint pid; Win.GetWindowThreadProcessId(h, out pid);
            StringBuilder cls = new StringBuilder(128); Win.GetClassName(h, cls, 128); string c = cls.ToString();
            int cloaked = 0; Win.DwmGetWindowAttribute(h, 14, out cloaked, 4);
            if (pid != ownPid && c != "Progman" && c != "WorkerW" && c != "Shell_TrayWnd" && cloaked == 0 && !Win.IsIconic(h))
            {
                Win.RECT r;
                if (Win.GetWindowRect(h, out r))
                {
                    PresentationSource src = PresentationSource.FromVisual(this); double sc = src != null ? src.CompositionTarget.TransformToDevice.M11 : 1;
                    double sw = SystemParameters.PrimaryScreenWidth * sc, sh = SystemParameters.PrimaryScreenHeight * sc;
                    nowHome = false;
                    if (Win.IsZoomed(h)) nowTuck = r.L < sw / 2 && r.R > sw / 2 && r.T < 40 * sc;
                    else if (r.L <= 0 && r.T <= 0 && r.R >= sw && r.B >= sh) nowFull = true;
                    else nowTuck = r.T < 32 * sc && r.B > 0 && r.L < sw / 2 + 90 * sc && r.R > sw / 2 - 90 * sc;
                }
            }
        }
        home = nowHome; full = nowFull; tucked = nowTuck;
    }

    // ------------------------------------------------------------ preview image (no window on screen, made-up data)
    public static void RenderPng(string path)
    {
        string[] states = { "idle", "compact", "volume", "copied", "track", "expanded", "today", "mixer", "quick", "noMusic", "tucked" };
        List<RenderTargetBitmap> shots = new List<RenderTargetBitmap>(); List<int> heights = new List<int>();
        byte[] art = DemoArt(); double total = 0;
        foreach (string st in states)
        {
            Island s = new Island(); s.live = false; s.demoMix = true;
            MediaState m = new MediaState();
            bool music = st != "idle" && st != "noMusic" && st != "copied" && st != "volume";
            if (music) { m.Has = true; m.Playing = true; m.Title = "Blinding Lights"; m.Artist = "The Weeknd"; m.App = "Spotify"; m.Duration = TimeSpan.FromSeconds(200); m.Position = TimeSpan.FromSeconds(74); m.Stamp = DateTime.UtcNow; m.CanNext = m.CanPrev = m.CanSeek = true; m.Art = art; }
            s.media = m; s.SetArt(m.Art);
            s.expanded = st == "expanded" || st == "today" || st == "mixer" || st == "quick" || st == "noMusic"; s.tucked = st == "tucked";
            if (s.expanded) s.ShowPage(st == "expanded" || st == "noMusic" ? "now" : st);
            if (st == "volume") { s.activity = Mode.Volume; s.activityUntil = DateTime.UtcNow.AddMinutes(1); }
            if (st == "track") { s.activity = Mode.Track; s.activityUntil = DateTime.UtcNow.AddMinutes(1); }
            if (st == "copied") { s.activity = Mode.Note; s.activityUntil = DateTime.UtcNow.AddMinutes(1); s.noteText.Text = "Copied"; s.noteSub.Text = "to clipboard"; s.noteDot.Background = Green; }
            s.cpuNow = 23;
            s.Fill(); s.Apply(false);
            for (int pass = 0; pass < 3; pass++)
            {
                s.root.Measure(new Size(WinW, WinH)); s.root.Arrange(new Rect(0, 0, WinW, WinH)); s.root.UpdateLayout(); s.Fill(); s.Round();
                if (st == "mixer") s.RefreshMixer();
                s.Apply(false);
            }
            if (st == "volume") s.Volume(0.62f, false);
            if (s.expanded) s.ExpandedVolume(0.62f, false);
            if (st == "compact") { double[] hs = { 0.55, 0.95, 0.4, 0.75 }; for (int k = 0; k < 4; k++) ((ScaleTransform)s.cEq[k].RenderTransform).BeginAnimation(ScaleTransform.ScaleYProperty, null); s.eqCompact = false; for (int k = 0; k < 4; k++) ((ScaleTransform)s.cEq[k].RenderTransform).ScaleY = hs[k]; }
            s.root.UpdateLayout();
            int h = (int)Math.Ceiling(s.target.Height) + 12;
            RenderTargetBitmap one = new RenderTargetBitmap((int)WinW, h, 96, 96, PixelFormats.Pbgra32);
            one.Render(s.root); shots.Add(one); heights.Add(h); total += h + 10;
        }
        DrawingVisual sheet = new DrawingVisual();
        using (DrawingContext dc = sheet.RenderOpen())
        {
            dc.DrawRectangle(new LinearGradientBrush(Color.FromRgb(38, 52, 74), Color.FromRgb(92, 74, 92), 70), null, new Rect(0, 0, WinW, total));
            double y = 0;
            for (int i = 0; i < shots.Count; i++) { dc.DrawImage(shots[i], new Rect(0, y + 8, WinW, heights[i])); y += heights[i] + 10; }
        }
        RenderTargetBitmap rtb = new RenderTargetBitmap((int)WinW, (int)total, 96, 96, PixelFormats.Pbgra32);
        rtb.Render(sheet);
        PngBitmapEncoder enc = new PngBitmapEncoder(); enc.Frames.Add(BitmapFrame.Create(rtb));
        using (FileStream fs = File.Create(path)) enc.Save(fs);
    }
    static byte[] DemoArt()
    {
        DrawingVisual v = new DrawingVisual();
        using (DrawingContext dc = v.RenderOpen())
        {
            dc.DrawRectangle(new LinearGradientBrush(Color.FromRgb(214, 40, 70), Color.FromRgb(40, 10, 50), 55), null, new Rect(0, 0, 160, 160));
            dc.DrawEllipse(new SolidColorBrush(Color.FromArgb(150, 255, 150, 60)), null, new Point(100, 66), 40, 40);
        }
        RenderTargetBitmap r = new RenderTargetBitmap(160, 160, 96, 96, PixelFormats.Pbgra32); r.Render(v);
        PngBitmapEncoder e = new PngBitmapEncoder(); e.Frames.Add(BitmapFrame.Create(r));
        MemoryStream ms = new MemoryStream(); e.Save(ms); return ms.ToArray();
    }

    // media check for the self-test: says only whether something is there, never what
    public static string Probe(int waitMs)
    {
        ManualResetEvent got = new ManualResetEvent(false); MediaState last = null;
        MediaWatcher w = new MediaWatcher(); w.Changed += delegate(MediaState s) { last = s; got.Set(); };
        Stopwatch sw = Stopwatch.StartNew(); w.Start();
        if (!got.WaitOne(waitMs)) return "no answer from the Windows media service";
        float l; bool m; bool vol = Vol.Read(out l, out m);
        return "media service answered in " + sw.ElapsedMilliseconds + " ms; something loaded: " + last.Has + "; playing: " + last.Playing + "; art: " + (last.Art != null) + "; volume readable: " + vol + "\n" + MixerTest() + "\n" + ScreensTest();
    }
    // per-app volume check: counts only. It sets one app's volume to the value it already has and reads it back.
    static string MixerTest()
    {
        Stopwatch sw = Stopwatch.StartNew(); List<MixApp> apps = Mixer.Read(); long ms = sw.ElapsedMilliseconds;
        int active = 0, withIcon = 0; foreach (MixApp a in apps) { if (a.Active) active++; if (a.Icon != null) withIcon++; }
        string set = "no app to try";
        if (apps.Count > 0)
        {
            MixApp a = apps[0]; float before = a.Level, nudge = before > 0.5f ? before - 0.07f : before + 0.07f;
            int n1 = a.Vols.Count; Mixer.SetLevel(a, nudge); List<MixApp> again = Mixer.Read(); int n2 = 0; foreach (MixApp b0 in again) if (b0.Key == a.Key) n2 = b0.Vols.Count;
            float after = -1; foreach (MixApp b in again) if (b.Key == a.Key) after = b.Level;
            Mixer.SetLevel(a, before); Mixer.Release(apps); Mixer.Release(again);              // and put it back
            set = "changed by 7 points and read back: " + (Math.Abs(after - nudge) < 0.01f ? "ok" : "differs (sessions " + n1 + "/" + n2 + ", hr " + Mixer.LastHr + ": " + before + " -> " + nudge + " -> " + after + ")") + ", restored";
        }
        else Mixer.Release(apps);
        return "audio sessions: " + apps.Count + " listed (" + active + " playing, " + withIcon + " with an icon), read in " + ms + " ms; " + set;
    }
    // the screens: wheel, sideways swipe, one step per gesture, switched-off screens
    static string ScreensTest()
    {
        StringBuilder r = new StringBuilder();
        Island s = new Island(); s.live = false; s.expanded = true; s.Apply(false);
        r.Append("screens: " + s.pages.Count + " (");
        foreach (IslandPage p in s.pages) { s.ShowPage(p.Id); s.Fill(); s.Apply(false); r.Append(p.Id + " " + s.target.Height + "px "); }
        r.Append(")");
        s.ShowPage("now"); s.wheelAt = 0; s.switchAt = 0;
        s.Wheel(120, true); r.Append("; wheel right -> " + s.CurId());
        Thread.Sleep(200); s.Wheel(-120, true); r.Append(", left -> " + s.CurId());
        Thread.Sleep(200); s.Wheel(-120, false); r.Append(", wheel down -> " + s.CurId());
        Thread.Sleep(300); s.ShowPage("now"); s.wheelAt = 0;
        for (int i = 0; i < 10; i++) s.Wheel(15, true);
        r.Append("; one touchpad swipe moved to " + s.CurId());
        // dragging with the mouse or a finger: far enough = next screen, a short drag springs back, a quick flick counts, the ends only stretch
        s.ShowPage("now"); s.SwipeBegin(300); s.SwipeMove(260); s.SwipeMove(120); s.SwipeMove(40); s.SwipeEnd(40); r.Append("; drag left 260 -> " + s.CurId());
        s.SwipeBegin(100); s.SwipeMove(90); s.SwipeMove(70); Thread.Sleep(300); s.SwipeEnd(70); r.Append(", slow drag of 30 -> " + s.CurId());
        s.SwipeBegin(100); s.SwipeMove(80); s.SwipeEnd(70); r.Append(", quick flick of 30 -> " + s.CurId());
        s.SwipeBegin(100); s.SwipeMove(180); s.SwipeMove(260); s.SwipeEnd(260); r.Append(", drag right 160 -> " + s.CurId());
        s.ShowPage("now"); s.SwipeBegin(100); s.SwipeMove(150); s.SwipeMove(240); s.SwipeEnd(240); r.Append(", drag right on the first -> " + s.CurId());
        s.PageList = "now"; s.ConfigurePages(); s.wheelAt = 0; s.Wheel(120, true);
        r.Append("; one screen only: " + s.pages.Count + " stays on " + s.CurId() + ", dots hidden: " + (s.dotsBox.Visibility != Visibility.Visible));
        return r.ToString();
    }
}
