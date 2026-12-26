import Foundation
import AskChatsCore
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
        var mode = SyncMode.ask
    }

    private struct StoredRemoval: Sendable {
        var removal: Removal
        var chats: [StoredChat]
    }

    private let accountsLock: OSAllocatedUnfairLock<[StoredAccount]>
    private let removalsLock = OSAllocatedUnfairLock<[StoredRemoval]>(initialState: [])

    init(isEmpty: Bool = false, now: Date = .now) {
        var factory = DemoMessageFactory(now: now)
        let stored = isEmpty ? [] : DemoData.accounts.map { seed in
            StoredAccount(
                id: seed.id, label: seed.label,
                lastBackupAt: now.addingTimeInterval(TimeInterval(-60 * seed.syncedMinutesAgo)),
                chats: seed.chats.map { StoredChat(chat: $0.chat, messages: factory.messages(for: $0)) },
                mode: seed.mode
            )
        }
        accountsLock = OSAllocatedUnfairLock(initialState: stored)
    }

    func accounts() throws -> [AccountSummary] {
        accountsLock.withLock { $0 }.map { account in
            DemoRecords.account(
                account.id, label: account.label, chats: account.chats.count,
                messages: account.chats.reduce(0) { $0 + $1.messages.count }, lastBackupAt: account.lastBackupAt,
                mode: account.mode
            )
        }
    }

    func setLabel(_ label: String?, for account: AccountID) throws {
        accountsLock.withLock { accounts in
            guard let index = accounts.firstIndex(where: { $0.id == account }) else { return }
            accounts[index].label = label
        }
    }

    func setMode(_ mode: SyncMode, for account: AccountID) throws {
        accountsLock.withLock { accounts in
            if let index = accounts.firstIndex(where: { $0.id == account }) {
                accounts[index].mode = mode
            } else {
                accounts.append(StoredAccount(id: account, label: nil, lastBackupAt: nil, chats: [], mode: mode))
            }
        }
    }

    func previewRemoval(_ request: RemovalRequest) throws -> RemovalPreview {
        let messages = split(request).removed.flatMap(\.messages)
        let dates = messages.compactMap(\.message.sentAt)
        return RemovalPreview(
            chats: Set(messages.map(\.message.key.chatID)).count, messages: messages.count,
            oldest: dates.min(), newest: dates.max())
    }

    func remove(_ request: RemovalRequest, at date: Date) throws -> Removal? {
        let (kept, removed) = split(request)
        let count = removed.reduce(0) { $0 + $1.messages.count }
        guard count > 0 else { return nil }
        accountsLock.withLock { accounts in
            guard let index = accounts.firstIndex(where: { $0.id == request.account }) else { return }
            accounts[index].chats = kept
        }
        return removalsLock.withLock { removals in
            let id = (removals.map(\.removal.id).max() ?? 0) + 1
            let removal = Removal(id: id, request: request, messages: count, removedAt: date)
            removals.append(StoredRemoval(removal: removal, chats: removed))
            return removal
        }
    }

    func restore(removal id: Int64) throws {
        let stored = removalsLock.withLock { removals in
            removals.firstIndex { $0.removal.id == id }.map { removals.remove(at: $0) }
        }
        guard let stored else { throw StoreError.unknownRemoval(id) }
        accountsLock.withLock { accounts in
            guard let index = accounts.firstIndex(where: { $0.id == stored.removal.request.account }) else { return }
            for chat in stored.chats {
                if let place = accounts[index].chats.firstIndex(where: { $0.chat.id == chat.chat.id }) {
                    accounts[index].chats[place].messages = chat.messages + accounts[index].chats[place].messages
                } else {
                    accounts[index].chats.append(chat)
                }
            }
        }
    }

    func removals() throws -> [Removal] { removalsLock.withLock { $0.map(\.removal) }.reversed() }

    private func split(_ request: RemovalRequest) -> (kept: [StoredChat], removed: [StoredChat]) {
        var kept: [StoredChat] = [], removed: [StoredChat] = []
        for chat in storedChats(request.account) {
            var stays = chat, goes = chat
            let isMeant = request.chatID == nil || request.chatID == chat.chat.id
            goes.messages = isMeant ? chat.messages.filter { message in
                request.before.map { (message.message.sentAt ?? .distantFuture) < $0 } ?? true
            } : []
            let gone = Set(goes.messages.map(\.rowID))
            stays.messages = chat.messages.filter { !gone.contains($0.rowID) }
            if !stays.messages.isEmpty { kept.append(stays) }
            if !goes.messages.isEmpty { removed.append(goes) }
        }
        return (kept, removed)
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
