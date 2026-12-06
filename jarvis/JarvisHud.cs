// J.A.R.V.I.S: an Iron-Man style HUD (rotating rings, an arc-reactor core, a live voice waveform) plus a small
// offline voice engine built on the speech recognizer and voice that ship with Windows. Original code.
//   JarvisHud   - the animation, drawn with WPF in one OnRender (cheap, ~30 fps, pauses itself when covered)
//   JarvisVoice - listens on the default microphone only while switched on; recognises a fixed list of phrases, speaks replies.
//                 Everything runs on this PC: no audio is recorded, saved or sent anywhere.
// Compiled by Windows PowerShell 5.1 (C# 5): no ?. and no string interpolation below.
using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Speech.Recognition;
using System.Speech.Synthesis;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;

public class JarvisVoice
{
    public ConcurrentQueue<string> Heard = new ConcurrentQueue<string>();   // "recognised text|confidence"
    public volatile float Level;                                             // microphone level, 0..100
    public volatile bool Speaking;
    public volatile bool Active;
    public volatile string Partial = "";                                     // what it thinks it is hearing right now
    public string[] Phrases = new string[0];
    SpeechRecognitionEngine engine;
    SpeechSynthesizer synth;
    int ignoreUntil = 0;

    static RecognizerInfo Pick()
    {
        foreach (RecognizerInfo r in SpeechRecognitionEngine.InstalledRecognizers())
            if (r.Culture.Name.StartsWith("en", StringComparison.OrdinalIgnoreCase)) return r;
        return null;
    }

    Grammar[] BuildGrammars(CultureInfo ci)
    {
        Choices cmds = new Choices();
        foreach (string p in Phrases) cmds.Add(p);
        GrammarBuilder gb = new GrammarBuilder();
        gb.Culture = ci;
        GrammarBuilder prefix = new GrammarBuilder("jarvis");
        prefix.Culture = ci;
        gb.Append(prefix, 0, 1);                       // "jarvis" in front is optional here; the program decides what to accept
        gb.Append(cmds);
        Grammar g1 = new Grammar(gb); g1.Name = "commands";
        GrammarBuilder wb = new GrammarBuilder(new Choices("jarvis", "hey jarvis"));
        wb.Culture = ci;
        Grammar g2 = new Grammar(wb); g2.Name = "wake";
        return new Grammar[] { g1, g2 };
    }

    // returns "" when listening started, otherwise a short reason
    public string Start()
    {
        if (Active) return "";
        try
        {
            RecognizerInfo ri = Pick();
            if (ri == null) return "No English speech recognizer is installed in Windows.";
            engine = new SpeechRecognitionEngine(ri);
            foreach (Grammar g in BuildGrammars(ri.Culture)) engine.LoadGrammar(g);
            engine.SpeechRecognized += OnRecognized;
            engine.SpeechHypothesized += OnHypothesis;
            engine.SpeechRecognitionRejected += OnRejected;
            engine.AudioLevelUpdated += OnLevel;
            engine.SetInputToDefaultAudioDevice();
            engine.RecognizeAsync(RecognizeMode.Multiple);
            Active = true;
            return "";
        }
        catch (Exception ex)
        {
            Cleanup();
            return ex.Message;
        }
    }

    void Cleanup()
    {
        Active = false; Level = 0; Partial = "";
        if (engine != null)
        {
            try { engine.RecognizeAsyncCancel(); } catch { }
            try { engine.Dispose(); } catch { }
            engine = null;
        }
    }

    public void Stop() { Cleanup(); }

    void OnLevel(object s, AudioLevelUpdatedEventArgs e) { Level = e.AudioLevel; }
    void OnHypothesis(object s, SpeechHypothesizedEventArgs e) { if (!Speaking) Partial = e.Result.Text; }
    void OnRejected(object s, SpeechRecognitionRejectedEventArgs e) { Partial = ""; }
    void OnRecognized(object s, SpeechRecognizedEventArgs e)
    {
        Partial = "";
        if (Speaking || unchecked(Environment.TickCount - ignoreUntil) < 0) return;        // do not listen to itself
        Heard.Enqueue(e.Result.Text + "|" + e.Result.Confidence.ToString("0.00", CultureInfo.InvariantCulture));
    }

