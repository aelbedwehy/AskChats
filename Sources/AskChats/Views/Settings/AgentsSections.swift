import SwiftUI

/// The agents AskChats can be given to, what that means for privacy, and what to say to them.
struct AgentsSections: View {
    let model: AppModel

    private var agents: AgentsModel { model.agents }

    var body: some View {
        Section(Strings.Agents.section) {
            if agents.statuses.isEmpty {
                note(Strings.Agents.none)
            }
            ForEach(agents.statuses) { status in
                LabeledContent {
                    if agents.working == status.name {
                        ProgressView().controlSize(.small)
                    } else {
                        Button(status.isConnected ? Strings.Agents.disconnect : Strings.Agents.connect) {
                            Task { await agents.setConnected(!status.isConnected, name: status.name) }
                        }
                        .disabled(!status.isInstalled || agents.working != nil)
                        .accessibilityLabel(
                            "\(status.isConnected ? Strings.Agents.disconnect : Strings.Agents.connect) \(status.name)")
                    }
                } label: {
                    Text(status.name)
                    Text(words(status))
                }
            }
            if let error = agents.errorMessage {
                note(error)
            }
            ForEach(agents.notes, id: \.self, content: note)
            note(Strings.Agents.privacy)
        }
        .onAppear { agents.refresh() }
        Section(Strings.Agents.examples) {
            ForEach(Strings.Agents.english + Strings.Agents.arabic, id: \.self) { example in
                DirectionalText(example)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func words(_ status: AgentStatus) -> String {
        if !status.isInstalled { return Strings.Agents.notInstalled }
        return status.isConnected ? Strings.Agents.connected : Strings.Agents.notConnected
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
}
