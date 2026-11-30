import Darwin
import Foundation

struct CoolingWorkloadRanking {
    private struct Identity: Hashable {
        let pid: pid_t
        let seconds: Int
        let microseconds: Int32

        init(_ process: ProcessCPUUsage) {
            pid = process.id
            seconds = process.startedAtSeconds
            microseconds = process.startedAtMicroseconds
        }
    }

    private var recent: [[Identity: Double]] = []
    private var lastSampleAt: TimeInterval?

    mutating func rank(_ processes: [ProcessCPUUsage]?, at uptime: TimeInterval) -> [ProcessCPUUsage] {
        if let lastSampleAt, uptime - lastSampleAt > 7.5 { recent.removeAll() }
        lastSampleAt = uptime

        guard let processes else {
            recent.removeAll()
            return []
        }

        let busy = processes.filter { $0.cpuUsage >= 0.8 }
        recent.append(Dictionary(uniqueKeysWithValues: busy.map { (Identity($0), $0.cpuUsage) }))
        if recent.count > 3 { recent.removeFirst() }
        guard recent.count == 3 else { return [] }

        let ranked = busy.compactMap { process -> (process: ProcessCPUUsage, total: Double)? in
            let identity = Identity(process)
            guard let first = recent[0][identity], let second = recent[1][identity] else { return nil }
            return (process, first + second + process.cpuUsage)
        }
        return ranked.sorted { lhs, rhs in
            lhs.total == rhs.total ? lhs.process.id < rhs.process.id : lhs.total > rhs.total
        }.map(\.process)
    }
}

actor CoolingWorkloadSampler {
    private var sampler = ProcessMetricsSampler()
    private var ranking = CoolingWorkloadRanking()
    private var firstWorkloadAt: TimeInterval?

    func sample(hotSince: TimeInterval?) -> [ProcessCPUUsage] {
        let uptime = ProcessInfo.processInfo.systemUptime
        let ranked = ranking.rank(sampler.sample(), at: uptime)
        let eligible = ranked.lazy.filter(Self.isUserWorkload)
        guard let first = eligible.first else {
            firstWorkloadAt = nil
            return []
        }
        let since = firstWorkloadAt ?? uptime
        firstWorkloadAt = since
        guard let hotSince, uptime - max(since, hotSince) >= 30 else { return [first] }
        return Array(eligible.prefix(2))
    }

    private static func isUserWorkload(_ process: ProcessCPUUsage) -> Bool {
        guard process.id > 1, process.id != getpid() else { return false }
        var path = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
        guard proc_pidpath(process.id, &path, UInt32(path.count)) > 0 else { return false }
        let executable = String(cString: path)
        return !["/System/", "/usr/libexec/", "/usr/sbin/", "/sbin/"].contains(where: executable.hasPrefix)
    }
}
