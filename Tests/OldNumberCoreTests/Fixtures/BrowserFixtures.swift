@testable import OldNumberCore

let chromeID = "com.google.Chrome"
let whatsAppDB = "IndexedDB/https_web.whatsapp.com_0.indexeddb.leveldb"

extension TempFolder {
    /// A profile folder with WhatsApp Web data. `number` is what `last-wid-md` holds.
    @discardableResult
    func chromiumProfile(_ path: String, number: String?, javascriptAllowed: Bool? = true) throws -> URL {
        let profile = try folder(path)
        try folder("\(path)/\(whatsAppDB)")
        if let number {
            let op = LevelDBWriter.Op(
                key: LevelDBWriter.storageKey("last-wid-md"),
                value: LevelDBWriter.latin1Value("\"\(number):7@c.us\""))
            try file("\(path)/Local Storage/leveldb/000003.log",
                     LevelDBWriter.log([LevelDBWriter.batch([op], sequence: 1)]))
        }
        if let javascriptAllowed {
            try json("\(path)/Preferences", ["browser": ["allow_javascript_apple_events": javascriptAllowed]])
        }
        return profile
    }
}

struct FakeTabLookup: WhatsAppTabLookup {
    var byBundle: [String: TabLookup] = [:]
    var fallback = TabLookup.tabs([])
    func whatsAppTabs(in browser: BrowserApp) async -> TabLookup { byBundle[browser.bundleID] ?? fallback }
}

func account(_ digits: String) -> AccountID? { AccountID(rawValue: digits) }

func environment(_ home: TempFolder, running: Set<String> = [], tabs: FakeTabLookup = FakeTabLookup()) -> ScanEnvironment {
    ScanEnvironment(home: home.url, isRunning: { running.contains($0) }, tabs: tabs)
}
