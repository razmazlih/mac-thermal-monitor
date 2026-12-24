import AppKit
import Combine
import SwiftUI

@MainActor
final class MontereyMenuController: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private let model = DashboardModel()
    private var statusItem: NSStatusItem?
    private var readiness: AnyCancellable?
    private var observation: AnyCancellable?
    private let popover = NSPopover()
    private let settingsWindow = SettingsWindowPresenter()

    static var isNeeded: Bool {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--monterey-menu") { return true }
        #endif
        if #available(macOS 13, *) { return false }
        return true
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.statusItem = statusItem
        readiness = model.$prepared.sink { [weak statusItem] ready in
            statusItem?.isVisible = ready
        }
        guard let button = statusItem.button else { return }
        button.target = self
        button.action = #selector(toggleDashboard)
        observation = model.thermal.$level.sink { [weak button] level in
            button?.image = level.statusItemImage
            button?.setAccessibilityLabel(level.statusItemDescription)
        }

        let dashboard = MonitorDashboard(model: model) { [weak self] in
            guard let self else { return }
            if settingsWindow.show(thermal: model.thermal) {
                popover.performClose(nil)
            }
        }
        popover.delegate = self
        popover.behavior = .transient
        popover.contentViewController = NSHostingController(
            rootView: dashboard.frame(minHeight: 0, maxHeight: .infinity, alignment: .top)
        )
    }

    func popoverWillShow(_ notification: Notification) {
        model.setMenuOpen(true)
    }

    func popoverWillClose(_ notification: Notification) {
        model.setMenuOpen(false)
    }

    @objc private func toggleDashboard() {
        if popover.isShown {
            popover.performClose(nil)
        } else if let button = statusItem?.button {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        }
    }
}
