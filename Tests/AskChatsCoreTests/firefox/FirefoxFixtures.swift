import Darwin
import Foundation
@testable import AskChatsCore

/// Two ends of one private socket, standing for the app's link.
func firefoxSocketPair() throws -> (LinkChannel, LinkChannel) {
    var ends: [Int32] = [-1, -1]
    guard socketpair(AF_UNIX, SOCK_STREAM, 0, &ends) == 0 else { throw LinkError.badPath }
    ends.forEach(LinkSocket.quiet)
    return (LinkChannel(input: ends[0], output: ends[0]), LinkChannel(input: ends[1], output: ends[1]))
}

/// Waits for something another task does.
func firefoxEventually(_ condition: () async -> Bool) async -> Bool {
    for _ in 0..<1000 {
        if await condition() { return true }
        try? await Task.sleep(for: .milliseconds(10))
    }
    return false
}

/// One Firefox profile's extension, in Swift: the same requests and answers over the same framing.
struct FakeFirefoxProfile {
    let browser = FakeBrowser()
    /// Tab number to the number signed in there, `nil` for a tab that is not signed in.
    let numbers: [Int: String?]

    init(tabs: [Int: String?], messages: [String: [[String: Any]]] = [:]) async throws {
        numbers = tabs
        for (tab, number) in tabs {
            guard let number else { continue }
            let script = try FakeWhatsAppPage.script(number: number, messages: messages[number] ?? [])
            try await browser.addTab("\(tab)", script: script)
        }
    }

    /// Connects to `bridge` and says hello, as the helper does.
    func connect(to bridge: FirefoxBridge) async throws -> LinkConnection {
        let (app, helper) = try firefoxSocketPair()
        bridge.accept(app)
        let browser = browser, numbers = numbers
        let connection = LinkConnection(helper) { method, params in
            if method == "pages" {
                return .object(["pages": .array(numbers.keys.sorted().map { tab in
                    .object(["tab": .number(Double(tab)), "container": .string("firefox-default"),
                             "number": (numbers[tab] ?? nil).map(JSONValue.string) ?? .null])
                })])
            }
            guard let tab = params["tab"]?.double.map({ String(Int($0)) }), numbers[Int(tab) ?? -1] != nil,
                  let operation = params["operation"]?.text, let arguments = params["arguments"],
                  let account = params["account"]?.text else { throw LinkError.refused(FirefoxPage.noTab) }
            let call = try "var answer; (\(PageScript.source))(\(WebPayload.literal(operation)), "
                + "\(WebPayload.literal(arguments)), \(WebPayload.literal(account))).then(v => { answer = v })"
            await browser.evaluate(call, inTab: tab)
            return .object(["reply": .string(await browser.evaluate("answer", inTab: tab))])
        }
        connection.start()
        _ = try await connection.request("hello", .object(["role": .string("firefox")]))
        return connection
    }
}

/// The repository, found from this file.
let firefoxRepository = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

let firefoxNode = ["/opt/homebrew/bin/node", "/usr/local/bin/node", "/usr/bin/node"]
    .first { FileManager.default.isExecutableFile(atPath: $0) }
