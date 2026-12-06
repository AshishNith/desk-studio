// "Night Camp": an animated night sky drawn with WPF. Original code.
//   twinkling, slowly turning stars - a Milky Way - aurora curtains - shooting stars - mountains and pine forest -
//   drifting fireflies - a campfire with flames, embers and a flickering glow.
// Static layers are drawn once into cached drawings; only the moving parts are redrawn each frame.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Windows;
using System.Windows.Media;
using System.Windows.Media.Imaging;

public class NightScene : FrameworkElement
{
    public int Fps = 30;
    public bool Paused = false;
    public double TimeOverride = -1;          // >= 0 freezes the clock (used for preview images)
    public bool Aurora = true, Meteors = true, Fireflies = true;

    Stopwatch sw = Stopwatch.StartNew();
    double lastFrame = -1, lastT = 0, W = 0, H = 0, nextMeteor = 4;
    Random rng = new Random(7);

    class Star { public double Ang, Rad, Size, Phase, Speed, Base; public int Col; }
    class Fly { public double Bx, By, Ax, Ay, Fx, Fy, P1, P2, PulseSpeed, PulsePhase; }
    class Meteor { public double X, Y, Vx, Vy, Born, Life, Len; }
    class Ember { public double X, Y, Vx, Vy, Born, Life, Size; }
    List<Star> stars = new List<Star>();
    List<Fly> flies = new List<Fly>();
    List<Meteor> meteors = new List<Meteor>();
    List<Ember> embers = new List<Ember>();
    SolidColorBrush[][] starBrushes;
    DrawingGroup back, mountains, trees;
    Brush vignette, glowBrush, flyHalo, flameOuter, flameMid, flameCore;
    LinearGradientBrush[] auroraBrushes;
    double pivotX, pivotY, fireX, fireY;

    public NightScene()
    {
        CompositionTarget.Rendering += OnFrame;
        Unloaded += delegate { CompositionTarget.Rendering -= OnFrame; };
    }

    // ------------------------------------------------------------------ helpers
    static Color Col(string hex, byte a)
    {
        Color c = (Color)ColorConverter.ConvertFromString(hex); c.A = a; return c;
    }
    static SolidColorBrush Solid(string hex, byte a)
    {
        SolidColorBrush b = new SolidColorBrush(Col(hex, a)); b.Freeze(); return b;
    }
    static LinearGradientBrush LG(double x1, double y1, double x2, double y2, params GradientStop[] stops)
    {
        LinearGradientBrush b = new LinearGradientBrush();
        b.StartPoint = new Point(x1, y1); b.EndPoint = new Point(x2, y2);
        foreach (GradientStop s in stops) b.GradientStops.Add(s);
        b.Freeze(); return b;
    }
    static RadialGradientBrush RG(params GradientStop[] stops)
    {
        RadialGradientBrush b = new RadialGradientBrush();
        foreach (GradientStop s in stops) b.GradientStops.Add(s);
        b.Freeze(); return b;
    }
    static GradientStop GS(string hex, byte a, double off) { return new GradientStop(Col(hex, a), off); }

    // ------------------------------------------------------------------ frame clock
    void OnFrame(object sender, EventArgs e)
    {
        if (Paused) return;
        double now = sw.Elapsed.TotalSeconds;
        if (lastFrame >= 0 && now - lastFrame < 1.0 / Fps - 0.002) return;
        lastFrame = now;
        InvalidateVisual();
    }

    // ------------------------------------------------------------------ static layers
    List<Point> Ridge(double baseY, double amp, double rough, int seed)
    {
        Random r = new Random(seed); int n = 128; double[] y = new double[n + 1];
        y[0] = baseY + (r.NextDouble() - 0.5) * amp; y[n] = baseY + (r.NextDouble() - 0.5) * amp;
        double a = amp; int step = n;
        while (step > 1)
        {
            int half = step / 2;
            for (int i = half; i < n; i += step) y[i] = (y[i - half] + y[i + half]) / 2 + (r.NextDouble() - 0.5) * a;
            a *= rough; step = half;
        }
        List<Point> pts = new List<Point>();
        for (int i = 0; i <= n; i++) pts.Add(new Point(W * i / n, y[i]));
        return pts;
    }
    StreamGeometry Fill(List<Point> ridge)
    {
        StreamGeometry g = new StreamGeometry();
        using (StreamGeometryContext c = g.Open())
        {
            c.BeginFigure(new Point(0, H + 4), true, true);
            foreach (Point p in ridge) c.LineTo(p, true, false);
            c.LineTo(new Point(W, H + 4), true, false);
        }
        g.Freeze(); return g;
    }
    double GroundY(double x) { double d = (x - 0.5 * W) / (0.34 * W); return 0.842 * H - 0.052 * H * Math.Exp(-d * d); }

