import AskChatsCore

extension AgentApp: AgentConnecting {
    func connect() async throws -> [String] { try await connect(tool: FirefoxSetup.bundledTool()) }
}

/// The one place that joins the Agents settings to Core.
enum AgentConnectAdapter {
    static func agents() -> [any AgentConnecting] { AgentApp.all() }
}
