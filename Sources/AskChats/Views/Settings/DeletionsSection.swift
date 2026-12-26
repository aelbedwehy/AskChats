import AskChatsCore
import SwiftUI

/// What was deleted in the last 30 days, each with Restore.
struct DeletionsSection: View {
    let model: AppModel
    @State private var names: [Int64: String] = [:]

    var body: some View {
        Section(Strings.Delete.chatsDeleted) {
            if model.removals.isEmpty {
                Text(Strings.Delete.noneDeleted).font(.callout).foregroundStyle(.secondary)
            }
            ForEach(model.removals) { removal in
                LabeledContent {
                    Button(Strings.Delete.restore) { Task { await model.restore(removal) } }
                        .accessibilityLabel("\(Strings.Delete.restore) \(title(removal))")
                } label: {
                    Text(title(removal))
                    Text(Strings.Delete.removed(removal.messages, until: removal.gone))
                }
            }
        }
        .task { await model.reloadRemovals() }
        .task(id: model.removals) {
            for removal in model.removals {
                guard let chatID = removal.request.chatID else { continue }
                names[removal.id] = await model.removedChatName(chatID, account: removal.request.account)
            }
        }
    }

    private func title(_ removal: Removal) -> String {
        let chat = removal.request.chatID == nil ? nil : names[removal.id] ?? Strings.Delete.oneChatName
        return "\(model.name(removal.request.account)): \(Strings.Delete.scope(chat, before: removal.request.before))"
    }
}
