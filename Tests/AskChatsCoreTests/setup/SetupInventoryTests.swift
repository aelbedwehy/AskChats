import Foundation
import GRDB
import Testing
@testable import AskChatsCore

private let support = "Library/Application Support"
private let firefoxData = "\(support)/Firefox"
private let origin = "storage/default/https+++web.whatsapp.com"

private func firefoxNumber(_ home: TempFolder, _ path: String, _ number: String) throws {
    let folder = try home.folder("\(path)/ls")
    let queue = try DatabaseQueue(path: folder.appendingPathComponent("data.sqlite").path)
    try queue.write { db in
        try db.execute(sql: "CREATE TABLE data(key TEXT PRIMARY KEY, value BLOB, compression_type INTEGER)")
        try db.execute(
            sql: "INSERT INTO data VALUES('last-wid-md', ?, 0)", arguments: [Data("\"\(number):3@c.us\"".utf8)])
    }
}

private func inventory(_ home: TempFolder, installed: Set<String>, running: Set<String> = [],
                       tabs: FakeTabLookup = FakeTabLookup()) async -> [InstalledBrowser] {
    await BrowserInventory(
        environment: environment(home, running: running, tabs: tabs), isInstalled: { installed.contains($0) }
    ).browsers()
}

@Suite struct SetupInventoryTests {
    @Test func listsAllChromiumProfilesWithAndWithoutWhatsApp() async throws {
        let home = try TempFolder()
        try home.chromiumProfile("\(support)/Google/Chrome/Default", number: "201000000001")
        try home.json("\(support)/Google/Chrome/Profile 1/Preferences", [:] as [String: Any])
        try home.json("\(support)/Google/Chrome/System Profile/Preferences", [:] as [String: Any])
        try home.folder("\(support)/Google/Chrome/Crashpad")
        try home.json("\(support)/Google/Chrome/Local State",
                      ["profile": ["info_cache": ["Default": ["name": "Work"], "Profile 1": ["name": "Home"]]]])
        let found = await inventory(home, installed: [chromeID, "com.brave.Browser"], running: [chromeID])
        #expect(found.map(\.name) == ["Google Chrome", "Brave"])
        #expect(found[0].isRunning && !found[1].isRunning && found[1].profiles.isEmpty)
        #expect(found[0].profiles == [
            BrowserProfile(id: "Default", name: "Work", hasWhatsApp: true, account: account("201000000001")),
            BrowserProfile(id: "Profile 1", name: "Home", hasWhatsApp: false),
        ])
    }

    @Test func aBrowserThatIsNotInstalledIsLeftOut() async throws {
        let home = try TempFolder()
        try home.chromiumProfile("\(support)/Google/Chrome/Default", number: "201000000001")
        let found = await inventory(home, installed: [])
        #expect(found.isEmpty)
    }

    @Test func safariShowsOnlyWhatAnOpenTabShows() async throws {
        let home = try TempFolder()
        let tabs = FakeTabLookup(fallback: .tabs([WhatsAppTab(id: "1/1", number: account("201000000002"))]))
        let open = await inventory(home, installed: ["com.apple.Safari"], running: ["com.apple.Safari"], tabs: tabs)
        #expect(open.first?.profiles == [
            BrowserProfile(id: "", name: "Safari", hasWhatsApp: true, account: account("201000000002")),
        ])
        let closed = await inventory(home, installed: ["com.apple.Safari"], tabs: tabs)
        #expect(closed.first?.profiles.map(\.hasWhatsApp) == [false])
    }

    @Test func namesFirefoxProfilesFromBothLists() async throws {
        let home = try TempFolder()
        try home.file("\(firefoxData)/profiles.ini", Data("""
            [Install0]
            Default=Profiles/aaa.default

            [Profile0]
            Name=default-release
            IsRelative=1
            Path=Profiles/aaa.default

            [Profile1]
            Name=Shop
            IsRelative=1
            Path=Profiles/bbb.shop

            [Profile2]
            Name=Gone
            IsRelative=1
            Path=Profiles/gone
            """.utf8))
        try home.folder("\(firefoxData)/Profiles/bbb.shop")
        try firefoxNumber(home, "\(firefoxData)/Profiles/aaa.default/\(origin)", "201000000001")
        try firefoxNumber(home, "\(firefoxData)/Profiles/ccc.unlisted/\(origin)^userContextId=2", "201000000002")
        try home.folder("\(firefoxData)/Profiles/ddd.new")
        try home.folder("\(firefoxData)/Profile Groups")
        let groups = try DatabaseQueue(
            path: home.url.appendingPathComponent("\(firefoxData)/Profile Groups/x.sqlite").path)
        try await groups.write { db in
            try db.execute(sql: "CREATE TABLE Profiles(id INTEGER PRIMARY KEY, path TEXT, name TEXT)")
            try db.execute(sql: "INSERT INTO Profiles VALUES(1, 'Profiles/aaa.default', 'Personal'), "
                + "(2, 'Profiles/ddd.new', 'Coaching')")
        }
        let found = await inventory(home, installed: ["org.mozilla.firefox"])
        #expect(found.map(\.bundleID) == ["org.mozilla.firefox"])
        #expect(found.first?.profiles == [
            BrowserProfile(id: "aaa.default", name: "Personal", hasWhatsApp: true, account: account("201000000001")),
            BrowserProfile(id: "bbb.shop", name: "Shop", hasWhatsApp: false),
            BrowserProfile(id: "ddd.new", name: "Coaching", hasWhatsApp: false),
            BrowserProfile(id: "ccc.unlisted", name: "unlisted", hasWhatsApp: true, account: account("201000000002")),
        ])
    }
}
