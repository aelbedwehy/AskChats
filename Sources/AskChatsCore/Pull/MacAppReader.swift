import Foundation
import GRDB

/// Reads the WhatsApp Mac app's database, read-only. Media details are kept; files are not copied yet.
public struct MacAppReader: SourceReader {
    private let file: URL
    private static let chunk = 800
    private static let listPage = 5000

    public init(database: URL) { file = database }

    public func currentAccount() async throws -> AccountID {
        let queue = try open()
        let owner: AccountID?
        do {
            owner = try await queue.read { try MacAppDatabase.owner($0) }
        } catch is DatabaseError {
            throw SourceError.unexpectedData("the group members could not be read")
        }
        guard let owner else { throw SourceError.accountUnreadable }
        return owner
    }

    public func pull(options: PullOptions, into sink: any PullSink) async throws {
        let queue = try open()
        // Everything that can reveal an unfamiliar database happens before the first batch is sent.
        let (directory, schema, rows) = try await queue.read { database in
            let schema = try MacAppSchema(database)
            let directory = try MacAppDirectory(database, schema: schema)
            return (directory, schema, try MacAppRows.index(database, directory: directory))
        }
        let chats = directory.chats + directory.placeholderChats(for: rows.map(\.key.chatID))
        try await sink.receive(PullBatch(contacts: directory.contacts, chats: chats))
        let wanted = try await wanted(rows, since: options.recheckSince, sink: sink)
        var done = 0
        await sink.progress(done: 0, total: wanted.count)
        for start in stride(from: 0, to: wanted.count, by: Self.chunk) {
            try Task.checkCancellation()
            let slice = wanted[start..<min(start + Self.chunk, wanted.count)]
            let keys = slice.flatMap(\.rowIDs)
            let messages = try await queue.read { database in
                try MacAppRows.messages(database, rowIDs: keys, schema: schema, directory: directory)
            }
            try await sink.receive(PullBatch(messages: MessageDeduplicator.merge(messages)))
            done += slice.count
            await sink.progress(done: done, total: wanted.count)
        }
    }

    private func wanted(_ rows: [MacAppRows.Indexed], since: Date, sink: any PullSink) async throws -> [MacAppRows.Indexed] {
        var wanted: [MacAppRows.Indexed] = []
        for start in stride(from: 0, to: rows.count, by: Self.listPage) {
            let page = rows[start..<min(start + Self.listPage, rows.count)]
            let missing = try await sink.missing(from: page.map(\.key))
            wanted += page.filter { missing.contains($0.key) || ($0.sentAt ?? since) >= since }
        }
        return wanted
    }

    private func open() throws -> DatabaseQueue {
        switch MacAppDatabase.access(file) {
        case .missing: throw SourceError.unexpectedData("the WhatsApp database is not there")
        case .denied: throw SourceError.notReady(.needsPermission(MacAppScanner.accessSteps))
        case .readable: return try MacAppDatabase.openReadOnly(file)
        }
    }
}
