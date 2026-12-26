import Foundation
import GRDB

/// Read-only access to the WhatsApp Mac app's `ChatStorage.sqlite`.
struct MacAppDatabase {
    static let bundleID = "net.whatsapp.WhatsApp"
    static let relativePath = "Library/Group Containers/group.net.whatsapp.WhatsApp.shared/ChatStorage.sqlite"

    enum Access: Equatable { case missing, denied, readable }

    static func access(_ file: URL) -> Access {
        let descriptor = open(file.path, O_RDONLY)
        guard descriptor >= 0 else { return errno == EPERM || errno == EACCES ? .denied : .missing }
        close(descriptor)
        return .readable
    }

    /// Opens through SQLite's normal read path, so rows still in the WAL are seen.
    static func openReadOnly(_ file: URL) throws -> DatabaseQueue {
        var configuration = Configuration()
        configuration.readonly = true
        configuration.busyMode = .timeout(5)
        return try DatabaseQueue(path: file.path, configuration: configuration)
    }

    /// The app stores no "own number", so the owner is taken to be the phone number that is in the most
    /// groups, and only when clearly ahead: in at least `minimumGroups` groups, in at least half of all
    /// groups that list members, and ahead of the runner-up by both two groups and half as many again.
    /// Anything less returns `nil` rather than risk naming someone else.
    ///
    /// The owner is usually listed twice, by number and by a private `@lid`, in nearly the same groups.
    /// So the leading lid is taken to be the owner's own, and the next one counts as a rival.
    static func owner(_ database: Database) throws -> AccountID? {
        let rows = try Row.fetchAll(database, sql: """
            SELECT m.ZMEMBERJID AS jid, COUNT(DISTINCT m.ZCHATSESSION) AS groups
            FROM ZWAGROUPMEMBER m JOIN ZWACHATSESSION s ON s.Z_PK = m.ZCHATSESSION
            WHERE s.ZCONTACTJID LIKE '%@g.us' AND m.ZMEMBERJID IS NOT NULL
            GROUP BY m.ZMEMBERJID ORDER BY groups DESC, jid
            """)
        let members = rows.map { (jid: $0["jid"] as String, groups: $0["groups"] as Int) }
        let phones = members.filter { $0.jid.hasSuffix("@s.whatsapp.net") || $0.jid.hasSuffix("@c.us") }
        let hidden = members.filter { $0.jid.hasSuffix("@lid") }
        guard let leader = phones.first else { return nil }
        // A lid in more groups than any number is somebody whose number is not known.
        guard (hidden.first?.groups ?? 0) <= leader.groups else { return nil }
        let runnerUp = max(phones.dropFirst().first?.groups ?? 0, hidden.dropFirst().first?.groups ?? 0)
        let total = try Int.fetchOne(database, sql: """
            SELECT COUNT(DISTINCT m.ZCHATSESSION) FROM ZWAGROUPMEMBER m
            JOIN ZWACHATSESSION s ON s.Z_PK = m.ZCHATSESSION WHERE s.ZCONTACTJID LIKE '%@g.us'
            """) ?? 0
        guard isClearlyAhead(leader: leader.groups, runnerUp: runnerUp, totalGroups: total) else { return nil }
        return AccountID(jid: leader.jid)
    }

    static let minimumGroups = 3

    static func isClearlyAhead(leader: Int, runnerUp: Int, totalGroups: Int) -> Bool {
        leader >= minimumGroups && leader * 2 >= totalGroups
            && leader >= runnerUp + 2 && leader * 2 >= runnerUp * 3
    }
}
