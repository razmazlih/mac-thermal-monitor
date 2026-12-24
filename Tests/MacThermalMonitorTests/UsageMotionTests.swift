import AppKit
import SwiftUI
import XCTest
@testable import MacThermalMonitor

final class UsageMotionTests: XCTestCase {
    // Inspect every column of the meter, including the area above and below the stroke.
    // Any trailing track, displaced copy or second strip must fail this test.
    @MainActor
    @available(macOS 13, *)
    func testSingleStrokeAtIntermediateValues() throws {
        _ = NSApplication.shared
        for step in [0, 1, 9, 32, 53, 74, 100, 89, 47, 16, 0] {
            let fraction = Double(step) / 100
            let row = UsageReading(animatableData: fraction, color: .white, muted: .white)
                .frame(width: 199, height: 35)
                .background(Color.black)
                .environment(\.layoutDirection, .leftToRight)
            let renderer = ImageRenderer(content: row)
            renderer.scale = 2
            let bitmap = NSBitmapImageRep(cgImage: try XCTUnwrap(renderer.cgImage))
            var occupied = [Int]()
            var vertical = Set<Int>()
            for x in 122..<398 {
                var previous = false
                var runs = 0
                for y in 0..<70 {
                    let pixel = try XCTUnwrap(bitmap.colorAt(x: x, y: y))
                    let filled = pixel.redComponent > 0.05
                    if filled {
                        vertical.insert(y)
                        if !previous { runs += 1 }
                    }
                    previous = filled
                }
                XCTAssertLessThanOrEqual(runs, 1)
                if runs == 1 { occupied.append(x) }
            }
            XCTAssertLessThanOrEqual(vertical.count, 10)
            XCTAssertEqual(Double(occupied.count), 276 * fraction, accuracy: 1)
            if step > 0 {
                XCTAssertEqual(occupied.last, 397)
                XCTAssertEqual(occupied.first, 398 - occupied.count)
            }
        }
    }
}
