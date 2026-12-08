using System.Diagnostics;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;

namespace ThermalMonitor;

internal enum ThermalLevel { Unknown, Nominal, Fair, Serious, Critical }
internal enum MemoryPressureLevel { Unknown, Normal, Warning, Critical }
internal sealed record MemoryReading(ulong UsedBytes, ulong TotalBytes)
{
    public double Fraction => (double)UsedBytes / TotalBytes;
}

internal sealed record MetricsSnapshot(
    double? CpuCelsius,
    double? MedianCpuCelsius,
    double? ProcessorLoad,
    double? HighProcessorLoad,
    MemoryReading? Memory,
    double? MemoryChangeGiB,
    MemoryPressureLevel MemoryPressure,
    ThermalLevel ThermalLevel,
    string? TemperatureSource = null,
    int ThermalChange = 0);

// Serialize Sample, ResetDashboardHistory, and Dispose on the sampling worker.
internal sealed class WindowsMetrics : IDisposable
{
    private readonly WindowsTemperatureSensor _temperature = new();
    private readonly TemperatureTrend _temperatureTrend = new();
    private readonly MemoryTrend _memoryTrend = new();
    private readonly SafeWaitHandle _lowMemory = CreateMemoryResourceNotification(0);
    private readonly SafeWaitHandle _highMemory = CreateMemoryResourceNotification(1);
    private (ulong Idle, ulong Total)? _previousCpu;
    private bool _previousHighLoad;
    private ThermalLevel _previousThermalLevel;
    private int _thermalChange;
    private TimeSpan _thermalChangeTime;

    internal static void VerifyPolicies()
    {
        static void Require(bool condition, string description)
        {
            if (!condition)
                throw new InvalidOperationException(description);
        }

        var trend = new TemperatureTrend();
        Require(trend.Record(null) is null, "An empty sensor history must show no median.");
        Require(trend.Record(30, "CPU") == 30, "First temperature in the window.");
        Require(trend.Record(90, "CPU") == 60, "Even median.");
        Require(trend.Record(null) == 60, "Missing data still has a historical median.");
        Require(trend.Record(35, "CPU") == 35, "Median ignores a single hot outlier.");
        Require(trend.Record(50, "CPU") == 42.5, "Median across five slots.");
        Require(trend.Record(60, "CPU") == 55, "The oldest slot must be evicted.");
        Require(trend.Record(44, "firmware") == 44, "Different sensors must not share a median.");
        trend.Reset();
        Require(trend.Record(null) is null, "Opening again resets the temperature window.");

        Require(MetricsRules.ThermalLevelFor(null) == ThermalLevel.Unknown, "No sensor must not report normal.");
        Require(MetricsRules.ThermalLevelFor(double.NaN) == ThermalLevel.Unknown, "Invalid sensor measurement.");
        Require(MetricsRules.ThermalLevelFor(64.9) == ThermalLevel.Nominal, "Normal band.");
        Require(MetricsRules.ThermalLevelFor(65) == ThermalLevel.Fair, "Elevated band boundary.");
        Require(MetricsRules.ThermalLevelFor(80) == ThermalLevel.Serious, "Hot band boundary.");
        Require(MetricsRules.ThermalLevelFor(105) == ThermalLevel.Critical, "Critical band boundary.");
        Require(MetricsRules.ThermalLevelFor(null, true) == ThermalLevel.Serious, "Reported thermal throttling.");
        Require(WindowsTemperatureSensor.FirmwareCelsius(0) is null, "Invalid firmware reading.");
        Require(WindowsTemperatureSensor.FirmwareCelsius(300) is { } celsius &&
            Math.Abs(celsius - 26.85) < 0.001, "Firmware Kelvin-to-Celsius conversion.");

        const ulong gib = 1_073_741_824;
        var memoryTrend = new MemoryTrend();
        var memory = new MemoryReading(8 * gib, 16 * gib);
        Require(memory.Fraction == 0.5, "RAM fraction.");
        for (var seconds = 0; seconds < 12; seconds += 2)
            Require(memoryTrend.Record(memory, TimeSpan.FromSeconds(seconds)) is null, "Memory requires a 12-second baseline.");
        Require(memoryTrend.Record(memory with { UsedBytes = 9 * gib }, TimeSpan.FromSeconds(12)) == 1,
            "A significant sustained RAM change is reported in GiB.");
        Require(memoryTrend.Record(memory with { UsedBytes = 10 * gib }, TimeSpan.FromSeconds(19)) is null,
            "A gap clears sustained memory change.");
    }

