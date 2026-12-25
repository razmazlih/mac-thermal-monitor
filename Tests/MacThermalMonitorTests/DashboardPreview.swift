import AppKit
import ScreenCaptureKit
import SwiftUI
import XCTest

@testable import MacThermalMonitor

extension ThermalGaugeLayoutTests {
  static var exampleReport: LearningReport {
    let now = Date()
    func samples(_ count: Int, temperature: Double) -> [ThermalSample] {
      (0..<count).map {
        ThermalSample(temperature: temperature, date: now.addingTimeInterval(Double($0 - count) * 21_600),
                      gpuChecked: true)
      }
    }
    return LearningReport(history: [samples(36, temperature: 40), samples(30, temperature: 44),
                                    samples(14, temperature: 86)])
  }

  // Capture only the two synthetic windows so the live glass has a known backdrop.
  @available(macOS 14.4, *)
  @MainActor
  func renderPreview<V: View>(_ view: V, size: NSSize, scheme: ColorScheme, name: String)
    async throws
  {
    let screen = try XCTUnwrap(NSScreen.main)
    let rect = NSRect(
      x: screen.frame.midX - size.width / 2, y: screen.frame.midY - size.height / 2,
      width: size.width, height: size.height
    ).integral
    func panel(_ frame: NSRect) -> NSPanel {
      let p = NSPanel(
        contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
        defer: false)
      p.ignoresMouseEvents = true
      p.hasShadow = false
      p.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
      return p
    }
    let back = panel(rect.insetBy(dx: -60, dy: -60))
    let front = panel(rect)
    if !(view is MonitorSettings) { MonitorBackdrop.prepare(front) }
    let canvas = LinearGradient(
      colors: [Color.indigo, .pink, .orange, .cyan, .blue],
      startPoint: .topLeading, endPoint: .bottomTrailing)
    back.contentView = NSHostingView(rootView: canvas.overlay {
      Text(String(repeating: "ABCD 1234  ", count: 160))
        .font(.system(size: 19, weight: .bold)).foregroundColor(.black)
    })
    front.contentView = NSHostingView(
      rootView: view.environment(\.layoutDirection, .rightToLeft)
        .environment(\.locale, Locale(identifier: "he_IL")).environment(\.colorScheme, scheme))
    back.orderFront(nil)
    front.orderFront(nil)
    defer {
      front.orderOut(nil)
      back.orderOut(nil)
    }
    try await Task.sleep(nanoseconds: 400_000_000)
    let own = try await SCShareableContent.currentProcess
    let display = try XCTUnwrap(own.displays.first { $0.displayID == CGMainDisplayID() })
    let windows = own.windows.filter {
      [front.windowNumber, back.windowNumber].contains(Int($0.windowID))
    }
    XCTAssertEqual(windows.count, 2)
    guard windows.count == 2 else { return }
    let filter = SCContentFilter(display: display, including: windows)
    let config = SCStreamConfiguration()
    config.showsCursor = false
    config.sourceRect = CGRect(
      x: rect.minX, y: screen.frame.maxY - rect.maxY, width: size.width, height: size.height)
    config.width = Int(size.width) * 2
    config.height = Int(size.height) * 2
    let image = try await SCScreenshotManager.captureImage(
      contentFilter: filter, configuration: config)
    let bitmap = NSBitmapImageRep(cgImage: image)
    if view is MonitorSettings {
      // The outer margin must remain neutral over the saturated test wallpaper.
      for x in [6, config.width - 7] {
        let pixel = try XCTUnwrap(bitmap.colorAt(x: x, y: config.height / 2)?.usingColorSpace(.sRGB))
        XCTAssertEqual(pixel.redComponent, pixel.blueComponent, accuracy: 0.05)
      }
    }
    try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(
      to: URL(fileURLWithPath: name + ".png"))
    if view is MonitorSettings, scheme == .light {
      // The learning panel occupies the upper-left column of the RTL settings window.
      config.sourceRect.size = CGSize(width: 397, height: 353)
      config.width = 794
      config.height = 706
      let panel = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
      let path = URL(fileURLWithPath: name).deletingLastPathComponent().appendingPathComponent("thermal-learning.png")
      try XCTUnwrap(NSBitmapImageRep(cgImage: panel).representation(using: .png, properties: [:])).write(to: path)
    }
  }
}
