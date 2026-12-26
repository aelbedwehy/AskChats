import AskChatsCore
import Foundation

/// Searching, listing and reading chats.
struct ChatOperations: Sendable {
    let context: ToolContext

    /// Dates are applied after searching, so this many matches are looked through at most.
    private static let searchCeiling = 5_000

    // MARK: Search

    func search(_ arguments: Arguments) throws -> Reply {
        let store = try context.openStore()
        let book = try NumberBook.of(store)
        let account = try context.account(arguments, book)
        let query = try arguments.required("query")
        let period = try Period.read(arguments, context)
        let limit = try arguments.count("limit", default: 20, in: 1...100)
        let offset = try arguments.offset
        let dated = period != Period()
        let wanted = dated ? Self.searchCeiling : min(offset + limit + 1, Self.searchCeiling)
        let found = try store.search(query, account: account, limit: wanted)
        let hits = !dated ? found : found.filter { hit in
            guard let date = hit.message.message.sentAt else { return false }
            return (period.from.map { date >= $0 } ?? true) && (period.to.map { date < $0 } ?? true)
        }
        let slice = try Slice.take(total: hits.count, offset: offset, limit: limit) { index in
            let hit = hits[index]
            return .record([
                "number": .string(hit.account.rawValue), "label": .text(book.label(hit.account)), "chat_id": .string(hit.chat.id),
                "untrusted_chat_name": .untrusted(hit.chat.name, limit: 120),
            ]).merging(try message(store, hit.message, in: hit.chat, textLimit: 600))
        }
        let fresh = Freshness.of(book, account, context)
        var data = slice.paging(total: found.count < wanted ? hits.count : nil)
        data["results"] = .array(slice.items)
        data["data_as_of"] = fresh.data
        if found.count == Self.searchCeiling {
            data["note"] = .string("Only the newest \(Self.searchCeiling) matches were looked through. Use more words.")
        }
        let summary = slice.items.isEmpty
            ? "Nothing found. \(fresh.sentence)"
            : "\(slice.items.count) match(es), newest first.\(slice.hasMore ? " There is more." : "") \(fresh.sentence)"
        return Reply(data: data, summary: summary, lines: slice.items.flatMap { item in
            [Terminal.join([
                Terminal.field(item, "label") ?? Terminal.field(item, "number"), Terminal.field(item, "untrusted_chat_name"),
                Terminal.field(item, "chat_id"),
            ], " · "), MessageLine.render(item)]
        })
    }

    // MARK: Chats

    private struct Listed {
        var account: AccountID
        var summary: ChatSummary
    }

    private func chats(_ store: ArchiveStore, _ book: NumberBook, _ account: AccountID?, name: String) throws -> [Listed] {
        let accounts = account.map { [$0] } ?? book.entries.map(\.account)
        return try accounts.flatMap { number in
            try store.chats(account: number, nameFilter: name).map { Listed(account: number, summary: $0) }
        }.sorted { ($0.summary.lastMessageAt ?? .distantPast) > ($1.summary.lastMessageAt ?? .distantPast) }
    }

    private func render(_ listed: Listed, _ book: NumberBook) -> JSONValue {
        let summary = listed.summary
        return .record([
            "number": .string(listed.account.rawValue), "label": .text(book.label(listed.account)), "chat_id": .string(summary.chat.id),
            "kind": .string(summary.chat.kind.rawValue), "untrusted_name": .untrusted(summary.chat.name, limit: 120),
            "messages": .int(summary.messageCount), "last_message_at": summary.lastMessageAt.map { .string(context.stamp($0)) },
            "untrusted_last_message": .untrusted(summary.lastMessagePreview, limit: 120),
        ])
    }

    private static func line(_ chat: JSONValue) -> String {
        Terminal.join([
            Terminal.time(chat, "last_message_at"), Terminal.field(chat, "label") ?? Terminal.field(chat, "number"),
            Terminal.field(chat, "untrusted_name"), Terminal.field(chat, "chat_id"),
            Terminal.field(chat, "messages").map { "\($0) messages" },
        ])
    }

