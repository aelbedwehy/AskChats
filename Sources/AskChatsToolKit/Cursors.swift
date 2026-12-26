import Darwin
import Foundation

/// Where each agent got to in "what is new", kept beside the archive and readable only by its owner.
struct Cursors {
    let folder: URL

    private var file: URL { folder.appendingPathComponent("cursors.json") }

    func load(_ key: String) -> String? { all()[key] }

    /// Several agents may run at once, so reading and writing happen under one lock.
    func save(_ cursor: String, for key: String) throws {
        let lock = open(folder.appendingPathComponent("cursors.lock").path, O_WRONLY | O_CREAT, 0o600)
        guard lock >= 0 else { throw failure() }
        defer { close(lock) }
        guard flock(lock, LOCK_EX) == 0 else { throw failure() }
        var cursors = all()
        cursors[key] = cursor
        let partial = folder.appendingPathComponent(".cursors.\(UUID().uuidString)")
        let data = try Wire.encoder().encode(cursors)
        guard FileManager.default.createFile(atPath: partial.path, contents: data, attributes: [.posixPermissions: 0o600]),
              rename(partial.path, file.path) == 0 else {
            unlink(partial.path)
            throw failure()
        }
    }

    /// A missing or damaged file only means everything counts as not seen yet.
    private func all() -> [String: String] {
        guard let data = try? Data(contentsOf: file) else { return [:] }
        return (try? JSONDecoder().decode([String: String].self, from: data)) ?? [:]
    }

    private func failure() -> ToolError {
        ToolError(.failed, "The place in \"what is new\" could not be saved. Check that the AskChats folder can be written.")
    }
}
