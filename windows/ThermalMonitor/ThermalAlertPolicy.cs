namespace ThermalMonitor;

internal enum HeatAlert { Sustained, Critical }

internal sealed class ThermalAlertPolicy
{
    private TimeSpan? hotSince;
    private bool sentSustained;
    private bool sentCritical;

    internal HeatAlert? Update(ThermalLevel level, TimeSpan now, TimeSpan delay, bool enabled)
    {
        if (level is not (ThermalLevel.Serious or ThermalLevel.Critical))
        {
            hotSince = null;
            sentSustained = sentCritical = false;
            return null;
        }

        hotSince ??= now;
        if (!enabled)
            return null;

        if (level == ThermalLevel.Critical && !sentCritical)
        {
            sentCritical = true;
            return HeatAlert.Critical;
        }

        if (level == ThermalLevel.Serious && !sentSustained && !sentCritical && now - hotSince >= delay)
        {
            sentSustained = true;
            return HeatAlert.Sustained;
        }

        return null;
    }
}
