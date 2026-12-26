/// The WhatsApp tabs of a browser driven with AppleScript.
struct BrowserPageFinder: PageFinder {
    let tabs: BrowserTabs
    let isRunning: @Sendable (String) -> Bool
    let settings: WebPullSettings

    func find() async throws -> PageSearch {
        guard isRunning(tabs.browser.bundleID) else { throw SourceError.notReady(.needsAppOpen) }
        let ids = try await tabs.whatsAppTabIDs()
        guard !ids.isEmpty else { throw SourceError.notReady(.needsWhatsAppTab) }
        var search = PageSearch(pages: [])
        for id in ids {
            // One tab may belong to a profile with the setting off; the others can still answer.
            do {
                guard let account = try await tabs.number(inTab: id) else { continue }
                let page = WebPageSession(tabs: tabs, tab: id, account: account, settings: settings)
                search.pages.append(FoundPage(page: page, account: account))
            } catch {
                search.failure = error
            }
        }
        return search
    }
}
