import Foundation
import Testing
@testable import AskChatsCore

/// A temporary home with agents' command lines that only write what the real ones would.
private final class AgentConnectHome: @unchecked Sendable {
    let folder: TempFolder
    let tool = URL(fileURLWithPath: "/Applications/AskChats.app/Contents/Helpers/askchats")
    private let lock = NSLock()
    private var commands: [[String]] = []
    var status: Int32 = 0
    var installedCommands: Set<String> = ["claude", "codex"]

    init() throws {
        folder = try TempFolder()
        try folder.file("res/askchats/SKILL.md", Data("version one".utf8))
    }

    var ran: [[String]] { lock.withLock { commands } }
    var home: URL { folder.url }

    var environment: AgentEnvironment {
        AgentEnvironment(
            home: home, applications: [home.appendingPathComponent("Applications")],
            skill: home.appendingPathComponent("res/askchats"),
            find: { [self] name in installedCommands.contains(name) ? home.appendingPathComponent("bin/\(name)") : nil },
            run: { [self] command, arguments in
                lock.withLock { commands.append([command.lastPathComponent] + arguments) }
                if status == 0 { try imitate(command.lastPathComponent, arguments) }
                return status
            },
            now: { Date(timeIntervalSince1970: 1_798_286_400) }, timeZone: .gmt)
    }

    private func imitate(_ name: String, _ arguments: [String]) throws {
        let added = arguments.contains("add") ? arguments[arguments.firstIndex(of: "--")! + 1] : nil
        if name == "claude" {
            let servers: [String: Any] = added.map { ["askchats": ["command": $0, "args": ["mcp"]]] } ?? [:]
            try folder.json(".claude.json", ["mcpServers": servers])
        } else {
            let table = added.map { "\n[mcp_servers.askchats]\ncommand = \"\($0)\"\nargs = [\"mcp\"]\n" } ?? ""
            try folder.file(".codex/config.toml", Data(("model = \"x\"\n" + table).utf8))
        }
    }

    func agent(_ kind: AgentApp.Kind) -> AgentApp { AgentApp(kind, environment: environment) }

    func read(_ path: String) -> String? { try? String(contentsOf: home.appendingPathComponent(path), encoding: .utf8) }

    func json(_ path: String) throws -> [String: Any] {
        let data = try Data(contentsOf: home.appendingPathComponent(path))
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    func files(_ path: String) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: home.appendingPathComponent(path).path)) ?? []).sorted()
    }
}

@Suite struct AgentConnectTests {
    @Test func theFourAgentsAreListed() throws {
        let mac = try AgentConnectHome()
        mac.installedCommands = []
        let agents = AgentApp.all(environment: mac.environment)
        #expect(agents.map(\.name) == ["Claude Code", "Codex", "Cursor", "Claude Desktop"])
        #expect(agents.allSatisfy { !$0.isInstalled && !$0.isConnected })
        mac.installedCommands = ["codex"]
        try mac.folder.folder(".cursor")
        try mac.folder.folder("Applications/Claude.app")
        #expect(agents.map(\.isInstalled) == [false, true, true, true])
    }

    @Test func claudeCodeIsAskedWithItsOwnCommand() async throws {
        let mac = try AgentConnectHome()
        let claude = mac.agent(.claudeCode)
        #expect(try await claude.connect(tool: mac.tool) == [])
        #expect(mac.ran == [["claude", "mcp", "add", "--scope", "user", "askchats", "--", mac.tool.path, "mcp"]])
        #expect(claude.isConnected)
        #expect(mac.read(".claude/skills/askchats/SKILL.md") == "version one")

        // Connected already: nothing is run again.
        try await claude.connect(tool: mac.tool)
        #expect(mac.ran.count == 1)

        let moved = URL(fileURLWithPath: "/Users/Shared/AskChats.app/Contents/Helpers/askchats")
        try await claude.connect(tool: moved)
        #expect(mac.ran.dropFirst().map { $0[2] } == ["remove", "add"])

        try await claude.disconnect()
        #expect(mac.ran.last == ["claude", "mcp", "remove", "--scope", "user", "askchats"])
        #expect(!claude.isConnected)
        #expect(mac.read(".claude/skills/askchats/SKILL.md") == nil)
    }

