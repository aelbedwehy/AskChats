import Foundation
import GRDB

/// Writes one chat in a form that can be read without AskChats.
public enum ChatExporter {
    public static func writeText(
        store: ArchiveStore, account: AccountID, chatID: String, to url: URL, timeZone: TimeZone = .current
    ) throws {
        try write(store: store, account: account, chatID: chatID, to: url, format: TextFormat(timeZone: timeZone))
    }

    /// A single self-contained page. Media is named, not embedded.
    public static func writeHTML(
        store: ArchiveStore, account: AccountID, chatID: String, to url: URL, timeZone: TimeZone = .current
    ) throws {
        try write(store: store, account: account, chatID: chatID, to: url, format: HTMLFormat(timeZone: timeZone))
    }

    private static func write(
        store: ArchiveStore, account: AccountID, chatID: String, to url: URL, format: some ChatFormat
    ) throws {
        let files = FileManager.default
        if let type = SafePaths.itemType(url), type != .typeRegular { throw TransferError.destinationExists }
        let partial = url.deletingLastPathComponent().appendingPathComponent(".\(url.lastPathComponent).\(UUID().uuidString)")
        guard files.createFile(atPath: partial.path, contents: nil, attributes: [.posixPermissions: 0o600]) else {
            throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: url.path])
        }
        defer { try? files.removeItem(at: partial) }

        let handle = try FileHandle(forWritingTo: partial)
        defer { try? handle.close() }
        func append(_ text: String) throws { try handle.write(contentsOf: Data(text.utf8)) }

        try store.database.read { db in
            var names = NameDirectory(db: db)
            let chat = try ArchiveQueries.chat(db, account: account.rawValue, id: chatID, names: &names)
            try append(format.header(chat: chat))
            try forEachMessage(db, account: account, chatID: chatID, names: &names) { try append(format.entry($0, in: chat)) }
            try append(format.footer)
        }
        try handle.close()
        if files.fileExists(atPath: url.path) {
            _ = try files.replaceItemAt(url, withItemAt: partial)
        } else {
            try files.moveItem(at: partial, to: url)
        }
    }

    private static func forEachMessage(
        _ db: Database, account: AccountID, chatID: String, names: inout NameDirectory,
        _ body: (ArchivedMessage) throws -> Void
    ) throws {
        let cursor = try Row.fetchCursor(
            db,
            sql: """
                SELECT id, \(StoredMessage.columns) FROM message
                WHERE account = ? AND chatID = ? AND removalID IS NULL ORDER BY sortAt, id
                """,
            arguments: [account.rawValue, chatID])
        while let row = try cursor.next() {
            try body(try ArchiveQueries.archived(db, row: row, names: &names))
        }
    }
}
