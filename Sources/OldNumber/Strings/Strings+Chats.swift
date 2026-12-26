import OldNumberCore

extension Strings {
    enum Chat {
        static let you = "You"
        static let forwarded = "Forwarded"
        static let edited = "Edited"
        static let starred = "Starred"
        static let archived = "Archived chat"
        static let group = "Group"
        static let deletedKept = "Deleted in WhatsApp, kept here"
        static let deletedUnseen = "Deleted in WhatsApp before it was archived"
        static let quotedUnknown = "Earlier message"
        static let notDownloaded = "Not downloaded"
        static let savedInArchive = "Saved in archive"
        static let loadingOlder = "Loading earlier messages…"
        static let latest = "Jump to latest"
        static let copy = "Copy text"
        static let conversation = "Conversation"
        static func unsupported(_ type: String) -> String { "Unsupported message (\(type))" }
        static func messageCount(_ count: Int) -> String {
            count == 1 ? "1 message" : "\(count.formatted(.number.locale(Strings.locale))) messages"
        }
        static func reaction(_ emoji: String, names: String) -> String { "\(emoji) from \(names)" }

        static func kindName(_ kind: MessageKind) -> String {
            switch kind {
            case .text: "Message"
            case .image: "Photo"
            case .video: "Video"
            case .voice: "Voice message"
            case .audio: "Audio"
            case .document: "Document"
            case .sticker: "Sticker"
            case .gif: "GIF"
            case .contact: "Contact"
            case .location: "Location"
            case .poll: "Poll"
            case .link: "Link"
            case .call: "Call"
            case .system: "Update"
            case .deleted: "Deleted message"
            case .unknown: "Unsupported message"
            }
        }
    }

    enum Search {
        static let prompt = "Search chats and messages"
        static let thisNumber = "This number"
        static let allNumbers = "All numbers"
        static let scope = "Search in"
        static let chats = "Chats"
        static let messages = "Messages"
        static let searching = "Searching…"
    }
}
