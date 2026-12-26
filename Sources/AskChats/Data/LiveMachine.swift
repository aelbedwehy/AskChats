import AppKit
import AskChatsCore

/// The real Mac. Nothing here runs in the demo or in tests.
extension Machine {
    static func live() -> Machine {
        Machine(
            browsers: { await BrowserInventory(environment: .live()).browsers() },
            allowsAppleEvents: { LiveBrowsers.allowsAppleEvents(bundleID: $0, profileID: $1) },
            setAppleEvents: { on, bundleID, profiles in
                guard let browser = ChromiumBrowser.known.first(where: { $0.bundleID == bundleID }) else {
                    throw ChromiumSetupError.profileNotFound(browser: bundleID)
                }
                return on
                    ? try await ChromiumSetup().turnOn(browser, profiles: profiles)
                    : try await ChromiumSetup().turnOff(browser, profiles: profiles)
            },
            firefox: {
                let status = await FirefoxSetup().status()
                return FirefoxState(helperInstalled: status.isInstalled, connected: status.isConnected)
            },
            installFirefoxHelper: { try FirefoxSetup().install() },
            removeFirefoxHelper: { try FirefoxSetup().remove() },
            refreshFirefoxHelper: {
                let setup = FirefoxSetup()
                // macOS runs a downloaded copy from a passing folder until it is moved; Firefox must not keep that.
                guard !Bundle.main.bundlePath.contains("/AppTranslocation/") else { return }
                // A file that points at the app's old place counts as not installed, so its presence is what matters.
                guard FileManager.default.fileExists(atPath: setup.manifest.path) else { return }
                // A copy that cannot install its helper says so when the user presses Set Up.
                try? setup.install()
            },
            openFirefoxAddOn: { try await LiveBrowsers.openFirefoxAddOn(profileFolder: $0) },
            openWhatsApp: { try await LiveBrowsers.openWhatsApp($0) },
            openFullDiskAccess: {
                let pane = "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles"
                guard let url = URL(string: pane) else { return }
                _ = await MainActor.run { NSWorkspace.shared.open(url) }
            },
            allowControl: { _ = await AutomationPermission.request(bundleID: $0) },
            pause: { try await Task.sleep(for: $0) }
        )
    }
}

enum FirefoxAddOnError: Error, LocalizedError {
    case noFirefox

    var errorDescription: String? { Strings.Setup.noFirefox }
}

/// Finds no tabs, so that opening WhatsApp to link a number always opens it in the chosen profile.
private struct NoTabLookup: WhatsAppTabLookup {
    func whatsAppTabs(in browser: BrowserApp) async -> TabLookup { .unknown }
}

private enum LiveBrowsers {
    static let firefoxEditions = ["org.mozilla.firefox", "org.mozilla.firefoxdeveloperedition", "org.mozilla.nightly"]

    static func allowsAppleEvents(bundleID: String, profileID: String) -> Bool {
        guard let browser = ChromiumBrowser.known.first(where: { $0.bundleID == bundleID }) else { return false }
        let data = URL.applicationSupportDirectory.appendingPathComponent(browser.dataFolder, isDirectory: true)
        // Opera keeps its first profile in the data folder itself and further ones under `_side_profiles`.
        let folders = [
            data.appendingPathComponent(profileID),
            data.appendingPathComponent("_side_profiles/\(profileID)"),
        ] + (profileID == "Default" ? [data] : [])
        for folder in folders {
            guard let text = try? Data(contentsOf: folder.appendingPathComponent("Preferences")),
                  let json = (try? JSONSerialization.jsonObject(with: text)) as? [String: Any] else { continue }
            return (json["browser"] as? [String: Any])?["allow_javascript_apple_events"] as? Bool ?? false
        }
        return false
    }

    static func openFirefoxAddOn(profileFolder: URL?) async throws -> Bool {
        guard let addOn = Bundle.main.url(forResource: "askchats-firefox", withExtension: "xpi") else { return false }
        let running = ScanEnvironment.runningApplicationCheck
        let installed = firefoxEditions.filter {
            NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) != nil
        }
        guard let edition = installed.first(where: running) ?? installed.first,
              let application = NSWorkspace.shared.urlForApplication(withBundleIdentifier: edition)
        else { throw FirefoxAddOnError.noFirefox }
        // Only an existing folder is passed: Firefox would make a new, empty profile for any other.
        if let profileFolder, FileManager.default.fileExists(atPath: profileFolder.path) {
            // The add-on belongs in the profile that holds WhatsApp.
            try await SystemProcessLauncher().run(
                URL(fileURLWithPath: "/usr/bin/open"),
                arguments: ["-n", "-b", edition, "--args", "--profile", profileFolder.path, addOn.path])
        } else {
            _ = try await NSWorkspace.shared.open(
                [addOn], withApplicationAt: application, configuration: NSWorkspace.OpenConfiguration())
        }
        return true
    }

    /// Opens the page, then brings the browser forward: the user has to scan a code in it.
    static func openWhatsApp(_ source: DetectedSource) async throws {
        try await SourceOpener(tabs: NoTabLookup()).open(source)
        try await Task.sleep(for: .seconds(1))
        _ = await MainActor.run {
            NSRunningApplication.runningApplications(withBundleIdentifier: source.bundleID).first?.activate()
        }
    }
}
