import XCTest
@testable import MacThermalMonitor

final class WorkloadTests: XCTestCase {
    func testRestRequiresQuietCoresAndNoRecentInput() {
        for cores in [2, 4, 8, 16, 32, 64] {
            let cpu = 0.2 / Double(cores)
            XCTAssertEqual(Workload.classify(cpu: cpu, peak: 0.2, gpu: nil, idle: 120, cores: cores), .rest)
            XCTAssertEqual(Workload.classify(cpu: cpu, peak: 0.2, gpu: 0, idle: 119, cores: cores), .regular)
            XCTAssertNil(Workload.classify(cpu: cpu, peak: nil, gpu: 0, idle: 200, cores: cores))
            XCTAssertNil(Workload.classify(cpu: cpu, peak: 0.2, gpu: nil, idle: nil, cores: cores))
        }
    }

    func testSingleBusyCoreMigratingThreadAndGraphics() {
        XCTAssertEqual(Workload.classify(cpu: 0.04, peak: 0.6, gpu: 0, idle: 500, cores: 16), .regular)
        XCTAssertEqual(Workload.classify(cpu: 0.0625, peak: 0.2, gpu: 0, idle: 500, cores: 16), .regular)
        XCTAssertEqual(Workload.classify(cpu: 0.125, peak: 1, gpu: 0, idle: 500, cores: 16), .regular)
        XCTAssertEqual(Workload.classify(cpu: 0.01, peak: 0.1, gpu: 0.15, idle: 500, cores: 8), .regular)
        XCTAssertEqual(Workload.classify(cpu: 0.01, peak: 0.1, gpu: 0.7, idle: 500, cores: 8), .heavy)
        XCTAssertEqual(Workload.classify(cpu: 0.65, peak: nil, gpu: nil, idle: nil), .heavy)
    }

    func testActivityBetweenBackgroundChecksInvalidatesRest() {
        let rest = Workload.rest
        XCTAssertFalse(rest.matchesInterval(cpu: 0.02, peak: 0.2, gpu: 0, idle: 299, elapsed: 300, cores: 16))
        XCTAssertFalse(rest.matchesInterval(cpu: 0.04, peak: 0.6, gpu: 0, idle: 600, elapsed: 300, cores: 16))
        XCTAssertTrue(rest.matchesInterval(cpu: 0.02, peak: 0.2, gpu: 0, idle: 600, elapsed: 300, cores: 16))
    }

    func testSameCPUUsageTrainsSeparateProfiles() throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var profile = ThermalProfile(hardwareKey: "test", defaults: defaults)
        let now = Date()
        for (i, gpu) in [0.02, 0.02, 0.8].enumerated() {
            let workload = try XCTUnwrap(Workload.classify(cpu: 0.02, peak: 0.1, gpu: gpu,
                                                          idle: i == 0 ? 600 : 0, cores: 16))
            for tick in 0...12 {
                profile.learn(workload: workload, temperature: 40, load: 0.02, gpu: gpu,
                              date: now.addingTimeInterval(Double(i * 300 + tick * 10 - 900)))
            }
        }
        for group in [Workload.rest, .regular, .heavy] {
            XCTAssertGreaterThan(profile.compare(workload: group, celsius: 40, load: 0.02, now: 1).samples, 0)
        }
    }
}
