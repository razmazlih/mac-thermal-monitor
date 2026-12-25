import XCTest
@testable import MacThermalMonitor

final class DashboardReadingTests: XCTestCase {
    func testReopeningPreservesMeasurementsWithoutReplayingAlerts() throws {
        let memory = try XCTUnwrap(SystemMemoryUsage.current())
        let last = DashboardReading(session: 1, medianCPUCelsius: 74.5, memory: memory,
                                    memoryChange: 2.2, processorUsage: 0.91, highProcessorLoad: 0.91,
                                    gpuUsage: 0.74,
                                    comparison: ThermalComparison(sustained: true))
        let opening = last.preview(for: 2)
        XCTAssertEqual(opening.session, 2)
        XCTAssertEqual(opening.processorUsage, 0.91)
        XCTAssertEqual(opening.medianCPUCelsius, 74.5)
        XCTAssertEqual(opening.memory, memory)
        XCTAssertEqual(opening.gpuUsage, 0.74)
        XCTAssertNil(opening.memoryChange)
        XCTAssertNil(opening.highProcessorLoad)
        XCTAssertFalse(opening.comparison.sustained)
    }

    func testGPUPreviewDistinguishesUnavailableFromIdleAndFullyBusy() {
        for usage: Double? in [nil, 0, 1] {
            let reading = DashboardReading(session: 1, medianCPUCelsius: nil, memory: nil,
                                           memoryChange: nil, processorUsage: nil, highProcessorLoad: nil,
                                           gpuUsage: usage, comparison: ThermalComparison())
            XCTAssertEqual(reading.preview(for: 2).gpuUsage, usage)
        }
    }

    func testHiddenRefreshUpdatesUsageEvenWhenTemperatureIsUnchanged() async throws {
        let sampler = DashboardSampler(temperature: { 53 }, gpuUsage: { 0 })
        let previous = DashboardReading(session: 3, medianCPUCelsius: 53, memory: nil,
                                        memoryChange: nil, processorUsage: 0.37, highProcessorLoad: nil,
                                        gpuUsage: 0.92, comparison: ThermalComparison())
        let update = await sampler.preview(session: 3, previous: previous)
        let refreshed = try XCTUnwrap(update)
        XCTAssertEqual(refreshed.medianCPUCelsius, 53)
        XCTAssertEqual(refreshed.gpuUsage, 0)
        XCTAssertNotNil(refreshed.memory)
        XCTAssertEqual(refreshed.processorUsage, 0.37, "The first CPU counter has no delta yet")
        XCTAssertNil(refreshed.highProcessorLoad)
        XCTAssertNil(refreshed.memoryChange)
        XCTAssertNil(refreshed.comparison.load)
    }

    func testPreviewMeasuresLoadBeforeRegularSampling() async throws {
        let usage = await ProcessorLoad.previewUsage()
        XCTAssertTrue((0...1).contains(try XCTUnwrap(usage)))
    }

    func testFastReadingsKeepOnlyTheCurrentSessionsAnalysis() async throws {
        let sampler = DashboardSampler(temperature: { 63 }, gpuUsage: { 0.12 })
        let analyzed = DashboardReading(session: 1, medianCPUCelsius: 70, memory: nil,
                                        memoryChange: 2.1, processorUsage: 0.8, highProcessorLoad: 0.8,
                                        gpuUsage: 0.75, comparison: ThermalComparison(sustained: true, load: 80))
        await sampler.beginSession(1)
        let live = await sampler.sample(session: 1, previous: analyzed)
        XCTAssertEqual(live?.medianCPUCelsius, 63)
        XCTAssertEqual(live?.gpuUsage, 0.12)
        XCTAssertEqual(live?.memoryChange, 2.1)
        XCTAssertEqual(live?.highProcessorLoad, 0.8)
        XCTAssertEqual(live?.comparison.load, 80)
        XCTAssertEqual(live?.comparison.sustained, true)

        await sampler.beginSession(2)
        let late = await sampler.sample(session: 1, previous: live)
        XCTAssertNil(late)
        let reopened = await sampler.sample(session: 2, previous: live)
        let reading = try XCTUnwrap(reopened)
        XCTAssertNil(reading.highProcessorLoad)
        XCTAssertNil(reading.comparison.load)
        XCTAssertNil(reading.memoryChange)
        XCTAssertFalse(reading.comparison.sustained)
    }
}
