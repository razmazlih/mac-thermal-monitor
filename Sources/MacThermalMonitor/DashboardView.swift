import AppKit
import SwiftUI

struct DashboardView: View {
    @ObservedObject var model: DashboardModel
    @ObservedObject var thermal: ThermalMonitor
    @ObservedObject var memoryPressure: MemoryPressureMonitor
    let openSettings: () -> Void

    var body: some View {
        DashboardContent(level: thermal.level, pressure: memoryPressure.level,
                         temperature: model.medianCPUCelsius, comparison: model.comparison,
                         memory: model.memory, isOpen: model.isOpen,
                         recentChange: thermal.recentChange, memoryChange: model.memoryChange,
                         highLoad: model.highProcessorLoad, openSettings: openSettings)
    }
}

struct DashboardContent: View {
    let level: ThermalLevel
    let pressure: MemoryPressureLevel
    let temperature: Double?
    let comparison: ThermalComparison
    let memory: SystemMemoryUsage?
    let isOpen: Bool
    var recentChange: ThermalMonitor.ChangeDirection?
    var memoryChange: Double?
    var highLoad: Double?
    let openSettings: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    private var palette: DashboardPalette { DashboardPalette(scheme: colorScheme) }

    var body: some View {
        VStack(spacing: 10) {
            header
            HStack(spacing: 10) {
                card {
                    metricTitle("חום המעבד", icon: "thermometer.medium")
                    ThermalGauge(medianCelsius: temperature, isOpen: isOpen,
                                 palette: palette, comparison: comparison)
                }
                card {
                    metricTitle("זיכרון", icon: "memorychip")
                    MemoryGauge(memory: memory, palette: palette)
                }
            }
            if level != .nominal {
                Text(level.appleAdvice)
                    .foregroundStyle(palette.thermal(level))
                    .font(.system(size: 12, weight: .semibold))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("currentThermalAdvice")
            }
            HStack(spacing: 6) {
                Image(systemName: "cpu")
                Text(comparison.caption)
                    .lineLimit(1).minimumScaleFactor(0.85)
                    .accessibilityIdentifier("thermalComparison")
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(comparison.sustained ? palette.thermal(.serious) : palette.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 5)
            LiveActivityView(thermal: level, recentThermalChange: recentChange,
                             pressure: pressure, memoryChange: memoryChange,
                             highProcessorLoad: highLoad, palette: palette)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 5)
        }
        .padding(12)
        .frame(width: 386)
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(palette.ink)
        .background {
            LinearGradient(
                colors: [palette.surfaceTop, palette.surfaceBottom],
                startPoint: .topTrailing, endPoint: .bottomLeading
            )
        }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                ThermalAdvice(level: level, tint: palette.thermal(level))
                Text(MacHardware.current.chip)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(palette.muted)
                    .lineLimit(1)
            }
            Spacer()
            Button { NSApp.terminate(nil) } label: {
                Image(systemName: "power").frame(width: 30, height: 34)
            }
            .buttonStyle(.plain)
            .foregroundStyle(palette.muted)
            .help("יציאה")
            .accessibilityLabel("יציאה")
            .accessibilityIdentifier("quitMonitor")
            Button(action: openSettings) {
                Image(systemName: "gearshape")
                    .font(.system(size: 14, weight: .medium))
                    .frame(width: 36, height: 34)
                    .background(palette.controlFill, in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(palette.cardEdge))
            }
            .buttonStyle(.plain)
            .keyboardShortcut(",", modifiers: .command)
            .help("הגדרות")
            .accessibilityLabel("הגדרות")
            .accessibilityIdentifier("openSettings")
        }
        .padding(.horizontal, 3)
        .padding(.bottom, 2)
    }

    private func metricTitle(_ title: String, icon: String) -> some View {
        Label(title, systemImage: icon)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(palette.muted)
            .accessibilityAddTraits(.isHeader)
    }

    private func card<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 5, content: content)
            .padding(16)
            .frame(maxWidth: .infinity)
            .background {
                RoundedRectangle(cornerRadius: 17)
                    .fill(LinearGradient(colors: [palette.cardSheen, palette.card], startPoint: .topTrailing,
                                         endPoint: .bottomLeading))
                    .background(palette.card, in: RoundedRectangle(cornerRadius: 17))
            }
            .overlay(RoundedRectangle(cornerRadius: 17).strokeBorder(palette.cardEdge).allowsHitTesting(false))
    }
}

private struct MemoryGauge: View {
    let memory: SystemMemoryUsage?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let palette: DashboardPalette

    var body: some View {
        VStack(spacing: 9) {
            Text(memory.map { $0.fraction.formatted(.percent.precision(.fractionLength(0))) } ?? "—")
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .monospacedDigit()
                .environment(\.layoutDirection, .leftToRight)
                .foregroundStyle(palette.memoryText)
                .frame(height: 42)
                .accessibilityIdentifier("memoryUsedPercent")

            GeometryReader { proxy in
                Capsule().fill(palette.rule.opacity(0.13))
                    .overlay(alignment: .leading) {
                        if let memory, memory.fraction > 0 {
                            Capsule()
                                .fill(LinearGradient(colors: [palette.memoryLeading, palette.memoryTrailing],
                                                     startPoint: .leading, endPoint: .trailing))
                                .frame(width: proxy.size.width * memory.fraction)
                        }
                    }
            }
            .frame(height: 7)
            .environment(\.layoutDirection, .leftToRight)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: memory?.fraction)
            .accessibilityHidden(true)

            Group {
                if let memory {
                    Text("\(gigabytes(memory.usedBytes, precise: true)) / \(gigabytes(memory.totalBytes, precise: false)) GB")
                        .environment(\.layoutDirection, .leftToRight)
                } else {
                    Text("לא זמין")
                }
            }
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(palette.muted)
            .lineLimit(1).minimumScaleFactor(0.8)
            .frame(height: 23)
            .accessibilityIdentifier("memoryUsedCapacity")
        }
    }

    private func gigabytes(_ bytes: UInt64, precise: Bool) -> String {
        (Double(bytes) / 1_073_741_824)
            .formatted(.number.precision(.fractionLength(precise ? 1...1 : 0...1)))
    }
}
