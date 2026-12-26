import Foundation
import GRDB

/// Reads the number from Firefox's per-site Local Storage database.
enum FirefoxStorage {
    static func account(inOrigin folder: URL) -> AccountID? {
        let file = folder.appendingPathComponent("ls/data.sqlite")
        guard Folders.exists(file) else { return nil }
        var configuration = Configuration()
        configuration.readonly = true
        // Firefox may hold the file locked; in that case there is simply no number to show.
        guard let queue = try? DatabaseQueue(path: file.path, configuration: configuration) else { return nil }
        for key in WhatsAppLocalStorage.numberKeys {
            let text = try? queue.read { database -> String? in
                let sql = "SELECT value, compression_type FROM data WHERE key = ?"
                guard let row = try Row.fetchOne(database, sql: sql, arguments: [key]) else { return nil }
                let stored: Data = row["value"] ?? Data()
                let compression: Int = row["compression_type"] ?? 0
                return decode(stored, isCompressed: compression == 1)
            }
            if let account = text.flatMap(WhatsAppLocalStorage.account(fromStored:)) { return account }
        }
        return nil
    }

    private static func decode(_ stored: Data, isCompressed: Bool) -> String? {
        guard isCompressed else { return String(data: stored, encoding: .utf8) }
        guard let bytes = try? Snappy.decompress(stored) else { return nil }
        return String(bytes: bytes, encoding: .utf8)
    }
}
