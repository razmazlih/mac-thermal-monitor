import Foundation
import Sparkle

/// Sparkle owns verification and installation. Only the settings view presents progress.
@MainActor
final class InlineUpdateDriver: NSObject, SPUUserDriver {
    var report: (UpdateStatus) -> Void = { _ in }
    var automatic = false
    var manual = false

    func show(_ request: SPUUpdatePermissionRequest, reply: @escaping (SUUpdatePermissionResponse) -> Void) {
        reply(SUUpdatePermissionResponse(automaticUpdateChecks: automatic,
                                         automaticUpdateDownloading: NSNumber(value: automatic),
                                         sendSystemProfile: false))
    }

    func showUserInitiatedUpdateCheck(cancellation: @escaping () -> Void) {
        report(.checking)
    }

    func showUpdateFound(with item: SUAppcastItem, state: SPUUserUpdateState,
                         reply: @escaping (SPUUserUpdateChoice) -> Void) {
        reply(choice(informational: item.isInformationOnlyUpdate, major: item.isMajorUpgrade, stage: state.stage))
    }

    func choice(informational: Bool, major: Bool, stage: SPUUserUpdateStage) -> SPUUserUpdateChoice {
        guard manual || automatic else {
            report(.idle)
            return .dismiss
        }
        guard !informational, !major else {
            manual = false
            report(.failed)
            return .dismiss
        }
        report(stage == .notDownloaded ? .downloading : .installing)
        return .install
    }

    func showUpdateReleaseNotes(with downloadData: SPUDownloadData) {}
    func showUpdateReleaseNotesFailedToDownloadWithError(_ error: Error) {}

    func showUpdateNotFoundWithError(_ error: Error, acknowledgement: @escaping () -> Void) {
        manual = false
        let code = (error as NSError).userInfo[SPUNoUpdateFoundReasonKey] as? NSNumber
        switch code.flatMap({ SPUNoUpdateFoundReason(rawValue: $0.int32Value) }) {
        case .systemIsTooOld, .systemIsTooNew, .hardwareDoesNotSupportARM64:
            report(.failed)
        default:
            report(.current)
        }
        acknowledgement()
    }

    func showUpdaterError(_ error: Error, acknowledgement: @escaping () -> Void) {
        manual = false
        report(.failed)
        acknowledgement()
    }

    func showDownloadInitiated(cancellation: @escaping () -> Void) { report(.downloading) }
    func showDownloadDidReceiveExpectedContentLength(_ expectedContentLength: UInt64) {}
    func showDownloadDidReceiveData(ofLength length: UInt64) {}
    func showDownloadDidStartExtractingUpdate() { report(.installing) }
    func showExtractionReceivedProgress(_ progress: Double) {}

    func showReady(toInstallAndRelaunch reply: @escaping (SPUUserUpdateChoice) -> Void) {
        guard manual || automatic else {
            report(.idle)
            // At this stage dismiss would still install on quit. Skip cancels only this attempt.
            reply(.skip)
            return
        }
        report(.installing)
        reply(.install)
    }

    func showInstallingUpdate(withApplicationTerminated applicationTerminated: Bool,
                              retryTerminatingApplication: @escaping () -> Void) {
        // Sparkle already sent a quit event. Never loop if termination was deferred.
        report(.installing)
    }

    func showUpdateInstalledAndRelaunched(_ relaunched: Bool, acknowledgement: @escaping () -> Void) {
        manual = false
        report(.installed)
        acknowledgement()
    }

    func dismissUpdateInstallation() {
        manual = false
    }
}
