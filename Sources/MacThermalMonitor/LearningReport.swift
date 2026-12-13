import Foundation

struct ThermalSample: Codable {
    let temperature: Double
    let date: Date
    let gpuChecked: Bool

    static func load(key: String, defaults: UserDefaults, now: Date) -> [[Self]] {
        guard let data = defaults.data(forKey: key),
              let history = try? JSONDecoder().decode([[Self]].self, from: data),
              history.count == 3 else { return [[], [], []] }
        return history.map { bucket in
            Array(bucket.filter {
                (10...130).contains($0.temperature) && $0.isRecent(now)
            }.sorted { $0.date < $1.date }.suffix(180))
        }
    }

    func isRecent(_ now: Date) -> Bool {
        (0...30 * 86400).contains(now.timeIntervalSince(date))
    }
}

struct LearningRow {
    let name: String
    let count: Int
    let days: Int
    let blocks: Int
    let quality: String
    let progress: Int
    let consistent: Bool
    var ready: Bool { progress == 100 && consistent }

    init(index: Int, samples: [ThermalSample]) {
        name = ["מנוחה", "עבודה רגילה", "עבודה מאומצת"][index]
        count = samples.count
        let sorted = samples.map(\.temperature).sorted()
        consistent = count < 9 || sorted[count * 3 / 4] - sorted[count / 4] <= 6
        let calendar = Calendar.current
        days = Set(samples.map { calendar.startOfDay(for: $0.date) }).count
        blocks = Set(samples.map { Int($0.date.timeIntervalSince1970 / 3600) }).count
        let span = samples.last.map { $0.date.timeIntervalSince(samples.first?.date ?? $0.date) } ?? 0
        // A missing GPU sensor is not evidence of an idle GPU.
        let checked = samples.filter(\.gpuChecked).count
        let coverage = min(1, max(Double(checked) / 30, Double(count) / 60),
                           Double(days) / 3, Double(blocks) / 6, max(0, span / 86400))
        progress = count == 0 ? 0 : max(1, Int(100 * coverage))
        if count == 0 { quality = "אין נתונים" }
        else if !consistent { quality = "נמוכה" }
        else if progress == 100 && checked >= 30 { quality = "גבוהה" }
        else if progress >= 50 { quality = "בינונית" }
        else { quality = "נמוכה" }
    }
}

struct LearningReport {
    let rows: [LearningRow]
    let gpuAvailable: Bool?
    var progress: Int { rows.reduce(0) { $0 + $1.progress } / rows.count }

    static func current() -> Self {
        let history = ThermalSample.load(key: ThermalProfile.storageKey(MacHardware.current.profileKey),
                                         defaults: .standard, now: Date())
        let latest = history.compactMap(\.last).max { $0.date < $1.date }
        return Self(rows: history.enumerated().map { LearningRow(index: $0.offset, samples: $0.element) },
                    gpuAvailable: latest?.gpuChecked)
    }
}
