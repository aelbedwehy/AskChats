import JavaScriptCore
import Testing
@testable import AskChatsCore

private let node = ["/opt/homebrew/bin/node", "/usr/local/bin/node", "/usr/bin/node"]
    .first { FileManager.default.isExecutableFile(atPath: $0) }

private func programs() throws -> [String] {
    let account = try #require(AccountID(rawValue: "201000000001"))
    let bodies = [
        WebPayload.preflight, WebPayload.reactions,
        try WebPayload.messageIDs(after: nil, count: 10), try WebPayload.messageIDs(after: "k\"'\u{2028}", count: 10),
        try WebPayload.records(WebPayload.contactStore, after: nil, count: 10),
        try WebPayload.records(WebPayload.chatStore, after: "a", count: 10),
        try WebPayload.records(WebPayload.groupStore, after: nil, count: 10),
        try WebPayload.messages(["false_201000000002@c.us_A"]),
    ]
    return try bodies.map { try WebPayload.wrapped($0, attribute: "data-askc-1", account: account) }
        + [WebPayload.numberProbe, try WebPayload.read(attribute: "data-askc-1"), try WebPayload.remove(attribute: "data-askc-1")]
}

@Suite struct PayloadSyntaxTests {
    @Test(.enabled(if: node != nil)) func everyProgramPassesNodeCheck() throws {
        let folder = try TempFolder()
        for (index, program) in try programs().enumerated() {
            let file = try folder.file("\(index).js", Data(program.utf8))
            let process = Process()
            process.executableURL = URL(fileURLWithPath: try #require(node))
            process.arguments = ["--check", file.path]
            process.standardError = Pipe()
            try process.run()
            process.waitUntilExit()
            #expect(process.terminationStatus == 0, "program \(index)")
        }
    }

    @Test func everyProgramParsesInJavaScriptCore() throws {
        let context = try #require(JSContext())
        for program in try programs() {
            context.exception = nil
            context.setObject(program, forKeyedSubscript: "program" as NSString)
            context.evaluateScript("new Function(program)")
            #expect(context.exception == nil)
        }
    }
}
