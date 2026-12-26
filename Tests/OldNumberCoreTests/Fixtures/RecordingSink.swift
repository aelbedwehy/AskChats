@testable import OldNumberCore

/// Stands in for the archive: remembers what a reader sends and which keys it asked about.
actor RecordingSink: PullSink {
    private let archived: Set<MessageKey>
    private(set) var batches: [PullBatch] = []
    private(set) var asked: [MessageKey] = []
    private(set) var reported: [(done: Int, total: Int)] = []

    init(archived: Set<MessageKey> = []) { self.archived = archived }

    func missing(from keys: [MessageKey]) async throws -> Set<MessageKey> {
        asked += keys
        return Set(keys).subtracting(archived)
    }

    func receive(_ batch: PullBatch) async throws { batches.append(batch) }
    func progress(done: Int, total: Int) async { reported.append((done, total)) }

    var messages: [Message] { batches.flatMap(\.messages) }
    var chats: [Chat] { batches.flatMap(\.chats) }
    var contacts: [Contact] { batches.flatMap(\.contacts) }
    var reactions: [Reaction] { batches.flatMap(\.reactions) }
}
