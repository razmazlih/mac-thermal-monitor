import Combine
import Foundation
import Sparkle

@MainActor
final class AppUpdates: ObservableObject {
    static let shared = AppUpdates()
    static let history = URL(string: "https://github.com/razmazlih/mac-thermal-monitor/releases")!
    let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
    private var controller: SPUStandardUpdaterController?
    var available: Bool { controller != nil }
    @Published private(set) var canCheck = false
    @Published var automatic = false {
        didSet {
            guard let updater = controller?.updater else { return }
            updater.automaticallyChecksForUpdates = automatic
            updater.automaticallyDownloadsUpdates = automatic
        }
    }

    private init() {
        guard Bundle.main.bundleIdentifier == "com.razmaz.MacThermalMonitor",
              !ProcessInfo.processInfo.arguments.contains("--simulate-thermal") else { return }
        let driver = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
        let updater = driver.updater
        automatic = updater.automaticallyChecksForUpdates && updater.automaticallyDownloadsUpdates
        controller = driver
        updater.publisher(for: \.canCheckForUpdates)
            .receive(on: RunLoop.main)
            .assign(to: &$canCheck)
    }

    func check() {
        guard canCheck else { return }
        controller?.checkForUpdates(nil)
    }
}
