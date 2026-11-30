import AppKit
import Darwin

struct ProcessCPUUsage: Identifiable, Equatable {
    let id: pid_t
    let name: String
    // 1.0 means one core's worth of CPU time. Processes can use several cores.
    let cpuUsage: Double
    let startedAtSeconds: Int
    let startedAtMicroseconds: Int32

    var displayName: String {
        let localizedName = NSRunningApplication(processIdentifier: id)?.localizedName
        return localizedName ?? (name.isEmpty ? String(id) : name)
    }
}

struct ProcessMetricsSampler {
    private struct ProcessSample {
        let startTime: timeval
        let cpuTime: UInt64
    }

    private var previous: [pid_t: ProcessSample] = [:]
    private var previousTime: UInt64?

    mutating func reset() {
        previous.removeAll()
        previousTime = nil
    }

    mutating func sample() -> [ProcessCPUUsage]? {
        guard let processes = Self.processTable() else {
            reset()
            return nil
        }

        let uid = geteuid()
        let currentTime = mach_absolute_time()
        let elapsed = previousTime.map { currentTime - $0 }
        var current: [pid_t: ProcessSample] = [:]
        current.reserveCapacity(previous.count)
        var results: [ProcessCPUUsage] = []

        // macOS limits unprivileged task name ports to processes owned by this user.
        for process in processes where process.kp_eproc.e_ucred.cr_uid == uid {
            let info = process.kp_proc
            let pid = info.p_pid
            guard pid > 0, let cpuTime = Self.cpuTime(for: pid) else { continue }

            let startTime = info.p_un.__p_starttime
            current[pid] = ProcessSample(startTime: startTime, cpuTime: cpuTime)

            guard let elapsed, elapsed > 0,
                  let prior = previous[pid], cpuTime > prior.cpuTime,
                  startTime.tv_sec == prior.startTime.tv_sec,
                  startTime.tv_usec == prior.startTime.tv_usec else { continue }

            let usage = Double(cpuTime - prior.cpuTime) / Double(elapsed)
            let name = withUnsafeBytes(of: info.p_comm) { bytes in
                String(decoding: bytes.prefix(while: { $0 != 0 }), as: UTF8.self)
            }
            results.append(ProcessCPUUsage(id: pid, name: name, cpuUsage: usage,
                                           startedAtSeconds: startTime.tv_sec,
                                           startedAtMicroseconds: startTime.tv_usec))
        }

        previousTime = currentTime
        previous = current
        guard elapsed != nil, !current.isEmpty else { return nil }

        results.sort { lhs, rhs in
            lhs.cpuUsage == rhs.cpuUsage ? lhs.id < rhs.id : lhs.cpuUsage > rhs.cpuUsage
        }
        return results
    }

    private static func processTable() -> [kinfo_proc]? {
        var mib = [CTL_KERN, KERN_PROC, KERN_PROC_ALL]
        let mibCount = u_int(mib.count)
        let stride = MemoryLayout<kinfo_proc>.stride

        // The process table may grow between the size query and the read.
        for _ in 0..<3 {
            var size = 0
            guard sysctl(&mib, mibCount, nil, &size, nil, 0) == 0, size > 0 else { return nil }

            var table = [kinfo_proc](repeating: kinfo_proc(), count: size / stride + 32)
            size = table.count * stride
            let result = table.withUnsafeMutableBytes { bytes in
                sysctl(&mib, mibCount, bytes.baseAddress, &size, nil, 0)
            }

            if result == 0 {
                table.removeLast(table.count - size / stride)
                return table
            }
            guard errno == ENOMEM else { return nil }
        }
        return nil
    }

    private static func cpuTime(for pid: pid_t) -> UInt64? {
        var task = mach_port_name_t()
        guard task_name_for_pid(mach_task_self_, pid, &task) == KERN_SUCCESS, task != 0 else { return nil }
        defer { mach_port_deallocate(mach_task_self_, task) }

        var info = task_absolutetime_info_data_t()
        let expectedCount = MemoryLayout<task_absolutetime_info_data_t>.size / MemoryLayout<integer_t>.size
        var count = mach_msg_type_number_t(expectedCount)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: expectedCount) { output in
                task_info(task, task_flavor_t(TASK_ABSOLUTETIME_INFO), output, &count)
            }
        }
        guard result == KERN_SUCCESS, count == expectedCount else { return nil }

        return info.total_user + info.total_system
    }
}
