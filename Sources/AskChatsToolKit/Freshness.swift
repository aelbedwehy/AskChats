import AskChatsCore
import Foundation

/// How recent the archive is, which every answer read from it says.
struct Freshness {
    var data: JSONValue
    var sentence: String

    static func of(_ book: NumberBook, _ account: AccountID?, _ context: ToolContext) -> Freshness {
        let entries = book.entries.filter { account == nil || $0.account == account }
        let data = JSONValue.array(entries.map { entry in
            .record([
                "number": .string(entry.account.rawValue), "label": .text(entry.label),
                "last_sync_at": entry.lastSyncAt.map { .string(context.stamp($0)) } ?? .string("never"),
                "caught_up_at": entry.caughtUpAt.map { .string(context.stamp($0)) } ?? .string("unknown"),
            ])
        })
        let parts = entries.map { "\($0.label ?? $0.account.masked): \(asOf($0, context))" }
        return Freshness(data: data, sentence: parts.isEmpty ? "" : "Data as of: \(parts.joined(separator: "; ")).")
    }

    /// Only a sync that caught up vouches for everything up to its time.
    private static func asOf(_ entry: NumberBook.Entry, _ context: ToolContext) -> String {
        func short(_ date: Date) -> String {
            String(context.stamp(date).prefix(16)).replacingOccurrences(of: "T", with: " ")
        }
        guard let synced = entry.lastSyncAt else { return "never synced" }
        guard let caughtUp = entry.caughtUpAt else {
            return "not confirmed up to date (synced \(short(synced)), newer messages may be missing)"
        }
        guard caughtUp < synced else { return short(caughtUp) }
        return "\(short(caughtUp)) (synced again \(short(synced)) without catching up, newer messages may be missing)"
    }
}
