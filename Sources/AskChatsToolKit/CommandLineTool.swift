import AskChatsCore
import Foundation

/// `askchats <command>`: the same jobs as the MCP tools, typed by a person or a script.
public enum CommandLineTool {
    public static let help = """
        askchats: ask about the WhatsApp chats AskChats keeps on this Mac. It never sends anything.

          status                      numbers, their mode, last sync and what is missing
          sync [number|label...]      fetch new messages; --wait waits until it is done
          sync-status                 how the running sync stands
          new                         what arrived since you last asked; --peek keeps your place
          search <words>              search every number
          chats [name]                list chats
          read <chat>                 read one chat (chat ID, name or phone); --before <cursor> for older
          today | overview            messages, new customers and who waits for an answer
          customers                   people, with --paid, --silent 7d, --search <text>
          payments                    payments found, with --direction received|sent
          contacts                    names and phones
          export payments|customers|contacts|chat [chat]    a file in Downloads/AskChats; --format xlsx|csv|vcf|txt|html
          mode <number> automatic|ask|never
          remove --number <n> (--chat <id> | --before <date> | --all)    asks you in the app first
          mcp                         serve an AI agent over the Model Context Protocol
          help

        Filters: --number <number, last digits or label>  --from <date>  --to <date>  --limit <n>  --offset <n>  --json
        Dates: \(Period.help).
        Exit codes: 0 done, 1 failed, 2 wrong usage, 3 not found, 4 more than one match,
        5 AskChats not reachable, 6 waiting for your click in AskChats, 7 a sync failed.
        """

    private static let options: [String: String] = [
        "--number": "number", "--from": "from", "--to": "to", "--limit": "limit", "--offset": "offset",
        "--before": "before", "--cursor": "cursor", "--format": "format", "--direction": "direction",
        "--search": "search", "--silent": "silent_since", "--chat": "chat",
    ]
    private static let switches: [String: String] = ["--peek": "peek", "--paid": "paid_only", "--all": "all"]

    struct Request {
        var tool: Tool?
        var values: [String: JSONValue] = [:]
        var json = false
    }

    /// `nil` tool means help.
    static func parse(_ arguments: [String]) throws -> Request {
        var values: [String: JSONValue] = [:]
        var words: [String] = []
        var json = false, wait = false
        var rest = arguments[...]
        while let next = rest.popFirst() {
            if next == "--" {
                words += rest
                break
            } else if next == "--json" {
                json = true
            } else if next == "--wait" {
                wait = true
            } else if next == "--help" || next == "-h" {
                return Request()
            } else if let name = switches[next] {
                values[name] = .bool(true)
            } else if let name = options[next] {
                guard let value = rest.popFirst() else { throw ToolError.usage("\(next) needs a value.") }
                values[name] = .string(value)
            } else if next.hasPrefix("--") {
                throw ToolError.usage("Unknown option \(next.prefix(40)). See askchats help.")
            } else {
                words.append(next)
            }
        }
        guard let command = words.first, command != "help" else { return Request(json: json) }
        words.removeFirst()

        func joined(_ key: String) {
            if !words.isEmpty { values[key] = .string(words.joined(separator: " ")) }
            words = []
        }
        let name: String
        switch command {
        case "status", "payments", "customers", "contacts", "overview": name = command
        case "today":
            name = "overview"
        case "sync", "sync-status":
            name = command == "sync" ? "sync" : "sync_status"
            let numbers = words.map { JSONValue.string($0) } + [values.removeValue(forKey: "number")].compactMap { $0 }
            if !numbers.isEmpty { values["numbers"] = .array(numbers) }
            if wait { values["wait_seconds"] = .int(SyncCommandWait.seconds) }
            words = []
        case "new": name = "whats_new"
        case "search":
            name = "search"
            joined("query")
        case "chats":
            name = "list_chats"
            joined("name")
        case "read":
            name = "read_chat"
            // `--chat` is the same as the words.
            joined("chat")
        case "export":
            name = "export"
            if !words.isEmpty { values["what"] = .string(words.removeFirst()) }
            joined("chat")
        case "mode":
            name = "set_mode"
            guard words.count >= 2 else { throw ToolError.usage("Use: askchats mode <number> automatic|ask|never.") }
            values["mode"] = .string(words.removeLast())
            joined("number")
        case "remove":
            name = "request_removal"
            if let chat = values.removeValue(forKey: "chat") { values["chat_id"] = chat }
        default:
            throw ToolError.usage("Unknown command \(command.prefix(40)). See askchats help.")
        }
        guard words.isEmpty else { throw ToolError.usage("Too many words for \(command). See askchats help.") }
        if wait, name != "sync" { throw ToolError.usage("--wait goes with sync.") }
        let tool = name == "contacts" ? Toolbox.contacts : Toolbox.tool(name)
        return Request(tool: tool, values: values, json: json)
    }

    /// Runs one command and returns its exit code. `arguments` are those after the program's name.
    public static func run(
        _ arguments: [String], context: ToolContext,
        output: @Sendable (String) -> Void, errorOutput: @Sendable (String) -> Void
    ) async -> Int32 {
        do {
            let request = try parse(arguments)
            guard let tool = request.tool else {
                output(help)
                return 0
            }
            let reply: Reply
            if tool.name == "sync" {
                // A person decides whether to wait, and may wait as long as a sync takes.
                let values = Arguments(request.values)
                try tool.check(values)
                reply = try await SyncOperations(context: context).sync(values, waitByDefault: 0, longest: SyncCommandWait.seconds)
            } else {
                reply = try await tool.call(context, client: "cli", Arguments(request.values))
            }
            if request.json {
                output(Wire.string(.object(reply.data), pretty: true))
            } else {
                output(([Terminal.clean(reply.summary)] + reply.lines).joined(separator: "\n"))
            }
            return reply.exitCode
        } catch {
            let code = (error as? ToolError)?.code ?? .failed
            errorOutput("askchats: " + Terminal.clean(MCPServer.explain(error)))
            return code.rawValue
        }
    }
}

/// How long `sync --wait` follows a sync before giving the prompt back.
enum SyncCommandWait {
    static let seconds = 30 * 60
}
