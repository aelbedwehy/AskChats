import Foundation
import Testing
@testable import OldNumberCore

@Suite struct SearchTests {
    private func store(with texts: [String]) throws -> ArchiveStore {
        let store = try memoryStore()
        let messages = texts.enumerated().map { message(String($0.offset), text: $0.element, at: day(Double($0.offset))) }
        _ = try store.merge(PullBatch(messages: messages), into: accountA, at: day(100))
        return store
    }

    private func texts(_ store: ArchiveStore, _ query: String) throws -> [String] {
        try store.search(query, account: nil, limit: 50).compactMap(\.message.message.text)
    }

    @Test(arguments: [
        ("أحمد", "احمد"), ("احمد", "أحمد"), ("إسلام", "اسلام"), ("آسف", "اسف"), ("ٱلله", "الله"),
        ("مستشفى", "مستشفي"), ("مدرسة", "مدرسه"), ("مسؤول", "مسوول"), ("رئيس", "رييس"),
        ("مُحَمَّدٌ", "محمد"), ("محمد", "مُحَمَّد"), ("جمـــيل", "جميل"), ("HeLLo", "hello"), ("Café", "cafe"),
    ])
    func arabicAndLatinVariantsMatch(stored: String, query: String) throws {
        let store = try store(with: [stored, "unrelated"])
        #expect(try texts(store, query) == [stored])
    }

    @Test func lastWordMatchesAsPrefixOnly() throws {
        let store = try store(with: ["invoice number forty"])
        #expect(try texts(store, "invoice num").count == 1)
        #expect(try texts(store, "inv number").isEmpty)
        #expect(try texts(store, "فاتو").isEmpty)
    }

    @Test(arguments: [
        "\"", "\"unclosed", "*", "-", "a -b", "AND", "OR NOT", "(", ")", "((x", "x:y", "^", "NEAR(a b)",
        "", "   ", "'; DROP TABLE message; --", "a\u{0}b", "{text}:", "+",
    ])
    func hostileInputNeverThrows(query: String) throws {
        let store = try store(with: ["a plain message"])
        _ = try store.search(query, account: nil, limit: 10)
        _ = try store.search(query, account: accountA, limit: 10)
    }

    @Test func operatorsAreOrdinaryWords() throws {
        let store = try store(with: ["salt and pepper", "salt only"])
        #expect(try texts(store, "salt AND") == ["salt and pepper"])
    }

    @Test func emptyQueryAndZeroLimitReturnNothing() throws {
        let store = try store(with: ["something"])
        #expect(try texts(store, "").isEmpty)
        #expect(try store.search("something", account: nil, limit: 0).isEmpty)
    }

    @Test func editedTextIsReindexed() throws {
        let store = try store(with: ["bananas"])
        _ = try store.merge(batch(message("0", text: "mangoes", edited: true)), into: accountA, at: day(200))
        #expect(try texts(store, "bananas").isEmpty)
        #expect(try texts(store, "mangoes") == ["mangoes"])
    }

    @Test func deletedMessagesStaySearchable() throws {
        let store = try store(with: ["secret recipe"])
        _ = try store.merge(batch(message("0", text: nil, kind: .deleted, deleted: true)), into: accountA, at: day(200))
        #expect(try texts(store, "recipe") == ["secret recipe"])
    }

    @Test func fileNamesAreSearchable() throws {
        let store = try memoryStore()
        let media = MediaInfo(fileName: "عقد_الإيجار-2026.pdf")
        _ = try store.merge(batch(message("1", text: nil, kind: .document, media: media)), into: accountA, at: day(1))
        #expect(try store.search("الايجار", account: nil, limit: 5).count == 1)
        #expect(try store.search("2026.pdf", account: nil, limit: 5).count == 1)
    }

    @Test func resultsAreNewestFirstAndFilteredByAccount() throws {
        let store = try store(with: ["report one", "report two"])
        _ = try store.merge(batch(message("9", text: "report other", at: day(50))), into: accountB, at: day(100))
        #expect(try texts(store, "report") == ["report other", "report two", "report one"])
        let onlyA = try store.search("report", account: accountA, limit: 10)
        #expect(onlyA.map(\.account) == [accountA, accountA])
        #expect(onlyA.first?.chat.id == chatOne)
        #expect(try store.search("report", account: nil, limit: 1).count == 1)
    }
}
