// DeskStudio.exe: the small program the Start menu, the sign-in task and Settings > Apps start.
// It only hands the command to desk.ps1 (next to it), hidden, so no console window ever flashes up.
//   DeskStudio.exe               open the customizer (starts the app first if needed)
//   DeskStudio.exe --startup     what the sign-in task runs
//   DeskStudio.exe --restart     restart the widgets
//   DeskStudio.exe --stop        stop every part
//   DeskStudio.exe --uninstall [--quiet]
//
// Uninstall works like the usual installers do: a running program cannot delete its own folder, so --uninstall first copies this
// small exe to a temporary folder and starts that copy (--uninstall-run <program folder>) and quits. The copy runs desk.ps1 -Uninstall,
// waits for it to finish, and only then deletes the program folder (and your settings, if you chose that). Nothing is deleted if the
// uninstall was cancelled or failed, or if the folder does not look like a Desk Studio install.
using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text.RegularExpressions;
using System.Threading;

[assembly: AssemblyTitle("Desk Studio")]
[assembly: AssemblyProduct("Desk Studio")]
[assembly: AssemblyDescription("Desk Studio")]
[assembly: AssemblyCompany("Desk Studio")]
[assembly: AssemblyCopyright("Desk Studio")]
[assembly: AssemblyVersion("1.0.0.0")]
[assembly: AssemblyFileVersion("1.0.0.0")]

static class Launcher
{
    // exit codes of desk.ps1 -Uninstall
    const int ExitCancelled = 2;        // the user said No: change nothing
    const int ExitRemoveProgram = 20;   // done: remove the program folder, keep the settings
    const int ExitRemoveAll = 21;       // done: remove the program folder and the settings folder

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    static extern int MessageBoxW(IntPtr h, string text, string caption, uint type);

    [STAThread]
    static int Main(string[] args)
    {
        string dir = AppDomain.CurrentDomain.BaseDirectory;
        string mode = "-Open"; bool quiet = false, uninstallRun = false;
        for (int i = 0; i < args.Length; i++)
        {
            switch (args[i].ToLowerInvariant())
            {
                case "--startup": mode = "-Startup"; break;
                case "--restart": mode = "-Restart"; break;
                case "--stop": mode = "-StopAll"; break;
                case "--uninstall": mode = "-Uninstall"; break;
                case "--uninstall-run":
                    mode = "-Uninstall"; uninstallRun = true;
                    if (i + 1 < args.Length) dir = args[++i];
                    break;
                case "--open": mode = "-Open"; break;
                case "--quiet": quiet = true; break;
            }
        }
        dir = AddSlash(dir);
        string script = Path.Combine(dir, "desk.ps1");
        if (!File.Exists(script))
        {
            if (mode != "-Startup") MessageBoxW(IntPtr.Zero, "Desk Studio is missing some of its files. Please run Setup again.", "Desk Studio", 0x10);
            return 1;
        }

        // step 1 of an uninstall: carry on from a temporary copy, so this program's own folder is free to be deleted
        if (mode == "-Uninstall" && !uninstallRun)
        {
            try
            {
                string tmpDir = Path.Combine(Path.GetTempPath(), "DeskStudioUninstall-" + Guid.NewGuid().ToString("N"));
                Directory.CreateDirectory(tmpDir);
                string tmpExe = Path.Combine(tmpDir, "DeskStudio.exe");
                File.Copy(Assembly.GetExecutingAssembly().Location, tmpExe, true);
                ProcessStartInfo up = new ProcessStartInfo(tmpExe, "--uninstall-run \"" + dir.TrimEnd('\\') + "\"" + (quiet ? " --quiet" : ""));
                up.UseShellExecute = false; up.CreateNoWindow = true; up.WorkingDirectory = tmpDir;
                Process.Start(up);
                return 0;
            }
            catch (Exception ex)
            {
                MessageBoxW(IntPtr.Zero, "Desk Studio could not start its uninstaller:\n" + ex.Message, "Desk Studio", 0x10);
                return 1;
            }
        }

        string ps = Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe");
        ProcessStartInfo psi = new ProcessStartInfo(ps, "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File \"" + script + "\" " + mode + (quiet ? " -Quiet" : ""));
        psi.UseShellExecute = false; psi.CreateNoWindow = true;
        // the program folder is removed afterwards, so it must not be the working folder
        psi.WorkingDirectory = mode == "-Uninstall" ? Path.GetTempPath() : dir;
        try
        {
            Process p = Process.Start(psi);
            if (mode == "-Uninstall")
            {
                p.WaitForExit();
                // step 2: the uninstall finished; now the files can go
                if (p.ExitCode == ExitRemoveProgram || p.ExitCode == ExitRemoveAll)
                {
                    if (LooksLikeInstall(dir)) DeleteFolder(dir);
                    if (p.ExitCode == ExitRemoveAll)
                    {
                        string data = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "Desk Studio");
                        if (Directory.Exists(data)) DeleteFolder(data);
                    }
                }
            }
        }
        catch (Exception ex)
        {
            MessageBoxW(IntPtr.Zero, "Desk Studio could not start Windows PowerShell:\n" + ex.Message, "Desk Studio", 0x10);
            return 1;
        }
        return 0;
    }

    static string AddSlash(string p) { return p.EndsWith("\\") ? p : p + "\\"; }

    // only a folder that is really an installed copy of Desk Studio may be deleted
    static bool LooksLikeInstall(string dir)
    {
        try
        {
            string full = Path.GetFullPath(dir).TrimEnd('\\');
            string root = (Path.GetPathRoot(full) ?? "").TrimEnd('\\');
            if (full.Length == 0 || string.Equals(full, root, StringComparison.OrdinalIgnoreCase)) return false;
            string profile = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile).TrimEnd('\\');
            if (string.Equals(full, profile, StringComparison.OrdinalIgnoreCase)) return false;
            if (!File.Exists(Path.Combine(full, "desk.ps1")) || !File.Exists(Path.Combine(full, "DeskStudio.exe"))) return false;
            string appJson = Path.Combine(full, "app.json");
            if (!File.Exists(appJson)) return false;
            return Regex.IsMatch(File.ReadAllText(appJson), "\"Installed\"\\s*:\\s*true", RegexOptions.IgnoreCase);
        }
        catch (Exception) { return false; }
    }

    // a part that is still shutting down can hold a file for a moment, so try for up to 15 seconds
    static void DeleteFolder(string dir)
    {
        for (int i = 0; i < 30; i++)
        {
            try { if (Directory.Exists(dir)) Directory.Delete(dir, true); return; }
            catch (Exception) { Thread.Sleep(500); }
        }
    }
}
