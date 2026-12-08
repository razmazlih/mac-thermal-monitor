import XCTest
@testable import MacThermalMonitor

final class TemperatureScaleTests: XCTestCase {
    func testPositionsFollowTemperatureWithinTheSameThermalState() throws {
        let first = try XCTUnwrap(TemperatureScale.fraction(for: 61))
        let second = try XCTUnwrap(TemperatureScale.fraction(for: 62))
        let third = try XCTUnwrap(TemperatureScale.fraction(for: 63))
        XCTAssertGreaterThan(second, first)
        XCTAssertEqual(third - second, second - first, accuracy: 0.000_001)
        XCTAssertEqual(TemperatureScale.fraction(for: 70), 0.5)
    }

    func testBoundsAndInvalidReadings() {
        XCTAssertEqual(TemperatureScale.fraction(for: 4), 0)
        XCTAssertEqual(TemperatureScale.fraction(for: 135), 1)
        XCTAssertNil(TemperatureScale.fraction(for: .nan))
        XCTAssertNil(TemperatureScale.fraction(for: .infinity))
    }
}