    void AddPine(StreamGeometryContext c, double x, double baseY, double height)
    {
        int tiers = 6; double trunk = height * 0.018;
        List<Point> right = new List<Point>();
        for (int i = 0; i < tiers; i++)
        {
            double yb = baseY - height + height * 0.93 * ((i + 1.0) / tiers) + height * 0.015;
            double hw = height * 0.17 * (0.22 + 0.78 * (i + 1.0) / tiers);
            right.Add(new Point(x + hw, yb)); right.Add(new Point(x + hw * 0.38, yb));
        }
        c.BeginFigure(new Point(x, baseY - height), true, true);
        foreach (Point p in right) c.LineTo(p, true, false);
        c.LineTo(new Point(x + trunk, baseY), true, false);
        c.LineTo(new Point(x - trunk, baseY), true, false);
        for (int i = right.Count - 1; i >= 0; i--) c.LineTo(new Point(2 * x - right[i].X, right[i].Y), true, false);
    }

    void BuildStatic()
    {
        pivotX = 0.6 * W; pivotY = 1.15 * H;
        fireX = 0.515 * W; fireY = GroundY(fireX) + 0.004 * H;
        Random r = new Random(21);

        // ---- sky, horizon glow, Milky Way
        back = new DrawingGroup();
        using (DrawingContext dc = back.Open())
        {
            dc.DrawRectangle(LG(0, 0, 0, 1, GS("#01030B", 255, 0), GS("#050B22", 255, 0.35), GS("#12163F", 255, 0.62), GS("#3A2552", 255, 0.80), GS("#8A3F4C", 255, 0.90), GS("#D9703F", 255, 0.96), GS("#F29A4A", 255, 1)), null, new Rect(0, 0, W, H));
            dc.DrawEllipse(RG(GS("#FFB35A", 150, 0), GS("#E5703A", 60, 0.5), GS("#E5703A", 0, 1)), null, new Point(0.55 * W, 0.86 * H), 0.75 * W, 0.34 * H);
            // Milky Way: soft glows along a diagonal band, then dust lanes and many tiny stars
            Point a = new Point(0.30 * W, 0.80 * H), b = new Point(0.82 * W, -0.06 * H);
            double ang = Math.Atan2(b.Y - a.Y, b.X - a.X) * 180 / Math.PI;
            string[] cols = { "#5B6BFF", "#8A5BFF", "#3AA8FF", "#B58CFF", "#FFB07A" };
            for (int i = 0; i < 70; i++)
            {
                double u = r.NextDouble(), off = (r.NextDouble() - 0.5) * 0.10 * H;
                double cx = a.X + (b.X - a.X) * u, cy = a.Y + (b.Y - a.Y) * u + off;
                double rx = (0.10 + 0.18 * r.NextDouble()) * W * 0.5, ry = (0.025 + 0.05 * r.NextDouble()) * H;
                byte al = (byte)(18 + r.Next(26));
                string col = cols[i % 5 == 4 && u > 0.55 ? 0 : (i % 4)];
                if (u < 0.2) col = "#FFB07A";
                dc.PushTransform(new RotateTransform(ang, cx, cy));
                dc.DrawEllipse(RG(GS(col, al, 0), GS(col, (byte)(al / 3), 0.6), GS(col, 0, 1)), null, new Point(cx, cy), rx, ry);
                dc.Pop();
            }
            for (int i = 0; i < 16; i++)
            {
                double u = 0.1 + 0.8 * r.NextDouble(), off = (r.NextDouble() - 0.5) * 0.05 * H;
                double cx = a.X + (b.X - a.X) * u, cy = a.Y + (b.Y - a.Y) * u + off;
                dc.PushTransform(new RotateTransform(ang + (r.NextDouble() - 0.5) * 14, cx, cy));
                dc.DrawEllipse(RG(GS("#01030B", 70, 0), GS("#01030B", 0, 1)), null, new Point(cx, cy), (0.04 + 0.08 * r.NextDouble()) * W, 0.012 * H);
                dc.Pop();
            }
            SolidColorBrush dot = Solid("#DCE6FF", 120);
            for (int i = 0; i < 900; i++)
            {
                double u = r.NextDouble(), off = (r.NextDouble() + r.NextDouble() + r.NextDouble() - 1.5) * 0.09 * H;
                double ca = Math.Cos(Math.Atan2(b.Y - a.Y, b.X - a.X) + Math.PI / 2), sa = Math.Sin(Math.Atan2(b.Y - a.Y, b.X - a.X) + Math.PI / 2);
                double x = a.X + (b.X - a.X) * u + ca * off, y = a.Y + (b.Y - a.Y) * u + sa * off;
                dc.DrawEllipse(dot, null, new Point(x, y), 0.35 + 0.5 * r.NextDouble(), 0.35 + 0.5 * r.NextDouble());
            }
        }
        back.Freeze();

        // ---- far, middle and near mountain ridges with a soft mist between them
        mountains = new DrawingGroup();
        using (DrawingContext dc = mountains.Open())
        {
            List<Point> far = Ridge(0.66 * H, 0.14 * H, 0.55, 3);
            dc.DrawGeometry(LG(0, 0, 0, 1, GS("#2C3578", 255, 0), GS("#161B4A", 255, 0.5), GS("#0E1230", 255, 1)), null, Fill(far));
            StreamGeometry rim = new StreamGeometry();
            using (StreamGeometryContext c = rim.Open()) { c.BeginFigure(far[0], false, false); for (int i = 1; i < far.Count; i++) c.LineTo(far[i], true, true); }
            rim.Freeze();
            dc.DrawGeometry(null, new Pen(Solid("#FFA85A", 70), 1.4), rim);
            dc.DrawRectangle(LG(0, 0, 0, 1, GS("#6B7BDF", 0, 0), GS("#6B7BDF", 46, 0.5), GS("#6B7BDF", 0, 1)), null, new Rect(0, 0.66 * H, W, 0.12 * H));
            List<Point> mid = Ridge(0.745 * H, 0.10 * H, 0.52, 11);
            dc.DrawGeometry(LG(0, 0, 0, 1, GS("#151A48", 255, 0), GS("#0A0D26", 255, 1)), null, Fill(mid));
            dc.DrawRectangle(LG(0, 0, 0, 1, GS("#5566C8", 0, 0), GS("#5566C8", 40, 0.6), GS("#5566C8", 0, 1)), null, new Rect(0, 0.74 * H, W, 0.1 * H));
        }
        mountains.Freeze();

        // ---- ground, pine forest on both sides, the tent
        trees = new DrawingGroup();
        using (DrawingContext dc = trees.Open())
        {
            // small distant trees along the ridge
            StreamGeometry far = new StreamGeometry(); far.FillRule = FillRule.Nonzero;
            using (StreamGeometryContext c = far.Open())
                for (int i = 0; i < 70; i++) { double x = W * r.NextDouble(); double hh = H * (0.03 + 0.04 * r.NextDouble()); AddPine(c, x, GroundY(x) - 0.012 * H, hh); }
            far.Freeze();
            dc.DrawGeometry(Solid("#080B22", 255), null, far);
            // pines, back row then front row, thick near both edges and open in the middle
            for (int row = 0; row < 2; row++)
            {
                StreamGeometry g = new StreamGeometry(); g.FillRule = FillRule.Nonzero;
                using (StreamGeometryContext c = g.Open())
                {
                    int count = row == 0 ? 46 : 30;
                    for (int i = 0; i < count; i++)
                    {
                        bool left = (i % 2 == 0);
                        double n = Math.Pow(r.NextDouble(), 1.4);                      // 0 = at the edge, 1 = toward the middle
                        double x = left ? -0.03 * W + n * 0.30 * W : W + 0.03 * W - n * 0.30 * W;
                        double edge = 1.0 - n;
                        double hh = H * ((row == 0 ? 0.26 : 0.34) + (row == 0 ? 0.26 : 0.36) * edge) * (0.82 + 0.3 * r.NextDouble());
                        double by = GroundY(Math.Max(0, Math.Min(W, x))) + (row == 0 ? 0.01 : 0.035) * H;
                        AddPine(c, x, by, hh);
                    }
                }
                g.Freeze();
                dc.DrawGeometry(Solid(row == 0 ? "#070A1E" : "#020309", 255), null, g);
                if (row == 0)
                    dc.DrawRectangle(LG(0, 0, 0, 1, GS("#4A5BB8", 0, 0), GS("#4A5BB8", 34, 0.6), GS("#4A5BB8", 0, 1)), null, new Rect(0, 0.66 * H, W, 0.22 * H));
            }
            // ground
            StreamGeometry ground = new StreamGeometry(); ground.FillRule = FillRule.Nonzero;
            using (StreamGeometryContext c = ground.Open())
            {
                c.BeginFigure(new Point(0, H + 4), true, true);
                for (int i = 0; i <= 96; i++) { double x = W * i / 96.0; c.LineTo(new Point(x, GroundY(x)), true, false); }
                c.LineTo(new Point(W, H + 4), true, false);
            }
            ground.Freeze();
            dc.DrawGeometry(Solid("#03040C", 255), null, ground);
            // tent: lit left face, shaded right face, dark doorway
            double tx = 0.425 * W, ty = GroundY(tx) + 0.008 * H, tw = 0.048 * W, th = 0.10 * H;
            StreamGeometry lit = new StreamGeometry();
            using (StreamGeometryContext c = lit.Open()) { c.BeginFigure(new Point(tx, ty - th), true, true); c.LineTo(new Point(tx - tw, ty), true, false); c.LineTo(new Point(tx + 0.017 * W, ty), true, false); }
            lit.Freeze();
            StreamGeometry shade = new StreamGeometry();
            using (StreamGeometryContext c = shade.Open()) { c.BeginFigure(new Point(tx, ty - th), true, true); c.LineTo(new Point(tx + 0.017 * W, ty), true, false); c.LineTo(new Point(tx + tw * 0.7, ty), true, false); }
            shade.Freeze();
            dc.DrawGeometry(LG(1, 0, 0, 0, GS("#C26A34", 255, 0), GS("#5A2F26", 255, 0.55), GS("#1D1620", 255, 1)), null, lit);
            dc.DrawGeometry(Solid("#0B0C1D", 255), null, shade);
            StreamGeometry door = new StreamGeometry();
            using (StreamGeometryContext c = door.Open()) { c.BeginFigure(new Point(tx + 0.002 * W, ty - th * 0.55), true, true); c.LineTo(new Point(tx - 0.012 * W, ty), true, false); c.LineTo(new Point(tx + 0.017 * W, ty), true, false); }
            door.Freeze();
            dc.DrawGeometry(Solid("#1A0E12", 255), null, door);
            // logs under the fire
            dc.PushTransform(new RotateTransform(-14, fireX, fireY));
            dc.DrawRoundedRectangle(Solid("#1A0F0C", 255), null, new Rect(fireX - 0.03 * W, fireY - 0.005 * H, 0.06 * W, 0.013 * H), 3, 3);
            dc.Pop();
            dc.PushTransform(new RotateTransform(14, fireX, fireY));
            dc.DrawRoundedRectangle(Solid("#241410", 255), null, new Rect(fireX - 0.03 * W, fireY - 0.005 * H, 0.06 * W, 0.013 * H), 3, 3);
            dc.Pop();
        }
        trees.Freeze();

        vignette = RG(GS("#000000", 0, 0.55), GS("#000000", 150, 1));
        glowBrush = RG(GS("#FF9A3C", 120, 0), GS("#FF6A1F", 50, 0.45), GS("#FF6A1F", 0, 1));
        flyHalo = RG(GS("#E8FF8A", 255, 0), GS("#B8FF4A", 90, 0.35), GS("#B8FF4A", 0, 1));
        flameOuter = LG(0, 1, 0, 0, GS("#FF4A12", 235, 0), GS("#FF8A1F", 220, 0.55), GS("#FFC04D", 0, 1));
        flameMid = LG(0, 1, 0, 0, GS("#FF9A1F", 245, 0), GS("#FFD84D", 235, 0.6), GS("#FFF0A0", 0, 1));
        flameCore = LG(0, 1, 0, 0, GS("#FFE27A", 255, 0), GS("#FFFBE0", 240, 0.7), GS("#FFFFFF", 0, 1));
        auroraBrushes = new LinearGradientBrush[] {
            LG(0, 0, 0, 1, GS("#3DFFA0", 0, 0), GS("#3DFFA0", 150, 0.32), GS("#27D9A0", 60, 0.7), GS("#27D9A0", 0, 1)),
            LG(0, 0, 0, 1, GS("#38C8FF", 0, 0), GS("#38C8FF", 120, 0.35), GS("#3A7BFF", 50, 0.72), GS("#3A7BFF", 0, 1)),
            LG(0, 0, 0, 1, GS("#B06CFF", 0, 0), GS("#B06CFF", 110, 0.38), GS("#FF5FB0", 40, 0.75), GS("#FF5FB0", 0, 1)) };

        // ---- star brushes: 4 colours x 8 brightness levels
        string[] sc = { "#FFFFFF", "#BFD8FF", "#FFE6BF", "#E0CCFF" };
        starBrushes = new SolidColorBrush[4][];
        for (int i = 0; i < 4; i++) { starBrushes[i] = new SolidColorBrush[8]; for (int l = 0; l < 8; l++) starBrushes[i][l] = Solid(sc[i], (byte)(40 + l * 30)); }
    }

