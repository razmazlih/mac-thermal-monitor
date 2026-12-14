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
            let initialSize = NSSize(width: 480, height: 520)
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
    @State private var report: LearningReport?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 19) {
                VStack(alignment: .leading, spacing: 7) {
                    sectionHeading("התראות חום", symbol: "bell.badge")
                    settingGroup {
                        settingRow("קבלת התראות") {
                            Toggle("קבלת התראות", isOn: $thermal.notificationsEnabled)
                                .toggleStyle(.switch)
                                .disabled(thermal.isSimulating)
                                .accessibilityIdentifier("heatAlerts")
                        }
                        Divider()
                        settingRow("התראה בחום גבוה אחרי") {
                            Picker("התראה בחום גבוה אחרי", selection: $thermal.seriousMinutes) {
                                ForEach(ThermalMonitor.durationChoices, id: \.self) { minutes in
                                    Text(minutes == 1 ? "דקה אחת" : "\(minutes) דקות").tag(minutes)
                                }
                            }
                            .pickerStyle(.menu)
                            .disabled(!thermal.notificationsEnabled || thermal.isSimulating)
                            .accessibilityIdentifier("alertDelay")
                        }
                    }
                    Text(thermal.notificationError ?? "בחום קריטי נשלחת התראה מיד.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                VStack(alignment: .leading, spacing: 7) {
                    sectionHeading("הפעלה", symbol: "power")
                    settingGroup {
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
                        Divider()
                        HStack(spacing: 12) {
                            Text("לפתיחה מחדש, חפשו ⁦Mac Thermal Monitor⁩ ב־Spotlight.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                            Button("יציאה מהיישום") { NSApp.terminate(nil) }
                                .fixedSize()
                                .accessibilityIdentifier("quitMonitor")
                        }
                    }
                    if let error = thermal.loginError {
                        Text(error)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                VStack(alignment: .leading, spacing: 7) {
                    sectionHeading("עדכוני תוכנה", symbol: "arrow.triangle.2.circlepath")
                    settingGroup {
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
                        Link("היסטוריית שיפורים", destination: AppUpdates.history)
                    }
                    Text("בדיקת עדכונים ב־GitHub בערך כל ארבע שעות. כשהעדכון האוטומטי מוכן, האפליקציה מופעלת מחדש כדי להשלים את ההתקנה.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                learningSection

                VStack(alignment: .leading, spacing: 7) {
                    sectionHeading("המלצות Apple", symbol: "thermometer.medium")
                    Text("בחום גבוה כדאי לדחות פעולות כבדות. בחום קריטי צמצמו עומס מיד.")
                    Text("ל־MacBook מומלצים משטח יציב ומאוורר וטמפרטורת סביבה בין 10 ל־35 מעלות צלזיוס.")
                }
                .font(.callout)
            }
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
            .padding(22)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear { report = LearningReport.current() }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { event in
            guard (event.object as? NSWindow)?.identifier == Self.windowID else { return }
            report = LearningReport.current()
        }
    }

    private var learningSection: some View {
        let hardware = MacHardware.current
        return VStack(alignment: .leading, spacing: 7) {
            sectionHeading("התאמה למק הזה", symbol: "cpu")
            settingGroup {
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: "\(hardware.chip) · \(hardware.model)")
                        .font(.system(size: 12, weight: .semibold))
                    Text("\(hardware.physicalCores > 0 ? hardware.physicalCores : hardware.logicalCores) ליבות · \(hardware.coolingDescription)")
                        .foregroundStyle(.secondary)
                }
                if let report {
                    Divider()
                    ProgressView(value: Double(report.progress), total: 100) {
                        HStack {
                            Text("התקדמות איסוף הדגימות")
                            Spacer()
                            Text("\(report.progress)%").monospacedDigit().bold()
                        }
                    }
                    .accessibilityIdentifier("learningProgress")
                    ForEach(report.rows, id: \.name) { row in
                        learningRow(row)
                    }
                    if report.rows.contains(where: { !$0.consistent }) {
                        Text("המדידות בחלק מרמות העומס אינן עקביות. הטווחים שלהן יישארו בברירת המחדל.")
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
                        Text("המדד מציג התקדמות באיסוף, לא אחוז דיוק. לכל רמת עומס נדרשות לפחות 30 דגימות יציבות ב־6 שעות נפרדות על פני 3 ימים, בהפרש של 24 שעות לפחות מהדגימה הראשונה לאחרונה. בלי נתוני עומס גרפי נדרשות 60 דגימות.")
                        Text("הלמידה מתבצעת רק בחיבור לחשמל, במצב תרמי תקין וכשמצב חיסכון כבוי. ברקע נערכת בדיקה כל כחמש דקות. התראות החום נקבעות תמיד לפי macOS.")
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 4)
                }
            }
        }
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

    private func sectionHeading(_ title: String, symbol: String) -> some View {
        Label(title, systemImage: symbol)
            .font(.headline)
            .accessibilityAddTraits(.isHeader)
    }

    private func settingGroup<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10, content: content)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 10))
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
