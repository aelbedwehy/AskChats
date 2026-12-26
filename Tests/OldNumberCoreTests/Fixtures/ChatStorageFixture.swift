import GRDB
@testable import OldNumberCore

/// A small ChatStorage.sqlite with the columns OldNumber reads. All people are invented.
struct ChatStorageFixture {
    static let path = "Library/Group Containers/group.net.whatsapp.WhatsApp.shared/ChatStorage.sqlite"
    let queue: DatabaseQueue

    init(at url: URL, walMode: Bool = false) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        queue = try DatabaseQueue(path: url.path)
        if walMode {
            try queue.writeWithoutTransaction { try $0.execute(sql: "PRAGMA journal_mode=WAL; PRAGMA wal_autocheckpoint=0") }
        }
        try queue.write { database in
            try database.execute(sql: """
                CREATE TABLE ZWACHATSESSION(Z_PK INTEGER PRIMARY KEY, ZCONTACTJID TEXT, ZPARTNERNAME TEXT, ZARCHIVED INTEGER);
                CREATE TABLE ZWAGROUPMEMBER(Z_PK INTEGER PRIMARY KEY, ZCHATSESSION INTEGER, ZCONTACTNAME TEXT,
                    ZFIRSTNAME TEXT, ZMEMBERJID TEXT);
                CREATE TABLE ZWAPROFILEPUSHNAME(Z_PK INTEGER PRIMARY KEY, ZJID TEXT, ZPUSHNAME TEXT);
                CREATE TABLE ZWAMEDIAITEM(Z_PK INTEGER PRIMARY KEY, ZMEDIALOCALPATH TEXT, ZTITLE TEXT, ZFILESIZE INTEGER,
                    ZMOVIEDURATION INTEGER, ZLATITUDE REAL, ZLONGITUDE REAL);
                CREATE TABLE ZWAMESSAGE(Z_PK INTEGER PRIMARY KEY, ZSTANZAID TEXT, ZCHATSESSION INTEGER, ZMESSAGEDATE REAL,
                    ZSORT INTEGER, ZISFROMME INTEGER, ZMESSAGETYPE INTEGER, ZTEXT TEXT, ZGROUPMEMBER INTEGER, ZFROMJID TEXT,
                    ZMEDIAITEM INTEGER, ZPARENTMESSAGE INTEGER, ZSTARRED INTEGER);
                """)
        }
    }

    func session(_ key: Int, _ jid: String, _ name: String?, archived: Bool = false) throws {
        try insert("ZWACHATSESSION", [key, jid, name, archived])
    }

    func member(_ key: Int, session: Int, _ jid: String, name: String? = nil) throws {
        try insert("ZWAGROUPMEMBER", [key, session, name, nil, jid])
    }

    func pushName(_ key: Int, _ jid: String, _ name: String) throws {
        try insert("ZWAPROFILEPUSHNAME", [key, jid, name])
    }

    func media(_ key: Int, path: String? = nil, title: String? = nil, size: Int? = nil, duration: Int? = nil) throws {
        try insert("ZWAMEDIAITEM", [key, path, title, size, duration, nil, nil])
    }

    func message(
        _ key: Int, stanza: String?, session: Int, date: Double = 700_000_000, fromMe: Bool = false, type: Int = 0,
        text: String? = nil, member: Int? = nil, from: String? = nil, media: Int? = nil, parent: Int? = nil,
        starred: Bool = false
    ) throws {
        try insert("ZWAMESSAGE", [key, stanza, session, date, key, fromMe, type, text, member, from, media, parent, starred])
    }

    func bulkMessages(_ count: Int, session: Int) throws {
        try queue.write { database in
            for index in 1...count {
                try database.execute(
                    sql: "INSERT INTO ZWAMESSAGE(Z_PK, ZSTANZAID, ZCHATSESSION, ZMESSAGEDATE, ZMESSAGETYPE, ZTEXT) "
                        + "VALUES(?, ?, ?, 700000000, 0, 'x')",
                    arguments: [index, "bulk-\(index)", session])
            }
        }
    }

    private func insert(_ table: String, _ values: [(any DatabaseValueConvertible)?]) throws {
        try queue.write { database in
            let marks = values.map { _ in "?" }.joined(separator: ",")
            try database.execute(sql: "INSERT INTO \(table) VALUES(\(marks))", arguments: StatementArguments(values))
        }
    }

    /// Groups 100, 101, … each holding the given member numbers.
    func groups(_ memberships: [[String]]) throws {
        var memberKey = 1000
        for (index, numbers) in memberships.enumerated() {
            try session(100 + index, "2010000000-\(index)@g.us", "Group \(index)")
            for number in numbers {
                memberKey += 1
                try member(memberKey, session: 100 + index, "\(number)@s.whatsapp.net")
            }
        }
    }
}
