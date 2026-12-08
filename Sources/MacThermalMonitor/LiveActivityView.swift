import SwiftUI

struct LiveActivityView: View {
    let thermal: ThermalLevel
    let recentThermalChange: ThermalMonitor.ChangeDirection?
    let pressure: MemoryPressureLevel
    let memoryChange: Double?
    let highProcessorLoad: Double?
    let palette: DashboardPalette

    private struct Event {
        let title: String
        let icon: String
        let color: Color
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Label("מה קורה עכשיו", systemImage: "waveform.path")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.muted)
                .accessibilityAddTraits(.isHeader)

            VStack(alignment: .leading, spacing: 5) {
                ForEach(Array(events.enumerated()), id: \.offset) { _, event in
                    Label {
                        Text(event.title)
                            .font(.system(size: 12, weight: .medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    } icon: {
                        Image(systemName: event.icon)
                            .foregroundStyle(event.color)
                            .frame(width: 15)
                    }
                    .frame(height: 16, alignment: .leading)
                    .accessibilityElement(children: .combine)
                }
            }
            .frame(height: 37, alignment: .topLeading)
        }
        .accessibilityIdentifier("liveActivity")
    }

    private var events: [Event] {
        let active = [thermalEvent, pressureEvent, processorEvent, memoryTrendEvent].compactMap { $0 }
        if !active.isEmpty { return Array(active.prefix(2)) }

        if thermal == .unknown || pressure == .unknown {
            return [Event(title: "נתוני העומס זמינים חלקית", icon: "info.circle", color: palette.muted)]
        }
        return [Event(title: "לחץ הזיכרון תקין כרגע", icon: "checkmark.circle", color: palette.thermal(.nominal))]
    }

    private var thermalEvent: Event? {
        switch recentThermalChange {
        case .up:
            Event(title: "העומס התרמי עלה לדרגה ״\(thermal.title)״", icon: "arrow.up.right", color: palette.thermal(.fair))
        case .down:
            Event(title: "העומס התרמי ירד לדרגה ״\(thermal.title)״", icon: "arrow.down.right", color: palette.thermal(.nominal))
        case nil:
            nil
        }
    }

    private var pressureEvent: Event? {
        switch pressure {
        case .critical:
            Event(title: "לחץ זיכרון קריטי · כדאי לסגור יישומים כבדים", icon: "exclamationmark.circle", color: palette.thermal(.critical))
        case .warning:
            Event(title: "macOS מדווחת על לחץ זיכרון מוגבר", icon: "exclamationmark.circle", color: palette.thermal(.fair))
        case .normal, .unknown:
            nil
        }
    }

    private var processorEvent: Event? {
        guard let highProcessorLoad else { return nil }
        let percent = highProcessorLoad.formatted(.percent.precision(.fractionLength(0)))
        return Event(title: "עומס מעבד גבוה · \(percent) מהקיבולת הכוללת", icon: "cpu", color: palette.thermal(.fair))
    }

    private var memoryTrendEvent: Event? {
        guard let memoryChange else { return nil }
        let gigabytes = abs(memoryChange).formatted(.number.precision(.fractionLength(1)))
        return memoryChange > 0
            ? Event(title: "השימוש ב־RAM עלה ב־\(gigabytes) GB לאחרונה", icon: "arrow.up.right", color: palette.memoryText)
            : Event(title: "השימוש ב־RAM ירד ב־\(gigabytes) GB לאחרונה", icon: "arrow.down.right", color: palette.memoryText)
    }
}