    void InitDynamic()
    {
        Random r = new Random(5);
        stars.Clear();
        double rmax = Math.Sqrt(Math.Pow(Math.Max(pivotX, W - pivotX), 2) + Math.Pow(pivotY, 2)) + 10;
        double rmin = Math.Max(0, pivotY - H - 10);
        for (int i = 0; i < 2300; i++)
        {
            Star s = new Star();
            s.Rad = Math.Sqrt(r.NextDouble() * (rmax * rmax - rmin * rmin) + rmin * rmin);
            s.Ang = r.NextDouble() * Math.PI * 2;
            s.Size = 0.5 + 1.25 * Math.Pow(r.NextDouble(), 5);
            s.Phase = r.NextDouble() * 6.28; s.Speed = 0.6 + 2.4 * r.NextDouble();
            s.Base = 0.45 + 0.55 * r.NextDouble(); s.Col = r.Next(10) < 6 ? 0 : r.Next(1, 4);
            stars.Add(s);
        }
        flies.Clear();
        for (int i = 0; i < 38; i++)
        {
            Fly f = new Fly();
            f.Bx = W * (0.08 + 0.84 * r.NextDouble()); f.By = H * (0.66 + 0.2 * r.NextDouble());
            f.Ax = 20 + 50 * r.NextDouble(); f.Ay = 8 + 26 * r.NextDouble();
            f.Fx = 0.15 + 0.35 * r.NextDouble(); f.Fy = 0.2 + 0.5 * r.NextDouble();
            f.P1 = r.NextDouble() * 6.28; f.P2 = r.NextDouble() * 6.28;
            f.PulseSpeed = 0.5 + 1.2 * r.NextDouble(); f.PulsePhase = r.NextDouble() * 6.28;
            flies.Add(f);
        }
        meteors.Clear(); embers.Clear();
    }

