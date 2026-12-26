import Foundation
import GRDB

enum RunQueries {
    static func begin(_ db: Database, account: AccountID, sourceID: String, at date: Date) throws -> Int64 {
        try MergeWriter(db: db, account: account).ensureAccount()
        try db.execute(
            sql: "INSERT INTO run (account, sourceID, startedAt) VALUES (?, ?, ?)",
            arguments: [account.rawValue, sourceID, date.timeIntervalSinceReferenceDate])
        return db.lastInsertedRowID
    }

    /// Only a run without an error counts as the last backup.
    static func finish(_ db: Database, id: Int64, result: MergeResult, error: String?, at date: Date) throws {
        let finishedAt = date.timeIntervalSinceReferenceDate
        try db.execute(
            sql: "UPDATE run SET finishedAt = ?, added = ?, updated = ?, keptAfterDeletion = ?, error = ? WHERE id = ?",
            arguments: [finishedAt, result.added, result.updated, result.keptAfterDeletion, error, id])
        guard db.changesCount == 1 else { throw StoreError.unknownRun(id) }
        guard error == nil else { return }
        try db.execute(
            sql: "UPDATE account SET lastBackupAt = ? WHERE id = (SELECT account FROM run WHERE id = ?)",
            arguments: [finishedAt, id])
    }

    static func list(_ db: Database, account: AccountID?, limit: Int) throws -> [BackupRun] {
        var filter = ""
        var arguments: StatementArguments = []
        if let account {
            filter = "WHERE account = ?"
            arguments += [account.rawValue]
        }
        arguments += [max(limit, 0)]
        let rows = try Row.fetchAll(
            db, sql: "SELECT * FROM run \(filter) ORDER BY startedAt DESC, id DESC LIMIT ?", arguments: arguments)
        return rows.compactMap { row in
            guard let owner = AccountID(rawValue: row["account"]) else { return nil }
            let result = MergeResult(
                added: row["added"], updated: row["updated"], keptAfterDeletion: row["keptAfterDeletion"])
            return BackupRun(
                id: row["id"], account: owner, sourceID: row["sourceID"],
                startedAt: Date(timeIntervalSinceReferenceDate: row["startedAt"]),
                finishedAt: Date(stored: row["finishedAt"]), result: result, error: row["error"])
        }
    }
}