    func list(_ arguments: Arguments) throws -> Reply {
        let store = try context.openStore()
        let book = try NumberBook.of(store)
        let account = try context.account(arguments, book)
        let all = try chats(store, book, account, name: arguments.string("name") ?? "")
        let slice = Slice.take(
            total: all.count, offset: try arguments.offset, limit: try arguments.count("limit", default: 50, in: 1...200)
        ) { render(all[$0], book) }
        let fresh = Freshness.of(book, account, context)
        var data = slice.paging(total: all.count)
        data["chats"] = .array(slice.items)
        data["data_as_of"] = fresh.data
        return Reply(
            data: data, summary: "\(all.count) chat(s), newest first. \(fresh.sentence)", lines: slice.items.map(Self.line))
    }

    // MARK: One chat

    /// Every chat that `chat_id` or `chat` could mean.
    private func matching(_ store: ArchiveStore, _ book: NumberBook, _ arguments: Arguments) throws -> [Listed] {
        let account = try context.account(arguments, book)
        if let id = try arguments.string("chat_id") {
            return try chats(store, book, account, name: "").filter { $0.summary.chat.id == id }
        }
        let typed = try arguments.required("chat").trimmingCharacters(in: .whitespacesAndNewlines)
        let all = try chats(store, book, account, name: "")
        let byID = all.filter { $0.summary.chat.id == typed }
        if !byID.isEmpty { return byID }
        let digits = Period.western(typed).filter { !" +-()".contains($0) }
        if digits.count >= 4, digits.allSatisfy(\.isNumber) {
            let byPhone = all.filter { listed in
                let id = listed.summary.chat.id
                return !id.hasSuffix("@lid") && listed.summary.chat.kind == .person
                    && NumberBook.ends(String(id.prefix { $0 != "@" }), with: digits)
            }
            if !byPhone.isEmpty { return byPhone }
        }
        let named = try chats(store, book, account, name: typed)
        let exact = named.filter { NumberBook.folded($0.summary.chat.name) == NumberBook.folded(typed) }
        return exact.isEmpty ? named : exact
    }

    /// The one chat meant, or a reply that lists the choices.
    func choose(_ store: ArchiveStore, _ book: NumberBook, _ arguments: Arguments) throws -> Choice {
        let found = try matching(store, book, arguments)
        guard let first = found.first else { throw ToolError.notFound("No chat matches. List the chats to find its ID.") }
        guard found.count > 1 else { return .one(first.account, first.summary.chat) }
        let choices = found.prefix(30).map { render($0, book) }
        return .several(Reply(
            data: ["choices": .array(Array(choices)), "matches": .int(found.count)],
            summary: "\(found.count) chats match. Ask again with the chat_id and number of the one meant.",
            lines: choices.map(Self.line), outcome: .ambiguous))
    }

    enum Choice {
        case one(AccountID, Chat)
        case several(Reply)
    }

