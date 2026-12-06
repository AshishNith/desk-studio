// macOS-style system icons drawn with WPF vectors (original artwork, nothing copied from Apple or Microsoft).
// Every icon is designed on a 256 x 256 canvas and rendered at 16..256 px into a multi-size .ico.
using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Windows;
using System.Windows.Media;
using System.Windows.Media.Imaging;

public static class IconArt
{
    // ---------------------------------------------------------------- helpers
    static Color Col(string hex, byte a) { Color c = (Color)ColorConverter.ConvertFromString(hex); c.A = a; return c; }
    static SolidColorBrush Solid(string hex, byte a) { SolidColorBrush b = new SolidColorBrush(Col(hex, a)); b.Freeze(); return b; }
    static GradientStop GS(string hex, byte a, double off) { return new GradientStop(Col(hex, a), off); }
    static LinearGradientBrush LG(double x1, double y1, double x2, double y2, params GradientStop[] stops)
    {
        LinearGradientBrush b = new LinearGradientBrush(); b.StartPoint = new Point(x1, y1); b.EndPoint = new Point(x2, y2);
        foreach (GradientStop s in stops) b.GradientStops.Add(s);
        b.Freeze(); return b;
    }
    static RadialGradientBrush RG(params GradientStop[] stops)
    {
        RadialGradientBrush b = new RadialGradientBrush();
        foreach (GradientStop s in stops) b.GradientStops.Add(s);
        b.Freeze(); return b;
    }
    static Pen P(string hex, byte a, double w) { Pen p = new Pen(Solid(hex, a), w); p.StartLineCap = PenLineCap.Round; p.EndLineCap = PenLineCap.Round; p.LineJoin = PenLineJoin.Round; p.Freeze(); return p; }
    static void Shadow(DrawingContext dc, double cx, double cy, double rx, double ry, byte a)
    {
        dc.DrawEllipse(RG(GS("#000000", a, 0), GS("#000000", 0, 1)), null, new Point(cx, cy), rx, ry);
    }
    static void Line(DrawingContext dc, Pen p, double x1, double y1, double x2, double y2) { dc.DrawLine(p, new Point(x1, y1), new Point(x2, y2)); }
    static StreamGeometry Poly(params double[] xy)
    {
        StreamGeometry g = new StreamGeometry();
        using (StreamGeometryContext c = g.Open())
        {
            c.BeginFigure(new Point(xy[0], xy[1]), true, true);
            for (int i = 2; i < xy.Length; i += 2) c.LineTo(new Point(xy[i], xy[i + 1]), true, false);
        }
        g.Freeze(); return g;
    }

