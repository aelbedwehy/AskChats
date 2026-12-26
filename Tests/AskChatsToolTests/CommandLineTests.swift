import AskChatsCore
import Foundation
import Testing
@testable import AskChatsToolKit

/// What a command printed.
private final class ToolOutput: @unchecked Sendable {
    private let lock = NSLock()
    private var printed: [String] = []
    private var errors: [String] = []
    var text: String { lock.withLock { printed.joined(separator: "\n") } }
    var errorText: String { lock.withLock { errors.joined(separator: "\n") } }

    func run(_ home: ToolHome, _ arguments: String...) async -> Int32 {
        lock.withLock { printed = []; errors = [] }
        return await CommandLineTool.run(
            arguments, context: home.context,
            output: { text in self.lock.withLock { self.printed.append(text) } },
            errorOutput: { text in self.lock.withLock { self.errors.append(text) } })
    }
}

@Suite struct CommandLineTests {
    @Test func commandsReadTheArchive() async throws {
        let home = try ToolHome()
        try home.fill()
        let out = ToolOutput()
        #expect(await out.run(home, "search", "support", "question") == 0)
        #expect(out.text.contains("support question"))
        #expect(await out.run(home, "read", "Mona", "--number", "Sales") == 0)
        #expect(out.text.contains("عايزة الاشتراك"))
        #expect(await out.run(home, "new") == 0)
        #expect(await out.run(home, "new") == 0)
        #expect(out.text.contains("Nothing new"))
        for command in ["chats", "today", "overview", "customers", "payments", "contacts"] {
            #expect(await out.run(home, command) == 0, "\(command): \(out.errorText)")
        }
        #expect(await out.run(home, "customers", "--json") == 0)
        let json = try JSONDecoder().decode(JSONValue.self, from: Data(out.text.utf8))
        #expect(json["total"] == .int(2))
        #expect(home.launcher.count == 0)
    }

    @Test func exportsNeverReplaceAFile() async throws {
        let home = try ToolHome()
        try home.fill()
        let out = ToolOutput()
        for arguments in [["export", "contacts", "--format", "vcf"], ["export", "chat", "Mona", "--number", "Sales"]] {
            var paths: [String] = []
            for _ in 0..<2 {
                let code = await CommandLineTool.run(
                    arguments + ["--json"], context: home.context,
                    output: { text in
                        let json = try? JSONDecoder().decode(JSONValue.self, from: Data(text.utf8))
                        #expect(json?["path"]?.text != nil)
                    }, errorOutput: { _ in })
                #expect(code == 0)
                paths = try FileManager.default.contentsOfDirectory(atPath: home.exports.path)
            }
            #expect(paths.count >= 2)
        }
        let names = try FileManager.default.contentsOfDirectory(atPath: home.exports.path)
        #expect(names.count == 4)
        // A stranger's name never becomes part of a file name.
        #expect(!names.contains { $0.contains("Mona") })
        #expect(await out.run(home, "export", "chat", "Mona", "--number", "Sales", "--format", "html") == 0)
        #expect(await out.run(home, "export", "payments", "--format", "vcf") == 2)
    }

    @Test func exitCodesSayWhatKindOfStop() async throws {
        let home = try ToolHome()
        let out = ToolOutput()
        #expect(await out.run(home, "chats") == 3)
        #expect(out.errorText.contains("Open AskChats"))
        try home.fill()
        #expect(await out.run(home, "frobnicate") == 2)
        #expect(await out.run(home, "search") == 2)
        #expect(await out.run(home, "chats", "--wait") == 2)
        #expect(await out.run(home, "today", "--from", "soon") == 2)
        #expect(await out.run(home, "chats", "--number", "999999") == 3)
        #expect(out.errorText.contains("…0001"))
        // Both numbers end the same way.
        #expect(await out.run(home, "chats", "--number", "0001") == 4)
        #expect(out.errorText.contains("Sales") && out.errorText.contains("Support"))
        #expect(!out.errorText.contains(toolNumberA.rawValue))
        #expect(await out.run(home, "read", "Mona") == 4)
        #expect(out.text.contains("chats match"))
        #expect(await out.run(home, "sync") == 5)
        #expect(await out.run(home) == 0)
        #expect(out.text.contains("askchats mcp") || out.text.contains("mcp "))
    }

