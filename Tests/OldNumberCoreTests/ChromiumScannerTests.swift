import Testing
@testable import OldNumberCore

private let support = "Library/Application Support"
private let chromeData = "\(support)/Google/Chrome"

private func scan(_ home: TempFolder, running: Set<String> = [], tabs: FakeTabLookup = FakeTabLookup()) async -> [DetectedSource] {
    await ChromiumScanner(environment: environment(home, running: running, tabs: tabs)).scan()
}

private func readiness(
    running: Bool = true, javascript: Bool? = true, lookup: TabLookup = .tabs([WhatsAppTab(id: "1", number: account("201000000001"))])
) async throws -> Readiness? {
    let home = try TempFolder()
    try home.chromiumProfile("\(chromeData)/Default", number: "201000000001", javascriptAllowed: javascript)
    let tabs = FakeTabLookup(byBundle: [chromeID: lookup])
    return await scan(home, running: running ? [chromeID] : [], tabs: tabs).first?.readiness
}

@Suite struct ChromiumScannerTests {
    @Test func listsEveryProfileWithItsNumberAndName() async throws {
        let home = try TempFolder()
        try home.chromiumProfile("\(chromeData)/Default", number: "201000000001")
        try home.chromiumProfile("\(chromeData)/Profile 2", number: "201000000002")
        try home.folder("\(chromeData)/Profile 3")
        try home.json("\(chromeData)/Local State",
                      ["profile": ["info_cache": ["Default": ["name": "Work"], "Profile 2": ["name": "Shop"]]]])
        let found = await scan(home).sorted { $0.id < $1.id }
        #expect(found.map(\.id) == ["com.google.Chrome/Default", "com.google.Chrome/Profile 2"])
        #expect(found.map(\.profileName) == ["Work", "Shop"])
        #expect(found.map(\.account) == [account("201000000001"), account("201000000002")])
        #expect(found.allSatisfy { $0.kind == .chromiumBrowser && $0.appName == "Google Chrome" && $0.bundleID == chromeID })
        #expect(found.first?.dataLocation?.lastPathComponent == "Default")
    }

    @Test func findsOperaInItsRootFolder() async throws {
        let home = try TempFolder()
        try home.chromiumProfile("\(support)/com.operasoftware.Opera", number: "201000000003")
        let found = await scan(home)
        #expect(found.map(\.id) == ["com.operasoftware.Opera/Default"])
        #expect(found.first?.account == account("201000000003"))
    }

    @Test func aProfileWithoutANumberIsStillListed() async throws {
        let home = try TempFolder()
        try home.chromiumProfile("\(support)/BraveSoftware/Brave-Browser/Default", number: nil)
        let found = await scan(home)
        #expect(found.map(\.appName) == ["Brave"])
        #expect(found.first?.account == nil)
    }

    @Test func worksOutReadiness() async throws {
        #expect(try await readiness() == .ready)
        #expect(try await readiness(running: false) == .needsAppOpen)
        #expect(try await readiness(lookup: .tabs([])) == .needsWhatsAppTab)
        #expect(try await readiness(lookup: .tabs([WhatsAppTab(id: "1", number: account("201000000009"))])) == .needsWhatsAppTab)
        #expect(try await readiness(lookup: .tabs([WhatsAppTab(id: "1", number: nil)])) == .ready)
        #expect(try await readiness(lookup: .unknown) == .ready)
    }

    @Test func saysWhereTheMissingSettingAndPermissionAre() async throws {
        for javascript in [false, nil] as [Bool?] {
            guard case .needsSetting(let text) = try await readiness(javascript: javascript) else {
                Issue.record("expected needsSetting"); continue
            }
            #expect(text.contains("Allow JavaScript from Apple Events"))
        }
        guard case .needsPermission(let text) = try await readiness(lookup: .denied) else {
            Issue.record("expected needsPermission"); return
        }
        #expect(text.contains("Privacy & Security > Automation"))
    }

    @Test func doesNotLookForTabsInAClosedBrowser() async throws {
        let home = try TempFolder()
        try home.chromiumProfile("\(chromeData)/Default", number: "201000000001")
        let lookup = CountingLookup()
        _ = await ChromiumScanner(environment: ScanEnvironment(home: home.url, isRunning: { _ in false }, tabs: lookup)).scan()
        #expect(await lookup.calls == 0)
    }

    @Test func catalogIDsAreUnique() {
        let ids = ChromiumBrowser.known.map(\.bundleID)
        #expect(Set(ids).count == ids.count)
        for expected in ["Google Chrome", "Brave", "Microsoft Edge", "Arc", "Vivaldi", "Opera", "Opera GX", "Chromium"] {
            #expect(ChromiumBrowser.known.contains { $0.name == expected })
        }
    }
}

private actor CountingLookup: WhatsAppTabLookup {
    var calls = 0
    func whatsAppTabs(in browser: BrowserApp) async -> TabLookup {
        calls += 1
        return .tabs([])
    }
}
