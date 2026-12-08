using System.Diagnostics;
using System.Management;
using System.Runtime.InteropServices;
using LibreHardwareMonitor.Hardware;
using PawnIoDriver = LibreHardwareMonitor.PawnIo.PawnIo;

namespace ThermalMonitor;

internal readonly record struct TemperatureReading(
    double? ProcessorCelsius, double? FirmwareCelsius = null, bool ThrottlingForHeat = false)
{
    internal const string FirmwareSource = "אזור תרמי · Windows";

    public double? Celsius => ProcessorCelsius ?? FirmwareCelsius;
    public string? Source => ProcessorCelsius.HasValue ? "חיישן מעבד" :
        FirmwareCelsius.HasValue ? FirmwareSource : null;
}

internal sealed class WindowsTemperatureSensor : IDisposable
{
    private Computer? _computer;
    private TimeSpan _retryProcessorAt;
    private TimeSpan _retryFirmwareAt;

    internal TemperatureReading Sample()
    {
        var processorCelsius = ReadProcessorTemperature();
        return processorCelsius.HasValue
            ? new TemperatureReading(processorCelsius)
            : ReadFirmwareTemperature();
    }

    private double? ReadProcessorTemperature()
    {
        try
        {
            if (_computer is null)
            {
                var now = Stopwatch.GetElapsedTime(0);
                if (RuntimeInformation.OSArchitecture is not (Architecture.X64 or Architecture.X86) ||
                    now < _retryProcessorAt)
                    return null;

                _retryProcessorAt = now + TimeSpan.FromSeconds(30);
                // Direct CPU access requires a separately installed PawnIO driver.
                if (PawnIoDriver.Version is not { } version || version < new Version(2, 0))
                    return null;

                var computer = new Computer { IsCpuEnabled = true };
                try
                {
                    computer.Open();
                    _computer = computer;
                }
                finally
                {
                    if (_computer is null)
                        computer.Close();
                }
            }

            double? hottest = null;
            foreach (var cpu in _computer.Hardware.Where(hardware => hardware.HardwareType == HardwareType.Cpu))
            {
                cpu.Update();
                foreach (var sensor in cpu.Sensors)
                {
                    if (sensor.SensorType != SensorType.Temperature || sensor.Value is not { } celsius ||
                        !MetricsRules.IsPlausibleTemperature(celsius) ||
                        sensor.Name.Contains("TjMax", StringComparison.OrdinalIgnoreCase))
                        continue;

                    hottest = hottest is { } previous ? Math.Max(previous, celsius) : celsius;
                }
            }
            return hottest;
        }
        catch (Exception ex) when (ex is not (OutOfMemoryException or StackOverflowException))
        {
            // Driver access can fail outside our control. Keep the Windows-native reading available.
            Trace.TraceWarning("CPU temperature provider: {0}", ex.GetType().Name);
            return null;
        }
    }

    private TemperatureReading ReadFirmwareTemperature()
    {
        var now = Stopwatch.GetElapsedTime(0);
        if (now < _retryFirmwareAt)
            return default;

        var counters = ReadThermalZones(@"root\CIMV2",
            "SELECT * FROM Win32_PerfFormattedData_Counters_ThermalZoneInformation", acpi: false);
        if (counters.FirmwareCelsius.HasValue)
            return counters;

        var acpi = ReadThermalZones(@"root\WMI",
            "SELECT CurrentTemperature FROM MSAcpi_ThermalZoneTemperature WHERE Active = TRUE", acpi: true);
        if (!acpi.FirmwareCelsius.HasValue && !counters.ThrottlingForHeat)
            _retryFirmwareAt = Stopwatch.GetElapsedTime(0) + TimeSpan.FromSeconds(30);
        return acpi with { ThrottlingForHeat = counters.ThrottlingForHeat };
    }

    private static TemperatureReading ReadThermalZones(string scope, string query, bool acpi)
    {
        try
        {
            using var searcher = new ManagementObjectSearcher(
                new ManagementScope(scope), new ObjectQuery(query),
                new System.Management.EnumerationOptions { Timeout = TimeSpan.FromSeconds(1), Rewindable = false });
            using var zones = searcher.Get();
            double? hottest = null;
            bool throttlingForHeat = false;
            foreach (ManagementBaseObject zone in zones)
            {
                using (zone)
                {
                    var celsius = acpi
                        ? FirmwareCelsius(ReadNumber(zone, "CurrentTemperature") / 10)
                        : FirmwareCelsius(ReadNumber(zone, "HighPrecisionTemperature") / 10)
                            ?? FirmwareCelsius(ReadNumber(zone, "Temperature"));
                    if (celsius is { } value)
                        hottest = hottest is { } previous ? Math.Max(previous, value) : value;

                    // Bit 0 distinguishes a thermal limit from an electrical-current limit (bit 1).
                    throttlingForHeat |= !acpi && ReadNumber(zone, "ThrottleReasons") is { } reasons &&
                        ((uint)reasons & 1) != 0;
                }
            }
            return new TemperatureReading(null, hottest, throttlingForHeat);
        }
        catch (Exception ex) when (ex is ManagementException or COMException or UnauthorizedAccessException or
            InvalidOperationException or NotSupportedException or System.Security.SecurityException)
        {
            Trace.TraceWarning("Windows thermal zone provider ({0}): {1}", scope, ex.GetType().Name);
            return default;
        }
    }

    internal static double? FirmwareCelsius(double? kelvin)
    {
        var celsius = kelvin - 273.15;
        return celsius is { } value && MetricsRules.IsPlausibleTemperature(value) ? value : null;
    }

    private static double? ReadNumber(ManagementBaseObject item, string property)
    {
        var value = item.Properties.Cast<PropertyData>().FirstOrDefault(entry => entry.Name == property)?.Value;
        return value switch
        {
            byte number => number,
            ushort number => number,
            uint number => number,
            ulong number => number,
            int number => number,
            _ => null
        };
    }

    public void Dispose() => _computer?.Close();
}
