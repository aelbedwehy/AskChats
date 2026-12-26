import Foundation

public struct WebPullSettings: Sendable {
    public var chunk: Int
    public var listPage: Int
    public var pollInterval: Duration
    public var timeout: Duration
    /// The most characters of an answer read from a tab at once.
    public var replyPiece: Int

    public init(chunk: Int = 800, listPage: Int = 4000, pollInterval: Duration = .milliseconds(300),
                timeout: Duration = .seconds(120), replyPiece: Int = 1_000_000) {
        self.chunk = chunk; self.listPage = listPage
        self.pollInterval = pollInterval; self.timeout = timeout
        self.replyPiece = replyPiece
    }
}

/// A tab driven with AppleScript, in Chromium browsers and Safari.
struct WebPageSession: WhatsAppPage {
    let tabs: BrowserTabs
    let tab: String
    let account: AccountID
    let settings: WebPullSettings

    func number() async throws -> AccountID? { try await tabs.number(inTab: tab) }

    func call(_ operation: PageOperation) async throws -> JSONObject {
        // A new name each time, so an answer to an earlier call can never be taken for this one.
        let attribute = "data-askc-" + String(UInt64.random(in: .min ... .max), radix: 16)
        let code = try WebPayload.wrapped(operation, attribute: attribute, account: account)
        let remove = try WebPayload.remove(attribute: attribute)
        do {
            try await tabs.runInPage(code, tab: tab)
            let reply = try await answer(in: attribute)
            _ = try await tabs.evaluate(remove, inTab: tab)
            return try PageAnswer.object(from: reply, account: account)
        } catch {
            _ = try? await tabs.evaluate(remove, inTab: tab)
            throw error
        }
    }

    private struct Piece {
        var total: Int
        var end: Int
        var text: String
    }

    private func answer(in attribute: String) async throws -> String {
        let clock = ContinuousClock()
        let deadline = clock.now + settings.timeout
        while clock.now < deadline {
            try await Task.sleep(for: settings.pollInterval)
            guard let first = try await piece(of: attribute, from: 0) else { continue }
            var text = first.text, end = first.end
            while end < first.total {
                try Task.checkCancellation()
                guard let next = try await piece(of: attribute, from: end), next.total == first.total, next.end > end
                else { throw SourceError.scriptFailed("WhatsApp's answer was cut off") }
                text += next.text
                end = next.end
            }
            return text
        }
        throw SourceError.scriptFailed("WhatsApp did not answer in time")
    }

    private func piece(of attribute: String, from offset: Int) async throws -> Piece? {
        let code = try WebPayload.read(attribute: attribute, from: offset, size: settings.replyPiece)
        let reply = try await tabs.evaluate(code, inTab: tab)
        if reply.isEmpty { return nil }
        // Split by bytes: the text may begin with a mark that would join the space before it.
        let parts = reply.utf8.split(separator: UInt8(ascii: " "), maxSplits: 2, omittingEmptySubsequences: false)
        guard parts.count == 3, let total = Int(String(decoding: parts[0], as: UTF8.self)),
              let end = Int(String(decoding: parts[1], as: UTF8.self)) else {
            throw SourceError.unexpectedData("the page's answer was not readable")
        }
        return Piece(total: total, end: end, text: String(decoding: parts[2], as: UTF8.self))
    }
}
