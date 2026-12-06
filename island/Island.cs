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

    static readonly Brush White = Frozen("#FFFFFFFF"), Dim = Frozen("#A6FFFFFF"), Faint = Frozen("#66FFFFFF"), Soft = Frozen("#1CFFFFFF"),
                          Track_ = Frozen("#2EFFFFFF"), Green = Frozen("#FF34C759"), Red = Frozen("#FFFF453A"), Orange = Frozen("#FFFF9F0A");
    static readonly FontFamily Font = new FontFamily("Segoe UI Variable Display, Segoe UI");

    static Brush Frozen(string hex) { SolidColorBrush b = new SolidColorBrush((Color)ColorConverter.ConvertFromString(hex)); b.Freeze(); return b; }

    // elements
    Grid root; Border pill; Grid layers;
    FrameworkElement idleView, compactView, volumeView, noteView, trackView; StackPanel expandedView;
    TextBlock idleTime, idleBattery;
    Border cArt, tArt, eArt; ImageBrush cImg, tImg, eImg;
    TextBlock cText, tTitle, tArtist, noteText, noteSub, vPct;
    Border noteDot; Grid vBar; Border vFill; Path vIcon;
    StackPanel cRight; Rectangle[] cEq, eEq; Path cRing; Grid cRingBox;
    // expanded
    FrameworkElement eMedia; TextBlock eTitle, eArtist, eApp, ePos, eDur, eVolPct, eDate, eClock, eStats; Border eFill, eVolFill; Grid eSeek, eVol; Path ePlayIcon, eVolIcon;
    Border ePrev, eNext; StackPanel eTimers; Border eCancel; TextBlock eTimerText; Grid eProgressRow;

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
        g.Children.Add(t); g.Children.Add(fill); return g;
    }
    static void SetFill(Grid g, Border fill, double f) { double w = g.ActualWidth > 0 ? g.ActualWidth : g.Width; if (double.IsNaN(w) || w <= 0) return; fill.Width = Math.Max(0, Math.Min(1, f)) * w; }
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
            v.HorizontalAlignment = HorizontalAlignment.Center; v.VerticalAlignment = v == expandedView ? VerticalAlignment.Top : VerticalAlignment.Center;
            v.Opacity = 0; v.Visibility = Visibility.Collapsed; layers.Children.Add(v);
        }

        enter = new DispatcherTimer(); enter.Interval = TimeSpan.FromMilliseconds(60);
        enter.Tick += delegate { enter.Stop(); if (pill.IsMouseOver) Open(); };
        leave = new DispatcherTimer(); leave.Interval = TimeSpan.FromMilliseconds(260);
        leave.Tick += delegate { leave.Stop(); if (!pill.IsMouseOver && !dragging) { expanded = false; Apply(true); } };
        pill.MouseEnter += delegate { leave.Stop(); if (!expanded) enter.Start(); };
        pill.MouseLeave += delegate { enter.Stop(); if (expanded) leave.Start(); };
        pill.MouseLeftButtonUp += delegate { if (timerDone) { timerDone = false; activityUntil = DateTime.MinValue; Apply(true); } else if (!expanded) Open(); };
    }

    void BuildExpanded()
    {
        expandedView = new StackPanel(); expandedView.Width = ExpW - 2;
        StackPanel body = new StackPanel(); body.Margin = new Thickness(18, 14, 18, 14); expandedView.Children.Add(body);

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
        eSeek = Slider_(4, out eFill); eSeek.Width = ExpW - 2 - 36 - 84;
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
        Rectangle sep = new Rectangle(); sep.Height = 1; sep.Fill = Soft; sep.Margin = new Thickness(0, 6, 0, 8); mediaBlock.Children.Add(sep);
        body.Children.Add(mediaBlock);

        // clock line
        Grid top = Cols("*", "Auto");
        StackPanel when = new StackPanel(); when.Orientation = Orientation.Horizontal;
        eClock = Text("", 22, White, FontWeights.Light); eDate = Text("", 12, Dim, FontWeights.Normal); eDate.Margin = new Thickness(10, 3, 0, 0);
        when.Children.Add(eClock); when.Children.Add(eDate);
        eStats = Text("", 11.5, Dim, FontWeights.Normal);
        Put(top, when, 0); Put(top, eStats, 1); body.Children.Add(top);

        // volume
        Grid vr = Cols(30.0, "*", 40.0); vr.Margin = new Thickness(0, 8, 0, 0);
        eVolIcon = Icon(SpeakerData, 14, White);
        Border mute = Button_(eVolIcon, 26, 26, delegate { float l; bool m; if (Vol.Read(out l, out m)) { Vol.Mute(!m); lastMute = !m; Volume(l, !m); } });
        mute.HorizontalAlignment = HorizontalAlignment.Left;
        eVol = Slider_(6, out eVolFill); eVol.Width = ExpW - 2 - 36 - 76; eVol.Margin = new Thickness(4, 0, 0, 0);
        eVol.MouseLeftButtonDown += delegate(object s, MouseButtonEventArgs e) { e.Handled = true; dragging = true; eVol.CaptureMouse(); Drag(e.GetPosition(eVol).X); };
        eVol.MouseMove += delegate(object s, MouseEventArgs e) { if (dragging) Drag(e.GetPosition(eVol).X); };
        eVol.MouseLeftButtonUp += delegate(object s, MouseButtonEventArgs e) { e.Handled = true; dragging = false; eVol.ReleaseMouseCapture(); if (!pill.IsMouseOver) leave.Start(); };
        eVol.LostMouseCapture += delegate { dragging = false; };
        eVolPct = Text("", 11.5, Dim, FontWeights.Normal); eVolPct.HorizontalAlignment = HorizontalAlignment.Right;
        Put(vr, mute, 0); Put(vr, eVol, 1); Put(vr, eVolPct, 2); body.Children.Add(vr);

        // quick actions
        StackPanel acts = new StackPanel(); acts.Orientation = Orientation.Horizontal; acts.Margin = new Thickness(0, 10, 0, 0);
        eTimers = new StackPanel(); eTimers.Orientation = Orientation.Horizontal;
        TextBlock tl = Text("Timer", 11.5, Faint, FontWeights.Normal); tl.Margin = new Thickness(0, 0, 8, 0); eTimers.Children.Add(tl);
        foreach (int m in new int[] { 5, 15, 25 }) { int mins = m; eTimers.Children.Add(Chip(mins + "m", delegate { StartTimer(TimeSpan.FromMinutes(mins)); })); }
        eTimerText = Text("", 13, Orange, FontWeights.SemiBold); eTimerText.Width = 62;
        StackPanel running = new StackPanel(); running.Orientation = Orientation.Horizontal; running.Children.Add(eTimerText);
        running.Children.Add(Chip("Cancel", delegate { timerEnd = DateTime.MinValue; timerDone = false; Fill(); Apply(true); }));
        eCancel = new Border(); eCancel.Child = running;
        StackPanel right = new StackPanel(); right.Orientation = Orientation.Horizontal; right.HorizontalAlignment = HorizontalAlignment.Right;
        right.Children.Add(Chip("Snip", delegate { Collapse(); Process.Start("ms-screenclip:"); }));
        right.Children.Add(Chip("Lock", delegate { Collapse(); Win.LockWorkStation(); }));
        Border dash = Chip("Dashboard", delegate { Collapse(); Dashboard(); }); dash.Margin = new Thickness(0); right.Children.Add(dash);
        Grid ar = Cols("*", "Auto"); ar.Margin = acts.Margin;
        Grid leftBox = new Grid(); leftBox.HorizontalAlignment = HorizontalAlignment.Left; leftBox.Children.Add(eTimers); leftBox.Children.Add(eCancel);
        Put(ar, leftBox, 0); Put(ar, right, 1); body.Children.Add(ar);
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
    void Open() { if (expanded) return; expanded = true; Fill(); Apply(true); }
    void Collapse() { expanded = false; Apply(true); }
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
        if (m == Mode.Expanded) { expandedView.Visibility = Visibility.Visible; expandedView.Measure(new Size(ExpW - 2, double.PositiveInfinity)); return new Size(ExpW, Math.Ceiling(expandedView.DesiredSize.Height) + 2); }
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
        if (expanded) eStats.Text = "CPU " + cpuNow + "%     RAM " + Win.Ram() + "%" + (battery ? "     Battery " + p.pct + "%" : "");

        eMedia.Visibility = media.Has ? Visibility.Visible : Visibility.Collapsed;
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
        SetFill(eVol, eVolFill, mute ? 0 : level); eVolPct.Text = mute ? "Mute" : (int)Math.Round(level * 100) + "%";
        eVolIcon.Data = Geometry.Parse(mute ? MutedData : SpeakerData);
    }
    void Volume(float level, bool mute)
    {
        vIcon.Data = Geometry.Parse(mute ? MutedData : SpeakerData); vPct.Text = mute ? "Mute" : (int)Math.Round(level * 100) + "%";
        SetFill(vBar, vFill, mute ? 0 : level); ExpandedVolume(level, mute);
    }
    void Drag(double x)
    {
        float f = (float)Math.Max(0, Math.Min(1, x / Math.Max(1, eVol.ActualWidth)));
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
        return IntPtr.Zero;
    }

    public void Begin()
    {
        ownPid = (uint)Process.GetCurrentProcess().Id; Win.Cpu();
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
    public void Settings(string overApps, bool volume, bool copied, bool track) { OverApps = overApps; ShowVolume = volume; ShowCopied = copied; ShowTrack = track; mode = Mode.None; Apply(true); }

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
        string[] states = { "idle", "compact", "volume", "copied", "track", "expanded", "idleExpanded", "tucked" };
        double[] heights = { 50, 52, 54, 54, 72, 300, 150, 30 };
        double total = 0; foreach (double v in heights) total += v + 10;
        DrawingVisual sheet = new DrawingVisual();
        byte[] art = DemoArt();
        using (DrawingContext dc = sheet.RenderOpen())
        {
            dc.DrawRectangle(new LinearGradientBrush(Color.FromRgb(38, 52, 74), Color.FromRgb(92, 74, 92), 70), null, new Rect(0, 0, WinW, total));
            double y = 0;
            for (int i = 0; i < states.Length; i++)
            {
                Island s = new Island(); s.live = false;
                string st = states[i];
                MediaState m = new MediaState();
                if (st != "idle" && st != "idleExpanded" && st != "copied" && st != "volume")
                { m.Has = true; m.Playing = true; m.Title = "Blinding Lights"; m.Artist = "The Weeknd"; m.App = "Spotify"; m.Duration = TimeSpan.FromSeconds(200); m.Position = TimeSpan.FromSeconds(74); m.Stamp = DateTime.UtcNow; m.CanNext = m.CanPrev = m.CanSeek = true; m.Art = art; }
                s.media = m; s.SetArt(m.Art);
                s.expanded = st == "expanded" || st == "idleExpanded"; s.tucked = st == "tucked";
                if (st == "volume") { s.activity = Mode.Volume; s.activityUntil = DateTime.UtcNow.AddMinutes(1); }
                if (st == "track") { s.activity = Mode.Track; s.activityUntil = DateTime.UtcNow.AddMinutes(1); }
                if (st == "copied") { s.activity = Mode.Note; s.activityUntil = DateTime.UtcNow.AddMinutes(1); s.noteText.Text = "Copied"; s.noteSub.Text = "to clipboard"; s.noteDot.Background = Green; }
                s.Fill(); s.Apply(false);
                for (int pass = 0; pass < 2; pass++) { s.root.Measure(new Size(WinW, WinH)); s.root.Arrange(new Rect(0, 0, WinW, WinH)); s.root.UpdateLayout(); s.Fill(); s.Round(); }
                if (st == "volume") s.Volume(0.62f, false);
                if (s.expanded) s.ExpandedVolume(0.62f, false);
                if (st == "compact") { double[] hs = { 0.55, 0.95, 0.4, 0.75 }; for (int k = 0; k < 4; k++) ((ScaleTransform)s.cEq[k].RenderTransform).BeginAnimation(ScaleTransform.ScaleYProperty, null); s.eqCompact = false; for (int k = 0; k < 4; k++) ((ScaleTransform)s.cEq[k].RenderTransform).ScaleY = hs[k]; }
                s.root.UpdateLayout();
                RenderTargetBitmap one = new RenderTargetBitmap((int)WinW, (int)heights[i], 96, 96, PixelFormats.Pbgra32);
                one.Render(s.root);
                dc.DrawImage(one, new Rect(0, y + 8, WinW, heights[i]));
                y += heights[i] + 10;
            }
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
        return "media service answered in " + sw.ElapsedMilliseconds + " ms; something loaded: " + last.Has + "; playing: " + last.Playing + "; art: " + (last.Art != null) + "; volume readable: " + vol;
    }
}
