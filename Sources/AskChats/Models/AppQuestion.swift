import AskChatsCore

/// Something an agent asked for that only the user can agree to.
enum AppQuestion: Identifiable, Hashable, Sendable {
    case sync(AccountID)
    case automatic(AccountID)
    case remove(RemovalRequest, RemovalPreview)

    var id: Self { self }
}
