import Foundation
import OldNumberCore

/// The `ArchiveStore` methods the interface uses. The demo archive implements the same ones.
protocol ArchiveReading: Sendable {
    func accounts() throws -> [AccountSummary]
    func setLabel(_ label: String?, for account: AccountID) throws
    func chats(account: AccountID, nameFilter: String) throws -> [ChatSummary]
    func messages(account: AccountID, chatID: String, before: ArchivedMessage?, limit: Int) throws -> [ArchivedMessage]
    func messages(around hit: ArchivedMessage, account: AccountID, chatID: String, limit: Int) throws -> [ArchivedMessage]
    func search(_ query: String, account: AccountID?, limit: Int) throws -> [SearchHit]
}

extension ArchiveStore: ArchiveReading {}
