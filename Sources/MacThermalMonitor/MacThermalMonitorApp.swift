import AppKit
import SwiftUI

@main
struct MacThermalMonitorApp: App {
    @StateObject private var model = DashboardModel()
    @State private var settingsWindow = SettingsWindowPresenter()

    var body: some Scene {
        MenuBarExtra {
            DashboardView(model: model, thermal: model.thermal, cooling: model.cooling) {
                settingsWindow.show(thermal: model.thermal)
            }
                .environment(\.layoutDirection, .rightToLeft)
                .environment(\.locale, Locale(identifier: "he_IL"))
        } label: {
            ThermalStatusIcon(thermal: model.thermal)
        }
        .menuBarExtraStyle(.window)
    }
}

private struct ThermalStatusIcon: View {
    @ObservedObject var thermal: ThermalMonitor

    var body: some View {
        let description = "מצב החום: \(thermal.level.title)"
        let symbol = NSImage(systemSymbolName: thermal.level.symbolName, accessibilityDescription: description)
        let configuration = NSImage.SymbolConfiguration(pointSize: 16, weight: .semibold)
            .applying(NSImage.SymbolConfiguration(paletteColors: [NSColor(thermal.level.color)]))
        if let image = symbol?.withSymbolConfiguration(configuration) {
            Image(nsImage: coloredBitmap(image, description: description))
                .accessibilityLabel(description)
        } else {
            Image(systemName: thermal.level.symbolName)
                .accessibilityLabel(description)
        }
    }

    private func coloredBitmap(_ image: NSImage, description: String) -> NSImage {
        let drawing = NSImage(size: NSSize(width: 19, height: 19), flipped: false) { frame in
            let origin = NSPoint(x: (frame.width - image.size.width) / 2, y: (frame.height - image.size.height) / 2)
            image.draw(in: NSRect(origin: origin, size: image.size))
            return true
        }
        drawing.isTemplate = false
        drawing.accessibilityDescription = description
        return drawing
    }
}
