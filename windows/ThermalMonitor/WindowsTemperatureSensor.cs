using System.Diagnostics;
using System.Management;
using System.Runtime.InteropServices;
using LibreHardwareMonitor.Hardware;
using PawnIoDriver = LibreHardwareMonitor.PawnIo.PawnIo;

namespace ThermalMonitor;

internal readonly record struct TemperatureReading(
    double? ProcessorCelsius, double? FirmwareCelsius = null, bool ThrottlingForHeat = false)
{
    public double? Celsius => ProcessorCelsius ?? FirmwareCelsius;
    public string? Source => ProcessorCelsius.HasValue ? "חיישן מעבד" :
        FirmwareCelsius.HasValue ? "אזור תרמי · Windows" : null;
}

internal sealed class WindowsTemperatureSensor : IDisposable
{
    private Computer? _computer;
    private bool _processorInitialized;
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
            if (!_processorInitialized)
            {
                _processorInitialized = true;
                // The library's CPU path depends on x86 CPUID and an independently installed
                // PawnIO driver. Do not start it on ARM, or install or elevate anything here.
                if (RuntimeInformation.OSArchitecture is Architecture.X64 or Architecture.X86 &&
                    PawnIoDriver.Version >= new Version(2, 0))
                {
                    _computer = new Computer { IsCpuEnabled = true };
                    _computer.Open();
                }
            }
            if (_computer is null)
                return null;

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

        try
        {
            using var searcher = new ManagementObjectSearcher(
                new ManagementScope(@"root\CIMV2"),
                new ObjectQuery("SELECT * FROM Win32_PerfFormattedData_Counters_ThermalZoneInformation"),
                new System.Management.EnumerationOptions { Timeout = TimeSpan.FromSeconds(1), Rewindable = false });
            using var zones = searcher.Get();
            double? hottest = null;
            bool throttlingForHeat = false;
            foreach (ManagementBaseObject zone in zones)
            {
                using (zone)
                {
                    var kelvin = ReadNumber(zone, "HighPrecisionTemperature") / 10;
                    var celsius = FirmwareCelsius(kelvin) ?? FirmwareCelsius(ReadNumber(zone, "Temperature"));
                    if (celsius is { } value)
                        hottest = hottest is { } previous ? Math.Max(previous, value) : value;

                    // Bit 0 distinguishes a thermal limit from an electrical-current limit (bit 1).
                    throttlingForHeat |= ReadNumber(zone, "ThrottleReasons") is { } reasons &&
                        ((uint)reasons & 1) != 0;
                }
            }
            if (hottest.HasValue || throttlingForHeat)
                return new TemperatureReading(null, hottest, throttlingForHeat);
        }
        catch (Exception ex) when (ex is ManagementException or COMException or UnauthorizedAccessException or
            InvalidOperationException or NotSupportedException or System.Security.SecurityException)
        {
            Trace.TraceWarning("Windows thermal zone provider: {0}", ex.GetType().Name);
        }

        // Some machines have no thermal zone counter or deny access. Avoid polling a failing WMI
        // provider every two seconds, while allowing it to recover without restarting the app.
        _retryFirmwareAt = now + TimeSpan.FromSeconds(30);
        return default;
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
