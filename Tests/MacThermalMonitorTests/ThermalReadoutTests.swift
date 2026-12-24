import AppKit
import SwiftUI
import XCTest
@testable import MacThermalMonitor

final class ThermalReadoutTests: XCTestCase {
    @MainActor
    @available(macOS 13, *)
    func testUnitAndTrailingDigitStayAnchored() throws {
        _ = NSApplication.shared
        // Compare the same glyphs within a single run, independent of system font versions.
        func ink(_ value: Double?, columns: Range<Int>) throws -> CGRect {
            let gauge = ThermalGauge(medianCelsius: value, isOpen: false,
                                     palette: DashboardPalette(scheme: .dark),
                                     comparison: ThermalComparison())
                .environment(\.layoutDirection, .rightToLeft)
                .background(Color.black)
            let renderer = ImageRenderer(content: gauge)
            renderer.scale = 1
            let image = NSBitmapImageRep(cgImage: try XCTUnwrap(renderer.cgImage))
            var bounds = CGRect.null
            for y in 62..<116 {
                for x in columns {
                    if let color = image.colorAt(x: x, y: y)?.usingColorSpace(.sRGB), color.redComponent > 0.7 {
                        bounds = bounds.union(CGRect(x: x, y: y, width: 1, height: 1))
                    }
                }
            }
            XCTAssertFalse(bounds.isEmpty)
            return bounds
        }

        func assertStable(_ first: CGRect, _ second: CGRect) {
            // Allow for subpixel rasterization at the glyph edges.
            XCTAssertEqual(first.minX, second.minX, accuracy: 1)
            XCTAssertEqual(first.maxX, second.maxX, accuracy: 1)
            XCTAssertEqual(first.minY, second.minY, accuracy: 1)
            XCTAssertEqual(first.maxY, second.maxY, accuracy: 1)
        }

        let units = try ink(68, columns: 185..<211)
        for value: Double? in [nil, 9, 10, 99, 100, 130] {
            try assertStable(ink(value, columns: 185..<211), units)
        }
        for (a, b): (Double, Double) in [(9, 99), (99, 109), (10, 100), (10, 130)] {
            try assertStable(ink(a, columns: 155..<180), ink(b, columns: 155..<180))
        }
    }
}
