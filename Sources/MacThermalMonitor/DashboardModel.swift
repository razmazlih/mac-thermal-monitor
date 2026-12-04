import SwiftUI

@MainActor
final class DashboardModel: ObservableObject {
    let thermal: ThermalMonitor
    let cooling: CoolingMonitor
    @Published private(set) var metrics = SystemMetrics.unavailable
    @Published private(set) var processUsage: [ProcessCPUUsage]?
    @Published private(set) var isMenuOpen = false

    private let sampler = SystemMetricsSampler()
    private var processSampler = ProcessMetricsSampler()
    private var samplingTask: Task<Void, Never>?

    init() {
        let thermal = ThermalMonitor()
        self.thermal = thermal
        cooling = CoolingMonitor(thermal: thermal)
    }

    func setMenuOpen(_ isOpen: Bool) {
        guard isOpen != isMenuOpen else { return }
        isMenuOpen = isOpen
        guard isOpen else {
            samplingTask?.cancel()
            samplingTask = nil
            return
        }

        thermal.refreshThermalLevel()
        thermal.refreshLoginStatus()
        thermal.refreshNotificationStatus()
        sampler.reset()
        processSampler.reset()
        takeSample()
        samplingTask = Task { [weak self] in
            try? await MonitorTimer.sleep(seconds: 1, tolerance: 0)
            while !Task.isCancelled {
                guard let self else { return }
                self.takeSample()
                try? await MonitorTimer.sleep(seconds: 4, tolerance: 0.5)
            }
        }
    }

    private func takeSample() {
        metrics = sampler.sample()
        processUsage = processSampler.sample().map { Array($0.prefix(5)) }
    }
}
