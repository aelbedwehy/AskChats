import Foundation

public enum OpenOutcome: Sendable, Equatable {
    case alreadyOpen, opened
    /// Nothing was opened, because a tab whose number cannot be read is showing. It may be the wanted one.
    case unreadableTab
}

public protocol WhatsAppOpening: Sendable {
    /// Whether the app that holds this WhatsApp is running.
    func isRunning(_ source: DetectedSource) async -> Bool
    /// Opens WhatsApp behind the user's other windows, unless it is open already.
    @discardableResult
    func open(_ source: DetectedSource) async throws -> OpenOutcome
    /// Opens the source's own profile although an unreadable tab is showing elsewhere.
    @discardableResult
    func openAnyway(_ source: DetectedSource) async throws -> OpenOutcome
}

extension WhatsAppOpening {
    @discardableResult
    public func openAnyway(_ source: DetectedSource) async throws -> OpenOutcome { try await open(source) }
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
            // Safari cannot be told which profile to use, so any tab that may be this one is left alone.
            if await showing(source) != .nothing { return .alreadyOpen }
            try await launcher.open(background + [Self.address])
        case .chromiumBrowser:
            switch await showing(source) {
            case .wanted: return .alreadyOpen
            case .unreadable:
                return (try? chromiumProfile(source))?.isEmpty == false ? .unreadableTab : .alreadyOpen
            case .nothing: break
            }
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

    @discardableResult
    public func openAnyway(_ source: DetectedSource) async throws -> OpenOutcome {
        guard source.kind == .chromiumBrowser else { return try await open(source) }
        try await launcher.open(
            ["-g", "-n", "-b", source.bundleID, "--args"] + (try chromiumProfile(source)) + [Self.address])
        return .opened
    }

    private enum Showing { case wanted, unreadable, nothing }

    /// A tab whose number cannot be read may be this one; a second tab would make WhatsApp ask the user
    /// which window to use.
    private func showing(_ source: DetectedSource) async -> Showing {
        guard running(source.bundleID), let browser = BrowserApp.known(bundleID: source.bundleID),
              case .tabs(let found) = await tabs.whatsAppTabs(in: browser) else { return .nothing }
        if found.contains(where: { source.account == nil || $0.number == source.account }) { return .wanted }
        return found.contains { $0.number == nil } ? .unreadable : .nothing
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
