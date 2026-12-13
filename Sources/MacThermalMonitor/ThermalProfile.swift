import Foundation

/// A local comparison, independent of the OS's thermal pressure and alert policy.
struct ThermalComparison: Sendable {
    var scale = TemperatureScale()
    var reference: Double?
    var sustained = false
    var samples = 0
    var load: Int?

    var caption: String {
        guard let load else { return "ממתין למדידת עומס" }
        if sustained { return "חם מהרגיל בעומס דומה כבר 30 שניות לפחות" }
        if let reference {
            return "עומס \(load)% · בדרך כלל \(Int(reference.rounded()))° בעומס דומה"
        }
        return "עומס \(load)% · לומד את המק · \(samples)/\(ThermalProfile.minimumSamples)"
    }
}

struct ThermalProfile {
    static let minimumSamples = 30
    private let key: String
    private let defaults: UserDefaults
    private var history: [[Double]]
    private var recentLoads: [Double] = []
    private var lastSaved: TimeInterval?
    private var lastSample: TimeInterval?
    private var warmSince: TimeInterval?
    private var previousBucket: Int?

    init(hardwareKey: String, defaults: UserDefaults = .standard) {
        self.defaults = defaults
        key = "thermalHistory.v1." + hardwareKey
        let stored = defaults.array(forKey: key) as? [[Double]]
        if let stored, stored.count == 3 {
            history = stored.map { Array($0.filter(Self.valid).suffix(180)) }
        } else {
            history = [[], [], []]
        }
    }

    private static func valid(_ value: Double) -> Bool {
        (TemperatureScale.minimum...TemperatureScale.maximum).contains(value)
    }

    mutating func resetContinuity() {
        recentLoads.removeAll(keepingCapacity: true)
        warmSince = nil
        previousBucket = nil
        lastSample = nil
    }

    // Share history and the write limit, never a foreground trend or alert duration.
    mutating func recordBackground(celsius: Double, load: Double, now: TimeInterval) {
        resetContinuity()
        _ = record(celsius: celsius, load: load, nominal: true, now: now)
        resetContinuity()
    }

    mutating func record(celsius: Double?, load: Double?, nominal: Bool, now: TimeInterval) -> ThermalComparison {
        guard let celsius, Self.valid(celsius), let load, (0...1).contains(load) else {
            resetContinuity()
            return ThermalComparison()
        }
        if let lastSample, !(0...6).contains(now - lastSample) { resetContinuity() }
        lastSample = now
        recentLoads.append(load)
        if recentLoads.count > 5 { recentLoads.removeFirst() }
        let average = recentLoads.reduce(0, +) / Double(recentLoads.count)
        let bucket = average < 0.25 ? 0 : average < 0.65 ? 1 : 2
        if previousBucket != bucket { warmSince = nil }
        previousBucket = bucket
        var result = ThermalComparison(load: Int((average * 100).rounded()))
        let sorted = history[bucket].sorted()
        if sorted.count >= Self.minimumSamples {
            let median = sorted[sorted.count / 2]
            result.reference = median
            result.scale = TemperatureScale(reference: median)
            // Exclude sustained outliers from their own baseline.
            if celsius >= max(median + 10, sorted[sorted.count * 9 / 10] + 5) {
                if warmSince == nil { warmSince = now }
                result.sustained = now - (warmSince ?? now) >= 30
            } else {
                warmSince = nil
            }
        }
        if nominal, warmSince == nil, now - (lastSaved ?? -.infinity) >= 10 {
            history[bucket].append(celsius)
            if history[bucket].count > 180 { history[bucket].removeFirst() }
            defaults.set(history, forKey: key)
            lastSaved = now
        }
        result.samples = min(history[bucket].count, Self.minimumSamples)
        return result
    }
}
