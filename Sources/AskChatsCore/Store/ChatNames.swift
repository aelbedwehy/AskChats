import Foundation

/// How good a chat or contact name is. A weaker name never replaces a stronger one.
enum NameRank: Int, Comparable {
    case none, number, real

    static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }

    private static let numberCharacters = CharacterSet(charactersIn: "0123456789٠١٢٣٤٥٦٧٨٩+-() .\u{00A0}\u{200E}\u{200F}\u{202A}\u{202C}…")
    private static let idSuffixes = ["@c.us", "@s.whatsapp.net", "@lid", "@g.us", "@newsletter", "@broadcast"]

    init(_ name: String?, id: String) {
        guard let name = name?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty,
              name != id, !Self.idSuffixes.contains(where: name.hasSuffix) else {
            self = .none
            return
        }
        self = name.unicodeScalars.allSatisfy(Self.numberCharacters.contains) ? .number : .real
    }

    /// The stronger of two names. Between equals, the newer one wins.
    static func pick(existing: String?, incoming: String?, id: String, incomingIsOlder: Bool) -> String? {
        let old = NameRank(existing, id: id), new = NameRank(incoming, id: id)
        if new > old { return incoming }
        if new == old, new > .none, !incomingIsOlder { return incoming }
        return existing.nonEmpty ?? incoming.nonEmpty
    }
}

extension ChatKind {
    static func guessed(from chatID: String) -> ChatKind {
        if chatID.hasSuffix("@g.us") { return .group }
        if chatID.hasSuffix("@newsletter") { return .channel }
        if chatID.hasSuffix("@broadcast") { return .broadcast }
        if ["@c.us", "@s.whatsapp.net", "@lid"].contains(where: chatID.hasSuffix) { return .person }
        return .other
    }
}
