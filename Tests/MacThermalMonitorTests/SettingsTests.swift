import XCTest
@testable import MacThermalMonitor

final class SettingsTests: XCTestCase {
    @MainActor
    func testAlertDelayChoicesPersistAcrossLaunches() async throws {
        let suite = "SettingsTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let monitor = ThermalMonitor(defaults: defaults)
        XCTAssertEqual(monitor.seriousMinutes, 5)
        XCTAssertEqual(ThermalMonitor.durationChoices, [1, 3, 5, 10, 15, 30])
        for minutes in ThermalMonitor.durationChoices {
            monitor.seriousMinutes = minutes
            XCTAssertEqual(ThermalMonitor(defaults: defaults).seriousMinutes, minutes)
        }
    }
}
