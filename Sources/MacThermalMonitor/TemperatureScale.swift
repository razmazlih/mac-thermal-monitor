enum TemperatureScale {
    static let minimum = 10.0
    static let maximum = 130.0

    static func fraction(for celsius: Double) -> Double? {
        guard celsius.isFinite else { return nil }
        return min(1, max(0, (celsius - minimum) / (maximum - minimum)))
    }
}
