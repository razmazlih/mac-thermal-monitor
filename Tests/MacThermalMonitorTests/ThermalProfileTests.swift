import XCTest
@testable import MacThermalMonitor

final class ThermalProfileTests: XCTestCase {
    private let suite = UUID().uuidString
    private lazy var defaults = UserDefaults(suiteName: suite)!

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private func trained() -> ThermalProfile {
        var profile = ThermalProfile(hardwareKey: "A", defaults: defaults)
        for time in stride(from: 0, to: 300, by: 10) {
            let status = profile.record(celsius: 42, load: 0.15, nominal: true, now: Double(time))
            XCTAssertNil(status.reference)
        }
        return profile
    }

    func testLocalCalibrationSurvivesRestartButNotHardwareOrWorkloadChange() {
        _ = trained()
        var restored = ThermalProfile(hardwareKey: "A", defaults: defaults)
        let learned = restored.record(celsius: 60, load: 0.1, nominal: true, now: 300)
        XCTAssertEqual(learned.reference, 42)
        XCTAssertEqual(learned.scale.boundary(.yellow), 57)
        XCTAssertEqual(learned.scale.badge(for: 60), "חום בינוני")
        XCTAssertEqual(learned.scale.nextBand(after: 60), .orange)
        XCTAssertEqual(learned.scale.boundary(.orange), 72)
        XCTAssertNil(restored.record(celsius: 60, load: 0.9, nominal: true, now: 320).reference)
        var other = ThermalProfile(hardwareKey: "B", defaults: defaults)
        XCTAssertNil(other.record(celsius: 60, load: 0.1, nominal: true, now: 300).reference)
    }

    func testOutlierRequiresContinuousHeatAndDoesNotTrainItselfAway() {
        var profile = trained()
        for tick in 0...120 {
            let result = profile.record(celsius: 70, load: 0.1, nominal: true, now: 300 + Double(tick * 2))
            XCTAssertEqual(result.sustained, tick >= 15)
            XCTAssertEqual(result.reference, 42)
        }
        XCTAssertFalse(profile.record(celsius: 70, load: 0.1, nominal: true, now: 555).sustained)
        _ = profile.record(celsius: nil, load: 0.1, nominal: true, now: 556)
        XCTAssertFalse(profile.record(celsius: 70, load: 0.1, nominal: true, now: 558).sustained)
    }

    func testInvalidAndNonNominalSamplesDoNotTrainAndBoundariesAreLimited() {
        var profile = ThermalProfile(hardwareKey: "A", defaults: defaults)
        for tick in 0..<60 {
            let status = profile.record(celsius: tick % 2 == 0 ? .nan : 88, load: 0.1,
                                        nominal: tick % 2 == 0, now: Double(tick * 10))
            XCTAssertEqual(status.samples, 0)
        }
        XCTAssertEqual(TemperatureScale(reference: 20).boundary(.yellow), 55)
        XCTAssertEqual(TemperatureScale(reference: 95).boundary(.orange), 80)
        XCTAssertEqual(TemperatureScale(reference: 20).boundary(.red), 105)
    }
}
