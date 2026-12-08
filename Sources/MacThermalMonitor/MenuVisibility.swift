import AppKit
import SwiftUI

struct MenuVisibility: NSViewRepresentable {
    let onChange: (Bool) -> Void

    func makeNSView(context: Context) -> WindowObserver {
        let view = WindowObserver()
        view.onChange = onChange
        return view
    }

    func updateNSView(_ view: WindowObserver, context: Context) {
        view.onChange = onChange
    }

    // MenuBarExtra can keep its SwiftUI content mounted after ordering the window out.
    final class WindowObserver: NSView {
        var onChange: ((Bool) -> Void)?
        private var reportPending = false

        override func viewWillMove(toWindow newWindow: NSWindow?) {
            if let window {
                NotificationCenter.default.removeObserver(self, name: NSWindow.didBecomeKeyNotification, object: window)
                NotificationCenter.default.removeObserver(self, name: NSWindow.didResignKeyNotification, object: window)
            }
            if let newWindow {
                NotificationCenter.default.addObserver(self, selector: #selector(windowFocusChanged),
                                                       name: NSWindow.didBecomeKeyNotification, object: newWindow)
                NotificationCenter.default.addObserver(self, selector: #selector(windowFocusChanged),
                                                       name: NSWindow.didResignKeyNotification, object: newWindow)
            }
            super.viewWillMove(toWindow: newWindow)
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            reportVisibility()
        }

        @objc private func windowFocusChanged() {
            reportVisibility()
        }

        private func reportVisibility() {
            guard !reportPending else { return }
            reportPending = true
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.reportPending = false
                self.onChange?(self.window?.isKeyWindow == true)
            }
        }

        deinit {
            NotificationCenter.default.removeObserver(self)
        }
    }
}
