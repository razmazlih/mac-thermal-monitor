import Combine
import Foundation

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
            var checkLearning = scheduled && self?.thermal.isSimulating == false && self?.thermal.level == .nominal
            while !Task.isCancelled {
                let preview = await sampler.preview(session: session, previous: self?.reading)
                guard !Task.isCancelled, self?.isOpen == false, self?.session == session else { return }
                if let preview {
                    self?.reading = preview
                    if self?.prepared == false { self?.prepared = true }
                }
                // The scheduled learning check already waits for a CPU interval.
                if checkLearning {
                    checkLearning = false
                    await sampler.learnInBackground()
                    continue
                }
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
            await sampler.beginSession(session)
            // Let the prepared frame settle while the first CPU counters accumulate.
            var delay = 0.2
            while !Task.isCancelled {
                do {
                    try await MonitorTimer.sleep(seconds: delay, tolerance: delay / 10)
                } catch {
                    return
                }
                guard let sample = await sampler.sample(session: session, previous: self?.reading), !Task.isCancelled,
                      self?.isOpen == true, self?.session == session else { return }
                self?.thermal.refreshThermalLevel()
                self?.reading = sample
                delay = ProcessInfo.processInfo.isLowPowerModeEnabled ? 1 : 0.5
            }
        }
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
    private let gpuUsage: @Sendable () -> Double?
    private var temperatureTrend = TemperatureTrend()
    private var trend = MemoryTrend()
    private let loadProfile: @Sendable () -> ThermalProfile
    private lazy var profile = loadProfile()
    private var processor = ProcessorLoad()
    private var previewProcessor = ProcessorLoad()
    private var session: UInt64?

    private var displayCores = CoreLoad()
    private var lastAnalysis: TimeInterval = 0
    private var analysisTemperature = TemperatureTrend()
    private var cores = CoreLoad()
    private var intervalCores = CoreLoad()
    private var intervalProcessor = ProcessorLoad()
    private var lastLearningCheck: TimeInterval?
    private var lastBackgroundUptime: TimeInterval?

    init(loadProfile: @escaping @Sendable () -> ThermalProfile = { ThermalProfile(hardwareKey: MacHardware.current.profileKey) },
         temperature: @escaping @Sendable () -> Double? = { CPUTemperatureSensor().sampleCelsius() },
         gpuUsage: @escaping @Sendable () -> Double? = { GPUUsage.current() }) {
        self.temperature = temperature
        self.gpuUsage = gpuUsage
        self.loadProfile = loadProfile
    }

    func preview(session: UInt64, previous: DashboardReading?) async -> DashboardReading? {
        guard !Task.isCancelled else { return nil }
        let load: Double?
        if let previous {
            // The first counter read after closing only sets a baseline.
            load = previewProcessor.sampleCPUUsage() ?? previous.processorUsage
        } else {
            load = await ProcessorLoad.previewUsage()
            guard !Task.isCancelled else { return nil }
            _ = previewProcessor.sampleCPUUsage()
        }
        let celsius = temperature()
        let memory = SystemMemoryUsage.current()
        let gpu = gpuUsage()
        let scale = profile.displayScale()
        if let previous, previous.medianCPUCelsius == celsius, previous.comparison.scale == scale,
           previous.processorUsage == load, previous.memory == memory, previous.gpuUsage == gpu { return nil }
        return DashboardReading(session: session, medianCPUCelsius: celsius, memory: memory,
                                memoryChange: nil, processorUsage: load, highProcessorLoad: nil,
                                gpuUsage: gpu, comparison: ThermalComparison(scale: scale))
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
        let peak = intervalCores.sample()?.peak
        let elapsed = now - (lastBackgroundUptime ?? now)
        lastBackgroundUptime = now
        let gpu = gpuUsage()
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

    func beginSession(_ session: UInt64) {
        guard !Task.isCancelled else { return }
        profile.resetContinuity()
        lastLearningCheck = nil
        lastBackgroundUptime = nil
        previewProcessor = ProcessorLoad()
        processor = ProcessorLoad()
        cores = CoreLoad()
        temperatureTrend = TemperatureTrend()
        analysisTemperature = TemperatureTrend()
        self.session = session
        _ = processor.sampleCPUUsage()
        _ = cores.sample()
        displayCores = cores
        lastAnalysis = ProcessInfo.processInfo.systemUptime
        _ = trend.record(SystemMemoryUsage.current(), at: lastAnalysis, session: session)
    }

    func sample(session: UInt64, previous: DashboardReading?) -> DashboardReading? {
        guard !Task.isCancelled, self.session == session else { return nil }
        let cpuCelsius = temperature()
        let memory = SystemMemoryUsage.current()
        let gpu = gpuUsage()
        // Global Mach counters can repeat on short intervals. Sum the fresh per-core ticks instead.
        let usage = displayCores.sample()?.usage
        let median = temperatureTrend.record(cpuCelsius)
        let now = ProcessInfo.processInfo.systemUptime
        if now - lastAnalysis < 2 {
            let recent = previous?.session == session ? previous : nil
            return DashboardReading(
                session: session, medianCPUCelsius: median, memory: memory, memoryChange: recent?.memoryChange,
                processorUsage: usage ?? recent?.processorUsage, highProcessorLoad: recent?.highProcessorLoad,
                gpuUsage: gpu, comparison: recent?.comparison ?? ThermalComparison(scale: profile.displayScale())
            )
        }

        // Sustained load, comparison and learning use independent, full-length windows.
        lastAnalysis = now
        let highProcessorLoad = processor.sampleSustainedLoad()
        guard !Task.isCancelled else { return nil }
        let analysisMedian = analysisTemperature.record(cpuCelsius)
        let peak = cores.sample()?.peak
        let learningCheck = now - (lastLearningCheck ?? -.infinity) >= 10
        if learningCheck { lastLearningCheck = now }
        let workload = processor.usage.flatMap {
            Workload.classify(cpu: $0, peak: peak, gpu: gpu, idle: Workload.idleSeconds())
        }
        var comparison = profile.compare(workload: workload, celsius: cpuCelsius == nil ? nil : analysisMedian,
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
            memoryChange: trend.record(memory, at: now, session: session),
            processorUsage: usage ?? processor.usage, highProcessorLoad: highProcessorLoad,
            gpuUsage: gpu, comparison: comparison
        )
    }
}
