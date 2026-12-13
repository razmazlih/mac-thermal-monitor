import Foundation
import ServiceManagement
import SwiftUI
import UserNotifications

enum ThermalLevel: String, Equatable {
    case nominal
    case fair
    case serious
    case critical
    case unknown

    init(_ state: ProcessInfo.ThermalState) {
        switch state {
        case .nominal: self = .nominal
        case .fair: self = .fair
        case .serious: self = .serious
        case .critical: self = .critical
        @unknown default: self = .unknown
        }
    }

    var title: String {
        switch self {
        case .nominal: "תקין"
        case .fair: "מעט מוגבר"
        case .serious: "גבוה"
        case .critical: "קריטי"
        case .unknown: "לא זמין"
        }
    }

    var symbolName: String {
        switch self {
        case .nominal: "checkmark.circle"
        case .fair: "thermometer.medium"
        case .serious: "exclamationmark.triangle.fill"
        case .critical: "exclamationmark.octagon.fill"
        case .unknown: "questionmark.circle"
        }
    }

    var color: Color {
        switch self {
        case .nominal: .green
        case .fair: .yellow
        case .serious: .orange
        case .critical: .red
        case .unknown: .secondary
        }
    }

    var severity: Int? {
        switch self {
        case .nominal: 0
        case .fair: 1
        case .serious: 2
        case .critical: 3
        case .unknown: nil
        }
    }

    var isHot: Bool { self == .serious || self == .critical }

    var checkInterval: TimeInterval { self == .nominal ? 300 : 60 }
}

struct ThermalAlertPolicy {
    enum Alert: Equatable {
        case sustainedHeat
        case critical
    }

    struct Decision: Equatable {
        var alert: Alert?
        var nextCheckAfter: TimeInterval?
    }

    private var hotSince: TimeInterval?
    private var sentSustainedHeat = false
    private var sentCritical = false

    mutating func update(
        level: ThermalLevel,
        uptime: TimeInterval,
        sustainedSeconds: TimeInterval,
        alertsActive: Bool
    ) -> Decision {
        guard level.isHot else {
            self = ThermalAlertPolicy()
            return Decision()
        }

        let start = hotSince ?? uptime
        hotSince = start
        guard alertsActive else { return Decision() }

        if level == .critical {
            guard !sentCritical else { return Decision() }
            sentCritical = true
            return Decision(alert: .critical)
        }

        guard !sentSustainedHeat, !sentCritical else { return Decision() }
        let remaining = sustainedSeconds - (uptime - start)
        guard remaining <= 0 else { return Decision(nextCheckAfter: remaining) }
        sentSustainedHeat = true
        return Decision(alert: .sustainedHeat)
    }
}

@MainActor
final class ThermalMonitor: ObservableObject {
    static let durationChoices = [1, 3, 5, 10, 15, 30]

    enum ChangeDirection { case up, down }

    @Published private(set) var level: ThermalLevel
    private var lastChange: (direction: ChangeDirection, uptime: TimeInterval)?
    @Published private(set) var loginEnabled = false
    @Published private(set) var loginError: String?
    @Published private(set) var notificationError: String?
    let isSimulating: Bool

    @Published var notificationsEnabled: Bool {
        didSet {
            guard notificationsEnabled != oldValue, !isSimulating else { return }
            defaults.set(notificationsEnabled, forKey: Preference.notifications)
            refreshNotificationStatus(requestPermission: notificationsEnabled)
        }
    }

    @Published var seriousMinutes: Int {
        didSet {
            guard seriousMinutes != oldValue, !isSimulating else { return }
            defaults.set(seriousMinutes, forKey: Preference.duration)
            evaluateAlert()
        }
    }

    private enum Preference {
        static let notifications = "thermal.notificationsEnabled"
        static let duration = "thermal.seriousMinutes"
    }

    private let defaults: UserDefaults
    private let processInfo: ProcessInfo
    private let notificationDelegate = ThermalNotificationDelegate()
    private let notificationCenter: UNUserNotificationCenter?
    private var observer: (any NSObjectProtocol)?
    private var alertPolicy = ThermalAlertPolicy()
    private var notificationAuthorized = false
    private var authorizationTask: Task<Void, Never>?
    private var alertTimer: Task<Void, Never>?
    var onScheduledCheck: (() -> Void)?
    private var thermalCheck: Task<Void, Never>?

