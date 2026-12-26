import Foundation
import Testing
@testable import AskChatsCore

@Suite struct LinkTests {
    /// Short, because a socket path may not be longer than 103 bytes.
    private func path() -> String { "/tmp/askchats-\(UInt32.random(in: 0 ... .max)).sock" }

    private func pair(
        _ server: @escaping LinkConnection.Handler = { _, params in params }, client: @escaping LinkConnection.Handler = { _, params in params }
    ) async throws -> (LinkServer, server: LinkConnection, client: LinkConnection) {
        let path = path()
        let (accepted, continuation) = AsyncStream.makeStream(of: LinkConnection.self)
        let listener = LinkServer(path: path) { channel in
            let connection = LinkConnection(channel, handler: server)
            connection.start()
            continuation.yield(connection)
        }
        try listener.start()
        let near = LinkConnection(try LinkSocket.channel(to: path), handler: client)
        near.start()
        var iterator = accepted.makeAsyncIterator()
        return (listener, try #require(await iterator.next()), near)
    }

    @Test func bothSidesCanAskAtTheSameTime() async throws {
        let (listener, server, client) = try await pair()
        defer { listener.stop() }
        async let a = client.request("echo", .string("من الأداة"))
        async let b = server.request("echo", .number(5))
        #expect(try await a == .string("من الأداة"))
        #expect(try await b == .number(5))
    }

    @Test func answersFindTheirOwnQuestion() async throws {
        let (listener, _, client) = try await pair({ _, params in
            try await Task.sleep(for: .milliseconds(Int(params.double ?? 0)))
            return params
        })
        defer { listener.stop() }
        let answers = try await withThrowingTaskGroup(of: Bool.self) { group in
            for wait in [80.0, 5, 40, 0] {
                group.addTask { try await client.request("wait", .number(wait)) == .number(wait) }
            }
            return try await group.reduce(into: []) { $0.append($1) }
        }
        #expect(answers == [true, true, true, true])
    }

    @Test func aRefusalCarriesItsReason() async throws {
        let (listener, _, client) = try await pair({ _, _ in throw BackupError.approvalExpired })
        defer { listener.stop() }
        await #expect(throws: LinkError.refused("The approval is too old. Confirm the number again.")) {
            try await client.request("sync")
        }
    }

    @Test func aClosedConnectionFailsWhatIsWaiting() async throws {
        let (listener, server, client) = try await pair({ _, _ in try await Task.sleep(for: .seconds(30)); return .null })
        defer { listener.stop() }
        let waiting = Task { try await client.request("slow") }
        try await Task.sleep(for: .milliseconds(50))
        await server.close()
        await #expect(throws: LinkError.closed) { try await waiting.value }
    }

    @Test func aSilentSideTimesOut() async throws {
        let (listener, _, client) = try await pair({ _, _ in try await Task.sleep(for: .seconds(30)); return .null })
        defer { listener.stop() }
        await #expect(throws: LinkError.timedOut) { try await client.request("slow", timeout: .milliseconds(50)) }
    }

    @Test func largeMessagesArriveWhole() async throws {
        let (listener, _, client) = try await pair()
        defer { listener.stop() }
        let text = String(repeating: "رسالة ", count: 200_000)
        #expect(try await client.request("echo", .string(text)) == .string(text))
    }

    @Test func onlyOneCopyOfTheAppListens() throws {
        let path = path()
        let first = LinkServer(path: path) { _ in }
        try first.start()
        defer { first.stop() }
        #expect(throws: LinkError.badPath) { try LinkServer(path: path) { _ in }.start() }
        #expect(throws: LinkError.notRunning) { try LinkSocket.channel(to: path + "x") }
        let mode = try FileManager.default.attributesOfItem(atPath: path)[.posixPermissions] as? Int
        #expect(mode == 0o600)
    }
}
