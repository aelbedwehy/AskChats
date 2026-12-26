import AskChatsCore
import Foundation
import Observation

/// "Delete chats…": what to delete, what that would be, and the delete itself.
@MainActor @Observable
final class DeletionModel: Identifiable {
    enum Scope: Hashable { case oneChat, beforeDate }

    let id = UUID()
    let account: AccountID
    var scope: Scope
    var chatID: String?
    /// Messages sent before the start of this day.
    var before: Date
    private(set) var chats: [ChatSummary] = []
    private(set) var preview: RemovalPreview?
    /// The request `preview` counted, limited to the messages it saw.
    private var previewed: RemovalRequest?
    private(set) var errorMessage: String?
    private(set) var isDeleting = false

    private let client: ArchiveClient
    private let calendar: Calendar

    init(client: ArchiveClient, account: AccountID, chatID: String? = nil, now: Date = .now, calendar: Calendar = .current) {
        self.client = client
        self.account = account
        self.chatID = chatID
        self.calendar = calendar
        scope = chatID == nil ? .beforeDate : .oneChat
        before = calendar.date(byAdding: .year, value: -1, to: now) ?? now
    }

    /// `nil` while nothing is chosen.
    var request: RemovalRequest? {
        switch scope {
        case .oneChat: chatID.map { RemovalRequest(account: account, chatID: $0) }
        case .beforeDate: RemovalRequest(account: account, before: calendar.startOfDay(for: before))
        }
    }

    var canDelete: Bool { !isDeleting && (preview?.messages ?? 0) > 0 }

    func load() async {
        do {
            chats = try await client.chats(account: account)
        } catch {
            errorMessage = error.localizedDescription
        }
        await refresh()
    }

    func refresh() async {
        // The old count must not stay under a button that would now delete something else.
        preview = nil
        previewed = nil
        guard let wanted = request else { return }
        do {
            let found = try await client.previewRemoval(wanted)
            guard wanted == request else { return }
            preview = found
            previewed = wanted.limited(to: found)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func chatName(_ id: String) -> String? { chats.first { $0.id == id }?.chat.name }

    /// `false` when nothing was deleted.
    func delete() async -> Bool {
        guard canDelete, let previewed else { return false }
        isDeleting = true
        defer { isDeleting = false }
        do {
            return try await client.remove(previewed) != nil
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }
}
