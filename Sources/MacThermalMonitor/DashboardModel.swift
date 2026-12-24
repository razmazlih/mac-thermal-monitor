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

    private let sampler = DashboardSampler()
    private var session: UInt64 = 0
    private var samplingTask: Task<Void, Never>?

    private var backgroundTask: Task<Void, Never>?

    init() {
        thermal.onScheduledCheck = { [weak self] in self?.refreshInBackground() }
        refreshInBackground()
    }

    private func refreshInBackground() {
        guard !isOpen else { return }
        backgroundTask?.cancel()
        backgroundTask = Task(priority: .utility) { [weak self, sampler, session] in
            let preview = await sampler.preview(session: session)
            guard !Task.isCancelled, self?.isOpen == false, self?.session == session else { return }
            self?.reading = preview
            if self?.prepared == false { self?.prepared = true }
            if self?.thermal.isSimulating == false, self?.thermal.level == .nominal {
                await sampler.learnInBackground()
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
            return
        }

        thermal.refreshThermalLevel()
        memoryPressure.refresh()
        samplingTask = Task { [weak self, sampler, session] in
            var openingLoad = await ProcessorLoad.previewUsage() ?? self?.processorUsage
            while !Task.isCancelled {
                guard let reading = await sampler.sample(session: session, openingLoad: openingLoad), !Task.isCancelled,
                      self?.publish(reading) == true else { return }
                openingLoad = nil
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

private actor DashboardSampler {
    private lazy var temperatureSensor = CPUTemperatureSensor()
    private var temperatureTrend = TemperatureTrend()
    private var trend = MemoryTrend()
    private lazy var profile = ThermalProfile(hardwareKey: MacHardware.current.profileKey)
    private var processor = ProcessorLoad()
    private var session: UInt64?

    private var cores = CoreLoad()
    private var intervalCores = CoreLoad()
    private var intervalProcessor = ProcessorLoad()
    private var lastLearningCheck: TimeInterval?
    private var lastBackgroundUptime: TimeInterval?

    func preview(session: UInt64) async -> DashboardReading? {
        let load = await ProcessorLoad.previewUsage()
        guard !Task.isCancelled else { return nil }
        return DashboardReading(session: session, medianCPUCelsius: temperatureSensor.sampleCelsius(),
                                memory: SystemMemoryUsage.current(), memoryChange: nil,
                                processorUsage: load, highProcessorLoad: nil,
                                gpuUsage: GPUUsage.current(), comparison: ThermalComparison())
    }

    func learnInBackground() async {
        guard let reading = await BackgroundLearning.measureLoad(),
              !Task.isCancelled, let temperature = temperatureSensor.sampleCelsius(),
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

        let cpuCelsius = temperatureSensor.sampleCelsius()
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
        let comparison = profile.compare(workload: workload, celsius: cpuCelsius == nil ? nil : median,
                                         load: processor.usage, now: now)
        if let workload, let cpuCelsius, let load = processor.usage {
            profile.checkContinuity(workload: workload, temperature: cpuCelsius, load: load, date: Date())
            if learningCheck {
                if !ProcessInfo.processInfo.arguments.contains("--simulate-thermal"), BackgroundLearning.eligible() {
                    profile.learn(workload: workload, temperature: cpuCelsius, load: load, gpu: gpu, date: Date())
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
