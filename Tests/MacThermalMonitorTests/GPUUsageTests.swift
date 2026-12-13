import XCTest
@testable import MacThermalMonitor

final class GPUUsageTests: XCTestCase {
    func testConvertsDevicePercentageToFraction() {
        XCTAssertEqual(GPUUsage.utilization(in: ["Device Utilization %": 0]), 0)
        XCTAssertEqual(GPUUsage.utilization(in: ["Device Utilization %": 62.5]), 0.625)
        XCTAssertEqual(GPUUsage.utilization(in: ["GPU Activity(%)": 100]), 1)
    }

    func testInvalidOrPartialStatisticsAreNotTreatedAsIdle() {
        XCTAssertNil(GPUUsage.utilization(in: [:]))
        XCTAssertNil(GPUUsage.utilization(in: ["Renderer Utilization %": 0]))
        for value in [-1, 101, Double.nan, Double.infinity, "0", false] as [Any] {
            XCTAssertNil(GPUUsage.utilization(in: ["Device Utilization %": value]))
        }
    }
}
