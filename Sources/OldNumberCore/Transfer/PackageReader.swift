import Foundation

/// Reads an untrusted package. Every file is checked before it is opened.
struct PackageReader {
    private static let maximumManifestSize = 1024 * 1024

    let root: URL

    init(url: URL) { root = url.resolvingSymlinksInPath() }

    func manifest() throws -> ArchiveManifest {
        guard SafePaths.itemType(root) == .typeDirectory,
              let file = try SafePaths.regularFile(PackageLayout.manifest, under: root) else {
            throw TransferError.notAPackage
        }
        let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard size <= Self.maximumManifestSize else { throw TransferError.invalidManifest("it is too large") }
        let data = try Data(contentsOf: file)
        struct Header: Decodable { var formatVersion: Int }
        do {
            let version = try JSONDecoder().decode(Header.self, from: data).formatVersion
            guard version == ArchiveManifest.currentVersion else { throw TransferError.unsupportedVersion(version) }
            return try JSONDecoder().decode(ArchiveManifest.self, from: data)
        } catch let error as DecodingError {
            throw TransferError.invalidManifest(Self.describe(error))
        }
    }

    func rejectLinks() throws {
        var failure: (any Error)?
        let items = FileManager.default.enumerator(
            at: root, includingPropertiesForKeys: [.isSymbolicLinkKey],
            errorHandler: { _, error in
                failure = error
                return false
            })
        while let item = items?.nextObject() as? URL {
            if try item.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == true {
                throw TransferError.unsafePath(item.lastPathComponent)
            }
        }
        if let failure { throw failure }
    }

    /// Decodes a record file line by line, and checks it has the listed number of records.
    func records<Record: Decodable>(
        _ type: Record.Type, _ file: RecordFile, of account: ArchiveManifest.Account, expected: Int,
        _ body: (Record, _ location: (file: String, line: Int)) throws -> Void
    ) throws {
        let name = PackageLayout.path(file, account: account.id)
        guard let url = try SafePaths.regularFile(name, under: root) else { throw TransferError.incompleteFile(name) }
        let decoder = JSONDecoder()
        var count = 0
        try LineReader.forEachLine(of: url, name: name) { data, line in
            let record: Record
            do {
                record = try decoder.decode(Record.self, from: data)
            } catch let error as DecodingError {
                throw TransferError.badLine(file: name, line: line, reason: Self.describe(error))
            }
            count += 1
            try body(record, (name, line))
        }
        guard count == expected else { throw TransferError.incompleteFile(name) }
    }

    func mediaFile(_ path: String) throws -> URL? {
        try SafePaths.regularFile(PackageLayout.media + "/" + path, under: root)
    }

    /// Names the field, never its value: the value may be message text.
    private static func describe(_ error: DecodingError) -> String {
        let context: DecodingError.Context? = switch error {
        case .typeMismatch(_, let context), .valueNotFound(_, let context), .keyNotFound(_, let context),
             .dataCorrupted(let context): context
        @unknown default: nil
        }
        let field = context?.codingPath.map(\.stringValue).joined(separator: ".") ?? ""
        return field.isEmpty ? "the data is not in the expected form" : "the field \(field) is not in the expected form"
    }
}
