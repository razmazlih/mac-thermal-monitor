import XCTest
@testable import MacThermalMonitor

final class CoolingModeTests: XCTestCase {
    func testSeriousHeatStartsCoolingAfterThirtyContinuousSeconds() {
        var policy = CoolingModePolicy()
        XCTAssertEqual(policy.mode, .regular)

        XCTAssertEqual(policy.update(level: .serious, uptime: 10), 30)
        XCTAssertEqual(policy.update(level: .serious, uptime: 39), 1)
        XCTAssertEqual(policy.mode, .regular)

        _ = policy.update(level: .fair, uptime: 39.5)
        XCTAssertEqual(policy.update(level: .serious, uptime: 40), 30)
        _ = policy.update(level: .serious, uptime: 70)
        XCTAssertEqual(policy.mode, .cold)
    }

    func testCriticalHeatStartsImmediatelyAndBothCoolLevelsCountTowardRecovery() {
        var policy = CoolingModePolicy()
        _ = policy.update(level: .critical, uptime: 0)
        XCTAssertEqual(policy.mode, .cold)

        XCTAssertEqual(policy.update(level: .fair, uptime: 10), 60)
        XCTAssertEqual(policy.update(level: .nominal, uptime: 69), 1)
        XCTAssertEqual(policy.mode, .cold)

        _ = policy.update(level: .nominal, uptime: 70)
        XCTAssertEqual(policy.mode, .regular)
    }

    func testManualRegularSuppressesReentryUntilCooldownIsContinuous() {
        var policy = CoolingModePolicy()
        _ = policy.update(level: .critical, uptime: 0)
        _ = policy.select(.regular, level: .critical, uptime: 1)
        XCTAssertEqual(policy.mode, .regular)

        _ = policy.update(level: .fair, uptime: 10)
        _ = policy.update(level: .critical, uptime: 69)
        XCTAssertEqual(policy.mode, .regular)

        _ = policy.update(level: .fair, uptime: 70)
        _ = policy.update(level: .nominal, uptime: 130)
        _ = policy.update(level: .critical, uptime: 131)
        XCTAssertEqual(policy.mode, .cold)
    }

    func testUnknownThermalStateInterruptsHeatAndCooldownWindows() {
        var policy = CoolingModePolicy()
        _ = policy.update(level: .serious, uptime: 0)
        _ = policy.update(level: .unknown, uptime: 29)
        XCTAssertEqual(policy.update(level: .serious, uptime: 30), 30)
        XCTAssertEqual(policy.mode, .regular)

        _ = policy.update(level: .critical, uptime: 31)
        _ = policy.update(level: .nominal, uptime: 32)
        _ = policy.update(level: .unknown, uptime: 91)
        XCTAssertEqual(policy.update(level: .fair, uptime: 92), 60)
        XCTAssertEqual(policy.mode, .cold)

        _ = policy.update(level: .fair, uptime: 152)
        XCTAssertEqual(policy.mode, .regular)
    }

    func testRapidManualChangesRestartTheCoolTimer() {
        var policy = CoolingModePolicy()
        _ = policy.update(level: .nominal, uptime: 0)
        XCTAssertEqual(policy.select(.cold, level: .nominal, uptime: 100), 60)
        XCTAssertEqual(policy.mode, .cold)

        _ = policy.select(.regular, level: .nominal, uptime: 101)
        XCTAssertEqual(policy.mode, .regular)
        XCTAssertEqual(policy.select(.cold, level: .nominal, uptime: 102), 60)
        XCTAssertEqual(policy.mode, .cold)

        XCTAssertEqual(policy.update(level: .nominal, uptime: 160), 2)
        XCTAssertEqual(policy.mode, .cold)
        _ = policy.update(level: .nominal, uptime: 162)
        XCTAssertEqual(policy.mode, .regular)
    }
}

final class CoolingWorkloadRankingTests: XCTestCase {
    func testRanksOnlySustainedLoadByThreeSampleAverage() {
        var ranking = CoolingWorkloadRanking()

        XCTAssertTrue(ranking.rank([process(1, 1.4), process(2, 0.8), process(3, 0.7)], at: 5).isEmpty)
        XCTAssertTrue(ranking.rank([process(1, 1.4), process(2, 0.8), process(3, 3.5)], at: 10).isEmpty)

        let ranked = ranking.rank([process(1, 0.8), process(2, 1.5), process(3, 3.5)], at: 15)
        XCTAssertEqual(ranked.map(\.id), [1, 2])
    }

    func testReusedProcessIDRequiresThreeFreshSamples() {
        var ranking = CoolingWorkloadRanking()
        let original = process(24, 1, startedAtMicroseconds: 100)
        let replacement = process(24, 1, startedAtMicroseconds: 500)
        _ = ranking.rank([original], at: 5)
        _ = ranking.rank([original], at: 10)

        XCTAssertTrue(ranking.rank([replacement], at: 15).isEmpty)
        XCTAssertTrue(ranking.rank([replacement], at: 20).isEmpty)
        XCTAssertEqual(ranking.rank([replacement], at: 25), [replacement])
    }

    func testMissingSampleAndLongGapResetSustainedLoad() {
        var ranking = CoolingWorkloadRanking()
        let sample = [process(24, 1)]
        _ = ranking.rank(sample, at: 5)
        _ = ranking.rank(sample, at: 10)

        XCTAssertTrue(ranking.rank(nil, at: 15).isEmpty)
        XCTAssertTrue(ranking.rank(sample, at: 20).isEmpty)
        XCTAssertTrue(ranking.rank(sample, at: 25).isEmpty)
        XCTAssertTrue(ranking.rank(sample, at: 40).isEmpty)
        XCTAssertTrue(ranking.rank(sample, at: 45).isEmpty)
        XCTAssertEqual(ranking.rank(sample, at: 50), sample)
    }

    private func process(_ id: Int32, _ load: Double, startedAtMicroseconds: Int32 = 0) -> ProcessCPUUsage {
        ProcessCPUUsage(id: id, name: "Process \(id)", cpuUsage: load,
                        startedAtSeconds: 1, startedAtMicroseconds: startedAtMicroseconds)
    }
}
