// Desk Studio Setup: copies the app to %LOCALAPPDATA%\Programs\Desk Studio (no administrator rights) and runs desk.ps1 -Install,
// which adds the Start menu entry, the start-at-sign-in task and the Settings > Apps entry (with an uninstaller).
//   Setup.exe                       the normal window
//   Setup.exe /silent               install without questions (start at sign-in on, no desktop shortcut), then open the app
//   options: /dir:"C:\Some\Folder"  /noautostart  /desktop  /nolaunch  /noimport
using System;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.IO.Compression;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using System.Windows.Forms;

[assembly: AssemblyTitle("Desk Studio Setup")]
[assembly: AssemblyProduct("Desk Studio")]
[assembly: AssemblyDescription("Desk Studio Setup")]
[assembly: AssemblyCompany("Desk Studio")]
[assembly: AssemblyCopyright("Desk Studio")]
[assembly: AssemblyVersion("1.0.1.0")]
[assembly: AssemblyFileVersion("1.0.1.0")]

static class Program
{
    [STAThread]
    static int Main(string[] args)
    {
        string dir = null; bool silent = false, noAuto = false, desktop = false, noLaunch = false, noImport = false;
        foreach (string raw in args)
        {
            string a = raw.Trim();
            string l = a.ToLowerInvariant();
            if (l.StartsWith("/dir:")) dir = a.Substring(5).Trim('"');
            else if (l == "/silent" || l == "/s") silent = true;
            else if (l == "/noautostart") noAuto = true;
            else if (l == "/desktop") desktop = true;
            else if (l == "/nolaunch") noLaunch = true;
            else if (l == "/noimport") noImport = true;
        }
        if (string.IsNullOrEmpty(dir)) dir = Path.Combine(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Programs"), "Desk Studio");
        if (silent)
        {
            string err = Installer.Run(dir, !noAuto, desktop, noImport, null);
            if (err != null) { Installer.Log(err); return 1; }
            if (!noLaunch) Installer.Launch(dir);
            return 0;
        }
        Application.EnableVisualStyles();
        Application.SetCompatibleTextRenderingDefault(false);
        Application.Run(new SetupForm(dir, noImport));
        return 0;
    }
}

static class Installer
{
    static readonly string[] Parts = { "DeskWidgets.Stop", "DeskDock.Stop", "DeskMotion.Stop", "DeskGlass.Stop", "DeskWallpaper.Stop", "DeskTaskbar.Stop", "DeskJarvis.Stop", "DeskIsland.Stop" };

    public static void Log(string text)
    {
        try { File.AppendAllText(Path.Combine(Path.GetTempPath(), "DeskStudio-Setup.log"), DateTime.Now.ToString("s") + " " + text + Environment.NewLine); } catch { }
    }
    static bool AnyRunning()
    {
        foreach (string p in Parts) { EventWaitHandle h; if (EventWaitHandle.TryOpenExisting(p, out h)) { h.Dispose(); return true; } }
        return false;
    }

