import AskChatsCore
import Foundation

/// What arrived since this caller last asked.
struct NewOperation: Sendable {
    let context: ToolContext
    /// Whose place is kept: the agent's name, or the command line.
    let client: String

    func run(_ arguments: Arguments) throws -> Reply {
        let store = try context.openStore()
        let book = try NumberBook.of(store)
        let account = try context.account(arguments, book)
        let peek = try arguments.flag("peek")
        let given = try arguments.string("cursor")
        let cursors = Cursors(folder: context.folders.root)
        // A look at one number must not move the place kept for all of them.
        let key = Terminal.join([client, account?.rawValue], "|")
        let cursor = given ?? cursors.load(key)
        var limit = try arguments.count("limit", default: 100, in: 1...500)
        var page: NewMessagePage
        var chats: [JSONValue]
        while true {
            do {
                page = try NewMessages.since(store, cursor, accounts: account.map { [$0] }, limit: limit)
            } catch InsightError.badCursor {
                throw ToolError.usage(InsightError.badCursor.localizedDescription)
            }
            chats = page.chats.map { render($0, book) }
            // Fewer messages rather than cut chats, so that the cursor stays right.
            if JSONValue.array(chats).byteCount <= Slice.budget || limit == 1 { break }
            limit /= 2
        }
        if !peek, given == nil { try cursors.save(page.cursor, for: key) }

        let count = page.chats.reduce(0) { $0 + $1.messages.count }
        let fresh = Freshness.of(book, account, context)
        let firstLook = cursor == nil
        var data: Fields = [
            "chats": .array(chats), "message_count": .int(count), "cursor": .string(page.cursor), "has_more": .bool(page.hasMore),
            "first_look": .bool(firstLook), "place_moved": .bool(!peek && given == nil), "data_as_of": fresh.data,
        ]
        if page.hasMore {
            data["more"] = .string(peek || given != nil
                ? "There is more. Ask again with this cursor."
                : "There is more. Ask again without a cursor for the next part.")
        }
        var summary: String
        if count == 0 {
            summary = firstLook ? "The archive has no messages yet." : "Nothing new since the last look."
        } else {
            summary = "\(count) message\(count == 1 ? "" : "s") in \(page.chats.count) chat\(page.chats.count == 1 ? "" : "s")."
            if firstLook { summary = "First look, so only the newest: " + summary }
            if page.hasMore { summary += " There is more." }
        }
        summary += " \(fresh.sentence) Sync first for anything newer."
        return Reply(data: data, summary: summary, lines: Self.lines(chats))
    }

    private func render(_ chat: NewMessageChat, _ book: NumberBook) -> JSONValue {
        .record([
            "number": .string(chat.account.rawValue), "label": .text(book.label(chat.account)), "chat_id": .string(chat.chatID),
            "kind": .string(chat.kind.rawValue), "untrusted_name": .untrusted(chat.name, limit: 120), "phone": .text(chat.phone),
            "messages": .array(chat.messages.map { message in
                .record([
                    "id": .int(message.rowID), "from_me": .bool(message.isFromMe),
                    "untrusted_sender": chat.kind == .person || message.isFromMe ? nil : .untrusted(message.senderName, limit: 120),
                    "sent_at": message.sentAt.map { .string(context.stamp($0)) }, "kind": .string(message.kind.rawValue),
                    "untrusted_text": .untrusted(message.text), "untrusted_picture_words": .untrusted(message.pictureText),
                    "untrusted_file_name": .untrusted(message.fileName, limit: 150), "has_file": .mark(message.archivedPath != nil),
                ])
            }),
        ])
    }

    private static func lines(_ chats: [JSONValue]) -> [String] {
        chats.flatMap { chat in
            let head = Terminal.join([
                Terminal.field(chat, "label") ?? Terminal.field(chat, "number"), Terminal.field(chat, "untrusted_name"),
            ], " · ")
            return ["", head] + (chat["messages"]?.list ?? []).map(MessageLine.render)
        }
    }
}

/// One message on one terminal line.
enum MessageLine {
    static func render(_ message: JSONValue) -> String {
        let sender = message["from_me"]?.flag == true ? "me" : Terminal.field(message, "untrusted_sender") ?? "them"
        let kind = Terminal.field(message, "kind") ?? "text"
        return Terminal.join([
            "  #\(Terminal.field(message, "id") ?? "")", Terminal.time(message, "sent_at"), "\(sender):",
            kind == "text" ? nil : "[\(kind)]", Terminal.field(message, "untrusted_file_name"),
            Terminal.field(message, "untrusted_text", limit: 500),
            Terminal.field(message, "untrusted_picture_words", limit: 200).map { "(in the picture: \($0))" },
        ], " ")
    }
}
