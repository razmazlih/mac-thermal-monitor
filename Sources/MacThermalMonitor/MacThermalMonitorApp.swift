import AppKit
import SwiftUI

@main
enum MacThermalMonitorApp {
    @MainActor
    static func main() {
        guard MonitorInstance.start() else { return }
        ThermalProfile.removeLegacyHistory()
        DispatchQueue.main.async { _ = AppUpdates.shared }
        if #available(macOS 13, *), !MontereyMenuController.isNeeded {
            ModernMonitorApp.main()
        } else {
            let app = NSApplication.shared
            let controller = MontereyMenuController()
            app.delegate = controller
            app.setActivationPolicy(.accessory)
            withExtendedLifetime(controller) { app.run() }
        }
    }
}

@available(macOS 13, *)
private struct ModernMonitorApp: App {
    @StateObject private var model = DashboardModel()
    @State private var settingsWindow = SettingsWindowPresenter()

    var body: some Scene {
        MenuBarExtra(isInserted: .constant(model.prepared)) {
            MonitorDashboard(model: model) {
                let dashboardWindow = NSApp.keyWindow
                if settingsWindow.show(thermal: model.thermal) {
                    dashboardWindow?.orderOut(nil)
                }
            }
                .background(MenuVisibility(onChange: model.setMenuOpen))
        } label: {
            ThermalStatusIcon(thermal: model.thermal)
        }
        .menuBarExtraStyle(.window)
    }
}

struct MonitorDashboard: View {
    let model: DashboardModel
    let openSettings: () -> Void

    var body: some View {
        DashboardView(model: model, thermal: model.thermal,
                      memoryPressure: model.memoryPressure, openSettings: openSettings)
            .environment(\.layoutDirection, .rightToLeft)
            .environment(\.locale, Locale(identifier: "he_IL"))
    }
}

private struct ThermalStatusIcon: View {
    @ObservedObject var thermal: ThermalMonitor

    var body: some View {
        let description = thermal.level.statusItemDescription
        if let image = thermal.level.statusItemImage {
            Image(nsImage: image).accessibilityLabel(description)
        } else {
            Image(systemName: thermal.level.symbolName).accessibilityLabel(description)
        }
    }
}

@MainActor
extension ThermalLevel {
    var statusItemDescription: String { "מצב החום: \(title)" }

    var statusItemImage: NSImage? {
        let description = statusItemDescription
        let configuration = NSImage.SymbolConfiguration(pointSize: 16, weight: .semibold)
            .applying(NSImage.SymbolConfiguration(paletteColors: [NSColor(color)]))
        guard let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: description)?
            .withSymbolConfiguration(configuration) else { return nil }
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
