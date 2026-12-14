import SwiftUI

@MainActor
final class DashboardModel: ObservableObject {
    let thermal = ThermalMonitor()
    let memoryPressure = MemoryPressureMonitor()
    @Published private(set) var isOpen = false
    @Published private var reading: DashboardReading?

    var medianCPUCelsius: Double? { reading?.session == session ? reading?.medianCPUCelsius : nil }
    var comparison: ThermalComparison { reading?.comparison ?? ThermalComparison() }
    var processorUsage: Double? { reading?.processorUsage }
    var memory: SystemMemoryUsage? { reading?.memory }
    var memoryChange: Double? { reading?.memoryChange }
    var highProcessorLoad: Double? {
        guard isOpen, let reading, reading.session == session else { return nil }
        return reading.highProcessorLoad
    }

    private let sampler = DashboardSampler()
    private var session: UInt64 = 0
    private var samplingTask: Task<Void, Never>?

    private var backgroundTask: Task<Void, Never>?

    init() {
        thermal.onScheduledCheck = { [weak self] in self?.learnInBackground() }
        learnInBackground()
    }

    private func learnInBackground() {
        guard !isOpen, !thermal.isSimulating, thermal.level == .nominal else { return }
        backgroundTask?.cancel()
        backgroundTask = Task(priority: .background) { [sampler] in
            await sampler.learnInBackground()
        }
    }

    deinit {
        backgroundTask?.cancel()
        samplingTask?.cancel()
    }

    func setMenuOpen(_ isOpen: Bool) {
        guard self.isOpen != isOpen else { return }
        if isOpen {
            backgroundTask?.cancel()
            session &+= 1
            reading = nil
        }
        self.isOpen = isOpen
        guard isOpen else {
            samplingTask?.cancel()
            samplingTask = nil
            return
        }

        thermal.refreshThermalLevel()
        memoryPressure.refresh()
        samplingTask = Task { [weak self, sampler, session] in
            while !Task.isCancelled {
                guard let reading = await sampler.sample(session: session), !Task.isCancelled,
                      self?.publish(reading) == true else { return }
                do {
                    try await MonitorTimer.sleep(seconds: 2, tolerance: 0.25)
                } catch {
                    return
                }
            }
        }
    }

    private func publish(_ sample: DashboardReading) -> Bool {
        guard isOpen, sample.session == session else { return false }
        thermal.refreshThermalLevel()
        if reading?.session == session {
            reading = sample
        } else {
            // Show the first reading without interrupting the native window transition.
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) { reading = sample }
        }
        return true
    }
}

private struct DashboardReading: Sendable {
    let session: UInt64
    let medianCPUCelsius: Double?
    let memory: SystemMemoryUsage?
    let memoryChange: Double?
    let processorUsage: Double?
    let highProcessorLoad: Double?
    let comparison: ThermalComparison
}

private actor DashboardSampler {
    private lazy var temperatureSensor = CPUTemperatureSensor()
    private var temperatureTrend = TemperatureTrend()
    private var trend = MemoryTrend()
    private lazy var profile = ThermalProfile(hardwareKey: MacHardware.current.profileKey)
    private var processor = ProcessorLoad()
    private var session: UInt64?

    private var intervalProcessor = ProcessorLoad()
    private var lastLearningCheck: TimeInterval?
    private var lastBackgroundUptime: TimeInterval?

    func learnInBackground() async {
        guard let load = await BackgroundLearning.measureLoad(),
              !Task.isCancelled, let temperature = temperatureSensor.sampleCelsius(),
              !Task.isCancelled else {
            if !Task.isCancelled { profile.resetContinuity() }
            return
        }
        let now = ProcessInfo.processInfo.systemUptime
        let interval = intervalProcessor.sampleCPUUsage()
        let elapsed = now - (lastBackgroundUptime ?? now)
        lastBackgroundUptime = now
        profile.learn(temperature: temperature, load: load, gpu: GPUUsage.current(),
                      date: Date(), background: true,
                      intervalLoad: (240...390).contains(elapsed) ? interval : nil)
    }

    func sample(session: UInt64) -> DashboardReading? {
        guard !Task.isCancelled else { return nil }
        if self.session != session {
            profile.resetContinuity()
            lastLearningCheck = nil
            lastBackgroundUptime = nil
            processor = ProcessorLoad()
            temperatureTrend = TemperatureTrend()
            self.session = session
        }

        let cpuCelsius = temperatureSensor.sampleCelsius()
        let memory = SystemMemoryUsage.current()
        let highProcessorLoad = processor.sampleSustainedLoad()
        guard !Task.isCancelled else { return nil }
        let median = temperatureTrend.record(cpuCelsius)
        let now = ProcessInfo.processInfo.systemUptime
        let comparison = profile.compare(celsius: cpuCelsius == nil ? nil : median,
                                         load: processor.usage, now: now)
        if let cpuCelsius, let load = processor.usage {
            profile.checkContinuity(temperature: cpuCelsius, load: load, date: Date())
        }
        if now - (lastLearningCheck ?? -.infinity) >= 10 {
            lastLearningCheck = now
            if let cpuCelsius, let load = processor.usage,
               !ProcessInfo.processInfo.arguments.contains("--simulate-thermal"),
               BackgroundLearning.eligible() {
                profile.learn(temperature: cpuCelsius, load: load, gpu: GPUUsage.current(), date: Date())
            } else {
                profile.pauseLearning()
            }
        }
        return DashboardReading(
            session: session,
            medianCPUCelsius: median, memory: memory,
            memoryChange: trend.record(memory, at: ProcessInfo.processInfo.systemUptime, session: session),
            processorUsage: processor.usage, highProcessorLoad: highProcessorLoad, comparison: comparison
        )
    }
}
