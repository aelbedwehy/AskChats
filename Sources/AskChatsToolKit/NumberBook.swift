import AskChatsCore
import Foundation

/// Finds one of the owner's numbers from what was typed: the whole number, its last digits or its label.
struct NumberBook: Sendable {
    struct Entry: Sendable {
        var account: AccountID
        var label: String?
        var mode: SyncMode = .ask
        var lastSyncAt: Date?
        /// The last sync that had everything WhatsApp had.
        var caughtUpAt: Date?

        /// Safe for an error message.
        var short: String { [label, account.masked].compactMap { $0 }.joined(separator: " ") }
    }

    var entries: [Entry]

    static func of(_ store: ArchiveStore) throws -> NumberBook {
        NumberBook(entries: try store.accounts().map {
            Entry(
                account: $0.id, label: $0.label, mode: $0.mode, lastSyncAt: $0.lastBackupAt, caughtUpAt: $0.caughtUpAt)
        })
    }

    /// Empty while there is no archive.
    static func archived(_ context: ToolContext) throws -> NumberBook {
        context.hasArchive ? try of(context.openStore()) : NumberBook(entries: [])
    }

    func label(_ account: AccountID) -> String? { entries.first { $0.account == account }?.label }

    /// `nil` when nothing matches; throws when several do.
    func find(_ query: String) throws -> AccountID? {
        let typed = Period.western(query.trimmingCharacters(in: .whitespacesAndNewlines))
        let punctuation = CharacterSet(charactersIn: "+-() .…\u{200E}\u{200F}\u{00A0}")
        let isNumber = !typed.isEmpty && typed.unicodeScalars.allSatisfy { ("0"..."9").contains($0) || punctuation.contains($0) }
        var matches: [Entry] = []
        if isNumber {
            let digits = String(typed.filter { ("0"..."9").contains($0) })
            if let exact = entries.first(where: { $0.account.rawValue == digits }) { return exact.account }
            matches = entries.filter { Self.ends($0.account.rawValue, with: digits) }
        }
        return try one(matches.isEmpty ? labelled(typed) : matches)
    }

    /// Whether `number` ends with the digits typed. They are tried as typed first, because a number's last
    /// digits may start with zeros, then without them, because 010… and 0020… are stored with the country code.
    static func ends(_ number: String, with digits: String) -> Bool {
        if digits.count >= 3, number.hasSuffix(digits) { return true }
        let national = digits.drop { $0 == "0" }
        return national.count >= 7 && number.hasSuffix(national)
    }

    /// Like `find`, but an unknown number is refused with the known ones listed.
    func resolve(_ query: String) throws -> AccountID {
        if let found = try find(query) { return found }
        let known = entries.map(\.short).joined(separator: ", ")
        throw ToolError.notFound(
            "No number matches. " + (known.isEmpty ? "Connect a number in AskChats first." : "Known numbers: \(known)."))
    }

    /// A whole number with its country code, for one the archive has not seen yet.
    static func whole(_ query: String) -> AccountID? {
        let typed = Period.western(query).filter { !" +-()".contains($0) }
        let digits = typed.hasPrefix("00") ? String(typed.dropFirst(2)) : typed
        guard digits.count >= 11, !digits.hasPrefix("0") else { return nil }
        return AccountID(rawValue: digits)
    }

    private func labelled(_ query: String) -> [Entry] {
        let wanted = Self.folded(query)
        guard !wanted.isEmpty else { return [] }
        let exact = entries.filter { Self.folded($0.label ?? "") == wanted }
        return exact.isEmpty ? entries.filter { Self.folded($0.label ?? "").contains(wanted) } : exact
    }

    private func one(_ matches: [Entry]) throws -> AccountID? {
        guard matches.count > 1 else { return matches.first?.account }
        let choices = matches.map(\.short).joined(separator: ", ")
        throw ToolError(.ambiguous, "Several numbers match: \(choices). Give more digits or the whole label.")
    }

    static func folded(_ text: String) -> String {
        let plain = text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
        let letters: [Character: Character] = ["أ": "ا", "إ": "ا", "آ": "ا", "ى": "ي", "ة": "ه"]
        return String(plain.map { letters[$0] ?? $0 }).replacingOccurrences(of: "\u{0640}", with: "")
    }
}

extension ToolContext {
    /// The number named by `number`, or `nil` for all of them.
    func account(_ arguments: Arguments, _ book: NumberBook) throws -> AccountID? {
        try arguments.string("number").map(book.resolve)
    }
}
