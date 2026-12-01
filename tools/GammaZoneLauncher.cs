using System;
using System.Diagnostics;
using System.IO;
using System.Net;
using System.Windows.Forms;

internal static class Program
{
    private const string ScriptUrl =
        "https://raw.githubusercontent.com/DmitriiIsupov/StalkerGammaCoop/main/GAMMA-Zone-Launcher.ps1";

    [STAThread]
    private static int Main()
    {
        try
        {
            ServicePointManager.SecurityProtocol = SecurityProtocolType.Tls12;
            string dir = AppDomain.CurrentDomain.BaseDirectory;
            string script = Path.Combine(dir, "GAMMA-Zone-Launcher.ps1");
            if (!File.Exists(script))
            {
                script = Path.Combine(Path.GetTempPath(), "GAMMA-Zone-Launcher.ps1");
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
}
