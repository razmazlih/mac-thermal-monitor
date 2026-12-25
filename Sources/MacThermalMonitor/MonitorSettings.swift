import AppKit
import SwiftUI

@MainActor
final class SettingsWindowPresenter {
    private var controller: NSWindowController?

    func show(thermal: ThermalMonitor) -> Bool {
        thermal.refreshLoginStatus()
        thermal.refreshNotificationStatus()

        if controller == nil {
            let content = MonitorSettings(thermal: thermal)
                .environment(\.layoutDirection, .rightToLeft)
                .environment(\.locale, Locale(identifier: "he_IL"))
            let initialSize = NSSize(width: 780, height: 560)
            let window = NSWindow(
                contentRect: NSRect(origin: .zero, size: initialSize),
                styleMask: [.titled, .closable, .resizable],
                backing: .buffered,
                defer: false
            )
            window.title = "הגדרות Mac Thermal Monitor"
            window.identifier = MonitorSettings.windowID
            let host = NSHostingController(rootView: content)
            if #available(macOS 13, *) {
                host.sizingOptions = []
            }
            window.contentViewController = host
            window.contentMinSize = NSSize(width: 360, height: 240)
            window.setContentSize(initialSize)
            window.isReleasedWhenClosed = false
            window.center()
            controller = NSWindowController(window: window)
        }
        guard let controller, let window = controller.window else { return false }
        if #available(macOS 14, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
        controller.showWindow(nil)
        window.makeKeyAndOrderFront(nil)
        return window.isVisible
    }
}

@MainActor
struct MonitorSettings: View {
    static let windowID = NSUserInterfaceItemIdentifier("monitorSettings")
    @ObservedObject private var updates = AppUpdates.shared
    @ObservedObject var thermal: ThermalMonitor
    @State private var report: LearningReport

    init(thermal: ThermalMonitor, report: LearningReport = .current()) {
        self.thermal = thermal
        _report = State(initialValue: report)
    }

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                Group {
                    if geometry.size.width >= 720 {
                        HStack(alignment: .top, spacing: 18) {
                            controls
                            information
                        }
                    } else {
                        VStack(spacing: 14) {
                            controls
                            information
                        }
                    }
                }
                .frame(maxWidth: geometry.size.width >= 720 ? 900 : 520)
                .padding(16)
                .frame(maxWidth: .infinity)
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .onReceive(NotificationCenter.default.publisher(for: LearningReport.didChange)
            .receive(on: RunLoop.main)) { event in
            if let updated = event.object as? LearningReport { report = updated }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { event in
            guard (event.object as? NSWindow)?.identifier == Self.windowID else { return }
            report = LearningReport.current()
        }
    }

