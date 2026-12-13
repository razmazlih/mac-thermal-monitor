import AppKit
import SwiftUI

@MainActor
final class SettingsWindowPresenter {
    private var controller: NSWindowController?

    func show(thermal: ThermalMonitor) {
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
        if #available(macOS 14, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
        controller?.showWindow(nil)
        controller?.window?.makeKeyAndOrderFront(nil)
    }
}

@MainActor
struct MonitorSettings: View {
    @ObservedObject private var updates = AppUpdates.shared
    @ObservedObject var thermal: ThermalMonitor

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
                    Text("בדיקת עדכונים ב־GitHub בערך כל ארבע שעות. ההתקנה עשויה להמתין לסגירת האפליקציה.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                VStack(alignment: .leading, spacing: 7) {
                    let hardware = MacHardware.current
                    sectionHeading("התאמה למק הזה", symbol: "cpu")
                    settingGroup {
                        Text(verbatim: "\(hardware.chip) · \(hardware.model)")
                            .font(.system(size: 12, weight: .semibold))
                        Text("\(hardware.physicalCores > 0 ? hardware.physicalCores : hardware.logicalCores) ליבות · \(hardware.coolingDescription)")
                        Text("הלמידה פועלת גם כשהחלונית סגורה, בערך כל חמש דקות בחיבור לחשמל בלבד. היא נעצרת ברקע במצב חיסכון או בעומס תרמי מוגבר. אחרי 30 דגימות לכל רמת עומס, טווחי הצבע יכולים להשתנות. ההתראות נקבעות תמיד לפי macOS.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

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