    public void Speak(string text)
    {
        try
        {
            if (synth == null)
            {
                synth = new SpeechSynthesizer();
                foreach (InstalledVoice v in synth.GetInstalledVoices())
                {
                    if (v.Enabled && v.VoiceInfo.Gender == VoiceGender.Male && v.VoiceInfo.Culture.Name.StartsWith("en", StringComparison.OrdinalIgnoreCase))
                    { try { synth.SelectVoice(v.VoiceInfo.Name); } catch { } break; }
                }
                synth.Rate = 0; synth.Volume = 90;
                synth.SpeakStarted += delegate { Speaking = true; };
                synth.SpeakCompleted += delegate { Speaking = false; ignoreUntil = Environment.TickCount + 700; };
            }
            synth.SpeakAsyncCancelAll();
            synth.SpeakAsync(text);
        }
        catch { Speaking = false; }
    }

    public void StopSpeaking() { try { if (synth != null) synth.SpeakAsyncCancelAll(); } catch { } Speaking = false; }

    // speaks the text into a wave file and feeds that file (not the microphone) to the recognizer; for testing
    public string SelfTest(string text, string wavPath)
    {
        try
        {
            RecognizerInfo ri = Pick();
            if (ri == null) return "no recognizer";
            using (SpeechSynthesizer s = new SpeechSynthesizer()) { s.SetOutputToWaveFile(wavPath); s.Speak(text); }
            using (SpeechRecognitionEngine e = new SpeechRecognitionEngine(ri))
            {
                foreach (Grammar g in BuildGrammars(ri.Culture)) e.LoadGrammar(g);
                e.SetInputToWaveFile(wavPath);
                RecognitionResult r = e.Recognize(TimeSpan.FromSeconds(10));
                if (r == null) return "heard nothing";
                return r.Text + " (" + r.Confidence.ToString("0.00", CultureInfo.InvariantCulture) + ")";
            }
        }
        catch (Exception ex) { return "error: " + ex.Message; }
    }
}

// a circuit trace from the core to a card on the desktop (positions are in the HUD's drawing space)
public class JarvisLink
{
    public int Side;                 // -1 left of the core, +1 right of it
    public double Y, End, Outer;     // height of the trace, the card's edge it plugs into, the card's far edge
    public string Label = "", Names = ",";
}

public class JarvisHud : FrameworkElement
{
    public const double W = 680, H = 670, CX = 340, CY = 300;      // drawing space; Scale shrinks it on small screens
    public const double Edge = 330, Bus = 306;                     // distance from the centre to a docked card's edge / to the data bus
    List<JarvisLink> links = new List<JarvisLink>();
    string focus = ",";
    double focusUntil = -1;
    public int LinkCount { get { return links.Count; } }

    static string LabelFor(string name)
    {
        if (name == "Stats") return "SYSTEM";
        if (name == "TopProcs") return "TASKS";
        if (name == "WorldClocks") return "WORLD";
        if (name == "NowPlaying") return "MEDIA";
        if (name == "Calendar") return "DATE";
        return name.ToUpperInvariant();
    }

    // Works out the traces from where the cards really are. rects = x, y, width, height per card (screen units);
    // originX/originY = where the HUD's top-left corner is on the screen. Returns the names of the cards that are wired up.
    public string SetCards(string[] names, double[] rects, double originX, double originY)
    {
        List<JarvisLink> found = new List<JarvisLink>();
        bool[] used = new bool[names.Length];
        for (int i = 0; i < names.Length; i++)
        {
            double l = (rects[i * 4] - originX) / Scale, w = rects[i * 4 + 2] / Scale;
            double mid = (rects[i * 4 + 1] + rects[i * 4 + 3] / 2 - originY) / Scale;
            int side = (l + w / 2 < CX) ? -1 : 1;
            double inner = side < 0 ? l + w : l;
            if (Math.Abs(inner - (CX + side * Edge / Scale)) > 26 || mid < 20 || mid > 560) continue;     // only cards docked next to the core
            JarvisLink k = new JarvisLink();
            k.Side = side; k.Y = mid; k.End = CX + side * Math.Min(Edge / Scale, CX - 10); k.Outer = side < 0 ? l : l + w;
            k.Label = LabelFor(names[i]); k.Names = "," + names[i] + ",";
            found.Add(k); used[i] = true;
        }
        for (int i = 0; i < names.Length; i++)                      // a second card in the same row shares that row's trace
        {
            if (used[i]) continue;
            double l = (rects[i * 4] - originX) / Scale, w = rects[i * 4 + 2] / Scale;
            double mid = (rects[i * 4 + 1] + rects[i * 4 + 3] / 2 - originY) / Scale;
            foreach (JarvisLink k in found)
            {
                double inner = k.Side < 0 ? l + w : l;
                if (Math.Abs(mid - k.Y) < 30 && Math.Abs(inner - k.Outer) <= 30) { k.Names += names[i] + ","; used[i] = true; break; }
            }
        }
        links = found;
        string all = "";
        foreach (JarvisLink k in found) all += k.Names.Trim(',') + " ";
        return all.Trim();
    }

