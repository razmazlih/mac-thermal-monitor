namespace ThermalMonitor;

internal static class MetricsRules
{
    internal const double FairBoundary = 65;
    internal const double SeriousBoundary = 80;
    internal const double CriticalBoundary = 105;

    internal static bool IsPlausibleTemperature(double celsius) =>
        double.IsFinite(celsius) && celsius > 0 && celsius <= 150;

    internal static ThermalLevel ThermalLevelFor(double? cpuCelsius, bool throttlingForHeat = false)
    {
        if (cpuCelsius is not { } value || !IsPlausibleTemperature(value))
            return throttlingForHeat ? ThermalLevel.Serious : ThermalLevel.Unknown;
        if (value >= CriticalBoundary)
            return ThermalLevel.Critical;
        if (throttlingForHeat || value >= SeriousBoundary)
            return ThermalLevel.Serious;
        if (value >= FairBoundary)
            return ThermalLevel.Fair;
        return ThermalLevel.Nominal;
    }
}

internal sealed class TemperatureTrend
{
    private readonly Queue<double?> _samples = new();
    internal string? Source { get; private set; }

    internal void Reset()
    {
        _samples.Clear();
        Source = null;
    }

    internal double? Record(double? celsius, string? source = null)
    {
        // Do not average a firmware zone with a CPU sensor. Missing slots still advance the window.
        if (celsius.HasValue && Source != source)
        {
            _samples.Clear();
            Source = source;
        }
        _samples.Enqueue(celsius);
        if (_samples.Count > 5)
            _samples.Dequeue();

        var sorted = _samples.OfType<double>().Order().ToArray();
        var middle = sorted.Length / 2;
        return sorted.Length switch
        {
            0 => null,
            var count when count % 2 == 0 => (sorted[middle - 1] + sorted[middle]) / 2,
            _ => sorted[middle]
        };
    }
}

internal sealed class MemoryTrend
{
    private const double BytesPerGiB = 1_073_741_824;
    private readonly List<(TimeSpan At, ulong UsedBytes)> _samples = new();

    internal void Reset() => _samples.Clear();

    internal double? Record(MemoryReading? memory, TimeSpan now)
    {
        if (memory is null || (_samples.Count > 0 &&
            (now < _samples[^1].At || now - _samples[^1].At > TimeSpan.FromSeconds(6))))
            Reset();
        if (memory is null)
            return null;

        _samples.RemoveAll(sample => now - sample.At > TimeSpan.FromMinutes(1));
        _samples.Add((now, memory.UsedBytes));
        if (now - _samples[0].At < TimeSpan.FromSeconds(12))
            return null;

        var difference = (double)memory.UsedBytes - _samples[0].UsedBytes;
        var threshold = Math.Max(BytesPerGiB / 2, memory.TotalBytes * 0.02);
        return Math.Abs(difference) >= threshold ? difference / BytesPerGiB : null;
    }
}
