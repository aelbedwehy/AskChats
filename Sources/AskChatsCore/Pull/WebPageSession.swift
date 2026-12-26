import Foundation

public struct WebPullSettings: Sendable {
    public var chunk: Int
    public var listPage: Int
    public var pollInterval: Duration
    public var timeout: Duration

    public init(chunk: Int = 800, listPage: Int = 4000, pollInterval: Duration = .milliseconds(300),
                timeout: Duration = .seconds(120)) {
        self.chunk = chunk; self.listPage = listPage
        self.pollInterval = pollInterval; self.timeout = timeout
    }
}

/// One tab, signed in to one number, answering queries.
struct WebPageSession {
    let tabs: BrowserTabs
    let tab: String
    let account: AccountID
    let settings: WebPullSettings

    /// Runs `body` in the page. The page refuses if another number has signed in meanwhile.
    func call(_ body: String) async throws -> JSONObject {
        // A new name each time, so an answer to an earlier call can never be taken for this one.
        let attribute = "data-askc-" + String(UInt64.random(in: .min ... .max), radix: 16)
        let code = try WebPayload.wrapped(body, attribute: attribute, account: account)
        let remove = try WebPayload.remove(attribute: attribute)
        do {
            try await tabs.runInPage(code, tab: tab)
            let reply = try await answer(in: attribute)
            _ = try await tabs.evaluate(remove, inTab: tab)
            return try value(of: reply)
        } catch {
            _ = try? await tabs.evaluate(remove, inTab: tab)
            throw error
        }
    }

    private func answer(in attribute: String) async throws -> String {
        let read = try WebPayload.read(attribute: attribute)
        let clock = ContinuousClock()
        let deadline = clock.now + settings.timeout
        while clock.now < deadline {
            try await Task.sleep(for: settings.pollInterval)
            let reply = try await tabs.evaluate(read, inTab: tab)
            if !reply.isEmpty { return reply }
        }
        throw SourceError.scriptFailed("WhatsApp did not answer in time")
    }

    private func value(of reply: String) throws -> JSONObject {
        guard let parsed = try? JSONSerialization.jsonObject(with: Data(reply.utf8)) as? [String: Any] else {
            throw SourceError.unexpectedData("the page's answer was not readable")
        }
        let envelope = JSONObject(parsed)
        if let ok = parsed["ok"] as? [String: Any] { return JSONObject(ok) }
        if parsed["ok"] != nil { return JSONObject([:]) }
        let detail = Redaction.scrub(envelope.string("detail") ?? "unknown")
        switch envelope.string("error") {
        case "account":
            guard let found = envelope.string("found").flatMap(AccountID.init(rawValue:)) else {
                throw SourceError.accountUnreadable
            }
            throw SourceError.accountChanged(expected: account, found: found)
        case "missing": throw SourceError.unexpectedData("\(detail) is missing")
        default: throw SourceError.unexpectedData("the page reported \(detail)")
        }
    }
}