    // ------------------------------------------------------------------ frame
    protected override void OnRender(DrawingContext dc)
    {
        double w = ActualWidth, h = ActualHeight;
        if (w < 10 || h < 10) return;
        if (w != W || h != H) { W = w; H = h; BuildStatic(); InitDynamic(); }
        double t = TimeOverride >= 0 ? TimeOverride : sw.Elapsed.TotalSeconds;
        double dt = Math.Max(0, Math.Min(0.25, t - lastT)); lastT = t;

        dc.DrawDrawing(back);
        DrawStars(dc, t);
        if (Aurora) DrawAurora(dc, t);
        if (Meteors) DrawMeteors(dc, t);
        dc.DrawDrawing(mountains);
        if (Fireflies) DrawFireflies(dc, t);
        dc.DrawDrawing(trees);
        DrawFire(dc, t, dt);
        dc.DrawRectangle(vignette, null, new Rect(0, 0, W, H));
    }

    void DrawStars(DrawingContext dc, double t)
    {
        double rot = 0.00032 * t;
        for (int i = 0; i < stars.Count; i++)
        {
            Star s = stars[i];
            double a = s.Ang + rot;
            double x = pivotX + s.Rad * Math.Cos(a), y = pivotY - s.Rad * Math.Sin(a);
            if (x < -4 || x > W + 4 || y < -4 || y > 0.80 * H) continue;
            double tw = s.Base * (0.55 + 0.45 * Math.Sin(t * s.Speed + s.Phase));
            int lvl = (int)(tw * 7.99); if (lvl < 0) lvl = 0; if (lvl > 7) lvl = 7;
            dc.DrawEllipse(starBrushes[s.Col][lvl], null, new Point(x, y), s.Size, s.Size);
            if (s.Size > 1.45 && tw > 0.55)
            {
                Pen p = new Pen(starBrushes[s.Col][Math.Max(0, lvl - 3)], 0.7);
                dc.DrawLine(p, new Point(x - 5, y), new Point(x + 5, y));
                dc.DrawLine(p, new Point(x, y - 5), new Point(x, y + 5));
            }
        }
    }