    // light up the traces to these cards (comma separated names) for a few seconds
    public void Focus(string names, double seconds)
    {
        focus = "," + names + ",";
        focusUntil = (ForceTime >= 0 ? ForceTime : sw.Elapsed.TotalSeconds) + seconds;
    }
    bool IsHot(JarvisLink k, double t)
    {
        if (t > focusUntil) return false;
        foreach (string n in k.Names.Split(new char[] { ',' }, StringSplitOptions.RemoveEmptyEntries))
            if (focus.IndexOf("," + n + ",", StringComparison.Ordinal) >= 0) return true;
        return false;
    }

    // the wiring: a trace per card row, a bus joining them on each side, and data pulses that all run on one clock
    void DrawLinks(DrawingContext dc, double t, Color ac, double A, bool speaking)
    {
        if (links.Count == 0) return;
        double period = speaking ? 1.1 : Busy ? 0.9 : (Listening || Armed) ? 1.6 : 2.8;
        for (int side = -1; side <= 1; side += 2)
        {
            double top = CY, bottom = CY; int n = 0;
            foreach (JarvisLink k in links) if (k.Side == side) { n++; top = Math.Min(top, k.Y); bottom = Math.Max(bottom, k.Y); }
            if (n == 0) continue;
            double bx = CX + side * Bus;
            if (bottom - top > 1)
            {
                dc.DrawLine(P(ac, 34, 6, true), new Point(bx, top), new Point(bx, bottom));
                dc.DrawLine(P(ac, 95 + 70 * A, 1.4, true), new Point(bx, top), new Point(bx, bottom));
                dc.DrawLine(P(ac, 60, 1, false), new Point(bx + side * 5, top + 14), new Point(bx + side * 5, bottom - 14));
            }
            dc.DrawLine(P(ac, 130 + 80 * A, 2.4, true), new Point(CX + side * 274, CY), new Point(bx, CY));     // trunk from the core
            dc.DrawRectangle(B(Ice, 230), null, new Rect(bx - 3.5, CY - 3.5, 7, 7));
        }
        foreach (JarvisLink k in links)
        {
            bool hot = IsHot(k, t);
            Color c = hot ? Amber : ac;
            double dy = k.Y - CY;
            double ox = Math.Abs(dy) < 262 ? Math.Sqrt(268 * 268 - dy * dy) : 56;      // where this height meets the outer ring
            Point ring = new Point(CX + k.Side * ox, k.Y), end = new Point(k.End, k.Y);
            double bx = CX + k.Side * Bus;
            dc.DrawLine(P(c, hot ? 80 : 34, hot ? 8 : 6, true), ring, end);
            dc.DrawLine(P(c, hot ? 255 : 120 + 80 * A, hot ? 2.4 : 1.4, true), ring, end);
            if (hot && Math.Abs(dy) > 1) dc.DrawLine(P(c, 230, 2.4, true), new Point(bx, CY), new Point(bx, k.Y));
            // pulses: from the card into the core, or out to the card while Jarvis talks about it
            bool outward = speaking || hot;
            double per = hot ? 0.75 : period;
            for (int j = 0; j < 4; j++)
            {
                double ph = (t / per) - j * 0.055; ph -= Math.Floor(ph);
                double f = outward ? ph : 1.0 - ph;                                       // 0 = at the ring, 1 = at the card
                dc.DrawEllipse(B(j == 0 ? Ice : c, 245 - j * 62), null, new Point(ring.X + (end.X - ring.X) * f, k.Y), 3.4 - j * 0.6, 3.4 - j * 0.6);
            }
            double beat = t / per; beat -= Math.Floor(beat);
            double flash = Math.Max(0, 1.0 - (outward ? beat : 1.0 - beat) * 4);          // the ring node blinks as a pulse leaves or arrives
            dc.DrawEllipse(B(Color.FromRgb(2, 18, 28), 230), P(c, 230, 1.6, false), ring, 4.5 + 2 * flash, 4.5 + 2 * flash);
            dc.DrawEllipse(B(c, 120 + 135 * flash), null, ring, 2, 2);
            dc.DrawRectangle(B(hot ? Amber : Ice, 235), null, new Rect(k.Side < 0 ? k.End : k.End - 5, k.Y - 11, 5, 22));      // the port on the card
            if (Math.Abs(dy) > 1) dc.DrawRectangle(B(c, 220), null, new Rect(bx - 2.5, k.Y - 2.5, 5, 5));
            FormattedText lab = Txt(k.Label, 8.5, c, hot ? 255 : 190, false);
            dc.DrawText(lab, new Point(k.Side < 0 ? k.End + 9 : k.End - 9 - lab.Width, k.Y - 17));
        }
    }
    public double Scale = 1.0;
    public JarvisVoice Voice;
    public bool Listening, Armed, Busy;
    public string Line1 = "", Line2 = "";
    public string[] Tags = new string[] { "", "", "", "" };
    public double ForceTime = -1;
    public event EventHandler CoreClick;

