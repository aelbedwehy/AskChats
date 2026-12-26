import CryptoKit
import Foundation
import GRDB

/// An archived chat that an export could belong to.
public struct PhoneExportChatMatch: Hashable, Sendable, Identifiable {
    public enum Reason: String, Sendable { case phoneNumber, contact, chatName }
    public var id: String
    public var name: String
    public var reason: Reason
}

/// The chats and contacts of one number, for placing an export.
struct ExportDirectory {
    struct Entry {
        var id: String
        var kind: ChatKind
        var name: String
    }

    var chats: [Entry]
    var contacts: [Contact]

    /// Real chats that fit; earlier imports only when no real one does.
    func matches(name: String, isGroup: Bool) -> [PhoneExportChatMatch] {
        let key = ExportText.nameKey(name)
        let byID = Dictionary(chats.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var found: [PhoneExportChatMatch] = []
        var seen: Set<String> = []
        func add(_ id: String, _ reason: PhoneExportChatMatch.Reason) {
            guard let chat = byID[id], (chat.kind == .group) == isGroup, seen.insert(id).inserted else { return }
            found.append(PhoneExportChatMatch(id: id, name: chat.name, reason: reason))
        }
        if !isGroup {
            if let digits = ExportText.phoneDigits(name) { add(digits + "@c.us", .phoneNumber) }
            for target in contactTargets(name: name) { add(target, .contact) }
        }
        for chat in chats where !ImportedMessage.isImported(chatID: chat.id) && ExportText.nameKey(chat.name) == key {
            add(chat.id, .chatName)
        }
        if found.isEmpty {
            for chat in chats where ImportedMessage.isImported(chatID: chat.id) && ExportText.nameKey(chat.name) == key {
                add(chat.id, .chatName)
            }
        }
        return found
    }

    /// The chat IDs the contacts with this name stand for.
    func contactTargets(name: String, isSame: ((String) -> Bool)? = nil) -> Set<String> {
        let key = ExportText.nameKey(name)
        let isSame = isSame ?? { ExportText.nameKey($0) == key }
        return Set(contacts.compactMap { contact in
            guard let saved = contact.name, isSame(saved) else { return nil }
            if let phone = contact.phone.flatMap(ExportText.phoneDigits) { return phone + "@c.us" }
            return WhatsAppID.normalized(contact.id)
        })
    }

    /// Where an export goes when the user did not pick a chat.
    func chatID(name: String, isGroup: Bool) -> String {
        let found = matches(name: name, isGroup: isGroup)
        if found.count == 1 { return found[0].id }
        if !isGroup, found.isEmpty {
            if let digits = ExportText.phoneDigits(name) { return digits + "@c.us" }
            let targets = contactTargets(name: name)
            if targets.count == 1, let target = targets.first { return target }
        }
        return Self.newChatID(name)
    }

    /// Stable for one shown name.
    static func newChatID(_ name: String) -> String {
        ImportedMessage.stanzaPrefix + hash(ExportText.nameKey(name)) + ImportedMessage.chatSuffix
    }

    static func hash(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).prefix(16).map { String(format: "%02x", $0) }.joined()
    }

    static func load(_ db: Database, account: AccountID) throws -> ExportDirectory {
        var names = NameDirectory(db: db)
        let chats = try Row.fetchAll(db, sql: "SELECT id, kind, name FROM chat WHERE account = ?",
                                     arguments: [account.rawValue]).map { row in
            let id: String = row["id"]
            return Entry(id: id, kind: ChatKind(rawValue: row["kind"]) ?? .other,
                         name: try names.chatName(account: account.rawValue, id: id, stored: row["name"]))
        }
        let contacts = try Row.fetchAll(db, sql: "SELECT id, phone, name FROM contact WHERE account = ?",
                                        arguments: [account.rawValue]).map {
            Contact(id: $0["id"], phone: $0["phone"], name: $0["name"])
        }
        return ExportDirectory(chats: chats, contacts: contacts)
    }
}

extension ArchiveStore {
    func phoneExportDirectory(account: AccountID) throws -> ExportDirectory {
        try database.read { try ExportDirectory.load($0, account: account) }
    }

    /// The names that were the user's own in earlier imports.
    func phoneExportOwnerNames() throws -> [(account: AccountID, name: String)] {
        try database.read { db in
            try Row.fetchAll(db, sql: """
                SELECT DISTINCT account, senderName FROM message
                WHERE isFromMe AND senderName IS NOT NULL AND stanzaID >= ? AND stanzaID < ?
                """, arguments: [ImportedMessage.stanzaPrefix, ImportedMessage.stanzaEnd]).compactMap { row in
                AccountID(rawValue: row["account"]).map { ($0, row["senderName"]) }
            }
        }
    }
}
