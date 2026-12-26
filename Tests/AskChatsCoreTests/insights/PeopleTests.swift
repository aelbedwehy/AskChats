import Foundation
import Testing
@testable import AskChatsCore

@Suite struct InsightCustomerTests {
    private func sampleStore() throws -> ArchiveStore {
        let store = try memoryStore()
        try insightMerge(store, [
            insightMessage("1", insightCustomer, "السلام عليكم", 0),
            insightMessage("2", insightCustomer, "وعليكم السلام", 0.01, mine: true),
            insightMessage("3", insightCustomer, nil, 10, kind: .image),
            insightMessage("4", insightSecondCustomer, "hi", 10),
            insightMessage("5", insightPrivate, "hello", 20),
            insightMessage("6", groupOne, "in a group", 20, sender: insightCustomer),
            insightMessage("7", "\(accountB.rawValue)@c.us", "note to my other number", 20, mine: true),
            insightMessage("8", "0@c.us", "WhatsApp notice", 20),
            insightMessage("9", "status@broadcast", "status", 20),
            insightMessage("10", "201000000033@c.us", "only a system line", 20, kind: .system),
        ], contacts: [
            Contact(id: insightCustomer, phone: "201000000021", name: "منى أحمد"),
        ])
        // The same person on the other number, seen there under a private ID.
        try insightMerge(
            store, [insightMessage("11", "99000000000002@lid", "تمام", 30)], into: accountB,
            contacts: [Contact(id: "99000000000002@lid", phone: "201000000021")])
        try insightPicture(store, "3", insightCustomer, words: insightReceipt("900", reference: "222233334444"))
        return store
    }

    @Test func onePersonPerPhoneAcrossNumbers() throws {
        let list = try Customers.list(sampleStore())
        #expect(list.total == 3)
        #expect(list.customers.map(\.phone) == ["201000000021", nil, "201000000022"])
        let first = try #require(list.customers.first)
        #expect(first.name == "منى أحمد")
        #expect(first.numbers == [accountA, accountB])
        #expect(first.chats.count == 2)
        #expect(first.messagesReceived == 3 && first.messagesSent == 1)
        #expect(first.firstMessageAt == day(0) && first.lastMessageAt == day(30))
        #expect(first.paid == [CurrencyAmount(currency: "EGP", amount: 900)])
        #expect(first.paymentCount == 1)
        #expect(first.mayBeOlder)
        #expect(list.customers[1].phoneUnknown && !list.customers[1].mayBeOlder)
        #expect(list.archiveStarts == [
            ArchiveStart(account: accountA, archiveStartsAt: day(0)),
            ArchiveStart(account: accountB, archiveStartsAt: day(30)),
        ])
    }

    @Test func filtersCustomers() throws {
        let store = try sampleStore()
        func phones(_ query: CustomerQuery) throws -> [String?] { try Customers.list(store, query).customers.map(\.phone) }
        #expect(try phones(CustomerQuery(firstSeenFrom: day(5), firstSeenTo: day(15))) == ["201000000022"])
        #expect(try phones(CustomerQuery(paidOnly: true)) == ["201000000021"])
        #expect(try phones(CustomerQuery(silentSince: day(15))) == ["201000000022"])
        #expect(try phones(CustomerQuery(search: "احمد")) == ["201000000021"])
        #expect(try phones(CustomerQuery(search: "01000000022")) == ["201000000022"])
        #expect(try phones(CustomerQuery(search: "٠١٠٠٠٠٠٠٠٢٢")) == ["201000000022"])
        #expect(try phones(CustomerQuery(search: "nobody 1")).isEmpty)
        let limited = try Customers.list(store, CustomerQuery(limit: 1))
        #expect(limited.customers.count == 1 && limited.total == 3)
        #expect(try phones(CustomerQuery(accounts: [accountB])) == ["201000000021"])
    }

    @Test func contactsHaveOneLinePerPhone() throws {
        let cards = try ContactCard.list(sampleStore())
        #expect(cards.first == ContactCard(name: "منى أحمد", phone: "201000000021"))
        #expect(cards.map(\.phone).sorted() == ["201000000021", "201000000022", "201000000033"])
    }
}

