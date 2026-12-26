import Foundation

/// A record together with the date it was seen at the source. A live pull uses "now"; an import keeps the original.
struct Seen<Value> {
    var value: Value
    var seenAt: Date
}

extension Seen: Codable where Value: Codable {}

extension Seen {
    /// A date from a file may not lie in the future, or nothing seen later could ever replace it.
    func notAfter(_ limit: Date) -> Self { Self(value: value, seenAt: min(seenAt, limit)) }
}

struct ReplacedText: Codable {
    var key: MessageKey
    var text: String
    var replacedAt: Date
}

struct VersionedBatch {
    var contacts: [Seen<Contact>] = []
    var chats: [Seen<Chat>] = []
    var messages: [Seen<Message>] = []
    var edits: [ReplacedText] = []
    var reactions: [Seen<Reaction>] = []
}

extension VersionedBatch {
    init(_ batch: PullBatch, seenAt: Date) {
        contacts = batch.contacts.map { Seen(value: $0, seenAt: seenAt) }
        chats = batch.chats.map { Seen(value: $0, seenAt: seenAt) }
        messages = batch.messages.map { Seen(value: $0, seenAt: seenAt) }
        reactions = batch.reactions.map { Seen(value: $0, seenAt: seenAt) }
    }
}
