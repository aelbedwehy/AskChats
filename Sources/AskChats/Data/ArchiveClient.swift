import AskChatsCore
import Foundation

/// Runs archive calls away from the main thread: nonisolated async methods execute on the global executor.
struct ArchiveClient: Sendable {
    let archive: any ArchiveReading

    func accounts() async throws -> [AccountSummary] {
        try archive.accounts()
    }

    func setLabel(_ label: String?, for account: AccountID) async throws {
        try archive.setLabel(label, for: account)
    }

    func setMode(_ mode: SyncMode, for account: AccountID) async throws { try archive.setMode(mode, for: account) }

    /// The yes given once for all, or an error when the user has taken it back.
    func standingApproval(for account: AccountID) async throws -> BackupApproval {
        guard try archive.accounts().first(where: { $0.id == account })?.mode == .automatic else {
            throw BackupError.approvalExpired
        }
        return BackupApproval(userApproved: account)
    }

    func previewRemoval(_ request: RemovalRequest) async throws -> RemovalPreview { try archive.previewRemoval(request) }
    func remove(_ request: RemovalRequest) async throws -> Removal? { try archive.remove(request, at: .now) }
    func restore(removal id: Int64) async throws { try archive.restore(removal: id) }
    func removals() async throws -> [Removal] { try archive.removals() }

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
