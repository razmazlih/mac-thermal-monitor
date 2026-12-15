import Foundation
import IOKit

enum Workload: Int {
    case rest, regular, heavy

    // A thread can migrate between cores. Limit both peak utilization and
    // total busy time in logical CPU equivalents, even on very wide Macs.
    static func classify(cpu: Double, peak: Double?, gpu: Double?, idle: TimeInterval?,
                         cores: Int = ProcessInfo.processInfo.activeProcessorCount) -> Workload? {
        guard (0...1).contains(cpu), cores > 0,
              gpu.map({ (0...1).contains($0) }) ?? true else { return nil }
        if cpu >= 0.65 || (gpu ?? 0) >= 0.65 { return .heavy }
        if cpu > 0.15 || cpu * Double(cores) >= 0.8 || (gpu ?? 0) >= 0.15 { return .regular }
        if let peak, (0.5...1).contains(peak) { return .regular }
        guard let idle, idle.isFinite, idle >= 0 else { return nil }
        if idle < 120 { return .regular }
        guard let peak, (0..<0.5).contains(peak) else { return nil }
        return .rest
    }

    func matchesInterval(cpu: Double?, peak: Double?, gpu: Double?, idle: TimeInterval?,
                         elapsed: TimeInterval, cores: Int = ProcessInfo.processInfo.activeProcessorCount) -> Bool {
        guard let cpu, (240...390).contains(elapsed),
              self != .rest || (idle ?? 0) >= elapsed else { return false }
        return Self.classify(cpu: cpu, peak: peak, gpu: gpu, idle: idle, cores: cores) == self
    }

    // Only elapsed time is read. Never request or store individual events.
    static func idleSeconds() -> TimeInterval? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOHIDSystem"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        guard let nanos = IORegistryEntryCreateCFProperty(
            service, "HIDIdleTime" as CFString, kCFAllocatorDefault, 0
        )?.takeRetainedValue() as? NSNumber else { return nil }
        return nanos.doubleValue / 1_000_000_000
    }
}
