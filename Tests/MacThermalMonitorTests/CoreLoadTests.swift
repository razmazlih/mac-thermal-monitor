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
            XCTAssertEqual(load.observe(ticks), 0.9)
        }
    }

    func testResetsAndMissingDeltasDoNotMeanIdle() {
        var load = CoreLoad()
        XCTAssertNil(load.observe([2, 0, 10, 0]))
        XCTAssertNil(load.observe([2, 0, 10, 0]))
        XCTAssertNil(load.observe([1, 0, 11, 0]))
        XCTAssertNil(load.observe([1, 0, 12, 0, 0, 0, 0, 0]))
        XCTAssertEqual(load.observe([1, 0, 13, 0, 0, 0, 0, 0]), 0)
    }

    func testTickRollover() {
        var load = CoreLoad()
        XCTAssertNil(load.observe([-2, 0, .max, 0]))
        XCTAssertEqual(load.observe([0, 0, .min + 1, 0]), 0.5)
    }
}