    @Test func codexIsAskedWithItsOwnCommand() async throws {
        let mac = try AgentConnectHome()
        let codex = mac.agent(.codex)
        try await codex.connect(tool: mac.tool)
        #expect(mac.ran == [["codex", "mcp", "add", "askchats", "--", mac.tool.path, "mcp"]])
        #expect(codex.isConnected)
        #expect(mac.read(".agents/skills/askchats/SKILL.md") == "version one")
        try await codex.disconnect()
        #expect(mac.ran.last == ["codex", "mcp", "remove", "askchats"])
        #expect(!codex.isConnected)
    }

    @Test func cursorsFileKeepsEverythingElse() async throws {
        let mac = try AgentConnectHome()
        let before: [String: Any] = ["mcpServers": ["other": ["command": "x", "env": ["KEY": "invented"]]], "theme": "dark"]
        let file = try mac.folder.json(".cursor/mcp.json", before)
        try FileManager.default.setAttributes([.posixPermissions: 0o640], ofItemAtPath: file.path)
        let cursor = mac.agent(.cursor)
        try await cursor.connect(tool: mac.tool)

        var root = try mac.json(".cursor/mcp.json")
        var servers = try #require(root["mcpServers"] as? [String: Any])
        #expect(Set(servers.keys) == ["other", "askchats"])
        #expect((servers["askchats"] as? [String: Any])?["args"] as? [String] == ["mcp"])
        #expect(root["theme"] as? String == "dark")
        #expect(try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? Int == 0o640)
        let copy = "mcp.json.before-askchats-2026-12-26-120000"
        #expect(mac.files(".cursor") == ["mcp.json", copy])
        #expect(try mac.json(".cursor/\(copy)")["theme"] as? String == "dark")
        #expect(mac.ran.isEmpty)

        try await cursor.disconnect()
        root = try mac.json(".cursor/mcp.json")
        servers = try #require(root["mcpServers"] as? [String: Any])
        #expect(Set(servers.keys) == ["other"])
        // The earlier copy stays beside the new one.
        #expect(mac.files(".cursor").contains("\(copy)-2"))
    }

    @Test func claudeDesktopGetsAFileWhenThereIsNoneAndNoSkill() async throws {
        let mac = try AgentConnectHome()
        try mac.folder.folder("Library/Application Support/Claude")
        let desktop = mac.agent(.claudeDesktop)
        #expect(try await desktop.connect(tool: mac.tool) == [])
        #expect(desktop.isConnected)
        #expect(mac.files("Library/Application Support/Claude") == ["claude_desktop_config.json"])
        #expect(mac.files(".claude/skills").isEmpty && mac.files(".agents/skills").isEmpty)
    }