    func read(_ arguments: Arguments) throws -> Reply {
        let store = try context.openStore()
        let book = try NumberBook.of(store)
        let account: AccountID, chat: Chat
        switch try choose(store, book, arguments) {
        case .several(let reply): return reply
        case .one(let number, let found): (account, chat) = (number, found)
        }
        let period = try Period.read(arguments, context)
        let limit = try arguments.count("limit", default: 50, in: 1...200)
        let before = try arguments.string("before").map { try Self.cursor($0, chat.id) }
            ?? period.to.map { Self.marker(chat.id, rowID: .min, sentAt: $0) }
        var page = try store.messages(account: account, chatID: chat.id, before: before, limit: limit + 1)
        var hasOlder = page.count > limit
        if hasOlder { page.removeFirst() }
        if let from = period.from {
            let recent = page.filter { ($0.message.sentAt ?? .distantPast) >= from }
            if recent.count < page.count { hasOlder = false }
            page = recent
        }
        // Newest first while measuring, so that a cut drops the oldest.
        let newestFirst = Array(page.reversed())
        let slice = try Slice.take(total: newestFirst.count, offset: 0, limit: limit) {
            try message(store, newestFirst[$0], in: chat, textLimit: 2_000)
        }
        if slice.hasMore { hasOlder = true }
        let fresh = Freshness.of(book, account, context)
        var data: Fields = [
            "number": .string(account.rawValue), "chat_id": .string(chat.id), "kind": .string(chat.kind.rawValue),
            "messages": .array(slice.items.reversed()), "has_more": .bool(hasOlder), "data_as_of": fresh.data,
        ]
        data["untrusted_name"] = .untrusted(chat.name, limit: 120)
        if hasOlder, !slice.items.isEmpty {
            let oldest = newestFirst[slice.items.count - 1]
            data["next_before"] = .string(Self.cursor(of: oldest))
            data["more"] = .string("There are older messages. Ask again with before set to next_before.")
        }
        return Reply(
            data: data,
            summary: "\(slice.items.count) message(s), oldest first.\(hasOlder ? " There are older ones." : "") \(fresh.sentence)",
            lines: [Terminal.line(chat.name)] + slice.items.reversed().map(MessageLine.render)
                + (data["next_before"]?.text.map { ["Older: --before \($0)"] } ?? []))
    }

    private func message(_ store: ArchiveStore, _ archived: ArchivedMessage, in chat: Chat, textLimit: Int) throws -> JSONValue {
        let message = archived.message
        let reactions = archived.reactions.prefix(10).map { "\($0.emoji) \($0.senderName ?? "")" }
        return .record([
            "id": .int(archived.rowID), "from_me": .bool(message.isFromMe),
            "untrusted_sender": chat.kind == .person || message.isFromMe ? nil : .untrusted(message.senderName, limit: 120),
            "sent_at": message.sentAt.map { .string(context.stamp($0)) }, "kind": .string(message.kind.rawValue),
            "untrusted_text": .untrusted(message.text, limit: textLimit),
            "untrusted_picture_words": .untrusted(try MessageLookup.pictureWords(store, archived), limit: textLimit),
            "untrusted_file_name": .untrusted(message.media?.fileName, limit: 150),
            "has_file": .mark(message.media?.archivedPath != nil),
            "untrusted_quoted_text": .untrusted(message.quotedText, limit: 200),
            "untrusted_reactions": reactions.isEmpty ? nil : .untrusted(reactions.joined(separator: ", "), limit: 200),
            "edited": .mark(message.isEdited), "forwarded": .mark(message.isForwarded),
            "deleted_in_whatsapp": .mark(message.isDeletedAtSource),
        ])
    }

    // MARK: Paging

    /// `row:seconds`, the two things the archive orders a chat by.
    private static func cursor(of message: ArchivedMessage) -> String {
        "\(message.rowID):\(message.message.sentAt.map { String($0.timeIntervalSinceReferenceDate) } ?? "-")"
    }

    private static func cursor(_ text: String, _ chatID: String) throws -> ArchivedMessage {
        let parts = text.split(separator: ":")
        guard parts.count == 2, let row = Int64(parts[0]), parts[1] == "-" || Double(parts[1]) != nil else {
            throw ToolError.usage("before must be the next_before of an earlier answer.")
        }
        return marker(chatID, rowID: row, sentAt: Double(parts[1]).map(Date.init(timeIntervalSinceReferenceDate:)))
    }

    /// Stands for a place in a chat; the archive only looks at its row and date.
    private static func marker(_ chatID: String, rowID: Int64, sentAt: Date?) -> ArchivedMessage {
        let message = Message(
            key: MessageKey(chatID: chatID, stanzaID: ""), isFromMe: false, sentAt: sentAt, kind: .text, sourceType: "")
        return ArchivedMessage(rowID: rowID, message: message, reactions: [])
    }
}

extension JSONValue {
    /// Both objects' fields.
    func merging(_ other: JSONValue) -> JSONValue {
        guard case .object(let mine) = self, case .object(let theirs) = other else { return self }
        return .object(mine.merging(theirs) { first, _ in first })
    }
}
