import Darwin
import Dispatch
import Foundation
import IOKit.ps

enum SystemMemoryPressure {
    case normal, warning, critical, unknown
}

enum SystemPowerSource {
    case ac, battery, ups, unknown
}

struct SystemMetrics {
    let cpuUsage: Double?
    let memoryPressure: SystemMemoryPressure
    let powerSource: SystemPowerSource

    static let unavailable = SystemMetrics(cpuUsage: nil, memoryPressure: .unknown, powerSource: .unknown)
}

@MainActor
final class SystemMetricsSampler {
    private var previousCPUTicks: host_cpu_load_info?
    private var memoryPressure: SystemMemoryPressure = .unknown
    private let memoryEvents = DispatchSource.makeMemoryPressureSource(
        eventMask: [.normal, .warning, .critical],
        queue: .main
    )

    init() {
        memoryEvents.setEventHandler { [weak self] in
            guard let self else { return }
            let event = self.memoryEvents.data
            if event.contains(.critical) {
                self.memoryPressure = .critical
            } else if event.contains(.warning) {
                self.memoryPressure = .warning
            } else if event.contains(.normal) {
                self.memoryPressure = .normal
            }
        }
        memoryEvents.activate()
    }

    deinit {
        memoryEvents.cancel()
    }

    func reset() {
        previousCPUTicks = nil
    }

    func sample() -> SystemMetrics {
        SystemMetrics(cpuUsage: sampleCPUUsage(),
                      memoryPressure: currentMemoryPressure() ?? memoryPressure,
                      powerSource: currentPowerSource())
    }

    private func currentMemoryPressure() -> SystemMemoryPressure? {
        var level: CInt = 0
        var size = MemoryLayout<CInt>.size
        guard sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0,
              size == MemoryLayout<CInt>.size else { return nil }

        // This sysctl returns the same flags used by the Dispatch pressure events.
        switch UInt(bitPattern: Int(level)) {
        case DispatchSource.MemoryPressureEvent.normal.rawValue: return .normal
        case DispatchSource.MemoryPressureEvent.warning.rawValue: return .warning
        case DispatchSource.MemoryPressureEvent.critical.rawValue: return .critical
        default: return nil
        }
    }

    private func sampleCPUUsage() -> Double? {
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }

        var info = host_cpu_load_info()
        let expectedCount = MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size
        var count = mach_msg_type_number_t(expectedCount)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: expectedCount) { output in
                host_statistics(host, HOST_CPU_LOAD_INFO, output, &count)
            }
        }
        guard result == KERN_SUCCESS, count == expectedCount else {
            reset()
            return nil
        }

        let previous = previousCPUTicks
        previousCPUTicks = info
        guard let previous else { return nil }

        // Mach increments 32-bit counters. Wrapping subtraction handles rollover between samples.
        // The tuple follows CPU_STATE_USER, CPU_STATE_SYSTEM, CPU_STATE_IDLE, CPU_STATE_NICE.
        let user = UInt64(info.cpu_ticks.0 &- previous.cpu_ticks.0)
        let system = UInt64(info.cpu_ticks.1 &- previous.cpu_ticks.1)
        let idle = UInt64(info.cpu_ticks.2 &- previous.cpu_ticks.2)
        let nice = UInt64(info.cpu_ticks.3 &- previous.cpu_ticks.3)
        let busy = user + system + nice
        let total = busy + idle
        return total > 0 ? Double(busy) / Double(total) : nil
    }

    private func currentPowerSource() -> SystemPowerSource {
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let source = IOPSGetProvidingPowerSourceType(snapshot)?.takeUnretainedValue() else {
            return .unknown
        }
        switch source as String {
        case kIOPMACPowerKey: return .ac
        case kIOPMBatteryPowerKey: return .battery
        case kIOPMUPSPowerKey: return .ups
        default: return .unknown
        }
    }
}
