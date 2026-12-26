import AskChatsCore
import Foundation

/// Everything the commands take from the Mac, so that tests can give their own.
public struct ToolContext: Sendable {
    public var folders: AppFolders
    /// Where exported files go.
    public var exports: URL
    public var launcher: any AppLaunching
    public var now: @Sendable () -> Date
    public var timeZone: TimeZone
    public var version: String
    /// How long a started app may take to listen.
    public var launchWait: Duration
    /// How often a running sync is asked about.
    public var pollEvery: Duration

    public init(
        folders: AppFolders, exports: URL, launcher: any AppLaunching,
        now: @escaping @Sendable () -> Date = { Date() }, timeZone: TimeZone = .current, version: String = "dev",
        launchWait: Duration = .seconds(20), pollEvery: Duration = .seconds(1)
    ) {
        self.folders = folders; self.exports = exports; self.launcher = launcher; self.now = now
        self.timeZone = timeZone; self.version = version; self.launchWait = launchWait; self.pollEvery = pollEvery
    }

    public static func live() throws -> ToolContext {
        ToolContext(
            folders: try AppFolders.live(), exports: URL.downloadsDirectory.appendingPathComponent("AskChats", isDirectory: true),
            launcher: AppLauncher(), version: bundleVersion(Bundle.main.executableURL) ?? "dev")
    }

    /// The app's version, read from the bundle the command sits in.
    static func bundleVersion(_ executable: URL?) -> String? {
        guard let app = AppLauncher.bundle(containing: executable),
              let data = try? Data(contentsOf: app.appendingPathComponent("Contents/Info.plist")),
              let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else { return nil }
        return info["CFBundleShortVersionString"] as? String
    }

    /// Asking a question must not create an archive.
    var hasArchive: Bool { FileManager.default.fileExists(atPath: folders.database.path) }

    func openStore() throws -> ArchiveStore {
        guard hasArchive else { throw ToolError.noArchive }
        return try ArchiveStore(url: folders.database)
    }

    var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    /// Local time with its offset, such as `2026-12-26T14:05:00+02:00`.
    func stamp(_ date: Date) -> String {
        let style = Date.ISO8601FormatStyle(timeZone: timeZone)
            .year().month().day().dateTimeSeparator(.standard).time(includingFractionalSeconds: false)
            .timeZone(separator: .colon)
        return date.formatted(style)
    }
}
