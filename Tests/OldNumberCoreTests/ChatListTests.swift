import Foundation
import Testing
@testable import OldNumberCore

@Suite struct ChatListTests {
    private func names(_ store: ArchiveStore, filter: String = "") throws -> [String] {
        try store.chats(account: accountA, nameFilter: filter).map(\.chat.name)
    }

    @Test func messageBeforeItsChatGetsAPlaceholderThatIsNamedLater() throws {
        let store = try memoryStore()
        _ = try store.merge(batch(message("1", chat: groupOne)), into: accountA, at: day(1))
        let placeholder = try #require(try store.chats(account: accountA, nameFilter: "").first)
        #expect(placeholder.chat.kind == .group)
        #expect(placeholder.chat.name == "120363000000000001")
        let named = PullBatch(chats: [Chat(id: groupOne, kind: .group, name: "العيلة")])
        _ = try store.merge(named, into: accountA, at: day(2))
        #expect(try names(store) == ["العيلة"])
    }

    @Test(arguments: ["", "201000000011", "+20 111 111 1111", "201000000011@c.us"])
    func numberOrIDNeverReplacesARealName(weak: String) throws {
        let store = try memoryStore()
        let real = PullBatch(chats: [Chat(id: chatOne, kind: .person, name: "Mona")], messages: [message("1")])
        _ = try store.merge(real, into: accountA, at: day(1))
        _ = try store.merge(PullBatch(chats: [Chat(id: chatOne, kind: .other, name: weak)]), into: accountA, at: day(2))
        let chat = try #require(try store.chats(account: accountA, nameFilter: "").first).chat
        #expect(chat.name == "Mona")
        #expect(chat.kind == .person)
    }

    @Test func contactNameFillsAChatWithoutOne() throws {
        let store = try memoryStore()
        _ = try store.merge(batch(message("1", sender: chatOne)), into: accountA, at: day(1))
        let contacts = PullBatch(contacts: [Contact(id: chatOne, phone: "201000000011", name: "سارة")])
        _ = try store.merge(contacts, into: accountA, at: day(2))
        #expect(try names(store) == ["سارة"])
        #expect(try allMessages(store)[0].message.senderName == "سارة")
    }

    @Test func lidChatTakesTheNameSavedForItsPhone() throws {
        let store = try memoryStore()
        let pull = PullBatch(
            contacts: [Contact(id: "555@lid", phone: "201000000011"), Contact(id: chatOne, phone: "201000000011", name: "Omar")],
            messages: [message("1", chat: "555@lid")])
        _ = try store.merge(pull, into: accountA, at: day(1))
        #expect(try names(store) == ["Omar"])
    }

    @Test func listIsNewestFirstWithCountsPreviewsAndFilter() throws {
        let store = try memoryStore()
        let pull = PullBatch(
            chats: [
                Chat(id: chatOne, kind: .person, name: "أحمد"), Chat(id: groupOne, kind: .group, name: "Work", isArchived: true),
                Chat(id: "empty@c.us", kind: .person, name: "No messages"),
            ],
            messages: [
                message("1", text: "first", at: day(1)), message("2", text: "line one\nline two", at: day(2)),
                message("3", chat: groupOne, text: nil, at: day(3), kind: .voice, media: MediaInfo()),
            ])
        _ = try store.merge(pull, into: accountA, at: day(4))
        let chats = try store.chats(account: accountA, nameFilter: "")
        #expect(chats.map(\.chat.name) == ["Work", "أحمد"])
        #expect(chats.map(\.messageCount) == [1, 2])
        #expect(chats.map(\.lastMessagePreview) == ["Voice message", "line one line two"])
        #expect(chats[0].lastMessageAt == day(3))
        #expect(chats[0].chat.isArchived)
        #expect(try names(store, filter: "احمد") == ["أحمد"])
        #expect(try names(store, filter: "wor") == ["Work"])
        #expect(try names(store, filter: "zzz").isEmpty)
    }

    @Test(arguments: [
        (MessageKind.image, nil as String?, "Photo"), (.video, nil, "Video"), (.sticker, nil, "Sticker"),
        (.document, "bill.pdf", "bill.pdf"), (.document, nil, "Document"), (.deleted, nil, "Deleted message"),
    ])
    func mediaPreviewsUsePlainWords(kind: MessageKind, fileName: String?, expected: String) throws {
        let store = try memoryStore()
        let media = MediaInfo(fileName: fileName)
        _ = try store.merge(batch(message("1", text: nil, kind: kind, media: media)), into: accountA, at: day(1))
        #expect(try store.chats(account: accountA, nameFilter: "").first?.lastMessagePreview == expected)
    }
}
