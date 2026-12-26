import Foundation
import Testing
@testable import OldNumberCore

@Suite struct PagingTests {
    /// 7 without a date, then 20 sharing one timestamp, then 5 later ones.
    private func seeded() throws -> (ArchiveStore, [String]) {
        let store = try memoryStore()
        let undated = (0..<7).map { message("n\($0)", at: nil) }
        let tied = (0..<20).map { message("t\($0)", at: day(1)) }
        let later = (0..<5).map { message("l\($0)", at: day(2 + Double($0))) }
        _ = try store.merge(PullBatch(messages: later + tied + undated), into: accountA, at: day(10))
        return (store, (undated + tied + later).map(\.key.stanzaID))
    }

    @Test(arguments: [1, 3, 7, 32, 100])
    func pagingBackwardsVisitsEveryMessageOnceInOrder(size: Int) throws {
        let (store, expected) = try seeded()
        var seen: [String] = []
        var cursor: ArchivedMessage?
        repeat {
            let page = try store.messages(account: accountA, chatID: chatOne, before: cursor, limit: size)
            seen = page.map(\.message.key.stanzaID) + seen
            cursor = page.first
        } while cursor != nil
        #expect(seen == expected)
    }

    @Test(arguments: [0, 3, 15, 31])
    func pageAroundAMessageContainsIt(index: Int) throws {
        let (store, expected) = try seeded()
        let hit = try allMessages(store)[index]
        let page = try store.messages(around: hit, account: accountA, chatID: chatOne, limit: 9)
        #expect(page.count == 9)
        #expect(page.contains { $0.rowID == hit.rowID })
        let ids = page.map(\.message.key.stanzaID)
        let start = try #require(expected.firstIndex(of: ids[0]))
        #expect(Array(expected[start..<(start + 9)]) == ids)
    }

    @Test func zeroLimitAndUnknownChatAreEmpty() throws {
        let (store, _) = try seeded()
        #expect(try store.messages(account: accountA, chatID: chatOne, before: nil, limit: 0).isEmpty)
        #expect(try store.messages(account: accountA, chatID: "nobody@c.us", before: nil, limit: 5).isEmpty)
    }
}