    public void ResetDashboardHistory()
    {
        _temperatureTrend.Reset();
        _memoryTrend.Reset();
        _previousCpu = null;
        _previousHighLoad = false;
    }

    public MetricsSnapshot Sample(bool includeDashboard = true)
    {
        var temperature = _temperature.Sample();
        var now = Stopwatch.GetElapsedTime(0);
        var thermalLevel = MetricsRules.ThermalLevelFor(
            temperature.ProcessorCelsius, temperature.ThrottlingForHeat);

        if (thermalLevel == ThermalLevel.Unknown)
        {
            _thermalChange = 0;
        }
        else if (_previousThermalLevel != ThermalLevel.Unknown && thermalLevel != _previousThermalLevel)
        {
            _thermalChange = thermalLevel.CompareTo(_previousThermalLevel);
            _thermalChangeTime = now;
        }
        _previousThermalLevel = thermalLevel;

        var memory = includeDashboard ? ReadMemory() : null;
        var medianCelsius = includeDashboard ? _temperatureTrend.Record(temperature.Celsius, temperature.Source) : null;
        var processorLoad = includeDashboard ? ReadProcessorLoad() : null;
        var highProcessorLoad = processorLoad >= 0.8 && _previousHighLoad ? processorLoad : null;
        if (includeDashboard)
            _previousHighLoad = processorLoad >= 0.8;

        return new MetricsSnapshot(
            temperature.Celsius,
            medianCelsius,
            processorLoad,
            highProcessorLoad,
            memory,
            includeDashboard ? _memoryTrend.Record(memory, now) : null,
            includeDashboard ? ReadMemoryPressure() : MemoryPressureLevel.Unknown,
            thermalLevel,
            temperature.Source ?? (medianCelsius.HasValue ? _temperatureTrend.Source : null),
            now - _thermalChangeTime <= TimeSpan.FromMinutes(1) ? _thermalChange : 0);
    }

    private static MemoryReading? ReadMemory()
    {
        var memory = new MemoryStatus { Length = (uint)Marshal.SizeOf<MemoryStatus>() };
        if (!GlobalMemoryStatusEx(ref memory) || memory.TotalPhysical == 0 ||
            memory.AvailablePhysical > memory.TotalPhysical)
            return null;

        return new MemoryReading(memory.TotalPhysical - memory.AvailablePhysical, memory.TotalPhysical);
    }

    private MemoryPressureLevel ReadMemoryPressure()
    {
        if (_lowMemory.IsInvalid || _highMemory.IsInvalid ||
            !QueryMemoryResourceNotification(_lowMemory, out bool low) ||
            !QueryMemoryResourceNotification(_highMemory, out bool high))
            return MemoryPressureLevel.Unknown;

        // Windows signals low and high memory separately. Between the thresholds neither is set.
        return low ? MemoryPressureLevel.Critical :
            high ? MemoryPressureLevel.Normal : MemoryPressureLevel.Warning;
    }

    private double? ReadProcessorLoad()
    {
        if (!GetSystemTimes(out var idle, out var kernel, out var user))
        {
            _previousCpu = null;
            return null;
        }

        var current = (Idle: idle.Ticks, Total: kernel.Ticks + user.Ticks);
        var previous = _previousCpu;
        _previousCpu = current;
        if (previous is not { } before || current.Total <= before.Total || current.Idle < before.Idle)
            return null;

        // GetSystemTimes includes idle time in kernel time.
        var total = current.Total - before.Total;
        var idleTicks = current.Idle - before.Idle;
        return 1 - Math.Min(1, (double)idleTicks / total);
    }

    public void Dispose()
    {
        _temperature.Dispose();
        _lowMemory.Dispose();
        _highMemory.Dispose();
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct MemoryStatus
    {
        public uint Length, Load;
        public ulong TotalPhysical, AvailablePhysical, TotalPageFile, AvailablePageFile;
        public ulong TotalVirtual, AvailableVirtual, AvailableExtendedVirtual;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct FileTime
    {
        public uint Low, High;
        public readonly ulong Ticks => ((ulong)High << 32) | Low;
    }

    [DllImport("kernel32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool GlobalMemoryStatusEx(ref MemoryStatus buffer);

    [DllImport("kernel32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool GetSystemTimes(out FileTime idle, out FileTime kernel, out FileTime user);

    [DllImport("kernel32.dll")]
    private static extern SafeWaitHandle CreateMemoryResourceNotification(int type);

    [DllImport("kernel32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool QueryMemoryResourceNotification(SafeWaitHandle resource, [MarshalAs(UnmanagedType.Bool)] out bool state);
}
