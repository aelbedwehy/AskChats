import Foundation
import AskChatsCore

enum DemoRecords {
    static func account(
        _ id: AccountID, label: String?, chats: Int, messages: Int, lastBackupAt: Date?, mode: SyncMode = .ask
    ) -> AccountSummary {
        AccountSummary(
            id: id, label: label, chatCount: chats, messageCount: messages, lastBackupAt: lastBackupAt, mode: mode,
            caughtUpAt: lastBackupAt)
    }

    static func chat(_ chat: Chat, messages: [ArchivedMessage]) -> ChatSummary {
        let last = messages.last
        return ChatSummary(
            chat: chat, messageCount: messages.count, lastMessageAt: last?.message.sentAt,
            lastMessagePreview: last.map { preview($0.message) }
        )
    }

    static func message(rowID: Int64, _ message: Message, reactions: [Reaction] = []) -> ArchivedMessage {
        ArchivedMessage(rowID: rowID, message: message, reactions: reactions)
    }

    static func hit(account: AccountID, chat: Chat, message: ArchivedMessage) -> SearchHit {
        SearchHit(account: account, chat: chat, message: message)
    }

    private static func preview(_ message: Message) -> String {
        if let text = message.text, !text.isEmpty { return text }
        return Strings.Chat.kindName(message.kind)
    }
}
