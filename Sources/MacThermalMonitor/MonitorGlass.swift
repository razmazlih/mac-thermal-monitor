import AppKit
import SwiftUI

/// Let AppKit blur the backdrop at full strength. Lowering the view's
/// alpha would mix unfiltered window contents back into the result.
struct MonitorBackdrop: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.blendingMode = .behindWindow
        view.material = .popover
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}

    static func prepare(_ window: NSWindow) {
        window.isOpaque = false
        window.backgroundColor = .clear
    }
}

struct MonitorGlass: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        ZStack {
            if reduceTransparency || contrast == .increased {
                DashboardPalette(scheme: scheme).surface
            } else {
                #if compiler(>=6.2)
                if #available(macOS 26, *) {
                    Color.clear.glassEffect(.regular, in: Rectangle())
                        .overlay { DashboardPalette(scheme: scheme).surface.opacity(scheme == .dark ? 0.74 : 0.70) }
                } else {
                    MonitorBackdrop()
                }
                #else
                MonitorBackdrop()
                #endif
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
