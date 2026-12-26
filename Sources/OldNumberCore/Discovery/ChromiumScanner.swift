import Foundation

/// Finds WhatsApp Web in Chromium browsers. Reads the number and settings only, never chats.
public struct ChromiumScanner: SourceScanner {
    let environment: ScanEnvironment

    public init(environment: ScanEnvironment) { self.environment = environment }

    public func scan() async -> [DetectedSource] {
        var sources: [DetectedSource] = []
        for browser in ChromiumBrowser.known {
            sources += await scan(browser)
        }
        return sources
    }

    private func scan(_ browser: ChromiumBrowser) async -> [DetectedSource] {
        let dataFolder = environment.applicationSupport.appendingPathComponent(browser.dataFolder, isDirectory: true)
        let profiles = ChromiumProfile.withWhatsApp(in: dataFolder)
        guard !profiles.isEmpty else { return [] }
        // One lookup per browser: its tabs are shared by every profile.
        let isRunning = environment.isRunning(browser.bundleID)
        let lookup = isRunning ? await environment.tabs.whatsAppTabs(in: browser.app) : .unknown
        return profiles.map { profile in
            let account = profile.account
            return DetectedSource(
                id: "\(browser.bundleID)/\(profile.id)", kind: .chromiumBrowser, appName: browser.name,
                bundleID: browser.bundleID, profileID: profile.id, profileName: profile.name, account: account,
                readiness: Self.readiness(
                    browser, isRunning: isRunning, javascript: profile.allowsJavaScriptFromAppleEvents,
                    lookup: lookup, account: account),
                dataLocation: profile.folder)
        }
    }

    static func readiness(
        _ browser: ChromiumBrowser, isRunning: Bool, javascript: Bool, lookup: TabLookup, account: AccountID?
    ) -> Readiness {
        guard isRunning else { return .needsAppOpen }
        guard javascript else {
            return .needsSetting(
                "In \(browser.name), open a window of this profile and turn on "
                    + "\(browser.developerMenu) > Allow JavaScript from Apple Events, then scan again.")
        }
        switch lookup {
        case .denied: return .needsPermission(Guidance.automation(browser.name))
        // Not asked yet: macOS asks when the user starts the backup, which checks the tab then.
        case .unknown: return .ready
        case .tabs(let tabs):
            let couldBeHere = tabs.contains { account == nil || $0.number == nil || $0.number == account }
            return couldBeHere ? .ready : .needsWhatsAppTab
        }
    }
}

/// The wording of the steps only the user can take.
enum Guidance {
    static func automation(_ appName: String) -> String {
        "Open System Settings > Privacy & Security > Automation and allow OldNumber to control \(appName)."
    }
}
