import Foundation
import GRDB
import Testing
@testable import AskChatsCore

private let lid = "55500000000009@lid"
private let phoneChat = "201000000099@c.us"
private let number = "201000000099"

/// One pull as the engine does it, before and after WhatsApp knows the number behind a private ID.
private func pull(
    _ store: ArchiveStore, _ rows: [(id: String, text: String)], phone: String?, day: Double,
    reactions: [Reaction] = [], name: String = "Sami"
) throws {
    var contact: [String: Any] = ["id": lid, "pushname": name]
    if let phone { contact["phoneNumber"] = "\(phone)@c.us" }
    let directory = ContactDirectory(rows: [JSONObject(contact)])
    let mapper = WebMapper(directory: directory, account: accountA)
    let chats = mapper.chats([JSONObject(["id": lid])], groups: [])
    _ = try store.merge(PullBatch(contacts: directory.contacts, chats: chats), into: accountA, at: AskChatsCoreTests.day(day))
    let messages = rows.compactMap { row in
        mapper.message(JSONObject([
            "id": "false_\(lid)_\(row.id)", "type": "chat", "body": row.text,
            "t": AskChatsCoreTests.day(Double(row.id.count)).timeIntervalSince1970,
        ]))
    }
    _ = try store.merge(PullBatch(messages: messages, reactions: reactions), into: accountA, at: AskChatsCoreTests.day(day))
}

private func chatIDs(_ store: ArchiveStore) throws -> [String] {
    try store.chats(account: accountA, nameFilter: "").map(\.chat.id)
}

private func texts(_ store: ArchiveStore, _ chat: String = phoneChat) throws -> [String?] {
    try allMessages(store, chat: chat).map(\.message.text)
}

private func count(_ store: ArchiveStore, _ sql: String) throws -> Int {
    try store.database.read { try Int.fetchOne($0, sql: sql) ?? 0 }
}

@Suite struct LidChatTests {
    @Test func theChatMovesWhenTheNumberArrives() throws {
        let store = try memoryStore()
        let reaction = Reaction(message: MessageKey(chatID: lid, stanzaID: "a"), senderID: lid, emoji: "👍")
        try pull(store, [("a", "one"), ("bb", "two")], phone: nil, day: 1, reactions: [reaction])
        #expect(try chatIDs(store) == [lid])
        let first = try allMessages(store, chat: lid)
        try store.mediaFailed(first[0].rowID, reason: "gone")
        try store.savePictureText(first[1].rowID, text: "words in it")

        try pull(store, [("a", "one"), ("bb", "two"), ("ccc", "three")], phone: number, day: 2)
        #expect(try chatIDs(store) == [phoneChat])
        #expect(try texts(store) == ["one", "two", "three"])
        #expect(try allMessages(store, chat: phoneChat).prefix(2).map(\.rowID) == first.map(\.rowID))
        #expect(try allMessages(store, chat: phoneChat)[0].reactions.map(\.senderID) == [phoneChat])
        #expect(try store.search("words", account: accountA, limit: 5).map(\.chat.id) == [phoneChat])
        #expect(try store.chats(account: accountA, nameFilter: "")[0].chat.name == "Sami")
        #expect(try count(store, "SELECT COUNT(*) FROM chat") == 1)
        #expect(try count(store, "SELECT COUNT(*) FROM mediaAttempt") == 1)

        // Running it again changes nothing.
        try pull(store, [("a", "one"), ("bb", "two"), ("ccc", "three")], phone: number, day: 3)
        #expect(try texts(store) == ["one", "two", "three"])
        #expect(try count(store, "SELECT COUNT(*) FROM reaction") == 1)
    }

    @Test func aDeletedChatStaysDeleted() throws {
        let store = try memoryStore()
        try pull(store, [("a", "one"), ("bb", "two")], phone: nil, day: 1)
        let removal = try #require(try store.remove(RemovalRequest(account: accountA, chatID: lid)))

        try pull(store, [("a", "one"), ("bb", "two")], phone: number, day: 2)
        #expect(try texts(store).isEmpty)
        #expect(try store.removals().map(\.request.chatID) == [phoneChat])
        #expect(try store.removals().map(\.messages) == [2])
        try store.restore(removal: removal.id)
        #expect(try texts(store) == ["one", "two"])
    }

