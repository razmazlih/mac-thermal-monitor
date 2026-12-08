using Microsoft.Win32;

namespace ThermalMonitor;

internal sealed record MonitorPreferences(bool NotificationsEnabled = false, int SeriousMinutes = 5, bool LaunchAtLogin = false)
{
    internal static readonly int[] DelayChoices = [1, 3, 5, 10, 15, 30];
    private const string SettingsKey = @"Software\Razmaz\ThermalMonitor";
    private const string RunKey = @"Software\Microsoft\Windows\CurrentVersion\Run";
    private const string StartupValue = "ThermalMonitorWindows";

    internal static MonitorPreferences Load()
    {
        using var settings = Registry.CurrentUser.OpenSubKey(SettingsKey);
        using var run = Registry.CurrentUser.OpenSubKey(RunKey);
        int delay = settings?.GetValue("SeriousMinutes") is int value && DelayChoices.Contains(value) ? value : 5;
        return new(settings?.GetValue("Notifications") is 1, delay,
            run?.GetValue(StartupValue) is string command && command == StartupCommand);
    }

    internal void Save(MonitorPreferences previous)
    {
        using var settings = Registry.CurrentUser.CreateSubKey(SettingsKey);
        settings.SetValue("Notifications", NotificationsEnabled ? 1 : 0);
        settings.SetValue("SeriousMinutes", SeriousMinutes);
        if (LaunchAtLogin == previous.LaunchAtLogin)
            return;

        using var run = Registry.CurrentUser.CreateSubKey(RunKey);
        if (LaunchAtLogin)
            run.SetValue(StartupValue, StartupCommand);
        else
            run.DeleteValue(StartupValue, throwOnMissingValue: false);
    }

    private static string StartupCommand => $"\"{Environment.ProcessPath}\" --background";

    internal static bool DarkMode
    {
        get
        {
            if (SystemInformation.HighContrast)
                return false;
            using var theme = Registry.CurrentUser.OpenSubKey(
                @"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize");
            return theme?.GetValue("AppsUseLightTheme") is 0;
        }
    }
}
