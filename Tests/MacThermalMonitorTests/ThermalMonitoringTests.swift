import AppKit
import SwiftUI
import XCTest
@testable import MacThermalMonitor

final class ThermalMonitoringTests: XCTestCase {
    func testFourSystemStatesHaveDistinctAvailableSymbolsAndColors() {
        let cases: [(ProcessInfo.ThermalState, ThermalLevel, String, Bool)] = [
            (.nominal, .nominal, "תקין", false),
            (.fair, .fair, "מעט מוגבר", false),
            (.serious, .serious, "גבוה", true),
            (.critical, .critical, "קריטי", true),
        ]
        var symbols = Set<String>()
        var colors = Set<Color>()
        for (systemState, expectedLevel, title, isHot) in cases {
            let level = ThermalLevel(systemState)
            XCTAssertEqual(level, expectedLevel)
            XCTAssertEqual(level.title, title)
            XCTAssertEqual(level.isHot, isHot)
            XCTAssertTrue(symbols.insert(level.symbolName).inserted)
            XCTAssertTrue(colors.insert(level.color).inserted)
            XCTAssertNotNil(NSImage(systemSymbolName: level.symbolName, accessibilityDescription: nil))
        }
    }

    func testThermalCheckIntervalFollowsCurrentLevel() {
        XCTAssertEqual(ThermalLevel.nominal.checkInterval, 300)
        for level in [ThermalLevel.fair, .serious, .critical, .unknown] {
            XCTAssertEqual(level.checkInterval, 60)
        }
    }

    func testSustainedHeatAndCriticalEscalationAreEachReportedOnce() {
        var policy = ThermalAlertPolicy()
        XCTAssertEqual(update(&policy, .nominal, at: 0), .init())
        XCTAssertEqual(update(&policy, .serious, at: 1), .init(nextCheckAfter: 60))
        XCTAssertEqual(update(&policy, .serious, at: 60), .init(nextCheckAfter: 1))
        XCTAssertEqual(update(&policy, .serious, at: 61), .init(alert: .sustainedHeat))
        XCTAssertEqual(update(&policy, .serious, at: 62), .init())
        XCTAssertEqual(update(&policy, .critical, at: 63), .init(alert: .critical))
        XCTAssertEqual(update(&policy, .serious, at: 64), .init())
        XCTAssertEqual(update(&policy, .critical, at: 65), .init())
    }

    func testCriticalAtStartIsImmediateAndRecoveryAllowsNextEpisode() {
        var policy = ThermalAlertPolicy()
        XCTAssertEqual(update(&policy, .critical, at: 1), .init(alert: .critical))
        XCTAssertEqual(update(&policy, .serious, at: 100), .init())
        XCTAssertEqual(update(&policy, .fair, at: 101), .init())
        XCTAssertEqual(update(&policy, .serious, at: 110), .init(nextCheckAfter: 60))
        XCTAssertEqual(update(&policy, .serious, at: 170), .init(alert: .sustainedHeat))
        XCTAssertEqual(update(&policy, .nominal, at: 171), .init())
        XCTAssertEqual(update(&policy, .critical, at: 172), .init(alert: .critical))
    }

    func testDurationChangesAndPermissionDoNotRestartTheEpisode() {
        var policy = ThermalAlertPolicy()
        XCTAssertEqual(update(&policy, .serious, at: 0, alertsActive: false), .init())
        XCTAssertEqual(update(&policy, .serious, at: 45), .init(nextCheckAfter: 15))
        XCTAssertEqual(update(&policy, .serious, at: 55, sustainedSeconds: 120), .init(nextCheckAfter: 65))
        XCTAssertEqual(update(&policy, .serious, at: 70, sustainedSeconds: 60), .init(alert: .sustainedHeat))
        XCTAssertEqual(update(&policy, .serious, at: 71, alertsActive: false), .init())
        XCTAssertEqual(update(&policy, .serious, at: 72), .init())
    }

    private func update(
        _ policy: inout ThermalAlertPolicy,
        _ level: ThermalLevel,
        at uptime: TimeInterval,
        sustainedSeconds: TimeInterval = 60,
        alertsActive: Bool = true
    ) -> ThermalAlertPolicy.Decision {
        policy.update(
            level: level,
            uptime: uptime,
            sustainedSeconds: sustainedSeconds,
            alertsActive: alertsActive
        )
    }
}

extension ThermalMonitoringTests {
    func testMonitorSymbolsResolveAndEachBandHasOneDistinctMeaning() {
        for symbol in MonitorSymbol.allCases {
            XCTAssertNotNil(NSImage(systemSymbolName: symbol.rawValue, accessibilityDescription: nil), symbol.rawValue)
        }
        let scale = TemperatureScale()
        let readings: [Double?] = [nil, 64.9, 65, 80, 105]
        XCTAssertEqual(readings.map { MonitorSymbol.temperature(scale.band(for: $0)) },
                       [.noTemperature, .cool, .warm, .hot, .veryHot])
        XCTAssertEqual(ThermalLevel.nominal.symbol, .systemNormal)
        XCTAssertEqual(ThermalLevel.unknown.symbol, .systemUnavailable)
    }
}
