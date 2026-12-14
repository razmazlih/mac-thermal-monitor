import SwiftUI
import XCTest
@testable import MacThermalMonitor

final class DashboardPresentationTests: XCTestCase {
    @MainActor
    func testMotionAndIntermediateDigits() {
        XCTAssertNil(MetricNumber.motion(isOpen: false, reduceMotion: false))
        XCTAssertNil(MetricNumber.motion(isOpen: true, reduceMotion: true))
        XCTAssertNotNil(MetricNumber.motion(isOpen: true, reduceMotion: false))
        var number = MetricNumber(animatableData: 90) { Text(String($0)) }
        number.animatableData = 75.5
        XCTAssertEqual(number.body, Text(verbatim: "75.5"))
    }

    func testMemoryFillStartsAtMeasuredFractionAcrossWindowLayouts() {
        var fill = UsageFill(animatableData: 0.5)
        for width: CGFloat in [184, 320, 184] {
            let track = CGRect(x: 0, y: 0, width: width, height: 7)
            XCTAssertEqual(fill.path(in: track).boundingRect.width, width / 2, accuracy: 0.01)
        }
        fill.animatableData = 0.6
        XCTAssertEqual(fill.path(in: CGRect(x: 0, y: 0, width: 200, height: 7)).boundingRect.width,
                       120, accuracy: 0.01)
    }

    @MainActor
    func testWarmOpenAndRapidReopenKeepReadings() async throws {
        let model = DashboardModel()
        defer { model.setMenuOpen(false) }
        for _ in 0..<100 {
            if model.processorUsage != nil && model.memory != nil { break }
            try await Task.sleep(nanoseconds: 30_000_000)
        }
        let cpu = try XCTUnwrap(model.processorUsage)
        let memory = try XCTUnwrap(model.memory)
        let temperature = model.medianCPUCelsius
        for _ in 0..<3 {
            model.setMenuOpen(true)
            XCTAssertEqual(model.processorUsage, cpu)
            XCTAssertEqual(model.memory, memory)
            XCTAssertEqual(model.medianCPUCelsius, temperature)
            model.setMenuOpen(false)
        }
        model.setMenuOpen(true)
        try await Task.sleep(nanoseconds: 500_000_000)
        XCTAssertNotNil(model.processorUsage)
        XCTAssertNotNil(model.memory)
    }
}
