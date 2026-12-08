namespace ThermalMonitor;

internal static class Program
{
    internal const string InstanceName = @"Local\Razmaz.ThermalMonitor.Windows";

    [STAThread]
    private static int Main(string[] args)
    {
        ApplicationConfiguration.Initialize();
        if (args is ["--smoke-test", var reportPath])
            return WindowsSmokeTest.Run(Path.GetFullPath(reportPath));

        try
        {
            bool background = args.Contains("--background", StringComparer.Ordinal);
            using var signal = new EventWaitHandle(false, EventResetMode.AutoReset, InstanceName + ".Show");
            using var instance = new Mutex(true, InstanceName, out bool firstInstance);
            if (!firstInstance)
            {
                if (!background)
                    signal.Set();
                return 0;
            }

            using var monitor = new MonitorApplication(background);
            var listener = ThreadPool.RegisterWaitForSingleObject(signal, (_, _) => monitor.RequestShow(),
                null, Timeout.Infinite, executeOnlyOnce: false);
            try
            {
                Application.Run(monitor);
            }
            finally
            {
                listener.Unregister(null);
            }
            return 0;
        }
        catch (Exception ex)
        {
            string log = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                "ThermalMonitor", "error.log");
            try
            {
                Directory.CreateDirectory(Path.GetDirectoryName(log)!);
                File.WriteAllText(log, ex.ToString());
            }
            catch (Exception e) when (e is IOException or UnauthorizedAccessException)
            {
                log = "";
            }

            MessageBox.Show($"פתיחת Thermal Monitor נכשלה.\n{log}", "Thermal Monitor",
                MessageBoxButtons.OK, MessageBoxIcon.Error, MessageBoxDefaultButton.Button1,
                MessageBoxOptions.RtlReading | MessageBoxOptions.RightAlign);
            return 1;
        }
    }
}
