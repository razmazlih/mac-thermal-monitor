using System.Drawing.Imaging;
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
                        VerifySettings(monitor, directory);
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

    private static void VerifySettings(MonitorApplication monitor, string directory)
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
                Capture(dialog, Path.Combine(directory, "settings.png"));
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
        var example = new MetricsSnapshot(87.1, 82.4, 0.82, 0.82,
            new MemoryReading(28 * gib, 64 * gib), null, MemoryPressureLevel.Normal, ThermalLevel.Serious,
            TemperatureSource: "חיישן מעבד");
        form.UpdateReading(example);
        var area = Screen.PrimaryScreen?.WorkingArea ?? Screen.GetWorkingArea(Point.Empty);
        form.ShowAt(new Point(area.Right - 10, area.Bottom));

        var advice = Find<Label>(form, "currentThermalAdvice");
        var state = Find<Label>(form, "thermalState");
        string seriousAdvice = advice.Text;
        form.UpdateReading(example with { ThermalLevel = ThermalLevel.Critical });
        Require(advice.Text != seriousAdvice && state.Text.Contains("קריטי"),
            "A change in heat level must update the state and recommendation.");
        Require(Find<Label>(form, "temperatureBand.Serious").AccessibleDescription is "הטווח הנוכחי",
            "The temperature band must follow the median independently of the thermal status.");
        form.UpdateReading(example);
        Capture(form, Path.Combine(directory, dark ? "dashboard-dark.png" : "dashboard-light.png"));
        Require(advice.Text == seriousAdvice && state.Text.Contains("גבוה"),
            "The recommendation must follow the active band.");
        Require(Find<Label>(form, "cpuTemperature").Text == "82.4",
            "The main temperature must display the rolling median.");
        Require(Find<Label>(form, "memoryUsedPercent").Text.Contains("44"),
            "The RAM readout must display the measured fraction.");

        using var measure = form.CreateGraphics();
        foreach (string name in new[] { "dashboardHeading", "heatHeading", "cpuTemperature", "thermalState",
            "temperatureColorDistance", "temperatureBandHeading", "currentThermalAdvice", "memoryUsedPercent", "memoryUsedCapacity", "processorUsage", "liveActivity" })
        {
            var label = Find<Label>(form, name);
            var measured = measure.MeasureString(label.Text, label.Font, new SizeF(label.Width, 1000),
                StringFormat.GenericTypographic);
            Require(label.Visible && form.ClientRectangle.Contains(label.Bounds)
                && measured.Height <= label.Height + 1,
                $"Dashboard text '{name}' needs {measured.Height:0.0}px in {label.Height}px at {label.Width}px width.");
        }

        form.UpdateReading(example with
        {
            CpuCelsius = null, MedianCpuCelsius = null, TemperatureSource = null,
            ThermalLevel = ThermalLevel.Unknown, ProcessorLoad = 0.21, HighProcessorLoad = null,
        });
        Require(Find<Label>(form, "processorUsage").Text.Contains("21"),
            "Live CPU load must stay visible without a thermal sensor.");
        Require(Find<Label>(form, "liveActivity").Text == "לחץ הזיכרון תקין כרגע",
            "Missing temperature must not make available memory pressure appear incomplete.");
        Require(Find<Label>(form, "cpuTemperature").Text == "—",
            "Missing temperature must not show a numeric measurement.");
        Require(Find<Label>(form, "temperatureBand.Serious").AccessibleDescription is null,
            "Unreported temperature must leave every band unselected.");

        form.UpdateReading(example with
        {
            ThermalLevel = ThermalLevel.Unknown,
            TemperatureSource = TemperatureReading.FirmwareSource,
        });
        Require(Find<Label>(form, "cpuTemperature").Text == "82.4" &&
            Find<Label>(form, "heatHeading").Text.Contains(TemperatureReading.FirmwareSource) &&
            Find<Label>(form, "temperatureBand.Serious").AccessibleDescription is null,
            "Firmware temperature must be visible without selecting a CPU heat band.");
    }

    private static void Capture(Form form, string path)
    {
        form.Refresh();
        using var bitmap = new Bitmap(form.Width, form.Height);
        form.DrawToBitmap(bitmap, new Rectangle(Point.Empty, bitmap.Size));
        bitmap.Save(path, ImageFormat.Png);
    }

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
