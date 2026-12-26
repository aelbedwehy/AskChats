import Foundation

/// One profile of a Chromium browser.
struct ChromiumProfile {
    static let whatsAppDatabase = "IndexedDB/https_web.whatsapp.com_0.indexeddb.leveldb"
    /// Profiles of the browser's own that nobody links a number to.
    private static let internalFolders: Set<String> = ["System Profile", "Guest Profile"]

    var id: String
    var folder: URL
    var name: String?
    var hasWhatsApp: Bool

    static func withWhatsApp(in dataFolder: URL) -> [ChromiumProfile] {
        all(in: dataFolder).filter(\.hasWhatsApp)
    }

    /// Most browsers use one folder per profile. Opera keeps its first profile in the data folder
    /// itself and further ones under `_side_profiles`.
    static func all(in dataFolder: URL) -> [ChromiumProfile] {
        let names = profileNames(dataFolder.appendingPathComponent("Local State"))
        let side = Folders.children(of: dataFolder.appendingPathComponent("_side_profiles"))
        let candidates = [(dataFolder, "Default")]
            + (Folders.children(of: dataFolder) + side).map { ($0, $0.lastPathComponent) }
        let profiles = candidates.compactMap { folder, id -> ChromiumProfile? in
            let hasWhatsApp = Folders.exists(folder.appendingPathComponent(whatsAppDatabase))
            guard !internalFolders.contains(id),
                  hasWhatsApp || Folders.exists(folder.appendingPathComponent("Preferences")) else { return nil }
            return ChromiumProfile(id: id, folder: folder, name: names[id], hasWhatsApp: hasWhatsApp)
        }
        // Where two folders share a name, the one holding WhatsApp is the profile.
        let holding = Set(profiles.filter(\.hasWhatsApp).map(\.id))
        var seen: Set<String> = []
        return profiles.filter { ($0.hasWhatsApp || !holding.contains($0.id)) && seen.insert($0.id).inserted }
    }

    var account: AccountID? {
        WhatsAppLocalStorage.account(inLevelDB: folder.appendingPathComponent("Local Storage/leveldb"))
    }

    /// Chromium leaves the preference out while it is off.
    var allowsJavaScriptFromAppleEvents: Bool {
        let preferences = Self.json(folder.appendingPathComponent("Preferences"))
        let browser = preferences?["browser"] as? [String: Any]
        return browser?["allow_javascript_apple_events"] as? Bool ?? false
    }

    private static func profileNames(_ localState: URL) -> [String: String] {
        let profile = json(localState)?["profile"] as? [String: Any]
        let cache = profile?["info_cache"] as? [String: [String: Any]] ?? [:]
        return cache.compactMapValues { $0["name"] as? String }
    }

    private static func json(_ file: URL) -> [String: Any]? {
        guard let data = try? Data(contentsOf: file) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }
}
