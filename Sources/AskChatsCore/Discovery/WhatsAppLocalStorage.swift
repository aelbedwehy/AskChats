import Foundation

/// Reads the signed-in number from web.whatsapp.com's Local Storage. Nothing else is kept in memory.
enum WhatsAppLocalStorage {
    /// Newest key first.
    static let numberKeys = ["last-wid-md", "last-wid"]
    private static let originPrefix = Data("_https://web.whatsapp.com\u{0}".utf8)

    static func account(inLevelDB folder: URL) -> AccountID? {
        let reader = LevelDBReader(folder: folder)
        guard let entries = try? reader.entries(where: { $0.starts(with: originPrefix) }) else { return nil }
        var values: [String: Data] = [:]
        for (key, value) in entries {
            if let name = decode(key.dropFirst(originPrefix.count)) { values[name] = value }
        }
        return numberKeys.lazy.compactMap { values[$0].flatMap(decode).flatMap(account(fromStored:)) }.first
    }

    /// The stored text is a JSON string such as `"201000000001:12@c.us"`.
    static func account(fromStored text: String) -> AccountID? {
        AccountID(jid: text.trimmingCharacters(in: CharacterSet(charactersIn: "\" \u{0}")))
    }

    /// Chromium marks each string with one byte: 0 for UTF-16, 1 for Latin-1.
    private static func decode(_ data: Data) -> String? {
        switch data.first {
        case 0: String(data: Data(data.dropFirst()), encoding: .utf16LittleEndian)
        case 1: String(data: Data(data.dropFirst()), encoding: .isoLatin1)
        default: nil
        }
    }
}