    // returns null when everything worked, otherwise what went wrong
    public static string Run(string dir, bool autoStart, bool desktop, bool noImport, Action<string> say)
    {
        try
        {
            if (say != null) say("Closing Desk Studio if it is running...");
            bool any = false;
            foreach (string p in Parts) { EventWaitHandle h; if (EventWaitHandle.TryOpenExisting(p, out h)) { h.Set(); h.Dispose(); any = true; } }
            if (any)
            {
                DateTime until = DateTime.Now.AddSeconds(15);
                while (AnyRunning() && DateTime.Now < until) Thread.Sleep(300);
                Thread.Sleep(800);
            }

            if (say != null) say("Copying files...");
            Directory.CreateDirectory(dir);
            string root = Path.GetFullPath(dir).TrimEnd('\\') + "\\";
            using (Stream s = Assembly.GetExecutingAssembly().GetManifestResourceStream("payload.zip"))
            using (ZipArchive z = new ZipArchive(s, ZipArchiveMode.Read))
            {
                foreach (ZipArchiveEntry e in z.Entries)
                {
                    string target = Path.GetFullPath(Path.Combine(root, e.FullName.Replace('/', '\\')));
                    if (!target.StartsWith(root, StringComparison.OrdinalIgnoreCase)) continue;     // never outside the app folder
                    if (e.Name.Length == 0) { Directory.CreateDirectory(target); continue; }
                    Directory.CreateDirectory(Path.GetDirectoryName(target));
                    for (int attempt = 0; ; attempt++)
                    {
                        try
                        {
                            using (Stream i = e.Open())
                            using (FileStream o = File.Create(target)) i.CopyTo(o);
                            break;
                        }
                        catch (IOException) { if (attempt >= 5) throw; Thread.Sleep(800); }
                    }
                }
            }

            if (say != null) say("Setting up...");
            string ps = Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe");
            string a = "-NoProfile -ExecutionPolicy Bypass -File \"" + Path.Combine(root, "desk.ps1") + "\" -Install" +
                       (autoStart ? "" : " -NoAutoStart") + (desktop ? " -DesktopIcon" : "") + (noImport ? " -ImportFrom none" : "");
            ProcessStartInfo psi = new ProcessStartInfo(ps, a);
            psi.UseShellExecute = false; psi.CreateNoWindow = true; psi.WorkingDirectory = root;
            psi.RedirectStandardOutput = true; psi.RedirectStandardError = true;
            StringBuilder err = new StringBuilder();
            Process p2 = new Process(); p2.StartInfo = psi;
            p2.ErrorDataReceived += delegate (object o, DataReceivedEventArgs ev) { if (ev.Data != null) lock (err) err.AppendLine(ev.Data); };
            p2.Start(); p2.BeginErrorReadLine();
            string output = p2.StandardOutput.ReadToEnd();
            p2.WaitForExit();
            if (!output.Contains("installed"))
            {
                string why = (err.Length > 0 ? err.ToString() : output).Trim();
                if (why.Length > 600) why = why.Substring(0, 600);
                Log("install step failed: " + why);
                return "The last step did not finish:\n" + why;
            }
            Log("installed to " + root);
            return null;
        }
        catch (Exception ex) { Log(ex.ToString()); return ex.Message; }
    }

    public static void Launch(string dir)
    {
        try
        {
            ProcessStartInfo psi = new ProcessStartInfo(Path.Combine(dir, "DeskStudio.exe"));
            psi.UseShellExecute = false; psi.WorkingDirectory = dir;
            Process.Start(psi);
        }
        catch (Exception ex) { Log("launch: " + ex.Message); }
    }
}

class SetupForm : Form
{
    [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr h, int attr, ref int value, int size);

    static readonly Color Bg = Color.FromArgb(17, 17, 20), Fg = Color.FromArgb(245, 245, 247), Sub = Color.FromArgb(142, 142, 147);
    string dir; bool noImport;
    CheckBox cbAuto, cbDesk, cbLaunch;
    Label status;
    Button go, cancel;
    bool done;

    public SetupForm(string dir, bool noImport)
    {
        this.dir = dir; this.noImport = noImport;
        Text = "Desk Studio Setup"; FormBorderStyle = FormBorderStyle.FixedSingle; MaximizeBox = false; StartPosition = FormStartPosition.CenterScreen;
        AutoScaleMode = AutoScaleMode.Dpi; AutoScaleDimensions = new SizeF(96f, 96f);
        ClientSize = new Size(580, 400); BackColor = Bg; ForeColor = Fg; Font = new Font("Segoe UI", 10f);
        try { Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath); } catch { }

        PictureBox mark = new PictureBox(); mark.Location = new Point(36, 34); mark.Size = new Size(64, 64); mark.SizeMode = PictureBoxSizeMode.Zoom;
        try { Stream ms = Assembly.GetExecutingAssembly().GetManifestResourceStream("mark.png"); if (ms != null) mark.Image = Image.FromStream(ms); } catch { }
        Controls.Add(mark);
        Label title = new Label(); title.Text = "Desk Studio"; title.Font = new Font("Segoe UI Semibold", 22f); title.AutoSize = true; title.Location = new Point(114, 30);
        Controls.Add(title);
        Label tag = new Label(); tag.Text = "Widgets, live wallpaper, icons, taskbar and dock for Windows 11."; tag.ForeColor = Sub; tag.AutoSize = false;
        tag.Location = new Point(117, 74); tag.Size = new Size(430, 24); Controls.Add(tag);

