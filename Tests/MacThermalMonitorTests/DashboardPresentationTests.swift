import SwiftUI
import XCTest
@testable import MacThermalMonitor

final class DashboardPresentationTests: XCTestCase {
    @MainActor
    func testMotionAndIntermediateDigits() {
        XCTAssertNil(MetricNumber.motion(isOpen: false, reduceMotion: false))
        XCTAssertNil(MetricNumber.motion(isOpen: true, reduceMotion: true))
        XCTAssertNotNil(MetricNumber.motion(isOpen: true, reduceMotion: false))
        var number = MetricNumber(animatableData: 90) { Text(String($0)) }
        number.animatableData = 75.5
        XCTAssertEqual(number.body, Text(verbatim: "75.5"))
    }

    func testMemoryFillStartsAtMeasuredFractionAcrossWindowLayouts() {
        var fill = UsageFill(animatableData: 0.5)
        for width: CGFloat in [184, 320, 184] {
            let track = CGRect(x: 0, y: 0, width: width, height: 7)
            XCTAssertEqual(fill.path(in: track).boundingRect.width, width / 2, accuracy: 0.01)
        }
        fill.animatableData = 0.6
        XCTAssertEqual(fill.path(in: CGRect(x: 0, y: 0, width: 200, height: 7)).boundingRect.width,
                       120, accuracy: 0.01)
    }

    @MainActor
    func testCalibratedGaugeBeforeOpeningDuringFirstSampleAndAfterBackgroundRefresh() async throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let now = Date()
        let samples = (1...15).map {
            ThermalSample(temperature: 40, date: now.addingTimeInterval(Double(-$0 * 3600)), gpuChecked: true)
        }
        let key = ThermalProfile.storageKey("first-frame")
        let history = try JSONEncoder().encode([samples, [], []])
        defaults.set(history, forKey: key)
        defaults.set(61, forKey: "sensor")
        let sampler = DashboardSampler(loadProfile: {
            ThermalProfile(hardwareKey: "first-frame", defaults: UserDefaults(suiteName: suite)!)
        }, temperature: { UserDefaults(suiteName: suite)?.double(forKey: "sensor") },
           gpuUsage: { UserDefaults(suiteName: suite)?.double(forKey: "gpu") })
        let model = DashboardModel(sampler: sampler)
        defer { model.setMenuOpen(false) }

        func check(_ expected: Double) {
            XCTAssertEqual(model.medianCPUCelsius, expected)
            XCTAssertEqual(model.comparison.scale.boundary(.yellow), 60)
            XCTAssertFalse(model.comparison.sustained)
            XCTAssertNil(model.highProcessorLoad)
        }
        func waitForTemperature(_ expected: Double) async throws {
            let limit = ProcessInfo.processInfo.isLowPowerModeEnabled ? 700 : 180
            for _ in 0..<limit {
                if model.medianCPUCelsius == expected { break }
                try await Task.sleep(nanoseconds: 20_000_000)
            }
            check(expected)
        }
        func open(from initial: Double, to next: Double) async throws {
            let opened = ProcessInfo.processInfo.systemUptime
            let gpu = try XCTUnwrap(model.gpuUsage)
            model.setMenuOpen(true)
            check(initial)
            XCTAssertEqual(model.gpuUsage, gpu)
            // Keep the prepared frame, then transition to measured values within the first second.
            var firstUpdate: TimeInterval?
            let updates = model.objectWillChange.first().sink {
                firstUpdate = ProcessInfo.processInfo.systemUptime - opened
            }
            defer { updates.cancel() }
            defaults.set(next, forKey: "sensor")
            defaults.set(1 - gpu, forKey: "gpu")
            try await waitForTemperature(next)
            XCTAssertTrue((0.1..<0.8).contains(try XCTUnwrap(firstUpdate)), "First update: \(String(describing: firstUpdate))")
            XCTAssertEqual(model.gpuUsage, 1 - gpu)
            XCTAssertNotNil(model.processorUsage)
            XCTAssertNil(model.comparison.load)
            defaults.set(gpu, forKey: "gpu")
            let changed = ProcessInfo.processInfo.systemUptime
            while model.gpuUsage != gpu && ProcessInfo.processInfo.systemUptime - changed < 1.5 {
                try await Task.sleep(nanoseconds: 20_000_000)
            }
            XCTAssertEqual(model.gpuUsage, gpu)
            XCTAssertNil(model.comparison.load)
        }
        try await waitForTemperature(61)
        XCTAssertTrue(model.prepared)
        try await open(from: 61, to: 64)
        defaults.set(59, forKey: "sensor")
        model.setMenuOpen(false)
        try await waitForTemperature(59)
        defaults.set(58, forKey: "sensor")
        try await waitForTemperature(58)
        try await open(from: 58, to: 72)
        XCTAssertEqual(defaults.data(forKey: key), history)
    }

    @MainActor
    func testWarmOpenAndRapidReopenKeepReadings() async throws {
        let model = DashboardModel()
        defer { model.setMenuOpen(false) }
        for _ in 0..<100 {
            if model.processorUsage != nil && model.memory != nil { break }
            try await Task.sleep(nanoseconds: 30_000_000)
        }
        let cpu = try XCTUnwrap(model.processorUsage)
        let memory = try XCTUnwrap(model.memory)
        let temperature = model.medianCPUCelsius
        for _ in 0..<3 {
            model.setMenuOpen(true)
            XCTAssertEqual(model.processorUsage, cpu)
            XCTAssertEqual(model.memory, memory)
            XCTAssertEqual(model.medianCPUCelsius, temperature)
            model.setMenuOpen(false)
        }
        model.setMenuOpen(true)
        try await Task.sleep(nanoseconds: 500_000_000)
        XCTAssertNotNil(model.processorUsage)
        XCTAssertNotNil(model.memory)
    }
}
