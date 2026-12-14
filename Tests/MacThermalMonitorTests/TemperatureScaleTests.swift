import XCTest
@testable import MacThermalMonitor

final class TemperatureScaleTests: XCTestCase {
    func testCPUBadgeUsesTemperatureEvenWhenSystemPressureIsNominal() {
        XCTAssertEqual(TemperatureScale().badge(for: 66.8), "חום בינוני")
        XCTAssertEqual(TemperatureScale().badge(for: 105), "חום גבוה מאוד")
        XCTAssertEqual(TemperatureScale().badge(for: nil), "אין קריאה זמינה")
        XCTAssertEqual(ThermalLevel.nominal.title, "תקין")
        XCTAssertTrue(ThermalLevel.nominal.appleAdvice.contains("macOS"))
    }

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

extension TemperatureScaleTests {
    func testCurrentBandFollowsLiveReadingAcrossEveryBoundary() {
        XCTAssertEqual(TemperatureScale().band(for: 4), .green)
        XCTAssertEqual(TemperatureScale().band(for: 64.99), .green)
        XCTAssertEqual(TemperatureScale().band(for: 65), .yellow)
        XCTAssertEqual(TemperatureScale().band(for: 79.99), .yellow)
        XCTAssertEqual(TemperatureScale().band(for: 80), .orange)
        XCTAssertEqual(TemperatureScale().band(for: 104.99), .orange)
        XCTAssertEqual(TemperatureScale().band(for: 105), .red)
        XCTAssertEqual(TemperatureScale().band(for: 135), .red)
        XCTAssertNil(TemperatureScale().band(for: nil))
        XCTAssertNil(TemperatureScale().band(for: .nan))
        XCTAssertNil(TemperatureScale().band(for: .infinity))
    }

    func testNextColorAdvancesAtEachVisualBoundary() {
        XCTAssertEqual(TemperatureScale().nextBand(after: 57), .yellow)
        XCTAssertEqual(TemperatureScale().nextBand(after: 64.99), .yellow)
        XCTAssertEqual(TemperatureScale().nextBand(after: 65), .orange)
        XCTAssertEqual(TemperatureScale().nextBand(after: 80), .red)
        XCTAssertNil(TemperatureScale().nextBand(after: 105))
        XCTAssertNil(TemperatureScale().nextBand(after: .infinity))
    }

    func testReadoutDoesNotRoundAcrossColorBoundary() {
        XCTAssertEqual(TemperatureScale.displayedCelsius(87.1), 87)
        XCTAssertEqual(TemperatureScale.displayedCelsius(64.99), 64, accuracy: 0.000_001)
        XCTAssertEqual(TemperatureScale.displayedCelsius(65), 65, accuracy: 0.000_001)
    }
}
