import Darwin
import XCTest
@testable import MacThermalMonitor

final class MemoryUsageTests: XCTestCase {
    func testCountsResidentAppWiredAndCompressedPagesOnBothPageSizes() throws {
        var pages = vm_statistics64_data_t()
        pages.internal_page_count = 50
        pages.purgeable_count = 10
        pages.wire_count = 20
        pages.compressor_page_count = 15
        pages.external_page_count = 25
        pages.total_uncompressed_pages_in_compressor = 180
        pages.swapped_count = 100

        for pageSize: UInt64 in [4_096, 16_384] {
            let usage = try XCTUnwrap(SystemMemoryUsage(pages: pages, pageSize: pageSize, totalBytes: 100 * pageSize))
            XCTAssertEqual(usage.usedBytes, 75 * pageSize)
            XCTAssertEqual(usage.fraction, 0.75)
        }
    }

    func testAccountsForInconsistentCountersAndUnavailableCapacity() throws {
        var pages = vm_statistics64_data_t()
        pages.internal_page_count = 5
        pages.purgeable_count = 6
        pages.wire_count = 2
        let usage = try XCTUnwrap(SystemMemoryUsage(pages: pages, pageSize: 4_096, totalBytes: 16_384))
        XCTAssertEqual(usage.usedBytes, 8_192)
        XCTAssertEqual(usage.fraction, 0.5)

        let overCapacity = try XCTUnwrap(SystemMemoryUsage(pages: pages, pageSize: 4_096, totalBytes: 4_096))
        XCTAssertEqual(overCapacity.usedBytes, overCapacity.totalBytes)
        XCTAssertEqual(overCapacity.fraction, 1)
        XCTAssertNil(SystemMemoryUsage(pages: pages, pageSize: 4_096, totalBytes: 0))
        XCTAssertNil(SystemMemoryUsage(pages: pages, pageSize: 0, totalBytes: 4_096))
    }

    func testReadsLivePhysicalMemoryUsingPublicMachStatistics() throws {
        let usage = try XCTUnwrap(SystemMemoryUsage.current())
        XCTAssertEqual(usage.totalBytes, ProcessInfo.processInfo.physicalMemory)
        XCTAssertGreaterThan(usage.usedBytes, 0)
        XCTAssertLessThanOrEqual(usage.usedBytes, usage.totalBytes)
    }
}
