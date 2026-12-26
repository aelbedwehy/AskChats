import Foundation

/// The few things OldNumber asks of a browser's tabs.
struct BrowserTabs {
    let browser: BrowserApp
    let runner: any AppleScriptRunner

    /// IDs of the tabs showing WhatsApp Web.
    func whatsAppTabIDs() async throws -> [String] {
        let reply = try await run(BrowserScripts.listTabs(browser), BrowserScripts.listHandler, [])
        return reply.split(whereSeparator: \.isNewline).map(String.init)
    }

    /// Runs JavaScript beside the page (Chromium) or in it (Safari) and returns its text result.
    func evaluate(_ code: String, inTab tab: String) async throws -> String {
        let reply = try await run(BrowserScripts.evaluate(browser), BrowserScripts.evaluateHandler, [tab, code])
        return Self.unquoted(reply)
    }

    /// Runs JavaScript in the page's own world, where WhatsApp's modules are. Returns at once.
    func runInPage(_ code: String, tab: String) async throws {
        switch browser.engine {
        case .safari:
            // Safari's script needs a result to return, and errors such as a missing setting must surface.
            _ = try await evaluate(code + ";'sent'", inTab: tab)
        case .chromium:
            let address = "javascript:" + Self.percentEncoded(code)
            _ = try await run(BrowserScripts.navigate(browser), BrowserScripts.navigateHandler, [tab, address])
        }
    }

    /// The number signed in to the tab, or `nil` when it cannot be read.
    func number(inTab tab: String) async throws -> AccountID? {
        AccountID(rawValue: try await evaluate(WebPayload.numberProbe, inTab: tab))
    }

    private func run(_ source: String, _ handler: String, _ arguments: [String]) async throws -> String {
        let reply: String
        do {
            reply = try await runner.run(source, handler: handler, arguments: arguments)
        } catch let error as AppleScriptError {
            throw SourceError.scripting(error, browser: browser)
        }
        if reply == BrowserScripts.notRunning { throw SourceError.notReady(.needsAppOpen) }
        if reply == BrowserScripts.noTab { throw SourceError.notReady(.needsWhatsAppTab) }
        return reply
    }

    static func percentEncoded(_ code: String) -> String {
        let unreserved = CharacterSet(
            charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.~")
        return code.addingPercentEncoding(withAllowedCharacters: unreserved) ?? ""
    }

    /// Some browsers (Arc) hand results back as JSON strings.
    private static func unquoted(_ reply: String) -> String {
        guard reply.hasPrefix("\""),
              let value = try? JSONSerialization.jsonObject(with: Data(reply.utf8), options: .fragmentsAllowed),
              let text = value as? String else { return reply }
        return text
    }
}
