import Combine
import Foundation
import Sparkle

enum UpdateStatus: Equatable {
    case idle, checking, downloading, installing, current, failed, installed

    var message: String {
        switch self {
        case .idle: "עדכון זמין יותקן בלחיצה והיישום יופעל מחדש."
        case .checking: "מחפש עדכון…"
        case .downloading: "מוריד עדכון…"
        case .installing: "מתקין את העדכון ומפעיל מחדש…"
        case .current: "אין עדכון נוסף. הגרסה שלך עדכנית."
        case .failed: "העדכון לא הושלם. אפשר לנסות שוב."
        case .installed: "העדכון הותקן."
        }
    }

    var busy: Bool {
        self == .checking || self == .downloading || self == .installing
    }
}

@MainActor
final class AppUpdates: ObservableObject {
    static let shared = AppUpdates()
    static let history = URL(string: "https://github.com/razmazlih/mac-thermal-monitor/releases")!
    let version = Bundle.main.bundleIdentifier == MonitorBuild.releaseID
        ? (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—") : "—"
    private let installer = UpdateInstaller()
    private let driver = InlineUpdateDriver()
    private var updater: SPUUpdater?
    var available: Bool { updater != nil }
    @Published private(set) var status: UpdateStatus = .idle
    @Published private var ready = false
    var canCheck: Bool { ready && !status.busy }
    @Published var automatic = false {
        didSet {
            driver.automatic = automatic
            updater?.automaticallyChecksForUpdates = automatic
            updater?.automaticallyDownloadsUpdates = automatic
        }
    }

    private init() {
        guard Bundle.main.bundleIdentifier == MonitorBuild.releaseID,
              !ProcessInfo.processInfo.arguments.contains("--simulate-thermal") else { return }
        let engine = SPUUpdater(hostBundle: .main, applicationBundle: .main,
                                userDriver: driver, delegate: installer)
        driver.report = { [weak self] in self?.status = $0 }
        do { try engine.start() } catch {
            status = .failed
            return
        }
        automatic = engine.automaticallyChecksForUpdates && engine.automaticallyDownloadsUpdates
        driver.automatic = automatic
        updater = engine
        engine.publisher(for: \.canCheckForUpdates)
            .receive(on: RunLoop.main)
            .assign(to: &$ready)
    }

    func check() {
        guard canCheck, let updater, updater.canCheckForUpdates else { return }
        status = .checking
        driver.manual = true
        updater.checkForUpdates()
    }
}

final class UpdateInstaller: NSObject, SPUUpdaterDelegate {
    // Never reuse a cached redirect to a previous GitHub release.
    static func freshFeed(_ url: URL) -> String? {
        guard var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        parts.queryItems = (parts.queryItems ?? []) + [URLQueryItem(name: "check", value: UUID().uuidString)]
        return parts.url?.absoluteString
    }

    func feedURLString(for updater: SPUUpdater) -> String? {
        guard let raw = Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") as? String,
              let url = URL(string: raw) else { return nil }
        return Self.freshFeed(url)
    }

    func updater(_ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem,
                 immediateInstallationBlock install: @escaping () -> Void) -> Bool {
        guard updater.automaticallyChecksForUpdates, updater.automaticallyDownloadsUpdates,
              !item.isMajorUpgrade, !item.isInformationOnlyUpdate else { return false }
        DispatchQueue.main.async { install() }
        return true
    }
}
