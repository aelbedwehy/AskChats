import Foundation
import GRDB
import UniformTypeIdentifiers

enum MacAppMapper {
    private static let kinds: [Int: MessageKind] = [
        0: .text, 1: .image, 2: .video, 3: .voice, 4: .contact, 5: .location, 6: .system, 7: .link,
        8: .document, 10: .system, 11: .gif, 14: .deleted, 15: .sticker, 46: .poll, 59: .call,
    ]
    private static let documentType = 8
    /// Types whose words may be in the media item's title instead of the message.
    private static let titled: Set<Int> = [1, 2, 7, 8, 11]

    static func message(_ row: Row, directory: MacAppDirectory) -> Message {
        let type: Int = row["type"] ?? -1
        let kind = kinds[type] ?? .unknown
        let isDeleted = kind == .deleted
        let isFromMe: Bool = row["fromMe"] ?? false
        let key = MacAppRows.key(rowID: row["pk"], stanza: row["stanza"], session: row["session"], directory: directory)
        let sender = isFromMe ? nil : senderID(row, chatID: key.chatID)
        return Message(
            key: key, senderID: sender, senderName: sender.flatMap(directory.displayName), isFromMe: isFromMe,
            sentAt: MacAppRows.date(row["date"]), kind: kind, sourceType: String(type),
            text: isDeleted ? nil : text(row, type: type, kind: kind),
            media: kind.isMedia ? media(row, type: type) : nil,
            quotedStanzaID: row["quotedStanza"], quotedText: row["quotedText"],
            isStarred: row["starred"] ?? false, isDeletedAtSource: isDeleted)
    }

    private static func senderID(_ row: Row, chatID: String) -> String? {
        let member: String? = row["memberJID"]
        if let member { return WhatsAppID.normalized(member) }
        // In a group without a member row the sender is unknown, not the group.
        guard WhatsAppID.chatKind(chatID) == .person else { return nil }
        let from: String? = row["fromJID"]
        return from.map(WhatsAppID.normalized) ?? chatID
    }

    private static func text(_ row: Row, type: Int, kind: MessageKind) -> String? {
        let text: String? = row["text"]
        let title: String? = titled.contains(type) ? row["title"] : nil
        let words = [text, title].lazy.compactMap { $0 }.first { !$0.isEmpty }
        guard kind == .location else { return words }
        let latitude: Double? = row["latitude"], longitude: Double? = row["longitude"]
        let place = latitude.flatMap { lat in longitude.map { "\(lat), \($0)" } }
        let lines = [words, place].compactMap { $0 }
        return lines.isEmpty ? nil : lines.joined(separator: "\n")
    }

    private static func media(_ row: Row, type: Int) -> MediaInfo {
        let path: String? = row["path"], title: String? = row["title"]
        let stored = path.map { URL(fileURLWithPath: $0) }
        let name = type == documentType ? title ?? stored?.lastPathComponent : stored?.lastPathComponent
        let ending = stored?.pathExtension ?? name.map { URL(fileURLWithPath: $0).pathExtension }
        let size: Int64? = row["size"], duration: Double? = row["duration"]
        return MediaInfo(
            mimeType: ending.flatMap { UTType(filenameExtension: $0)?.preferredMIMEType }, fileName: name,
            byteCount: size.flatMap { $0 > 0 ? $0 : nil }, duration: duration.flatMap { $0 > 0 ? $0 : nil })
    }
}
