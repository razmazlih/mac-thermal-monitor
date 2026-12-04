import Foundation

enum MonitorTimer {
    static func sleep(seconds: TimeInterval, tolerance: TimeInterval) async throws {
        if #available(macOS 13, *) {
            try await Task.sleep(for: .seconds(seconds), tolerance: .seconds(tolerance))
        } else {
            try await Task.sleep(nanoseconds: UInt64((seconds * 1_000_000_000).rounded(.up)))
        }
    }
}
