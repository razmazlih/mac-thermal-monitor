import SwiftUI

struct DashboardPalette {
    let scheme: ColorScheme

    private var dark: Bool { scheme == .dark }

    var ink: Color { dark ? rgb(0xf6f8ff) : rgb(0x151e2b) }
    var muted: Color { dark ? rgb(0xbfc7d7) : rgb(0x576477) }
    var surface: LinearGradient {
        LinearGradient(colors: dark ? [rgb(0x20252e), rgb(0x10131b)] : [.white, rgb(0xeff3f8)],
                       startPoint: UnitPoint(x: 0.16, y: 0),
                       endPoint: UnitPoint(x: dark ? 0.63 : 0.84, y: dark ? 0.79 : 1))
    }
    var separator: Color { dark ? .white.opacity(0.08) : rgb(0x172957).opacity(0.1) }
    var cpuText: Color { dark ? rgb(0xb89eff) : rgb(0x8256dd) }
    var gpuText: Color { dark ? rgb(0x5fe4c6) : rgb(0x00957f) }
    var memoryText: Color { dark ? rgb(0x72baff) : rgb(0x1a7ddd) }

    func thermal(_ level: ThermalLevel) -> Color {
        switch level {
        case .nominal: dark ? rgb(0x65edc3) : rgb(0x00846a)
        case .fair: dark ? rgb(0xffdb83) : rgb(0x84601b)
        case .serious: dark ? rgb(0xffa97c) : rgb(0xa7451f)
        case .critical: dark ? rgb(0xff839b) : rgb(0xb22e53)
        case .unknown: muted
        }
    }

    func rgb(_ value: UInt32) -> Color {
        Color(red: Double((value >> 16) & 255) / 255, green: Double((value >> 8) & 255) / 255,
              blue: Double(value & 255) / 255)
    }
}
