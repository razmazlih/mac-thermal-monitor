import XCTest
@testable import MacThermalMonitor

final class LearningWindowTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_700_000_000)
    private var window = LearningWindow()

    private func observe(_ seconds: Int, temperature: Double = 42, load: Double = 0.08,
                         gpu: Double? = 0.05, interval: Double? = nil) -> ThermalSample? {
        let group = Workload.classify(cpu: load, peak: load, gpu: gpu, idle: 600, cores: 4)!
        if let interval, !group.matchesInterval(cpu: interval, peak: interval, gpu: gpu,
                                                idle: 600, elapsed: 300, cores: 4) {
            window.reset()
            return nil
        }
        return window.observe(workload: group, temperature: temperature, load: load, gpu: gpu,
                       date: start.addingTimeInterval(Double(seconds)),
                       intervalLoad: interval, background: interval != nil)
    }

    func testRestRequiresTwoMinutesAndRejectsBetweenCheckSpikes() {
        for t in stride(from: 0, to: 120, by: 10) { XCTAssertNil(observe(t)) }
        XCTAssertNotNil(observe(120))
        window.checkContinuity(workload: .rest, temperature: 53, load: 0.08, date: start.addingTimeInterval(121))
        for t in stride(from: 130, through: 240, by: 10) { XCTAssertNil(observe(t)) }
        XCTAssertNil(observe(250, temperature: 46))
    }

    func testPostLoadCooldownAndGPUBursts() {
        XCTAssertNil(observe(0, load: 0.92))
        for t in stride(from: 10, to: 300, by: 10) { XCTAssertNil(observe(t)) }
        XCTAssertNotNil(observe(300))
        XCTAssertNil(observe(310, gpu: 0.95))
        for t in stride(from: 320, to: 610, by: 10) { XCTAssertNil(observe(t)) }
        XCTAssertNotNil(observe(610))
    }

    func testBackgroundNeedsTwoConsistentEndpointsAndMatchingInterval() {
        XCTAssertNil(observe(0, interval: 0.08))
        XCTAssertNil(observe(300, interval: 0.72))
        XCTAssertNil(observe(600, interval: 0.08))
        XCTAssertNotNil(observe(900, interval: 0.08))
        XCTAssertNil(observe(1500, interval: 0.08))
        XCTAssertNil(observe(1800, temperature: 53, interval: 0.08))
    }

    func testMissingGPUAndMixedWorkload() {
        for t in stride(from: 0, to: 30, by: 10) { XCTAssertNil(observe(t, load: 0.45, gpu: nil)) }
        XCTAssertEqual(observe(30, load: 0.44)?.gpuChecked, false)
        XCTAssertNil(observe(40, load: 0.9))
        XCTAssertNil(observe(50, load: 0.9, gpu: 0.9))
    }
}
