using System.Diagnostics;
using System.Drawing.Drawing2D;
using System.Runtime.InteropServices;

namespace ThermalMonitor;

internal sealed class MonitorApplication : ApplicationContext
{
    private readonly WindowsMetrics metrics = new();
    private readonly ThermalAlertPolicy alerts = new();
    private readonly Stopwatch uptime = Stopwatch.StartNew();
    private readonly System.Windows.Forms.Timer timer = new() { Interval = 2000 };
    private readonly DashboardForm dashboard;
    private readonly NotifyIcon tray;
    private readonly ContextMenuStrip trayMenu = new() { RightToLeft = RightToLeft.Yes };
    private readonly Control dispatcher = new();
    private readonly bool smokeMode;
    private MonitorPreferences preferences;
    private Task<MetricsSnapshot>? sampling;
    private Icon? trayIcon;
    private ThermalLevel? currentLevel;
    private SettingsForm? settings;
    private TimeSpan nextBackgroundSample;
    private int dashboardSession;
    private int sampledSession = -1;
    private volatile bool exiting;

    internal event Action<MetricsSnapshot>? ReadingPublished;
    internal DashboardForm Dashboard => dashboard;
    internal MonitorPreferences Preferences => preferences;

    internal MonitorApplication(bool background, bool smokeMode = false)
    {
        this.smokeMode = smokeMode;
        preferences = smokeMode ? new() : MonitorPreferences.Load();
        _ = dispatcher.Handle;
        dashboard = new DashboardForm(OpenSettings, ExitThread, dismissOnDeactivate: !smokeMode);
        dashboard.VisibleChanged += (_, _) =>
        {
            if (!dashboard.Visible)
                return;

            dashboardSession++;
            BeginSampling();
        };

        trayMenu.Items.Add("פתיחת לוח המחוונים", null, (_, _) => ShowDashboard(Cursor.Position));
        trayMenu.Items.Add("הגדרות", null, (_, _) => OpenSettings());
        trayMenu.Items.Add(new ToolStripSeparator());
        trayMenu.Items.Add("יציאה", null, (_, _) => ExitThread());
        tray = new NotifyIcon { ContextMenuStrip = trayMenu };
        tray.MouseClick += (_, e) =>
        {
            if (e.Button != MouseButtons.Left)
                return;

            if (dashboard.Visible)
                dashboard.Hide();
            else
                ShowDashboard(Cursor.Position);
        };
        tray.BalloonTipClicked += (_, _) => ShowDashboard(DefaultAnchor());
        UpdateTray(ThermalLevel.Unknown);
        tray.Visible = true;
        timer.Tick += (_, _) => BeginSampling();
        timer.Start();

        dispatcher.BeginInvoke(() =>
        {
            if (background)
                BeginSampling();
            else
                ShowDashboard(DefaultAnchor());
        });
    }

    internal void RequestShow()
    {
        try
        {
            dispatcher.BeginInvoke(() => ShowDashboard(DefaultAnchor()));
        }
        catch (InvalidOperationException) when (exiting)
        {
        }
    }

    private Point DefaultAnchor()
    {
        Rectangle area = Screen.PrimaryScreen?.WorkingArea ?? Screen.GetWorkingArea(Cursor.Position);
        // The notification area is usually on the right; use the left edge for RTL Windows shells.
        bool rightToLeftShell = System.Globalization.CultureInfo.CurrentUICulture.TextInfo.IsRightToLeft;
        return new Point(rightToLeftShell ? area.Left + 10 : area.Right - 10, area.Bottom);
    }

    private void ShowDashboard(Point anchor)
    {
        if (settings is { Visible: true })
            settings.Activate();
        else if (!dashboard.Visible)
        {
            dashboard.UpdateReading(new(null, null, null, null, null, null, MemoryPressureLevel.Unknown,
                currentLevel ?? ThermalLevel.Unknown));
            dashboard.ShowAt(anchor);
        }
        else
            dashboard.Activate();
    }

