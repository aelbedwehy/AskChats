import Foundation
import Testing
@testable import AskChatsCore

@Suite struct InsightPaymentsTests {
    private func sampleStore() throws -> ArchiveStore {
        let store = try memoryStore()
        try insightMerge(store, [
            insightMessage("claim", insightCustomer, "حولتلك ٥٠٠", 1),
            insightMessage("shot", insightCustomer, nil, 1.002, kind: .image),
            insightMessage("again", insightCustomer, nil, 9, kind: .image),
            insightMessage("forward", insightSecondCustomer, nil, 10, mine: true, kind: .image),
            insightMessage("mine", insightSecondCustomer, nil, 3, mine: true, kind: .image),
            insightMessage("unsaved", insightSecondCustomer, nil, 3, kind: .image),
            insightMessage("unread", insightSecondCustomer, nil, 3, kind: .image),
            insightMessage("words", insightSecondCustomer, "دفعت ٢٠٠ جنيه", 4),
        ], contacts: [Contact(id: insightCustomer, phone: "201000000021", name: "منى التجريبية")])
        try insightPicture(store, "shot", insightCustomer, words: insightReceipt("500", reference: "111122223333"))
        try insightPicture(store, "again", insightCustomer, words: insightReceipt("500", reference: "111122223333"))
        try insightPicture(store, "forward", insightSecondCustomer, words: insightReceipt("500", reference: "111122223333"))
        try insightPicture(store, "mine", insightSecondCustomer, words: insightReceipt("80", reference: "999900001111"))
        try insightPicture(store, "unread", insightSecondCustomer, words: nil)
        return store
    }

    @Test func mergesCopiesAndCountsOnlyScreenshots() throws {
        let store = try sampleStore()
        let report = try Payments.find(store)
        #expect(report.payments.count == 3)
        let main = try #require(report.payments.first { $0.payment.reference == "111122223333" })
        #expect(main.direction == .received)
        #expect(main.evidence == .screenshot)
        #expect(main.chatName == "منى التجريبية")
        #expect(main.contactName == "منى التجريبية")
        #expect(main.phone == "201000000021")
        #expect(main.sentAt == day(1))
        #expect(main.picturePath == "\(accountA.rawValue)/shot.png")
        #expect(try main.messageRowID == insightRow(store, "shot", insightCustomer))
        #expect(main.duplicates.count == 3)
        #expect(main.duplicates.contains { $0.evidence == .claimed })
        #expect(report.totals == [
            PaymentTotal(currency: "EGP", direction: .received, amount: 500, count: 1),
            PaymentTotal(currency: "EGP", direction: .sent, amount: 80, count: 1),
        ])
        #expect(report.coverage == PictureCoverage(pictures: 6, saved: 5, read: 4, missing: 1))
        #expect(report.note.contains("not proof"))
    }

    @Test func filtersByDateDirectionAndNumber() throws {
        let store = try sampleStore()
        // The receipt sent again on day 9 and forwarded on day 10 belongs to day 1.
        #expect(try Payments.find(store, PaymentQuery(from: day(8))).payments.isEmpty)
        let early = try Payments.find(store, PaymentQuery(from: day(1), to: day(2)))
        #expect(early.payments.map(\.payment.amount) == [500])
        #expect(early.coverage == PictureCoverage(pictures: 1, saved: 1, read: 1, missing: 0))
        let sent = try Payments.find(store, PaymentQuery(direction: .sent))
        #expect(sent.payments.map(\.payment.amount) == [80])
        #expect(try Payments.find(store, PaymentQuery(accounts: [accountB])).payments.isEmpty)
        #expect(try Payments.find(store, PaymentQuery(accounts: [])).payments.isEmpty)
    }

    @Test func differentReferencesStaySeparate() throws {
        let store = try memoryStore()
        try insightMerge(store, [
            insightMessage("a", insightCustomer, nil, 1, kind: .image),
            insightMessage("b", insightCustomer, nil, 1.001, kind: .image),
            insightMessage("c", insightCustomer, "حولت ٧٠ جنيه", 2),
            insightMessage("d", insightCustomer, "حولت ٧٠ جنيه", 2.001),
            insightMessage("e", insightCustomer, "حولت ٧٠ جنيه", 3),
        ])
        try insightPicture(store, "a", insightCustomer, words: insightReceipt("70", reference: "100000000001"))
        try insightPicture(store, "b", insightCustomer, words: insightReceipt("70", reference: "100000000002"))
        let report = try Payments.find(store)
        #expect(report.payments.count == 4)
        #expect(report.payments.filter { $0.evidence == .claimed }.map(\.duplicates.count).sorted() == [0, 1])
    }

    /// The text index picks which messages are parsed, so it must not miss any the parser accepts.
    @Test func findsEveryWrittenClaimInTheArchive() throws {
        let store = try memoryStore()
        let claims = insightParserCases.filter { $0.from == .claimed && $0.amount != nil }
        try insightMerge(store, claims.enumerated().map {
            insightMessage("c\($0.offset)", "2010000\(10_000 + $0.offset)@c.us", $0.element.text, 1)
        })
        let found = Set(try Payments.find(store).payments.map(\.chatID))
        let missed = claims.enumerated().filter { !found.contains("2010000\(10_000 + $0.offset)@c.us") }
        #expect(missed.map(\.element.label) == [])
        #expect(claims.count > 10)
    }

    @Test func prefersTheCustomersCopyOverOneSentBetweenOwnNumbers() throws {
        let store = try memoryStore()
        try insightMerge(store, [insightMessage("fwd", "\(accountB.rawValue)@c.us", "حولت ٦٠ جنيه رقم العملية 12341234", 1)])
        try insightMerge(
            store, [insightMessage("real", insightCustomer, "حولت ٦٠ جنيه رقم العملية 12341234", 2)], into: accountB)
        let payments = try Payments.find(store).payments
        #expect(payments.count == 1)
        #expect(payments.first?.chatID == insightCustomer)
    }

    @Test func ignoresRemovedMessagesAndStatusPosts() throws {
        let store = try memoryStore()
        try insightMerge(store, [
            insightMessage("a", insightCustomer, "حولت ١٠٠ جنيه", 1),
            insightMessage("b", "status@broadcast", "حولت ١٠٠ جنيه", 1),
            insightMessage("c", "120363000000000009@newsletter", "حولت ١٠٠ جنيه", 1),
        ])
        #expect(try Payments.find(store).payments.count == 1)
        _ = try store.remove(RemovalRequest(account: accountA, chatID: insightCustomer))
        #expect(try Payments.find(store).payments.isEmpty)
    }

    @Test func namesTheSenderInAGroup() throws {
        let store = try memoryStore()
        try insightMerge(
            store, [insightMessage("g", groupOne, "حولت ٣٠٠ جنيه", 1, sender: insightCustomer)],
            contacts: [Contact(id: insightCustomer, phone: "201000000021", name: "سارة")],
            chats: [Chat(id: groupOne, kind: .group, name: "جروب التدريب")])
        let record = try #require(try Payments.find(store).payments.first)
        #expect(record.chatName == "جروب التدريب")
        #expect(record.contactName == "سارة")
        #expect(record.phone == "201000000021")
        let encoded = try JSONEncoder().encode(try Payments.find(store))
        #expect(try JSONDecoder().decode(PaymentReport.self, from: encoded).payments.count == 1)
    }
}