    private var controls: some View {
        VStack(spacing: 14) {
            settingGroup {
                sectionHeading("התראות חום", symbol: "bell.fill", tint: .orange)
                settingRow("קבלת התראות") {
                    Toggle("קבלת התראות", isOn: $thermal.notificationsEnabled)
                        .disabled(thermal.isSimulating)
                        .accessibilityIdentifier("heatAlerts")
                }
                Divider()
                Text("השהיה בחום גבוה (דקות)")
                Picker("השהיה בחום גבוה בדקות", selection: $thermal.seriousMinutes) {
                    ForEach(ThermalMonitor.durationChoices, id: \.self) { minutes in
                        Text(String(minutes)).tag(minutes)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .disabled(!thermal.notificationsEnabled || thermal.isSimulating)
                .accessibilityIdentifier("alertDelay")
                if let error = thermal.notificationError {
                    warning(error)
                } else {
                    Text("בחום קריטי ההתראה מיידית.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            settingGroup {
                sectionHeading("הפעלה", symbol: "power", tint: .teal)
                if #available(macOS 13, *) {
                    settingRow("פתיחה בכניסה למערכת") {
                        Toggle("פתיחה בכניסה למערכת", isOn: Binding(
                            get: { thermal.loginEnabled },
                            set: { thermal.setLoginEnabled($0) }
                        ))
                        .toggleStyle(.switch)
                        .disabled(thermal.isSimulating)
                        .accessibilityIdentifier("launchAtLogin")
                    }
                } else {
                    Text("לפתיחה בכניסה למערכת, הוסיפו את האפליקציה בהעדפות המערכת ← משתמשים וקבוצות ← פריטי התחברות.")
                        .font(.caption)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let error = thermal.loginError { warning(error) }
            }
            updateSection
        }
        .toggleStyle(.switch)
        .frame(maxWidth: .infinity)
    }

    private var updateSection: some View {
        settingGroup {
            sectionHeading("עדכוני תוכנה", symbol: "arrow.triangle.2.circlepath", tint: .blue)
            settingRow("עדכונים אוטומטיים") {
                Toggle("עדכונים אוטומטיים", isOn: $updates.automatic)
                    .toggleStyle(.switch)
                    .disabled(!updates.available)
                    .accessibilityIdentifier("automaticUpdates")
            }
            Divider()
            HStack {
                Text("גרסה " + updates.version)
                Spacer()
                Button("בדוק עדכונים עכשיו") { updates.check() }
                    .disabled(!updates.canCheck)
                    .accessibilityIdentifier("checkForUpdates")
            }
            Text(updates.status.message)
                .font(.caption)
                .foregroundStyle(updates.status == .failed ? Color.orange : Color.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("updateStatus")
            Link("היסטוריית שיפורים", destination: AppUpdates.history)
            Text("כשהעדכונים האוטומטיים פעילים, היישום בודק עדכונים בערך כל ארבע שעות.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var information: some View {
        VStack(spacing: 14) {
            learningSection
            settingGroup {
                sectionHeading("המלצות Apple", symbol: "lightbulb.fill", tint: .indigo)
                Text("בחום גבוה כדאי לדחות פעולות כבדות. בחום קריטי צמצמו עומס מיד.")
                Text("ל־MacBook מומלצים משטח יציב ומאוורר וטמפרטורת סביבה בין 10 ל־35 מעלות צלזיוס.")
                    .foregroundStyle(.secondary)
            }
            .font(.callout)
            HStack {
                Text("לפתיחה מחדש חפשו ⁦Mac Thermal Monitor⁩ ב־Spotlight.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button("יציאה מהיישום") { NSApp.terminate(nil) }
                    .fixedSize()
                    .accessibilityIdentifier("quitMonitor")
            }
            .padding(.horizontal, 4)
        }
        .frame(maxWidth: .infinity)
    }

    private func warning(_ message: String) -> some View {
        Label(message, systemImage: "exclamationmark.triangle")
            .font(.caption)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var learningSection: some View {
        let hardware = MacHardware.current
        return settingGroup {
            sectionHeading("התאמה למק הזה", symbol: "cpu", tint: .purple)
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: "\(hardware.chip) · \(hardware.model)")
                    .font(.system(size: 12, weight: .semibold))
                Text("\(hardware.physicalCores > 0 ? hardware.physicalCores : hardware.logicalCores) ליבות · \(hardware.coolingDescription)")
                    .foregroundStyle(.secondary)
            }
            Divider()
            Group {
                ProgressView(value: Double(report.progress), total: 100) {
                    HStack {
                        Text("התקדמות איסוף הדגימות")
                        Spacer()
                        Text("\(report.progress)%").monospacedDigit().bold()
                    }
                }
                .accessibilityIdentifier("learningProgress")
                colorThresholds
                ForEach(report.rows, id: \.name) { row in
                    learningRow(row)
                }
                if report.rows.contains(where: { !$0.consistent }) {
                    Text("רמות עומס עם מדידות לא עקביות אינן משפיעות על הצבעים.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if report.gpuAvailable == false {
                    Label("עומס גרפי לא זמין. נדרשות יותר דגימות ורמת האמינות מוגבלת לבינונית.", systemImage: "info.circle")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            DisclosureGroup("מתי טווחי הצבע משתנים?") {
                VStack(alignment: .leading, spacing: 6) {
                    Text("הצבעים מתחילים להתעדכן אחרי 9 דגימות עקביות באותה רמת עומס לאורך שעה לפחות. ההתאמה הדרגתית. אותו סולם נשמר בכל רמות העומס, גם לפני שהאיסוף מגיע ל־100%.")
                    Text("להשוואת החום לעומס דומה נדרשות 30 דגימות עם נתוני גרפיקה או 60 בסך הכול, ב־6 שעות נפרדות על פני 3 ימים ולפחות 24 שעות בין הדגימה הראשונה לאחרונה.")
                    Text("מנוחה דורשת לפחות שתי דקות ללא קלט ועומס נמוך גם בליבה העמוסה ביותר. הסף הכולל מותאם למספר הליבות. גם עומס גרפי נלקח בחשבון כשיש מדידה.")
                    Text("המד מתרענן גם כשהחלונית סגורה. הלמידה ברקע נבדקת כל כחמש דקות, רק בחיבור לחשמל, במצב תרמי תקין וכשמצב חיסכון כבוי. התראות החום נקבעות תמיד לפי macOS.")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
            }
        }
    }

    private var colorThresholds: some View {
        let scale = report.scale
        func threshold(_ band: TemperatureScale.Band, _ color: Color) -> some View {
            HStack(spacing: 4) {
                Circle().fill(color).frame(width: 8, height: 8)
                Text("\(Int(scale.boundary(band)))°").monospacedDigit()
            }
        }
        return HStack(spacing: 12) {
            Text("ספי הצבע כעת")
            Spacer(minLength: 0)
            threshold(.yellow, .yellow)
            threshold(.orange, .orange)
            threshold(.red, .red)
        }
        .font(.caption)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("ספי הצבע במעלות צלזיוס")
        .accessibilityValue("צהוב \(Int(scale.boundary(.yellow))), כתום \(Int(scale.boundary(.orange))), אדום \(Int(scale.boundary(.red)))")
    }

    private func learningRow(_ row: LearningRow) -> some View {
        let tint = row.ready ? Color(nsColor: .systemGreen) : Color.secondary
        return HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 2) {
                Text(row.name).font(.system(size: 12, weight: .semibold))
                Text("דגימות \(row.count) · ימים \(row.days) · שעות נפרדות \(row.blocks)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Text(row.count == 0 ? row.quality : "אמינות " + row.quality)
                .font(.system(size: 11, weight: .medium))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(tint.opacity(0.14), in: Capsule())
                .fixedSize()
        }
        .accessibilityElement(children: .combine)
    }

    private func sectionHeading(_ title: String, symbol: String, tint: Color) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 28, height: 28)
                .background(tint.opacity(0.13), in: RoundedRectangle(cornerRadius: 8))
                .accessibilityHidden(true)
            Text(title)
        }
            .font(.headline)
            .accessibilityAddTraits(.isHeader)
    }

    private func settingGroup<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10, content: content)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 15))
            .overlay(RoundedRectangle(cornerRadius: 15).strokeBorder(.primary.opacity(0.09)))
    }

    private func settingRow<Control: View>(
        _ title: String, @ViewBuilder control: () -> Control
    ) -> some View {
        HStack(spacing: 12) {
            Text(title).accessibilityHidden(true)
            Spacer(minLength: 0)
            control()
                .labelsHidden()
                .accessibilityLabel(title)
        }
    }
}
