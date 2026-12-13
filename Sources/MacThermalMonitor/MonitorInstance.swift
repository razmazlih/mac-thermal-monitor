import AppKit
import Darwin

struct MonitorBuild: Codable, Comparable {
    static let releaseID = "com.razmaz.MacThermalMonitor"
    static let debugID = releaseID + ".Debug"
    let release: Bool
    let number: Int
    let installed: Bool

    static func < (lhs: Self, rhs: Self) -> Bool {
        if lhs.release != rhs.release { return !lhs.release }
        if lhs.number != rhs.number { return lhs.number < rhs.number }
        return !lhs.installed && rhs.installed
    }

    static func read(id: String?, url: URL?) -> Self {
        let plist = url?.appendingPathComponent("Contents/Info.plist")
        let info = plist.flatMap { NSDictionary(contentsOf: $0) }
        let number = (info?["CFBundleVersion"] as? String).flatMap(Int.init) ?? 0
        return Self(release: id == releaseID, number: number,
                    installed: url.map { installedURLs.contains($0.standardizedFileURL) } ?? false)
    }

    static var installedURLs: [URL] {
        FileManager.default.urls(for: .applicationDirectory, in: [.userDomainMask, .localDomainMask])
            .map { $0.appendingPathComponent("Mac Thermal Monitor.app", isDirectory: true).standardizedFileURL }
    }
}

// Keep the inode in place. The kernel releases the lock even on a crash.
// Record the live build here, since an updater may replace its plist on disk.
final class MonitorLock {
    struct Owner: Codable {
        let pid: pid_t
        let build: MonitorBuild
    }

    private let fd: Int32
    private let url: URL

    init?(url: URL) {
        self.url = url
        fd = open(url.path, O_RDWR | O_CREAT | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard fd >= 0 else { return nil }
    }

    deinit { close(fd) }

    func claim(_ build: MonitorBuild) -> Bool {
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else { return false }
        let owner = Owner(pid: getpid(), build: build)
        guard let data = try? JSONEncoder().encode(owner), ftruncate(fd, 0) == 0 else { return false }
        return data.withUnsafeBytes { pwrite(fd, $0.baseAddress, $0.count, 0) == $0.count }
    }

    var owner: Owner? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Owner.self, from: data)
    }
}

@MainActor
final class MonitorInstance {
    private static var active: MonitorInstance?
    private let lock: MonitorLock
    private let build: MonitorBuild
    private var observer: NSKeyValueObservation?

    private init(lock: MonitorLock, build: MonitorBuild) {
        self.lock = lock
        self.build = build
    }

    static func start() -> Bool {
        let current = MonitorBuild.read(id: Bundle.main.bundleIdentifier, url: Bundle.main.bundleURL)
        if current.release, let preferred = preferredInstallation(over: current),
           NSWorkspace.shared.open(preferred) { return false }
        let fm = FileManager.default
        guard let support = try? fm.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                        appropriateFor: nil, create: true) else { return false }
        let directory = support.appendingPathComponent(MonitorBuild.releaseID, isDirectory: true)
        do { try fm.createDirectory(at: directory, withIntermediateDirectories: true) }
        catch { return false }
        guard let lock = MonitorLock(url: directory.appendingPathComponent("instance.lock")) else { return false }
        let instance = MonitorInstance(lock: lock, build: current)
        guard instance.takeOwnership() else { return false }
        active = instance
        // Legacy builds lack a lock. Observe launches without polling or holding a power assertion.
        instance.observer = NSWorkspace.shared.observe(\.runningApplications, options: [.new]) { _, change in
            let candidates = (change.newValue ?? []).filter { $0.processIdentifier != getpid() }
            DispatchQueue.main.async {
                for app in candidates where isMonitor(app) {
                    active?.handleLaunch(app)
                }
            }
        }
        return instance.reconcileLegacyApps()
    }

    private func handleLaunch(_ app: NSRunningApplication) {
        if rank(app) > build {
            // A raw swift run process lacks an app identifier for its successor to match.
            if Bundle.main.bundleIdentifier == nil { NSApp.terminate(nil) }
            return
        }
        // Accessory apps can appear in the workspace before accepting quit requests.
        Task { @MainActor in
            for _ in 0..<20 {
                guard !app.isTerminated else { return }
                if app.isFinishedLaunching && app.terminate() { return }
                try? await Task.sleep(nanoseconds: 150_000_000)
            }
        }
    }

    private static func preferredInstallation(over current: MonitorBuild) -> URL? {
        MonitorBuild.installedURLs.compactMap { url -> (URL, MonitorBuild)? in
            guard url.resolvingSymlinksInPath() != Bundle.main.bundleURL.resolvingSymlinksInPath(),
                  let bundle = Bundle(url: url), bundle.bundleIdentifier == MonitorBuild.releaseID,
                  bundle.executableURL?.lastPathComponent == "MacThermalMonitor",
                  bundle.object(forInfoDictionaryKey: "SUPublicEDKey") as? String ==
                    Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String else { return nil }
            let build = MonitorBuild.read(id: bundle.bundleIdentifier, url: url)
            return build > current ? (url, build) : nil
        }.max { $0.1 < $1.1 }?.0
    }

    private static func isMonitor(_ app: NSRunningApplication) -> Bool {
        guard app.processIdentifier != getpid(), !app.isTerminated,
              let id = app.bundleIdentifier,
              id == MonitorBuild.releaseID || id == MonitorBuild.debugID else { return false }
        return app.executableURL?.lastPathComponent == "MacThermalMonitor" ||
            (app.executableURL == nil && app.bundleURL?.lastPathComponent == "Mac Thermal Monitor.app")
    }

    private func rank(_ app: NSRunningApplication) -> MonitorBuild {
        MonitorBuild.read(id: app.bundleIdentifier, url: app.bundleURL)
    }

    private func takeOwnership() -> Bool {
        var requested: pid_t?
        for _ in 0..<100 {
            if lock.claim(build) { return true }
            if let owner = lock.owner {
                guard owner.build < build else { return false }
                if requested != owner.pid, let app = NSRunningApplication(processIdentifier: owner.pid),
                   Self.isMonitor(app), app.terminate() { requested = owner.pid }
            }
            Thread.sleep(forTimeInterval: 0.05)
        }
        return false
    }

    private func reconcileLegacyApps() -> Bool {
        let peers = NSWorkspace.shared.runningApplications.filter(Self.isMonitor)
        guard !peers.contains(where: { rank($0) > build }) else { return false }
        for peer in peers { peer.terminate() }
        guard !peers.isEmpty else { return true }
        for _ in 0..<60 {
            if peers.allSatisfy({ $0.isTerminated }) { return true }
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05))
        }
        return false
    }
}