    static readonly Color Cyan = Color.FromRgb(0, 229, 255);
    static readonly Color Ice = Color.FromRgb(200, 250, 255);
    static readonly Color Amber = Color.FromRgb(255, 176, 32);
    static Geometry ticks, wedge, tri, bracketA;
    static readonly Typeface Face = new Typeface(new FontFamily("Bahnschrift, Segoe UI"), FontStyles.Normal, FontWeights.SemiBold, FontStretches.Normal);
    static readonly Typeface FaceLight = new Typeface(new FontFamily("Bahnschrift Light, Bahnschrift, Segoe UI"), FontStyles.Normal, FontWeights.Normal, FontStretches.Normal);

    Stopwatch sw = Stopwatch.StartNew();
    DispatcherTimer timer;
    bool idle = false;
    double act = 0.45, lvl = 0, lastT = 0, spinA = 0, spinB = 0, spinC = 0, spinD = 0;
    double[] bars = new double[49];
    Dictionary<long, Pen> pens = new Dictionary<long, Pen>();
    Dictionary<long, Brush> brushes = new Dictionary<long, Brush>();
    Dictionary<string, FormattedText> texts = new Dictionary<string, FormattedText>();

    static Point Pt(double r, double deg)
    {
        double a = (deg - 90.0) * Math.PI / 180.0;                       // 0 degrees = top, clockwise
        return new Point(CX + r * Math.Cos(a), CY + r * Math.Sin(a));
    }
    static Geometry Arc(double r, double startDeg, double sweepDeg)
    {
        StreamGeometry g = new StreamGeometry();
        using (StreamGeometryContext c = g.Open())
        {
            c.BeginFigure(Pt(r, startDeg), false, false);
            c.ArcTo(Pt(r, startDeg + sweepDeg), new Size(r, r), 0, sweepDeg > 180, SweepDirection.Clockwise, true, false);
        }
        g.Freeze();
        return g;
    }
    static JarvisHud()
    {
        StreamGeometry t = new StreamGeometry();
        using (StreamGeometryContext c = t.Open())
        {
            for (int i = 0; i < 120; i++)
            {
                double len = (i % 5 == 0) ? 14 : 6;
                c.BeginFigure(Pt(262, i * 3.0), false, false);
                c.LineTo(Pt(262 - len, i * 3.0), true, false);
            }
        }
        t.Freeze(); ticks = t;
        StreamGeometry w = new StreamGeometry();
        using (StreamGeometryContext c = w.Open())
        {
            c.BeginFigure(Pt(84, -13), true, true);
            c.ArcTo(Pt(84, 13), new Size(84, 84), 0, false, SweepDirection.Clockwise, true, false);
            c.LineTo(Pt(56, 13), true, false);
            c.ArcTo(Pt(56, -13), new Size(56, 56), 0, false, SweepDirection.Counterclockwise, true, false);
        }
        w.Freeze(); wedge = w;
        StreamGeometry a = new StreamGeometry();
        using (StreamGeometryContext c = a.Open())
        {
            c.BeginFigure(Pt(27, 180), true, true);
            c.LineTo(Pt(27, 300), true, false);
            c.LineTo(Pt(27, 60), true, false);
        }
        a.Freeze(); tri = a;
        bracketA = Arc(274, -9, 18);
    }

