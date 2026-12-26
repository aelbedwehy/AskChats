import Foundation

/// The parts of the Mac that connecting an agent touches, so that tests can give their own.
public struct AgentEnvironment: Sendable {
    public var home: URL
    /// The folders applications are installed in.
    public var applications: [URL]
    /// The skill inside the app's Resources, or `nil` when the app has none.
    public var skill: URL?
    /// The agent's command line, by name.
    public var find: @Sendable (String) -> URL?
    /// Runs a command and returns its exit status.
    public var run: @Sendable (URL, [String]) async throws -> Int32
    public var now: @Sendable () -> Date
    public var timeZone: TimeZone
    /// Where a copy goes when keeping it beside the settings could publish it.
    public var copies: URL

    public init(
        home: URL, applications: [URL], skill: URL?, find: @escaping @Sendable (String) -> URL?,
        run: @escaping @Sendable (URL, [String]) async throws -> Int32,
        now: @escaping @Sendable () -> Date = { Date() }, timeZone: TimeZone = .current, copies: URL? = nil
    ) {
        self.home = home; self.applications = applications; self.skill = skill
        self.find = find; self.run = run; self.now = now; self.timeZone = timeZone
        self.copies = copies ?? AppFolders(root: home.appendingPathComponent("Library/Application Support/AskChats")).copies
    }

    public static func live() -> AgentEnvironment {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return AgentEnvironment(
            home: home,
            applications: [URL(fileURLWithPath: "/Applications"), home.appendingPathComponent("Applications")],
            skill: Bundle.main.resourceURL?.appendingPathComponent("AgentSkill/askchats"),
            find: { findCommand($0, home: home) }, run: { try await runCommand($0, $1) })
    }

    func hasApplication(_ name: String) -> Bool {
        applications.contains { FileManager.default.fileExists(atPath: $0.appendingPathComponent("\(name).app").path) }
    }

    func hasFolder(_ path: String) -> Bool {
        FileManager.default.fileExists(atPath: home.appendingPathComponent(path).path)
    }

    /// An app started from Finder has a bare PATH, so the usual places are looked in.
    static func findCommand(_ name: String, home: URL) -> URL? {
        var folders = [".local/bin", ".claude/local", ".npm-global/bin", ".bun/bin", ".volta/bin"]
            .map { home.appendingPathComponent($0) }
        folders += ["/opt/homebrew/bin", "/usr/local/bin"].map { URL(fileURLWithPath: $0) }
        let node = home.appendingPathComponent(".nvm/versions/node")
        let versions = (try? FileManager.default.contentsOfDirectory(atPath: node.path)) ?? []
        folders += versions.sorted { $0.compare($1, options: .numeric) == .orderedDescending }
            .map { node.appendingPathComponent("\($0)/bin") }
        return folders.map { $0.appendingPathComponent(name) }
            .first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }

    private static func runCommand(_ command: URL, _ arguments: [String]) async throws -> Int32 {
        let process = Process()
        process.executableURL = command
        process.arguments = arguments
        var variables = ProcessInfo.processInfo.environment
        // Some of these are scripts that look for `node` beside themselves.
        variables["PATH"] = [command.deletingLastPathComponent().path, "/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin"]
            .joined(separator: ":")
        process.environment = variables
        process.standardInput = FileHandle.nullDevice
        // Their output could repeat settings that hold keys, so none of it is kept.
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        return try await withCheckedThrowingContinuation { continuation in
            process.terminationHandler = { continuation.resume(returning: $0.terminationStatus) }
            do {
                try process.run()
                // A command waiting for an answer nobody can give must not hang the button.
                DispatchQueue.global().asyncAfter(deadline: .now() + 30) { [weak process] in
                    if process?.isRunning == true { process?.terminate() }
                }
            } catch {
                process.terminationHandler = nil
                continuation.resume(throwing: error)
            }
        }
    }
}
