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
            let host = NSHostingView(rootView: gauge.frame(width: 306))
            return host.fittingSize.height
        }

        let waiting = height(temperature: nil, comparison: ThermalComparison())
        XCTAssertEqual(waiting, 164, accuracy: 0.5)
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
    @available(macOS 13, *)
    func testMenuWindowTracksContentWithoutMovingTopEdge() async throws {
        _ = NSApplication.shared
        let window = NSPanel(contentRect: NSRect(x: 100, y: 150, width: 306, height: 287),
                             styleMask: .borderless, backing: .buffered, defer: false)
        func dashboard(height: CGFloat) -> some View {
            Color.clear.frame(width: 306, height: height)
                .background(MenuVisibility { _ in })
        }
        let host = NSHostingView(rootView: dashboard(height: 237))
        host.sizingOptions = []
        window.contentView = host
        window.alphaValue = 0
        window.orderFront(nil)
        defer { window.orderOut(nil) }
        let top = window.frame.maxY
        for height: CGFloat in [237, 287, 237] {
            host.rootView = dashboard(height: height)
            for _ in 0..<50 where window.frame.height != height {
                try await Task.sleep(nanoseconds: 10_000_000)
            }
            XCTAssertEqual(window.frame.height, height)
            XCTAssertEqual(window.frame.maxY, top)
            XCTAssertEqual(window.frame.width, 306)
        }
    }

    @MainActor
    func testCompactDashboard() async throws {
        _ = NSApplication.shared
        var pages = vm_statistics64_data_t()
        pages.internal_page_count = 2_013_266
        let memory = SystemMemoryUsage(pages: pages, pageSize: 16_384, totalBytes: 64 << 30)
        let report = Self.exampleReport
        XCTAssertEqual(report.progress, 82)
        XCTAssertEqual(report.scale.boundary(.yellow), 55)
        for scheme in [ColorScheme.light, .dark] {
            for state in [ThermalLevel.nominal, .critical, .unknown] {
                let alert = state == .critical
                let missing = state == .unknown
                let comparison = ThermalComparison(scale: report.scale, progress: report.progress, load: alert ? 95 : 16)
                let content = DashboardContent(
                    level: state, pressure: alert ? .critical : .normal,
                    temperature: missing ? nil : (alert ? 105.5 : 68.1),
                    comparison: missing ? ThermalComparison() : comparison,
                    processorUsage: alert ? 1.0 : 0.32, memory: missing ? nil : memory,
                    isOpen: true, highLoad: alert ? 0.95 : nil,
                    gpuUsage: missing ? nil : (alert ? 1 : 0.74), openSettings: {}
                )
                .environment(\.layoutDirection, .rightToLeft)
                .environment(\.colorScheme, scheme)
                let size = NSHostingView(rootView: content).fittingSize
                XCTAssertEqual(size.width, 306)
                if alert {
                    XCTAssertGreaterThan(size.height, 339)
                    XCTAssertLessThan(size.height, 465)
                } else {
                    XCTAssertEqual(size.height, 339, accuracy: 0.5)
                }
                if #available(macOS 14.4, *), let folder = ProcessInfo.processInfo.environment["DASHBOARD_PREVIEWS"] {
                    let name = "thermal-dashboard" + (scheme == .dark ? "-dark" : "") + (alert ? "-alert" : "") + (missing ? "-missing" : "")
                    try await renderPreview(content, size: size, scheme: scheme, name: folder + "/" + name)
                    if state == .nominal {
                        let defaults = try XCTUnwrap(UserDefaults(suiteName: "GlassPreview"))
                        let settings = MonitorSettings(thermal: ThermalMonitor(defaults: defaults),
                                                       report: report)
                        let suffix = scheme == .dark ? "-dark" : ""
                        try await renderPreview(settings, size: NSSize(width: 780, height: 560),
                                                scheme: scheme, name: folder + "/thermal-settings" + suffix)
                    }
                }
            }
        }
    }
}
