/// An AI agent on this Mac that can be given AskChats' tools.
protocol AgentConnecting: Sendable {
    var name: String { get }
    var isInstalled: Bool { get }
    var isConnected: Bool { get }
    /// Returns what the user should be told, such as a file that was left as it was.
    func connect() async throws -> [String]
    func disconnect() async throws
}
