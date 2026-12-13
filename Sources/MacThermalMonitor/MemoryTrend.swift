import Foundation

struct MemoryTrend {
    private struct Reading {
        let uptime: TimeInterval
        let usedBytes: UInt64
    }

    private var lastSession: UInt64?
    private var readings: [Reading] = []

    mutating func record(_ memory: SystemMemoryUsage?, at uptime: TimeInterval, session: UInt64 = 0) -> Double? {
        let gap = readings.last.map { uptime - $0.uptime }
        if lastSession != session || gap.map({ $0 < 0 || $0 > 6 }) == true || memory == nil {
            readings.removeAll()
        }
        lastSession = session
        guard let memory else { return nil }

        readings.removeAll { uptime - $0.uptime > 60 }
        readings.append(Reading(uptime: uptime, usedBytes: memory.usedBytes))
        guard let first = readings.first, uptime - first.uptime >= 12 else { return nil }

        let difference = Double(memory.usedBytes) - Double(first.usedBytes)
        let minimumChange = max(536_870_912, Double(memory.totalBytes) * 0.02)
        guard abs(difference) >= minimumChange else { return nil }
        return difference / 1_073_741_824
    }
}
