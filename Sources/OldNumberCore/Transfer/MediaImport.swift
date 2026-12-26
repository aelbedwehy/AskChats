import Foundation

/// Brings media files out of a package without ever overwriting a different file.
struct MediaImport {
    let reader: PackageReader
    let mediaRoot: URL

    /// Fails on anything that could not be placed safely, before anything is written.
    func check(_ path: String) throws {
        _ = try SafePaths.components(of: path)
        _ = try reader.mediaFile(path)
        _ = try SafePaths.regularFile(path, under: mediaRoot)
    }

    /// Returns where the file now is inside the media folder, or `nil` when there is no file.
    func place(_ path: String) throws -> String? {
        guard let source = try reader.mediaFile(path) else {
            return try SafePaths.regularFile(path, under: mediaRoot) == nil ? nil : path
        }
        var candidate = path
        var attempt = 0
        while let existing = try SafePaths.regularFile(candidate, under: mediaRoot) {
            if FileManager.default.contentsEqual(atPath: source.path, andPath: existing.path) { return candidate }
            attempt += 1
            candidate = Self.renamed(path, attempt: attempt)
        }
        let destination = try SafePaths.destination(candidate, under: mediaRoot)
        try FileManager.default.copyItem(at: source, to: destination)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: destination.path)
        return candidate
    }

    static func renamed(_ path: String, attempt: Int) -> String {
        let name = path as NSString
        let suffix = name.pathExtension.isEmpty ? "" : "." + name.pathExtension
        return "\(name.deletingPathExtension)-imported-\(attempt)\(suffix)"
    }
}
