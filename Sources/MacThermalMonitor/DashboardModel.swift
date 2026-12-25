import SwiftUI

@MainActor
final class DashboardModel: ObservableObject {
    let thermal = ThermalMonitor()
    let memoryPressure = MemoryPressureMonitor()
    @Published private(set) var isOpen = false
    @Published private(set) var prepared = false
    @Published private var reading: DashboardReading?

    var medianCPUCelsius: Double? { reading?.medianCPUCelsius }
    var comparison: ThermalComparison { reading?.comparison ?? ThermalComparison() }
    var processorUsage: Double? { reading?.processorUsage }
    var memory: SystemMemoryUsage? { reading?.memory }
    var memoryChange: Double? { reading?.memoryChange }
    var gpuUsage: Double? { reading?.gpuUsage }
    var highProcessorLoad: Double? {
        guard isOpen, let reading, reading.session == session else { return nil }
        return reading.highProcessorLoad
    }

    private let sampler: DashboardSampler
    private var session: UInt64 = 0
    private var samplingTask: Task<Void, Never>?

    private var backgroundTask: Task<Void, Never>?

    init(sampler: DashboardSampler = DashboardSampler()) {
        self.sampler = sampler
        thermal.onScheduledCheck = { [weak self] in self?.refreshInBackground() }
        refreshInBackground()
    }

    private func refreshInBackground(scheduled: Bool = true) {
        guard !isOpen else { return }
        backgroundTask?.cancel()
        backgroundTask = Task(priority: .utility) { [weak self, sampler, session] in
            if scheduled {
                let preview = await sampler.preview(session: session)
                guard !Task.isCancelled, self?.isOpen == false, self?.session == session else { return }
                self?.reading = preview
                if self?.prepared == false { self?.prepared = true }
                if self?.thermal.isSimulating == false, self?.thermal.level == .nominal {
                    await sampler.learnInBackground()
                }
            }
            // Keep the gauge warm without sampling CPU/GPU load or training more often.
            while !Task.isCancelled, let previous = self?.reading {
                let update = await sampler.refreshGauge(previous)
                guard !Task.isCancelled, self?.isOpen == false, self?.session == session else { return }
                if let update { self?.reading = update }
                let interval = ProcessInfo.processInfo.isLowPowerModeEnabled ? 10.0 : 2.0
                do { try await MonitorTimer.sleep(seconds: interval, tolerance: interval / 4) }
                catch { return }
            }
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
            // Keep the last measurements visible, never a previous session's alerts.
            reading = reading?.preview(for: session)
        }
        self.isOpen = isOpen
        guard isOpen else {
            samplingTask?.cancel()
            samplingTask = nil
            reading = reading?.preview(for: session)
            refreshInBackground(scheduled: false)
            return
        }

        thermal.refreshThermalLevel()
        memoryPressure.refresh()
        samplingTask = Task { [weak self, sampler, session] in
            var openingLoad = await ProcessorLoad.previewUsage() ?? self?.processorUsage
            var first = true
            while !Task.isCancelled {
                guard let reading = await sampler.sample(session: session, openingLoad: openingLoad), !Task.isCancelled,
                      self?.publish(reading, first: first) == true else { return }
                first = false
                openingLoad = nil
                do {
                    try await MonitorTimer.sleep(seconds: 2, tolerance: 0.25)
                } catch {
                    return
                }
            }
        }
    }

