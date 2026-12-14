import XCTest
@testable import MacThermalMonitor

final class DashboardReadingTests: XCTestCase {
    func testReopeningPreservesMeasurementsWithoutReplayingAlerts() throws {
        let memory = try XCTUnwrap(SystemMemoryUsage.current())
        let last = DashboardReading(session: 1, medianCPUCelsius: 74.5, memory: memory,
                                    memoryChange: 2.2, processorUsage: 0.91, highProcessorLoad: 0.91,
                                    comparison: ThermalComparison(sustained: true))
        let opening = last.preview(for: 2)
        XCTAssertEqual(opening.session, 2)
        XCTAssertEqual(opening.processorUsage, 0.91)
        XCTAssertEqual(opening.medianCPUCelsius, 74.5)
        XCTAssertEqual(opening.memory, memory)
        XCTAssertNil(opening.memoryChange)
        XCTAssertNil(opening.highProcessorLoad)
        XCTAssertFalse(opening.comparison.sustained)
    }

    func testPreviewMeasuresLoadBeforeRegularSampling() async throws {
        let usage = await ProcessorLoad.previewUsage()
        XCTAssertTrue((0...1).contains(try XCTUnwrap(usage)))
    }
}
