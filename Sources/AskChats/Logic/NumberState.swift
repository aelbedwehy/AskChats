import AskChatsCore
import Foundation

/// The one line that says where a number stands, in the sidebar, the header and the menu bar.
struct NumberState: Equatable {
    enum Tone: Equatable { case good, plain, busy, waiting, problem }

    var text: String
    var tone: Tone
    /// A second sentence, shown where there is room: how recent the data is, or what went wrong.
    var detail: String?

    /// Older than this, a number is no longer called up to date, only dated.
    static let freshFor: TimeInterval = 24 * 60 * 60

    var symbol: String {
        switch tone {
        case .good: "checkmark.circle.fill"
        case .plain: "clock"
        case .busy: "arrow.triangle.2.circlepath"
        case .waiting: "hand.raised.fill"
        case .problem: "exclamationmark.triangle.fill"
        }
    }

    static func of(
        lastSync: Date?, progress: SyncProgress?, isAsked: Bool, now: Date, calendar: Calendar = .current
    ) -> NumberState {
        if case .running(let step) = progress { return NumberState(text: Strings.Status.syncing(step), tone: .busy) }
        if isAsked || progress == .needsYes { return NumberState(text: Strings.Status.waitingForYou, tone: .waiting) }
        switch progress {
        case .waiting:
            return NumberState(text: Strings.Status.queued, tone: .busy)
        case .failed(let reason):
            return NumberState(text: reason, tone: .problem, detail: reason)
        case .done(let report) where !report.isUpToDate:
            let when = Strings.Status.ago(report.finishedAt, now: now, calendar: calendar)
            return NumberState(
                text: Strings.Status.maybeBehind(when), tone: .waiting,
                detail: Strings.Status.behindDetail(report.newestMessageAt, calendar: calendar))
        case .off where lastSync == nil:
            return NumberState(text: Strings.Status.off, tone: .plain)
        default:
            break
        }
        guard let lastSync else { return NumberState(text: Strings.Status.never, tone: .plain) }
        let when = Strings.Status.ago(lastSync, now: now, calendar: calendar)
        return now.timeIntervalSince(lastSync) < freshFor
            ? NumberState(text: Strings.Status.upToDate(when), tone: .good)
            : NumberState(text: Strings.Status.synced(when), tone: .plain)
    }
}

extension SyncMode {
    var title: String {
        switch self {
        case .automatic: Strings.Mode.automatic
        case .ask: Strings.Mode.ask
        case .never: Strings.Mode.never
        }
    }

    /// The small mark beside a number.
    var symbol: String {
        switch self {
        case .automatic: "arrow.triangle.2.circlepath"
        case .ask: "hand.raised"
        case .never: "nosign"
        }
    }

    var help: String {
        switch self {
        case .automatic: Strings.Mode.automaticHelp
        case .ask: Strings.Mode.askHelp
        case .never: Strings.Mode.neverHelp
        }
    }
}
