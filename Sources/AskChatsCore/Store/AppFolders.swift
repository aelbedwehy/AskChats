import Foundation

/// Where the app keeps its files. The command line tool uses the same places.
public struct AppFolders: Sendable, Equatable {
    public let root: URL
    public init(root: URL) { self.root = root }

    public var database: URL { root.appendingPathComponent("archive.sqlite") }
    public var media: URL { root.appendingPathComponent("media", isDirectory: true) }
    /// The socket the running app listens on.
    public var link: URL { root.appendingPathComponent("link.sock") }
    public var exports: URL { root.appendingPathComponent("exports", isDirectory: true) }
    /// Private copies of files that belong elsewhere, taken before they are changed.
    public var copies: URL { root.appendingPathComponent("copies", isDirectory: true) }

    private static let name = "AskChats"
    /// The app's name up to version 0.1.0.
    private static let formerName = "OldNumber"

    /// The folder for this user, created private. An archive from before the rename is moved here once.
    public static func live(applicationSupport: URL = .applicationSupportDirectory) throws -> AppFolders {
        let files = FileManager.default
        let folder = applicationSupport.appendingPathComponent(name, isDirectory: true)
        let former = applicationSupport.appendingPathComponent(formerName, isDirectory: true)
        let hasFormer = files.fileExists(atPath: former.appendingPathComponent("archive.sqlite").path)
        if hasFormer, !files.fileExists(atPath: folder.path) { try files.moveItem(at: former, to: folder) }
        try files.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        return AppFolders(root: folder)
    }
}
