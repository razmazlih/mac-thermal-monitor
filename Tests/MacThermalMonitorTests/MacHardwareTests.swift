import XCTest
@testable import MacThermalMonitor

final class MacHardwareTests: XCTestCase {
    func testHardwareClassSeparatesModelChipAndCoreConfigurations() {
        let reference = fixture().profileKey
        XCTAssertNotEqual(reference, fixture(model: "Mac15,7").profileKey)
        XCTAssertNotEqual(reference, fixture(chip: "Apple M3 Pro").profileKey)
        XCTAssertNotEqual(reference, fixture(physical: 14).profileKey)
        XCTAssertNotEqual(reference, fixture(logical: 32).profileKey)
        XCTAssertEqual(reference, fixture(fans: nil).profileKey)
    }

    func testCoolingUsesReportedFanCountAndDistinguishesUnavailableFromZero() {
        XCTAssertEqual(fixture(fans: nil).coolingDescription, "סוג הקירור לא זמין")
        XCTAssertEqual(fixture(fans: 0).coolingDescription, "קירור ללא מאווררים")
        XCTAssertEqual(fixture(fans: 1).coolingDescription, "מאוורר אחד")
        XCTAssertEqual(fixture(fans: 2).coolingDescription, "2 מאווררים")
    }

    private func fixture(model: String = "Mac15,9", chip: String = "Apple M3 Max",
                         physical: Int = 16, logical: Int = 16, fans: Int? = 2) -> MacHardware {
        MacHardware(model: model, chip: chip, physicalCores: physical, logicalCores: logical, fanCount: fans)
    }
}
