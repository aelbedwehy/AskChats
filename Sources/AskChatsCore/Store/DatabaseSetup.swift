import Foundation
import GRDB

enum DatabaseSetup {
    static func openFile(at url: URL) throws -> DatabasePool {
        try preparePrivateFile(at: url)
        let pool = try DatabasePool(path: url.path, configuration: configuration())
        try Schema.migrator.migrate(pool)
        return pool
    }

    static func openInMemory() throws -> DatabaseQueue {
        let queue = try DatabaseQueue(configuration: configuration())
        try Schema.migrator.migrate(queue)
        return queue
    }

    private static func configuration() -> Configuration {
        var configuration = Configuration()
        configuration.busyMode = .timeout(5)
        return configuration
    }

    /// The file is created before SQLite opens it, so it is never readable by others.
    /// SQLite gives the WAL files the same mode as the database.
    private static func preparePrivateFile(at url: URL) throws {
        let files = FileManager.default
        let folder = url.deletingLastPathComponent()
        try files.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
        if !files.fileExists(atPath: url.path) {
            guard files.createFile(atPath: url.path, contents: nil, attributes: [.posixPermissions: 0o600]) else {
                throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: url.path])
            }
        }
        try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
}
