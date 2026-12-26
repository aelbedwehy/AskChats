import Testing
@testable import OldNumberCore

private let me = "201000000001"

private func source(
    _ kind: SourceKind, bundleID: String, readiness: Readiness = .ready, location: URL? = nil
) -> DetectedSource {
    DetectedSource(id: "x", kind: kind, appName: "X", bundleID: bundleID, account: account(me),
                   readiness: readiness, dataLocation: location)
}

private let chrome = BrowserApp(name: "Google Chrome", bundleID: chromeID, engine: .chromium)

private func lookup(_ browser: FakeBrowser, permission: AutomationPermission.Status = .granted) -> WebTabLookup {
    WebTabLookup(runner: browser, permission: { _ in permission })
}

@Suite struct FactoryAndLookupTests {
    @Test func makesTheReaderForEachKindOfSource() throws {
        let file = URL(fileURLWithPath: "/tmp/ChatStorage.sqlite")
        let mac = try SourceReaderFactory.reader(
            for: source(.whatsAppMacApp, bundleID: "net.whatsapp.WhatsApp", location: file))
        #expect(mac is MacAppReader)
        #expect(try SourceReaderFactory.reader(for: source(.chromiumBrowser, bundleID: chromeID)) is WebTabReader)
        #expect(try SourceReaderFactory.reader(for: source(.safari, bundleID: "com.apple.Safari")) is WebTabReader)
    }

    @Test func refusesWhatCannotBeBackedUp() {
        let reason = Readiness.notSupportedYet("later")
        #expect(throws: SourceError.notReady(reason)) {
            try SourceReaderFactory.reader(for: source(.firefox, bundleID: "org.mozilla.firefox", readiness: reason))
        }
        #expect(throws: SourceError.self) {
            try SourceReaderFactory.reader(for: source(.chromiumBrowser, bundleID: "org.example.unknown"))
        }
        #expect(throws: SourceError.self) {
            try SourceReaderFactory.reader(for: source(.whatsAppMacApp, bundleID: "net.whatsapp.WhatsApp"))
        }
    }

    @Test func listsEachTabWithItsNumber() async throws {
        let browser = FakeBrowser()
        try await browser.addTab("11", number: me)
        try await browser.addTab("22", number: "201000000002")
        let found = await lookup(browser).whatsAppTabs(in: chrome)
        #expect(found == .tabs([
            WhatsAppTab(id: "11", number: account(me)), WhatsAppTab(id: "22", number: account("201000000002")),
        ]))
    }

    @Test func neverAsksThroughAScriptWithoutPermission() async throws {
        for (status, expected) in [(AutomationPermission.Status.notAsked, TabLookup.unknown),
                                   (.denied, .denied), (.unavailable, .unknown)] {
            let browser = FakeBrowser()
            #expect(await lookup(browser, permission: status).whatsAppTabs(in: chrome) == expected)
            #expect(await browser.calls.isEmpty)
        }
    }

    @Test func aTabThatCannotBeReadStillCounts() async throws {
        let browser = FakeBrowser()
        try await browser.addTab("11", number: me)
        await browser.evaluate("localStorage = undefined", inTab: "11")
        #expect(await lookup(browser).whatsAppTabs(in: chrome) == .tabs([WhatsAppTab(id: "11", number: nil)]))
    }

    @Test func aBrowserThatFailsIsReportedNotThrown() async {
        let browser = FakeBrowser()
        await browser.fail(with: AppleScriptError(number: -1743, message: "no"))
        #expect(await lookup(browser).whatsAppTabs(in: chrome) == .denied)
        await browser.fail(with: AppleScriptError(number: -1, message: "no"))
        #expect(await lookup(browser).whatsAppTabs(in: chrome) == .unknown)
    }
}