    private async void BeginSampling()
    {
        if (exiting || sampling is not null)
            return;

        bool visible = dashboard.Visible;
        if (!visible && uptime.Elapsed < nextBackgroundSample)
            return;

        int session = dashboardSession;
        bool reset = visible && sampledSession != session;
        if (reset)
            sampledSession = session;

        sampling = Task.Run(() =>
        {
            if (reset)
                metrics.ResetDashboardHistory();

            return metrics.Sample(includeDashboard: visible);
        });

        try
        {
            MetricsSnapshot reading = await sampling;
            if (exiting)
                return;

            UpdateTray(reading.ThermalLevel);
            HeatAlert? alert = alerts.Update(reading.ThermalLevel, uptime.Elapsed,
                TimeSpan.FromMinutes(preferences.SeriousMinutes), preferences.NotificationsEnabled);
            if (alert is { } heatAlert)
                ShowAlert(heatAlert);

            if (visible && dashboard.Visible && dashboardSession == session)
            {
                dashboard.UpdateReading(reading, reading.ThermalChange < 0);
                ReadingPublished?.Invoke(reading);
            }

            nextBackgroundSample = uptime.Elapsed + TimeSpan.FromSeconds(30);
        }
        catch (Exception ex) when (ex is not (OutOfMemoryException or StackOverflowException))
        {
            Trace.TraceError(ex.ToString());
            sampledSession = -1;
            UpdateTray(ThermalLevel.Unknown);
            nextBackgroundSample = uptime.Elapsed + TimeSpan.FromSeconds(30);
        }
        finally
        {
            sampling = null;
            if (!exiting && dashboard.Visible && (!visible || dashboardSession != session))
                BeginSampling();
        }
    }

    internal void OpenSettings()
    {
        if (settings is { Visible: true })
        {
            settings.Activate();
            return;
        }

        dashboard.Hide();
        using var dialog = new SettingsForm(preferences, ApplyPreferences);
        settings = dialog;
        try
        {
            dialog.ShowDialog();
        }
        finally
        {
            settings = null;
        }
    }

    private void ApplyPreferences(MonitorPreferences updated)
    {
        if (!smokeMode)
            updated.Save(preferences);

        preferences = updated;
        nextBackgroundSample = TimeSpan.Zero;
        BeginSampling();
    }

    private void ShowAlert(HeatAlert alert)
    {
        bool critical = alert == HeatAlert.Critical;
        string title = critical ? "חום קריטי" : "חום גבוה";
        string body = critical
            ? "צמצמו עומס עכשיו ובדקו שפתחי האוורור פנויים."
            : "החום נשאר גבוה. כדאי לדחות פעולות כבדות ולבדוק את האוורור.";
        tray.ShowBalloonTip(8000, title, body, critical ? ToolTipIcon.Error : ToolTipIcon.Warning);
    }

    private void UpdateTray(ThermalLevel level)
    {
        if (currentLevel == level)
            return;

        currentLevel = level;
        (string label, Color color) = level switch
        {
            ThermalLevel.Nominal => ("תקין", Color.MediumSeaGreen),
            ThermalLevel.Fair => ("מעט מוגבר", Color.Gold),
            ThermalLevel.Serious => ("גבוה", Color.DarkOrange),
            ThermalLevel.Critical => ("קריטי", Color.Tomato),
            _ => ("לא זמין", Color.Silver),
        };

        Icon nextIcon = CreateIcon(level, color);
        tray.Icon = nextIcon;
        tray.Text = $"Thermal Monitor · מצב החום: {label}";
        trayIcon?.Dispose();
        trayIcon = nextIcon;
    }

    private static Icon CreateIcon(ThermalLevel level, Color color)
    {
        using var bitmap = new Bitmap(32, 32);
        using (Graphics graphics = Graphics.FromImage(bitmap))
        using (var pen = new Pen(color, 3) { StartCap = LineCap.Round, EndCap = LineCap.Round })
        {
            graphics.SmoothingMode = SmoothingMode.AntiAlias;
            graphics.DrawEllipse(pen, 3, 3, 26, 26);
            if (level == ThermalLevel.Nominal)
                graphics.DrawLines(pen, [new Point(9, 16), new Point(14, 21), new Point(23, 11)]);
            else
            {
                graphics.DrawLine(pen, 16, 9, 16, 17);
                graphics.DrawEllipse(pen, 15, 21, 2, 2);
            }
        }

        nint handle = bitmap.GetHicon();
        try
        {
            using Icon original = Icon.FromHandle(handle);
            return (Icon)original.Clone();
        }
        finally
        {
            _ = DestroyIcon(handle);
        }
    }

    [DllImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool DestroyIcon(nint handle);

    protected override void ExitThreadCore()
    {
        if (exiting)
            return;

        exiting = true;
        timer.Stop();
        tray.Visible = false;
        settings?.Close();
        dashboard.Hide();
        base.ExitThreadCore();
    }

    protected override void Dispose(bool disposing)
    {
        if (disposing)
        {
            exiting = true;
            timer.Dispose();
            tray.Dispose();
            trayIcon?.Dispose();
            trayMenu.Dispose();
            dashboard.Dispose();
            dispatcher.Dispose();

            if (sampling is { IsCompleted: false } pending)
                _ = pending.ContinueWith(_ => metrics.Dispose(), TaskScheduler.Default);
            else
                metrics.Dispose();
        }

        base.Dispose(disposing);
    }
}
