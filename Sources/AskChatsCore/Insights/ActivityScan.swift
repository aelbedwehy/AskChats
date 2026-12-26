import Foundation
import GRDB

/// Running counts for one number.
struct ActivityTally {
    var messagesIn = 0
    var messagesOut = 0
    var activeChats = 0
    var newCustomers = 0
    var replySeconds: [Double] = []
    var hours = [Int](repeating: 0, count: 24)
    var waiting: [WaitingChat] = []

    private static let waitingShown = 50

    mutating func add(_ other: ActivityTally) {
        messagesIn += other.messagesIn
        messagesOut += other.messagesOut
        activeChats += other.activeChats
        newCustomers += other.newCustomers
        replySeconds += other.replySeconds
        hours = zip(hours, other.hours).map(+)
        waiting += other.waiting
    }

    var stats: ActivityStats {
        let sorted = replySeconds.sorted()
        let median = sorted.isEmpty ? nil : (sorted[(sorted.count - 1) / 2] + sorted[sorted.count / 2]) / 2
        let busiest = hours.enumerated().filter { $0.element > 0 }
            .sorted { ($0.element, -$0.offset) > ($1.element, -$1.offset) }
            .prefix(3).map { HourCount(hour: $0.offset, messages: $0.element) }
        let longest = waiting.sorted { ($0.since, $0.chatID) < ($1.since, $1.chatID) }
        return ActivityStats(
            messagesIn: messagesIn, messagesOut: messagesOut, activeChats: activeChats, newCustomers: newCustomers,
            waitingCount: waiting.count, waiting: Array(longest.prefix(Self.waitingShown)),
            medianFirstReplySeconds: median, repliesMeasured: sorted.count, busiestHours: busiest)
    }
}

/// One pass over the period's messages, chat by chat in time order.
enum ActivityScan {
    /// Read around the period, to know whether a message opens a turn and when it was answered.
    private static let margin: TimeInterval = 7 * 24 * 60 * 60

    static func run(
        _ db: Database, numbers: [String], from: Date, to: Date, people: PeopleDirectory, timeZone: TimeZone
    ) throws -> [String: ActivityTally] {
        let start = from.timeIntervalSinceReferenceDate, end = to.timeIntervalSinceReferenceDate
        let filter = InsightSQL.within("account", numbers)
        var arguments = filter.arguments
        arguments += [start - margin, end + margin]
        let rows = try Row.fetchCursor(db, sql: """
            SELECT account, chatID, isFromMe, sentAt FROM message
            WHERE removalID IS NULL AND kind <> 'system' AND \(filter.sql) AND sentAt >= ? AND sentAt < ?
                AND \(InsightSQL.conversationsOnly)
            ORDER BY account, chatID, sentAt
            """, arguments: arguments)
        var tallies: [String: ActivityTally] = [:]
        var number = "", chatID = "", isPerson = false, counted = false
        var unansweredSince: Double?
        var tally = ActivityTally()
        while let row = try rows.next() {
            let nextNumber: String = row[0], nextChat: String = row[1]
            if nextNumber != number || nextChat != chatID {
                if nextNumber != number {
                    if !number.isEmpty { tallies[number] = tally }
                    tally = ActivityTally()
                }
                (number, chatID) = (nextNumber, nextChat)
                isPerson = people.kind(account: number, chatID: chatID) == .person
                counted = false
                unansweredSince = nil
            }
            let isFromMe: Bool = row[2]
            let sentAt: Double = row[3]
            if isFromMe {
                if isPerson, let since = unansweredSince, since >= start, since < end {
                    tally.replySeconds.append(sentAt - since)
                }
                unansweredSince = nil
            } else if unansweredSince == nil {
                unansweredSince = sentAt
            }
            guard sentAt >= start, sentAt < end else { continue }
            if !counted {
                tally.activeChats += 1
                counted = true
            }
            if isFromMe {
                tally.messagesOut += 1
            } else {
                tally.messagesIn += 1
                tally.hours[hour(sentAt, timeZone)] += 1
            }
        }
        if !number.isEmpty { tallies[number] = tally }
        return tallies
    }

    private static func hour(_ sentAt: Double, _ timeZone: TimeZone) -> Int {
        let date = Date(timeIntervalSinceReferenceDate: sentAt)
        let local = sentAt + Double(timeZone.secondsFromGMT(for: date))
        let seconds = local.truncatingRemainder(dividingBy: 86_400)
        return Int((seconds < 0 ? seconds + 86_400 : seconds) / 3_600) % 24
    }
}

/// People whose last message before the end of the period has had no answer.
enum WaitingChats {
    /// Older silences are finished conversations, not chats waiting for a reply.
    static let lookBack: TimeInterval = 14 * 24 * 60 * 60

    static func find(
        _ db: Database, numbers: [String], from: Date, to: Date, people: PeopleDirectory
    ) throws -> [WaitingChat] {
        let end = to.timeIntervalSinceReferenceDate
        let oldest = min(from, to.addingTimeInterval(-lookBack)).timeIntervalSinceReferenceDate
        let filter = InsightSQL.within("account", numbers)
        var arguments = filter.arguments
        arguments += [oldest, end]
        // Only chats with a recent message can be waiting, so only those are looked at.
        let recent = try Row.fetchAll(db, sql: """
            SELECT DISTINCT account, chatID FROM message
            WHERE removalID IS NULL AND kind <> 'system' AND \(filter.sql) AND sentAt >= ? AND sentAt < ?
            """, arguments: arguments)
        let last = try db.cachedStatement(sql: """
            SELECT isFromMe FROM message WHERE account = ? AND chatID = ? AND removalID IS NULL AND kind <> 'system'
                AND sentAt < ? ORDER BY sentAt DESC LIMIT 1
            """)
        let since = try db.cachedStatement(sql: """
            SELECT MIN(sentAt) FROM message WHERE account = :account AND chatID = :chat AND removalID IS NULL
                AND kind <> 'system' AND NOT isFromMe AND sentAt < :end AND sentAt > COALESCE((
                    SELECT MAX(sentAt) FROM message WHERE account = :account AND chatID = :chat AND removalID IS NULL
                        AND kind <> 'system' AND isFromMe AND sentAt < :end), -1e300)
            """)
        return try recent.compactMap { row in
            let number: String = row["account"], chatID: String = row["chatID"]
            guard let account = AccountID(rawValue: number), people.kind(account: number, chatID: chatID) == .person else {
                return nil
            }
            let phone = people.phone(account: number, id: chatID)
            if phone == nil, WhatsAppID.phone(chatID) != nil { return nil }
            if let phone, people.ownNumbers.contains(phone) { return nil }
            guard try Bool.fetchOne(last, arguments: [number, chatID, end]) == false,
                  let first = try Double.fetchOne(since, arguments: ["account": number, "chat": chatID, "end": end])
            else { return nil }
            return WaitingChat(
                account: account, chatID: chatID, name: people.title(account: number, id: chatID), phone: phone,
                since: Date(timeIntervalSinceReferenceDate: first))
        }
    }
}
