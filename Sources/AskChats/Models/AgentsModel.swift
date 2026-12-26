import Observation

struct AgentStatus: Identifiable, Equatable {
    var name: String
    var isInstalled: Bool
    var isConnected: Bool
    var id: String { name }
}

/// The AI agents on this Mac and whether each has AskChats' tools.
@MainActor @Observable
final class AgentsModel {
    private(set) var statuses: [AgentStatus] = []
    private(set) var working: String?
    private(set) var errorMessage: String?
    /// What connecting had to say.
    private(set) var notes: [String] = []

    private let agents: [any AgentConnecting]

    init(agents: [any AgentConnecting]) {
        self.agents = agents
    }

    func refresh() {
        statuses = agents.map {
            AgentStatus(name: $0.name, isInstalled: $0.isInstalled, isConnected: $0.isConnected)
        }
    }

    func setConnected(_ connected: Bool, name: String) async {
        guard working == nil, let agent = agents.first(where: { $0.name == name }) else { return }
        working = name
        errorMessage = nil
        notes = []
        do {
            if connected { notes = try await agent.connect() } else { try await agent.disconnect() }
        } catch {
            errorMessage = error.localizedDescription
        }
        working = nil
        refresh()
    }
}
