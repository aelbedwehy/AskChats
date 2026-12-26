import Foundation
import Testing
@testable import AskChatsCore

@Suite struct FixPaymentTests {
    @Test(arguments: [
        "01012345678", "+201012345678", "00201012345678", "201012345678", ": 01012345678",
    ])
    func aWalletNumberIsNotAReference(number: String) throws {
        let words = "Vodafone Cash\nتم التحويل بنجاح\n500 EGP\nرقم التحويل \(number)"
        let payment = try #require(PaymentParser.parse(words, from: .screenshot, timeZone: .gmt))
        #expect(payment.reference == nil)
    }

    @Test func oneReferenceWithAnotherAmountIsAnotherPayment() throws {
        let store = try memoryStore()
        try insightMerge(store, [
            insightMessage("a", insightCustomer, nil, 1, kind: .image),
            insightMessage("b", insightSecondCustomer, nil, 9, kind: .image),
        ])
        try insightPicture(store, "a", insightCustomer, words: insightReceipt("500", reference: "555500001111"))
        try insightPicture(store, "b", insightSecondCustomer, words: insightReceipt("700", reference: "555500001111"))
        #expect(try Payments.find(store).payments.map(\.payment.amount).sorted() == [500, 700])
    }

    @Test(arguments: ["دفعت ال500 جنيه", "حولتلك بـ500 جنيه", "حولت وال500 جنيه", "دفعت بال500 جنيه", "حولتلك ب500"])
    func anAmountAfterAnAttachedPrefixIsRead(words: String) {
        #expect(PaymentParser.parse(words, from: .claimed, timeZone: .gmt)?.amount == 500)
    }

    @Test(arguments: ["دفعت AB500", "حولت ملف كتاب500"])
    func digitsInsideAWordStayPartOfIt(words: String) {
        #expect(PaymentParser.parse(words, from: .claimed, timeZone: .gmt) == nil)
    }
}

@Suite struct FixNewMessageTests {
    @Test func theFirstLookShowsTheNewestByTime() throws {
        let store = try memoryStore()
        try insightMerge(store, [insightMessage("today", insightCustomer, "today", 10)])
        // Older history archived afterwards gets higher row IDs.
        try insightMerge(store, [
            insightMessage("old1", insightCustomer, "old one", 1), insightMessage("old2", insightCustomer, "old two", 2),
        ])
        let first = try NewMessages.since(store, limit: 1)
        #expect(first.chats.flatMap(\.messages).map(\.text) == ["today"])
        #expect(try NewMessages.since(store, first.cursor).chats.isEmpty)
    }

    @Test func aCursorSurvivesTheNewestRowBeingFolded() throws {
        let store = try memoryStore()
        try insightMerge(store, [insightMessage("a", insightCustomer, "one", 1)])
        try insightMerge(store, [insightMessage("b", insightCustomer, "copy", 2)])
        let seen = try NewMessages.since(store)
        let kept = try insightRow(store, "a", insightCustomer), copy = try insightRow(store, "b", insightCustomer)
        try store.database.write { try PhoneExportSQL.fold($0, copy: copy, into: kept) }
        try insightMerge(store, [insightMessage("c", insightCustomer, "after", 3)])
        #expect(try NewMessages.since(store, seen.cursor).chats.flatMap(\.messages).map(\.text) == ["after"])
        #expect(try insightRow(store, "c", insightCustomer) > copy)
    }
}