    void DrawAurora(DrawingContext dc, double t)
    {
        double[] x0 = { 0.03, 0.18, 0.42 }, x1 = { 0.58, 0.82, 0.99 }, by = { 0.21, 0.13, 0.18 }, hh = { 0.24, 0.22, 0.22 }, sp = { 1.0, 0.8, 1.2 };
        for (int k = 0; k < 3; k++)
        {
            int n = 48;
            Point[] top = new Point[n + 1], bot = new Point[n + 1];
            for (int j = 0; j <= n; j++)
            {
                double u = (double)j / n, x = W * (x0[k] + (x1[k] - x0[k]) * u);
                double env = Math.Pow(Math.Sin(Math.PI * u), 0.75);
                double ty = H * by[k] + 0.05 * H * Math.Sin(0.011 * x + t * 0.33 * sp[k] + k) + 0.024 * H * Math.Sin(0.029 * x - t * 0.55 * sp[k]);
                double ht = H * hh[k] * env * (0.72 + 0.28 * Math.Sin(0.019 * x + t * 0.41 + 2 * k));
                top[j] = new Point(x, ty); bot[j] = new Point(x, ty + ht);
            }
            StreamGeometry g = new StreamGeometry();
            using (StreamGeometryContext c = g.Open())
            {
                c.BeginFigure(top[0], true, true);
                for (int j = 1; j <= n; j++) c.LineTo(top[j], true, false);
                for (int j = n; j >= 0; j--) c.LineTo(bot[j], true, false);
            }
            g.Freeze();
            dc.PushOpacity(0.38 + 0.18 * Math.Sin(t * 0.27 + k * 1.7));
            dc.DrawGeometry(auroraBrushes[k], null, g);
            dc.Pop();
            // vertical rays inside the curtain give it the streaky look of a real aurora
            Pen ray = new Pen(auroraBrushes[k], 1.6);
            for (int j = 1; j < n; j++)
            {
                double flick2 = 0.5 + 0.5 * Math.Sin(t * (0.7 + (j * 7 + k * 3) % 5 * 0.13) + j * 1.7 + k);
                dc.PushOpacity(0.10 + 0.32 * flick2);
                dc.DrawLine(ray, top[j], new Point(bot[j].X, top[j].Y + (bot[j].Y - top[j].Y) * (0.55 + 0.45 * flick2)));
                dc.Pop();
            }
        }
    }