    public JarvisHud()
    {
        timer = new DispatcherTimer(DispatcherPriority.Render);
        timer.Interval = TimeSpan.FromMilliseconds(40);
        timer.Tick += delegate { Step(ForceTime >= 0 ? ForceTime : sw.Elapsed.TotalSeconds); if (!idle) InvalidateVisual(); };
    }
    public void StartAnimation() { timer.Start(); }
    public void StopAnimation() { timer.Stop(); }
    // while another window covers the HUD there is nothing to see, so it stops redrawing
    public void SetIdle(bool on)
    {
        if (idle == on) return;
        idle = on;
        timer.Interval = TimeSpan.FromMilliseconds(on ? 400 : 40);
        if (!on) InvalidateVisual();
    }

    protected override Size MeasureOverride(Size availableSize) { return new Size(W * Scale, H * Scale); }

    protected override void OnMouseLeftButtonUp(MouseButtonEventArgs e)
    {
        base.OnMouseLeftButtonUp(e);
        Point p = e.GetPosition(this);
        double dx = p.X / Scale - CX, dy = p.Y / Scale - CY;
        if (dx * dx + dy * dy <= 100 * 100 && CoreClick != null) CoreClick(this, EventArgs.Empty);
    }

    bool IsSpeaking() { return Voice != null && Voice.Speaking; }

    // ---------------------------------------------------------------- animation state
    public void Step(double t)
    {
        double dt = Math.Max(0, Math.Min(0.2, t - lastT)); lastT = t;
        bool speaking = IsSpeaking();
        double raw = (Voice != null && Listening) ? Voice.Level : 0;
        double goal = (Listening && !speaking) ? Math.Min(1.0, raw / 45.0) : 0;
        lvl += (goal - lvl) * 0.35;
        double mode = speaking ? 1.0 : Busy ? 0.95 : Armed ? 0.9 : Listening ? 0.72 : 0.42;
        act += (mode - act) * 0.08;
        double sf = 0.5 + act;
        spinA += dt * 7 * sf; spinB += dt * 16 * sf; spinC += dt * 60 * sf; spinD += dt * 5 * sf;
        double env = 0.30 + 0.70 * Math.Abs(Math.Sin(t * 5.3) * Math.Sin(t * 1.9 + 1.0));
        for (int i = 0; i < bars.Length; i++)
        {
            double n = Math.Abs(Math.Sin(i * 0.9 + t * 6.1) * Math.Sin(i * 0.37 - t * 3.7));
            double target;
            if (speaking) target = env * (0.22 + 0.78 * n);
            else if (Listening) target = lvl * (0.20 + 0.80 * n) + 0.05 + 0.05 * n;
            else if (Armed || Busy) target = 0.16 + 0.12 * n;
            else target = 0.04 + 0.05 * n;
            bars[i] += (target - bars[i]) * 0.4;
        }
    }

