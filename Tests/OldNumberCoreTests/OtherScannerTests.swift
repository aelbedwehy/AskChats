import GRDB
import Testing
@testable import OldNumberCore

private let support = "Library/Application Support"

private func firefoxStorage(_ home: TempFolder, number: String, compressed: Bool) throws {
    let origin = "\(support)/Firefox/Profiles/abc123.default-release/storage/default/https+++web.whatsapp.com"
    let folder = try home.folder("\(origin)/ls")
    let queue = try DatabaseQueue(path: folder.appendingPathComponent("data.sqlite").path)
    let text = Data("\"\(number):3@c.us\"".utf8)
    try queue.write { database in
        try database.execute(sql: "CREATE TABLE data(key TEXT PRIMARY KEY, value BLOB, compression_type INTEGER)")
        try database.execute(
            sql: "INSERT INTO data VALUES('last-wid-md', ?, ?)",
            arguments: [compressed ? LevelDBWriter.snappy(text) : text, compressed ? 1 : 0])
    }
}

@Suite struct OtherScannerTests {
    @Test func reportsElectronWrappersAsNotSupportedWithTheirNumber() async throws {
        let home = try TempFolder()
        try home.chromiumProfile("\(support)/chatwrapper/Partitions/account-1", number: "201000000004", javascriptAllowed: nil)
        try home.chromiumProfile("\(support)/Google/Chrome/Default", number: "201000000001")
        let found = await EmbeddedWhatsAppScanner(environment: environment(home)).scan()
        #expect(found.map(\.id) == ["app/chatwrapper/account-1"])
        #expect(found.first?.kind == .otherApp)
        #expect(found.first?.account == account("201000000004"))
        guard case .notSupportedYet = found.first?.readiness else { Issue.record("expected notSupportedYet"); return }
    }

    @Test(arguments: [false, true])
    func readsTheFirefoxNumber(compressed: Bool) async throws {
        let home = try TempFolder()
        try firefoxStorage(home, number: "201000000005", compressed: compressed)
        let found = await EmbeddedWhatsAppScanner(environment: environment(home)).scan()
        #expect(found.map(\.kind) == [.firefox])
        #expect(found.first?.account == account("201000000005"))
        #expect(found.first?.profileName == "default-release")
        guard case .notSupportedYet = found.first?.readiness else { Issue.record("expected notSupportedYet"); return }
    }

    @Test func aFirefoxProfileWithUnreadableStorageHasNoNumber() async throws {
        let home = try TempFolder()
        try home.folder("\(support)/Firefox/Profiles/x.default/storage/default/https+++web.whatsapp.com^userContextId=2")
        let found = await EmbeddedWhatsAppScanner(environment: environment(home)).scan()
        #expect(found.map(\.account) == [nil])
    }

    @Test func safariAppearsOnlyWhileItShowsWhatsApp() async throws {
        let home = try TempFolder()
        func scan(running: Bool, lookup: TabLookup) async -> [DetectedSource] {
            let tabs = FakeTabLookup(byBundle: [BrowserApp.safari.bundleID: lookup])
            let ids: Set<String> = running ? [BrowserApp.safari.bundleID] : []
            return await SafariScanner(environment: environment(home, running: ids, tabs: tabs)).scan()
        }
        let tab = TabLookup.tabs([WhatsAppTab(id: "1/1", number: account("201000000006"))])
        #expect(await scan(running: false, lookup: tab).isEmpty)
        #expect(await scan(running: true, lookup: .tabs([])).isEmpty)
        let found = await scan(running: true, lookup: tab)
        #expect(found.map(\.account) == [account("201000000006")])
        #expect(found.first?.readiness == .ready)
        #expect(found.first?.kind == .safari)
    }

    @Test func safariListsEachNumberOnceAndNamesTheSettingWhenItCannotReadOne() async throws {
        let home = try TempFolder()
        func scan(_ lookup: TabLookup) async -> [DetectedSource] {
            let tabs = FakeTabLookup(byBundle: [BrowserApp.safari.bundleID: lookup])
            return await SafariScanner(environment: environment(home, running: [BrowserApp.safari.bundleID], tabs: tabs)).scan()
        }
        let number = account("201000000006")
        let twice = await scan(.tabs([WhatsAppTab(id: "1/1", number: number), WhatsAppTab(id: "2/1", number: number)]))
        #expect(twice.count == 1)
        let silent = await scan(.tabs([WhatsAppTab(id: "1/1", number: nil)]))
        guard case .needsSetting = silent.first?.readiness else { Issue.record("expected needsSetting"); return }
        for lookup in [TabLookup.denied, .unknown] {
            guard case .needsPermission = await scan(lookup).first?.readiness else {
                Issue.record("expected needsPermission"); continue
            }
        }
    }

    @Test func combinedScanIsSortedTheSameWayEveryTime() async throws {
        let home = try TempFolder()
        try home.chromiumProfile("\(support)/chatwrapper/Partitions/a", number: "201000000004")
        try home.chromiumProfile("\(support)/BraveSoftware/Brave-Browser/Default", number: "201000000002")
        try home.chromiumProfile("\(support)/Google/Chrome/Profile 2", number: "201000000003")
        try home.chromiumProfile("\(support)/Google/Chrome/Default", number: "201000000001")
        _ = try ChatStorageFixture(at: home.url.appendingPathComponent(ChatStorageFixture.path))
        let scanner = CombinedScanner(environment: environment(home))
        let first = await scanner.scan()
        #expect(first.map(\.id) == [
            "com.brave.Browser/Default", "com.google.Chrome/Default", "com.google.Chrome/Profile 2",
            "net.whatsapp.WhatsApp", "app/chatwrapper/a",
        ])
        #expect(await scanner.scan() == first)
    }
}
