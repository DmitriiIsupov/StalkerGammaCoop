using System;
using System.Diagnostics;
using System.IO;
using System.Net;
using System.Windows.Forms;

internal static class Program
{
    private const string ScriptName = "GAMMA-Zone-Launcher.ps1";
    private const string ScriptUrl =
        "https://raw.githubusercontent.com/DmitriiIsupov/StalkerGammaCoop/main/files/GAMMA-Zone-Launcher.ps1";

    [STAThread]
    private static int Main()
    {
        try
        {
            ServicePointManager.SecurityProtocol = SecurityProtocolType.Tls12;
            string dir = AppDomain.CurrentDomain.BaseDirectory;
            string script = ResolveScript(dir);
            if (script == null)
            {
                script = Path.Combine(Path.GetTempPath(), ScriptName);
                using (var client = new WebClient())
                {
                    client.DownloadFile(ScriptUrl, script);
                }
            }

            string powershell = Path.Combine(
                Environment.SystemDirectory,
                @"WindowsPowerShell\v1.0\powershell.exe");
            Process.Start(new ProcessStartInfo
            {
                FileName = powershell,
                Arguments = "-STA -NoLogo -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File \"" + script + "\"",
                UseShellExecute = false
            });
            return 0;
        }
        catch (Exception ex)
        {
            MessageBox.Show(ex.Message, "GAMMA Zone", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        }
    }

    private static string ResolveScript(string dir)
    {
        string[] candidates =
        {
            Path.Combine(dir, "files", ScriptName),
            Path.Combine(dir, ScriptName)
        };
        foreach (string path in candidates)
        {
            string pending = path + ".new";
            if (File.Exists(pending))
            {
                try
                {
                    File.Copy(pending, path, true);
                    File.Delete(pending);
                }
                catch
                {
                    return pending;
                }
            }
            if (File.Exists(path)) return path;
        }
        return null;
    }
}
