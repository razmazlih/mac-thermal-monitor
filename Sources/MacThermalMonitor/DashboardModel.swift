import SwiftUI

@MainActor
final class DashboardModel: ObservableObject {
    let thermal = ThermalMonitor()
    let memoryPressure = MemoryPressureMonitor()
    @Published private(set) var isOpen = false
    @Published private var reading: DashboardReading?

    var cpuCelsius: Double? { reading?.session == session ? reading?.cpuCelsius : nil }
    var medianCPUCelsius: Double? { reading?.session == session ? reading?.medianCPUCelsius : nil }
    var memory: SystemMemoryUsage? { reading?.memory }
    var memoryChange: Double? { reading?.memoryChange }
    var highProcessorLoad: Double? {
        guard isOpen, let reading, reading.session == session else { return nil }
        return reading.highProcessorLoad
    }

    private let sampler = DashboardSampler()
    private var session: UInt64 = 0
    private var samplingTask: Task<Void, Never>?

    deinit {
        samplingTask?.cancel()
    }

    func setMenuOpen(_ isOpen: Bool) {
        guard self.isOpen != isOpen else { return }
        if isOpen { session &+= 1 }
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
    let cpuCelsius: Double?
    let medianCPUCelsius: Double?
    let memory: SystemMemoryUsage?
    let memoryChange: Double?
    let highProcessorLoad: Double?
}

private actor DashboardSampler {
    private lazy var temperatureSensor = CPUTemperatureSensor()
    private var temperatureTrend = TemperatureTrend()
    private var trend = MemoryTrend()
    private var processor = ProcessorLoad()
    private var session: UInt64?

    func sample(session: UInt64) -> DashboardReading? {
        guard !Task.isCancelled else { return nil }
        if self.session != session {
            processor = ProcessorLoad()
            temperatureTrend = TemperatureTrend()
            self.session = session
        }

        let cpuCelsius = temperatureSensor.sampleCelsius()
        let memory = SystemMemoryUsage.current()
        let highProcessorLoad = processor.sampleSustainedLoad()
        guard !Task.isCancelled else { return nil }
        return DashboardReading(
            session: session, cpuCelsius: cpuCelsius,
            medianCPUCelsius: temperatureTrend.record(cpuCelsius), memory: memory,
            memoryChange: trend.record(memory, at: ProcessInfo.processInfo.systemUptime),
            highProcessorLoad: highProcessorLoad
        )
    }
}
