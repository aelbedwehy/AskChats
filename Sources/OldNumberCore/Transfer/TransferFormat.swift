import Foundation

/// What a `.oldnumber` package says about itself.
public struct ArchiveManifest: Codable, Equatable, Sendable {
    public static let currentVersion = 1

    public struct Counts: Codable, Equatable, Sendable {
        public var contacts: Int
        public var chats: Int
        public var messages: Int
        public var edits: Int
        public var reactions: Int

        public init(contacts: Int = 0, chats: Int = 0, messages: Int = 0, edits: Int = 0, reactions: Int = 0) {
            self.contacts = contacts; self.chats = chats; self.messages = messages
            self.edits = edits; self.reactions = reactions
        }
    }

    public struct Account: Codable, Equatable, Sendable, Identifiable {
        public var id: AccountID
        public var label: String?
        public var lastBackupAt: Date?
        public var counts: Counts

        public init(id: AccountID, label: String?, lastBackupAt: Date?, counts: Counts) {
            self.id = id; self.label = label; self.lastBackupAt = lastBackupAt; self.counts = counts
        }

        private enum CodingKeys: String, CodingKey { case id, label, lastBackupAt, counts }

        /// The ID becomes a folder name, so it is checked rather than trusted.
        public init(from decoder: any Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            guard let id = AccountID(rawValue: try values.decode(String.self, forKey: .id)) else {
                throw DecodingError.dataCorruptedError(forKey: .id, in: values, debugDescription: "not a phone number")
            }
            self.id = id
            label = try values.decodeIfPresent(String.self, forKey: .label)
            lastBackupAt = try values.decodeIfPresent(Date.self, forKey: .lastBackupAt)
            counts = try values.decode(Counts.self, forKey: .counts)
        }

        public func encode(to encoder: any Encoder) throws {
            var values = encoder.container(keyedBy: CodingKeys.self)
            try values.encode(id.rawValue, forKey: .id)
            try values.encodeIfPresent(label, forKey: .label)
            try values.encodeIfPresent(lastBackupAt, forKey: .lastBackupAt)
            try values.encode(counts, forKey: .counts)
        }
    }

    public var formatVersion: Int
    public var appName: String
    public var createdAt: Date
    public var accounts: [Account]
}

public struct ExportReport: Sendable, Equatable {
    public var manifest: ArchiveManifest
    /// Media files named in the archive that could not be copied.
    public var missingMedia: Int
}

public enum TransferError: Error, Equatable, LocalizedError {
    case notAPackage
    case unsupportedVersion(Int)
    case invalidManifest(String)
    case unsafePath(String)
    case badLine(file: String, line: Int, reason: String)
    case incompleteFile(String)
    case destinationExists

    public var errorDescription: String? {
        switch self {
        case .notAPackage: "This is not a OldNumber archive."
        case .unsupportedVersion(let version): "This archive has format version \(version), which this app cannot read."
        case .invalidManifest(let reason): "The archive's description is damaged: \(reason)"
        case .unsafePath(let path): "The archive was refused because of an unsafe path: \(path)"
        case .badLine(let file, let line, let reason): "\(file), line \(line): \(reason)"
        case .incompleteFile(let file): "\(file) does not hold the number of records the archive lists."
        case .destinationExists: "Something that is not a OldNumber archive is already there."
        }
    }
}

enum RecordFile: String, CaseIterable {
    case contacts, chats, messages, edits, reactions
}

enum PackageLayout {
    static let manifest = "manifest.json"
    static let media = "media"

    static func path(_ file: RecordFile, account: AccountID) -> String {
        "accounts/\(account.rawValue)/\(file.rawValue).jsonl"
    }
}

enum TransferCoding {
    static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }
}
