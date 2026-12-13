import SwiftUI

struct DashboardPalette {
    let scheme: ColorScheme

    private var dark: Bool { scheme == .dark }

    var ink: Color { dark ? rgb(0xf1f6ff) : rgb(0x152b48) }
    var muted: Color { dark ? rgb(0xacbdd4) : rgb(0x475f79) }
    var surfaceTop: Color { dark ? rgb(0x243652) : rgb(0xf4f9ff) }
    var surfaceBottom: Color { dark ? rgb(0x192941) : rgb(0xdce9f7) }
    var card: Color { dark ? rgb(0xacc6ef).opacity(0.075) : .white.opacity(0.71) }
    var cardEdge: Color { dark ? rgb(0xc1d6f4).opacity(0.17) : rgb(0x5f83b3).opacity(0.24) }
    var cardSheen: Color { dark ? .white.opacity(0.035) : .white.opacity(0.8) }
    var controlFill: Color { dark ? rgb(0xaac4ec).opacity(0.10) : rgb(0x5276af).opacity(0.08) }
    var rule: Color { dark ? rgb(0xd5e4fa) : rgb(0x264469) }
    var memoryText: Color { dark ? rgb(0x78e3ff) : rgb(0x10609c) }
    var memoryLeading: Color { dark ? rgb(0x6edcff) : rgb(0x1385bf) }
    var memoryTrailing: Color { dark ? rgb(0x719eff) : rgb(0x405ed6) }

    func thermal(_ level: ThermalLevel) -> Color {
        switch level {
        case .nominal: dark ? rgb(0x62ecc5) : rgb(0x08715e)
        case .fair: dark ? rgb(0xffdb83) : rgb(0x84601b)
        case .serious: dark ? rgb(0xffa97c) : rgb(0xa7451f)
        case .critical: dark ? rgb(0xff839b) : rgb(0xb22e53)
        case .unknown: muted
        }
    }

    // The arc uses brighter pigments than small text on a white surface.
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
