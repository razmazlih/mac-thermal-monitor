import Darwin
import Foundation

struct SystemMemoryUsage: Equatable {
    let usedBytes: UInt64
    let totalBytes: UInt64

    var fraction: Double { Double(usedBytes) / Double(totalBytes) }

    init?(pages: vm_statistics64_data_t, pageSize: UInt64, totalBytes: UInt64) {
        guard pageSize > 0, totalBytes > 0 else { return nil }

        // Approximate Activity Monitor's Memory Used: non-purgeable anonymous pages,
        // wired pages, and the physical pages occupied by the compressor.
        let anonymousPages = UInt64(pages.internal_page_count)
        let purgeablePages = UInt64(pages.purgeable_count)
        let appPages = anonymousPages - min(anonymousPages, purgeablePages)
        let usedPages = appPages + UInt64(pages.wire_count) + UInt64(pages.compressor_page_count)
        let (bytes, overflow) = usedPages.multipliedReportingOverflow(by: pageSize)
        guard !overflow else { return nil }

        self.usedBytes = min(bytes, totalBytes)
        self.totalBytes = totalBytes
    }

    static func current() -> SystemMemoryUsage? {
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }

        var pageSize: vm_size_t = 0
        guard host_page_size(host, &pageSize) == KERN_SUCCESS else { return nil }

        var pages = vm_statistics64_data_t()
        let wordSize = MemoryLayout<integer_t>.size
        // The required fields predate swapped_count. Request VM statistics revision 1
        // so older macOS versions can return the same counters as newer SDKs.
        guard let lastOffset = MemoryLayout<vm_statistics64_data_t>.offset(of: \.total_uncompressed_pages_in_compressor) else {
            return nil
        }
        let requestedCount = (lastOffset + MemoryLayout<UInt64>.size) / wordSize
        var count = mach_msg_type_number_t(requestedCount)
        let result = withUnsafeMutablePointer(to: &pages) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: requestedCount) { output in
                host_statistics64(host, HOST_VM_INFO64, output, &count)
            }
        }
        guard result == KERN_SUCCESS, count == requestedCount else { return nil }

        return SystemMemoryUsage(
            pages: pages, pageSize: UInt64(pageSize), totalBytes: ProcessInfo.processInfo.physicalMemory
        )
    }
}