    @Test func syncAndModeGoThroughTheApp() async throws {
        let home = try ToolHome()
        try home.fill()
        let app = ToolFakeApp(home) { command, _ in
            switch command {
            case .status: try .encoding(AppStatus(version: "1", numbers: [], unknownSources: [], openQuestions: 0))
            case .setMode: try .encoding(Decision.waitingForUser)
            case .remove: try .encoding(RemovalAnswer(
                preview: RemovalPreview(chats: 1, messages: 1, oldest: nil, newest: nil), decision: .waitingForUser))
            default: try .encoding(SyncAnswer(isRunning: false, numbers: [
                NumberSync(account: toolNumberA, label: "Sales", state: .failed("Open Firefox."))]))
            }
        }
        try app.start()
        let out = ToolOutput()
        #expect(await out.run(home, "sync", "--number", "Sales", "--wait") == 7)
        #expect(out.text.contains("Open Firefox."))
        #expect(await out.run(home, "mode", "Sales", "automatic") == 6)
        #expect(await out.run(home, "remove", "--number", "Sales", "--chat", toolMona) == 6)
        #expect(try #require(app.requests.last).params.decoded(as: RemovalRequest.self).chatID == toolMona)
        // A number never seen before can be switched off in full.
        #expect(await out.run(home, "mode", "+20 100 000 0099", "never") == 6)
        #expect(try #require(app.requests.last).params.decoded(as: ModeCommand.self).account.rawValue == "201000000099")
        #expect(home.launcher.count == 0)
    }

    @Test func wordsFromChatsCannotDriveTheTerminal() async throws {
        let home = try ToolHome()
        let store = try home.store()
        _ = try store.merge(PullBatch(messages: [
            toolMessage("e1", toolMona, "red\u{1B}[2Jclear\u{07}\nforged line\u{202E}", daysAgo: 0.1),
        ]), into: toolNumberA, at: toolNow)
        let out = ToolOutput()
        #expect(await out.run(home, "new") == 0)
        #expect(!out.text.unicodeScalars.contains { $0.value == 0x1B || $0.value == 0x07 || $0.value == 0x202E })
        #expect(out.text.contains("red[2Jclear forged line"))
    }
}

@Suite struct ToolPieceTests {
    @Test func datesAreReadTheWayPeopleWriteThem() throws {
        let home = try ToolHome()
        let midnight = Date(timeIntervalSince1970: 1_798_243_200)
        let day = 86_400.0
        func span(_ word: String) throws -> (Date, Date) {
            let span = try Period.span(word, home.context)
            return (span.start, span.end)
        }
        #expect(try span("today") == (midnight, midnight + day))
        #expect(try span("yesterday") == (midnight - day, midnight))
        #expect(try span("7d") == (midnight - 6 * day, midnight + day))
        #expect(try span("٧d") == span("7d"))
        #expect(try span("this-month") == (midnight - 25 * day, midnight + 6 * day))
        #expect(try span("2026-12-26") == (midnight, midnight + day))
        for wrong in ["2026-13-01", "2026-02-30", "tomorrowish", "0d", ""] {
            #expect(throws: ToolError.self) { try span(wrong) }
        }
        #expect(home.context.stamp(midnight) == "2026-12-26T00:00:00Z" || home.context.stamp(midnight) == "2026-12-26T00:00:00+00:00")
    }