    @Test func aFileThatCannotBeReadIsLeftAlone() async throws {
        let mac = try AgentConnectHome()
        try mac.folder.file(".cursor/mcp.json", Data("{ // mine\n".utf8))
        await #expect(throws: AgentConnectError.unreadableConfig("mcp.json")) {
            try await mac.agent(.cursor).connect(tool: mac.tool)
        }
        #expect(mac.read(".cursor/mcp.json") == "{ // mine\n")
        #expect(mac.files(".cursor") == ["mcp.json"])
    }

    @Test func someoneElsesServerOfTheSameNameIsLeftAlone() async throws {
        let mac = try AgentConnectHome()
        try mac.folder.json(".cursor/mcp.json", ["mcpServers": ["askchats": ["command": "/usr/bin/other"]]])
        await #expect(throws: AgentConnectError.nameTaken("Cursor")) { try await mac.agent(.cursor).connect(tool: mac.tool) }
        await #expect(throws: AgentConnectError.nameTaken("Cursor")) { try await mac.agent(.cursor).disconnect() }
    }

    @Test func aRefusedCommandSaysWhatToRun() async throws {
        let mac = try AgentConnectHome()
        mac.status = 1
        let tool = URL(fileURLWithPath: "/Users/x/My Apps/AskChats.app/Contents/Helpers/askchats")
        let error = await #expect(throws: AgentConnectError.self) { try await mac.agent(.codex).connect(tool: tool) }
        #expect(error?.localizedDescription.contains("codex mcp add askchats -- '\(tool.path)' mcp") == true)
        await #expect(throws: AgentConnectError.temporaryPlace) {
            try await mac.agent(.codex).connect(tool: URL(fileURLWithPath: "/Volumes/AskChats/askchats"))
        }
    }

    @Test func aSkillOfTheirOwnIsNeverReplaced() async throws {
        let mac = try AgentConnectHome()
        try mac.folder.file(".claude/skills/askchats/SKILL.md", Data("their own".utf8))
        let claude = mac.agent(.claudeCode)
        let notes = try await claude.connect(tool: mac.tool)
        #expect(notes.first?.contains("left as it is") == true)
        try await claude.disconnect()
        #expect(mac.read(".claude/skills/askchats/SKILL.md") == "their own")
    }

    @Test func ourSkillIsUpdatedUntilItIsEdited() async throws {
        let mac = try AgentConnectHome()
        let claude = mac.agent(.claudeCode)
        try await claude.connect(tool: mac.tool)
        try mac.folder.file("res/askchats/SKILL.md", Data("version two".utf8))
        #expect(try await claude.connect(tool: mac.tool) == [])
        #expect(mac.read(".claude/skills/askchats/SKILL.md") == "version two")

        try mac.folder.file(".claude/skills/askchats/SKILL.md", Data("edited by them".utf8))
        #expect(try await claude.connect(tool: mac.tool).count == 1)
        try await claude.disconnect()
        #expect(mac.read(".claude/skills/askchats/SKILL.md") == "edited by them")
    }

    @Test func aLinkedSkillIsNotWrittenThrough() async throws {
        let mac = try AgentConnectHome()
        try mac.folder.file("mine/SKILL.md", Data("linked".utf8))
        try mac.folder.folder(".claude/skills")
        try FileManager.default.createSymbolicLink(
            at: mac.home.appendingPathComponent(".claude/skills/askchats"),
            withDestinationURL: mac.home.appendingPathComponent("mine"))
        #expect(try await mac.agent(.claudeCode).connect(tool: mac.tool).count == 1)
        #expect(mac.read("mine/SKILL.md") == "linked")
    }

    @Test func theSharedSkillStaysWhileAnotherAgentUsesIt() async throws {
        let mac = try AgentConnectHome()
        try mac.folder.folder(".cursor")
        try await mac.agent(.codex).connect(tool: mac.tool)
        try await mac.agent(.cursor).connect(tool: mac.tool)
        try await mac.agent(.codex).disconnect()
        #expect(mac.read(".agents/skills/askchats/SKILL.md") != nil)
        try await mac.agent(.cursor).disconnect()
        #expect(mac.read(".agents/skills/askchats/SKILL.md") == nil)
    }

    @Test func commandsAreFoundInTheUsualPlaces() throws {
        let mac = try AgentConnectHome()
        let name = "askchats-test-agent"
        #expect(AgentEnvironment.findCommand(name, home: mac.home) == nil)
        let old = try mac.folder.file(".nvm/versions/node/v9.0.0/bin/\(name)", Data())
        let new = try mac.folder.file(".nvm/versions/node/v22.1.0/bin/\(name)", Data())
        for file in [old, new] {
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
        }
        #expect(AgentEnvironment.findCommand(name, home: mac.home)?.path == new.path)
    }
}
