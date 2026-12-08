import AppKit
import SwiftUI

struct DashboardView: View {
    @ObservedObject var model: DashboardModel
    @ObservedObject var thermal: ThermalMonitor
    @ObservedObject var memoryPressure: MemoryPressureMonitor
    let openSettings: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let ink = Color(red: 0.94, green: 0.97, blue: 1)
    private let muted = Color(red: 0.62, green: 0.71, blue: 0.81)

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            card {
                metricTitle("חום המחשב", icon: "thermometer.medium")
                ThermalGauge(level: thermal.level, celsius: model.cpuCelsius, isOpen: model.isOpen)
            }
            .panelEntrance(open: model.isOpen, reduceMotion: reduceMotion, delay: 0)
            card {
                metricTitle("שימוש בזיכרון", icon: "memorychip")
                MemoryGauge(memory: model.memory)
            }
            .panelEntrance(open: model.isOpen, reduceMotion: reduceMotion, delay: 0.035)
            card {
                LiveActivityView(thermal: thermal.level, recentThermalChange: thermal.recentChange,
                                 pressure: memoryPressure.level, memoryChange: model.memoryChange,
                                 highProcessorLoad: model.highProcessorLoad)
            }
            .panelEntrance(open: model.isOpen, reduceMotion: reduceMotion, delay: 0.07)
            HStack {
                Spacer()
                Button("יציאה") { NSApp.terminate(nil) }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(muted)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .accessibilityIdentifier("quitMonitor")
            }
        }
        .padding(16)
        .frame(width: 386)
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(ink)
        .background {
            LinearGradient(
                colors: [Color(red: 0.075, green: 0.105, blue: 0.16), Color(red: 0.037, green: 0.05, blue: 0.083)],
                startPoint: .topTrailing, endPoint: .bottomLeading
            )
        }
        .environment(\.colorScheme, .dark)
        .background(MenuVisibility(onChange: model.setMenuOpen))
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
                    .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.white.opacity(0.1)))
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
            .foregroundStyle(muted)
            .accessibilityAddTraits(.isHeader)
    }

    private func card<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8, content: content)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.white.opacity(0.053), in: RoundedRectangle(cornerRadius: 17))
            .overlay(RoundedRectangle(cornerRadius: 17).strokeBorder(.white.opacity(0.10)).allowsHitTesting(false))
    }
}

private extension View {
    func panelEntrance(open: Bool, reduceMotion: Bool, delay: Double) -> some View {
        opacity(open || reduceMotion ? 1 : 0.88)
            .offset(y: open || reduceMotion ? 0 : 4)
            .animation(open && !reduceMotion ? .easeOut(duration: 0.25).delay(delay) : nil, value: open)
    }
}

private struct MemoryGauge: View {
    let memory: SystemMemoryUsage?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let cyan = Color(red: 0.36, green: 0.89, blue: 1)
    private let muted = Color(red: 0.62, green: 0.71, blue: 0.81)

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
                .foregroundStyle(cyan)
                .accessibilityIdentifier("memoryUsedPercent")

                Spacer()
                if let memory {
                    Text("\(gigabytes(memory.usedBytes, precise: true)) מתוך \(gigabytes(memory.totalBytes, precise: false)) GB")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(muted)
                        .monospacedDigit()
                        .accessibilityIdentifier("memoryUsedCapacity")
                }
            }

            GeometryReader { proxy in
                Capsule().fill(.white.opacity(0.10))
                    .overlay(alignment: .leading) {
                        if let memory, memory.fraction > 0 {
                            Capsule()
                                .fill(LinearGradient(colors: [cyan, Color(red: 0.34, green: 0.57, blue: 1)],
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
