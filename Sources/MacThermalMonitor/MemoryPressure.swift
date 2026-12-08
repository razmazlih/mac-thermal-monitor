import Combine
import Darwin
import Dispatch

enum MemoryPressureLevel {
    case normal, warning, critical, unknown

    fileprivate init?(event: DispatchSource.MemoryPressureEvent) {
        if event.contains(.critical) {
            self = .critical
        } else if event.contains(.warning) {
            self = .warning
        } else if event.contains(.normal) {
            self = .normal
        } else {
            return nil
        }
    }
}

@MainActor
final class MemoryPressureMonitor: ObservableObject {
    @Published private(set) var level: MemoryPressureLevel = .unknown

    private let source = DispatchSource.makeMemoryPressureSource(
        eventMask: [.normal, .warning, .critical], queue: .main
    )

    init() {
        source.setEventHandler { [weak self] in
            guard let self else { return }
            let event = self.source.data
            guard let newLevel = Self.currentLevel() ?? MemoryPressureLevel(event: event) else { return }
            self.update(to: newLevel)
        }
        source.activate()
        refresh()
    }

    deinit {
        source.cancel()
    }

    func refresh() {
        guard let snapshot = Self.currentLevel() else { return }
        update(to: snapshot)
    }

    private static func currentLevel() -> MemoryPressureLevel? {
        // Where available, the kernel snapshot supplies an initial state before
        // Dispatch delivers any transitions and resolves coalesced events.
        var flags: CInt = 0
        var size = MemoryLayout<CInt>.size
        guard sysctlbyname("kern.memorystatus_vm_pressure_level", &flags, &size, nil, 0) == 0,
              size == MemoryLayout<CInt>.size, flags > 0 else { return nil }
        return MemoryPressureLevel(event: .init(rawValue: UInt(flags)))
    }

    private func update(to newLevel: MemoryPressureLevel) {
        guard level != newLevel else { return }
        level = newLevel
    }
}
