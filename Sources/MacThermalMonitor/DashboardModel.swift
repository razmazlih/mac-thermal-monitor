import SwiftUI

@MainActor
final class DashboardModel: ObservableObject {
    let thermal = ThermalMonitor()
    let memoryPressure = MemoryPressureMonitor()
    @Published private(set) var isOpen = false
    @Published private(set) var cpuCelsius: Double?
    @Published private(set) var memory: SystemMemoryUsage?
    @Published private(set) var memoryChange: Double?
    @Published private(set) var highProcessorLoad: Double?

    private let temperatureSensor = CPUTemperatureSensor()
    private var trend = MemoryTrend()
    private var processor = ProcessorLoad()

    private var samplingTask: Task<Void, Never>?

    func setMenuOpen(_ isOpen: Bool) {
        guard self.isOpen != isOpen else { return }
        self.isOpen = isOpen
        guard isOpen else {
            samplingTask?.cancel()
            samplingTask = nil
            processor = ProcessorLoad()
            highProcessorLoad = nil
            return
        }

        thermal.refreshThermalLevel()
        memoryPressure.refresh()
        sampleUsage()
        samplingTask = Task { [weak self] in
            while !Task.isCancelled {
                do {
                    try await MonitorTimer.sleep(seconds: 2, tolerance: 0.25)
                } catch {
                    return
                }
                guard let self, !Task.isCancelled else { return }
                self.sampleUsage()
            }
        }
    }

    private func sampleUsage() {
        cpuCelsius = temperatureSensor.sampleCelsius()
        let sample = SystemMemoryUsage.current()
        memory = sample
        memoryChange = trend.record(sample, at: ProcessInfo.processInfo.systemUptime)
        highProcessorLoad = processor.sampleSustainedLoad()
    }
}
