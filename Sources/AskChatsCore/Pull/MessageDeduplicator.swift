/// Both sources can hold one message twice. One copy survives: the one with the most in it.
enum MessageDeduplicator {
    static func merge(_ messages: [Message]) -> [Message] {
        var order: [MessageKey] = []
        var best: [MessageKey: Message] = [:]
        for message in messages {
            guard let kept = best[message.key] else {
                order.append(message.key)
                best[message.key] = message
                continue
            }
            var winner = richness(message) > richness(kept) ? message : kept
            // A deletion seen on either copy still counts, without losing the content.
            winner.isDeletedAtSource = message.isDeletedAtSource || kept.isDeletedAtSource
            best[message.key] = winner
        }
        return order.compactMap { best[$0] }
    }

    private static func richness(_ message: Message) -> Int {
        let present: [(Bool, Int)] = [
            (message.media?.archivedPath != nil, 32),
            (message.kind != .deleted, 16),
            (message.text?.isEmpty == false, 8),
            (message.media != nil, 4),
            (message.quotedStanzaID != nil, 2),
            (message.sentAt != nil, 1),
        ]
        return present.reduce(0) { $0 + ($1.0 ? $1.1 : 0) }
    }
}