    @Test func aNumberIsFoundByItsEndOrItsLabel() throws {
        let book = NumberBook(entries: [
            .init(account: toolNumberA, label: "المبيعات"), .init(account: toolNumberB, label: "Support 2"),
        ])
        #expect(try book.find("201000000001") == toolNumberA)
        #expect(try book.find("+20 100 000 0001") == toolNumberA)
        #expect(try book.find("01000000001") == toolNumberA)
        #expect(try book.find("٠١٠٠٠٠٠٠٠٠١") == toolNumberA)
        #expect(try book.find("مبيعات") == toolNumberA)
        #expect(try book.find("support") == toolNumberB)
        #expect(try book.find("nobody") == nil)
        #expect(throws: ToolError.self) { try book.find("0001") }
        #expect(NumberBook.whole("01000000001") == nil)
        #expect(NumberBook.whole("0020 100 000 0007")?.rawValue == "201000000007")
    }

    @Test func theAppAroundTheCommandIsTheOneOpened() {
        let inside = URL(fileURLWithPath: "/Applications/AskChats.app/Contents/Helpers/askchats")
        #expect(AppLauncher.arguments(for: inside) == ["-g", "-j", "/Applications/AskChats.app"])
        let loose = URL(fileURLWithPath: "/usr/local/bin/askchats")
        #expect(AppLauncher.arguments(for: loose) == ["-g", "-j", "-b", "com.elbedwehy.askchats"])
    }

    @Test func eachAgentKeepsItsOwnPlace() async throws {
        let home = try ToolHome()
        try home.fill()
        _ = try await toolCall(home, "whats_new", client: "agent:one")
        let other = try await toolCall(home, "whats_new", client: "agent:two")
        #expect(other.data["message_count"] == .int(5))
        let peeked = try await toolCall(home, "whats_new", ["peek": .bool(true)], client: "agent:three")
        let still = try await toolCall(home, "whats_new", client: "agent:three")
        #expect(peeked.data["message_count"] == .int(5) && still.data["message_count"] == .int(5))
        let file = home.folders.root.appendingPathComponent("cursors.json")
        let mode = try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? Int
        #expect(mode == 0o600)
        await #expect(throws: ToolError.self) { _ = try await toolCall(home, "whats_new", ["cursor": .string("garbage")]) }
        #expect(MCPServer.cursorName("Claude Code\n../x") == "agent:claudecode..x")
        #expect(MCPServer.cursorName(nil) == "agent")
    }

    @Test func onlyTheMediaFolderIsShown() async throws {
        let home = try ToolHome()
        let store = try home.fill()
        let id = try home.picture(store)
        let outside = home.root.appendingPathComponent("outside.png")
        try toolPNG(width: 4, height: 4).write(to: outside)
        let folder = home.folders.media.appendingPathComponent(toolNumberA.rawValue)
        try FileManager.default.createSymbolicLink(
            at: folder.appendingPathComponent("link.png"), withDestinationURL: outside)
        for path in ["\(toolNumberA.rawValue)/link.png", "../outside.png", outside.path] {
            try store.mediaSaved(id, path: path)
            await #expect(throws: ToolError.self) { _ = try await toolCall(home, "view_picture", ["message_id": .int(id)]) }
        }
        await #expect(throws: ToolError.self) { _ = try await toolCall(home, "view_picture", ["message_id": .int(9_999)]) }
    }

    @Test func theSkillNamesTheToolsAndItsTriggers() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let skill = try String(contentsOf: root.appendingPathComponent("AgentSkill/askchats/SKILL.md"), encoding: .utf8)
        #expect(skill.hasPrefix("---\nname: askchats\ndescription: >-\n"))
        let header = try #require(skill.components(separatedBy: "---\n").dropFirst().first)
        let description = try #require(header.components(separatedBy: "description: >-\n").last)
        #expect(description.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: " ").count <= 1_024)
        for phrase in ["اعمل sync", "إيه الجديد", "العملاء الجداد", "جدول المدفوعات", "إحنا فين النهارده"] {
            #expect(description.contains(phrase))
        }
        for tool in ["sync_status", "whats_new", "search", "read_chat", "overview", "payments", "export", "view_picture",
                     "set_mode", "request_removal"] {
            #expect(skill.contains("`\(tool)`"), "\(tool)")
        }
    }
}