        Label loc = new Label(); loc.Text = "Installs for you only, in:\n" + dir; loc.ForeColor = Sub; loc.Font = new Font("Segoe UI", 9f);
        loc.Location = new Point(36, 128); loc.Size = new Size(510, 40); loc.AutoEllipsis = true; Controls.Add(loc);

        cbAuto = Check("Start Desk Studio when I sign in", 184, true);
        cbDesk = Check("Add a shortcut to the desktop", 216, false);
        cbLaunch = Check("Open Desk Studio when Setup is done", 248, true);

        Label note = new Label(); note.Text = "No administrator rights needed. Remove it any time from Settings > Apps; everything it changed is put back.";
        note.ForeColor = Sub; note.Font = new Font("Segoe UI", 9f); note.Location = new Point(36, 290); note.Size = new Size(510, 40); Controls.Add(note);

        status = new Label(); status.ForeColor = Sub; status.Location = new Point(36, 352); status.Size = new Size(300, 24); Controls.Add(status);
        cancel = Btn("Cancel", new Point(352, 344), false); cancel.Click += delegate { Close(); };
        go = Btn("Install", new Point(458, 344), true); go.Click += OnGo;
        AcceptButton = go; CancelButton = cancel;
    }

    CheckBox Check(string text, int y, bool on)
    {
        CheckBox c = new CheckBox(); c.Text = text; c.Checked = on; c.AutoSize = true; c.Location = new Point(36, y);
        c.FlatStyle = FlatStyle.System; c.ForeColor = Fg; Controls.Add(c); return c;
    }
    Button Btn(string text, Point at, bool primary)
    {
        Button b = new Button(); b.Text = text; b.Location = at; b.Size = new Size(90, 34); b.FlatStyle = FlatStyle.Flat; b.Cursor = Cursors.Hand;
        b.FlatAppearance.BorderSize = 0;
        b.BackColor = primary ? Fg : Color.FromArgb(40, 40, 44); b.ForeColor = primary ? Color.FromArgb(12, 12, 14) : Fg;
        b.FlatAppearance.MouseOverBackColor = primary ? Color.FromArgb(220, 220, 224) : Color.FromArgb(56, 56, 60);
        b.Font = new Font("Segoe UI Semibold", 10f);
        Controls.Add(b); return b;
    }
    protected override void OnHandleCreated(EventArgs e)
    {
        base.OnHandleCreated(e);
        try { int on = 1; DwmSetWindowAttribute(Handle, 20, ref on, 4); } catch { }       // dark title bar
    }

    void OnGo(object sender, EventArgs e)
    {
        if (done) { Close(); return; }
        go.Enabled = false; cancel.Enabled = false; cbAuto.Enabled = false; cbDesk.Enabled = false; cbLaunch.Enabled = false;
        bool auto = cbAuto.Checked, desk = cbDesk.Checked, launch = cbLaunch.Checked;
        Thread t = new Thread(delegate ()
        {
            string err = Installer.Run(dir, auto, desk, noImport, delegate (string s) { BeginInvoke((Action)delegate { status.Text = s; }); });
            BeginInvoke((Action)delegate
            {
                if (err == null)
                {
                    done = true;
                    if (launch) { Installer.Launch(dir); Close(); return; }
                    status.Text = "Desk Studio is installed."; go.Text = "Close"; go.Enabled = true;
                }
                else
                {
                    status.Text = "Setup did not finish.";
                    MessageBox.Show(this, err, "Desk Studio Setup", MessageBoxButtons.OK, MessageBoxIcon.Warning);
                    go.Enabled = true; cancel.Enabled = true; cbAuto.Enabled = true; cbDesk.Enabled = true; cbLaunch.Enabled = true;
                }
            });
        });
        t.IsBackground = true; t.Start();
    }
}