    init(defaults: UserDefaults = .standard, processInfo: ProcessInfo = .processInfo) {
        self.defaults = defaults
        self.processInfo = processInfo
        let simulatedLevel = Self.simulatedLevel(arguments: processInfo.arguments)
        isSimulating = simulatedLevel != nil
        // macOS requires the initial thermal reading before observer registration.
        level = simulatedLevel ?? ThermalLevel(processInfo.thermalState)
        notificationsEnabled = defaults.bool(forKey: Preference.notifications)
        let storedMinutes = defaults.integer(forKey: Preference.duration)
        seriousMinutes = Self.durationChoices.contains(storedMinutes) ? storedMinutes : 5
        notificationCenter = !isSimulating && Bundle.main.bundleIdentifier != nil ? .current() : nil

        guard !isSimulating else {
            refreshThermalLevel()
            return
        }
        notificationCenter?.delegate = notificationDelegate
        observer = NotificationCenter.default.addObserver(
            forName: ProcessInfo.thermalStateDidChangeNotification,
            object: processInfo,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.refreshThermalLevel()
            }
        }
        refreshThermalLevel()
        refreshNotificationStatus()
        refreshLoginStatus()
    }

    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        authorizationTask?.cancel()
        alertTimer?.cancel()
        thermalCheck?.cancel()
    }

    func refreshNotificationStatus() {
        // Keep an in-flight permission prompt alive when the menu reopens.
        guard authorizationTask == nil else { return }
        refreshNotificationStatus(requestPermission: false)
    }

    func refreshLoginStatus() {
        guard #available(macOS 13, *), !isSimulating, Bundle.main.bundleIdentifier != nil else { return }
        let status = SMAppService.mainApp.status
        loginEnabled = status == .enabled || status == .requiresApproval
        loginError = status == .requiresApproval ? "נדרש אישור בפריטי ההתחברות של macOS." : nil
    }

    func setLoginEnabled(_ enabled: Bool) {
        guard #available(macOS 13, *), !isSimulating, Bundle.main.bundleIdentifier != nil else { return }
        let service = SMAppService.mainApp
        do {
            if enabled {
                try service.register()
            } else {
                try service.unregister()
            }
            refreshLoginStatus()
        } catch {
            refreshLoginStatus()
            loginError = enabled ? "לא ניתן להפעיל בכניסה למערכת." : "לא ניתן לבטל הפעלה בכניסה למערכת."
        }
    }

    var recentChange: ChangeDirection? {
        guard let lastChange, processInfo.systemUptime - lastChange.uptime <= 60 else { return nil }
        return lastChange.direction
    }

    var currentLevel: ThermalLevel {
        isSimulating ? level : ThermalLevel(processInfo.thermalState)
    }

    func refreshThermalLevel() {
        let current = currentLevel
        if level != current {
            if let previous = level.severity, let next = current.severity {
                lastChange = (next > previous ? .up : .down, processInfo.systemUptime)
            } else {
                lastChange = nil
            }
            level = current
            evaluateAlert()
        }

        thermalCheck?.cancel()
        let interval = current.checkInterval
        thermalCheck = Task { [weak self] in
            do {
                try await MonitorTimer.sleep(seconds: interval, tolerance: 1)
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            self?.refreshThermalLevel()
            self?.onScheduledCheck?()
        }
    }

    private func refreshNotificationStatus(requestPermission: Bool) {
        authorizationTask?.cancel()
        authorizationTask = nil
        notificationError = nil
        guard !isSimulating, notificationsEnabled else {
            notificationAuthorized = false
            evaluateAlert()
            return
        }
        guard let notificationCenter else {
            notificationError = "התראות זמינות מהאפליקציה המותקנת."
            return
        }
        authorizationTask = Task { [weak self] in
            do {
                if requestPermission {
                    _ = try await notificationCenter.requestAuthorization(options: [.alert, .sound])
                }
                let settings = await notificationCenter.notificationSettings()
                guard !Task.isCancelled, let self else { return }
                self.authorizationTask = nil
                self.notificationAuthorized = settings.authorizationStatus == .authorized
                    || settings.authorizationStatus == .provisional
                if !self.notificationAuthorized {
                    self.notificationError = "אפשר לאשר התראות בהגדרות המערכת של macOS."
                }
                self.evaluateAlert()
            } catch {
                guard !Task.isCancelled, let self else { return }
                self.authorizationTask = nil
                self.notificationAuthorized = false
                self.notificationError = "לא ניתן לבדוק הרשאה להתראות."
                self.evaluateAlert()
            }
        }
    }

    private func evaluateAlert() {
        alertTimer?.cancel()
        alertTimer = nil
        guard !isSimulating else { return }
        let decision = alertPolicy.update(
            level: level,
            uptime: processInfo.systemUptime,
            sustainedSeconds: TimeInterval(seriousMinutes) * 60,
            alertsActive: notificationsEnabled && notificationAuthorized
        )
        if let alert = decision.alert { send(alert) }
        guard let delay = decision.nextCheckAfter else { return }
        alertTimer = Task { [weak self] in
            do {
                try await MonitorTimer.sleep(seconds: delay, tolerance: 1)
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            self?.evaluateAlert()
        }
    }

    private func send(_ alert: ThermalAlertPolicy.Alert) {
        guard let notificationCenter else { return }
        let content = UNMutableNotificationContent()
        switch alert {
        case .sustainedHeat:
            content.title = "מצב החום נשאר גבוה"
            content.body = "מצב החום גבוה כבר \(seriousMinutes) דקות. כדאי לצמצם פעולות כבדות."
        case .critical:
            content.title = "מצב חום קריטי"
            content.body = "צמצמו עומס ועצרו פעולות כבדות כדי לאפשר ל־Mac להתקרר."
        }
        content.sound = .default
        notificationCenter.add(UNNotificationRequest(
            identifier: UUID().uuidString,
            content: content,
            trigger: nil
        )) { [weak self] error in
            guard error != nil else { return }
            Task { @MainActor [weak self] in
                guard let self, self.notificationsEnabled else { return }
                self.notificationError = "macOS לא הצליח להציג את ההתראה."
            }
        }
    }

    private static func simulatedLevel(arguments: [String]) -> ThermalLevel? {
        #if DEBUG
        guard let flag = arguments.firstIndex(of: "--simulate-thermal"),
              arguments.indices.contains(flag + 1),
              let level = ThermalLevel(rawValue: arguments[flag + 1]),
              level != .unknown else { return nil }
        return level
        #else
        return nil
        #endif
    }
}

private final class ThermalNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list, .sound])
    }
}
