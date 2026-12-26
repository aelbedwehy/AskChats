import Foundation

public enum ChromiumSetupError: Error, Equatable, LocalizedError {
    case profileNotFound(browser: String)
    case settingsUnreadable(browser: String)
    case stillRunning(browser: String)
    case notSaved(browser: String)

    public var errorDescription: String? {
        switch self {
        case .profileNotFound(let browser):
            "That \(browser) profile is not there any more. Scan again and choose a profile."
        case .settingsUnreadable(let browser):
            "\(browser)'s settings could not be read. Open \(browser) once, quit it, then press Set Up again."
        case .stillRunning(let browser):
            "\(browser) is still open. Quit it with Command-Q, then press Set Up again."
        case .notSaved(let browser):
            "\(browser)'s setting could not be saved. In \(browser), turn on "
                + "Allow JavaScript from Apple Events in the Developer menu yourself."
        }
    }
}

public struct ChromiumSetupResult: Sendable, Equatable {
    /// Profiles whose setting was changed. Empty when all of them already had it.
    public var changedProfiles: [String]
    /// The browser was quit and opened again.
    public var restarted: Bool

    public init(changedProfiles: [String], restarted: Bool) {
        self.changedProfiles = changedProfiles; self.restarted = restarted
    }
}

/// Turns "Allow JavaScript from Apple Events" on or off. A browser rewrites its settings while it runs
/// and ignores a scripted click on the menu, so the file is changed while the browser is closed.
/// Only ever called when the user asks; nothing that looks for WhatsApp calls it.
public struct ChromiumSetup: Sendable {
    static let copyPrefix = "Preferences.before-askchats-"
    private static let poll = Duration.milliseconds(250)

    private let applicationSupport: URL
    private let control: any BrowserControl
    private let quitLimit: Duration
    private let now: @Sendable () -> Date

    public init(
        applicationSupport: URL = .applicationSupportDirectory, control: any BrowserControl = SystemBrowserControl(),
        quitLimit: Duration = .seconds(30), now: @escaping @Sendable () -> Date = { .now }
    ) {
        self.applicationSupport = applicationSupport
        self.control = control
        self.quitLimit = quitLimit
        self.now = now
    }

    @discardableResult
    public func turnOn(_ browser: ChromiumBrowser, profiles: [String]) async throws -> ChromiumSetupResult {
        try await set(true, browser, profiles)
    }

    @discardableResult
    public func turnOff(_ browser: ChromiumBrowser, profiles: [String]) async throws -> ChromiumSetupResult {
        try await set(false, browser, profiles)
    }

    private func set(_ value: Bool, _ browser: ChromiumBrowser, _ profiles: [String]) async throws -> ChromiumSetupResult {
        let files = try preferences(browser, profiles)
        // Nothing to change means the browser is left alone.
        let pending = try files.filter { try changed(value, $0.file, browser) != nil }
        guard !pending.isEmpty else { return ChromiumSetupResult(changedProfiles: [], restarted: false) }

        let wasRunning = await control.isRunning(browser.bundleID)
        do {
            if wasRunning { try await quit(browser) }
            for item in pending {
                guard await !control.isRunning(browser.bundleID) else {
                    throw ChromiumSetupError.stillRunning(browser: browser.name)
                }
                try write(value, to: item.file, browser)
            }
        } catch {
            if wasRunning, await !control.isRunning(browser.bundleID) { try? await control.reopen(browser.bundleID) }
            throw error
        }
        var restarted = false
        // The setting is saved; a browser that does not come back is not a failed setup.
        if wasRunning { restarted = (try? await control.reopen(browser.bundleID)) != nil }
        return ChromiumSetupResult(changedProfiles: pending.map(\.profile), restarted: restarted)
    }

    private func preferences(_ browser: ChromiumBrowser, _ profiles: [String]) throws -> [(profile: String, file: URL)] {
        let data = applicationSupport.appendingPathComponent(browser.dataFolder, isDirectory: true)
        let known = ChromiumProfile.all(in: data)
        return try profiles.map { id in
            guard let profile = known.first(where: { $0.id == id }) else {
                throw ChromiumSetupError.profileNotFound(browser: browser.name)
            }
            return (id, profile.folder.appendingPathComponent("Preferences"))
        }
    }

    private func quit(_ browser: ChromiumBrowser) async throws {
        await control.askToQuit(browser.bundleID)
        var waited = Duration.zero
        while await control.isRunning(browser.bundleID) {
            guard waited < quitLimit else { throw ChromiumSetupError.stillRunning(browser: browser.name) }
            try await control.pause(Self.poll)
            waited += Self.poll
        }
    }

    /// The file's contents now and as they should be, read fresh; `nil` when it needs no change.
    private func changed(_ value: Bool, _ file: URL, _ browser: ChromiumBrowser) throws -> (old: Data, new: Data)? {
        do {
            guard SafePaths.itemType(file) == .typeRegular else { throw PreferencesJSON.Malformed() }
            let old = try Data(contentsOf: file)
            return try PreferencesJSON.setting(value, in: old).map { (old, $0) }
        } catch {
            throw ChromiumSetupError.settingsUnreadable(browser: browser.name)
        }
    }

    private func write(_ value: Bool, to file: URL, _ browser: ChromiumBrowser) throws {
        guard let contents = try changed(value, file, browser) else { return }
        do {
            let permissions = try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions]
            let mode = (permissions as? NSNumber)?.intValue ?? 0o600
            let folder = file.deletingLastPathComponent()
            try keepCopy(contents.old, in: folder, mode: mode)
            let temporary = folder.appendingPathComponent(".Preferences.askchats-\(UUID().uuidString)")
            defer { try? FileManager.default.removeItem(at: temporary) }
            try create(temporary, contents.new, mode: mode)
            guard rename(temporary.path, file.path) == 0 else { throw ChromiumSetupError.notSaved(browser: browser.name) }
            let saved = try Data(contentsOf: file)
            guard saved == contents.new, try PreferencesJSON.flag(in: saved) == value else {
                throw ChromiumSetupError.notSaved(browser: browser.name)
            }
        } catch {
            throw ChromiumSetupError.notSaved(browser: browser.name)
        }
    }

    /// One dated copy of the file as it was; the copy from an earlier change is replaced.
    private func keepCopy(_ data: Data, in folder: URL, mode: Int) throws {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let name = Self.copyPrefix + formatter.string(from: now())
        let older = try FileManager.default.contentsOfDirectory(atPath: folder.path)
            .filter { $0.hasPrefix(Self.copyPrefix) && $0 != name }
        try create(folder.appendingPathComponent(name), data, mode: mode)
        for old in older { try? FileManager.default.removeItem(at: folder.appendingPathComponent(old)) }
    }

    private func create(_ file: URL, _ data: Data, mode: Int) throws {
        try data.write(to: file, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: mode], ofItemAtPath: file.path)
    }
}
