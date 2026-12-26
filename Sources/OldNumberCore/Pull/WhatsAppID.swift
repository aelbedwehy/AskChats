import Foundation

/// WhatsApp addresses (`user@server`). Both sources write them the same way here, so that backing up
/// one number from the browser and from the Mac app does not store a chat twice.
enum WhatsAppID {
    /// Drops the device suffix and writes phone addresses as `@c.us`.
    static func normalized(_ jid: String) -> String {
        let parts = jid.split(separator: "@", maxSplits: 1)
        guard parts.count == 2 else { return jid }
        let user = parts[0].prefix { $0 != ":" }
        let server = parts[1] == "s.whatsapp.net" ? "c.us" : String(parts[1])
        return "\(user)@\(server)"
    }

    static func user(_ jid: String) -> String { String(jid.prefix { $0 != "@" && $0 != ":" }) }

    /// The number, only for addresses that really are phone numbers.
    static func phone(_ jid: String) -> String? {
        let normal = normalized(jid)
        return normal.hasSuffix("@c.us") ? user(normal) : nil
    }

    static func chatKind(_ jid: String) -> ChatKind {
        switch jid.split(separator: "@").last {
        case "g.us": .group
        case "newsletter": .channel
        case "broadcast", "status": .broadcast
        case "c.us", "s.whatsapp.net", "lid": .person
        default: .other
        }
    }
}

/// `<fromMe>_<chat>_<stanza>[_<participant>]`
struct MessageID {
    var isFromMe: Bool
    var chat: String
    var stanza: String
    var participant: String?

    init?(_ text: String) {
        let parts = text.split(separator: "_", omittingEmptySubsequences: false).map(String.init)
        guard parts.count >= 3, parts[0] == "true" || parts[0] == "false",
              parts[1].contains("@"), !parts[2].isEmpty else { return nil }
        isFromMe = parts[0] == "true"
        chat = parts[1]
        stanza = parts[2]
        participant = parts.count > 3 && parts[3].contains("@") ? parts[3] : nil
    }
}
