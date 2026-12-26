import OldNumberCore
import SwiftUI

/// The middle column: chats of the current number, or search results.
struct ChatListColumn: View {
    let model: AppModel

    var body: some View {
        Group {
            if model.search.isActive {
                SearchResultsView(model: model)
            } else if model.currentAccount == nil || hasNoChats {
                placeholder
            } else {
                chatList
            }
        }
        .navigationTitle(title)
        .navigationSubtitle(subtitle)
    }

    private var hasNoChats: Bool {
        model.chatsAccount == model.currentAccount && model.chats.isEmpty
    }

    private var chatList: some View {
        // Read here, not inside the binding, so the list redraws when a chat is opened from elsewhere.
        let openChatID = model.conversation?.chat.id
        let selection = Binding(
            get: { openChatID },
            set: { id in
                guard let id else { return }
                Task { await model.openChat(id) }
            })
        return List(selection: selection) {
            ForEach(model.chats) { summary in
                ChatRow(summary: summary).tag(summary.id)
            }
        }
        .listStyle(.inset)
    }

    private var title: String {
        guard let account = model.currentAccount else { return Strings.App.name }
        return model.summary(account)?.label ?? PhoneFormat.isolated(account)
    }

    private var subtitle: String {
        guard let account = model.currentAccount, let summary = model.summary(account) else { return "" }
        return Strings.Chat.messageCount(summary.messageCount)
    }

    @ViewBuilder private var placeholder: some View {
        if model.accounts.isEmpty && model.hasScanned && model.sources.isEmpty {
            ContentUnavailableView(
                Strings.Empty.noWhatsAppTitle, systemImage: "questionmark.app.dashed",
                description: Text(Strings.Empty.noWhatsAppHelp))
        } else if model.accounts.isEmpty {
            ContentUnavailableView(
                Strings.Empty.archiveTitle, systemImage: "archivebox",
                description: Text(Strings.Empty.archiveHelp))
        } else {
            ContentUnavailableView(
                Strings.Empty.numberNotArchivedTitle, systemImage: "tray",
                description: Text(Strings.Empty.numberNotArchivedHelp))
        }
    }
}
