import SwiftUI

struct DashboardPalette {
    let scheme: ColorScheme

    private var dark: Bool { scheme == .dark }

    var ink: Color { .primary }
    var muted: Color { .secondary }
    var surfaceTop: Color { Color(nsColor: .windowBackgroundColor) }
    var memoryText: Color { dark ? rgb(0x80ccff) : rgb(0x0067bc) }

    func thermal(_ level: ThermalLevel) -> Color {
        switch level {
        case .nominal: dark ? rgb(0x62ecc5) : rgb(0x08715e)
        case .fair: dark ? rgb(0xffdb83) : rgb(0x84601b)
        case .serious: dark ? rgb(0xffa97c) : rgb(0xa7451f)
        case .critical: dark ? rgb(0xff839b) : rgb(0xb22e53)
        case .unknown: muted
        }
    }

    // The scale uses brighter pigments than small text on a white surface.
    func arc(_ band: TemperatureScale.Band) -> Color {
        switch band {
        case .green: dark ? rgb(0x62ecc5) : rgb(0x00a887)
        case .yellow: dark ? rgb(0xffdb83) : rgb(0xefad39)
        case .orange: dark ? rgb(0xffa97c) : rgb(0xed7841)
        case .red: dark ? rgb(0xff839b) : rgb(0xdd476e)
        }
    }

    private func rgb(_ value: UInt32) -> Color {
        Color(red: Double((value >> 16) & 255) / 255, green: Double((value >> 8) & 255) / 255,
              blue: Double(value & 255) / 255)
    }
}
