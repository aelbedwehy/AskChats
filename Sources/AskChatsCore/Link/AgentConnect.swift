import Foundation

/// Gives an AI agent on this Mac the AskChats tools. Only ever called from the user's click in the app.
///
/// The agent's own command line is used where it has one, so that its settings stay in its own hands;
/// otherwise its JSON file is edited, keeping everything else and keeping a dated copy of the old file.
public struct AgentApp: Identifiable, Sendable {
    public enum Kind: String, Sendable, CaseIterable {
        case claudeCode, codex, cursor, claudeDesktop

        public var name: String {
            switch self {
            case .claudeCode: "Claude Code"
            case .codex: "Codex"
            case .cursor: "Cursor"
            case .claudeDesktop: "Claude Desktop"
            }
        }
    }

    /// The name the server has in every agent's settings.
    static let serverName = "askchats"

    public let kind: Kind
    let environment: AgentEnvironment

    public var id: Kind { kind }
    public var name: String { kind.name }

    public init(_ kind: Kind, environment: AgentEnvironment = .live()) {
        self.kind = kind
        self.environment = environment
    }

    public static func all(environment: AgentEnvironment = .live()) -> [AgentApp] {
        Kind.allCases.map { AgentApp($0, environment: environment) }
    }

    public var isInstalled: Bool {
        switch kind {
        case .claudeCode, .codex: command != nil
        case .cursor: environment.hasApplication("Cursor") || environment.hasFolder(".cursor")
        case .claudeDesktop: environment.hasApplication("Claude") || environment.hasFolder("Library/Application Support/Claude")
        }
    }

    public var isConnected: Bool { (try? entry()) != nil }

    /// Returns what the user should be told, such as a skill that was left as it was.
    @discardableResult
    public func connect(tool: URL) async throws -> [String] {
        // A copy run from a disk image or a quarantined download has a path that will not last.
        guard !tool.path.hasPrefix("/Volumes/"), !tool.path.contains("/AppTranslocation/") else {
            throw AgentConnectError.temporaryPlace
        }
        guard isInstalled else { throw AgentConnectError.notInstalled(name) }
        let existing = try entry()
        if let existing, !existing.isOurs { throw AgentConnectError.nameTaken(name) }
        if existing?.command != tool.path {
            if let configFile {
                try settings(configFile).setServer(Self.serverName, ["command": tool.path, "args": ["mcp"]])
            } else {
                // Their `add` refuses a name in use, so an entry for an older copy goes first.
                if existing != nil { try await run(removeArguments, tool: tool) }
                try await run(addArguments(tool), tool: tool)
            }
        }
        return installSkill()
    }

    public func disconnect() async throws {
        if let existing = try entry() {
            guard existing.isOurs else { throw AgentConnectError.nameTaken(name) }
            if let configFile {
                try settings(configFile).setServer(Self.serverName, nil)
            } else {
                try await run(removeArguments, tool: URL(fileURLWithPath: existing.command))
            }
        }
        removeSkill()
    }

    // MARK: What is configured

    struct Entry: Equatable {
        var command: String
        /// Someone else's server of the same name is left alone.
        var isOurs: Bool { URL(fileURLWithPath: command).lastPathComponent == AgentApp.serverName }
    }

    var configFile: URL? {
        switch kind {
        case .claudeCode, .codex: nil
        case .cursor: environment.home.appendingPathComponent(".cursor/mcp.json")
        case .claudeDesktop: environment.home.appendingPathComponent("Library/Application Support/Claude/claude_desktop_config.json")
        }
    }

    private func settings(_ file: URL) -> AgentJSONConfig {
        AgentJSONConfig(url: file, date: environment.now(), timeZone: environment.timeZone, copies: environment.copies)
    }

    func entry() throws -> Entry? {
        switch kind {
        case .claudeCode:
            // The command line writes user servers here; reading it starts nothing.
            return try AgentJSONConfig.server(Self.serverName, in: environment.home.appendingPathComponent(".claude.json"))
        case .codex:
            let file = environment.home.appendingPathComponent(".codex/config.toml")
            return (try? String(contentsOf: file, encoding: .utf8)).flatMap(Self.codexEntry)
        case .cursor, .claudeDesktop:
            return try configFile.flatMap { try AgentJSONConfig.server(Self.serverName, in: $0) }
        }
    }

    /// The `command` of the `[mcp_servers.askchats]` table.
    static func codexEntry(_ toml: String) -> Entry? {
        var inside = false, found = false, command = ""
        for line in toml.split(whereSeparator: \.isNewline) {
            let text = line.trimmingCharacters(in: .whitespaces)
            if text.hasPrefix("[") {
                inside = text == "[mcp_servers.\(serverName)]" || text == "[mcp_servers.\"\(serverName)\"]"
                found = found || inside
            } else if inside, let equals = text.firstIndex(of: "="),
                      text[..<equals].trimmingCharacters(in: .whitespaces) == "command" {
                command = text[text.index(after: equals)...].trimmingCharacters(in: .whitespaces)
                    .trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
            }
        }
        return found ? Entry(command: command) : nil
    }

    // MARK: Their command line

    var command: URL? {
        switch kind {
        case .claudeCode: environment.find("claude")
        case .codex: environment.find("codex")
        case .cursor, .claudeDesktop: nil
        }
    }

    func addArguments(_ tool: URL) -> [String] {
        let scope = kind == .claudeCode ? ["--scope", "user"] : []
        return ["mcp", "add"] + scope + [Self.serverName, "--", tool.path, "mcp"]
    }

    var removeArguments: [String] {
        ["mcp", "remove"] + (kind == .claudeCode ? ["--scope", "user"] : []) + [Self.serverName]
    }

    private func run(_ arguments: [String], tool: URL) async throws {
        guard let command else { throw AgentConnectError.notInstalled(name) }
        let status = try? await environment.run(command, arguments)
        guard status == 0 else {
            let line = ([command.lastPathComponent] + addArguments(tool)).map(Self.quoted).joined(separator: " ")
            throw AgentConnectError.commandFailed(name, line)
        }
    }

    private static func quoted(_ word: String) -> String {
        word.contains(" ") || word.contains("'") ? "'" + word.replacingOccurrences(of: "'", with: "'\\''") + "'" : word
    }
}

public enum AgentConnectError: Error, Equatable, LocalizedError {
    case notInstalled(String)
    case temporaryPlace
    case nameTaken(String)
    case commandFailed(String, String)
    case unreadableConfig(String)

    public var errorDescription: String? {
        switch self {
        case .notInstalled(let name): "\(name) was not found on this Mac. Install it, then try again."
        case .temporaryPlace: "Move AskChats to the Applications folder, open it from there, then connect again."
        case .nameTaken(let name):
            "\(name) already has another server called \(AgentApp.serverName). Remove it there, then try again."
        case .commandFailed(let name, let line): "\(name) did not accept the change. Run this in Terminal: \(line)"
        case .unreadableConfig(let file): "\(file) could not be read as settings, so it was left as it is. Fix or move it, then try again."
        }
    }
}