    void DrawMeteors(DrawingContext dc, double t)
    {
        if (TimeOverride < 0 && t >= nextMeteor)
        {
            Meteor m = new Meteor();
            bool dir = rng.Next(2) == 0;
            m.X = W * (dir ? 0.1 + 0.5 * rng.NextDouble() : 0.4 + 0.5 * rng.NextDouble()); m.Y = H * (0.03 + 0.22 * rng.NextDouble());
            double sp = W * (0.85 + 0.5 * rng.NextDouble());
            m.Vx = dir ? sp : -sp; m.Vy = Math.Abs(sp) * (0.28 + 0.2 * rng.NextDouble());
            m.Born = t; m.Life = 0.7 + 0.5 * rng.NextDouble(); m.Len = W * (0.13 + 0.1 * rng.NextDouble());
            meteors.Add(m);
            nextMeteor = t + 4 + 9 * rng.NextDouble();
        }
        for (int i = meteors.Count - 1; i >= 0; i--)
        {
            Meteor m = meteors[i]; double age = t - m.Born;
            if (age > m.Life) { meteors.RemoveAt(i); continue; }
            double fade = Math.Sin(Math.PI * age / m.Life);
            double hx = m.X + m.Vx * age, hy = m.Y + m.Vy * age;
            double len = Math.Sqrt(m.Vx * m.Vx + m.Vy * m.Vy);
            double tx = hx - m.Vx / len * m.Len * fade, ty = hy - m.Vy / len * m.Len * fade;
            LinearGradientBrush b = new LinearGradientBrush();
            b.MappingMode = BrushMappingMode.Absolute; b.StartPoint = new Point(tx, ty); b.EndPoint = new Point(hx, hy);
            b.GradientStops.Add(new GradientStop(Color.FromArgb(0, 200, 225, 255), 0));
            b.GradientStops.Add(new GradientStop(Color.FromArgb((byte)(255 * fade), 255, 255, 255), 1));
            Pen p = new Pen(b, 2.2); p.StartLineCap = PenLineCap.Round; p.EndLineCap = PenLineCap.Round;
            dc.DrawLine(p, new Point(tx, ty), new Point(hx, hy));
            dc.DrawEllipse(RG(GS("#FFFFFF", (byte)(230 * fade), 0), GS("#BFD8FF", 0, 1)), null, new Point(hx, hy), 7, 7);
        }
    }
    public void AddMeteor(double x, double y, double age)
    {
        Meteor m = new Meteor(); m.X = x * W; m.Y = y * H; m.Vx = W * 1.0; m.Vy = W * 0.32; m.Born = (TimeOverride >= 0 ? TimeOverride : sw.Elapsed.TotalSeconds) - age; m.Life = 1.0; m.Len = W * 0.17;
        meteors.Add(m);
    }

