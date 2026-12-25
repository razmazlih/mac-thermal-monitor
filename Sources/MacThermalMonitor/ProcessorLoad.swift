import Darwin

struct ProcessorLoad {
    private(set) var usage: Double?
    private var previousCPUTicks: host_cpu_load_info?
    private var consecutiveHighSamples = 0

    // Keep this short display-only window out of training and sustained-load alerts.
    static func previewUsage() async -> Double? {
        var cores = CoreLoad()
        _ = cores.sample()
        var preview = ProcessorLoad()
        _ = preview.sampleCPUUsage()
        // Consecutive Mach reads can return identical counters. Never infer zero load.
        for _ in 0..<6 {
            do { try await MonitorTimer.sleep(seconds: 0.2, tolerance: 0.03) } catch { return nil }
            if let usage = cores.sample()?.usage ?? preview.sampleCPUUsage() { return usage }
        }
        return nil
    }

    mutating func sampleSustainedLoad() -> Double? {
        usage = sampleCPUUsage()
        guard let usage, usage >= 0.8 else {
            consecutiveHighSamples = 0
            return nil
        }
        consecutiveHighSamples = min(2, consecutiveHighSamples + 1)
        return consecutiveHighSamples == 2 ? usage : nil
    }

    mutating func sampleCPUUsage() -> Double? {
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }

        var info = host_cpu_load_info()
        let expectedCount = MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size
        var count = mach_msg_type_number_t(expectedCount)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: expectedCount) { output in
                host_statistics(host, HOST_CPU_LOAD_INFO, output, &count)
            }
        }
        guard result == KERN_SUCCESS, count == expectedCount else {
            previousCPUTicks = nil
            return nil
        }

        let previous = previousCPUTicks
        previousCPUTicks = info
        guard let previous else { return nil }

        // Mach increments 32-bit counters. Wrapping subtraction handles rollover between samples.
        // The tuple follows CPU_STATE_USER, CPU_STATE_SYSTEM, CPU_STATE_IDLE, CPU_STATE_NICE.
        let user = UInt64(info.cpu_ticks.0 &- previous.cpu_ticks.0)
        let system = UInt64(info.cpu_ticks.1 &- previous.cpu_ticks.1)
        let idle = UInt64(info.cpu_ticks.2 &- previous.cpu_ticks.2)
        let nice = UInt64(info.cpu_ticks.3 &- previous.cpu_ticks.3)
        let busy = user + system + nice
        let total = busy + idle
        return total > 0 ? Double(busy) / Double(total) : nil
    }

}
