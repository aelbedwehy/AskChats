import GRDB

/// Dates are stored as seconds since 2001 so that they come back bit for bit.
enum Schema {
    static var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()
        migrator.registerMigration("v1") { db in
            try db.execute(sql: directoryTables)
            try db.execute(sql: messageTables)
            try db.execute(sql: runTable)
        }
        return migrator
    }

    private static let directoryTables = """
        CREATE TABLE account (id TEXT PRIMARY KEY, label TEXT, lastBackupAt DOUBLE);
        CREATE TABLE contact (
            account TEXT NOT NULL, id TEXT NOT NULL, phone TEXT, name TEXT, seenAt DOUBLE NOT NULL,
            PRIMARY KEY (account, id)
        ) WITHOUT ROWID;
        CREATE INDEX contactPhone ON contact (account, phone);
        CREATE TABLE chat (
            account TEXT NOT NULL, id TEXT NOT NULL, kind TEXT NOT NULL, name TEXT NOT NULL,
            isArchived BOOLEAN NOT NULL, seenAt DOUBLE NOT NULL,
            PRIMARY KEY (account, id)
        ) WITHOUT ROWID;
        """

    /// `sortAt` repeats `sentAt` with a very old value for "no date", so one index serves all paging.
    private static let messageTables = """
        CREATE TABLE message (
            id INTEGER PRIMARY KEY, account TEXT NOT NULL, chatID TEXT NOT NULL, stanzaID TEXT NOT NULL,
            senderID TEXT, senderName TEXT, isFromMe BOOLEAN NOT NULL, sentAt DOUBLE, sortAt DOUBLE NOT NULL,
            kind TEXT NOT NULL, sourceType TEXT NOT NULL, text TEXT,
            hasMedia BOOLEAN NOT NULL, mimeType TEXT, fileName TEXT, byteCount INTEGER, duration DOUBLE, archivedPath TEXT,
            quotedStanzaID TEXT, quotedText TEXT, isForwarded BOOLEAN NOT NULL, isStarred BOOLEAN NOT NULL,
            isEdited BOOLEAN NOT NULL, isDeletedAtSource BOOLEAN NOT NULL, versionAt DOUBLE NOT NULL, confirmedAt DOUBLE NOT NULL, vanishedAt DOUBLE,
            UNIQUE (account, chatID, stanzaID)
        );
        CREATE INDEX messageOrder ON message (account, chatID, sortAt, id);
        CREATE TABLE edit (
            id INTEGER PRIMARY KEY, messageID INTEGER NOT NULL REFERENCES message(id) ON DELETE CASCADE,
            text TEXT NOT NULL, replacedAt DOUBLE NOT NULL
        );
        CREATE INDEX editMessage ON edit (messageID);
        CREATE TABLE reaction (
            account TEXT NOT NULL, chatID TEXT NOT NULL, stanzaID TEXT NOT NULL, senderID TEXT NOT NULL,
            senderName TEXT, emoji TEXT NOT NULL, sentAt DOUBLE, seenAt DOUBLE NOT NULL,
            PRIMARY KEY (account, chatID, stanzaID, senderID)
        ) WITHOUT ROWID;
        CREATE VIRTUAL TABLE messageSearch USING fts5(body, tokenize = 'unicode61 remove_diacritics 2', prefix = '2 3');
        """

    private static let runTable = """
        CREATE TABLE run (
            id INTEGER PRIMARY KEY, account TEXT NOT NULL, sourceID TEXT NOT NULL,
            startedAt DOUBLE NOT NULL, finishedAt DOUBLE,
            added INTEGER NOT NULL DEFAULT 0, updated INTEGER NOT NULL DEFAULT 0,
            keptAfterDeletion INTEGER NOT NULL DEFAULT 0, error TEXT
        );
        """
}
