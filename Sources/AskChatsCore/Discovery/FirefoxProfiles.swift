import Foundation
import GRDB

/// The profiles Firefox knows of, by the names it shows. Nothing inside a profile is read here.
struct FirefoxProfiles {
    struct Profile {
        var folder: URL
        var name: String
    }

    private static let origin = "https+++web.whatsapp.com"

    /// Names from the profile groups of newer versions replace the ones in `profiles.ini`.
    static func all(in firefox: URL) -> [Profile] {
        var found: [Profile] = []
        var position: [String: Int] = [:]
        for profile in listed(firefox) + grouped(firefox) where Folders.exists(profile.folder) {
            let key = profile.folder.standardizedFileURL.path
            if let index = position[key] {
                found[index].name = profile.name
            } else {
                position[key] = found.count
                found.append(profile)
            }
        }
        // A folder neither list mentions still counts when WhatsApp is in it.
        for folder in Folders.children(of: firefox.appendingPathComponent("Profiles"))
        where position[folder.standardizedFileURL.path] == nil && !whatsAppOrigins(in: folder).isEmpty {
            let name = folder.lastPathComponent.split(separator: ".", maxSplits: 1).last.map(String.init)
            found.append(Profile(folder: folder, name: name ?? folder.lastPathComponent))
        }
        return found
    }

    /// WhatsApp's storage folders, the one outside any container first. Containers add a `^…` suffix.
    static func whatsAppOrigins(in profile: URL) -> [URL] {
        Folders.children(of: profile.appendingPathComponent("storage/default"))
            .filter { $0.lastPathComponent == origin || $0.lastPathComponent.hasPrefix(origin + "^") }
    }

    private static func listed(_ firefox: URL) -> [Profile] {
        let file = firefox.appendingPathComponent("profiles.ini")
        guard let text = try? String(contentsOf: file, encoding: .utf8) else { return [] }
        var sections: [[String: String]] = []
        var isProfile = false
        for line in text.split(whereSeparator: \.isNewline).map({ $0.trimmingCharacters(in: .whitespaces) }) {
            if line.hasPrefix("[") {
                isProfile = line.hasPrefix("[Profile")
                if isProfile { sections.append([:]) }
            } else if isProfile, let equals = line.firstIndex(of: "=") {
                sections[sections.count - 1][String(line[..<equals])] = String(line[line.index(after: equals)...])
            }
        }
        return sections.compactMap { values in
            guard let path = values["Path"], let name = values["Name"] else { return nil }
            let folder = values["IsRelative"] == "0"
                ? URL(fileURLWithPath: path, isDirectory: true) : firefox.appendingPathComponent(path, isDirectory: true)
            return Profile(folder: folder, name: name)
        }
    }

    private static func grouped(_ firefox: URL) -> [Profile] {
        let groups = firefox.appendingPathComponent("Profile Groups")
        let files = (try? FileManager.default.contentsOfDirectory(at: groups, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "sqlite" }.sorted { $0.path < $1.path }.flatMap { file in
            var configuration = Configuration()
            configuration.readonly = true
            // A locked or unfamiliar database only means the older names are shown.
            let rows = try? DatabaseQueue(path: file.path, configuration: configuration).read {
                try Row.fetchAll($0, sql: "SELECT path, name FROM Profiles ORDER BY id")
            }
            return (rows ?? []).compactMap { row -> Profile? in
                guard let path = String.fromDatabaseValue(row["path"]),
                      let name = String.fromDatabaseValue(row["name"]) else { return nil }
                return Profile(folder: folder(path, in: firefox), name: name)
            }
        }
    }

    private static func folder(_ path: String, in firefox: URL) -> URL {
        if path.hasPrefix("/") { return URL(fileURLWithPath: path, isDirectory: true) }
        let direct = firefox.appendingPathComponent(path, isDirectory: true)
        return Folders.exists(direct) ? direct : firefox.appendingPathComponent("Profiles/\(path)", isDirectory: true)
    }
}
