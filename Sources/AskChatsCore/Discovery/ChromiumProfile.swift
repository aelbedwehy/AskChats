import Foundation

/// A browser profile that has WhatsApp Web data.
struct ChromiumProfile {
    static let whatsAppDatabase = "IndexedDB/https_web.whatsapp.com_0.indexeddb.leveldb"

    var id: String
    var folder: URL
    var name: String?

    /// Most browsers use one folder per profile. Opera keeps its first profile in the data folder
    /// itself and further ones under `_side_profiles`.
    static func withWhatsApp(in dataFolder: URL) -> [ChromiumProfile] {
        let names = profileNames(dataFolder.appendingPathComponent("Local State"))
        let side = Folders.children(of: dataFolder.appendingPathComponent("_side_profiles"))
        let candidates = [(dataFolder, "Default")]
            + (Folders.children(of: dataFolder) + side).map { ($0, $0.lastPathComponent) }
        var seen: Set<String> = []
        return candidates.compactMap { folder, id in
            guard Folders.exists(folder.appendingPathComponent(whatsAppDatabase)), seen.insert(id).inserted else { return nil }
            return ChromiumProfile(id: id, folder: folder, name: names[id])
        }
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
