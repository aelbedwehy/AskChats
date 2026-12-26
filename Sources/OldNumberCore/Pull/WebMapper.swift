import Foundation

/// Pure mapping from the page's JSON to the archive's types.
struct WebMapper {
    let directory: ContactDirectory
    let account: AccountID?

    func key(_ id: MessageID) -> MessageKey {
        MessageKey(chatID: directory.canonical(id.chat), stanzaID: id.stanza)
    }

    /// `nil` when the row has no usable ID.
    func message(_ row: JSONObject) -> Message? {
        guard let id = row.string("id").flatMap(MessageID.init) else { return nil }
        let type = row.string("type") ?? "unknown"
        let kind = Self.kind(type, row: row)
        let isDeleted = kind == .deleted
        let sender = id.isFromMe ? nil : senderID(id, row: row)
        return Message(
            key: key(id), senderID: sender, senderName: sender.flatMap(directory.displayName), isFromMe: id.isFromMe,
            sentAt: row.number("t").map { Date(timeIntervalSince1970: $0) }, kind: kind, sourceType: type,
            text: isDeleted ? nil : Self.text(kind, row: row), media: kind.isMedia ? Self.media(row) : nil,
            quotedStanzaID: row.string("quotedId"), quotedText: row.string("quotedText"),
            isForwarded: row.bool("forwarded"), isStarred: row.bool("starred"), isEdited: row.bool("edited"),
            isDeletedAtSource: isDeleted)
    }

    private func senderID(_ id: MessageID, row: JSONObject) -> String? {
        let author = row.string("author") ?? id.participant
        // In a group or broadcast without an author the sender is unknown, not the chat.
        let isShared = [.group, .broadcast].contains(WhatsAppID.chatKind(id.chat))
        let sender = isShared ? author : author ?? row.string("from") ?? id.chat
        return sender.map(directory.canonical)
    }

    static func kind(_ type: String, row: JSONObject) -> MessageKind {
        switch type {
        case "chat": row.string("url") == nil ? .text : .link
        case "image", "album": .image
        case "video": row.bool("isGif") ? .gif : .video
        case "ptv": .video
        case "ptt": .voice
        case "audio": .audio
        case "document": .document
        case "sticker": .sticker
        case "gif": .gif
        case "vcard", "multi_vcard": .contact
        case "location", "live_location": .location
        case "poll_creation": .poll
        case "call_log": .call
        case "revoked": .deleted
        case "gp2", "e2e_notification", "notification", "notification_template", "protocol",
             "broadcast_notification", "newsletter_notification": .system
        default: .unknown
        }
    }

    private static func media(_ row: JSONObject) -> MediaInfo {
        MediaInfo(mimeType: row.string("mimetype"), fileName: row.string("filename"),
                  byteCount: row.integer("size"), duration: row.number("duration"))
    }
}