    private func publish(_ sample: DashboardReading, first: Bool) -> Bool {
        guard isOpen, sample.session == session else { return false }
        thermal.refreshThermalLevel()
        if !first {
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

struct DashboardReading: Sendable {
    let session: UInt64
    let medianCPUCelsius: Double?
    let memory: SystemMemoryUsage?
    let memoryChange: Double?
    let processorUsage: Double?
    let highProcessorLoad: Double?
    let gpuUsage: Double?
    let comparison: ThermalComparison

    func preview(for session: UInt64) -> DashboardReading {
        DashboardReading(session: session, medianCPUCelsius: medianCPUCelsius, memory: memory,
                         memoryChange: nil, processorUsage: processorUsage, highProcessorLoad: nil,
                         gpuUsage: gpuUsage, comparison: ThermalComparison(scale: comparison.scale))
    }
}

actor DashboardSampler {
    private let temperature: @Sendable () -> Double?
    private var temperatureTrend = TemperatureTrend()
    private var trend = MemoryTrend()
    private let loadProfile: @Sendable () -> ThermalProfile
    private lazy var profile = loadProfile()
    private var processor = ProcessorLoad()
    private var session: UInt64?

    private var cores = CoreLoad()
    private var intervalCores = CoreLoad()
    private var intervalProcessor = ProcessorLoad()
    private var lastLearningCheck: TimeInterval?
    private var lastBackgroundUptime: TimeInterval?

    init(loadProfile: @escaping @Sendable () -> ThermalProfile = { ThermalProfile(hardwareKey: MacHardware.current.profileKey) },
         temperature: @escaping @Sendable () -> Double? = { CPUTemperatureSensor().sampleCelsius() }) {
        self.temperature = temperature
        self.loadProfile = loadProfile
    }

    func preview(session: UInt64) async -> DashboardReading? {
        let load = await ProcessorLoad.previewUsage()
        guard !Task.isCancelled else { return nil }
        return DashboardReading(session: session, medianCPUCelsius: temperature(),
                                memory: SystemMemoryUsage.current(), memoryChange: nil,
                                processorUsage: load, highProcessorLoad: nil,
                                gpuUsage: GPUUsage.current(), comparison: ThermalComparison(scale: profile.displayScale()))
    }

    func refreshGauge(_ previous: DashboardReading) -> DashboardReading? {
        guard !Task.isCancelled else { return nil }
        let celsius = temperature()
        let scale = profile.displayScale()
        guard previous.medianCPUCelsius != celsius || previous.comparison.scale != scale else { return nil }
        return DashboardReading(session: previous.session, medianCPUCelsius: celsius,
                                memory: previous.memory, memoryChange: nil,
                                processorUsage: previous.processorUsage, highProcessorLoad: nil,
                                gpuUsage: previous.gpuUsage, comparison: ThermalComparison(scale: scale))
    }

    func learnInBackground() async {
        guard let reading = await BackgroundLearning.measureLoad(),
              !Task.isCancelled, let temperature = temperature(),
              !Task.isCancelled else {
            if !Task.isCancelled { profile.resetContinuity() }
            return
        }
        let now = ProcessInfo.processInfo.systemUptime
        let interval = intervalProcessor.sampleCPUUsage()
        let peak = intervalCores.sample()
        let elapsed = now - (lastBackgroundUptime ?? now)
        lastBackgroundUptime = now
        let gpu = GPUUsage.current()
        let idle = Workload.idleSeconds()
        guard let workload = Workload.classify(cpu: reading.cpu, peak: reading.peak, gpu: gpu, idle: idle)
        else { profile.pauseLearning(); return }
        if elapsed > 0 && !workload.matchesInterval(cpu: interval, peak: peak, gpu: gpu,
                                                     idle: idle, elapsed: elapsed) {
            profile.pauseLearning()
            return
        }
        profile.learn(workload: workload, temperature: temperature, load: reading.cpu, gpu: gpu,
                      date: Date(), background: true,
                      intervalLoad: elapsed > 0 ? interval : nil)
    }

    func sample(session: UInt64, openingLoad: Double?) -> DashboardReading? {
        guard !Task.isCancelled else { return nil }
        if self.session != session {
            profile.resetContinuity()
            lastLearningCheck = nil
            lastBackgroundUptime = nil
            processor = ProcessorLoad()
            cores = CoreLoad()
            temperatureTrend = TemperatureTrend()
            self.session = session
        }

        let cpuCelsius = temperature()
        let memory = SystemMemoryUsage.current()
        let highProcessorLoad = processor.sampleSustainedLoad()
        guard !Task.isCancelled else { return nil }
        let median = temperatureTrend.record(cpuCelsius)
        let now = ProcessInfo.processInfo.systemUptime
        let peak = cores.sample()
        let learningCheck = now - (lastLearningCheck ?? -.infinity) >= 10
        if learningCheck { lastLearningCheck = now }
        // Share one live reading between the dashboard and workload classification.
        let gpu = GPUUsage.current()
        let workload = processor.usage.flatMap {
            Workload.classify(cpu: $0, peak: peak, gpu: gpu, idle: Workload.idleSeconds())
        }
        var comparison = profile.compare(workload: workload, celsius: cpuCelsius == nil ? nil : median,
                                         load: processor.usage, now: now)
        if let workload, let cpuCelsius, let load = processor.usage {
            profile.checkContinuity(workload: workload, temperature: cpuCelsius, load: load, date: Date())
            if learningCheck {
                if !ProcessInfo.processInfo.arguments.contains("--simulate-thermal"), BackgroundLearning.eligible() {
                    profile.learn(workload: workload, temperature: cpuCelsius, load: load, gpu: gpu, date: Date())
                    comparison.scale = profile.displayScale()
                } else {
                    profile.pauseLearning()
                }
            }
        }
        return DashboardReading(
            session: session,
            medianCPUCelsius: median, memory: memory,
            memoryChange: trend.record(memory, at: ProcessInfo.processInfo.systemUptime, session: session),
            processorUsage: processor.usage ?? openingLoad, highProcessorLoad: highProcessorLoad,
            gpuUsage: gpu, comparison: comparison
        )
    }
}