    // ---------------------------------------------------------------- caches
    Pen P(Color c, double alpha, double th, bool round)
    {
        int a = (int)Math.Max(0, Math.Min(255, alpha)) & ~7;
        long key = ((long)c.R << 40) | ((long)c.G << 32) | ((long)c.B << 24) | ((long)a << 12) | (long)(th * 10) | (round ? (1L << 50) : 0L);
        Pen p;
        if (!pens.TryGetValue(key, out p))
        {
            SolidColorBrush b = new SolidColorBrush(Color.FromArgb((byte)a, c.R, c.G, c.B)); b.Freeze();
            p = new Pen(b, th);
            if (round) { p.StartLineCap = PenLineCap.Round; p.EndLineCap = PenLineCap.Round; }
            p.Freeze(); pens[key] = p;
        }
        return p;
    }
    Brush B(Color c, double alpha)
    {
        int a = (int)Math.Max(0, Math.Min(255, alpha)) & ~7;
        long key = ((long)c.R << 24) | ((long)c.G << 16) | ((long)c.B << 8) | (long)(uint)a;
        Brush b;
        if (!brushes.TryGetValue(key, out b))
        {
            SolidColorBrush s = new SolidColorBrush(Color.FromArgb((byte)a, c.R, c.G, c.B)); s.Freeze(); b = s; brushes[key] = b;
        }
        return b;
    }
    Brush Radial(Color inner, int ia, Color outer, int oa, long id)
    {
        Brush b;
        if (!brushes.TryGetValue(id, out b))
        {
            RadialGradientBrush r = new RadialGradientBrush();
            r.GradientStops.Add(new GradientStop(Color.FromArgb((byte)ia, inner.R, inner.G, inner.B), 0.0));
            r.GradientStops.Add(new GradientStop(Color.FromArgb((byte)(ia / 2), outer.R, outer.G, outer.B), 0.55));
            r.GradientStops.Add(new GradientStop(Color.FromArgb((byte)oa, outer.R, outer.G, outer.B), 1.0));
            r.Freeze(); b = r; brushes[id] = b;
        }
        return b;
    }
    FormattedText Txt(string s, double size, Color c, double alpha, bool light)
    {
        string key = s + "|" + size.ToString(CultureInfo.InvariantCulture) + "|" + c.R + "," + c.G + "," + c.B + "|" + ((int)alpha & ~7) + (light ? "L" : "S");
        FormattedText f;
        if (!texts.TryGetValue(key, out f))
        {
            if (texts.Count > 80) texts.Clear();
            double ppd = VisualTreeHelper.GetDpi(this).PixelsPerDip;
            f = new FormattedText(s, CultureInfo.InvariantCulture, FlowDirection.LeftToRight, light ? FaceLight : Face, size, B(c, alpha), ppd);
            texts[key] = f;
        }
        return f;
    }
    void Center(DrawingContext dc, string s, double y, double size, Color c, double alpha, bool light)
    {
        if (string.IsNullOrEmpty(s)) return;
        FormattedText f = Txt(s, size, c, alpha, light);
        if (f.Width > 520) { f.MaxTextWidth = 520; f.MaxLineCount = 1; f.Trimming = TextTrimming.CharacterEllipsis; }
        double w = Math.Min(f.Width, 520);
        dc.DrawText(f, new Point(CX - w / 2, y));
    }