    // ---------------------------------------------------------------- folders
    // glyph: 0 none, 1 documents, 2 downloads, 3 pictures, 4 music, 5 videos, 6 desktop, 7 user
    // folder colour (the dashboard's Icons page); F = tab top, tab bottom, back top, back bottom, front top, front middle, front bottom, shade
    public static readonly Dictionary<string, string[]> FolderColors = new Dictionary<string, string[]>(StringComparer.OrdinalIgnoreCase) {
        { "Blue",     new string[] { "#4BA3F7", "#2C73DB", "#58ABF8", "#2D74DC", "#97D6FF", "#4DA8F8", "#2F82EC", "#0A2A6B", "#3C86E6" } },
        { "Graphite", new string[] { "#9AA0AA", "#5F6570", "#A3A9B3", "#626873", "#D2D6DC", "#9EA4AD", "#6B717C", "#1E2229", "#6B717C" } },
        { "Purple",   new string[] { "#A98BF5", "#6A48D6", "#B396F7", "#6D4BD8", "#D6C6FF", "#A88AF4", "#7650E0", "#2A1466", "#7650E0" } },
        { "Pink",     new string[] { "#F58BB8", "#D44E86", "#F796C0", "#D6528A", "#FFC6DE", "#F48AB7", "#DE5891", "#6B1238", "#DE5891" } },
        { "Green",    new string[] { "#6FD28A", "#2FA24E", "#7AD894", "#33A653", "#B8F0C6", "#70D38B", "#36AE58", "#0D4A1E", "#36AE58" } },
        { "Orange",   new string[] { "#F9B25A", "#E07A1E", "#FABB68", "#E27F24", "#FFDDB0", "#F8B159", "#E9862A", "#6B3205", "#E9862A" } },
        { "Yellow",   new string[] { "#F7D774", "#D9A93A", "#F9DC80", "#DBAD3E", "#FFF0BC", "#F6D670", "#DFB042", "#6B4E08", "#C9962A" } }
    };
    public static string[] F = FolderColors["Blue"];
    public static void SetFolderColor(string name) { string[] f; F = FolderColors.TryGetValue(name ?? "", out f) ? f : FolderColors["Blue"]; }
    public static void Folder(DrawingContext dc, int glyph)
    {
        Shadow(dc, 128, 228, 106, 13, 95);
        dc.DrawRoundedRectangle(LG(0, 0, 0, 1, GS(F[0], 255, 0), GS(F[1], 255, 1)), null, new Rect(24, 44, 96, 50), 14, 14);          // tab
        dc.DrawRoundedRectangle(LG(0, 0, 0, 1, GS(F[2], 255, 0), GS(F[3], 255, 1)), null, new Rect(20, 66, 216, 152), 20, 20);        // back
        dc.DrawRoundedRectangle(LG(0, 0, 0, 1, GS(F[4], 255, 0), GS(F[5], 255, 0.5), GS(F[6], 255, 1)), null, new Rect(20, 94, 216, 124), 20, 20);   // front
        dc.DrawRoundedRectangle(null, P("#FFFFFF", 120, 2.2), new Rect(21.2, 95.2, 213.6, 121.6), 19, 19);                                      // top light edge
        dc.DrawRoundedRectangle(LG(0, 0, 0, 1, GS("#000000", 0, 0), GS(F[7], 70, 1)), null, new Rect(20, 176, 216, 42), 20, 20);          // soft shade at the bottom
        if (glyph > 0) Glyph(dc, glyph, 128, 160, 1.0);
    }
    static void Glyph(DrawingContext dc, int kind, double cx, double cy, double s)
    {
        dc.PushTransform(new TranslateTransform(cx, cy));
        dc.PushTransform(new ScaleTransform(s, s));
        SolidColorBrush fill = Solid("#FFFFFF", 236); Pen st = P("#FFFFFF", 236, 9);
        switch (kind)
        {
            case 1: // page with lines
                dc.DrawRoundedRectangle(fill, null, new Rect(-24, -32, 48, 62), 8, 8);
                Line(dc, P(F[8], 255, 5), -13, -12, 13, -12); Line(dc, P(F[8], 255, 5), -13, 2, 13, 2); Line(dc, P(F[8], 255, 5), -13, 16, 3, 16);
                break;
            case 2: // down arrow
                Line(dc, st, 0, -28, 0, 20); Line(dc, st, -20, 2, 0, 22); Line(dc, st, 20, 2, 0, 22);
                break;
            case 3: // picture: frame, sun, mountains
                dc.DrawRoundedRectangle(null, P("#FFFFFF", 236, 7), new Rect(-32, -24, 64, 50), 9, 9);
                dc.DrawEllipse(fill, null, new Point(-12, -8), 6, 6);
                dc.DrawGeometry(fill, null, Poly(-30, 22, -8, -2, 6, 12, 14, 4, 30, 22));
                break;
            case 4: // music note
                Line(dc, P("#FFFFFF", 236, 8), -8, 22, -8, -26); Line(dc, P("#FFFFFF", 236, 8), -8, -26, 22, -32); Line(dc, P("#FFFFFF", 236, 8), 22, -32, 22, 14);
                dc.DrawEllipse(fill, null, new Point(-16, 24), 12, 9); dc.DrawEllipse(fill, null, new Point(14, 16), 12, 9);
                break;
            case 5: // play in a circle
                dc.DrawEllipse(null, P("#FFFFFF", 236, 7), new Point(0, 0), 32, 32);
                dc.DrawGeometry(fill, null, Poly(-9, -16, 20, 0, -9, 16));
                break;
            case 6: // monitor
                dc.DrawRoundedRectangle(null, P("#FFFFFF", 236, 7), new Rect(-34, -26, 68, 44), 8, 8);
                Line(dc, st, -14, 30, 14, 30); Line(dc, P("#FFFFFF", 236, 7), 0, 20, 0, 30);
                break;
            case 7: // person
                dc.DrawEllipse(fill, null, new Point(0, -14), 13, 13);
                dc.DrawGeometry(fill, null, Poly(-30, 30, -24, 8, -8, 2, 8, 2, 24, 8, 30, 30));
                break;
        }
        dc.Pop(); dc.Pop();
    }

