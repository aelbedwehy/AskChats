import OldNumberCore

/// Runs archive calls away from the main thread: nonisolated async methods execute on the global executor.
struct ArchiveClient: Sendable {
    let archive: any ArchiveReading

    func accounts() async throws -> [AccountSummary] {
        try archive.accounts()
    }

    func setLabel(_ label: String?, for account: AccountID) async throws {
        try archive.setLabel(label, for: account)
    }

    func chats(account: AccountID, nameFilter: String = "") async throws -> [ChatSummary] {
        try archive.chats(account: account, nameFilter: nameFilter)
    }

    func messages(
        account: AccountID, chatID: String, before: ArchivedMessage?, limit: Int
    ) async throws -> [ArchivedMessage] {
        try archive.messages(account: account, chatID: chatID, before: before, limit: limit)
    }

    func messages(
        around hit: ArchivedMessage, account: AccountID, chatID: String, limit: Int
    ) async throws -> [ArchivedMessage] {
        try archive.messages(around: hit, account: account, chatID: chatID, limit: limit)
    }

    func search(_ query: String, account: AccountID?, limit: Int) async throws -> [SearchHit] {
        try archive.search(query, account: account, limit: limit)
    }
}
