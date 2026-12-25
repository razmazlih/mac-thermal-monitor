import Foundation
import IOKit.ps

/// Reuse the thermal watchdog. A short CPU tick delta pairs the temperature
/// with current load rather than averaging unrelated work over five minutes.
struct BackgroundLearning {
    static func allowed(nominal: Bool, lowPower: Bool, onAC: () -> Bool) -> Bool {
        nominal && !lowPower && onAC()
    }

    static func eligible() -> Bool {
        let process = ProcessInfo.processInfo
        return allowed(nominal: process.thermalState == .nominal,
                       lowPower: process.isLowPowerModeEnabled) {
            guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
                  let source = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() else {
                return false
            }
            return source as String == kIOPSACPowerValue
        }
    }

    static func measureLoad(
        permitted: () -> Bool = eligible,
        wait: () async throws -> Void = { try await MonitorTimer.sleep(seconds: 2, tolerance: 1) },
        clock: () -> Date = Date.init
    ) async -> (cpu: Double, peak: Double?)? {
        guard !Task.isCancelled, permitted() else { return nil }
        var processor = ProcessorLoad()
        var cores = CoreLoad()
        _ = cores.sample()
        let start = clock()
        _ = processor.sampleCPUUsage()
        do { try await wait() } catch { return nil }
        // Wall time also captures sleep on Monterey, where uptime pauses.
        guard !Task.isCancelled, (1...6).contains(clock().timeIntervalSince(start)),
              permitted() else { return nil }
        guard let cpu = processor.sampleCPUUsage() else { return nil }
        return (cpu, cores.sample()?.peak)
    }
}
