import CryptoKit
import Foundation

/// The skill that tells an agent how to use the tools. A copy the user wrote or changed is never touched.
extension AgentApp {
    /// Written beside the copy with what was installed, so that only an unchanged copy is updated or removed.
    static let skillMark = ".installed-by-askchats"

    /// Claude Code has its own folder; Codex and Cursor share one.
    var skillFolder: URL? {
        switch kind {
        case .claudeCode: environment.home.appendingPathComponent(".claude/skills/\(Self.serverName)")
        case .codex, .cursor: environment.home.appendingPathComponent(".agents/skills/\(Self.serverName)")
        case .claudeDesktop: nil
        }
    }

    func installSkill() -> [String] {
        guard let folder = skillFolder else { return [] }
        let files = FileManager.default
        guard let source = environment.skill, let wanted = Self.digest(source) else {
            return ["Connected. The AskChats skill was not found in the app, so it was not installed."]
        }
        let kept = "Connected. A different skill is already at \(folder.path), so it was left as it is."
        let isLink = (try? files.destinationOfSymbolicLink(atPath: folder.path)) != nil
        if isLink || files.fileExists(atPath: folder.path) {
            let present = Self.digest(folder)
            if present == wanted { return [] }
            guard !isLink, present != nil, present == Self.mark(folder) else { return [kept] }
        }
        do {
            try? files.removeItem(at: folder)
            try files.createDirectory(at: folder.deletingLastPathComponent(), withIntermediateDirectories: true)
            try files.copyItem(at: source, to: folder)
            try Data(wanted.utf8).write(to: folder.appendingPathComponent(Self.skillMark))
            return []
        } catch {
            return ["Connected, but the AskChats skill could not be copied to \(folder.path). Check that folder."]
        }
    }

    func removeSkill() {
        guard let folder = skillFolder, (try? FileManager.default.destinationOfSymbolicLink(atPath: folder.path)) == nil,
              let present = Self.digest(folder), present == Self.mark(folder) else { return }
        // The shared folder stays while the other agent that reads it is connected.
        let others = Kind.allCases.filter { $0 != kind }.map { AgentApp($0, environment: environment) }
        if others.contains(where: { $0.skillFolder == folder && $0.isConnected }) { return }
        // Leftover instructions without the tools are harmless, so a failure here is not worth an error.
        try? FileManager.default.removeItem(at: folder)
    }

    private static func mark(_ folder: URL) -> String? {
        try? String(contentsOf: folder.appendingPathComponent(skillMark), encoding: .utf8)
    }

    /// Of every file's path and content. `nil` when there is no skill there.
    static func digest(_ folder: URL) -> String? {
        let files = FileManager.default
        let root = folder.resolvingSymlinksInPath()
        guard let paths = try? files.subpathsOfDirectory(atPath: root.path) else { return nil }
        var hash = SHA256()
        var found = false
        for path in paths.sorted() where !path.hasSuffix(".DS_Store") && path != skillMark {
            var isFolder: ObjCBool = false
            let file = root.appendingPathComponent(path)
            guard files.fileExists(atPath: file.path, isDirectory: &isFolder), !isFolder.boolValue,
                  let data = try? Data(contentsOf: file) else { continue }
            hash.update(data: Data("\(path)\u{0}\(data.count)\u{0}".utf8))
            hash.update(data: data)
            found = true
        }
        return found ? hash.finalize().map { String(format: "%02x", $0) }.joined() : nil
    }
}
