import Foundation

/// A request has `id`, `method` and `params`. Its answer has the same `id` and either `result` or `error`.
public struct LinkMessage: Codable, Hashable, Sendable {
    public var id: Int
    public var method: String?
    public var params: JSONValue?
    public var result: JSONValue?
    public var error: String?

    public init(id: Int, method: String? = nil, params: JSONValue? = nil, result: JSONValue? = nil, error: String? = nil) {
        self.id = id; self.method = method; self.params = params; self.result = result; self.error = error
    }
}

/// Requests in both directions over one channel. Used by the command line tool, agents and the Firefox extension.
public actor LinkConnection {
    /// Answers the other side's requests. A thrown error's description is sent back, so it must be fit to show.
    public typealias Handler = @Sendable (_ method: String, _ params: JSONValue) async throws -> JSONValue

    private let channel: LinkChannel
    private let handler: Handler
    private var waiting: [Int: CheckedContinuation<JSONValue, any Error>] = [:]
    private var lastID = 0
    private var isOpen = true
    private var closing: [@Sendable () -> Void] = []

    public init(_ channel: LinkChannel, handler: @escaping Handler = { method, _ in throw LinkError.refused("Unknown request \(method).") }) {
        self.channel = channel
        self.handler = handler
    }

    /// Starts listening. Call once.
    public nonisolated func start() {
        let channel = channel
        let (messages, continuation) = AsyncStream.makeStream(of: Data.self)
        let thread = Thread {
            while let body = (try? channel.receive()) ?? nil { continuation.yield(body) }
            continuation.finish()
        }
        thread.name = "AskChats link"
        thread.start()
        Task {
            for await body in messages { await received(body) }
            await ended()
            channel.closeDescriptors()
        }
    }

    public func request(_ method: String, _ params: JSONValue = .object([:]), timeout: Duration = .seconds(120)) async throws -> JSONValue {
        guard isOpen else { throw LinkError.closed }
        lastID += 1
        let id = lastID
        let body = try JSONEncoder().encode(LinkMessage(id: id, method: method, params: params))
        let timer = Task {
            try await Task.sleep(for: timeout)
            finish(id, .failure(LinkError.timedOut))
        }
        defer { timer.cancel() }
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                waiting[id] = continuation
                do { try channel.send(body) } catch { finish(id, .failure(error)) }
            }
        } onCancel: {
            Task { await self.finish(id, .failure(CancellationError())) }
        }
    }

    public func close() { channel.shutDown() }

    /// Runs `action` when the connection ends, or now if it already has.
    public func whenClosed(_ action: @escaping @Sendable () -> Void) {
        if isOpen { closing.append(action) } else { action() }
    }

    private func received(_ body: Data) {
        guard let message = try? JSONDecoder().decode(LinkMessage.self, from: body) else { return }
        if let method = message.method {
            let handler = handler, channel = channel, id = message.id, params = message.params ?? .object([:])
            Task {
                let answer: LinkMessage
                do {
                    answer = LinkMessage(id: id, result: try await handler(method, params))
                } catch {
                    answer = LinkMessage(id: id, error: error.localizedDescription)
                }
                // A failed send means the other side is gone; the reading side notices and closes.
                if let data = try? JSONEncoder().encode(answer) { try? channel.send(data) }
            }
        } else if let reason = message.error {
            finish(message.id, .failure(LinkError.refused(reason)))
        } else {
            finish(message.id, .success(message.result ?? .null))
        }
    }

    private func finish(_ id: Int, _ result: Result<JSONValue, any Error>) {
        waiting.removeValue(forKey: id)?.resume(with: result)
    }

    private func ended() {
        isOpen = false
        for id in Array(waiting.keys) { finish(id, .failure(LinkError.closed)) }
        closing.forEach { $0() }
        closing = []
    }
}
