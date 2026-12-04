import AppKit
import SwiftUI

struct DashboardView: View {
    @ObservedObject var model: DashboardModel
    @ObservedObject var thermal: ThermalMonitor
    @ObservedObject var cooling: CoolingMonitor
    let openSettings: () -> Void

    private static let scale: [ThermalLevel] = [.nominal, .fair, .serious, .critical]
    private static let elapsedFormatter: DateComponentsFormatter = {
        let formatter = DateComponentsFormatter()
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "he_IL")
        formatter.calendar = calendar
        formatter.allowedUnits = [.hour, .minute, .second]
        formatter.unitsStyle = .abbreviated
        formatter.maximumUnitCount = 2
        formatter.zeroFormattingBehavior = .dropAll
        return formatter
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            header
            thermalCard
            coolingControls
            resources
            processes
            footer
        }
        .padding(14)
        .frame(width: 388)
        .fixedSize(horizontal: false, vertical: true)
        .background(MenuVisibility(onChange: model.setMenuOpen))
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text("מצב המק")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Button(action: openSettings) {
                Label("הגדרות", systemImage: "gearshape")
            }
            .buttonStyle(.borderless)
            .keyboardShortcut(",", modifiers: .command)
            .accessibilityIdentifier("openSettings")
        }
        .padding(.horizontal, 2)
    }

    private var thermalCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 9) {
                Image(systemName: thermal.level.symbolName)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(thermal.level.color)
                    .frame(width: 38, height: 38)
                    .background(thermal.level.color.opacity(0.13), in: RoundedRectangle(cornerRadius: 10))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text("מצב חום לפי macOS").font(.caption).foregroundStyle(.secondary)
                    Text(thermal.level.title).font(.title2.weight(.semibold))
                        .accessibilityIdentifier("thermalState")
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    Text("זמן במצב הזה").font(.caption).foregroundStyle(.secondary)
                    if model.isMenuOpen {
                        TimelineView(.periodic(from: .now, by: 1)) { _ in timeInState }
                    } else {
                        timeInState
                    }
                }
            }

            HStack(spacing: 4) {
                ForEach(Self.scale, id: \.self) { level in
                    let isCurrent = level == thermal.level
                    HStack(spacing: 4) {
                        Image(systemName: level.symbolName)
                            .foregroundStyle(level.color)
                        Text(level.title).lineLimit(1)
                    }
                    .font(.caption.weight(isCurrent ? .semibold : .regular))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(level.color.opacity(isCurrent ? 0.2 : 0.07),
                                in: RoundedRectangle(cornerRadius: 6))
                    .overlay {
                        if isCurrent {
                            RoundedRectangle(cornerRadius: 6).strokeBorder(level.color.opacity(0.8))
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(isCurrent ? "\(level.title), המצב הנוכחי" : level.title)
                }
            }

            thermalAdviceText
                .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .padding(11)
        .background(.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 12))
    }

    private var timeInState: some View {
        Text(elapsedInLevelText)
            .font(.callout.weight(.semibold))
            .monospacedDigit()
            .accessibilityIdentifier("thermalDuration")
    }

    private var elapsedInLevelText: String {
        let elapsed = thermal.elapsedInLevel
        if #available(macOS 13, *) {
            return Duration.seconds(elapsed).formatted(.units(
                allowed: [.hours, .minutes, .seconds], width: .abbreviated, maximumUnitCount: 2
            ).locale(Locale(identifier: "he_IL")))
        }
        let resolution: TimeInterval = elapsed < 3_600 ? 1 : 60
        return Self.elapsedFormatter.string(from: floor(elapsed / resolution) * resolution) ?? "0 שנ׳"
    }

    @ViewBuilder
    private var thermalAdviceText: some View {
        let advice = Text(thermalAdvice).font(.callout)
        if #available(macOS 13, *) {
            advice.lineLimit(2, reservesSpace: true)
        } else {
            advice.lineLimit(2)
        }
    }

    private var thermalAdvice: String {
        switch thermal.level {
        case .nominal, .fair: "סף הפחתת העומס מתחיל במצב ״גבוה״."
        case .serious: "הגעת לסף הפחתת עומס. כדאי לדחות פעולות כבדות."
        case .critical: "צמצמו עומס עכשיו כדי לאפשר ל־Mac להתקרר."
        case .unknown: "מצב החום אינו זמין כרגע."
        }
    }

    private var coolingControls: some View {
        VStack(alignment: .leading, spacing: 5) {
            Picker("מצב קירור", selection: Binding(get: { cooling.mode }, set: cooling.select)) {
                ForEach(CoolingMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .accessibilityIdentifier("coolingMode")

            if cooling.mode == .cold {
                Text("מצב קר מציג המלצות. כדאי להשהות או לסגור עבודה כבדה.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if !cooling.workloads.isEmpty {
                    Text("עומס מעבד מתמשך: \(cooling.workloads.joined(separator: " · "))")
                        .font(.caption.weight(.medium))
                        .lineLimit(2)
                        .accessibilityIdentifier("coolingWorkloads")
                }
            }
        }
        .padding(.horizontal, 2)
    }

    private var resources: some View {
        HStack(spacing: 6) {
            resource("עומס מעבד", symbol: "cpu", value: model.metrics.cpuUsage.map {
                $0.formatted(.percent.precision(.fractionLength(0)))
            } ?? "ממתין לדגימה")
            resource("לחץ זיכרון", symbol: "memorychip", value: memoryPressure)
            resource("מקור חשמל", symbol: "powerplug", value: powerSource)
        }
    }

    private var processes: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text("תהליכים מובילים במעבד")
                    .font(.callout.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Text("100% = ליבה אחת")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("מאה אחוז שווים לליבה אחת")
            }

            Group {
                if let usage = model.processUsage, !usage.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(usage) { process in
                            HStack(spacing: 8) {
                                Text(verbatim: process.displayName).lineLimit(1)
                                Spacer()
                                Text(process.cpuUsage.formatted(.percent.precision(.fractionLength(1))))
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            }
                            .frame(height: 19)
                            .accessibilityElement(children: .combine)
                        }
                    }
                    .frame(maxWidth: .infinity)
                } else {
                    Text(model.processUsage == nil ? "ממתין למדידת תהליכים…" : "לא נמדדה פעילות בתהליכים זמינים.")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
            }
            .font(.callout)
            .frame(height: 95, alignment: model.processUsage?.isEmpty == false ? .top : .center)
        }
        .padding(.horizontal, 2)
    }

    private var footer: some View {
        VStack(spacing: 7) {
            Divider()
            HStack(spacing: 8) {
                if !thermal.notificationsEnabled && !thermal.isSimulating {
                    Button { thermal.notificationsEnabled = true } label: {
                        Label("הפעלת התראות", systemImage: "bell")
                    }
                    .buttonStyle(.borderless)
                } else {
                    Label(thermal.notificationAuthorized ? "התראות פעילות" :
                            thermal.notificationError == nil ? "התראות חום" : "יש לבדוק הרשאת התראות",
                          systemImage: thermal.notificationAuthorized ? "bell.badge" : "bell")
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Text("בדיקת חום \(thermal.updatedAt.formatted(.dateTime.hour().minute().second()))")
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .accessibilityIdentifier("thermalLastChecked")
                Button("יציאה") { NSApp.terminate(nil) }
                    .buttonStyle(.borderless)
            }
            .font(.caption)
            .frame(height: 18)
        }
    }

    private func resource(_ title: String, symbol: String, value: String) -> some View {
        VStack(spacing: 4) {
            Label(title, systemImage: symbol)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value).font(.caption.weight(.semibold)).monospacedDigit().lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .combine)
    }

    private var memoryPressure: String {
        switch model.metrics.memoryPressure {
        case .normal: "תקין"
        case .warning: "מוגבר"
        case .critical: "קריטי"
        case .unknown: "לא זמין"
        }
    }

    private var powerSource: String {
        switch model.metrics.powerSource {
        case .ac: "מחובר לחשמל"
        case .battery: "סוללה"
        case .ups: "אל־פסק"
        case .unknown: "לא זמין"
        }
    }
}
