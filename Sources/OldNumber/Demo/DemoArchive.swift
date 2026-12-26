import Foundation
import OldNumberCore
import os

/// An in-memory archive of invented chats.
final class DemoArchive: ArchiveReading {
    private struct StoredChat: Sendable {
        var chat: Chat
        var messages: [ArchivedMessage]
    }

    private struct StoredAccount: Sendable {
        var id: AccountID
        var label: String?
        var lastBackupAt: Date?
        var chats: [StoredChat]
    }

    private let accountsLock: OSAllocatedUnfairLock<[StoredAccount]>

    init(isEmpty: Bool = false, now: Date = .now) {
        var factory = DemoMessageFactory(now: now)
        let stored = isEmpty ? [] : DemoData.accounts.map { seed in
            StoredAccount(
                id: seed.id, label: seed.label,
                lastBackupAt: now.addingTimeInterval(TimeInterval(-86_400 * seed.backedUpDaysAgo)),
                chats: seed.chats.map { StoredChat(chat: $0.chat, messages: factory.messages(for: $0)) }
            )
        }
        accountsLock = OSAllocatedUnfairLock(initialState: stored)
    }

    func accounts() throws -> [AccountSummary] {
        accountsLock.withLock { $0 }.map { account in
            DemoRecords.account(
                account.id, label: account.label, chats: account.chats.count,
                messages: account.chats.reduce(0) { $0 + $1.messages.count }, lastBackupAt: account.lastBackupAt
            )
        }
    }

    func setLabel(_ label: String?, for account: AccountID) throws {
        accountsLock.withLock { accounts in
            guard let index = accounts.firstIndex(where: { $0.id == account }) else { return }
            accounts[index].label = label
        }
    }

    /// What a finished demo backup changes.
    func recordBackup(of account: AccountID, at date: Date = .now) {
        accountsLock.withLock { accounts in
            if let index = accounts.firstIndex(where: { $0.id == account }) {
                accounts[index].lastBackupAt = date
            } else {
                accounts.append(StoredAccount(id: account, label: nil, lastBackupAt: date, chats: []))
            }
        }
    }

    func chats(account: AccountID, nameFilter: String) throws -> [ChatSummary] {
        let needle = SearchFolding.fold(nameFilter)
        return storedChats(account)
            .filter { needle.isEmpty || SearchFolding.fold($0.chat.name).contains(needle) }
            .map { DemoRecords.chat($0.chat, messages: $0.messages) }
            .sorted { ($0.lastMessageAt ?? .distantPast) > ($1.lastMessageAt ?? .distantPast) }
    }

    func messages(account: AccountID, chatID: String, before: ArchivedMessage?, limit: Int) throws -> [ArchivedMessage] {
        let all = storedMessages(account, chatID)
        let end = before.flatMap { cursor in all.firstIndex { $0.rowID == cursor.rowID } } ?? all.count
        return Array(all[max(0, end - limit)..<end])
    }

    func messages(
        around hit: ArchivedMessage, account: AccountID, chatID: String, limit: Int
    ) throws -> [ArchivedMessage] {
        let all = storedMessages(account, chatID)
        guard let index = all.firstIndex(where: { $0.rowID == hit.rowID }) else { return [] }
        let start = max(0, index - limit / 2)
        return Array(all[start..<min(all.count, start + limit)])
    }

    func search(_ query: String, account: AccountID?, limit: Int) throws -> [SearchHit] {
        let needle = SearchFolding.fold(query)
        guard !needle.isEmpty else { return [] }
        var hits: [SearchHit] = []
        for stored in accountsLock.withLock({ $0 }) where account == nil || stored.id == account {
            for chat in stored.chats {
                for message in chat.messages where SearchFolding.fold(message.message.text ?? "").contains(needle) {
                    hits.append(DemoRecords.hit(account: stored.id, chat: chat.chat, message: message))
                }
            }
        }
        let newest = hits.sorted {
            ($0.message.message.sentAt ?? .distantPast) > ($1.message.message.sentAt ?? .distantPast)
        }
        return Array(newest.prefix(limit))
    }

    private func storedChats(_ account: AccountID) -> [StoredChat] {
        accountsLock.withLock { $0 }.first { $0.id == account }?.chats ?? []
    }

    private func storedMessages(_ account: AccountID, _ chatID: String) -> [ArchivedMessage] {
        storedChats(account).first { $0.chat.id == chatID }?.messages ?? []
    }
}
