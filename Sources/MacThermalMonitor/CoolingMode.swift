import Combine
import Foundation

enum CoolingMode: String, CaseIterable, Identifiable {
    case regular
    case cold

    var id: Self { self }

    var title: String {
        switch self {
        case .regular: "רגיל"
        case .cold: "קר"
        }
    }
}

struct CoolingModePolicy {
    private(set) var mode: CoolingMode = .regular
    private(set) var hotSince: TimeInterval?
    private var coolSince: TimeInterval?
    private var heldInRegular = false

    mutating func select(_ mode: CoolingMode, level: ThermalLevel, uptime: TimeInterval) -> TimeInterval? {
        guard mode != self.mode else { return update(level: level, uptime: uptime) }
        self.mode = mode
        heldInRegular = mode == .regular
        hotSince = nil
        coolSince = nil
        return update(level: level, uptime: uptime)
    }

    mutating func update(level: ThermalLevel, uptime: TimeInterval) -> TimeInterval? {
        switch level {
        case .serious, .critical:
            coolSince = nil
            let start = hotSince ?? uptime
            hotSince = start
            guard mode == .regular, !heldInRegular else { return nil }
            let remaining = 30 - (uptime - start)
            if level == .critical || remaining <= 0 {
                mode = .cold
                return nil
            }
            return remaining
        case .nominal, .fair:
            hotSince = nil
            guard mode == .cold || heldInRegular else { return nil }
            let start = coolSince ?? uptime
            coolSince = start
            let remaining = 60 - (uptime - start)
            guard remaining <= 0 else { return remaining }
            mode = .regular
            heldInRegular = false
            coolSince = nil
            return nil
        case .unknown:
            hotSince = nil
            coolSince = nil
            return nil
        }
    }
}

@MainActor
final class CoolingMonitor: ObservableObject {
    @Published private(set) var mode: CoolingMode = .regular
    @Published private(set) var workloads: [String] = []

    private let thermal: ThermalMonitor
    private var policy = CoolingModePolicy()
    private var subscription: AnyCancellable?
    private var transition: Task<Void, Never>?
    private var sampling: Task<Void, Never>?

    init(thermal: ThermalMonitor) {
        self.thermal = thermal
        subscription = thermal.$level.removeDuplicates().sink { [weak self] level in
            self?.update(level)
        }
    }

    deinit {
        transition?.cancel()
        sampling?.cancel()
    }

    func select(_ mode: CoolingMode) {
        update(thermal.currentLevel, selection: mode)
    }

    private func update(_ level: ThermalLevel, selection: CoolingMode? = nil) {
        let uptime = ProcessInfo.processInfo.systemUptime
        let delay = selection.map { policy.select($0, level: level, uptime: uptime) }
            ?? policy.update(level: level, uptime: uptime)
        applyPolicy(nextCheckAfter: delay)
    }

    private func applyPolicy(nextCheckAfter delay: TimeInterval?) {
        transition?.cancel()
        transition = delay.map { delay in
            Task { [weak self] in
                do {
                    try await Task.sleep(for: .seconds(delay), tolerance: .zero)
                } catch {
                    return
                }
                guard let self, !Task.isCancelled else { return }
                self.update(self.thermal.currentLevel)
            }
        }

        guard mode != policy.mode else { return }
        mode = policy.mode
        switch mode {
        case .regular:
            sampling?.cancel()
            sampling = nil
            workloads = []
        case .cold:
            startSampling()
        }
    }

    private func startSampling() {
        sampling = Task { [weak self] in
            let sampler = CoolingWorkloadSampler()
            while !Task.isCancelled {
                guard let thermal = self?.thermal else { return }
                let hotSince = thermal.currentLevel.isHot ? self?.policy.hotSince : nil
                let readings = await sampler.sample(hotSince: hotSince)
                guard !Task.isCancelled else { return }
                self?.showWorkloads(readings)
                do {
                    try await Task.sleep(for: .seconds(5), tolerance: .milliseconds(250))
                } catch {
                    return
                }
            }
        }
    }

    private func showWorkloads(_ readings: [ProcessCPUUsage]) {
        let names = readings.map(\.displayName)
        if workloads != names { workloads = names }
    }
}
