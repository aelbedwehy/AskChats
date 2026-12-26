import Foundation
import GRDB

/// Finds names saved in contacts, remembering them for the length of one read.
struct NameDirectory {
    let db: Database
    private var cache: [String: Entry] = [:]

    private struct Entry {
        var name: String?
        var phone: String?
    }

    init(db: Database) { self.db = db }

    /// The contact's own name, or one saved for the same phone under another ID.
    private mutating func entry(account: String, id: String) throws -> Entry {
        let cacheKey = account + "\u{0}" + id
        if let cached = cache[cacheKey] { return cached }
        let own = try db.cachedStatement(sql: "SELECT name, phone FROM contact WHERE account = ? AND id = ?")
        let row = try Row.fetchOne(own, arguments: [account, id])
        var entry = Entry(name: row?["name"], phone: row?["phone"])
        if NameRank(entry.name, id: id) != .real, let phone = entry.phone {
            let shared = try db.cachedStatement(sql: "SELECT id, name FROM contact WHERE account = ? AND phone = ?")
            let others = try Row.fetchAll(shared, arguments: [account, phone])
            entry.name = others.first { NameRank($0["name"], id: $0["id"]) == .real }?["name"] ?? entry.name
        }
        cache[cacheKey] = entry
        return entry
    }

    mutating func senderName(account: String, id: String) throws -> String? {
        try entry(account: account, id: id).name
    }

    /// What to show for a chat: a real name if any is known, else a number or the ID.
    mutating func chatName(account: String, id: String, stored: String) throws -> String {
        if NameRank(stored, id: id) == .real { return stored }
        let contact = try entry(account: account, id: id)
        if let name = contact.name, NameRank(name, id: id) == .real { return name }
        if NameRank(stored, id: id) == .number { return stored }
        if let phone = contact.phone.nonEmpty { return "+" + phone }
        return String(id.prefix { $0 != "@" })
    }
}
