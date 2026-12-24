import AppKit
import SwiftUI

/// One live desktop backdrop per window. Glass and labels are rendered above it.
struct MonitorBackdrop: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.blendingMode = .behindWindow
        view.material = .sidebar
        view.state = .active
        view.alphaValue = 0.72
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}

    static func prepare(_ window: NSWindow) {
        window.isOpaque = false
        window.backgroundColor = .clear
    }
}

struct MonitorGlass: View {
    enum Surface { case dashboard, settings, group }
    let surface: Surface
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    private var dark: Bool { scheme == .dark }
    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: surface == .group ? 15 : 22, style: .continuous)
    }

    var body: some View {
        ZStack {
            if reduceTransparency {
                switch surface {
                case .dashboard: DashboardPalette(scheme: scheme).surface
                case .settings: Color(nsColor: .windowBackgroundColor)
                case .group: shape.fill(Color(nsColor: .controlBackgroundColor))
                }
            } else {
                if surface != .group {
                    MonitorBackdrop()
                }
                if surface != .settings {
                    glass
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder private var glass: some View {
        let base = dark ? Color.black : Color.white
        let opacity = contrast == .increased ? 0.55 : (dark ? 0.14 : 0.11)
        #if compiler(>=6.2)
        if #available(macOS 26, *) {
            shape.fill(base.opacity(opacity))
                .glassEffect(.clear, in: shape)
        } else {
            legacyGlass(base, opacity: opacity)
        }
        #else
        legacyGlass(base, opacity: opacity)
        #endif
    }

    private func legacyGlass(_ base: Color, opacity: Double) -> some View {
        shape.fill(base.opacity(opacity))
            .overlay(shape.strokeBorder(.white.opacity(dark ? 0.12 : 0.42), lineWidth: 0.8))
    }
}
