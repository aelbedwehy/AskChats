import Foundation
import OldNumberCore

/// Turns a backup error into what happened and what to do next.
struct FailureAdvice: Equatable, Sendable {
    var message: String
    var nextStep: String

    init(_ error: any Error) {
        message = error.localizedDescription
        switch error {
        case is CancellationError:
            message = Strings.Failure.stopped
            nextStep = Strings.Failure.stoppedNext
        case SourceError.accountChanged:
            nextStep = Strings.Failure.accountChangedNext
        case SourceError.accountUnreadable:
            nextStep = Strings.Failure.unreadableNext
        case SourceError.notReady:
            nextStep = Strings.Failure.notReadyNext
        case SourceError.scriptFailed:
            nextStep = Strings.Failure.scriptNext
        case SourceError.unexpectedData:
            nextStep = Strings.Failure.dataNext
        case BackupError.approvalExpired:
            nextStep = Strings.Failure.expiredNext
        default:
            nextStep = Strings.Failure.generalNext
        }
    }
}
