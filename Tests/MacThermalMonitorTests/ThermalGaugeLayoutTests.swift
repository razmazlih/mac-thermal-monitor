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
                medianCelsius: temperature, isOpen: true,
                palette: DashboardPalette(scheme: .light), comparison: comparison
            )
            let host = NSHostingView(rootView: gauge.frame(width: 322))
            return host.fittingSize.height
        }

        let waiting = height(temperature: nil, comparison: ThermalComparison())
        XCTAssertGreaterThan(waiting, 0)
        XCTAssertLessThan(waiting, 100)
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

extension ThermalGaugeLayoutTests {
    @MainActor
    func testCompactDashboard() throws {
        _ = NSApplication.shared
        var pages = vm_statistics64_data_t()
        pages.internal_page_count = 1_494_221
        let memory = SystemMemoryUsage(pages: pages, pageSize: 16_384, totalBytes: 64 << 30)
        for scheme in [ColorScheme.light, .dark] {
            for alert in [false, true] {
                let content = DashboardContent(
                    level: alert ? .critical : .nominal, pressure: alert ? .critical : .normal,
                    temperature: alert ? 105.5 : 88.1,
                    comparison: ThermalComparison(progress: 39, load: 16),
                    memory: memory, isOpen: true, highLoad: alert ? 0.95 : nil, openSettings: {}
                )
                .environment(\.layoutDirection, .rightToLeft)
                .environment(\.colorScheme, scheme)
                let size = NSHostingView(rootView: content).fittingSize
                XCTAssertEqual(size.width, 386)
                XCTAssertGreaterThan(size.height, 180)
                XCTAssertLessThan(size.height, alert ? 340 : 260)
                if #available(macOS 13, *), let folder = ProcessInfo.processInfo.environment["DASHBOARD_PREVIEWS"] {
                    let renderer = ImageRenderer(content: content)
                    renderer.scale = 2
                    let bitmap = NSBitmapImageRep(cgImage: try XCTUnwrap(renderer.cgImage))
                    let name = "thermal-dashboard" + (scheme == .dark ? "-dark" : "") + (alert ? "-alert" : "")
                    try bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: folder + "/" + name + ".png"))
                }
            }
        }
    }
}
