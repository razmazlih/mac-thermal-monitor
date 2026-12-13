import AppKit
import SwiftUI
import XCTest
@testable import MacThermalMonitor

final class ThermalGaugeLayoutTests: XCTestCase {
    @MainActor
    func testFirstTemperatureReadingKeepsGaugeHeight() {
        _ = NSApplication.shared

        func height(temperature: Double?, comparison: ThermalComparison) -> CGFloat {
            let gauge = ThermalGauge(
                level: .nominal, medianCelsius: temperature, isOpen: true,
                palette: DashboardPalette(scheme: .light), comparison: comparison
            )
            let host = NSHostingView(rootView: gauge.frame(width: 322))
            return host.fittingSize.height
        }

        let waiting = height(temperature: nil, comparison: ThermalComparison())
        XCTAssertGreaterThan(waiting, 156)
        XCTAssertEqual(
            height(temperature: 56, comparison: ThermalComparison(reference: 46, load: 18)),
            waiting, accuracy: 0.5
        )
        XCTAssertEqual(
            height(temperature: 72, comparison: ThermalComparison(sustained: true, load: 18)),
            waiting, accuracy: 0.5
        )
    }
}
