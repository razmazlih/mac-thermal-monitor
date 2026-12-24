import Sparkle
import XCTest
@testable import MacThermalMonitor

final class InlineUpdateDriverTests: XCTestCase {
    @MainActor
    func testSeparateFeedRequestsPreserveTheEndpoint() throws {
        let url = try XCTUnwrap(URL(string: "https://example.org/latest/appcast.xml?channel=stable"))
        let first = try XCTUnwrap(UpdateInstaller.freshFeed(url))
        let second = try XCTUnwrap(UpdateInstaller.freshFeed(url))
        XCTAssertNotEqual(first, second)
        for request in [first, second] {
            let parts = try XCTUnwrap(URLComponents(string: request))
            XCTAssertEqual(parts.scheme, url.scheme)
            XCTAssertEqual(parts.host, url.host)
            XCTAssertEqual(parts.path, url.path)
            XCTAssertEqual(parts.queryItems?.first, URLQueryItem(name: "channel", value: "stable"))
            XCTAssertEqual(parts.queryItems?.last?.name, "check")
        }
    }

    @MainActor
    func testOneClickInstallsAndRestoresButtonAfterNoUpdate() {
        let driver = InlineUpdateDriver()
        driver.manual = true
        var status = UpdateStatus.idle
        driver.report = { status = $0 }
        driver.showUserInitiatedUpdateCheck { XCTFail("Unexpected cancellation") }
        XCTAssertTrue(status.busy)
        XCTAssertEqual(driver.choice(informational: false, major: false, stage: .notDownloaded), .install)
        XCTAssertEqual(status, .downloading)
        driver.showReady { XCTAssertEqual($0, .install) }
        XCTAssertEqual(status, .installing)
        driver.dismissUpdateInstallation()
        driver.manual = true
        driver.showUpdateNotFoundWithError(NSError(domain: SUSparkleErrorDomain, code: 1001)) {}
        XCTAssertFalse(driver.manual)
        XCTAssertFalse(status.busy)
        XCTAssertTrue(status.message.contains("אין עדכון נוסף"))
        XCTAssertFalse(driver.automatic)
    }

    @MainActor
    func testManualRequestDoesNotEnableFutureChecksOrSendProfile() throws {
        let driver = InlineUpdateDriver()
        driver.manual = true
        var response: SUUpdatePermissionResponse?
        driver.show(SPUUpdatePermissionRequest(systemProfile: [])) { response = $0 }
        let permission = try XCTUnwrap(response)
        XCTAssertFalse(permission.automaticUpdateChecks)
        XCTAssertEqual(permission.automaticUpdateDownloading?.boolValue, false)
        XCTAssertFalse(permission.sendSystemProfile)
        XCTAssertEqual(driver.choice(informational: false, major: false, stage: .notDownloaded), .install)
        driver.dismissUpdateInstallation()
        XCTAssertEqual(driver.choice(informational: false, major: false, stage: .notDownloaded), .dismiss)
    }

    @MainActor
    func testSpecialUpdatesNeverInstallSilently() {
        for automatic in [false, true] {
            for stage: SPUUserUpdateStage in [.notDownloaded, .downloaded, .installing] {
                let driver = InlineUpdateDriver()
                driver.automatic = automatic
                driver.manual = !automatic
                XCTAssertEqual(driver.choice(informational: true, major: false, stage: stage), .dismiss)
                driver.manual = !automatic
                XCTAssertEqual(driver.choice(informational: false, major: true, stage: stage), .dismiss)
            }
        }
    }

    @MainActor
    func testAutomaticInstallationRechecksConsentAndNeverRetriesQuit() {
        let driver = InlineUpdateDriver()
        driver.automatic = true
        var choices: [SPUUserUpdateChoice] = []
        XCTAssertEqual(driver.choice(informational: false, major: false, stage: .downloaded), .install)
        driver.showReady { choices.append($0) }
        driver.showInstallingUpdate(withApplicationTerminated: false) { XCTFail("Unexpected second quit") }
        driver.automatic = false
        driver.showReady { choices.append($0) }
        XCTAssertEqual(choices, [.install, .skip])
    }

    @MainActor
    func testTerminalCallbacksAcknowledgeOnceAndKeepDistinctResults() {
        let driver = InlineUpdateDriver()
        var statuses: [UpdateStatus] = []
        driver.report = { statuses.append($0) }
        var acknowledgements = 0
        for reason in [SPUNoUpdateFoundReason.onLatestVersion, .systemIsTooOld] {
            let error = NSError(domain: SUSparkleErrorDomain, code: 1001,
                                userInfo: [SPUNoUpdateFoundReasonKey: reason.rawValue])
            driver.showUpdateNotFoundWithError(error) { acknowledgements += 1 }
        }
        driver.showUpdaterError(URLError(.notConnectedToInternet)) { acknowledgements += 1 }
        driver.showUpdateInstalledAndRelaunched(true) { acknowledgements += 1 }
        driver.dismissUpdateInstallation()
        XCTAssertEqual(acknowledgements, 4)
        XCTAssertEqual(statuses, [.current, .failed, .failed, .installed])
    }
}
