import AppKit
import SwiftUI

struct DashboardView: View {
    @ObservedObject var model: DashboardModel
    @ObservedObject var thermal: ThermalMonitor
    @ObservedObject var memoryPressure: MemoryPressureMonitor
    let openSettings: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    private var palette: DashboardPalette { DashboardPalette(scheme: colorScheme) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            card {
                HStack {
                    metricTitle("טמפרטורת המעבד", icon: "thermometer.medium").layoutPriority(1)
                    Spacer()
                    Text(MacHardware.current.chip)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(palette.muted)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                ThermalGauge(level: thermal.level, medianCelsius: model.medianCPUCelsius,
                             isOpen: model.isOpen, palette: palette, comparison: model.comparison)
            }
            card {
                metricTitle("שימוש בזיכרון", icon: "memorychip")
                MemoryGauge(memory: model.memory, palette: palette)
            }
            card {
                LiveActivityView(thermal: thermal.level, recentThermalChange: thermal.recentChange,
                                 pressure: memoryPressure.level, memoryChange: model.memoryChange,
                                 highProcessorLoad: model.highProcessorLoad, palette: palette)
            }
            HStack {
                Spacer()
                Button("יציאה") { NSApp.terminate(nil) }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(palette.muted)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .accessibilityIdentifier("quitMonitor")
            }
        }
        .padding(16)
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
            Text("מצב המק")
                .font(.system(size: 23, weight: .bold))
                .accessibilityAddTraits(.isHeader)
            Spacer()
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
        VStack(alignment: .leading, spacing: 8, content: content)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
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
        VStack(spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Group {
                    if let memory {
                        Text(memory.fraction.formatted(.percent.precision(.fractionLength(0))))
                            .font(.system(size: 32, weight: .bold, design: .rounded))
                    } else {
                        Text("לא זמין").font(.system(size: 23, weight: .semibold))
                    }
                }
                .monospacedDigit()
                .environment(\.layoutDirection, .leftToRight)
                .foregroundStyle(palette.memoryText)
                .accessibilityIdentifier("memoryUsedPercent")

                Spacer()
                if let memory {
                    Text("\(gigabytes(memory.usedBytes, precise: true)) מתוך \(gigabytes(memory.totalBytes, precise: false)) GB")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(palette.muted)
                        .monospacedDigit()
                        .accessibilityIdentifier("memoryUsedCapacity")
                }
            }

            .frame(height: 39, alignment: .center)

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
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: memory?.fraction)
            .accessibilityHidden(true)
        }
    }

    private func gigabytes(_ bytes: UInt64, precise: Bool) -> String {
        (Double(bytes) / 1_073_741_824)
            .formatted(.number.precision(.fractionLength(precise ? 1...1 : 0...1)))
    }
}
