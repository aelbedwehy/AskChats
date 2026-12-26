import Foundation

/// Reads WhatsApp Web through the tab, in Chromium browsers and Safari.
public actor WebTabReader: SourceReader {
    private let tabs: BrowserTabs
    private let expected: AccountID?
    private let isRunning: @Sendable (String) -> Bool
    private let settings: WebPullSettings
    /// The tab and number settled by `currentAccount`.
    private var chosen: (tab: String, account: AccountID)?

    public init(browser: BrowserApp, expected: AccountID?, runner: any AppleScriptRunner,
                isRunning: @escaping @Sendable (String) -> Bool = ScanEnvironment.runningApplicationCheck,
                settings: WebPullSettings = WebPullSettings()) {
        tabs = BrowserTabs(browser: browser, runner: runner)
        self.expected = expected
        self.isRunning = isRunning
        self.settings = settings
    }

    /// Picks the tab signed in as the expected number. When none is, but the others agree on one
    /// number, that number is returned so the caller can see it differs and refuse.
    public func currentAccount() async throws -> AccountID {
        chosen = nil
        guard isRunning(tabs.browser.bundleID) else { throw SourceError.notReady(.needsAppOpen) }
        let ids = try await tabs.whatsAppTabIDs()
        guard !ids.isEmpty else { throw SourceError.notReady(.needsWhatsAppTab) }
        var found: [(tab: String, account: AccountID)] = []
        var failure: (any Error)?
        for id in ids {
            // One tab may belong to a profile with the setting off; the others can still answer.
            do {
                if let number = try await tabs.number(inTab: id) { found.append((id, number)) }
            } catch {
                failure = error
            }
        }
        if let match = found.first(where: { $0.account == expected }) ?? onlyNumber(found) {
            chosen = match
            return match.account
        }
        if found.isEmpty { throw failure ?? SourceError.accountUnreadable }
        if expected == nil { throw SourceError.accountUnreadable }
        throw SourceError.notReady(.needsWhatsAppTab)
    }

    private func onlyNumber(_ found: [(tab: String, account: AccountID)]) -> (tab: String, account: AccountID)? {
        Set(found.map(\.account)).count == 1 ? found.first : nil
    }

    public func pull(options: PullOptions, into sink: any PullSink) async throws {
        if chosen == nil { _ = try await currentAccount() }
        guard let chosen else { throw SourceError.accountUnreadable }
        let session = WebPageSession(tabs: tabs, tab: chosen.tab, account: chosen.account, settings: settings)
        try await WebPull(session: session, options: options, sink: sink).run()
    }
}
