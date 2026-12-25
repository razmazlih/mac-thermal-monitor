import XCTest
@testable import MacThermalMonitor

final class CoreLoadTests: XCTestCase {
    func testBusyCoreIsNotDilutedByOtherCores() {
        for count in [1, 4, 16, 32] {
            var load = CoreLoad()
            XCTAssertNil(load.observe(Array(repeating: 0, count: count * 4)))
            var ticks: [Int32] = []
            for _ in 1..<count { ticks += [0, 0, 100, 0] }
            ticks += [50, 25, 10, 15]
            let reading = load.observe(ticks)
            XCTAssertEqual(reading?.peak, 0.9)
            XCTAssertEqual(reading?.usage, 90 / Double(100 * count))
        }
    }

    func testUsageWeightsActualTicksAndIgnoresParkedCores() throws {
        var load = CoreLoad()
        XCTAssertNil(load.observe(Array(repeating: 0, count: 12)))
        let reading = try XCTUnwrap(load.observe([12, 4, 0, 4, 0, 0, 80, 0, 0, 0, 0, 0]))
        XCTAssertEqual(reading.peak, 1)
        XCTAssertEqual(reading.usage, 0.2)
    }

    func testResetsAndMissingDeltasDoNotMeanIdle() {
        var load = CoreLoad()
        XCTAssertNil(load.observe([2, 0, 10, 0]))
        XCTAssertNil(load.observe([2, 0, 10, 0]))
        XCTAssertNil(load.observe([1, 0, 11, 0]))
        XCTAssertNil(load.observe([1, 0, 12, 0, 0, 0, 0, 0]))
        let idle = load.observe([1, 0, 13, 0, 0, 0, 0, 0])
        XCTAssertEqual(idle?.peak, 0)
        XCTAssertEqual(idle?.usage, 0)
    }

    func testTickRollover() {
        var load = CoreLoad()
        XCTAssertNil(load.observe([-2, 0, .max, 0]))
        let reading = load.observe([0, 0, .min + 1, 0])
        XCTAssertEqual(reading?.peak, 0.5)
        XCTAssertEqual(reading?.usage, 0.5)
    }
}
