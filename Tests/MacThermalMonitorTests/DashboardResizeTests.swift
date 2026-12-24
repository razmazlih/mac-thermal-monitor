import AppKit
import SwiftUI
import XCTest
@testable import MacThermalMonitor

@available(macOS 13, *)
final class DashboardResizeTests: XCTestCase {
    private func content(_ step: Int) -> some View {
        DashboardContent(level: step == 2 ? .critical : .nominal,
                         pressure: step == 2 ? .critical : .normal,
                         temperature: 68, comparison: ThermalComparison(sustained: step == 2, load: 90),
                         processorUsage: 0.32, memory: nil, isOpen: true,
                         recentChange: step == 2 ? .up : nil,
                         memoryChange: step == 1 ? 2 : nil,
                         highLoad: step == 2 ? 0.95 : nil, gpuUsage: 0.74, openSettings: {})
            .environment(\.layoutDirection, .rightToLeft)
            .environment(\.colorScheme, .dark)
            .pinnedDashboard { _ in }
    }

    @MainActor
    func testHeaderStaysPinnedBeforeAndAfterEachWindowResize() async throws {
        _ = NSApplication.shared
        let window = NSPanel(contentRect: NSRect(x: 40, y: 180, width: 306, height: 339),
                             styleMask: .borderless, backing: .buffered, defer: false)
        let host = NSHostingView(rootView: content(0))
        XCTAssertEqual(host.fittingSize, NSSize(width: 306, height: 339))
        host.sizingOptions = []
        window.contentView = host
        window.alphaValue = 0
        window.orderFront(nil)
        defer { window.orderOut(nil) }
        let top = window.frame.maxY
        for step in [0, 1, 2, 0, 2, 1, 0] {
            host.rootView = content(step)
            host.layoutSubtreeIfNeeded()
            let observer = try XCTUnwrap(findObserver(in: host))
            let height = ceil(observer.bounds.height)
            if step == 0 { XCTAssertEqual(height, 339) }
            else { XCTAssertGreaterThan(height, 339) }
            for frame in 0...5 {
                if frame > 0 { try await Task.sleep(nanoseconds: 8_000_000) }
                host.layoutSubtreeIfNeeded()
                let screenRect = window.convertToScreen(observer.convert(observer.bounds, to: nil))
                XCTAssertEqual(screenRect.maxY, top, accuracy: 0.5, "step \(step), frame \(frame)")
                XCTAssertEqual(window.frame.maxY, top, accuracy: 0.5)
            }
            XCTAssertEqual(window.frame.height, height)
            XCTAssertFalse(window.isOpaque)
        }
    }

    @MainActor private func findObserver(in view: NSView) -> MenuVisibility.WindowObserver? {
        if let observer = view as? MenuVisibility.WindowObserver { return observer }
        for child in view.subviews {
            if let observer = findObserver(in: child) { return observer }
        }
        return nil
    }
}
