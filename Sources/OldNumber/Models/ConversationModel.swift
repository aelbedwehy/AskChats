import OldNumberCore
import Observation

/// The loaded window of one chat. Grows in either direction as the user scrolls.
@MainActor @Observable
final class ConversationModel {
    static let pageSize = 120

    struct Focus: Equatable {
        /// `nil` scrolls to the newest message.
        var rowID: Int64?
        /// Changes whenever the view should scroll again.
        var generation: Int
    }

    let account: AccountID
    let chat: Chat
    private(set) var rows: [TimelineRow] = []
    private(set) var hasOlder = false
    private(set) var hasNewer = false
    private(set) var isLoadingOlder = false
    private(set) var isLoaded = false
    private(set) var focus = Focus(rowID: nil, generation: 0)
    private(set) var errorMessage: String?

    private var messages: [ArchivedMessage] = []
    private var isLoadingNewer = false
    private let client: ArchiveClient

    init(client: ArchiveClient, account: AccountID, chat: Chat) {
        self.client = client
        self.account = account
        self.chat = chat
    }

    var messageCount: Int { messages.count }

    func openLatest() async {
        await load {
            let page = try await client.messages(account: account, chatID: chat.id, before: nil, limit: Self.pageSize)
            show(page, hasOlder: page.count == Self.pageSize, hasNewer: false, focusing: nil)
        }
    }

    func open(at target: ArchivedMessage) async {
        await load {
            let page = try await client.messages(
                around: target, account: account, chatID: chat.id, limit: Self.pageSize)
            show(page, hasOlder: true, hasNewer: true, focusing: target.rowID)
        }
    }

    func loadOlder() async {
        guard hasOlder, !isLoadingOlder, let first = messages.first else { return }
        isLoadingOlder = true
        defer { isLoadingOlder = false }
        await load {
            let page = try await client.messages(
                account: account, chatID: chat.id, before: first, limit: Self.pageSize)
            guard messages.first?.rowID == first.rowID else { return }
            hasOlder = page.count == Self.pageSize
            replaceMessages(page + messages)
        }
    }

    /// Only needed after opening at a search result: a page centred on the last message reaches forward.
    func loadNewer() async {
        guard hasNewer, !isLoadingNewer, let last = messages.last else { return }
        isLoadingNewer = true
        defer { isLoadingNewer = false }
        await load {
            let page = try await client.messages(
                around: last, account: account, chatID: chat.id, limit: Self.pageSize)
            guard messages.last?.rowID == last.rowID else { return }
            let start = page.firstIndex { $0.rowID == last.rowID }.map { $0 + 1 } ?? page.endIndex
            let newer = Array(page[start...])
            hasNewer = !newer.isEmpty
            replaceMessages(messages + newer)
        }
    }

    private func show(_ page: [ArchivedMessage], hasOlder: Bool, hasNewer: Bool, focusing rowID: Int64?) {
        self.hasOlder = hasOlder
        self.hasNewer = hasNewer
        focus = Focus(rowID: rowID, generation: focus.generation + 1)
        replaceMessages(page)
        isLoaded = true
    }

    private func replaceMessages(_ new: [ArchivedMessage]) {
        messages = new
        rows = TimelineRow.rows(for: new, isGroup: chat.kind == .group, calendar: .current)
    }

    private func load(_ work: () async throws -> Void) async {
        do {
            try await work()
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
            isLoaded = true
        }
    }
}
