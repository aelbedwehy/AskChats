import AskChatsCore
import Foundation

/// Decides what a sync request means for each number, before anything is opened or read.
struct SyncPlan: Equatable {
    /// Who asked. The app's own timer is the most careful: it never asks questions or starts a closed browser often.
    /// `every` is how long ago the last attempt, or the last sync that caught up, must be.
    enum Trigger: Equatable { case user, agent, timer(now: Date, every: TimeInterval) }

    enum Decision: Equatable {
        case start(DetectedSource)
        case ask(DetectedSource)
        case off
        case failed(String)
        /// Nothing to do now, and nothing worth telling.
        case skip
    }

    /// Opening a closed browser by itself is acceptable once a day, not every few hours.
    static let quietAge: TimeInterval = 24 * 60 * 60

    static func decide(
        _ account: AccountID, summary: AccountSummary?, sources: [DetectedSource], trigger: Trigger, lastAttempt: Date? = nil
    ) -> Decision {
        let mode = summary?.mode ?? .ask
        guard mode != .never else { return .off }
        // A failing number counts from when it was last tried, or it would be tried at every check.
        let last = [summary?.caughtUpAt, lastAttempt].compactMap { $0 }.max() ?? .distantPast
        if case .timer(let now, let every) = trigger, mode == .ask || now.timeIntervalSince(last) < every { return .skip }
        guard let source = sources.best(for: account) else { return .failed(Strings.Failure.notOnThisMac(PhoneFormat.isolated(account))) }
        guard source.canSync else {
            return .failed(SourceError.notReady(source.readiness).localizedDescription)
        }
        if case .timer(let now, _) = trigger, source.readiness == .needsAppOpen,
           now.timeIntervalSince(last) < quietAge { return .skip }
        return mode == .automatic ? .start(source) : .ask(source)
    }
}
