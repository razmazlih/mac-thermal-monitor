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
        let visible = events
        if !visible.isEmpty {
            VStack(alignment: .leading, spacing: 5) {
                ForEach(Array(visible.enumerated()), id: \.offset) { _, event in
                    Label {
                        Text(event.title)
                            .fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        Image(systemName: event.icon)
                            .foregroundStyle(event.color)
                            .frame(width: 15)
                            .accessibilityHidden(true)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .font(.system(size: 12, weight: .medium))
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("liveActivity")
        }
    }

    private var events: [Event] {
        let active = [pressureEvent, thermalEvent, processorEvent, memoryTrendEvent].compactMap { $0 }
        if !active.isEmpty { return Array(active.prefix(2)) }

        if thermal == .unknown || pressure == .unknown {
            return [Event(title: "נתוני העומס זמינים חלקית", icon: "info.circle", color: palette.muted)]
        }
        return []
    }

    private var thermalEvent: Event? {
        switch recentThermalChange {
        case .up:
            Event(title: "העומס התרמי עלה · \(thermal.title)", icon: "arrow.up.right", color: palette.thermal(thermal))
        case .down:
            Event(title: "העומס התרמי ירד · \(thermal.title)", icon: "arrow.down.right", color: palette.thermal(thermal))
        case nil:
            nil
        }
    }

    private var pressureEvent: Event? {
        switch pressure {
        case .critical:
            Event(title: "לחץ זיכרון קריטי · כדאי לסגור יישומים כבדים", icon: "exclamationmark.circle", color: palette.thermal(.critical))
        case .warning:
            Event(title: "לחץ זיכרון מוגבר", icon: "exclamationmark.circle", color: palette.thermal(.fair))
        case .normal, .unknown:
            nil
        }
    }

    private var processorEvent: Event? {
        guard let highProcessorLoad else { return nil }
        let percent = highProcessorLoad.formatted(.percent.precision(.fractionLength(0)))
        return Event(title: "עומס מעבד גבוה · \(percent)", icon: "cpu", color: palette.thermal(.fair))
    }

    private var memoryTrendEvent: Event? {
        guard let memoryChange else { return nil }
        let gigabytes = abs(memoryChange).formatted(.number.precision(.fractionLength(1)))
        return memoryChange > 0
            ? Event(title: "השימוש בזיכרון עלה ב־\(gigabytes) GB", icon: "arrow.up.right", color: palette.memoryText)
            : Event(title: "השימוש בזיכרון ירד ב־\(gigabytes) GB", icon: "arrow.down.right", color: palette.memoryText)
    }
}
