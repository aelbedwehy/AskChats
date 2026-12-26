import Foundation

protocol ChatFormat {
    var timeZone: TimeZone { get }
    var footer: String { get }
    func header(chat: Chat) -> String
    func entry(_ archived: ArchivedMessage, in chat: Chat) -> String
}

extension ChatFormat {
    func time(_ date: Date?) -> String {
        guard let date else { return "Unknown time" }
        let style = Date.ISO8601FormatStyle(timeZone: timeZone)
            .year().month().day().dateTimeSeparator(.space).time(includingFractionalSeconds: false)
        return String(date.formatted(style).prefix(16))
    }

    func sender(_ message: Message, in chat: Chat) -> String {
        if message.isFromMe { return "Me" }
        if let name = message.senderName { return name }
        if chat.kind == .person { return chat.name }
        return message.senderID.map { String($0.prefix { $0 != "@" }) } ?? "Unknown"
    }

    /// The "[Photo] name" line for anything that is not plain text.
    func attachment(_ message: Message) -> String? {
        guard message.kind.isMedia || message.text == nil else { return nil }
        let word = MessagePreview.placeholder(kind: message.kind, fileName: nil)
        guard let fileName = message.media?.fileName else { return "[\(word)]" }
        return "[\(word)] \(fileName)"
    }

    func marks(_ message: Message) -> String {
        var marks: [String] = []
        if message.isForwarded { marks.append("(forwarded)") }
        if message.isEdited { marks.append("(edited)") }
        if message.isDeletedAtSource { marks.append("(deleted in WhatsApp)") }
        return marks.joined(separator: " ")
    }

    func reactionLine(_ reactions: [Reaction]) -> String? {
        guard !reactions.isEmpty else { return nil }
        return reactions.map { "\($0.emoji) \($0.senderName ?? String($0.senderID.prefix { $0 != "@" }))" }
            .joined(separator: ", ")
    }
}

struct TextFormat: ChatFormat {
    let timeZone: TimeZone
    let footer = ""

    func header(chat: Chat) -> String { "\(singleLine(chat.name))\n\n" }

    func entry(_ archived: ArchivedMessage, in chat: Chat) -> String {
        let message = archived.message
        let mark = marks(message)
        var head = "[\(time(message.sentAt))] \(singleLine(sender(message, in: chat))):"
        if !mark.isEmpty { head += " " + mark }
        var body: [String] = []
        if let quoted = message.quotedText { body.append("> " + singleLine(quoted)) }
        if let attachment = attachment(message) { body.append(singleLine(attachment)) }
        if let text = message.text { body += text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init) }
        if let reactions = reactionLine(archived.reactions) { body.append(singleLine(reactions)) }
        // Indented, so a line inside a message cannot pass for the start of another one.
        return ([head] + body.map { "    " + $0 }).joined(separator: "\n") + "\n"
    }

    private func singleLine(_ text: String) -> String {
        text.split(whereSeparator: \.isNewline).joined(separator: " ")
    }
}
