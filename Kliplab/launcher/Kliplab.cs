// Kliplab.exe - start de onderdelen van Kliplab (PowerShell-scripts in de map app).
//   Kliplab.exe                -> het Kliplab-venster (Stream-app.ps1)
//   Kliplab.exe /achtergrond   -> alleen de clip-hulp (bij het opstarten van Windows)
//   Kliplab.exe /check         -> Stream-check
//   Kliplab.exe /poster        -> alleen het posten-venster
// Wordt gebouwd door .github/workflows/kliplab.yml (csc van .NET Framework 4).
using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Threading;
using System.Windows.Forms;

[assembly: AssemblyTitle("Kliplab")]
[assembly: AssemblyDescription("Van stream naar clips, op je eigen pc")]
[assembly: AssemblyCompany("Freddy den Haan")]
[assembly: AssemblyProduct("Kliplab")]
[assembly: AssemblyCopyright("Freddy den Haan 2026 - alle rechten voorbehouden")]
[assembly: AssemblyVersion(KliplabVersie.Nummer)]
[assembly: AssemblyFileVersion(KliplabVersie.Nummer)]

static class Program
{
    [STAThread]
    static int Main(string[] args)
    {
        string map = AppDomain.CurrentDomain.BaseDirectory;
        string app = Path.Combine(map, "app");
        string keuze = args.Length > 0 ? args[0].Trim().TrimStart('/', '-').ToLowerInvariant() : "";
        string script = "Stream-app.ps1";
        bool sta = true;

        if (keuze == "achtergrond")
        {
            // Draait de clip-hulp al? Dan niets doen.
            Mutex m;
            if (Mutex.TryOpenExisting(@"Local\Kliplab-ClipHulp", out m)) { m.Dispose(); return 0; }
            script = "clip-hulp.ps1";
            sta = false;
        }
        else if (keuze == "check") { script = "StreamCheck.ps1"; }
        else if (keuze == "poster") { script = "ClipPoster.ps1"; }

        string pad = Path.Combine(app, script);
        if (!File.Exists(pad))
        {
            MessageBox.Show("Onderdeel ontbreekt: " + script + "\n\nInstalleer Kliplab opnieuw.", "Kliplab", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        }
        try
        {
            string ps = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System), @"WindowsPowerShell\v1.0\powershell.exe");
            var info = new ProcessStartInfo(ps,
                "-NoProfile " + (sta ? "-STA " : "") + "-ExecutionPolicy Bypass -WindowStyle Hidden -File \"" + pad + "\"");
            info.WorkingDirectory = app;
            info.UseShellExecute = false;
            info.CreateNoWindow = true;
            Process.Start(info);
            return 0;
        }
        catch (Exception e)
        {
            MessageBox.Show("Kliplab kon niet starten:\n\n" + e.Message, "Kliplab", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        }
    }
}
