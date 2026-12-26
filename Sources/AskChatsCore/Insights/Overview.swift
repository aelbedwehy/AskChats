import Foundation
import GRDB

public struct WaitingChat: Codable, Sendable, Hashable {
    public var account: AccountID
    public var chatID: String
    public var name: String
    public var phone: String?
    /// The first message that has had no answer.
    public var since: Date
}

public struct HourCount: Codable, Sendable, Hashable {
    /// 0 to 23 in the report's time zone.
    public var hour: Int
    public var messages: Int
}

/// What happened in one period, for one number or for all of them.
public struct ActivityStats: Codable, Sendable, Hashable {
    public var messagesIn = 0
    public var messagesOut = 0
    /// Chats and groups with at least one message in the period.
    public var activeChats = 0
    /// People whose first archived message, on any number, is in the period.
    public var newCustomers = 0
    public var waitingCount = 0
    /// Longest wait first; at most 50.
    public var waiting: [WaitingChat] = []
    /// From a customer's first unanswered message to the answer. `nil` when nothing was answered.
    public var medianFirstReplySeconds: Double?
    public var repliesMeasured = 0
    /// The hours with the most incoming messages, busiest first; at most three.
    public var busiestHours: [HourCount] = []
}

public struct NumberOverview: Codable, Sendable, Hashable {
    public var account: AccountID
    public var label: String?
    public var mode: SyncMode
    public var lastSyncAt: Date?
    /// The last sync that had everything WhatsApp had.
    public var caughtUpAt: Date?
    public var archiveStartsAt: Date?
    public var stats: ActivityStats
}

public struct OverviewReport: Codable, Sendable, Hashable {
    public var from: Date
    public var to: Date
    public var numbers: [NumberOverview]
    public var total: ActivityStats
}

public enum Overview {
    /// The period includes `from` and ends before `to`.
    public static func make(
        _ store: ArchiveStore, from: Date, to: Date, timeZone: TimeZone = .current
    ) throws -> OverviewReport {
        try store.database.read { db in
            let people = try PeopleDirectory(db)
            let accounts = try ArchiveNumbers.fetch(db)
            let ids = accounts.map(\.id.rawValue)
            let starts = try CustomerData.starts(db, numbers: ids)
            var tallies = try ActivityScan.run(db, numbers: ids, from: from, to: to, people: people, timeZone: timeZone)
            try countNewCustomers(db, numbers: ids, people: people, starts: starts, from: from, to: to, into: &tallies)
            let waiting = try WaitingChats.find(db, numbers: ids, from: from, to: to, people: people)
            for chat in waiting { tallies[chat.account.rawValue, default: ActivityTally()].waiting.append(chat) }
            let numbers = accounts.map { number in
                NumberOverview(
                    account: number.id, label: number.label, mode: number.mode, lastSyncAt: number.lastSyncAt,
                    caughtUpAt: number.caughtUpAt, archiveStartsAt: starts[number.id.rawValue],
                    stats: tallies[number.id.rawValue, default: ActivityTally()].stats)
            }
            let total = ids.reduce(into: ActivityTally()) { $0.add(tallies[$1] ?? ActivityTally()) }
            return OverviewReport(from: from, to: to, numbers: numbers, total: total.stats)
        }
    }

    private static func countNewCustomers(
        _ db: Database, numbers: [String], people: PeopleDirectory, starts: [String: Date], from: Date, to: Date,
        into tallies: inout [String: ActivityTally]
    ) throws {
        let customers = try CustomerData.people(db, numbers: numbers, people: people, starts: starts)
        for customer in customers.values where Payments.isInside(customer.firstMessageAt, from: from, to: to) {
            // Credited to the number they wrote to first.
            guard let number = try firstNumber(db, customer) else { continue }
            tallies[number, default: ActivityTally()].newCustomers += 1
        }
    }

    private static func firstNumber(_ db: Database, _ customer: Customer) throws -> String? {
        if customer.numbers.count == 1 { return customer.numbers[0].rawValue }
        let statement = try db.cachedStatement(sql: """
            SELECT MIN(sentAt) FROM message WHERE account = ? AND chatID = ? AND removalID IS NULL AND kind <> 'system'
            """)
        let firsts = try customer.chats.compactMap { chat -> (Double, String)? in
            let first = try Double.fetchOne(statement, arguments: [chat.account.rawValue, chat.chatID])
            return first.map { ($0, chat.account.rawValue) }
        }
        return firsts.min { $0 < $1 }?.1
    }
}

/// The `account` rows without the message counts, which the overview does not need.
struct ArchiveNumbers {
    var id: AccountID
    var label: String?
    var mode: SyncMode
    var lastSyncAt: Date?
    var caughtUpAt: Date?

    static func fetch(_ db: Database) throws -> [ArchiveNumbers] {
        try Row.fetchAll(db, sql: "SELECT id, label, mode, lastBackupAt, caughtUpAt FROM account ORDER BY id").compactMap { row in
            AccountID(rawValue: row["id"]).map {
                ArchiveNumbers(
                    id: $0, label: row["label"], mode: SyncMode(rawValue: row["mode"]) ?? .ask,
                    lastSyncAt: Date(stored: row["lastBackupAt"]), caughtUpAt: Date(stored: row["caughtUpAt"]))
            }
        }
    }
}
