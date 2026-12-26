import Foundation

/// Reads WhatsApp Web through a page: a tab driven with AppleScript, or the Firefox extension.
public actor WebTabReader: SourceReader {
    private let finder: any PageFinder
    private let expected: AccountID?
    private let settings: WebPullSettings
    /// The page and number settled by `currentAccount`.
    private var chosen: FoundPage?

    public init(browser: BrowserApp, expected: AccountID?, runner: any AppleScriptRunner,
                isRunning: @escaping @Sendable (String) -> Bool = ScanEnvironment.runningApplicationCheck,
                settings: WebPullSettings = WebPullSettings()) {
        let tabs = BrowserTabs(browser: browser, runner: runner)
        finder = BrowserPageFinder(tabs: tabs, isRunning: isRunning, settings: settings)
        self.expected = expected
        self.settings = settings
    }

    /// The same, for Firefox.
    public init(firefox: FirefoxBridge, expected: AccountID?,
                isRunning: @escaping @Sendable (String) -> Bool = ScanEnvironment.runningApplicationCheck,
                settings: WebPullSettings = WebPullSettings()) {
        finder = FirefoxPageFinder(bridge: firefox, isRunning: isRunning)
        self.expected = expected
        self.settings = settings
    }

    /// Picks the page signed in as the expected number. When none is, but the others agree on one
    /// number, that number is returned so the caller can see it differs and refuse.
    public func currentAccount() async throws -> AccountID {
        chosen = nil
        let search = try await finder.find()
        let found = search.pages
        if let match = found.first(where: { $0.account == expected }) ?? onlyNumber(found) {
            chosen = match
            return match.account
        }
        if found.isEmpty { throw search.failure ?? SourceError.accountUnreadable }
        if expected == nil { throw SourceError.accountUnreadable }
        throw SourceError.notReady(.needsWhatsAppTab)
    }

    private func onlyNumber(_ found: [FoundPage]) -> FoundPage? {
        Set(found.map(\.account)).count == 1 ? found.first : nil
    }

    public func pull(options: PullOptions, into sink: any PullSink) async throws {
        if chosen == nil { _ = try await currentAccount() }
        guard let chosen else { throw SourceError.accountUnreadable }
        try await forgettingALostPage {
            try await WebPull(
                page: chosen.page, account: chosen.account, settings: settings, options: options, sink: sink).run()
        }
    }

    public func syncState() async throws -> SyncState {
        let page = try await expectedPage()
        return try await forgettingALostPage { try await page.syncState() }
    }

    public func file(for request: MediaRequest) async throws -> MediaFile {
        let page = try await expectedPage()
        return try await forgettingALostPage { try await page.file(for: request) }
    }

    /// Another number's page would answer as if this number's files were gone, so it is refused.
    private func expectedPage() async throws -> any WhatsAppPage {
        if chosen == nil { _ = try await currentAccount() }
        guard let chosen else { throw SourceError.accountUnreadable }
        if let expected, chosen.account != expected {
            throw SourceError.accountChanged(expected: expected, found: chosen.account)
        }
        return chosen.page
    }

    /// A tab can close, reload or change numbers between calls; the next one then looks again.
    private func forgettingALostPage<T: Sendable>(_ work: () async throws -> T) async throws -> T {
        do {
            return try await work()
        } catch {
            switch error {
            case SourceError.notReady, SourceError.scriptFailed, SourceError.accountChanged,
                 SourceError.accountUnreadable:
                chosen = nil
            default:
                break
            }
            throw error
        }
    }
}
