import Foundation

/// Finds WhatsApp Web in Firefox, and in Electron wrappers, which AskChats cannot back up yet.
public struct EmbeddedWhatsAppScanner: SourceScanner {
    let environment: ScanEnvironment
    let firefox: FirefoxBridge

    let helperInstalled: @Sendable () -> Bool

    public init(
        environment: ScanEnvironment, firefox: FirefoxBridge = .shared,
        helperInstalled: (@Sendable () -> Bool)? = nil
    ) {
        self.environment = environment
        self.firefox = firefox
        let home = environment.home
        self.helperInstalled = helperInstalled ?? { FirefoxSetup(home: home).isInstalled }
    }

    public func scan() async -> [DetectedSource] { await electron() + firefoxSources() }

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
            readiness: .notSupportedYet("AskChats cannot sync WhatsApp inside \(name) yet. "
                + "Link this number to a supported browser to sync it."),
            dataLocation: partition)
    }

    /// Profiles come from the disk; what is open right now comes from the extension, matched by number.
    private func firefoxSources() async -> [DetectedSource] {
        let isRunning = FirefoxApp.isRunning(environment.isRunning)
        let isConnected = await firefox.isConnected
        var open: [AccountID] = []
        if isConnected {
            for number in await firefox.tabs().compactMap(\.number) where !open.contains(number) { open.append(number) }
        }
        // Just after a launch the add-on has not called in yet; one that did before will by itself.
        let isExpected = firefox.hasConnectedBefore && helperInstalled()
        func readiness(_ account: AccountID?) -> Readiness {
            // A connected extension proves Firefox is running, whatever edition it is.
            if isConnected { return account.map(open.contains) == true ? .ready : .needsWhatsAppTab }
            guard isRunning else { return .needsAppOpen }
            return isExpected ? .needsConnection : .needsSetting(FirefoxSetup.extensionSteps)
        }

        let stored = storedOrigins()
        let unlisted = open.filter { number in !stored.contains { $0.account == number } }
        // An unreadable profile is most likely one of the numbers that only the extension can name.
        let profiles = stored.filter { $0.account != nil || unlisted.isEmpty }.map { found in
            source(
                id: found.folder + found.container, profile: found.folder, account: found.account,
                readiness: readiness(found.account), dataLocation: found.origin)
        }
        return profiles + unlisted.map { number in
            source(id: number.rawValue, profile: nil, account: number, readiness: .ready, dataLocation: nil)
        }
    }

    private struct Origin {
        var folder: String
        var container: String
        var origin: URL
        var account: AccountID?
    }

    private func storedOrigins() -> [Origin] {
        let profiles = environment.applicationSupport.appendingPathComponent("Firefox/Profiles")
        return Folders.children(of: profiles).flatMap { profile in
            Folders.children(of: profile.appendingPathComponent("storage/default"))
                .filter { isWhatsAppOrigin($0.lastPathComponent) }
                .map { origin in
                    Origin(
                        folder: profile.lastPathComponent,
                        container: origin.lastPathComponent.split(separator: "^").dropFirst().first
                            .map { "^\($0)" } ?? "",
                        origin: origin, account: FirefoxStorage.account(inOrigin: origin))
                }
        }
    }

    /// Container tabs add a `^…` suffix to the origin folder.
    private func isWhatsAppOrigin(_ name: String) -> Bool {
        let origin = "https+++web.whatsapp.com"
        return name == origin || name.hasPrefix(origin + "^")
    }

    private func source(
        id: String, profile: String?, account: AccountID?, readiness: Readiness, dataLocation: URL?
    ) -> DetectedSource {
        DetectedSource(
            id: "org.mozilla.firefox/\(id)", kind: .firefox, appName: "Firefox", bundleID: "org.mozilla.firefox",
            profileID: profile, profileName: profile?.split(separator: ".", maxSplits: 1).last.map(String.init),
            account: account, readiness: readiness, dataLocation: dataLocation)
    }
}
