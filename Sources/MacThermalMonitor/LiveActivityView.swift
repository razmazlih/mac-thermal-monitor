import SwiftUI

struct LiveActivityView: View {
    let thermal: ThermalLevel
    let recentThermalChange: ThermalMonitor.ChangeDirection?
    let pressure: MemoryPressureLevel
    let memoryChange: Double?
    let highProcessorLoad: Double?

    private struct Event {
        let title: String
        let icon: String
        let color: Color
    }

    private let slate = Color(red: 0.62, green: 0.71, blue: 0.81)
    private let yellow = Color(red: 1, green: 0.75, blue: 0.43)
    private let cyan = Color(red: 0.36, green: 0.89, blue: 1)
    private let green = Color(red: 0.36, green: 0.94, blue: 0.75)

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Label("מה קורה עכשיו", systemImage: "waveform.path")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(slate)
                .accessibilityAddTraits(.isHeader)

            ForEach(Array(events.enumerated()), id: \.offset) { _, event in
                Label {
                    Text(event.title)
                        .font(.system(size: 12, weight: .medium))
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: event.icon)
                        .foregroundStyle(event.color)
                        .frame(width: 15)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .accessibilityIdentifier("liveActivity")
    }

    private var events: [Event] {
        let active = [thermalEvent, pressureEvent, processorEvent, memoryTrendEvent].compactMap { $0 }
        if !active.isEmpty { return Array(active.prefix(2)) }

        if thermal == .unknown || pressure == .unknown {
            return [Event(title: "נתוני העומס זמינים חלקית", icon: "info.circle", color: slate)]
        }
        return [Event(title: "החום ולחץ הזיכרון תקינים כרגע", icon: "checkmark.circle", color: green)]
    }

    private var thermalEvent: Event? {
        switch thermal {
        case .critical:
            Event(title: "חום קריטי · כדאי לצמצם עומס מיד", icon: "thermometer.high", color: .pink)
        case .serious:
            Event(title: "חום גבוה · כדאי לדחות משימות כבדות", icon: "thermometer.high", color: yellow)
        case .fair where recentThermalChange != .down:
            Event(title: recentThermalChange == .up ? "העומס התרמי עלה לדרגה מעט מוגברת" : "העומס התרמי מעט מוגבר",
                  icon: "arrow.up.right", color: yellow)
        case .fair where recentThermalChange == .down, .nominal where recentThermalChange == .down:
            Event(title: "העומס התרמי ירד לאחרונה", icon: "arrow.down.right", color: green)
        case .fair, .nominal, .unknown:
            nil
        }
    }

    private var pressureEvent: Event? {
        switch pressure {
        case .critical:
            Event(title: "לחץ זיכרון קריטי · כדאי לסגור יישומים כבדים", icon: "exclamationmark.circle", color: .pink)
        case .warning:
            Event(title: "macOS מדווחת על לחץ זיכרון מוגבר", icon: "exclamationmark.circle", color: yellow)
        case .normal, .unknown:
            nil
        }
    }

    private var processorEvent: Event? {
        guard let highProcessorLoad else { return nil }
        let percent = highProcessorLoad.formatted(.percent.precision(.fractionLength(0)))
        return Event(title: "עומס מעבד גבוה · \(percent) מהקיבולת הכוללת", icon: "cpu", color: yellow)
    }

    private var memoryTrendEvent: Event? {
        guard let memoryChange else { return nil }
        let gigabytes = abs(memoryChange).formatted(.number.precision(.fractionLength(1)))
        return memoryChange > 0
            ? Event(title: "השימוש ב־RAM עלה ב־\(gigabytes) GB לאחרונה", icon: "arrow.up.right", color: cyan)
            : Event(title: "השימוש ב־RAM ירד ב־\(gigabytes) GB לאחרונה", icon: "arrow.down.right", color: cyan)
    }
}
