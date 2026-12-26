import AskChatsCore
import Foundation

/// One archived message by its ID, with the words of its picture.
enum MessageLookup {
    /// Asks for the first message after the one before it: the archive's public way to reach a single row.
    /// `nil` for a removed or missing message, and for status and channel posts.
    static func find(_ store: ArchiveStore, _ id: Int64) throws -> (chat: NewMessageChat, message: NewMessage)? {
        guard id > 0 else { return nil }
        let page = try NewMessages.since(store, "m1:\(id - 1)", limit: 1)
        guard let chat = page.chats.first, let message = chat.messages.first, message.rowID == id else { return nil }
        return (chat, message)
    }

    static func pictureWords(_ store: ArchiveStore, _ archived: ArchivedMessage) throws -> String? {
        guard archived.message.kind == .image, archived.message.media?.archivedPath != nil else { return nil }
        return try find(store, archived.rowID)?.message.pictureText
    }
}
