import Foundation
import GRDB

enum SearchQueries {
    /// Newest first. `CROSS JOIN` makes SQLite start from the text index.
    static func run(_ db: Database, query: String, account: AccountID?, limit: Int) throws -> [SearchHit] {
        guard limit > 0, let expression = SearchText.matchExpression(for: query) else { return [] }
        var filter = ""
        var arguments: StatementArguments = [expression]
        if let account {
            filter = "AND message.account = ?"
            arguments += [account.rawValue]
        }
        arguments += [limit]
        let rows = try Row.fetchAll(db, sql: """
            SELECT message.* FROM messageSearch CROSS JOIN message ON message.id = messageSearch.rowid
            WHERE messageSearch MATCH ? \(filter)
            ORDER BY message.sortAt DESC, message.id DESC LIMIT ?
            """, arguments: arguments)
        var names = NameDirectory(db: db)
        return try rows.compactMap { row in
            guard let owner = AccountID(rawValue: row["account"]) else { return nil }
            let message = try ArchiveQueries.archived(db, row: row, names: &names)
            let chat = try ArchiveQueries.chat(db, account: owner.rawValue, id: message.message.key.chatID, names: &names)
            return SearchHit(account: owner, chat: chat, message: message)
        }
    }
}
