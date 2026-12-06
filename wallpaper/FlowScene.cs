// "Flow": soft blurred colour clouds that drift slowly, like a calm gradient wallpaper. Original code.
// Only a few large gradient circles are drawn per frame, so it is very light.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Windows;
using System.Windows.Media;
using System.Windows.Media.Imaging;

public class FlowScene : FrameworkElement
{
    public int Fps = 24;
    public bool Paused = false;
    public double TimeOverride = -1;
    public double Speed = 1.0;

    public static readonly Dictionary<string, string[]> Palettes = new Dictionary<string, string[]>(StringComparer.OrdinalIgnoreCase) {
        // background, then the colour clouds
        { "Midnight", new string[] { "#07080D", "#1B2A6B", "#3A1F6E", "#0E4A6B", "#22305E", "#4B2A7A" } },
        { "Ocean",    new string[] { "#03121A", "#0A5C7A", "#0E7C86", "#11406B", "#1C8FA8", "#0B2F4E" } },
        { "Sunset",   new string[] { "#140A12", "#B4473A", "#D9822B", "#7A2E5C", "#E0A15A", "#4A1E4E" } },
        { "Aurora",   new string[] { "#050B10", "#1E9E7A", "#2B6FB0", "#6A3FA0", "#17C2A0", "#0F4D5C" } },
        { "Mono",     new string[] { "#0A0A0B", "#2C2C31", "#3B3B42", "#1F1F23", "#4A4A52", "#27272C" } }
    };

    class Blob { public double Cx, Cy, Ax, Ay, Fx, Fy, Px, Py, R; public Brush B; }
    List<Blob> blobs = new List<Blob>();
    Brush bg, shade, vignette;
    Stopwatch sw = Stopwatch.StartNew();
    double lastFrame = -1;

    public FlowScene() : this("Midnight") { }
    public FlowScene(string palette)
    {
        string[] p; if (!Palettes.TryGetValue(palette ?? "", out p)) p = Palettes["Midnight"];
        bg = Solid(p[0], 255);
        Random r = new Random(11);
        for (int i = 0; i < 6; i++)
        {
            Blob b = new Blob();
            b.Cx = 0.1 + 0.8 * ((i * 0.37 + r.NextDouble() * 0.2) % 1.0); b.Cy = 0.15 + 0.7 * r.NextDouble();
            b.Ax = 0.10 + 0.18 * r.NextDouble(); b.Ay = 0.08 + 0.14 * r.NextDouble();
            b.Fx = 0.020 + 0.035 * r.NextDouble(); b.Fy = 0.018 + 0.030 * r.NextDouble();
            b.Px = r.NextDouble() * 6.28; b.Py = r.NextDouble() * 6.28;
            b.R = 0.20 + 0.16 * r.NextDouble();
            RadialGradientBrush g = new RadialGradientBrush();
            string hex = p[1 + (i % (p.Length - 1))];
            g.GradientStops.Add(new GradientStop(Col(hex, 210), 0));
            g.GradientStops.Add(new GradientStop(Col(hex, 80), 0.5));
            g.GradientStops.Add(new GradientStop(Col(hex, 0), 1));
            g.Freeze(); b.B = g;
            blobs.Add(b);
        }
        shade = Solid("#000000", 46);                       // keeps white widgets easy to read
        RadialGradientBrush v = new RadialGradientBrush();
        v.RadiusX = 0.75; v.RadiusY = 0.75;
        v.GradientStops.Add(new GradientStop(Col("#000000", 0), 0.55));
        v.GradientStops.Add(new GradientStop(Col("#000000", 150), 1));
        v.Freeze(); vignette = v;
        CompositionTarget.Rendering += OnFrame;
        Unloaded += delegate { CompositionTarget.Rendering -= OnFrame; };
    }

    static Color Col(string hex, byte a) { Color c = (Color)ColorConverter.ConvertFromString(hex); c.A = a; return c; }
    static SolidColorBrush Solid(string hex, byte a) { SolidColorBrush b = new SolidColorBrush(Col(hex, a)); b.Freeze(); return b; }

    void OnFrame(object sender, EventArgs e)
    {
        if (Paused) return;
        double now = sw.Elapsed.TotalSeconds;
        if (lastFrame >= 0 && now - lastFrame < 1.0 / Fps - 0.002) return;
        lastFrame = now;
        InvalidateVisual();
    }

    protected override void OnRender(DrawingContext dc)
    {
        double W = ActualWidth, H = ActualHeight; if (W < 2 || H < 2) return;
        double t = (TimeOverride >= 0 ? TimeOverride : sw.Elapsed.TotalSeconds) * Speed;
        Rect all = new Rect(0, 0, W, H);
        dc.DrawRectangle(bg, null, all);
        double m = Math.Max(W, H);
        foreach (Blob b in blobs)
        {
            double x = W * (b.Cx + b.Ax * Math.Sin(t * b.Fx * 6.28 + b.Px));
            double y = H * (b.Cy + b.Ay * Math.Sin(t * b.Fy * 6.28 + b.Py));
            double r = m * b.R * (1 + 0.08 * Math.Sin(t * 0.05 + b.Px));
            dc.DrawEllipse(b.B, null, new Point(x, y), r, r * 0.8);
        }
        dc.DrawRectangle(shade, null, all);
        dc.DrawRectangle(vignette, null, all);
    }

    public static void RenderPng(string path, string palette, int w, int h, double time)
    {
        FlowScene s = new FlowScene(palette);
        s.TimeOverride = time;
        s.Measure(new Size(w, h)); s.Arrange(new Rect(0, 0, w, h)); s.UpdateLayout();
        RenderTargetBitmap rtb = new RenderTargetBitmap(w, h, 96, 96, PixelFormats.Pbgra32);
        rtb.Render(s);
        PngBitmapEncoder enc = new PngBitmapEncoder(); enc.Frames.Add(BitmapFrame.Create(rtb));
        using (System.IO.FileStream fs = System.IO.File.Create(path)) enc.Save(fs);
        CompositionTarget.Rendering -= s.OnFrame;
    }
}
