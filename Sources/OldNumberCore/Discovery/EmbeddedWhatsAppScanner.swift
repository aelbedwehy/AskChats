import Foundation

/// Finds WhatsApp Web in places OldNumber cannot back up yet: Electron wrappers and Firefox.
public struct EmbeddedWhatsAppScanner: SourceScanner {
    let environment: ScanEnvironment

    public init(environment: ScanEnvironment) { self.environment = environment }

    public func scan() async -> [DetectedSource] { electron() + firefox() }

    private func electron() -> [DetectedSource] {
        let support = environment.applicationSupport
        let browserFolders = Set(ChromiumBrowser.known.compactMap { $0.dataFolder.split(separator: "/").first.map(String.init) })
        return Folders.children(of: support)
            .filter { !browserFolders.contains($0.lastPathComponent) }
            .flatMap { app in
                Folders.children(of: app.appendingPathComponent("Partitions"))
                    .filter { Folders.exists($0.appendingPathComponent(ChromiumProfile.whatsAppDatabase)) }
                    .map { partition in source(app: app, partition: partition) }
            }
    }

    private func source(app: URL, partition: URL) -> DetectedSource {
        let name = app.lastPathComponent, profile = partition.lastPathComponent
        return DetectedSource(
            id: "app/\(name)/\(profile)", kind: .otherApp, appName: name, bundleID: "", profileID: profile,
            account: WhatsAppLocalStorage.account(inLevelDB: partition.appendingPathComponent("Local Storage/leveldb")),
            readiness: .notSupportedYet("OldNumber cannot back up WhatsApp inside \(name) yet. "
                + "Link this number to a supported browser to back it up."),
            dataLocation: partition)
    }

    private func firefox() -> [DetectedSource] {
        let profiles = environment.applicationSupport.appendingPathComponent("Firefox/Profiles")
        return Folders.children(of: profiles).flatMap { profile in
            Folders.children(of: profile.appendingPathComponent("storage/default"))
                .filter { isWhatsAppOrigin($0.lastPathComponent) }
                .map { origin in source(profile: profile, origin: origin) }
        }
    }

    /// Container tabs add a `^…` suffix to the origin folder.
    private func isWhatsAppOrigin(_ name: String) -> Bool {
        let origin = "https+++web.whatsapp.com"
        return name == origin || name.hasPrefix(origin + "^")
    }

    private func source(profile: URL, origin: URL) -> DetectedSource {
        let folder = profile.lastPathComponent
        let container = origin.lastPathComponent.split(separator: "^").dropFirst().first.map { "^\($0)" } ?? ""
        return DetectedSource(
            id: "org.mozilla.firefox/\(folder)\(container)", kind: .firefox, appName: "Firefox",
            bundleID: "org.mozilla.firefox", profileID: folder,
            profileName: folder.split(separator: ".", maxSplits: 1).last.map(String.init),
            account: FirefoxStorage.account(inOrigin: origin),
            readiness: .notSupportedYet("OldNumber cannot back up WhatsApp in Firefox yet. "
                + "Link this number to a supported browser to back it up."),
            dataLocation: origin)
    }
}
