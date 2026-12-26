import Foundation
import OldNumberCore
import Testing
@testable import OldNumber

struct TextDirectionTests {
    @Test(arguments: [
        ("مرحبا", TextDirection.rightToLeft), ("Hello", .leftToRight), ("123 ... مرحبا hello", .rightToLeft),
        ("👍 ok تمام", .leftToRight), ("« شكرًا »", .rightToLeft), ("שלום", .rightToLeft),
        ("٤٠٠ كشكول", .rightToLeft), ("\u{200F}PDF", .rightToLeft),
    ])
    func firstStrongCharacterDecides(text: String, expected: TextDirection) {
        #expect(TextDirection(firstStrongIn: text) == expected)
    }

    @Test(arguments: ["", "123", "👍🔥", "!? — …", "١٢٣"])
    func textWithoutStrongCharactersHasNoDirection(text: String) {
        #expect(TextDirection(firstStrongIn: text) == nil)
    }
}

struct MessageTextTests {
    @Test(arguments: ["👍", "🔥🔥", "🌷 🎉 ✅", "❤️"])
    func shortEmojiMessages(text: String) {
        #expect(MessageText.isShortEmojiOnly(text))
    }

    @Test(arguments: ["ok 👍", "1", "#", "👍👍👍👍", "", "تمام"])
    func otherMessages(text: String) {
        #expect(!MessageText.isShortEmojiOnly(text))
    }

    @Test func onlyWebLinksBecomeClickable() {
        let linked = MessageText.linked("see https://example.com/a and file:///etc/passwd or mail a@b.com")
        let urls = linked.runs.compactMap(\.link)
        #expect(urls.map(\.absoluteString) == ["https://example.com/a"])
    }
}

struct FormattingTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Africa/Cairo")!
        return calendar
    }

    private func date(_ iso: String) -> Date { ISO8601DateFormatter().date(from: iso)! }

    @Test(arguments: [(0.0, "0:00"), (7, "0:07"), (205, "3:25"), (3_729, "1:02:09"), (-4, "0:00"), (.nan, "0:00")])
    func durations(seconds: Double, expected: String) {
        #expect(Formatting.duration(seconds) == expected)
    }

    @Test func byteCounts() {
        #expect(Formatting.bytes(184_320) == "184 kB")
        #expect(Formatting.bytes(2_100_000) == "2.1 MB")
    }

    @Test func dayTitles() {
        let now = date("2026-12-26T01:00:00+02:00")
        func title(_ iso: String) -> String { Formatting.dayTitle(date(iso), now: now, calendar: calendar) }
        #expect(title("2026-12-26T00:05:00+02:00") == "Today")
        #expect(title("2026-12-25T23:59:00+02:00") == "Yesterday")
        #expect(title("2026-12-22T10:00:00+02:00") == "Tuesday")
        #expect(title("2026-11-02T10:00:00+02:00") == "November 2, 2026")
    }

    @Test func lastBackupWords() {
        let now = date("2026-12-26T12:00:00+02:00")
        func words(_ date: Date?) -> String { Formatting.lastBackup(date, now: now, calendar: calendar) }
        #expect(words(nil) == "Never backed up")
        #expect(words(date("2026-12-26T02:00:00+02:00")) == "Backed up today")
        #expect(words(date("2026-12-23T12:00:00+02:00")) == "Backed up 3 days ago")
    }

    @Test func backupSummary() {
        let result = MergeResult(added: 142, updated: 3, keptAfterDeletion: 1)
        #expect(Formatting.summary(of: result) == "142 new, 3 updated, 1 kept after deletion")
        #expect(Formatting.summary(of: MergeResult()) == "Everything was already archived.")
    }

    @Test func egyptianNumbersAreGrouped() {
        #expect(PhoneFormat.display(AccountID(rawValue: "201000000001")!) == "+20 100 000 0001")
        #expect(PhoneFormat.display(AccountID(rawValue: "966500000001")!) == "+966500000001")
    }

    @Test func failuresSayWhatToDoNext() {
        let account = AccountID(rawValue: "201000000001")!
        let advice = FailureAdvice(SourceError.accountChanged(expected: account, found: account))
        #expect(!advice.message.isEmpty)
        #expect(advice.nextStep == Strings.Failure.accountChangedNext)
    }
}

struct TimelineTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Africa/Cairo")!
        return calendar
    }

    private func message(_ rowID: Int64, _ iso: String?, sender: String?) -> ArchivedMessage {
        let message = Message(
            key: MessageKey(chatID: "g", stanzaID: "\(rowID)"), senderID: sender, senderName: sender,
            isFromMe: sender == nil, sentAt: iso.flatMap { ISO8601DateFormatter().date(from: $0) },
            kind: .text, sourceType: "chat", text: "x")
        return DemoRecords.message(rowID: rowID, message)
    }

    private func shape(_ rows: [TimelineRow]) -> [String] {
        rows.map { row in
            switch row {
            case .day(let day): "day \(calendar.component(.day, from: day))"
            case .message(let archived, let showsSender): "\(archived.rowID)\(showsSender ? " named" : "")"
            }
        }
    }

    @Test func daysAreSeparatedInTheLocalTimeZone() {
        let messages = [
            message(1, "2026-12-20T21:30:00Z", sender: "A"), // 23:30 in Cairo
            message(2, "2026-12-20T22:30:00Z", sender: "A"), // 00:30 the next day
            message(3, nil, sender: "A"),
        ]
        let rows = TimelineRow.rows(for: messages, isGroup: true, calendar: calendar)
        #expect(shape(rows) == ["day 20", "1 named", "day 21", "2 named", "3"])
    }

    @Test func senderNamesShowOncePerRunAndOnlyInGroups() {
        let messages = [
            message(1, "2026-12-20T10:00:00Z", sender: "A"), message(2, "2026-12-20T10:01:00Z", sender: "A"),
            message(3, "2026-12-20T10:02:00Z", sender: nil), message(4, "2026-12-20T10:03:00Z", sender: "A"),
        ]
        let group = TimelineRow.rows(for: messages, isGroup: true, calendar: calendar)
        #expect(shape(group) == ["day 20", "1 named", "2", "3", "4 named"])
        let person = TimelineRow.rows(for: messages, isGroup: false, calendar: calendar)
        #expect(shape(person) == ["day 20", "1", "2", "3", "4"])
    }
}
