import Darwin

/// Utilization over the interval between two sets of logical CPU counters.
struct CoreLoad {
    struct Reading {
        let peak: Double
        let usage: Double
    }

    private var previous: [integer_t]?

    mutating func sample() -> Reading? {
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        var cores: natural_t = 0
        var data: processor_info_array_t?
        var count: mach_msg_type_number_t = 0
        guard host_processor_info(host, PROCESSOR_CPU_LOAD_INFO, &cores, &data, &count) == KERN_SUCCESS,
              let data else {
            previous = nil
            return nil
        }
        defer {
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: data),
                          vm_size_t(Int(count) * MemoryLayout<integer_t>.stride))
        }
        guard cores > 0, Int(count) == Int(cores) * Int(CPU_STATE_MAX) else {
            previous = nil
            return nil
        }
        return observe(Array(UnsafeBufferPointer(start: data, count: Int(count))))
    }

    mutating func observe(_ ticks: [integer_t]) -> Reading? {
        defer { previous = ticks }
        let width = Int(CPU_STATE_MAX)
        guard let previous, previous.count == ticks.count, ticks.count % width == 0 else { return nil }
        var peak = 0.0
        var busyTicks: UInt64 = 0
        var allTicks: UInt64 = 0
        for base in stride(from: 0, to: ticks.count, by: width) {
            var busy: UInt64 = 0
            var total: UInt64 = 0
            for state in 0..<width {
                let index = base + state
                // Mach exposes unsigned 32-bit counters through a signed array.
                let delta = ticks[index] &- previous[index]
                guard delta >= 0 else { return nil } // counter reset
                total += UInt64(delta)
                if state != Int(CPU_STATE_IDLE) { busy += UInt64(delta) }
            }
            // A parked core may have no ticks. Require at least one measured core.
            guard total > 0 else { continue }
            peak = max(peak, Double(busy) / Double(total))
            busyTicks += busy
            allTicks += total
        }
        guard allTicks > 0 else { return nil }
        return Reading(peak: peak, usage: Double(busyTicks) / Double(allTicks))
    }
}
