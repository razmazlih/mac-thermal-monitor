struct TemperatureTrend {
    private var samples: [Double?] = []

    mutating func record(_ celsius: Double?) -> Double? {
        samples.append(celsius)
        if samples.count > 5 { samples.removeFirst() }

        let sorted = samples.compactMap { $0 }.sorted()
        guard !sorted.isEmpty else { return nil }
        let middle = sorted.count / 2
        if sorted.count.isMultiple(of: 2) {
            return (sorted[middle - 1] + sorted[middle]) / 2
        }
        return sorted[middle]
    }
}
