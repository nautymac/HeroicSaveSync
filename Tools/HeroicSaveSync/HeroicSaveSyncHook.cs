// The executable set as Heroic's "before launch" / "after exit" script.
// Heroic (Node) spawns the script without a shell, so a .ps1/.bat can't be used directly - it needs an .exe.
// Runs HeroicSaveSync.ps1 from the same folder without a console window and waits for it to finish.
using System;
using System.Diagnostics;
using System.IO;

static class HeroicSaveSyncHook
{
    static int Main(string[] args)
    {
        try
        {
            string dir = AppDomain.CurrentDomain.BaseDirectory;
            string ps1 = Path.Combine(dir, "HeroicSaveSync.ps1");
            string ps = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System),
                                     @"WindowsPowerShell\v1.0\powershell.exe");
            var psi = new ProcessStartInfo(ps,
                "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File \"" + ps1 + "\" " + string.Join(" ", args));
            psi.UseShellExecute = false;
            psi.CreateNoWindow = true;
            psi.RedirectStandardOutput = true;
            psi.RedirectStandardError = true;
            psi.StandardOutputEncoding = System.Text.Encoding.UTF8;
            psi.StandardErrorEncoding = System.Text.Encoding.UTF8;
            var p = new Process();
            p.StartInfo = psi;
            p.OutputDataReceived += (s, e) => { if (e.Data != null) { try { Console.Out.WriteLine(e.Data); Console.Out.Flush(); } catch { } } };
            p.ErrorDataReceived += (s, e) => { if (e.Data != null) { try { Console.Error.WriteLine(e.Data); Console.Error.Flush(); } catch { } } };
            p.Start();
            p.BeginOutputReadLine();
            p.BeginErrorReadLine();
            p.WaitForExit();
        }
        catch (Exception ex)
        {
            try { Console.Error.WriteLine("[HeroicSaveSync] hook error: " + ex.Message); } catch { }
        }
        return 0;   // never block the game from launching
    }
}
