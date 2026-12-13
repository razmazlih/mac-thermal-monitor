import Darwin
import IOKit

struct CPUTemperatureSensor {
    private let chipBrand = MacHardware.current.chip

    func sampleCelsius() -> Double? {
        guard let smc = AppleSMCSensors() else { return nil }
        return Self.readCPU(chipBrand: chipBrand, read: smc.readCelsius)
    }

    static func readCPU(chipBrand: String, read: (String) -> Double?) -> Double? {
        if chipBrand.hasPrefix("Intel") {
            // Prefer the package sensor, then the CPU die diode and its firmware variants.
            for key in ["TCAD", "TC0D", "TC0E", "TC0F"] {
                if let value = read(key) { return value }
            }
            return nil
        }

        guard chipBrand.hasPrefix("Apple "),
              let generation = chipBrand.split(separator: " ").dropFirst().first else { return nil }

        // TCMz is the Apple Silicon CPU die maximum. Older firmware may only
        // expose individual probes, with model-specific keys.
        // https://github.com/dkorunic/iSMC/blob/master/smc/sensors.go
        if let dieMaximum = read("TCMz") { return dieMaximum }

        let probeKeys: [String]
        switch generation {
        case "M1":
            probeKeys = ["Tp01", "Tp05", "Tp09", "Tp0D", "Tp0H", "Tp0L", "Tp0P", "Tp0T"]
        case "M2":
            probeKeys = ["Tp01", "Tp05", "Tp09", "Tp0D", "Tp0X", "Tp0b", "Tp0f", "Tp0j", "Tp1h", "Tp1p"]
        case "M3":
            probeKeys = ["Tp05", "Tp0D", "Tp0L", "Tp0b", "Tp0h", "Tp0n", "Tp1F", "Tp1R", "Te05", "Te0H", "Te0L", "Te0P", "Te0S"]
        case "M4":
            probeKeys = ["Tp01", "Tp05", "Tp09", "Tp0D", "Tp0V", "Tp0Y", "Tp0b", "Tp0e", "Te05", "Te09", "Te0H", "Te0S"]
        case "M5":
            probeKeys = ["Tp00", "Tp04", "Tp08", "Tp0C", "Tp0G", "Tp0K", "Tp0O", "Tp0R", "Tp0U", "Tp0X", "Tp0a", "Tp0d"]
        case "M6":
            probeKeys = ["Tp05", "Tp07", "Tp09", "Tp0b", "Tp0d", "Tp0g", "Tp0j", "Tp0m"]
        case "A18":
            probeKeys = ["Tp04", "Tp08", "Tp0C", "Tp0m", "Tp0q", "Te05", "Te0S"]
        default:
            return nil
        }
        // Some Apple Silicon cores report exactly 40 °C while clock-gated.
        return probeKeys.compactMap(read).filter { $0 != 40 }.max()
    }
}

enum SMCTemperaturePayload {
    static func decode(type: String, bytes: [UInt8]) -> Double? {
        let value: Double
        switch (type, bytes.count) {
        case ("flt ", 4):
            let bits = bytes.reversed().reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
            value = Double(Float(bitPattern: bits))
        case ("sp78", 2):
            let bits = (UInt16(bytes[0]) << 8) | UInt16(bytes[1])
            value = Double(Int16(bitPattern: bits)) / 256
        default:
            return nil
        }
        return (10...125).contains(value) ? value : nil
    }
}

final class AppleSMCSensors {
    // AppleSMC's undocumented 80-byte user-client message. The actions below
    // only request key metadata and read sensor bytes.
    private enum Message {
        static let byteCount = 80
        static let length = 28..<32
        static let type = 32..<36
        static let result = 40
        static let command = 42
        static let payload = 48
        static let readBytes: UInt8 = 5
        static let readKeyInfo: UInt8 = 9
        static let selector: UInt32 = 2
    }

    private let connection: io_connect_t

    init?() {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != IO_OBJECT_NULL else { return nil }
        defer { IOObjectRelease(service) }

        var connection: io_connect_t = IO_OBJECT_NULL
        guard IOServiceOpen(service, mach_task_self_, 0, &connection) == KERN_SUCCESS else { return nil }
        self.connection = connection
    }

    deinit {
        IOServiceClose(connection)
    }

    func readCelsius(_ key: String) -> Double? {
        guard let payload = read(key) else { return nil }
        return SMCTemperaturePayload.decode(type: payload.type, bytes: payload.bytes)
    }

    func readFanCount() -> Int? {
        guard let payload = read("FNum"), payload.type == "ui8 ", let count = payload.bytes.first,
              count != UInt8.max else { return nil }
        return Int(count)
    }

    private func read(_ key: String) -> (type: String, bytes: [UInt8])? {
        guard key.utf8.count == 4 else { return nil }
        var request = [UInt8](repeating: 0, count: Message.byteCount)
        request.replaceSubrange(0..<4, with: key.utf8.reversed())
        request[Message.command] = Message.readKeyInfo
        guard let info = exchange(request) else { return nil }

        let length = info[Message.length].reversed().reduce(0) { ($0 << 8) | Int($1) }
        let type = String(decoding: info[Message.type].reversed(), as: UTF8.self)
        guard (type == "flt " && length == 4) || (type == "sp78" && length == 2)
                || (type == "ui8 " && length == 1) else { return nil }

        request.replaceSubrange(Message.length, with: info[Message.length])
        request[Message.command] = Message.readBytes
        guard let response = exchange(request) else { return nil }
        let bytes = Array(response[Message.payload..<(Message.payload + length)])
        return (type, bytes)
    }

    private func exchange(_ request: [UInt8]) -> [UInt8]? {
        var response = [UInt8](repeating: 0, count: Message.byteCount)
        var count = response.count
        let result = IOConnectCallStructMethod(
            connection, Message.selector, request, request.count, &response, &count
        )
        guard result == KERN_SUCCESS, count == Message.byteCount, response[Message.result] == 0 else { return nil }
        return response
    }
}
