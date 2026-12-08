using System.Drawing.Imaging;
using System.Runtime.InteropServices;
using System.Text.Json;

namespace ThermalMonitor;

internal static class WindowsSmokeTest
{
    internal static int Run(string reportPath)
    {
        string directory = Path.GetDirectoryName(reportPath)!;
        Directory.CreateDirectory(directory);

        Exception? uiFailure = null;
        ThreadExceptionEventHandler onUiException = (_, eventArgs) => uiFailure ??= eventArgs.Exception;
        Application.ThreadException += onUiException;
        try
        {
            VerifyAlerts();
            WindowsMetrics.VerifyPolicies();

            bool passed = false;
            string? failure = null;
            MetricsSnapshot? realReading = null;
            using var monitor = new MonitorApplication(background: false, smokeMode: true);
            using var timeout = new System.Windows.Forms.Timer { Interval = 55000 };
            timeout.Tick += (_, _) =>
            {
                timeout.Stop();
                failure = "The dashboard did not publish valid processor and RAM measurements.";
                monitor.ExitThread();
            };
            monitor.ReadingPublished += reading =>
            {
                if (reading.ProcessorLoad is not >= 0 or > 1 || reading.Memory is not { TotalBytes: > 0 })
                    return;
                realReading = reading;
                timeout.Stop();
                // Leave the sampling callback before opening a modal dialog.
                monitor.Dashboard.BeginInvoke(() =>
                {
                    try
                    {
                        VerifySettings(monitor);
                        CaptureDashboard(directory, dark: false);
                        CaptureDashboard(directory, dark: true);
                        if (uiFailure is not null)
                            throw new InvalidOperationException("The Windows UI raised a rendering exception.", uiFailure);

                        passed = true;
                    }
                    catch (Exception ex)
                    {
                        failure = ex.ToString();
                    }
                    finally
                    {
                        monitor.ExitThread();
                    }
                });
            };

            timeout.Start();
            Application.Run(monitor);
            WriteReport(reportPath, new
            {
                passed, failure,
                physicalMemoryBytes = realReading?.Memory?.TotalBytes,
                processorLoadPercent = realReading?.ProcessorLoad * 100,
                cpuTemperatureCelsius = realReading?.CpuCelsius,
                temperatureSource = realReading?.TemperatureSource,
            });
            return passed ? 0 : 1;
        }
        catch (Exception ex)
        {
            WriteReport(reportPath, new { passed = false, failure = ex.ToString() });
            return 1;
        }
        finally
        {
            Application.ThreadException -= onUiException;
        }
    }

    private static void VerifySettings(MonitorApplication monitor)
    {
        Exception? failure = null;
        using var interact = new System.Windows.Forms.Timer { Interval = 150 };
        interact.Tick += (_, _) =>
        {
            var dialog = Application.OpenForms.OfType<SettingsForm>().SingleOrDefault();
            if (dialog is null)
                return;

            interact.Stop();
            try
            {
                var alerts = Find<CheckBox>(dialog, "heatAlerts");
                var delay = Find<ComboBox>(dialog, "alertDelay");
                var startup = Find<CheckBox>(dialog, "launchAtLogin");
                Require(!delay.Enabled, "The delay must start disabled when alerts are off.");
                alerts.Checked = true;
                Require(delay.Enabled, "Enabling alerts must enable the delay selector.");
                delay.SelectedIndex = 1;
                startup.Checked = true;
                Find<Button>(dialog, "savePreferences").PerformClick();
            }
            catch (Exception ex)
            {
                failure = ex;
                dialog.Close();
            }
        };
        interact.Start();
        Find<Button>(monitor.Dashboard, "openSettings").PerformClick();
        if (failure is not null)
            throw failure;

        Require(monitor.Preferences is { NotificationsEnabled: true, SeriousMinutes: 3, LaunchAtLogin: true },
            "Saving Settings must update the active preferences.");
    }

    private static void CaptureDashboard(string directory, bool dark)
    {
        using var form = new DashboardForm(() => { }, () => { }, darkOverride: dark);
        const ulong gib = 1UL << 30;
        form.UpdateReading(new(87.1, 82.4, 0.82, 0.82,
            new MemoryReading(28 * gib, 64 * gib), null, MemoryPressureLevel.Normal, ThermalLevel.Serious,
            TemperatureSource: "חיישן מעבד"));
        var area = Screen.PrimaryScreen?.WorkingArea ?? Screen.GetWorkingArea(Point.Empty);
        form.ShowAt(new Point(area.Right - 10, area.Bottom));
        var advice = Find<Label>(form, "currentThermalAdvice");
        var critical = Find<Button>(form, "thermalAdvice.Critical");
        string actualAdvice = advice.Text;
        critical.PerformClick();
        Require(advice.Text != actualAdvice, "Selecting a thermal band must show its advice.");
        critical.PerformClick();
        Require(advice.Text == actualAdvice, "Selecting the same band again must restore live advice.");
        Require(Find<Label>(form, "cpuTemperature").Text != Find<Label>(form, "currentCPUTemperature").Text,
            "The median and live temperature must have separate readouts.");
        form.Refresh();
        _ = DwmFlush();
        using var bitmap = new Bitmap(form.ClientSize.Width, form.ClientSize.Height);
        using var graphics = Graphics.FromImage(bitmap);
        graphics.CopyFromScreen(form.PointToScreen(Point.Empty), Point.Empty, bitmap.Size);
        bitmap.Save(Path.Combine(directory, dark ? "dashboard-dark.png" : "dashboard-light.png"), ImageFormat.Png);
    }

    [DllImport("dwmapi.dll")]
    private static extern int DwmFlush();

    private static T Find<T>(Control root, string name) where T : Control
        => root.Controls.Find(name, searchAllChildren: true).OfType<T>().Single();

    private static void VerifyAlerts()
    {
        var alert = new ThermalAlertPolicy();
        var delay = TimeSpan.FromMinutes(5);
        HeatAlert? At(ThermalLevel level, int seconds, bool enabled = true)
            => alert.Update(level, TimeSpan.FromSeconds(seconds), delay, enabled);

        Require(At(ThermalLevel.Serious, 0) is null, "High heat must start the timer.");
        Require(At(ThermalLevel.Serious, 299) is null, "High heat must wait for the selected delay.");
        Require(At(ThermalLevel.Serious, 300) is HeatAlert.Sustained, "High heat must alert at the delay.");
        Require(At(ThermalLevel.Serious, 301) is null, "High heat must not repeat in an episode.");
        Require(At(ThermalLevel.Critical, 302) is HeatAlert.Critical, "Critical escalation must alert immediately.");
        Require(At(ThermalLevel.Critical, 303) is null, "Critical heat must not repeat in an episode.");
        Require(At(ThermalLevel.Nominal, 304) is null, "Recovery must reset the episode silently.");
        Require(At(ThermalLevel.Critical, 305, enabled: false) is null, "Disabled alerts must stay silent.");
        Require(At(ThermalLevel.Critical, 306) is HeatAlert.Critical, "A new critical episode must be able to alert.");
    }

    private static void Require(bool condition, string message)
    {
        if (!condition)
            throw new InvalidOperationException(message);
    }

    private static void WriteReport(string path, object report)
        => File.WriteAllText(path, JsonSerializer.Serialize(report, new JsonSerializerOptions { WriteIndented = true }));
}
