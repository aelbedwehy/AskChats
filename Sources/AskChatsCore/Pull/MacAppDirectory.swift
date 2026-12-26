import Foundation
import GRDB

/// Checks the tables have what is read, and notes which of the less certain columns exist.
struct MacAppSchema: Sendable {
    private let columns: [String: Set<String>]

    private static let required: [String: Set<String>] = [
        "ZWACHATSESSION": ["Z_PK", "ZCONTACTJID", "ZPARTNERNAME"],
        "ZWAGROUPMEMBER": ["Z_PK", "ZCONTACTNAME", "ZFIRSTNAME", "ZMEMBERJID"],
        "ZWAPROFILEPUSHNAME": ["ZJID", "ZPUSHNAME"],
        "ZWAMEDIAITEM": ["Z_PK", "ZMEDIALOCALPATH", "ZTITLE", "ZFILESIZE"],
        "ZWAMESSAGE": [
            "Z_PK", "ZSTANZAID", "ZCHATSESSION", "ZMESSAGEDATE", "ZISFROMME", "ZMESSAGETYPE", "ZTEXT",
            "ZGROUPMEMBER", "ZFROMJID", "ZMEDIAITEM", "ZPARENTMESSAGE",
        ],
    ]

    init(_ database: Database) throws {
        var found: [String: Set<String>] = [:]
        for (table, needed) in Self.required {
            guard try database.tableExists(table) else { throw SourceError.unexpectedData("\(table) is missing") }
            let present = Set(try database.columns(in: table).map { $0.name.uppercased() })
            guard needed.isSubset(of: present) else {
                throw SourceError.unexpectedData("\(table) has changed")
            }
            found[table] = present
        }
        columns = found
    }

    /// `alias.column AS name`, or `NULL AS name` when this version of WhatsApp lacks the column.
    func optional(_ table: String, _ alias: String, _ column: String, as name: String) -> String {
        columns[table]?.contains(column) == true ? "\(alias).\(column) AS \(name)" : "NULL AS \(name)"
    }
}

/// Chats and people, read once per pull.
struct MacAppDirectory: Sendable {
    private(set) var chats: [Chat] = []
    private(set) var contacts: [Contact] = []
    private(set) var chatIDBySession: [Int64: String] = [:]
    private var names: [String: String] = [:]

    init(_ database: Database, schema: MacAppSchema) throws {
        let pushed = try Row.fetchAll(database, sql: "SELECT ZJID, ZPUSHNAME FROM ZWAPROFILEPUSHNAME")
        for row in pushed { remember(row["ZJID"], row["ZPUSHNAME"]) }
        let members = try Row.fetchAll(
            database, sql: "SELECT ZMEMBERJID, ZCONTACTNAME, ZFIRSTNAME FROM ZWAGROUPMEMBER")
        // Saved names replace the names people gave themselves.
        for row in members {
            remember(row["ZMEMBERJID"], Self.filled(row["ZCONTACTNAME"]) ?? row["ZFIRSTNAME"])
        }
        try readSessions(database, schema: schema)
        contacts = names.sorted { $0.key < $1.key }.map {
            Contact(id: $0.key, phone: WhatsAppID.phone($0.key), name: $0.value)
        }
    }

    private mutating func readSessions(_ database: Database, schema: MacAppSchema) throws {
        let archived = schema.optional("ZWACHATSESSION", "s", "ZARCHIVED", as: "archived")
        let sql = "SELECT s.Z_PK AS pk, s.ZCONTACTJID AS jid, s.ZPARTNERNAME AS partner, \(archived) "
            + "FROM ZWACHATSESSION s ORDER BY s.Z_PK"
        var seen: Set<String> = []
        for row in try Row.fetchAll(database, sql: sql) {
            let session: Int64 = row["pk"]
            let jid = Self.chatID(jid: row["jid"], session: session)
            chatIDBySession[session] = jid
            let kind = WhatsAppID.chatKind(jid)
            let partner = Self.filled(row["partner"])
            if kind == .person, let partner { names[jid] = partner }
            guard seen.insert(jid).inserted else { continue }
            let isArchived: Bool = row["archived"] ?? false
            chats.append(Chat(
                id: jid, kind: kind, name: partner ?? names[jid] ?? WhatsAppID.user(jid), isArchived: isArchived))
        }
    }

    /// A chat without an address is known by its row.
    static func chatID(jid: String?, session: Int64) -> String {
        filled(jid).map(WhatsAppID.normalized) ?? "session-\(session)"
    }

    private mutating func remember(_ jid: String?, _ name: String?) {
        guard let jid = Self.filled(jid), let name = Self.filled(name) else { return }
        names[WhatsAppID.normalized(jid)] = name
    }

    private static func filled(_ text: String?) -> String? { text?.isEmpty == false ? text : nil }

    /// For messages whose chat row no longer exists.
    func placeholderChats(for chatIDs: [String]) -> [Chat] {
        var known = Set(chats.map(\.id))
        return chatIDs.filter { known.insert($0).inserted }
            .map { Chat(id: $0, kind: .other, name: $0) }
    }

    func displayName(_ jid: String) -> String? { names[jid] ?? WhatsAppID.phone(jid) }
}
