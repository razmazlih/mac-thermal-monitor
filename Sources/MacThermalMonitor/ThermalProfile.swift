import Foundation

/// A local comparison, independent of the OS's thermal pressure and alert policy.
struct ThermalComparison: Sendable {
    var scale = TemperatureScale()
    var reference: Double?
    var sustained = false
    var samples = 0
    var progress = 0
    var inconsistent = false
    var load: Int?

    var caption: String {
        guard let load else { return "ממתין למדידת עומס" }
        if sustained { return "חם מהרגיל בעומס דומה כבר 30 שניות לפחות" }
        if let reference {
            return "עומס \(load)% · בדרך כלל \(Int(reference.rounded()))° בעומס דומה"
        }
        if inconsistent { return "עומס \(load)% · ממתין למדידות עקביות" }
        return "עומס \(load)% · איסוף דגימות · \(progress)%"
    }
}

struct ThermalProfile {
    private let key: String
    private let defaults: UserDefaults
    private var history: [[ThermalSample]]
    private var report: LearningReport
    private var window = LearningWindow()
    private var recentLoads: [Double] = []
    private var lastSample: TimeInterval?
    private var warmSince: TimeInterval?
    private var previousBucket: Int?

    // Older samples lack the evidence needed to reclassify their workload.
    static func storageKey(_ hardware: String) -> String { "thermalHistory.v3." + hardware }

    static func removeLegacyHistory(defaults: UserDefaults = .standard) {
        for key in defaults.dictionaryRepresentation().keys
        where key.hasPrefix("thermalHistory.v1.") || key.hasPrefix("thermalHistory.v2.") {
            defaults.removeObject(forKey: key)
        }
    }

    init(hardwareKey: String, defaults: UserDefaults = .standard, date: Date = Date()) {
        self.defaults = defaults
        key = Self.storageKey(hardwareKey)
        history = ThermalSample.load(key: key, defaults: defaults, now: date)
        report = LearningReport(history: history)
    }

    // Keep the display path independent of load sampling and the learning window.
    // History is sorted, so only inspect its endpoints on ordinary sensor ticks.
    mutating func displayScale(at date: Date = Date()) -> TemperatureScale {
        if history.contains(where: { $0.first?.isRecent(date) == false || $0.last?.isRecent(date) == false }) {
            history = history.map { $0.filter { $0.isRecent(date) } }
            refreshReport()
        }
        return report.scale
    }

    private mutating func refreshReport() {
        report = LearningReport(history: history)
        if defaults === UserDefaults.standard {
            NotificationCenter.default.post(name: LearningReport.didChange, object: report)
        }
    }

    mutating func resetContinuity() {
        recentLoads.removeAll(keepingCapacity: true)
        warmSince = nil
        previousBucket = nil
        lastSample = nil
        window.reset()
    }

    mutating func pauseLearning() { window.reset() }

    mutating func checkContinuity(workload: Workload, temperature: Double, load: Double, date: Date) {
        window.checkContinuity(workload: workload, temperature: temperature, load: load, date: date)
    }

    mutating func learn(workload: Workload, temperature: Double, load: Double, gpu: Double?, date: Date,
                        background: Bool = false, intervalLoad: Double? = nil) {
        guard let sample = window.observe(workload: workload, temperature: temperature, load: load, gpu: gpu,
                                          date: date, intervalLoad: intervalLoad, background: background)
        else { return }
        let bucket = workload.rawValue
        var entries = history[bucket].filter { $0.isRecent(date) }
        // Avoid letting a single sustained workload dominate the baseline.
        let hour = Int(date.timeIntervalSince1970 / 3600)
        guard entries.filter({ Int($0.date.timeIntervalSince1970 / 3600) == hour }).count < 5,
              date.timeIntervalSince(entries.last?.date ?? .distantPast) >= 60 else { return }

        if entries.count >= 9 {
            let sorted = entries.map(\.temperature).sorted()
            guard !Self.elevated(temperature, comparedWith: sorted) else { return }
        }
        entries.append(sample)
        if entries.count >= 9 {
            // Robust two-sided rejection, including outliers from initial warm-up.
            let values = entries.map(\.temperature).sorted()
            let median = values[values.count / 2]
            let deviations = values.map { abs($0 - median) }.sorted()
            let limit = max(6, min(12, 4 * deviations[values.count / 2]))
            entries.removeAll { abs($0.temperature - median) > limit }
        }
        guard entries.last?.date == date else { return }
        history[bucket] = Array(entries.suffix(180))
        if let data = try? JSONEncoder().encode(history) { defaults.set(data, forKey: key) }
        refreshReport()
    }

    private static func elevated(_ value: Double, comparedWith sorted: [Double]) -> Bool {
        value >= max(sorted[sorted.count / 2] + 10, sorted[sorted.count * 9 / 10] + 5)
    }

    mutating func compare(workload: Workload?, celsius: Double?, load: Double?, now: TimeInterval,
                          date: Date = Date()) -> ThermalComparison {
        let scale = displayScale(at: date)
        guard let workload, let celsius, (10...130).contains(celsius), let load, (0...1).contains(load) else {
            resetContinuity()
            return ThermalComparison(scale: scale)
        }
        if let lastSample, !(0...6).contains(now - lastSample) { resetContinuity() }
        lastSample = now
        if previousBucket != workload.rawValue { recentLoads.removeAll(keepingCapacity: true) }
        recentLoads.append(load)
        if recentLoads.count > 5 { recentLoads.removeFirst() }
        let average = recentLoads.reduce(0, +) / Double(recentLoads.count)
        let bucket = workload.rawValue
        if previousBucket != bucket { warmSince = nil }
        previousBucket = bucket
        let row = report.rows[bucket]
        var result = ThermalComparison(scale: scale, samples: row.count, progress: row.progress,
                                       inconsistent: !row.consistent, load: Int((average * 100).rounded()))
        guard row.ready else { warmSince = nil; return result }
        let sorted = history[bucket].map(\.temperature).sorted()
        result.reference = sorted[sorted.count / 2]
        if Self.elevated(celsius, comparedWith: sorted) {
            if warmSince == nil { warmSince = now }
            result.sustained = now - (warmSince ?? now) >= 30
        } else {
            warmSince = nil
        }
        return result
    }
}
