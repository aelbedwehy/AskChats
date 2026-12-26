import Foundation
@testable import OldNumberCore

let accountA = AccountID(rawValue: "201000000001")!
let accountB = AccountID(rawValue: "201000000002")!
let chatOne = "201000000011@c.us"
let groupOne = "120363000000000001@g.us"

func day(_ n: Double) -> Date { Date(timeIntervalSinceReferenceDate: 800_000_000 + n * 86_400) }

func memoryStore() throws -> ArchiveStore { try ArchiveStore(inMemory: ()) }

func message(
    _ stanza: String, chat: String = chatOne, text: String? = "hello", at date: Date? = day(0),
    kind: MessageKind = .text, media: MediaInfo? = nil, sender: String? = nil,
    edited: Bool = false, deleted: Bool = false
) -> Message {
    Message(
        key: MessageKey(chatID: chat, stanzaID: stanza), senderID: sender, isFromMe: false, sentAt: date,
        kind: kind, sourceType: kind.rawValue, text: text, media: media, isEdited: edited, isDeletedAtSource: deleted
    )
}

func batch(_ messages: Message...) -> PullBatch { PullBatch(messages: messages) }

func allMessages(_ store: ArchiveStore, _ account: AccountID = accountA, chat: String = chatOne) throws -> [ArchivedMessage] {
    try store.messages(account: account, chatID: chat, before: nil, limit: 10_000)
}

/// A scratch folder removed when the value goes away.
final class Scratch: Sendable {
    let url: URL
    init() throws {
        url = FileManager.default.temporaryDirectory.appendingPathComponent("oldnumber-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }
    deinit { try? FileManager.default.removeItem(at: url) }

    func path(_ name: String) -> URL { url.appendingPathComponent(name) }

    @discardableResult
    func write(_ text: String, to name: String) throws -> URL {
        let file = path(name)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
        return file
    }
}
