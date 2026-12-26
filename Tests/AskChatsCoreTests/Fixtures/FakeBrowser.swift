import Foundation
import JavaScriptCore
@testable import AskChatsCore

/// A browser with WhatsApp tabs, driven through the same calls the real scripts receive.
actor FakeBrowser: AppleScriptRunner {
    private var pages: [(id: String, context: JSContext)] = []
    private(set) var calls: [String] = []
    private(set) var replies: [String] = []
    private var failure: AppleScriptError?
    private var swallowNavigation = false

    /// Adds a tab signed in as `number`, holding the given stores.
    func addTab(_ id: String, number: String, messages: sending [[String: Any]] = [], contacts: sending [[String: Any]] = [],
                chats: sending [[String: Any]] = [], groups: sending [[String: Any]] = [],
                reactions: sending [[String: Any]] = []) throws {
        try addTab(id, script: FakeWhatsAppPage.script(
            number: number, messages: messages, contacts: contacts, chats: chats, groups: groups, reactions: reactions))
    }

    /// Adds a tab showing the page `script` sets up.
    func addTab(_ id: String, script: String) throws {
        guard let context = JSContext() else { throw AppleScriptError(number: 0, message: "no JavaScript") }
        let base64: @convention(block) (String) -> String = { binary in
            Data(binary.unicodeScalars.map { UInt8(truncatingIfNeeded: $0.value) }).base64EncodedString()
        }
        context.setObject(base64, forKeyedSubscript: "btoa" as NSString)
        context.evaluateScript(script)
        pages.append((id, context))
    }

    @discardableResult
    func evaluate(_ code: String, inTab id: String) -> String {
        guard let context = pages.first(where: { $0.id == id })?.context else { return "ASKC_NO_TAB" }
        context.exception = nil
        let value = context.evaluateScript(code)
        if let exception = context.exception { return "EXCEPTION \(exception)" }
        return value?.isString == true ? value?.toString() ?? "" : ""
    }

    func fail(with error: AppleScriptError) { failure = error }
    func ignoreNavigation() { swallowNavigation = true }

    func run(_ source: String, handler: String, arguments: [String]) async throws -> String {
        calls.append(handler)
        if let failure { throw failure }
        switch handler {
        case "askclisttabs": return pages.map { "\($0.id)\n" }.joined()
        case "askcevaluate":
            let reply = evaluate(arguments[1], inTab: arguments[0])
            replies.append(reply)
            return reply
        case "askcnavigate":
            let url = arguments[1]
            guard url.hasPrefix("javascript:"), let code = String(url.dropFirst(11)).removingPercentEncoding else {
                return "ASKC_NO_TAB"
            }
            if !swallowNavigation { _ = evaluate(code, inTab: arguments[0]) }
            return "sent"
        default: return "ASKC_NO_TAB"
        }
    }
}
