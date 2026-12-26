import Foundation
import Testing
@testable import AskChatsCore

let insightCustomer = "201000000021@c.us"
let insightSecondCustomer = "201000000022@c.us"
let insightPrivate = "99000000000001@lid"

func insightMessage(
    _ stanza: String, _ chat: String, _ text: String?, _ day: Double, mine: Bool = false,
    kind: MessageKind = .text, sender: String? = nil
) -> Message {
    var made = message(
        stanza, chat: chat, text: text, at: AskChatsCoreTests.day(day), kind: kind,
        media: kind.isMedia ? MediaInfo(mimeType: "image/png") : nil, sender: sender)
    made.isFromMe = mine
    return made
}

@discardableResult
func insightMerge(
    _ store: ArchiveStore, _ messages: [Message], into account: AccountID = accountA,
    contacts: [Contact] = [], chats: [Chat] = []
) throws -> MergeResult {
    try store.merge(PullBatch(contacts: contacts, chats: chats, messages: messages), into: account, at: day(400))
}

/// The database row of one archived message.
func insightRow(_ store: ArchiveStore, _ stanza: String, _ chat: String, _ account: AccountID = accountA) throws -> Int64 {
    try #require(try allMessages(store, account, chat: chat).first { $0.message.key.stanzaID == stanza }).rowID
}

/// Marks a picture as saved and read, the way media sync and the picture reader would.
func insightPicture(
    _ store: ArchiveStore, _ stanza: String, _ chat: String, words: String?, _ account: AccountID = accountA
) throws {
    let row = try insightRow(store, stanza, chat, account)
    try store.mediaSaved(row, path: "\(account.rawValue)/\(stanza).png")
    if let words { try store.savePictureText(row, text: words) }
}

func insightReceipt(_ amount: String, reference: String) -> String {
    "InstaPay\nTransaction Successful\n\(amount) EGP\nReference Number \(reference)"
}
