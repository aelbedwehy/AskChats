import Foundation
import OldNumberCore

/// Turns demo lines into archived messages with stable row IDs.
struct DemoMessageFactory {
    let now: Date
    private var nextRowID: Int64 = 1

    init(now: Date) { self.now = now }

    mutating func messages(for seed: DemoChatSeed) -> [ArchivedMessage] {
        var result: [ArchivedMessage] = []
        result.reserveCapacity(seed.lines.count)
        for line in seed.lines {
            result.append(message(for: line, chatID: seed.chat.id, earlier: result))
        }
        return result
    }

    private mutating func message(for line: DemoLine, chatID: String, earlier: [ArchivedMessage]) -> ArchivedMessage {
        let rowID = nextRowID
        nextRowID += 1
        let key = MessageKey(chatID: chatID, stanzaID: "demo-\(rowID)")
        let quoted = line.quoting.flatMap { back in
            earlier.indices.contains(earlier.count - back) ? earlier[earlier.count - back].message : nil
        }
        let message = Message(
            key: key, senderID: line.sender, senderName: line.sender, isFromMe: line.sender == nil,
            sentAt: now.addingTimeInterval(TimeInterval(-60 * line.minutesAgo)),
            kind: line.kind, sourceType: line.kind == .unknown ? "event_invite" : line.kind.rawValue,
            text: line.text, media: line.media,
            quotedStanzaID: quoted?.key.stanzaID, quotedText: quoted?.text,
            isForwarded: line.isForwarded, isStarred: line.isStarred, isEdited: line.isEdited,
            isDeletedAtSource: line.isDeleted
        )
        let reactions = line.reactions.enumerated().map { index, emoji in
            Reaction(message: key, senderID: "r\(index)", senderName: DemoShowcase.people[index % 3], emoji: emoji)
        }
        return DemoRecords.message(rowID: rowID, message, reactions: reactions)
    }
}
