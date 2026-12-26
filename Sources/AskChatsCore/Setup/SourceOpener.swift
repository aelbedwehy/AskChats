import Foundation

public enum OpenOutcome: Sendable, Equatable { case alreadyOpen, opened }

public protocol WhatsAppOpening: Sendable {
    /// Whether the app that holds this WhatsApp is running.
    func isRunning(_ source: DetectedSource) async -> Bool
    /// Opens WhatsApp behind the user's other windows, unless it is open already.
    @discardableResult
    func open(_ source: DetectedSource) async throws -> OpenOutcome
}

/// Opens WhatsApp in the browser and profile, or the app, where it was found.
public struct SourceOpener: WhatsAppOpening {
    static let address = BrowserScripts.tabAddressPrefix

    private let launcher: any ProcessLauncher
    private let running: @Sendable (String) -> Bool
    private let tabs: any WhatsAppTabLookup
    private let hasOpenTab: @Sendable (DetectedSource) async -> Bool
    private let applicationSupport: URL

    /// `hasOpenTab` answers for browsers that `tabs` cannot look into, such as Firefox.
    public init(
        launcher: any ProcessLauncher = SystemProcessLauncher(),
        isRunning: @escaping @Sendable (String) -> Bool = ScanEnvironment.runningApplicationCheck,
        tabs: any WhatsAppTabLookup = WebTabLookup(),
        hasOpenTab: @escaping @Sendable (DetectedSource) async -> Bool = { _ in false },
        applicationSupport: URL = .applicationSupportDirectory
    ) {
        self.launcher = launcher
        running = isRunning
        self.tabs = tabs
        self.hasOpenTab = hasOpenTab
        self.applicationSupport = applicationSupport
    }

    public func isRunning(_ source: DetectedSource) async -> Bool { running(bundleID(of: source)) }

    /// Firefox sources name the ordinary edition; another one may be the one in use.
    private func bundleID(of source: DetectedSource) -> String {
        guard source.kind == .firefox, !running(source.bundleID) else { return source.bundleID }
        return BrowserInventory.firefoxEditions.map(\.1).first(where: running) ?? source.bundleID
    }

    @discardableResult
    public func open(_ source: DetectedSource) async throws -> OpenOutcome {
        if await hasOpenTab(source) { return .alreadyOpen }
        let application = bundleID(of: source)
        let background = ["-g", "-b", application]
        // A second instance hands its arguments to the running browser, which otherwise never sees them.
        let forwarded = ["-g", "-n", "-b", application, "--args"]
        switch source.kind {
        case .whatsAppMacApp:
            if running(source.bundleID) { return .alreadyOpen }
            try await launcher.open(background)
        case .safari:
            if await isShowing(source) { return .alreadyOpen }
            try await launcher.open(background + [Self.address])
        case .chromiumBrowser:
            if await isShowing(source) { return .alreadyOpen }
            try await launcher.open(forwarded + (try chromiumProfile(source)) + [Self.address])
        case .firefox:
            if let profile = firefoxProfile(source) {
                try await launcher.open(forwarded + ["--profile", profile.path, Self.address])
            } else {
                try await launcher.open(background + [Self.address])
            }
        case .otherApp:
            throw SourceError.notReady(.notSupportedYet("AskChats cannot open WhatsApp inside \(source.appName)."))
        }
        return .opened
    }

    /// A tab whose number cannot be read may be this one; a second tab would make WhatsApp ask the user
    /// which window to use.
    private func isShowing(_ source: DetectedSource) async -> Bool {
        guard running(source.bundleID), let browser = BrowserApp.known(bundleID: source.bundleID),
              case .tabs(let found) = await tabs.whatsAppTabs(in: browser) else { return false }
        return found.contains { source.account == nil || $0.number == nil || $0.number == source.account }
    }

    private func chromiumProfile(_ source: DetectedSource) throws -> [String] {
        guard let id = source.profileID else { return [] }
        guard let folder = source.dataLocation else { return ["--profile-directory=\(id)"] }
        // Opera's side profiles cannot be chosen from the command line.
        if folder.deletingLastPathComponent().lastPathComponent == "_side_profiles" {
            throw SourceError.notReady(.needsWhatsAppTab)
        }
        // Opera keeps its first profile in the data folder itself, and has no name to pass for it.
        return folder.lastPathComponent == id ? ["--profile-directory=\(id)"] : []
    }

    private func firefoxProfile(_ source: DetectedSource) -> URL? {
        if let path = source.dataLocation?.path, let storage = path.range(of: "/storage/", options: .backwards) {
            return URL(fileURLWithPath: String(path[..<storage.lowerBound]), isDirectory: true)
        }
        guard let id = source.profileID else { return nil }
        let folder = applicationSupport.appendingPathComponent("Firefox/Profiles/\(id)", isDirectory: true)
        return Folders.exists(folder) ? folder : nil
    }
}
