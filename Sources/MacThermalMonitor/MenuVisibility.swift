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

        // MenuBarExtra can retain the height of a previous warning after it disappears.
        override func layout() {
            super.layout()
            scheduleFit()
        }

        private var fitPending = false

        @objc private func scheduleFit() {
            guard !fitPending else { return }
            fitPending = true
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.fitPending = false
                guard let window = self.window, window.isVisible else { return }
                Self.fit(window, toHeight: self.bounds.height)
            }
        }

        static func fit(_ window: NSWindow, toHeight height: CGFloat) {
            guard height.isFinite, height > 0 else { return }
            var frame = window.frame
            let delta = ceil(height) - window.contentRect(forFrameRect: frame).height
            guard abs(delta) >= 1 else { return }
            frame.origin.y -= delta
            frame.size.height += delta
            window.setFrame(frame, display: true, animate: false)
        }

        override func viewWillMove(toWindow newWindow: NSWindow?) {
            if let window {
                NotificationCenter.default.removeObserver(self, name: NSWindow.didResizeNotification, object: window)
                NotificationCenter.default.removeObserver(self, name: NSWindow.didBecomeKeyNotification, object: window)
                NotificationCenter.default.removeObserver(self, name: NSWindow.didResignKeyNotification, object: window)
            }
            if let newWindow {
                MonitorBackdrop.prepare(newWindow)
                NotificationCenter.default.addObserver(self, selector: #selector(scheduleFit),
                                                       name: NSWindow.didResizeNotification, object: newWindow)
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
            scheduleFit()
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

extension View {
    // Measure the intrinsic content, but keep it against the top while AppKit
    // still proposes the old window height during an alert transition.
    func pinnedDashboard(onChange: @escaping (Bool) -> Void) -> some View {
        background(MenuVisibility(onChange: onChange))
            .frame(minHeight: 0, maxHeight: .infinity, alignment: .top)
    }
}
