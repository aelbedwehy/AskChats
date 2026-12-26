import Foundation
import AskChatsCore
import Observation

enum SidebarItem: Hashable, Sendable {
    case account(AccountID)
    case source(String)
}

/// State shared by the window, the menu bar item and the reminder.
@MainActor @Observable
final class AppModel {
    let environment: AppEnvironment
    let client: ArchiveClient
    let search = SearchModel()
    let sync: SyncCenter
    let backup: BackupModel

    private(set) var accounts: [AccountSummary] = []
    private(set) var sources: [DetectedSource] = []
    private(set) var hasScanned = false
    private(set) var isScanning = false
    private(set) var sidebarSelection: SidebarItem?
    private(set) var chats: [ChatSummary] = []
    private(set) var chatsAccount: AccountID?
    private(set) var conversation: ConversationModel?
    var errorMessage: String?

    init(environment: AppEnvironment) {
        self.environment = environment
        client = ArchiveClient(archive: environment.archive)
        sync = SyncCenter(runner: environment.runner, client: client)
        backup = BackupModel(sync: sync)
        sync.onFinish = { [weak self] in await self?.reload() }
        sync.lookAround = { [weak self] in
            guard let self else { return ([], []) }
            await rescan()
            await reload()
            return (accounts, sources)
        }
    }

    var currentAccount: AccountID? {
        switch sidebarSelection {
        case .account(let id): id
        case .source(let id): source(id)?.account.flatMap { summary($0)?.id }
        case nil: nil
        }
    }

    var selectedSource: DetectedSource? {
        if case .source(let id) = sidebarSelection { source(id) } else { nil }
    }

    func source(_ id: String) -> DetectedSource? { sources.first { $0.id == id } }
    func summary(_ account: AccountID) -> AccountSummary? { accounts.first { $0.id == account } }

    /// Archived numbers first, then numbers only seen on this Mac.
    var knownAccounts: [AccountID] {
        var result = accounts.map(\.id)
        for account in sources.compactMap(\.account) where !result.contains(account) {
            result.append(account)
        }
        return result
    }

    /// Where to read a number from.
    func preferredSource(for account: AccountID) -> DetectedSource? {
        sources.best(for: account)
    }

    func start() async {
        await reload()
        await rescan()
    }

    func reload() async {
        do {
            accounts = try await client.accounts().sorted {
                ($0.lastBackupAt ?? .distantPast) > ($1.lastBackupAt ?? .distantPast)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
        if sidebarSelection == nil, let first = accounts.first {
            sidebarSelection = .account(first.id)
        }
        await loadChats()
    }

    func rescan() async {
        guard !isScanning else { return }
        isScanning = true
        sources = await environment.scanner.scan()
        isScanning = false
        hasScanned = true
        await loadChats()
    }

    func select(_ item: SidebarItem?) async {
        guard let item, item != sidebarSelection else { return }
        sidebarSelection = item
        await loadChats()
        if let conversation, conversation.account != currentAccount {
            self.conversation = nil
        }
    }

    func openChat(_ chatID: String) async {
        guard let account = currentAccount, let chat = chats.first(where: { $0.id == chatID })?.chat,
              conversation?.account != account || conversation?.chat.id != chatID else { return }
        let model = ConversationModel(client: client, account: account, chat: chat)
        conversation = model
        await model.openLatest()
    }

    func openMatch(_ match: ChatMatch) async {
        await select(.account(match.account))
        await openChat(match.summary.id)
    }

    func openHit(_ hit: SearchHit) async {
        await select(.account(hit.account))
        let model = ConversationModel(client: client, account: hit.account, chat: hit.chat)
        conversation = model
        await model.open(at: hit.message)
    }

    func rename(_ account: AccountID, to label: String) async {
        let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            try await client.setLabel(trimmed.isEmpty ? nil : trimmed, for: account)
        } catch {
            errorMessage = error.localizedDescription
        }
        await reload()
    }

    func request(for source: DetectedSource) -> BackupRequest? {
        guard let account = source.account else { return nil }
        let summary = summary(account)
        return BackupRequest(
            source: source, account: account, label: summary?.label, lastBackupAt: summary?.lastBackupAt)
    }

    /// Opens the confirmation for a number, or explains what is missing. Never starts a backup.
    func askToBackUp(_ account: AccountID) async {
        await rescan()
        guard let source = preferredSource(for: account) else {
            errorMessage = Strings.Failure.notOnThisMac(PhoneFormat.isolated(account))
            return
        }
        ask(source)
    }

    func ask(_ source: DetectedSource) {
        guard source.canSync, let request = request(for: source) else {
            // Show what is missing instead of a confirmation that could not work.
            backup.close()
            Task { await select(.source(source.id)) }
            return
        }
        backup.ask(request)
    }

    /// The reminder asks about the number that has waited longest and can be backed up now.
    func askAboutMostOverdue() async {
        await reload()
        await rescan()
        let ready = sources.filter { source in
            source.canSync && source.account.flatMap { summary($0)?.mode } ?? .ask == .ask
        }
        let oldest = ready.min { lastBackup(of: $0) < lastBackup(of: $1) }
        if let source = oldest ?? sources.first {
            ask(source)
        } else {
            errorMessage = Strings.Empty.noWhatsAppHelp
        }
    }

    private func lastBackup(of source: DetectedSource) -> Date {
        source.account.flatMap { summary($0)?.lastBackupAt } ?? .distantPast
    }

    private func loadChats() async {
        let account = currentAccount
        guard let account else {
            chats = []
            chatsAccount = nil
            return
        }
        do {
            let loaded = try await client.chats(account: account)
            guard account == currentAccount else { return }
            chats = loaded
            chatsAccount = account
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
