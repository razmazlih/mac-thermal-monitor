import XCTest
@testable import MacThermalMonitor

final class MonitorInstanceTests: XCTestCase {
    func testProductionBeatsDebugAndBuildBeatsLocation() {
        let debug = MonitorBuild(release: false, number: 9999, installed: true)
        let old = MonitorBuild(release: true, number: 99, installed: true)
        let newer = MonitorBuild(release: true, number: 100, installed: false)
        let installed = MonitorBuild(release: true, number: 100, installed: true)
        XCTAssertLessThan(debug, old)
        XCTAssertLessThan(old, newer)
        XCTAssertLessThan(newer, installed)
        XCTAssertFalse(installed < installed)
    }

    func testExclusiveLockSurvivesContentionAndStaleMetadata() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let old = MonitorBuild(release: false, number: 12, installed: false)
        let new = MonitorBuild(release: true, number: 1001, installed: true)
        var first: MonitorLock? = try XCTUnwrap(MonitorLock(url: file))
        let second = try XCTUnwrap(MonitorLock(url: file))
        XCTAssertTrue(first!.claim(old))
        XCTAssertFalse(second.claim(new))
        XCTAssertEqual(second.owner?.build, old)
        first = nil
        XCTAssertTrue(second.claim(new))
        XCTAssertEqual(second.owner?.build, new)
        XCTAssertFalse(try XCTUnwrap(MonitorLock(url: file)).claim(new))
    }
}
