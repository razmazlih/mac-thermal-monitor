import XCTest
@testable import MacThermalMonitor

final class BackgroundLearningTests: XCTestCase {
    func testPowerAndThermalPolicy() {
        XCTAssertTrue(BackgroundLearning.allowed(nominal: true, lowPower: false) { true })
        XCTAssertFalse(BackgroundLearning.allowed(nominal: true, lowPower: false) { false })
        XCTAssertFalse(BackgroundLearning.allowed(nominal: true, lowPower: true) {
            XCTFail("Should skip power query"); return true
        })
        XCTAssertFalse(BackgroundLearning.allowed(nominal: false, lowPower: false) {
            XCTFail("Should skip power query"); return true
        })
    }

    func testSkipBatteryAndDiscardUnpluggedOrDelayedSample() async {
        let skipped = await BackgroundLearning.measureLoad(permitted: { false }, wait: {
            XCTFail("Battery operation should not start a measurement")
        })
        XCTAssertNil(skipped)
        var ac = true
        var time = Date()
        let unplugged = await BackgroundLearning.measureLoad(permitted: { ac }, wait: {
            ac = false
            time.addTimeInterval(2)
        }, clock: { time })
        XCTAssertFalse(ac)
        XCTAssertNil(unplugged)
        let delayed = await BackgroundLearning.measureLoad(permitted: { true }, wait: {
            time.addTimeInterval(60)
        }, clock: { time })
        XCTAssertNil(delayed)
    }

    func testOpeningMenuCancelsPendingSample() async {
        let result = await Task {
            var time = Date()
            return await BackgroundLearning.measureLoad(permitted: { true }, wait: {
                time.addTimeInterval(2)
                withUnsafeCurrentTask { $0?.cancel() }
            }, clock: { time })
        }.value
        XCTAssertNil(result)
    }

    func testBackgroundSharesHistoryButDoesNotBlendForegroundLoadOrDuplicateWrites() {
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        var profile = ThermalProfile(hardwareKey: "fixture", defaults: defaults)
        for index in 0..<30 {
            profile.recordBackground(celsius: 46, load: 0.1, now: Double(index * 300))
        }
        let high = profile.record(celsius: 71, load: 0.95, nominal: true, now: 8702)
        XCTAssertEqual(high.load, 95)
        XCTAssertNil(high.reference)
        XCTAssertEqual(high.samples, 0)
        var restored = ThermalProfile(hardwareKey: "fixture", defaults: defaults)
        XCTAssertEqual(restored.record(celsius: 46, load: 0.1, nominal: true, now: 9000).reference, 46)
    }
}
