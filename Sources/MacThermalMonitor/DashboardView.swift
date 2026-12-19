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
                         highLoad: model.highProcessorLoad, openSettings: openSettings)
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
    let openSettings: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    private var palette: DashboardPalette { DashboardPalette(scheme: colorScheme) }

    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                ThermalAdvice(level: level, tint: palette.thermal(level))
                    .fixedSize()
                Spacer(minLength: 6)
                Text(MacHardware.current.chip.replacingOccurrences(of: "Apple ", with: ""))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(MacHardware.current.chip)
                settings
                    .keyboardShortcut(",", modifiers: .command)
                    .help("הגדרות")
                    .accessibilityLabel("הגדרות")
                    .accessibilityIdentifier("openSettings")
            }
            ThermalGauge(medianCelsius: temperature, isOpen: isOpen,
                         palette: palette, comparison: comparison)
                .padding(.horizontal, 6)
                .padding(.bottom, 7)
            if level != .nominal, level != .unknown {
                Text(level.appleAdvice)
                    .foregroundStyle(palette.thermal(level))
                    .font(.system(size: 12, weight: .semibold))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("currentThermalAdvice")
            }
            usageRow(highLoad == nil ? "עומס מעבד" : "מעבד עמוס",
                     icon: highLoad == nil ? .processor : .processorBusy, fraction: processorUsage,
                     color: highLoad == nil ? .indigo : palette.thermal(.serious), identifier: "processorLoad")
                .help(loadDetails)
                .accessibilityHint(loadDetails)
            usageRow("זיכרון", icon: .memory, fraction: memory?.fraction,
                     color: .blue, identifier: "memoryUsedPercent")
                .help(capacity)
                .accessibilityHint(capacity)
            if let summary {
                Label(summary, systemImage: (comparison.sustained ? MonitorSymbol.aboveBaseline : .baseline).rawValue)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(comparison.sustained ? palette.thermal(.serious) : palette.muted)
                    .accessibilityIdentifier("thermalComparison")
            }
            LiveActivityView(thermal: level, recentThermalChange: recentChange,
                             pressure: pressure, memoryChange: memoryChange,
                             palette: palette)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 14)
        .frame(width: 306)
        .fixedSize(horizontal: false, vertical: true)
        .background {
            if opaque {
                palette.surfaceTop
            } else {
                Rectangle().fill(.regularMaterial)
                if let band = comparison.scale.band(for: temperature) {
                    // Glow grows with how hot the machine is, so the surface itself
                    // reads the temperature. Intensity is static per reading — no loop,
                    // so the menu-bar footprint stays flat and reduceMotion is respected.
                    let heat = temperature.flatMap(TemperatureScale.fraction(for:)) ?? 0
                    RadialGradient(colors: [palette.arc(band).opacity(0.12 + 0.16 * heat), .clear],
                                   center: UnitPoint(x: 0.5, y: 0.30),
                                   startRadius: 6, endRadius: 150)
                }
            }
        }
    }

    @ViewBuilder
    private var settings: some View {
        let button = Button(action: openSettings) {
            Image(systemName: "gearshape")
                .font(.system(size: 15, weight: .medium))
                .frame(width: 30, height: 30)
                .contentShape(Circle())
        }
        #if compiler(>=6.2)
        if #available(macOS 26, *), !opaque {
            button.buttonStyle(.glass).buttonBorderShape(.circle)
        } else {
            button.buttonStyle(.plain).background(.secondary.opacity(0.12), in: Circle())
        }
        #else
        button.buttonStyle(.plain).background(.secondary.opacity(0.12), in: Circle())
        #endif
    }

    private func usageRow(_ title: String, icon: MonitorSymbol, fraction: Double?,
                          color: Color, identifier: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon.rawValue)
                .frame(width: 18)
                .foregroundStyle(color)
                .accessibilityHidden(true)
            Text(title)
                .frame(width: 68, alignment: .leading)
            Group {
                if let fraction {
                    MetricNumber(animatableData: fraction) { value in
                        Text(value.formatted(.percent.precision(.fractionLength(0))))
                    }
                    .animation(MetricNumber.motion(isOpen: isOpen, reduceMotion: reduceMotion), value: fraction)
                    .accessibilityLabel(fraction.formatted(.percent.precision(.fractionLength(0))))
                } else {
                    Text("—")
                }
            }
                .monospacedDigit()
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .frame(width: 46, alignment: .leading)
                .accessibilityIdentifier(identifier)
            Capsule().fill(.secondary.opacity(0.16))
                .overlay {
                    if let fraction {
                        UsageFill(animatableData: fraction)
                            .fill(LinearGradient(colors: [color, color.opacity(0.72)],
                                                 startPoint: .leading, endPoint: .trailing))
                            .animation(MetricNumber.motion(isOpen: isOpen, reduceMotion: reduceMotion), value: fraction)
                            .id(isOpen)
                    }
                }
                .frame(height: 7)
                .environment(\.layoutDirection, .leftToRight)
                .transaction { $0.animation = nil }
                .accessibilityHidden(true)
        }
        .font(.system(size: 13, weight: .medium))
        .accessibilityElement(children: .combine)
    }

    private var summary: String? {
        if comparison.sustained { return comparison.caption }
        guard let reference = comparison.reference else { return nil }
        return "בדרך כלל \(Int(reference.rounded()))° בעומס דומה"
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