    // ---------------------------------------------------------------- drives: 0 internal, 1 system, 2 removable
    public static void Drive(DrawingContext dc, int kind)
    {
        Shadow(dc, 128, 212, 100, 12, 95);
        if (kind == 2)
        {
            dc.DrawRoundedRectangle(LG(0, 0, 0, 1, GS("#DDE2EA", 255, 0), GS("#9EA7B6", 255, 1)), P("#7D8798", 255, 2), new Rect(98, 40, 60, 50), 8, 8);        // plug
            dc.DrawRoundedRectangle(Solid("#4B5565", 255), null, new Rect(110, 52, 10, 14), 2, 2); dc.DrawRoundedRectangle(Solid("#4B5565", 255), null, new Rect(136, 52, 10, 14), 2, 2);
            dc.DrawRoundedRectangle(LG(0, 0, 0, 1, GS("#F7F9FC", 255, 0), GS("#B8C0CC", 255, 1)), P("#8892A3", 255, 2.5), new Rect(62, 84, 132, 132), 26, 26);
            dc.DrawRoundedRectangle(LG(0, 0, 0, 1, GS("#4EA4FA", 255, 0), GS("#2B6FDA", 255, 1)), null, new Rect(80, 118, 96, 54), 12, 12);
            dc.DrawEllipse(Solid("#FFFFFF", 235), null, new Point(128, 145), 9, 9);
            return;
        }
        dc.DrawRoundedRectangle(LG(0, 0, 0, 1, GS("#F7F9FC", 255, 0), GS("#C4CBD7", 255, 0.55), GS("#9AA3B3", 255, 1)), P("#7B8597", 255, 2.5), new Rect(24, 72, 208, 134), 26, 26);
        dc.DrawRoundedRectangle(null, P("#FFFFFF", 200, 2), new Rect(26.5, 74.5, 203, 129), 24, 24);
        dc.DrawRoundedRectangle(LG(0, 0, 0, 1, GS("#B3BBC8", 255, 0), GS("#8E98A9", 255, 1)), null, new Rect(36, 160, 184, 34), 14, 14);
        dc.DrawEllipse(RG(GS("#7CFFA6", 255, 0), GS("#25D366", 255, 0.5), GS("#25D366", 0, 1)), null, new Point(198, 177), 9, 9);
        for (int i = 0; i < 4; i++) Line(dc, P("#5E687A", 200, 3), 56 + i * 12, 169, 56 + i * 12, 185);
        if (kind == 1)
        {   // four-pane "system" mark
            double x0 = 98, y0 = 92, w = 28, g = 6; string c1 = "#4FB0FF", c2 = "#1E6FE0";
            for (int r = 0; r < 2; r++) for (int c = 0; c < 2; c++)
                dc.DrawRoundedRectangle(LG(0, 0, 0, 1, GS(c1, 255, 0), GS(c2, 255, 1)), null, new Rect(x0 + c * (w + g), y0 + r * (w + g), w, w), 4, 4);
        }
        else
        {
            dc.DrawRoundedRectangle(LG(0, 0, 1, 0, GS("#C9D0DB", 255, 0), GS("#E9EDF3", 255, 1)), null, new Rect(70, 102, 116, 30), 8, 8);
        }
    }

    // ---------------------------------------------------------------- Recycle Bin
    public static void Bin(DrawingContext dc, bool full)
    {
        Shadow(dc, 128, 230, 82, 11, 90);
        if (full)
        {
            dc.PushTransform(new RotateTransform(-14, 100, 78)); dc.DrawRoundedRectangle(Solid("#FFD166", 255), null, new Rect(76, 40, 56, 44), 6, 6); dc.Pop();
            dc.PushTransform(new RotateTransform(10, 150, 72)); dc.DrawRoundedRectangle(Solid("#8ECAE6", 255), null, new Rect(124, 36, 58, 46), 6, 6); dc.Pop();
            dc.PushTransform(new RotateTransform(-4, 128, 70)); dc.DrawRoundedRectangle(Solid("#F28B8B", 255), null, new Rect(100, 28, 56, 50), 6, 6); dc.Pop();
        }
        StreamGeometry body = Poly(62, 92, 194, 92, 182, 220, 74, 220);
        dc.DrawGeometry(LG(0, 0, 1, 1, GS("#F4F8FD", 245, 0), GS("#BCD0E8", 245, 1)), P("#8EA6C4", 255, 3), body);
        for (int i = 0; i < 4; i++) Line(dc, P("#8EA6C4", 150, 4), 92 + i * 24, 108, 96 + i * 22, 204);
        dc.DrawRoundedRectangle(LG(0, 0, 0, 1, GS("#FFFFFF", 255, 0), GS("#C2D3E8", 255, 1)), P("#8EA6C4", 255, 3), new Rect(50, 70, 156, 24), 10, 10);   // lid
        dc.DrawRoundedRectangle(LG(0, 0, 0, 1, GS("#FFFFFF", 255, 0), GS("#C2D3E8", 255, 1)), P("#8EA6C4", 255, 3), new Rect(100, 54, 56, 20), 8, 8);    // handle
    }

