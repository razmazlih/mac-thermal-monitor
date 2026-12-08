enum TemperatureScale {
    static let minimum = 10.0
    static let maximum = 130.0

    // These bands describe the dial's colors. macOS reports thermal pressure independently.
    enum Band: CaseIterable {
        case green, yellow, orange, red

        var lowerBound: Double {
            switch self {
            case .green: TemperatureScale.minimum
            case .yellow: 65
            case .orange: 80
            case .red: 105
            }
        }
    }

    static func fraction(for celsius: Double) -> Double? {
        guard celsius.isFinite else { return nil }
        return min(1, max(0, (celsius - minimum) / (maximum - minimum)))
    }

    static func nextBand(after celsius: Double) -> Band? {
        guard celsius.isFinite else { return nil }
        return Band.allCases.dropFirst().first { celsius < $0.lowerBound }
    }

    static func displayedCelsius(_ celsius: Double) -> Double {
        (celsius * 10).rounded(.down) / 10
    }
}
