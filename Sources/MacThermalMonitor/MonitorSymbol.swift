/// One stable SF Symbol per meaning, shared by the menu bar and the dashboard.
/// String raw values must be unique, so reusing an icon fails at compile time.
enum MonitorSymbol: String, CaseIterable {
    case systemNormal = "checkmark.shield.fill"
    case systemFair = "exclamationmark.shield.fill"
    case systemSerious = "exclamationmark.triangle.fill"
    case systemCritical = "exclamationmark.octagon.fill"
    case systemUnavailable = "questionmark.circle"

    case cool = "thermometer.low"
    case warm = "thermometer.medium"
    case hot = "thermometer.high"
    case veryHot = "flame.fill"
    case noTemperature = "minus.circle"

    case processor = "cpu"
    case processorBusy = "speedometer"
    case memory = "memorychip"
    case pressureWarning = "exclamationmark.circle"
    case pressureCritical = "exclamationmark.square.fill"
    case pressureUnknown = "info.circle"
    case memoryRising = "chart.line.uptrend.xyaxis"
    case memoryFalling = "chart.line.downtrend.xyaxis"
    case thermalRising = "arrow.up.circle.fill"
    case thermalFalling = "arrow.down.circle.fill"
    case aboveBaseline = "waveform.path.ecg"
    case baseline = "clock.arrow.circlepath"

    static func temperature(_ band: TemperatureScale.Band?) -> Self {
        switch band {
        case .green: .cool
        case .yellow: .warm
        case .orange: .hot
        case .red: .veryHot
        case nil: .noTemperature
        }
    }
}

extension ThermalLevel {
    var symbol: MonitorSymbol {
        switch self {
        case .nominal: .systemNormal
        case .fair: .systemFair
        case .serious: .systemSerious
        case .critical: .systemCritical
        case .unknown: .systemUnavailable
        }
    }

    var symbolName: String { symbol.rawValue }
}