    // ---------------------------------------------------------------- This PC (laptop) and Network (globe)
    public static void ThisPc(DrawingContext dc)
    {
        Shadow(dc, 128, 214, 112, 12, 95);
        dc.DrawRoundedRectangle(LG(0, 0, 0, 1, GS("#3A4152", 255, 0), GS("#161B26", 255, 1)), P("#0E121A", 255, 2), new Rect(42, 48, 172, 122), 12, 12);
        dc.DrawRoundedRectangle(LG(0, 0, 1, 1, GS("#4AA3FF", 255, 0), GS("#8B5CF6", 255, 0.55), GS("#FF7AB6", 255, 1)), null, new Rect(52, 58, 152, 100), 5, 5);
        dc.DrawEllipse(RG(GS("#FFFFFF", 120, 0), GS("#FFFFFF", 0, 1)), null, new Point(100, 90), 60, 34);
        dc.DrawGeometry(LG(0, 0, 0, 1, GS("#E9EDF3", 255, 0), GS("#A5AEBD", 255, 1)), P("#7B8597", 255, 2.5), Poly(26, 176, 230, 176, 214, 200, 42, 200));
        dc.DrawRoundedRectangle(Solid("#8A94A6", 255), null, new Rect(106, 178, 44, 6), 3, 3);
    }
    public static void Network(DrawingContext dc)
    {
        Shadow(dc, 128, 228, 90, 11, 90);
        dc.DrawEllipse(RG(GS("#9ADBFF", 255, 0), GS("#3C93F0", 255, 0.7), GS("#2468D6", 255, 1)), P("#1D58BD", 255, 2.5), new Point(128, 124), 94, 94);
        Pen w = P("#FFFFFF", 150, 3.5);
        dc.DrawEllipse(null, w, new Point(128, 124), 94, 36); dc.DrawEllipse(null, w, new Point(128, 124), 44, 94); dc.DrawEllipse(null, w, new Point(128, 124), 82, 94);
        Line(dc, w, 128, 30, 128, 218); Line(dc, w, 34, 124, 222, 124);
        dc.DrawEllipse(RG(GS("#FFFFFF", 150, 0), GS("#FFFFFF", 0, 1)), null, new Point(100, 76), 46, 28);
    }

