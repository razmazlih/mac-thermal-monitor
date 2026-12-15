import XCTest
@testable import MacThermalMonitor

final class ThermalHistoryMigrationTests: XCTestCase {
    func testUpgradeResetsOnlyObsoleteProfilesAndKeepsNewSamplesOnRelaunch() throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let now = Date()
        let sample = ThermalSample(temperature: 42, date: now, gpuChecked: true)
        let data = try JSONEncoder().encode([[sample], [], []])
        defaults.set([[42.0], [], []], forKey: "thermalHistory.v1.A")
        defaults.set(data, forKey: "thermalHistory.v2.A")
        defaults.set(data, forKey: "thermalHistory.v2.B")
        defaults.set(7, forKey: "thermal.seriousMinutes")
        defaults.set(data, forKey: "thermalHistory.v20.A")

        ThermalProfile.removeLegacyHistory(defaults: defaults)
        XCTAssertNil(defaults.object(forKey: "thermalHistory.v1.A"))
        XCTAssertNil(defaults.object(forKey: "thermalHistory.v2.A"))
        XCTAssertNil(defaults.object(forKey: "thermalHistory.v2.B"))
        XCTAssertEqual(defaults.integer(forKey: "thermal.seriousMinutes"), 7)
        XCTAssertEqual(defaults.data(forKey: "thermalHistory.v20.A"), data)

        let key = ThermalProfile.storageKey("A")
        XCTAssertEqual(key, "thermalHistory.v3.A")
        XCTAssertEqual(ThermalSample.load(key: key, defaults: defaults, now: now).map(\.count), [0, 0, 0])
        defaults.set(data, forKey: key)
        ThermalProfile.removeLegacyHistory(defaults: defaults)
        XCTAssertEqual(ThermalSample.load(key: key, defaults: defaults, now: now).map(\.count), [1, 0, 0])
    }
}
