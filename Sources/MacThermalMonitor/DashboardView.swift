import AppKit
import SwiftUI

struct DashboardView: View {
    @ObservedObject var model: DashboardModel
    @ObservedObject var thermal: ThermalMonitor
    @State private var showSettings = false
    @State private var showGuidance = false

    private static let scale: [ThermalLevel] = [.nominal, .fair, .serious, .critical]

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            thermalCard
            alertStatus
            resources
            processes
            Divider()
            DisclosureGroup("המלצות Apple", isExpanded: $showGuidance) {
                Text("במצב ״גבוה״ כדאי לדחות פעולות כבדות. במצב ״קריטי״ צמצמו את העומס בהקדם. ל־MacBook, Apple ממליצה על משטח יציב ומאוורר ועל טמפרטורת סביבה של 10–35°C.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 7)
            }
            DisclosureGroup("הגדרות", isExpanded: $showSettings) {
                settings.padding(.top, 9)
            }
            HStack {
                Spacer()
                Button("יציאה") { NSApp.terminate(nil) }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .frame(width: 364)
        .fixedSize(horizontal: false, vertical: true)
        .background(MenuVisibility(onChange: model.setMenuOpen))
    }

    private var thermalCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: thermal.level.symbolName)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(thermal.level.color)
                    .frame(width: 42, height: 42)
                    .background(thermal.level.color.opacity(0.13), in: RoundedRectangle(cornerRadius: 11))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    Text("מצב החום לפי macOS").font(.caption).foregroundStyle(.secondary)
                    Text(thermal.level.title).font(.title2.weight(.semibold))
                        .accessibilityIdentifier("thermalState")
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 3) {
                    Text("זמן במצב הנוכחי").font(.caption).foregroundStyle(.secondary)
                    if model.isMenuOpen {
                        TimelineView(.periodic(from: .now, by: 1)) { _ in timeInState }
                    } else {
                        timeInState
                    }
                }
            }

            HStack(spacing: 5) {
                ForEach(Self.scale, id: \.self) { level in
                    let isCurrent = level == thermal.level
                    VStack(spacing: 4) {
                        Image(systemName: level.symbolName)
                            .foregroundStyle(level.color)
                            .accessibilityHidden(true)
                        Text(level.title).lineLimit(1)
                            .fontWeight(isCurrent ? .semibold : .regular)
                    }
                    .font(.caption)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(level.color.opacity(isCurrent ? 0.18 : 0.05),
                                in: RoundedRectangle(cornerRadius: 7))
                    .overlay {
                        if isCurrent {
                            RoundedRectangle(cornerRadius: 7).strokeBorder(level.color.opacity(0.8))
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(isCurrent ? "\(level.title), המצב הנוכחי" : level.title)
                }
            }

            Text(thermalAdvice)
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)

            Text("עדכון אחרון \(thermal.updatedAt.formatted(.dateTime.hour().minute().second()))")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .padding(12)
        .background(.secondary.opacity(0.065), in: RoundedRectangle(cornerRadius: 12))
    }

    private var timeInState: some View {
        Text(thermal.elapsedInLevel.formatted(.units(
            allowed: [.hours, .minutes, .seconds], width: .abbreviated, maximumUnitCount: 2
        ).locale(Locale(identifier: "he_IL"))))
        .font(.callout.weight(.semibold))
        .monospacedDigit()
        .accessibilityIdentifier("thermalDuration")
    }

    private var thermalAdvice: String {
        switch thermal.level {
        case .nominal, .fair: "מתחת לסף הפחתת עומס של macOS, שמתחיל במצב ״גבוה״."
        case .serious: "הגעת לסף הפחתת עומס. כדאי לדחות פעולות כבדות."
        case .critical: "מצב קריטי. צמצמו עומס כדי לאפשר ל־Mac להתקרר."
        case .unknown: "מצב החום אינו זמין כרגע."
        }
    }

    private var alertStatus: some View {
        HStack(alignment: .center, spacing: 8) {
            Image(systemName: thermal.notificationAuthorized ? "bell.badge" : "bell")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("התראות חום").font(.callout.weight(.semibold))
                if let error = thermal.notificationError {
                    Text(error).font(.caption).foregroundStyle(.secondary)
                } else {
                    Text(thermal.notificationAuthorized
                         ? "בחום גבוה אחרי \(thermal.seriousMinutes) דק׳ · בקריטי מיד"
                         : "בחום גבוה מתמשך או בחום קריטי")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 4)
            if !thermal.notificationsEnabled && !thermal.isSimulating {
                Button("הפעלת התראות") { thermal.notificationsEnabled = true }
                    .controlSize(.small)
            }
        }
    }

    private var resources: some View {
        HStack(spacing: 7) {
            resource("עומס מעבד", value: model.metrics.cpuUsage.map {
                $0.formatted(.percent.precision(.fractionLength(0)))
            } ?? "ממתין לדגימה")
            resource("לחץ זיכרון", value: memoryPressure)
            resource("מקור חשמל", value: powerSource)
        }
    }

    private var processes: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("התהליכים שמשתמשים הכי הרבה במעבד")
                .font(.callout.weight(.semibold))
            if let usage = model.processUsage {
                if usage.isEmpty {
                    Text("לא נמדדה פעילות בתהליכים זמינים.").foregroundStyle(.secondary)
                } else {
                    ForEach(usage) { process in
                        HStack {
                            Text(verbatim: process.name)
                                .lineLimit(1)
                            Spacer(minLength: 10)
                            Text(process.cpuUsage.formatted(.percent.precision(.fractionLength(1))))
                                .monospacedDigit()
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            } else {
                Text("ממתין למדידת תהליכים…").foregroundStyle(.secondary)
            }
            Text("100% במעבד של תהליך = ליבה אחת. הדירוג מציג עומס נמדד ויכול לעזור באיתור מקור החום.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.callout)
    }

    private var settings: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle("התראות חום", isOn: $thermal.notificationsEnabled)
                .disabled(thermal.isSimulating)
            Picker("התראה בחום גבוה אחרי", selection: $thermal.seriousMinutes) {
                ForEach(ThermalMonitor.durationChoices, id: \.self) { minutes in
                    Text(minutes == 1 ? "דקה אחת" : "\(minutes) דקות").tag(minutes)
                }
            }
            .disabled(!thermal.notificationsEnabled || thermal.isSimulating)
            Toggle("פתיחה בכניסה למערכת", isOn: Binding(
                get: { thermal.loginEnabled },
                set: { thermal.setLoginEnabled($0) }
            ))
            .disabled(thermal.isSimulating)
            if let error = thermal.loginError {
                Text(error).font(.caption).foregroundStyle(.secondary)
            }
        }
        .font(.callout)
    }

    private func resource(_ title: String, value: String) -> some View {
        VStack(spacing: 4) {
            Text(title).font(.caption2).foregroundStyle(.secondary)
            Text(value).font(.caption.weight(.medium)).monospacedDigit().lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(.secondary.opacity(0.065), in: RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .combine)
    }

    private var memoryPressure: String {
        switch model.metrics.memoryPressure {
        case .normal: "תקין"
        case .warning: "מוגבר"
        case .critical: "קריטי"
        case .unknown: "ממתין לעדכון"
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