    // ---------------------------------------------------------------- document pages with a coloured label
    static StreamGeometry Page()
    {
        StreamGeometry g = new StreamGeometry();
        using (StreamGeometryContext c = g.Open())
        {
            c.BeginFigure(new Point(66, 18), true, true);
            c.LineTo(new Point(166, 18), true, false);
            c.LineTo(new Point(204, 56), true, false);
            c.LineTo(new Point(204, 222), true, false);
            c.ArcTo(new Point(190, 236), new Size(14, 14), 0, false, SweepDirection.Clockwise, true, false);
            c.LineTo(new Point(66, 236), true, false);
            c.ArcTo(new Point(52, 222), new Size(14, 14), 0, false, SweepDirection.Clockwise, true, false);
            c.LineTo(new Point(52, 32), true, false);
            c.ArcTo(new Point(66, 18), new Size(14, 14), 0, false, SweepDirection.Clockwise, true, false);
        }
        g.Freeze(); return g;
    }
    // kind: 0 lines only, 1 zipper
    public static void Doc(DrawingContext dc, string label, string color, int kind)
    {
        Shadow(dc, 128, 244, 86, 8, 80);
        dc.DrawGeometry(LG(0, 0, 0, 1, GS("#FFFFFF", 255, 0), GS("#E7ECF4", 255, 1)), P("#B7C1D1", 255, 3), Page());
        dc.DrawGeometry(LG(0, 0, 1, 1, GS("#F1F4F9", 255, 0), GS("#C9D1DE", 255, 1)), P("#B7C1D1", 255, 3), Poly(166, 18, 166, 56, 204, 56));
        if (kind == 1)
        {
            for (int i = 0; i < 7; i++)
            {
                double y = 30 + i * 17; double x = (i % 2 == 0) ? 116 : 130;
                dc.DrawRoundedRectangle(Solid("#8B96A8", 255), null, new Rect(x, y, 12, 9), 2, 2);
            }
            dc.DrawRoundedRectangle(LG(0, 0, 0, 1, GS("#6AB6FF", 255, 0), GS("#2F78E0", 255, 1)), null, new Rect(112, 148, 32, 22), 6, 6);
            dc.DrawEllipse(Solid("#FFFFFF", 230), null, new Point(128, 159), 5, 5);
        }
        else
        {
            Pen ln = P("#B9C3D3", 255, 6);
            Line(dc, ln, 76, 78, 150, 78); Line(dc, ln, 76, 98, 178, 98); Line(dc, ln, 76, 118, 168, 118); Line(dc, ln, 76, 138, 150, 138);
        }
        dc.DrawRoundedRectangle(LG(0, 0, 0, 1, GS(color, 255, 0), GS(color, 215, 1)), null, new Rect(52, 168, 152, 52), 12, 12);
        dc.DrawRoundedRectangle(LG(0, 0, 0, 1, GS("#FFFFFF", 70, 0), GS("#FFFFFF", 0, 1)), null, new Rect(52, 168, 152, 24), 12, 12);
        FormattedText t = new FormattedText(label, CultureInfo.InvariantCulture, FlowDirection.LeftToRight, new Typeface(new FontFamily("Segoe UI"), FontStyles.Normal, FontWeights.Bold, FontStretches.Normal), label.Length > 3 ? 28 : 34, Brushes.White, 1.0);
        dc.DrawText(t, new Point(128 - t.Width / 2, 194 - t.Height / 2));
    }

    // ---------------------------------------------------------------- icon file writer
    public delegate void Painter(DrawingContext dc);
    static byte[] Png(Painter paint, int size)
    {
        DrawingVisual dv = new DrawingVisual();
        using (DrawingContext dc = dv.RenderOpen())
        {
            dc.PushTransform(new ScaleTransform(size / 256.0, size / 256.0));
            paint(dc);
            dc.Pop();
        }
        RenderTargetBitmap rtb = new RenderTargetBitmap(size, size, 96, 96, PixelFormats.Pbgra32);
        rtb.Render(dv);
        PngBitmapEncoder enc = new PngBitmapEncoder(); enc.Frames.Add(BitmapFrame.Create(rtb));
        using (MemoryStream ms = new MemoryStream()) { enc.Save(ms); return ms.ToArray(); }
    }
    public static void Ico(string path, Painter paint)
    {
        int[] sizes = { 16, 24, 32, 48, 64, 128, 256 };
        List<byte[]> blobs = new List<byte[]>();
        foreach (int s in sizes) blobs.Add(Png(paint, s));
        using (FileStream fs = File.Create(path))
        using (BinaryWriter w = new BinaryWriter(fs))
        {
            w.Write((short)0); w.Write((short)1); w.Write((short)sizes.Length);
            int offset = 6 + 16 * sizes.Length;
            for (int i = 0; i < sizes.Length; i++)
            {
                int s = sizes[i];
                w.Write((byte)(s == 256 ? 0 : s)); w.Write((byte)(s == 256 ? 0 : s)); w.Write((byte)0); w.Write((byte)0);
                w.Write((short)1); w.Write((short)32); w.Write(blobs[i].Length); w.Write(offset);
                offset += blobs[i].Length;
            }
            foreach (byte[] b in blobs) w.Write(b);
        }
    }

