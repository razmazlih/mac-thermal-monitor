import XCTest
@testable import MacThermalMonitor

final class ThermalProfileTests: XCTestCase {
    private let suite = UUID().uuidString
    private lazy var defaults = UserDefaults(suiteName: suite)!

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private let today = Date()
    private func samples(_ count: Int, _ celsius: Double, gpu: Bool = true) -> [ThermalSample] {
        (0..<count).map {
            ThermalSample(temperature: celsius, date: today.addingTimeInterval(Double($0 - count) * 3600),
                          gpuChecked: gpu)
        }
    }

    private func restored(_ history: [[ThermalSample]]) throws -> ThermalProfile {
        defaults.set(try JSONEncoder().encode(history), forKey: ThermalProfile.storageKey("A"))
        return ThermalProfile(hardwareKey: "A", defaults: defaults, date: today)
    }

    func testPartialHistoryGraduallyColorsGaugeWithoutTriggeringAnomaly() throws {
        for (count, gpu, yellow) in [(8, true, 65.0), (9, true, 62), (15, true, 60),
                                     (15, false, 62), (30, false, 60)] {
            var profile = try restored([[], samples(count, 40, gpu: gpu), []])
            var result = ThermalComparison()
            for tick in 0...16 {
                result = profile.compare(workload: .regular, celsius: 78, load: 0.2,
                                         now: Double(tick * 2), date: today)
            }
            XCTAssertEqual(result.scale.boundary(.yellow), yellow)
            XCTAssertEqual(result.scale.boundary(.orange), yellow + 15)
            XCTAssertEqual(result.scale.boundary(.red), 105)
            XCTAssertNil(result.reference)
            XCTAssertFalse(result.sustained)
        }
    }

    func testNinthAcceptedSampleUpdatesColorsWithoutRestartOrInterruptingTraining() throws {
        var profile = try restored([[], samples(8, 40), []])
        for tick in 0..<3 {
            let date = today.addingTimeInterval(Double(tick * 10))
            profile.learn(workload: .regular, temperature: 40, load: 0.2, gpu: 0.1, date: date)
            XCTAssertEqual(profile.displayScale(at: date).boundary(.yellow), 65)
        }
        let end = today.addingTimeInterval(30)
        profile.learn(workload: .regular, temperature: 40, load: 0.2, gpu: 0.1, date: end)
        XCTAssertEqual(profile.displayScale(at: end).boundary(.yellow), 62)
        XCTAssertEqual(ThermalSample.load(key: ThermalProfile.storageKey("A"),
                                          defaults: defaults, now: end)[1].count, 9)
    }

    func testEarlyColorsRequireAnHourEvenAcrossTwoClockHours() {
        func scale(span: TimeInterval) -> TemperatureScale {
            let samples = (0..<9).map {
                ThermalSample(temperature: 40, date: today.addingTimeInterval(Double($0 - 8) * span / 8),
                              gpuChecked: true)
            }
            return LearningReport(history: [samples, [], []]).scale
        }
        XCTAssertEqual(scale(span: 3599).boundary(.yellow), 65)
        XCTAssertEqual(scale(span: 3600).boundary(.yellow), 62)
    }

    func testOneMacScaleSurvivesOpeningAndWorkloadChangesButReferencesStaySeparate() throws {
        var profile = try restored([samples(180, 40), samples(62, 44), samples(14, 86)])
        let first = profile.compare(workload: nil, celsius: 61, load: nil, now: 0, date: today)
        XCTAssertEqual(first.scale.boundary(.yellow), 55)
        XCTAssertNil(first.load)
        for (workload, reference) in [(Workload.regular, 44.0), (.rest, 40.0), (.heavy, nil)] {
            let live = profile.compare(workload: workload, celsius: 61, load: 0.2, now: 2, date: today)
            XCTAssertEqual(live.reference, reference)
            XCTAssertEqual(live.scale.boundary(.yellow), 55)
            XCTAssertEqual(live.scale.band(for: 61), .yellow)
        }
        let expired = profile.compare(workload: .rest, celsius: 61, load: 0.1, now: 5,
                                      date: today.addingTimeInterval(31 * 86400))
        XCTAssertEqual(expired.scale.boundary(.yellow), 65)
    }

    func testInconsistentOrHotHistoryCannotShiftTheGauge() throws {
        let mixed = samples(30, 39).enumerated().map { index, sample in
            ThermalSample(temperature: index.isMultiple(of: 2) ? 39 : 50,
                          date: sample.date, gpuChecked: true)
        }
        var profile = try restored([mixed, [], samples(60, 85)])
        let first = profile.compare(workload: .rest, celsius: 61, load: 0.1, now: 0, date: today)
        XCTAssertEqual(first.scale.boundary(.yellow), 65)
        XCTAssertNil(first.reference)
    }

    private func trained() -> ThermalProfile {
        var profile = ThermalProfile(hardwareKey: "A", defaults: defaults)
        for day in 0..<3 {
            for hour in 0..<2 {
                let date = today.addingTimeInterval(Double((day - 4) * 86400 + hour * 3600))
                for tick in 0...5 {
                    profile.learn(workload: .rest, temperature: 42, load: 0.1, gpu: 0.02,
                                  date: date.addingTimeInterval(Double(tick * 300)),
                                  background: true, intervalLoad: 0.1)
                }
            }
        }
        return profile
    }

