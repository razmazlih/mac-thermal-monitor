import AppKit
import SwiftUI
import XCTest
@testable import MacThermalMonitor

final class ThermalReadoutTests: XCTestCase {
    @MainActor
    @available(macOS 13, *)
    func testRenderedArcUsesTheSameThresholdsAsTheReadout() throws {
        _ = NSApplication.shared
        for scheme in [ColorScheme.light, .dark] {
            func arc(_ scale: TemperatureScale) throws -> NSBitmapImageRep {
                let gauge = ThermalGauge(medianCelsius: 42, isOpen: false,
                                         palette: DashboardPalette(scheme: scheme),
                                         comparison: ThermalComparison(scale: scale))
                let renderer = ImageRenderer(content: gauge)
                renderer.scale = 2
                return NSBitmapImageRep(cgImage: try XCTUnwrap(renderer.cgImage))
            }
            func color(_ arc: NSBitmapImageRep, at temperature: Double) throws -> NSColor {
                let fraction = try XCTUnwrap(TemperatureScale.fraction(for: temperature))
                let angle = (2 * fraction - 1) * 101 * .pi / 180
                let x = Int(2 * (153 + 96 * sin(angle)))
                let y = Int(2 * (119 - 96 * cos(angle)))
                let pixel = try XCTUnwrap(arc.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
                XCTAssertGreaterThan(pixel.alphaComponent, 0.95)
                return pixel
            }
            let initial = try arc(TemperatureScale())
            let calibrated = try arc(TemperatureScale(reference: 40))
            for (original, shifted) in [(65.0, 55.0), (80.0, 70.0), (105.0, 105.0)] {
                let a = try color(initial, at: original)
                let b = try color(calibrated, at: shifted)
                XCTAssertEqual(a.redComponent, b.redComponent, accuracy: 0.025)
                XCTAssertEqual(a.greenComponent, b.greenComponent, accuracy: 0.025)
                XCTAssertEqual(a.blueComponent, b.blueComponent, accuracy: 0.025)
            }
            XCTAssertGreaterThan(try color(initial, at: 70).greenComponent,
                                 try color(calibrated, at: 70).greenComponent + 0.05)
        }
    }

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
