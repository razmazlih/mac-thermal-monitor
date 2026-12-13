import Darwin
import XCTest
@testable import MacThermalMonitor

final class MemoryTrendTests: XCTestCase {
    func testReportsMeaningfulRiseAndFallFromContinuousSamples() {
        var rising = MemoryTrend()
        var falling = MemoryTrend()
        for second in stride(from: 0, to: 12, by: 2) {
            XCTAssertNil(rising.record(sample(gigabytes: 8), at: Double(second)))
            XCTAssertNil(falling.record(sample(gigabytes: 10), at: Double(second)))
        }

        XCTAssertEqual(rising.record(sample(gigabytes: 10), at: 12), 2)
        XCTAssertEqual(falling.record(sample(gigabytes: 8), at: 12), -2)
    }

    func testIgnoresSmallChangesAndResetsAfterMissingSamples() {
        var trend = MemoryTrend()
        for second in stride(from: 0, through: 12, by: 2) {
            XCTAssertNil(trend.record(sample(gigabytes: 8), at: Double(second)))
        }
        XCTAssertNil(trend.record(sample(gigabytes: 9), at: 14))
        XCTAssertNil(trend.record(sample(gigabytes: 12), at: 21))
        XCTAssertNil(trend.record(nil, at: 22))
        XCTAssertNil(trend.record(sample(gigabytes: 9), at: 24))
    }

    func testQuickReopenStartsANewMemoryBaseline() {
        var trend = MemoryTrend()
        for second in stride(from: 0, to: 24, by: 2) {
            let reopened = second >= 12
            XCTAssertNil(trend.record(sample(gigabytes: reopened ? 10 : 8),
                                      at: Double(second), session: reopened ? 2 : 1))
        }
        XCTAssertEqual(trend.record(sample(gigabytes: 8), at: 24, session: 2), -2)
    }

    private func sample(gigabytes: UInt32) -> SystemMemoryUsage {
        var pages = vm_statistics64_data_t()
        pages.internal_page_count = gigabytes * 65_536
        return SystemMemoryUsage(pages: pages, pageSize: 16_384, totalBytes: 64 << 30)!
    }
}
