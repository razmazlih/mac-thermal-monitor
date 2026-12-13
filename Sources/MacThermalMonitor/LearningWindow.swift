import Foundation

/// Keep only the bounds of a continuous interval, never a high-frequency log.
struct LearningWindow {
    private var start: Date?
    private var previous: Date?
    private var bucket: Int?
    private var temperatures = 0.0...0.0
    private var loads = 0.0...0.0
    private var cooldownUntil = Date.distantPast
    private var gpuVerified = true

    static func bucket(_ load: Double) -> Int { load < 0.25 ? 0 : load < 0.65 ? 1 : 2 }

    mutating func reset() {
        start = nil
        previous = nil
        bucket = nil
    }

    // Reuse the dashboard's existing two-second readings between GPU checks.
    mutating func checkContinuity(temperature: Double, load: Double, date: Date) {
        if load >= 0.25 { cooldownUntil = date.addingTimeInterval(180) }
        guard let bucket else { return }
        if bucket != Self.bucket(load) || (bucket == 0 && load > 0.15) ||
            temperature < temperatures.upperBound - 3 || temperature > temperatures.lowerBound + 3 ||
            load < loads.upperBound - 0.15 || load > loads.lowerBound + 0.15 {
            reset()
        } else {
            temperatures = min(temperatures.lowerBound, temperature)...max(temperatures.upperBound, temperature)
            loads = min(loads.lowerBound, load)...max(loads.upperBound, load)
        }
    }

    mutating func observe(temperature: Double, load: Double, gpu: Double?, date: Date,
                          intervalLoad: Double? = nil, background: Bool = false) -> ThermalSample? {
        guard (10...130).contains(temperature), (0...1).contains(load) else { reset(); return nil }
        let group = Self.bucket(load)
        let rest = group == 0
        let busyGPU = gpu.map { !(0...1).contains($0) || $0 >= (rest ? 0.15 : 0.35) } ?? false
        if load >= 0.25 || busyGPU || (intervalLoad ?? 0) >= 0.25 {
            cooldownUntil = date.addingTimeInterval(180)
        }
        guard !busyGPU, !rest || (load <= 0.15 && date >= cooldownUntil) else { reset(); return nil }

        let gap = date.timeIntervalSince(previous ?? .distantPast)
        var continuous = (0...15).contains(gap)
        if background {
            continuous = (240...390).contains(gap) && intervalLoad.map {
                (0...1).contains($0) && Self.bucket($0) == group &&
                abs($0 - load) <= (rest ? 0.06 : 0.15) && (!rest || $0 <= 0.15)
            } == true
        }
        previous = date
        if !continuous || bucket != group || temperature < temperatures.upperBound - 3 ||
            temperature > temperatures.lowerBound + 3 || load < loads.upperBound - 0.15 ||
            load > loads.lowerBound + 0.15 {
            start = date
            bucket = group
            temperatures = temperature...temperature
            loads = load...load
            gpuVerified = gpu != nil
            return nil
        }
        temperatures = min(temperatures.lowerBound, temperature)...max(temperatures.upperBound, temperature)
        loads = min(loads.lowerBound, load)...max(loads.upperBound, load)
        gpuVerified = gpuVerified && gpu != nil
        guard let start, date.timeIntervalSince(start) >= (rest ? 120 : 30) else { return nil }
        let sample = ThermalSample(temperature: temperature, date: date, gpuChecked: gpuVerified)
        // Start the next interval at this endpoint so a slow drift cannot accumulate forever.
        self.start = date
        temperatures = temperature...temperature
        loads = load...load
        gpuVerified = gpu != nil
        return sample
    }
}