    // every icon of the theme: file name (without .ico) and how to paint it
    public static List<KeyValuePair<string, Painter>> All()
    {
        List<KeyValuePair<string, Painter>> l = new List<KeyValuePair<string, Painter>>();
        string[] fol = { "folder", "folder-documents", "folder-downloads", "folder-pictures", "folder-music", "folder-videos", "folder-desktop", "folder-user" };
        for (int i = 0; i < fol.Length; i++) { int g = i; l.Add(new KeyValuePair<string, Painter>(fol[i], delegate (DrawingContext dc) { Folder(dc, g); })); }
        l.Add(new KeyValuePair<string, Painter>("drive", delegate (DrawingContext dc) { Drive(dc, 0); }));
        l.Add(new KeyValuePair<string, Painter>("drive-system", delegate (DrawingContext dc) { Drive(dc, 1); }));
        l.Add(new KeyValuePair<string, Painter>("drive-usb", delegate (DrawingContext dc) { Drive(dc, 2); }));
        l.Add(new KeyValuePair<string, Painter>("bin-empty", delegate (DrawingContext dc) { Bin(dc, false); }));
        l.Add(new KeyValuePair<string, Painter>("bin-full", delegate (DrawingContext dc) { Bin(dc, true); }));
        l.Add(new KeyValuePair<string, Painter>("thispc", delegate (DrawingContext dc) { ThisPc(dc); }));
        l.Add(new KeyValuePair<string, Painter>("network", delegate (DrawingContext dc) { Network(dc); }));
        l.Add(new KeyValuePair<string, Painter>("file-txt", delegate (DrawingContext dc) { Doc(dc, "TXT", "#7A8699", 0); }));
        l.Add(new KeyValuePair<string, Painter>("file-zip", delegate (DrawingContext dc) { Doc(dc, "ZIP", "#F5A623", 1); }));
        l.Add(new KeyValuePair<string, Painter>("file-bat", delegate (DrawingContext dc) { Doc(dc, "BAT", "#4B5563", 0); }));
        l.Add(new KeyValuePair<string, Painter>("file-ps1", delegate (DrawingContext dc) { Doc(dc, "PS1", "#2D6BE4", 0); }));
        l.Add(new KeyValuePair<string, Painter>("file-ini", delegate (DrawingContext dc) { Doc(dc, "INI", "#8B5CF6", 0); }));
        l.Add(new KeyValuePair<string, Painter>("file-reg", delegate (DrawingContext dc) { Doc(dc, "REG", "#2FBF5B", 0); }));
        l.Add(new KeyValuePair<string, Painter>("file-dll", delegate (DrawingContext dc) { Doc(dc, "DLL", "#FF7A45", 0); }));
        return l;
    }
    public static void WriteAll(string folder)
    {
        foreach (KeyValuePair<string, Painter> kv in All()) Ico(Path.Combine(folder, kv.Key + ".ico"), kv.Value);
    }

    // a contact sheet of the whole set on a dark background, with names
    public static void Sheet(string path)
    {
        List<KeyValuePair<string, Painter>> all = All();
        int cols = 7, cell = 150, pad = 26, rows = (all.Count + cols - 1) / cols;
        int w = cols * cell + pad * 2, h = rows * (cell + 26) + pad * 2;
        DrawingVisual dv = new DrawingVisual();
        using (DrawingContext dc = dv.RenderOpen())
        {
            dc.DrawRectangle(LG(0, 0, 1, 1, GS("#0B1330", 255, 0), GS("#1A1F4A", 255, 1)), null, new Rect(0, 0, w, h));
            for (int i = 0; i < all.Count; i++)
            {
                int cx = pad + (i % cols) * cell, cy = pad + (i / cols) * (cell + 26);
                dc.PushTransform(new TranslateTransform(cx + (cell - 112) / 2.0, cy)); dc.PushTransform(new ScaleTransform(112 / 256.0, 112 / 256.0));
                all[i].Value(dc);
                dc.Pop(); dc.Pop();
                FormattedText t = new FormattedText(all[i].Key, CultureInfo.InvariantCulture, FlowDirection.LeftToRight, new Typeface("Segoe UI"), 12, Solid("#B8C6E6", 255), 1.0);
                dc.DrawText(t, new Point(cx + cell / 2.0 - t.Width / 2, cy + 120));
            }
        }
        RenderTargetBitmap rtb = new RenderTargetBitmap(w, h, 96, 96, PixelFormats.Pbgra32);
        rtb.Render(dv);
        PngBitmapEncoder enc = new PngBitmapEncoder(); enc.Frames.Add(BitmapFrame.Create(rtb));
        using (FileStream fs = File.Create(path)) enc.Save(fs);
    }
}