    // ---------------------------------------------------------------- drawing
    protected override void OnRender(DrawingContext dc)
    {
        double t = ForceTime >= 0 ? ForceTime : sw.Elapsed.TotalSeconds;
        bool speaking = IsSpeaking();
        Color ac = Busy ? Amber : Cyan;
        double A = act;                                   // 0.42 (standby) .. 1 (speaking)
        Point c0 = new Point(CX, CY);
        dc.PushTransform(new ScaleTransform(Scale, Scale));

        // soft glow behind everything
        dc.DrawEllipse(Radial(ac, 70, ac, 0, Busy ? 1001L : 1000L), null, c0, 290, 290);
        DrawLinks(dc, t, ac, A, speaking);

        // corner brackets
        for (int k = 0; k < 4; k++)
        {
            dc.PushTransform(new RotateTransform(k * 90, CX, CY));
            dc.DrawGeometry(null, P(ac, 120 + 110 * A, 3, true), bracketA);
            dc.Pop();
        }

        // outer tick ring (slow, clockwise)
        dc.PushTransform(new RotateTransform(spinA, CX, CY));
        dc.DrawGeometry(null, P(ac, 80 + 110 * A, 1, false), ticks);
        dc.Pop();
        dc.DrawEllipse(null, P(ac, 60 + 60 * A, 1, false), c0, 246, 246);

        // three long arcs (counter-clockwise)
        dc.PushTransform(new RotateTransform(-spinB, CX, CY));
        for (int k = 0; k < 3; k++) dc.DrawGeometry(null, P(ac, 130 + 110 * A, 3, true), Arc(232, k * 120 + 8, 78));
        dc.Pop();

        // dotted ring
        Pen dots = new Pen(B(ac, 110 + 100 * A), 3);
        dots.DashStyle = new DashStyle(new double[] { 0.1, 2.6 }, 0); dots.DashCap = PenLineCap.Round; dots.StartLineCap = PenLineCap.Round; dots.EndLineCap = PenLineCap.Round;
        dc.PushTransform(new RotateTransform(spinA * 1.6, CX, CY));
        dc.DrawEllipse(null, dots, c0, 214, 214);
        dc.Pop();

        // voice waveform: 96 radial bars, mirrored left and right (live microphone level while listening, simulated while speaking)
        StreamGeometry bg = new StreamGeometry();
        using (StreamGeometryContext c = bg.Open())
        {
            for (int i = 0; i < 96; i++)
            {
                int idx = Math.Min(i, 96 - i);
                double len = 4 + bars[idx] * 46;
                double deg = i * 3.75;
                c.BeginFigure(Pt(150, deg), false, false);
                c.LineTo(Pt(150 + len, deg), true, false);
            }
        }
        bg.Freeze();
        dc.DrawGeometry(null, P(ac, 50, 7, true), bg);
        dc.DrawGeometry(null, P(speaking ? Ice : ac, 235, 2.6, true), bg);

        // inner rings and two fast scanning arcs
        dc.DrawEllipse(null, P(ac, 120 + 80 * A, 1.4, false), c0, 141, 141);
        dc.DrawEllipse(null, P(ac, 50, 1, false), c0, 131, 131);
        dc.PushTransform(new RotateTransform(spinC, CX, CY));
        dc.DrawGeometry(null, P(ac, 200, 5, true), Arc(124, 0, 52));
        dc.DrawGeometry(null, P(ac, 200, 5, true), Arc(124, 180, 52));
        dc.Pop();
        dc.PushTransform(new RotateTransform(-spinC * 0.6, CX, CY));
        dc.DrawGeometry(null, P(ac, 120, 2, true), Arc(114, 60, 40));
        dc.DrawGeometry(null, P(ac, 120, 2, true), Arc(114, 240, 40));
        dc.Pop();

        // the reactor
        double pulse = 1.0 + 0.05 * Math.Sin(t * 2.2) + 0.22 * lvl + (speaking ? 0.10 * Math.Abs(Math.Sin(t * 6.0)) : 0);
        dc.DrawEllipse(Radial(ac, 150, ac, 0, Busy ? 1003L : 1002L), null, c0, 104 * pulse, 104 * pulse);
        dc.DrawEllipse(B(Color.FromRgb(2, 18, 28), 214), P(ac, 235, 2.4, false), c0, 96, 96);
        dc.PushTransform(new RotateTransform(spinD, CX, CY));
        for (int k = 0; k < 10; k++)
        {
            dc.PushTransform(new RotateTransform(k * 36, CX, CY));
            dc.DrawGeometry(B(ac, 40 + 70 * A), P(ac, 210, 1.2, false), wedge);
            dc.Pop();
        }
        dc.Pop();
        dc.DrawEllipse(null, P(ac, 170, 1.6, false), c0, 52, 52);
        double cr = 40 * pulse;
        dc.DrawEllipse(Radial(Ice, 255, ac, 190, Busy ? 1005L : 1004L), null, c0, cr, cr);
        dc.PushTransform(new RotateTransform(-spinD * 2, CX, CY));
        dc.DrawGeometry(null, P(Ice, 235, 2, true), tri);
        dc.Pop();
        dc.DrawEllipse(B(Ice, 255), null, c0, 5 * pulse, 5 * pulse);

        // readouts in the four corners (only when no cards are wired up; otherwise the cards show these)
        for (int k = 0; k < 4 && links.Count == 0; k++)
        {
            string tag = (Tags != null && k < Tags.Length) ? Tags[k] : "";
            if (string.IsNullOrEmpty(tag)) continue;
            string[] parts = tag.Split('|');
            bool left = (k % 2 == 0), top = (k < 2);
            double tx = left ? 10 : W - 10;
            double ty = top ? 8 : H - 8 - 60;
            FormattedText lab = Txt(parts[0], 10.5, ac, 170, false);
            FormattedText val = Txt(parts.Length > 1 ? parts[1] : "", 20, Ice, 240, true);
            dc.DrawText(lab, new Point(left ? tx : tx - lab.Width, ty));
            dc.DrawText(val, new Point(left ? tx : tx - val.Width, ty + 13));
            double ly = top ? ty + 46 : ty - 6;
            Point ring = Pt(268, left ? (top ? 315 : 225) : (top ? 45 : 135));
            Point a1 = new Point(tx, ly), a2 = new Point(left ? tx + 56 : tx - 56, ly);
            dc.DrawLine(P(ac, 130, 1, false), a1, a2);
            dc.DrawLine(P(ac, 130, 1, false), a2, ring);
        }

        // title and status below the rings
        Center(dc, "J . A . R . V . I . S", 580, 24, Ice, 120 + 135 * A, true);
        string state = speaking ? "SPEAKING" : Busy ? "PROCESSING" : Armed ? "AT YOUR SERVICE" : Listening ? "LISTENING" : "STANDBY  -  CLICK THE CORE TO WAKE";
        Center(dc, state, 611, 12.5, ac, 150 + 100 * A, false);
        string heard = (Voice != null && Listening && !string.IsNullOrEmpty(Voice.Partial)) ? (Voice.Partial + " ...") : Line1;
        Center(dc, heard, 631, 14, Ice, 230, true);
        Center(dc, Line2, 650, 12, ac, 190, true);
        dc.Pop();
    }

