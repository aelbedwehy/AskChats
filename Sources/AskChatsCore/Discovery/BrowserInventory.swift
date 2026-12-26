import AppKit
import Foundation

public struct BrowserProfile: Identifiable, Hashable, Sendable {
    /// The folder's name, as in `DetectedSource.profileID`. Empty for Safari.
    public var id: String
    public var name: String
    public var hasWhatsApp: Bool
    public var account: AccountID?

    public init(id: String, name: String, hasWhatsApp: Bool, account: AccountID? = nil) {
        self.id = id; self.name = name; self.hasWhatsApp = hasWhatsApp; self.account = account
    }
}

public struct InstalledBrowser: Identifiable, Hashable, Sendable {
    public var name: String
    public var bundleID: String
    public var isRunning: Bool
    public var profiles: [BrowserProfile]
    public var id: String { bundleID }

    public init(name: String, bundleID: String, isRunning: Bool, profiles: [BrowserProfile]) {
        self.name = name; self.bundleID = bundleID; self.isRunning = isRunning; self.profiles = profiles
    }
}

/// Every browser on this Mac and all its profiles, with or without WhatsApp, so the user can choose
/// where to link a number. Reads names and numbers only, never chats.
public struct BrowserInventory: Sendable {
    static let firefoxEditions = [
        ("Firefox", "org.mozilla.firefox"),
        ("Firefox Developer Edition", "org.mozilla.firefoxdeveloperedition"),
        ("Firefox Nightly", "org.mozilla.nightly"),
    ]

    public static let installedCheck: @Sendable (String) -> Bool = { bundleID in
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) != nil
    }

    private let environment: ScanEnvironment
    private let isInstalled: @Sendable (String) -> Bool

    public init(
        environment: ScanEnvironment, isInstalled: @escaping @Sendable (String) -> Bool = BrowserInventory.installedCheck
    ) {
        self.environment = environment
        self.isInstalled = isInstalled
    }

    public func browsers() async -> [InstalledBrowser] {
        var found = ChromiumBrowser.known.filter { isInstalled($0.bundleID) }.map(chromium)
        if isInstalled(BrowserApp.safari.bundleID) { found.append(await safari()) }
        if let firefox = firefox() { found.append(firefox) }
        return found
    }

    private func chromium(_ browser: ChromiumBrowser) -> InstalledBrowser {
        let data = environment.applicationSupport.appendingPathComponent(browser.dataFolder, isDirectory: true)
        let profiles = ChromiumProfile.all(in: data).map { profile in
            BrowserProfile(
                id: profile.id, name: profile.name ?? profile.id, hasWhatsApp: profile.hasWhatsApp,
                account: profile.hasWhatsApp ? profile.account : nil)
        }
        return InstalledBrowser(
            name: browser.name, bundleID: browser.bundleID, isRunning: environment.isRunning(browser.bundleID),
            profiles: profiles)
    }

    /// Safari keeps its profiles and storage private, so only an open tab shows WhatsApp.
    private func safari() async -> InstalledBrowser {
        let safari = BrowserApp.safari
        let isRunning = environment.isRunning(safari.bundleID)
        var open: [WhatsAppTab] = []
        if isRunning, case .tabs(let tabs) = await environment.tabs.whatsAppTabs(in: safari) { open = tabs }
        let profile = BrowserProfile(
            id: "", name: safari.name, hasWhatsApp: !open.isEmpty, account: open.compactMap(\.number).first)
        return InstalledBrowser(name: safari.name, bundleID: safari.bundleID, isRunning: isRunning, profiles: [profile])
    }

    /// The editions share their profiles, so they are one entry.
    private func firefox() -> InstalledBrowser? {
        let installed = Self.firefoxEditions.filter { isInstalled($0.1) }
        guard let edition = installed.first(where: { environment.isRunning($0.1) }) ?? installed.first else { return nil }
        let folder = environment.applicationSupport.appendingPathComponent("Firefox", isDirectory: true)
        let profiles = FirefoxProfiles.all(in: folder).map { profile in
            let origins = FirefoxProfiles.whatsAppOrigins(in: profile.folder)
            return BrowserProfile(
                id: profile.folder.lastPathComponent, name: profile.name, hasWhatsApp: !origins.isEmpty,
                account: origins.lazy.compactMap { FirefoxStorage.account(inOrigin: $0) }.first)
        }
        return InstalledBrowser(
            name: edition.0, bundleID: edition.1, isRunning: environment.isRunning(edition.1), profiles: profiles)
    }
}
