import Testing
@testable import OldNumberCore

private let me = "201000000001", friend = "201000000002", member = "201000000003"
private let friendChat = "\(friend)@c.us", groupChat = "2010000000-0@g.us"
private let options = PullOptions(recheckSince: Date(timeIntervalSinceReferenceDate: 800_000_000))

/// One direct chat (session 1) and three groups that make `me` the owner.
private func fixture(_ home: TempFolder, walMode: Bool = false) throws -> (ChatStorageFixture, URL) {
    let url = home.url.appendingPathComponent(ChatStorageFixture.path)
    let database = try ChatStorageFixture(at: url, walMode: walMode)
    try database.groups([[me, member], [me], [me]])
    try database.session(1, "\(friend)@s.whatsapp.net", "Friend", archived: true)
    try database.pushName(1, "\(member)@s.whatsapp.net", "Pushed Name")
    return (database, url)
}

private func pull(_ url: URL, archived: Set<MessageKey> = []) async throws -> RecordingSink {
    let sink = RecordingSink(archived: archived)
    try await MacAppReader(database: url).pull(options: options, into: sink)
    return sink
}

@Suite struct MacAppReaderTests {
    @Test func readsTheOwnersNumber() async throws {
        let home = try TempFolder()
        let (_, url) = try fixture(home)
        #expect(try await MacAppReader(database: url).currentAccount() == account(me))
    }

    @Test func failsClearlyWhenTheNumberOrTheFileCannotBeFound() async throws {
        let home = try TempFolder()
        let url = home.url.appendingPathComponent(ChatStorageFixture.path)
        await #expect(throws: SourceError.self) { try await MacAppReader(database: url).currentAccount() }
        _ = try ChatStorageFixture(at: url)
        await #expect(throws: SourceError.accountUnreadable) { try await MacAppReader(database: url).currentAccount() }
    }

    @Test func mapsMessagesChatsAndSenders() async throws {
        let home = try TempFolder()
        let (database, url) = try fixture(home)
        try database.message(1, stanza: "A", session: 1, text: "hi", from: "\(friend)@s.whatsapp.net", starred: true)
        try database.message(2, stanza: "B", session: 100, text: "yo", member: 1002, parent: 1)
        try database.message(3, stanza: "C", session: 1, fromMe: true, type: 14, text: "gone")
        let sink = try await pull(url)
        let messages = Dictionary(uniqueKeysWithValues: await sink.messages.map { ($0.key.stanzaID, $0) })
        let first = try #require(messages["A"])
        #expect(first.key.chatID == friendChat && first.senderName == "Friend" && first.isStarred)
        #expect(first.sentAt == Date(timeIntervalSinceReferenceDate: 700_000_000))
        #expect(first.sourceType == "0" && first.kind == .text)
        let reply = try #require(messages["B"])
        #expect(reply.senderID == "\(member)@c.us" && reply.senderName == "Pushed Name")
        #expect(reply.quotedStanzaID == "A" && reply.quotedText == "hi")
        #expect(messages["C"]?.isDeletedAtSource == true && messages["C"]?.text == nil)
        let chat = try #require(await sink.chats.first { $0.id == friendChat })
        #expect(chat == Chat(id: friendChat, kind: .person, name: "Friend", isArchived: true))
        #expect(await sink.contacts.contains { $0.id == "\(member)@c.us" && $0.name == "Pushed Name" })
    }

    @Test func aMessageFromAForgottenChatStillGetsAChat() async throws {
        let home = try TempFolder()
        let (database, url) = try fixture(home)
        try database.message(1, stanza: "O", session: 999, text: "orphan")
        let sink = try await pull(url)
        #expect(await sink.messages.map(\.key.chatID) == ["session-999"])
        #expect(await sink.chats.contains { $0.id == "session-999" && $0.kind == .other })
    }

