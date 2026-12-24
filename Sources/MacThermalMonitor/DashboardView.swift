import SwiftUI

struct DashboardView: View {
    @ObservedObject var model: DashboardModel
    @ObservedObject var thermal: ThermalMonitor
    @ObservedObject var memoryPressure: MemoryPressureMonitor
    let openSettings: () -> Void

    var body: some View {
        DashboardContent(level: thermal.level, pressure: memoryPressure.level,
                         temperature: model.medianCPUCelsius, comparison: model.comparison,
                         processorUsage: model.processorUsage, memory: model.memory, isOpen: model.isOpen,
                         recentChange: thermal.recentChange, memoryChange: model.memoryChange,
                         highLoad: model.highProcessorLoad,
                         gpuUsage: model.gpuUsage, openSettings: openSettings)
    }
}

struct DashboardContent: View {
    let level: ThermalLevel
    let pressure: MemoryPressureLevel
    let temperature: Double?
    let comparison: ThermalComparison
    let processorUsage: Double?
    let memory: SystemMemoryUsage?
    let isOpen: Bool
    var recentChange: ThermalMonitor.ChangeDirection?
    var memoryChange: Double?
    var highLoad: Double?
    let gpuUsage: Double?
    let openSettings: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    private var palette: DashboardPalette { DashboardPalette(scheme: colorScheme) }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                ThermalAdvice(level: level, tint: palette.thermal(level))
                    .fixedSize()
                Spacer(minLength: 6)
                Text(MacHardware.current.chip.replacingOccurrences(of: "Apple ", with: ""))
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(palette.muted)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(MacHardware.current.chip)
                settings
                    .keyboardShortcut(",", modifiers: .command)
                    .help("הגדרות")
                    .accessibilityLabel("הגדרות")
                    .accessibilityIdentifier("openSettings")
            }
            .padding(.leading, 17)
            .padding(.trailing, 10)
            .padding(.top, 6)
            .frame(height: 44)
            ThermalGauge(medianCelsius: temperature, isOpen: isOpen,
                         palette: palette, comparison: comparison)
            palette.separator.frame(height: 1).padding(.horizontal, 19)
            UsageMetrics(
                cpu: processorUsage, gpu: gpuUsage, memory: memory?.fraction,
                cpuDetails: loadDetails, memoryDetails: capacity,
                isOpen: isOpen, reduceMotion: reduceMotion
            )
            .padding(.horizontal, 19)
            .padding(.top, 11)
            VStack(spacing: 7) {
                if level != .nominal, level != .unknown {
                    Text(level.appleAdvice)
                        .foregroundStyle(palette.thermal(level))
                        .font(.system(size: 12, weight: .semibold))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("currentThermalAdvice")
                }
                if highLoad != nil {
                    Label("מעבד עמוס", systemImage: "speedometer")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.thermal(.serious))
                }
                if comparison.sustained {
                    Label(comparison.caption, systemImage: MonitorSymbol.aboveBaseline.rawValue)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(palette.thermal(.serious))
                        .accessibilityIdentifier("thermalComparison")
                }
                LiveActivityView(thermal: level, recentThermalChange: recentChange,
                                 pressure: pressure, memoryChange: memoryChange,
                                 palette: palette)
            }
            .padding(.top, 7)
            .padding(.horizontal, 19)
        }
        .padding(.bottom, 7)
        .foregroundStyle(palette.ink)
        .frame(width: 306)
        .fixedSize(horizontal: false, vertical: true)
        .background(MonitorGlass(surface: .dashboard))
    }

    private var settings: some View {
        Button(action: openSettings) {
            Image(systemName: "gearshape")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(palette.muted)
                .frame(width: 30, height: 30)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
    }

    private var loadDetails: String {
        comparison.load == nil ? "שימוש נוכחי במעבד" : "ממוצע · " + comparison.caption
    }

    private var capacity: String {
        guard let memory else { return "לא זמין" }
        return "\(gigabytes(memory.usedBytes, precise: true)) מתוך \(gigabytes(memory.totalBytes, precise: false)) GB"
    }

    private func gigabytes(_ bytes: UInt64, precise: Bool) -> String {
        (Double(bytes) / 1_073_741_824)
            .formatted(.number.precision(.fractionLength(precise ? 1...1 : 0...1)))
    }
}
