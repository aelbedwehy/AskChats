import Foundation

/// Checks for paths that come from data. Nothing here follows a symbolic link below the given root.
enum SafePaths {
    /// Splits on the `/` scalar, as the file system does, even when a combining mark follows it.
    static func components(of relative: String) throws -> [String] {
        let parts = relative.unicodeScalars
            .split(separator: "/", omittingEmptySubsequences: false)
            .map { String($0) }
        let isSafe = !relative.unicodeScalars.contains("\0")
            && parts.allSatisfy { !$0.isEmpty && $0 != "." && $0 != ".." }
        guard isSafe else { throw TransferError.unsafePath(relative) }
        return parts
    }

    /// `nil` when nothing is there. A link, or anything but folders down to a plain file, is refused.
    static func regularFile(_ relative: String, under root: URL) throws -> URL? {
        let parts = try components(of: relative)
        var url = root
        for (index, part) in parts.enumerated() {
            url.appendPathComponent(part)
            guard let type = itemType(url) else { return nil }
            guard type == (index == parts.count - 1 ? .typeRegular : .typeDirectory) else {
                throw TransferError.unsafePath(relative)
            }
        }
        return url
    }

    /// Creates the folders above a new file and returns where it goes.
    static func destination(_ relative: String, under root: URL) throws -> URL {
        let parts = try components(of: relative)
        let files = FileManager.default
        let attributes: [FileAttributeKey: Any] = [.posixPermissions: 0o700]
        try files.createDirectory(at: root, withIntermediateDirectories: true, attributes: attributes)
        var url = root
        for part in parts.dropLast() {
            url.appendPathComponent(part)
            switch itemType(url) {
            case nil: try files.createDirectory(at: url, withIntermediateDirectories: false, attributes: attributes)
            case .typeDirectory?: break
            default: throw TransferError.unsafePath(relative)
            }
        }
        return url.appendingPathComponent(parts[parts.count - 1])
    }

    /// The type of the item itself; a link is reported as a link.
    static func itemType(_ url: URL) -> FileAttributeType? {
        // A missing item is an ordinary answer here, not an error.
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        return attributes?[.type] as? FileAttributeType
    }
}