    @Test func fillsMediaDetailsWithoutCopyingFiles() async throws {
        let home = try TempFolder()
        let (database, url) = try fixture(home)
        try database.media(1, path: "Media/x/photo.jpg", title: "sunset", size: 2048)
        try database.media(2, title: "invoice.pdf", size: 10)
        try database.media(3, path: "Media/x/note.opus", size: 0, duration: 7)
        try database.message(1, stanza: "I", session: 1, type: 1, media: 1)
        try database.message(2, stanza: "D", session: 1, type: 8, media: 2)
        try database.message(3, stanza: "V", session: 1, type: 3, media: 3)
        let messages = Dictionary(uniqueKeysWithValues: try await pull(url).messages.map { ($0.key.stanzaID, $0) })
        #expect(messages["I"]?.text == "sunset")
        #expect(messages["I"]?.media == MediaInfo(mimeType: "image/jpeg", fileName: "photo.jpg", byteCount: 2048))
        #expect(messages["D"]?.media?.fileName == "invoice.pdf")
        #expect(messages["V"]?.kind == .voice && messages["V"]?.media?.duration == 7)
        #expect(messages.values.allSatisfy { $0.media?.archivedPath == nil })
    }

    @Test func removesRepeatedRowsKeepingTheRicher() async throws {
        let home = try TempFolder()
        let (database, url) = try fixture(home)
        try database.media(1, path: "Media/x/photo.jpg")
        try database.message(1, stanza: "R", session: 1, type: 1)
        try database.message(2, stanza: "R", session: 1, type: 1, text: "caption", media: 1)
        try database.message(3, stanza: "R", session: 1, type: 1)
        let sink = try await pull(url)
        #expect(await sink.messages.map(\.text) == ["caption"])
        #expect(await sink.asked == [MessageKey(chatID: friendChat, stanzaID: "R")])
    }

    @Test func readsOnlyMissingAndRecentMessages() async throws {
        let home = try TempFolder()
        let (database, url) = try fixture(home)
        try database.message(1, stanza: "old-archived", session: 1, text: "a")
        try database.message(2, stanza: "old-new", session: 1, text: "b")
        try database.message(3, stanza: "recent", session: 1, date: 800_000_001, text: "c")
        let archived = Set(["old-archived", "recent"].map { MessageKey(chatID: friendChat, stanzaID: $0) })
        let sink = try await pull(url, archived: archived)
        #expect(await sink.messages.map(\.key.stanzaID).sorted() == ["old-new", "recent"])
        #expect(await sink.reported.last?.done == 2)
    }

    @Test func manyMessagesArriveInChunks() async throws {
        let home = try TempFolder()
        let (database, url) = try fixture(home)
        try database.bulkMessages(1700, session: 1)
        let sink = try await pull(url)
        #expect(await sink.messages.count == 1700)
        #expect(await sink.batches.map(\.messages.count).filter { $0 > 0 } == [800, 800, 100])
    }

    @Test(arguments: [false, true])
    func seesTheWALAndChangesNothing(writerStaysOpen: Bool) async throws {
        let home = try TempFolder()
        let url = home.url.appendingPathComponent(ChatStorageFixture.path)
        var writer: ChatStorageFixture? = try fixture(home, walMode: true).0
        try writer?.message(1, stanza: "W", session: 1, text: "still in the log")
        if !writerStaysOpen { writer = nil }
        let before = try Data(contentsOf: url)
        #expect(try await pull(url).messages.map(\.text) == ["still in the log"])
        #expect(try Data(contentsOf: url) == before)
        withExtendedLifetime(writer) {}
    }

    @Test func refusesAnUnfamiliarDatabase() async throws {
        let home = try TempFolder()
        let (database, url) = try fixture(home)
        try await database.queue.write { try $0.execute(sql: "ALTER TABLE ZWAMESSAGE RENAME COLUMN ZSTANZAID TO ZOTHER") }
        let sink = RecordingSink()
        await #expect(throws: SourceError.self) {
            try await MacAppReader(database: url).pull(options: options, into: sink)
        }
        #expect(await sink.batches.isEmpty)
    }
}