    // ---------------------------------------------------------------- preview image (no window, no microphone)
    public static void RenderPng(string path, int mode, double level)
    {
        JarvisVoice v = new JarvisVoice();
        v.Level = (float)level; v.Speaking = (mode == 2);
        JarvisHud h = new JarvisHud();
        h.Voice = v; h.Listening = mode >= 1; h.Armed = (mode == 3); h.Busy = (mode == 4);
        h.Tags = new string[] { "CPU|23%", "MEMORY|41%", "POWER|87%", "TIME|14:32" };
        h.Line1 = (mode == 0) ? "" : "“open dashboard”";
        h.Line2 = (mode == 0) ? "" : "JARVIS: Opening the dashboard.";
        for (int i = 0; i < 80; i++) { h.ForceTime = 3.0 + i * 0.033; h.Step(h.ForceTime); }
        Grid g = new Grid(); g.Width = W; g.Height = H;
        LinearGradientBrush bg = new LinearGradientBrush(Color.FromRgb(5, 10, 28), Color.FromRgb(26, 26, 62), 60);
        g.Background = bg; g.Children.Add(h);
        g.Measure(new Size(W, H)); g.Arrange(new Rect(0, 0, W, H)); g.UpdateLayout();
        RenderTargetBitmap rtb = new RenderTargetBitmap((int)W, (int)H, 96, 96, PixelFormats.Pbgra32);
        rtb.Render(g);
        PngBitmapEncoder enc = new PngBitmapEncoder();
        enc.Frames.Add(BitmapFrame.Create(rtb));
        using (FileStream fs = File.Create(path)) enc.Save(fs);
    }

    // the HUD with its wiring on a transparent background, to lay under a widgets preview
    public static string RenderLinkedPng(string path, string[] names, double[] rects, double originX, double originY, string focusNames)
    {
        JarvisVoice v = new JarvisVoice();
        JarvisHud h = new JarvisHud();
        h.Voice = v; h.Listening = true; h.ForceTime = 3.0;
        string wired = h.SetCards(names, rects, originX, originY);
        if (focusNames.Length > 0) h.Focus(focusNames, 60);
        for (int i = 0; i < 80; i++) { h.ForceTime = 3.0 + i * 0.033; h.Step(h.ForceTime); }
        Grid g = new Grid(); g.Width = W; g.Height = H; g.Children.Add(h);
        g.Measure(new Size(W, H)); g.Arrange(new Rect(0, 0, W, H)); g.UpdateLayout();
        RenderTargetBitmap rtb = new RenderTargetBitmap((int)W, (int)H, 96, 96, PixelFormats.Pbgra32);
        rtb.Render(g);
        PngBitmapEncoder enc = new PngBitmapEncoder();
        enc.Frames.Add(BitmapFrame.Create(rtb));
        using (FileStream fs = File.Create(path)) enc.Save(fs);
        return wired;
    }
}