@Suite struct InsightOverviewTests {
    /// Days count from `day(100)`; hours are written as fractions of a day.
    private func sampleStore() throws -> ArchiveStore {
        let store = try memoryStore()
        let hour = 1.0 / 24
        try insightMerge(store, [
            insightMessage("old", insightCustomer, "قديم", 50),
            insightMessage("a", insightCustomer, "عندي سؤال", 100 + 1 * hour),
            insightMessage("b", insightCustomer, "ممكن؟", 100 + 1.5 * hour),
            insightMessage("c", insightCustomer, "اتفضل", 100 + 2 * hour, mine: true),
            insightMessage("d", insightCustomer, "شكرا", 100 + 3 * hour),
            insightMessage("e", insightSecondCustomer, "hi", 100 + 1 * hour),
            insightMessage("f", insightSecondCustomer, "welcome", 100 + 4 * hour, mine: true),
            insightMessage("g", groupOne, "group talk", 100 + 1 * hour, sender: insightPrivate),
        ])
        try store.setLabel("Sales", for: accountA)
        try store.setMode(.automatic, for: accountA)
        let run = try store.beginRun(account: accountA, sourceID: "test", at: day(101))
        try store.finishRun(run, result: MergeResult(), error: nil, at: day(101))
        return store
    }

    @Test func summarisesOnePeriod() throws {
        let report = try Overview.make(sampleStore(), from: day(100), to: day(101), timeZone: .gmt)
        let number = try #require(report.numbers.first)
        #expect(number.label == "Sales" && number.mode == .automatic && number.lastSyncAt == day(101))
        #expect(number.stats.messagesIn == 5 && number.stats.messagesOut == 2)
        #expect(number.stats.activeChats == 3)
        #expect(number.stats.newCustomers == 1)
        #expect(number.stats.waitingCount == 1)
        #expect(number.stats.waiting.first?.chatID == insightCustomer)
        #expect(number.stats.waiting.first?.since == day(100 + 3.0 / 24))
        #expect(number.stats.repliesMeasured == 2)
        // One hour and three hours.
        #expect(abs(try #require(number.stats.medianFirstReplySeconds) - 7_200) < 1)
        // `day(n)` is at 06:13 UTC, so one hour later is in the eighth hour.
        #expect(number.stats.busiestHours.first == HourCount(hour: 7, messages: 4))
        #expect(report.total == number.stats)
    }

    @Test func emptyPeriodsAndArchives() throws {
        let empty = try Overview.make(memoryStore(), from: day(0), to: day(1))
        #expect(empty.numbers.isEmpty && empty.total == ActivityStats())
        let quiet = try Overview.make(sampleStore(), from: day(200), to: day(201), timeZone: .gmt)
        #expect(quiet.total.messagesIn == 0 && quiet.total.waitingCount == 0)
        #expect(quiet.total.medianFirstReplySeconds == nil && quiet.total.busiestHours.isEmpty)
    }
}

@Suite struct InsightNewMessagesTests {
    @Test func pagesThroughWhatArrived() throws {
        let store = try memoryStore()
        try insightMerge(store, (1...5).map { insightMessage("s\($0)", insightCustomer, "m\($0)", Double($0)) })
        let first = try NewMessages.since(store, limit: 2)
        #expect(first.chats.flatMap(\.messages).map(\.text) == ["m4", "m5"])
        #expect(!first.hasMore)
        #expect(try NewMessages.since(store, first.cursor).chats.isEmpty)

        // Old history archived later is still new to the reader.
        try insightMerge(store, [
            insightMessage("old", insightSecondCustomer, "from last year", -300),
            insightMessage("pic", insightCustomer, nil, 6, kind: .image),
            insightMessage("sys", insightCustomer, "system", 7, kind: .system),
        ])
        try insightPicture(store, "pic", insightCustomer, words: "receipt words")
        let next = try NewMessages.since(store, first.cursor, limit: 1)
        #expect(next.hasMore)
        #expect(next.chats.first?.messages.first?.text == "from last year")
        #expect(next.chats.first?.phone == "201000000022")
        let last = try NewMessages.since(store, next.cursor, limit: 10)
        #expect(!last.hasMore)
        #expect(last.chats.flatMap(\.messages).map(\.pictureText) == ["receipt words"])
        #expect(try NewMessages.since(store, last.cursor).chats.isEmpty)
    }

    @Test func respectsNumbersRemovalsAndBadCursors() throws {
        let store = try memoryStore()
        let start = try NewMessages.since(store)
        #expect(start.chats.isEmpty)
        try insightMerge(store, [insightMessage("a", insightCustomer, "one", 1)])
        try insightMerge(store, [insightMessage("b", insightCustomer, "two", 2)], into: accountB)
        #expect(try NewMessages.since(store, start.cursor, accounts: [accountB]).chats.map(\.account) == [accountB])
        _ = try store.remove(RemovalRequest(account: accountB))
        #expect(try NewMessages.since(store, start.cursor).chats.map(\.account) == [accountA])
        #expect(try NewMessages.since(store, "m1:999999").chats.isEmpty)
        for bad in ["", "5", "m1:x", "m1:-1"] {
            #expect(throws: InsightError.badCursor) { try NewMessages.since(store, bad) }
        }
    }
}
