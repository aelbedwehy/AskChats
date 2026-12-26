import Foundation

/// An agent's JSON settings file with an `mcpServers` object.
struct AgentJSONConfig {
    let url: URL
    let date: Date
    let timeZone: TimeZone
    /// The app's private folder for copies of linked settings.
    let copies: URL

    /// `nil` when the file or the server is not there.
    static func server(_ name: String, in url: URL) throws -> AgentApp.Entry? {
        let root = try read(url)
        guard let server = (root["mcpServers"] as? [String: Any])?[name] else { return nil }
        return AgentApp.Entry(command: (server as? [String: Any])?["command"] as? String ?? "")
    }

    /// Adds, replaces or, with `nil`, removes one server.
    func setServer(_ name: String, _ value: [String: Any]?) throws {
        // Written where a link points, so that settings kept elsewhere stay linked.
        let file = url.resolvingSymlinksInPath()
        var root = try Self.read(file)
        let files = FileManager.default
        guard root["mcpServers"] == nil || root["mcpServers"] is [String: Any] else {
            throw AgentConnectError.unreadableConfig(url.lastPathComponent)
        }
        var servers = root["mcpServers"] as? [String: Any] ?? [:]
        servers[name] = value
        root["mcpServers"] = servers

        var permissions = 0o600
        if files.fileExists(atPath: file.path) {
            permissions = try files.attributesOfItem(atPath: file.path)[.posixPermissions] as? Int ?? permissions
            // A linked file is often in a folder that is shared or published, such as a dotfiles repository,
            // and the copy may hold keys.
            try keepCopy(of: file, isLinked: file.path != url.standardizedFileURL.path)
        } else {
            try files.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        }
        let data = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        try data.write(to: file, options: .atomic)
        try files.setAttributes([.posixPermissions: permissions], ofItemAtPath: file.path)
    }

    private static func read(_ url: URL) throws -> [String: Any] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [:] }
        let data = try Data(contentsOf: url)
        if data.allSatisfy({ [0x20, 0x09, 0x0A, 0x0D].contains($0) }) { return [:] }
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw AgentConnectError.unreadableConfig(url.lastPathComponent)
        }
        return root
    }

    /// `mcp.json.before-askchats-2026-12-26-140501`, never replacing an earlier copy. It may hold keys.
    private func keepCopy(of file: URL, isLinked: Bool) throws {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        var folder = file.deletingLastPathComponent()
        if isLinked {
            folder = copies
            let owner: [FileAttributeKey: Any] = [.posixPermissions: 0o700]
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: owner)
            try FileManager.default.setAttributes(owner, ofItemAtPath: folder.path)
        }
        let name = "\(file.lastPathComponent).before-askchats-\(formatter.string(from: date))"
        let stem = folder.appendingPathComponent(name).path
        var copy = stem, number = 1
        while FileManager.default.fileExists(atPath: copy) {
            number += 1
            copy = "\(stem)-\(number)"
        }
        try FileManager.default.copyItem(atPath: file.path, toPath: copy)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: copy)
    }
}
