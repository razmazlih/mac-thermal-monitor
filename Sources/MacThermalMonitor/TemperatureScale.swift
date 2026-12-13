enum TemperatureScale {
    static let minimum = 10.0
    static let maximum = 130.0

    // These bands describe the CPU temperature display. macOS reports thermal pressure independently.
    enum Band: CaseIterable {
        case green, yellow, orange, red

        var rangeTitle: String {
            switch self {
            case .green: "נמוך"
            case .yellow: "בינוני"
            case .orange: "גבוה"
            case .red: "גבוה מאוד"
            }
        }

        var lowerBound: Double {
            switch self {
            case .green: TemperatureScale.minimum
            case .yellow: 65
            case .orange: 80
            case .red: 105
            }
        }
    }

    static func badge(for celsius: Double?) -> String {
        guard let band = band(for: celsius) else { return "אין קריאה זמינה" }
        return "חום " + band.rangeTitle
    }

    static func fraction(for celsius: Double) -> Double? {
        guard celsius.isFinite else { return nil }
        return min(1, max(0, (celsius - minimum) / (maximum - minimum)))
    }

    static func band(for celsius: Double?) -> Band? {
        guard let celsius, celsius.isFinite else { return nil }
        return Band.allCases.last { celsius >= $0.lowerBound } ?? .green
    }

    static func nextBand(after celsius: Double) -> Band? {
        guard celsius.isFinite else { return nil }
        return Band.allCases.dropFirst().first { celsius < $0.lowerBound }
    }

    static func displayedCelsius(_ celsius: Double) -> Double {
        (celsius * 10).rounded(.down) / 10
    }
}
