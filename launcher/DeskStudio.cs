// DeskStudio.exe: the small program the Start menu, the sign-in task and Settings > Apps start.
// It only hands the command to desk.ps1 (next to it), hidden, so no console window ever flashes up.
//   DeskStudio.exe               open the customizer (starts the app first if needed)
//   DeskStudio.exe --startup     what the sign-in task runs
//   DeskStudio.exe --restart     restart the widgets
//   DeskStudio.exe --stop        stop every part
//   DeskStudio.exe --uninstall [--quiet]
using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;

[assembly: AssemblyTitle("Desk Studio")]
[assembly: AssemblyProduct("Desk Studio")]
[assembly: AssemblyDescription("Desk Studio")]
[assembly: AssemblyCompany("Desk Studio")]
[assembly: AssemblyCopyright("Desk Studio")]
[assembly: AssemblyVersion("1.0.0.0")]
[assembly: AssemblyFileVersion("1.0.0.0")]

static class Launcher
{
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    static extern int MessageBoxW(IntPtr h, string text, string caption, uint type);

    [STAThread]
    static int Main(string[] args)
    {
        string dir = AppDomain.CurrentDomain.BaseDirectory;
        string mode = "-Open"; bool quiet = false;
        foreach (string a in args)
        {
            switch (a.ToLowerInvariant())
            {
                case "--startup": mode = "-Startup"; break;
                case "--restart": mode = "-Restart"; break;
                case "--stop": mode = "-StopAll"; break;
                case "--uninstall": mode = "-Uninstall"; break;
                case "--open": mode = "-Open"; break;
                case "--quiet": quiet = true; break;
            }
        }
        string script = Path.Combine(dir, "desk.ps1");
        if (!File.Exists(script))
        {
            if (mode != "-Startup") MessageBoxW(IntPtr.Zero, "Desk Studio is missing some of its files. Please run Setup again.", "Desk Studio", 0x10);
            return 1;
        }
        string ps = Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe");
        ProcessStartInfo psi = new ProcessStartInfo(ps, "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File \"" + script + "\" " + mode + (quiet ? " -Quiet" : ""));
        psi.UseShellExecute = false; psi.CreateNoWindow = true;
        // the uninstaller removes this folder afterwards, so it must not be the working folder
        psi.WorkingDirectory = mode == "-Uninstall" ? Path.GetTempPath() : dir;
        try
        {
            Process p = Process.Start(psi);
            if (mode == "-Uninstall") p.WaitForExit();          // Settings > Apps waits until it is done
        }
        catch (Exception ex)
        {
            MessageBoxW(IntPtr.Zero, "Desk Studio could not start Windows PowerShell:\n" + ex.Message, "Desk Studio", 0x10);
            return 1;
        }
        return 0;
    }
}
