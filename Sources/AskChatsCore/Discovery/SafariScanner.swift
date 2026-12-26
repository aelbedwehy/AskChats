import Foundation

/// Safari does not expose its storage, so WhatsApp is only found in a tab that is open right now.
///
/// Unlike Chromium, the number is unknown until macOS lets AskChats control Safari. While it has not,
/// a running Safari is listed with `needsPermission`; see `AutomationPermission.request`.
public struct SafariScanner: SourceScanner {
    let environment: ScanEnvironment

    public init(environment: ScanEnvironment) { self.environment = environment }

    public func scan() async -> [DetectedSource] {
        let safari = BrowserApp.safari
        guard environment.isRunning(safari.bundleID) else { return remembered(.needsAppOpen) }
        switch await environment.tabs.whatsAppTabs(in: safari) {
        case .denied:
            return [source(account: nil, readiness: .needsPermission(Guidance.automation(safari.name)))]
        case .unknown:
            return [source(account: nil, readiness: .needsPermission(
                "macOS has not yet allowed AskChats to control Safari, so it cannot see whether WhatsApp is open. "
                    + Guidance.automation(safari.name)))]
        case .tabs(let tabs):
            var numbers: [AccountID] = []
            for number in tabs.compactMap(\.number) where !numbers.contains(number) { numbers.append(number) }
            if !numbers.isEmpty { return numbers.map { source(account: $0, readiness: .ready) } }
            guard !tabs.isEmpty else { return remembered(.needsWhatsAppTab) }
            let steps = Self.settingSteps + " If it is already on, sign in to WhatsApp Web in that tab."
            return [source(account: nil, readiness: .needsSetting(steps))]
        }
    }

    /// Without an open tab only the archive knows which numbers Safari holds, so a sync can open it.
    private func remembered(_ readiness: Readiness) -> [DetectedSource] {
        environment.safariNumbers().map { source(account: $0, readiness: readiness) }
    }

    static let settingSteps = "In Safari, turn on Settings > Advanced > Show features for web developers, "
        + "then Settings > Developer > Allow JavaScript from Apple Events, and scan again."

    private func source(account: AccountID?, readiness: Readiness) -> DetectedSource {
        let safari = BrowserApp.safari
        let suffix = account.map { "/\($0.rawValue)" } ?? ""
        return DetectedSource(
            id: safari.bundleID + suffix, kind: .safari, appName: safari.name, bundleID: safari.bundleID,
            account: account, readiness: readiness)
    }
}

extension SafariScanner {
    /// The numbers whose last successful sync read Safari. An unreadable archive means none are known.
    public static func numbers(lastReadFromSafariIn store: ArchiveStore) -> [AccountID] {
        ((try? store.accounts()) ?? []).map(\.id).filter { account in
            // Failed attempts are passed over: they do not move a number elsewhere.
            let runs = (try? store.runs(account: account, limit: 1_000)) ?? []
            return runs.first { $0.error == nil }?.sourceID.hasPrefix(BrowserApp.safari.bundleID) == true
        }
    }
}
