import Foundation
import IOKit

enum GPUUsage {
    // Drivers publish different statistics. Read only the registry property,
    // without opening a graphics device or submitting any rendering work.
    static func current() -> Double? {
        var iterator: io_iterator_t = 0
        guard let matching = IOServiceMatching("IOAccelerator"),
              IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS
        else { return nil }
        defer { IOObjectRelease(iterator) }

        var busiest: Double?
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            guard let stats = IORegistryEntryCreateCFProperty(
                service, "PerformanceStatistics" as CFString, kCFAllocatorDefault, 0
            )?.takeRetainedValue() as? NSDictionary,
            let load = utilization(in: stats) else { continue }
            busiest = max(busiest ?? 0, load)
        }
        return busiest
    }

    static func utilization(in stats: NSDictionary) -> Double? {
        // Whole-device counters only. A single rendering stage can be idle
        // while compute work is running. Missing telemetry is not zero load.
        for key in ["Device Utilization %", "GPU Activity(%)"] {
            guard let value = stats[key] as? NSNumber,
                  CFGetTypeID(value) != CFBooleanGetTypeID(),
                  (0...100).contains(value.doubleValue) else { continue }
            return value.doubleValue / 100
        }
        return nil
    }
}
