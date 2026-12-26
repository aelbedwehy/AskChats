import Foundation
import GRDB

enum MacAppRows {
    /// One message identity and every row that holds it.
    struct Indexed: Sendable {
        var key: MessageKey
        var sentAt: Date?
        var rowIDs: [Int64]
    }

    static func key(rowID: Int64, stanza: String?, session: Int64?, directory: MacAppDirectory) -> MessageKey {
        let chat = session.flatMap { directory.chatIDBySession[$0] } ?? "session-\(session ?? 0)"
        let id = stanza.flatMap { $0.isEmpty ? nil : $0 } ?? "mac-row-\(rowID)"
        return MessageKey(chatID: chat, stanzaID: id)
    }

    /// Identities and dates only, so content is read just for what is wanted.
    static func index(_ database: Database, directory: MacAppDirectory) throws -> [Indexed] {
        let sql = "SELECT Z_PK, ZSTANZAID, ZCHATSESSION, ZMESSAGEDATE FROM ZWAMESSAGE ORDER BY Z_PK"
        var found: [Indexed] = []
        var position: [MessageKey: Int] = [:]
        let cursor = try Row.fetchCursor(database, sql: sql)
        while let row = try cursor.next() {
            let rowID: Int64 = row["Z_PK"]
            let key = key(rowID: rowID, stanza: row["ZSTANZAID"], session: row["ZCHATSESSION"], directory: directory)
            if let index = position[key] {
                found[index].rowIDs.append(rowID)
            } else {
                position[key] = found.count
                found.append(Indexed(key: key, sentAt: date(row["ZMESSAGEDATE"]), rowIDs: [rowID]))
            }
        }
        return found
    }

    static func messages(
        _ database: Database, rowIDs: [Int64], schema: MacAppSchema, directory: MacAppDirectory
    ) throws -> [Message] {
        let marks = rowIDs.map { _ in "?" }.joined(separator: ",")
        let sql = """
            SELECT m.Z_PK AS pk, m.ZSTANZAID AS stanza, m.ZCHATSESSION AS session, m.ZMESSAGEDATE AS date,
              m.ZISFROMME AS fromMe, m.ZMESSAGETYPE AS type, m.ZTEXT AS text, m.ZFROMJID AS fromJID,
              g.ZMEMBERJID AS memberJID, i.ZMEDIALOCALPATH AS path, i.ZTITLE AS title, i.ZFILESIZE AS size,
              q.ZSTANZAID AS quotedStanza, q.ZTEXT AS quotedText,
              \(schema.optional("ZWAMESSAGE", "m", "ZSTARRED", as: "starred")),
              \(schema.optional("ZWAMEDIAITEM", "i", "ZMOVIEDURATION", as: "duration")),
              \(schema.optional("ZWAMEDIAITEM", "i", "ZLATITUDE", as: "latitude")),
              \(schema.optional("ZWAMEDIAITEM", "i", "ZLONGITUDE", as: "longitude"))
            FROM ZWAMESSAGE m
            LEFT JOIN ZWAGROUPMEMBER g ON g.Z_PK = m.ZGROUPMEMBER
            LEFT JOIN ZWAMEDIAITEM i ON i.Z_PK = m.ZMEDIAITEM
            LEFT JOIN ZWAMESSAGE q ON q.Z_PK = m.ZPARENTMESSAGE
            WHERE m.Z_PK IN (\(marks)) ORDER BY m.Z_PK
            """
        return try Row.fetchAll(database, sql: sql, arguments: StatementArguments(rowIDs))
            .map { MacAppMapper.message($0, directory: directory) }
    }

    /// Core Data dates count seconds from 2001.
    static func date(_ seconds: Double?) -> Date? {
        seconds.map(Date.init(timeIntervalSinceReferenceDate:))
    }
}
