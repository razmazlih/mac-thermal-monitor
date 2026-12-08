import XCTest
@testable import MacThermalMonitor

final class TemperatureTrendTests: XCTestCase {
    func testStartupUsesAvailableReadings() {
        var trend = TemperatureTrend()
        XCTAssertEqual(trend.record(60), 60)
        XCTAssertEqual(trend.record(61), 60.5)
    }

    func testRejectsBriefSpikeAndFollowsSustainedHeat() {
        var trend = TemperatureTrend()
        for reading in [60.0, 61, 76, 62] {
            _ = trend.record(reading)
        }
        XCTAssertEqual(trend.record(61), 61)
        XCTAssertEqual(trend.record(78), 62)
        XCTAssertEqual(trend.record(79), 76)
        XCTAssertEqual(trend.record(80), 78)
    }

    func testMissingReadingsExpireOldValues() {
        var trend = TemperatureTrend()
        XCTAssertNil(trend.record(nil))
        XCTAssertEqual(trend.record(60), 60)
        for _ in 0..<4 {
            XCTAssertEqual(trend.record(nil), 60)
        }
        XCTAssertNil(trend.record(nil))
        XCTAssertEqual(trend.record(72), 72)
    }
}
