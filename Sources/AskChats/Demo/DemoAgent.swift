import os

/// An agent that only remembers whether it was "connected". No file on this Mac is changed.
final class DemoAgent: AgentConnecting {
    let name: String
    let isInstalled: Bool
    private let connected: OSAllocatedUnfairLock<Bool>

    init(name: String, isInstalled: Bool = true, isConnected: Bool = false) {
        self.name = name
        self.isInstalled = isInstalled
        connected = OSAllocatedUnfairLock(initialState: isConnected)
    }

    var isConnected: Bool { connected.withLock { $0 } }
    func connect() async throws -> [String] {
        connected.withLock { $0 = true }
        return []
    }
    func disconnect() async throws { connected.withLock { $0 = false } }

    static func all() -> [any AgentConnecting] {
        [DemoAgent(name: "Claude Code", isConnected: true), DemoAgent(name: "Codex")]
    }
}
