struct TemperatureScale: Equatable, Sendable {
    // Display-only calibration. Never move a warning to a hotter temperature.
    private let shift: Double

    init(reference: Double? = nil, weight: Double = 1) {
        let adjustment = min(0, max(-10, (reference ?? 50).rounded() - 50))
        shift = (adjustment * min(1, max(0, weight))).rounded()
    }

    func boundary(_ band: Band) -> Double {
        switch band {
        case .green: Self.minimum
        case .yellow: 65 + shift
        case .orange: 80 + shift
        case .red: 105
        }
    }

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
    }

    func badge(for celsius: Double?) -> String {
        guard let band = band(for: celsius) else { return "אין קריאה זמינה" }
        return "חום " + band.rangeTitle
    }

    static func fraction(for celsius: Double) -> Double? {
        guard celsius.isFinite else { return nil }
        return min(1, max(0, (celsius - minimum) / (maximum - minimum)))
    }

    func position(of band: Band) -> Double {
        Self.fraction(for: boundary(band)) ?? 0
    }

    func band(for celsius: Double?) -> Band? {
        guard let celsius, celsius.isFinite else { return nil }
        return Band.allCases.last { celsius >= boundary($0) } ?? .green
    }

    func nextBand(after celsius: Double) -> Band? {
        guard celsius.isFinite else { return nil }
        return Band.allCases.dropFirst().first { celsius < boundary($0) }
    }

    static func displayedCelsius(_ celsius: Double) -> Double {
        celsius.rounded(.down)
    }
}
