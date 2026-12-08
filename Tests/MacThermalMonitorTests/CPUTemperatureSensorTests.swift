import XCTest
@testable import MacThermalMonitor

final class CPUTemperatureSensorTests: XCTestCase {
    func testDecodesAppleSiliconAndIntelTemperatureFormats() {
        XCTAssertEqual(SMCTemperaturePayload.decode(type: "flt ", bytes: [0x00, 0x00, 0x4C, 0x42]), 51)
        XCTAssertEqual(SMCTemperaturePayload.decode(type: "sp78", bytes: [0x4B, 0x80]), 75.5)
        XCTAssertNil(SMCTemperaturePayload.decode(type: "sp78", bytes: [0xFF, 0x80]))
        XCTAssertNil(SMCTemperaturePayload.decode(type: "flt ", bytes: [0x00, 0x00, 0xC0, 0x7F]))
        XCTAssertNil(SMCTemperaturePayload.decode(type: "flt ", bytes: [0xFF, 0x00]))
        XCTAssertNil(SMCTemperaturePayload.decode(type: "ui16", bytes: [0x4B, 0x80]))
    }

    func testReadsCPUOnlyWithModelSpecificFallbacks() {
        let values: [String: Double] = ["Tp05": 51, "Te05": 54, "Tp1F": 40, "Tf04": 115, "Tg05": 120]
        XCTAssertEqual(CPUTemperatureSensor.readCPU(chipBrand: "Apple M3 Max") { values[$0] }, 54)
        XCTAssertEqual(CPUTemperatureSensor.readCPU(chipBrand: "Apple M3 Max") { $0 == "TCMz" ? 64 : values[$0] }, 64)
        XCTAssertNil(CPUTemperatureSensor.readCPU(chipBrand: "Apple M3 Max") { $0 == "Tp05" ? 40 : nil })
        XCTAssertNil(CPUTemperatureSensor.readCPU(chipBrand: "Apple Future") { values[$0] })
        XCTAssertEqual(CPUTemperatureSensor.readCPU(chipBrand: "Intel(R) Core(TM) i9") { $0 == "TC0D" ? 71 : nil }, 71)
    }
}
