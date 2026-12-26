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
            ])
        })
        let parts = entries.map { entry in
            let when = entry.lastSyncAt.map { String(context.stamp($0).prefix(16)).replacingOccurrences(of: "T", with: " ") }
            return "\(entry.label ?? entry.account.masked): \(when ?? "never synced")"
        }
        return Freshness(data: data, sentence: parts.isEmpty ? "" : "Last synced: \(parts.joined(separator: "; ")).")
    }
}