    @Test func aChatStoredTwiceBecomesOne() throws {
        let store = try memoryStore()
        _ = try store.merge(batch(
            message("a", chat: lid, text: "first words", at: day(1)),
            message("b", chat: lid, text: "only here", at: day(2))), into: accountA, at: day(1))
        // What an earlier version did once the number arrived: the same messages again under the phone.
        _ = try store.merge(batch(
            message("a", chat: phoneChat, text: "changed words", at: day(1)),
            message("c", chat: phoneChat, text: "new", at: day(3))), into: accountA, at: day(5))

        _ = try store.merge(PullBatch(contacts: [Contact(id: lid, phone: number)]), into: accountA, at: day(6))
        #expect(try chatIDs(store) == [phoneChat])
        #expect(try texts(store) == ["changed words", "only here", "new"])
        let joined = try allMessages(store, chat: phoneChat)[0]
        #expect(joined.message.isEdited && !joined.message.isDeletedAtSource)
        #expect(try store.editHistory(messageRowID: joined.rowID).map(\.text) == ["first words"])
        #expect(try store.search("first", account: accountA, limit: 5).isEmpty)
        #expect(try store.search("changed", account: accountA, limit: 5).count == 1)
    }

    @Test func aCopyOfAnErasedMessageIsErasedToo() throws {
        let store = try memoryStore()
        let scratch = try Scratch()
        let media = MediaFolder(root: scratch.url)
        _ = try store.merge(batch(message("a", chat: lid, text: "secret")), into: accountA, at: day(1))
        _ = try store.remove(RemovalRequest(account: accountA, chatID: lid), at: day(1))
        try store.eraseExpiredRemovals(media: media, now: day(40))
        _ = try store.merge(batch(message("a", chat: phoneChat, text: "secret")), into: accountA, at: day(41))

        _ = try store.merge(PullBatch(contacts: [Contact(id: lid, phone: number)]), into: accountA, at: day(42))
        #expect(try texts(store).isEmpty)
        try store.eraseExpiredRemovals(media: media, now: day(42))
        #expect(try count(store, "SELECT COUNT(*) FROM message") == 1)
        #expect(try count(store, "SELECT COUNT(*) FROM message WHERE text IS NOT NULL") == 0)
        #expect(try store.removals().isEmpty)
    }

    @Test func aNumberTheArchiveAlreadyKnowsIsUsed() throws {
        let store = try memoryStore()
        try pull(store, [("a", "one")], phone: number, day: 1)
        #expect(try chatIDs(store) == [phoneChat])
        let key = MessageKey(chatID: lid, stanzaID: "a")
        #expect(try store.missing(from: [key], account: accountA).isEmpty)

        // This pull's contacts do not carry the number.
        try pull(store, [("a", "one"), ("bb", "two")], phone: nil, day: 2)
        #expect(try chatIDs(store) == [phoneChat])
        #expect(try texts(store) == ["one", "two"])
        #expect(try store.chats(account: accountA, nameFilter: "")[0].chat.name == "Sami")
    }

    @Test func nothingToMoveNeverLooksAtMessages() throws {
        let store = try memoryStore()
        _ = try store.merge(PullBatch(
            contacts: [Contact(id: lid, phone: number)],
            messages: [message("a", chat: phoneChat), message("b", chat: "55500000000010@lid")]),
            into: accountA, at: day(1))
        let statements = Statements()
        try store.database.write { db in
            db.trace { statements.add("\($0)") }
            try MergeWriter(db: db, account: accountA).joinPhoneChats()
            db.trace(options: [])
        }
        #expect(!statements.all.isEmpty)
        #expect(!statements.all.contains { $0.contains("message") })
    }
}

private final class Statements: @unchecked Sendable {
    private let lock = NSLock()
    private var lines: [String] = []
    func add(_ line: String) { lock.withLock { lines.append(line) } }
    var all: [String] { lock.withLock { lines } }
}
