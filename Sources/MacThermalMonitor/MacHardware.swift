import Darwin
import Foundation

struct MacHardware: Sendable {
    let model: String
    let chip: String
    let physicalCores: Int
    let logicalCores: Int
    let fanCount: Int?

    static let current = MacHardware(
        model: text("hw.model") ?? "Mac",
        chip: text("machdep.cpu.brand_string") ?? "מעבד לא מזוהה",
        physicalCores: coreCount("hw.physicalcpu_max") ?? 0,
        logicalCores: coreCount("hw.logicalcpu_max") ?? ProcessInfo.processInfo.processorCount,
        fanCount: AppleSMCSensors()?.readFanCount()
    )

    // The hardware class, never a serial number, UUID or user-defined computer name.
    // Transient fan read failures must not invalidate the local history.
    var profileKey: String {
        "\(model)|\(chip)|\(physicalCores)|\(logicalCores)"
    }

    var coolingDescription: String {
        switch fanCount {
        case nil: "סוג הקירור לא זמין"
        case 0: "קירור ללא מאווררים"
        case 1: "מאוורר אחד"
        case let count?: "\(count) מאווררים"
        }
    }

    private static func text(_ name: String) -> String? {
        var bytes = [UInt8](repeating: 0, count: 256)
        var size = bytes.count
        guard sysctlbyname(name, &bytes, &size, nil, 0) == 0, size > 1 else { return nil }
        let value = String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }

    private static func coreCount(_ name: String) -> Int? {
        var value: Int32 = 0
        var size = MemoryLayout.size(ofValue: value)
        guard sysctlbyname(name, &value, &size, nil, 0) == 0, value > 0 else { return nil }
        return Int(value)
    }
}