    void DrawFireflies(DrawingContext dc, double t)
    {
        for (int i = 0; i < flies.Count; i++)
        {
            Fly f = flies[i];
            double x = f.Bx + f.Ax * Math.Sin(t * f.Fx + f.P1) + 10 * Math.Sin(t * f.Fx * 2.7 + f.P2);
            double y = f.By + f.Ay * Math.Sin(t * f.Fy + f.P2);
            double pulse = 0.5 + 0.5 * Math.Sin(t * f.PulseSpeed + f.PulsePhase);
            double a = Math.Pow(pulse, 2.2);
            if (a < 0.04) continue;
            dc.PushOpacity(a);
            dc.DrawEllipse(flyHalo, null, new Point(x, y), 9, 9);
            dc.Pop();
            dc.DrawEllipse(Solid("#F4FFC0", (byte)(255 * Math.Min(1, a * 1.4))), null, new Point(x, y), 1.4, 1.4);
        }
    }

    void DrawFire(DrawingContext dc, double t, double dt)
    {
        double flick = 0.86 + 0.12 * Math.Sin(t * 17) + 0.06 * Math.Sin(t * 29 + 1.3) + 0.04 * Math.Sin(t * 43 + 0.4);
        // warm light thrown on the ground, the tent and the nearest trees
        dc.PushOpacity(Math.Max(0.35, Math.Min(1, flick * 0.9)));
        dc.DrawEllipse(glowBrush, null, new Point(fireX, fireY - 0.03 * H), 0.30 * W, 0.20 * H);
        dc.Pop();
        // flames: three layers of tongues
        for (int layer = 0; layer < 3; layer++)
        {
            Brush b = layer == 0 ? flameOuter : (layer == 1 ? flameMid : flameCore);
            double scale = layer == 0 ? 1.0 : (layer == 1 ? 0.7 : 0.42);
            for (int k = 0; k < 5; k++)
            {
                double ph = k * 1.9 + layer * 0.8;
                double hgt = H * (0.07 + 0.032 * (1.0 - Math.Abs(k - 2) / 2.0)) * scale * (0.80 + 0.30 * Math.Sin(t * (11 + k * 3.1) + ph) + 0.1 * Math.Sin(t * 27 + ph));
                double bw = 0.011 * W * scale * (1.1 - Math.Abs(k - 2) * 0.12);
                double bx = fireX + (k - 2) * 0.0062 * W;
                double sway = 0.006 * W * Math.Sin(t * (7 + k) + ph);
                StreamGeometry g = new StreamGeometry(); g.FillRule = FillRule.Nonzero;
                using (StreamGeometryContext c = g.Open())
                {
                    c.BeginFigure(new Point(bx - bw, fireY), true, true);
                    c.BezierTo(new Point(bx - bw * 1.1, fireY - hgt * 0.45), new Point(bx + sway * 0.6, fireY - hgt * 0.7), new Point(bx + sway, fireY - hgt), true, true);
                    c.BezierTo(new Point(bx + bw * 1.1 + sway * 0.2, fireY - hgt * 0.6), new Point(bx + bw * 1.1, fireY - hgt * 0.3), new Point(bx + bw, fireY), true, true);
                }
                g.Freeze();
                dc.DrawGeometry(b, null, g);
            }
        }
        // embers
        if (TimeOverride < 0)
            for (int i = 0; i < dt * 14; i++) { Ember e = new Ember(); e.X = fireX + (rng.NextDouble() - 0.5) * 0.018 * W; e.Y = fireY - 0.03 * H; e.Vx = (rng.NextDouble() - 0.5) * 26; e.Vy = -(30 + 60 * rng.NextDouble()); e.Born = t; e.Life = 1.5 + 2.2 * rng.NextDouble(); e.Size = 0.8 + 1.4 * rng.NextDouble(); embers.Add(e); }
        for (int i = embers.Count - 1; i >= 0; i--)
        {
            Ember e = embers[i]; double age = t - e.Born;
            if (age > e.Life || embers.Count > 120 && i < 20) { embers.RemoveAt(i); continue; }
            e.X += e.Vx * dt + 8 * Math.Sin(t * 3 + i) * dt; e.Y += e.Vy * dt; e.Vx *= (1 - 0.3 * dt);
            double k = 1 - age / e.Life;
            dc.DrawEllipse(Solid(k > 0.5 ? "#FFC35A" : "#FF7A2A", (byte)(255 * k)), null, new Point(e.X, e.Y), e.Size * (0.5 + 0.5 * k), e.Size * (0.5 + 0.5 * k));
        }
    }

    // ------------------------------------------------------------------ for preview images
    public static void RenderPng(string path, int w, int h, double time)
    {
        NightScene s = new NightScene();
        s.TimeOverride = time;
        s.Measure(new Size(w, h)); s.Arrange(new Rect(0, 0, w, h)); s.UpdateLayout();
        s.AddMeteor(0.32, 0.12, 0.45);
        s.InvalidateVisual(); s.UpdateLayout();
        RenderTargetBitmap rtb = new RenderTargetBitmap(w, h, 96, 96, PixelFormats.Pbgra32);
        rtb.Render(s);
        PngBitmapEncoder enc = new PngBitmapEncoder(); enc.Frames.Add(BitmapFrame.Create(rtb));
        using (System.IO.FileStream fs = System.IO.File.Create(path)) enc.Save(fs);
        CompositionTarget.Rendering -= s.OnFrame;
    }
}