    func testLocalCalibrationSurvivesRestartButNotHardwareOrWorkloadChange() {
        _ = trained()
        var restored = ThermalProfile(hardwareKey: "A", defaults: defaults)
        let learned = restored.compare(workload: .rest, celsius: 60, load: 0.1, now: 300)
        XCTAssertEqual(learned.reference, 42)
        XCTAssertEqual(learned.scale.boundary(.yellow), 57)
        XCTAssertEqual(learned.scale.badge(for: 60), "חום בינוני")
        XCTAssertEqual(learned.scale.nextBand(after: 60), .orange)
        XCTAssertEqual(learned.scale.boundary(.orange), 72)
        XCTAssertNil(restored.compare(workload: .heavy, celsius: 60, load: 0.9, now: 320).reference)
        var other = ThermalProfile(hardwareKey: "B", defaults: defaults)
        XCTAssertNil(other.compare(workload: .rest, celsius: 60, load: 0.1, now: 300).reference)
    }

    func testOutlierRequiresContinuousHeatAndDoesNotTrainItselfAway() {
        var profile = trained()
        for tick in 0...120 {
            profile.learn(workload: .rest, temperature: 70, load: 0.1, gpu: 0.02, date: today.addingTimeInterval(Double(tick * 2)))
            let result = profile.compare(workload: .rest, celsius: 70, load: 0.1, now: 300 + Double(tick * 2))
            XCTAssertEqual(result.sustained, tick >= 15)
            XCTAssertEqual(result.reference, 42)
        }
        XCTAssertFalse(profile.compare(workload: .rest, celsius: 70, load: 0.1, now: 555).sustained)
        _ = profile.compare(workload: .rest, celsius: nil, load: 0.1, now: 556)
        XCTAssertFalse(profile.compare(workload: .rest, celsius: 70, load: 0.1, now: 558).sustained)
    }

    func testComparisonDoesNotTrainAndBoundariesAreLimited() {
        var profile = ThermalProfile(hardwareKey: "A", defaults: defaults)
        for tick in 0..<60 {
            let status = profile.compare(workload: .rest, celsius: tick % 2 == 0 ? .nan : 88, load: 0.1,
                                        now: Double(tick * 10))
            XCTAssertEqual(status.samples, 0)
        }
        XCTAssertEqual(TemperatureScale(reference: 20).boundary(.yellow), 55)
        XCTAssertEqual(TemperatureScale(reference: 95).boundary(.orange), 80)
        XCTAssertEqual(TemperatureScale(reference: 20).boundary(.red), 105)
    }

    func testUnverifiedLegacyDataAndSingleSessionCannotCalibrate() {
        defaults.set([Array(repeating: 42.0, count: 180), [], []], forKey: "thermalHistory.v1.A")
        var profile = ThermalProfile(hardwareKey: "A", defaults: defaults)
        for tick in 0..<100 {
            profile.learn(workload: .rest, temperature: 42, load: 0.1, gpu: 0.02,
                          date: today.addingTimeInterval(Double(tick * 10 - 1000)))
        }
        let status = profile.compare(workload: .rest, celsius: 50, load: 0.1, now: 1)
        XCTAssertNil(status.reference)
        XCTAssertGreaterThan(status.samples, 0)
        XCTAssertLessThanOrEqual(status.samples, 10)
        XCTAssertEqual(status.scale.boundary(.yellow), 65)
    }

    func testCoverageRequiresTimeDiversityAndMoreEvidenceWithoutGPU() {
        func row(_ count: Int, spacing: Double, gpu: Bool) -> LearningRow {
            LearningRow(index: 0, samples: (0..<count).map {
                ThermalSample(temperature: 44, date: today.addingTimeInterval(Double($0) * spacing), gpuChecked: gpu)
            })
        }
        XCTAssertFalse(row(60, spacing: 60, gpu: true).ready)
        XCTAssertFalse(row(30, spacing: 7200, gpu: false).ready)
        XCTAssertEqual(row(30, spacing: 7200, gpu: true).quality, "גבוהה")
        XCTAssertTrue(row(60, spacing: 7200, gpu: false).ready)
        XCTAssertEqual(row(60, spacing: 7200, gpu: false).quality, "בינונית")
    }

    func testConflictingClustersCannotCalibrateEvenWithCompleteCoverage() {
        let mixed = (0..<60).map {
            ThermalSample(temperature: $0.isMultiple(of: 2) ? 39 : 50,
                          date: today.addingTimeInterval(Double($0) * 7200), gpuChecked: true)
        }
        let row = LearningRow(index: 0, samples: mixed)
        XCTAssertEqual(row.progress, 100)
        XCTAssertFalse(row.ready)
        XCTAssertEqual(row.quality, "נמוכה")
    }

    func testColdAndHotOutliersAndExpiredEvidence() {
        var profile = trained()
        let later = today.addingTimeInterval(1800)
        for (i, value) in [23.0, 23, 78, 78].enumerated() {
            profile.learn(workload: .rest, temperature: value, load: 0.1, gpu: 0.03,
                          date: today.addingTimeInterval(Double(i * 300)),
                          background: true, intervalLoad: 0.1)
        }
        XCTAssertEqual(profile.compare(workload: .rest, celsius: 42, load: 0.1, now: 0, date: later).samples, 30)
        let expired = profile.compare(workload: .rest, celsius: 42, load: 0.1, now: 2, date: later.addingTimeInterval(31 * 86400))
        XCTAssertEqual(expired.samples, 0)
        XCTAssertNil(expired.reference)
    }
}
