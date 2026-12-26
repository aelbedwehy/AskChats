import Foundation

/// Which archived messages to delete. WhatsApp itself is never touched.
public struct RemovalRequest: Codable, Hashable, Sendable {
    public var account: AccountID
    /// `nil` means every chat of the number.
    public var chatID: String?
    /// Only messages sent before this date. `nil` means all of them.
    public var before: Date?
    /// Only messages that were in the archive when the user looked, so that a sync meanwhile adds nothing to what they agreed to.
    public var through: Int64?

    public init(account: AccountID, chatID: String? = nil, before: Date? = nil, through: Int64? = nil) {
        self.account = account; self.chatID = chatID; self.before = before; self.through = through
    }

    /// The same request, limited to what `preview` counted.
    public func limited(to preview: RemovalPreview) -> RemovalRequest {
        var request = self
        request.through = preview.through
        return request
    }
}

/// What a removal would delete, shown before anything happens.
public struct RemovalPreview: Codable, Hashable, Sendable {
    public var chats: Int
    public var messages: Int
    public var oldest: Date?
    public var newest: Date?
    /// The last archived message counted.
    public var through: Int64?

    public init(chats: Int, messages: Int, oldest: Date?, newest: Date?, through: Int64? = nil) {
        self.chats = chats; self.messages = messages; self.oldest = oldest; self.newest = newest; self.through = through
    }
}

/// A deletion that can still be undone.
public struct Removal: Identifiable, Codable, Hashable, Sendable {
    /// How long deleted chats can be brought back.
    public static let keptFor: TimeInterval = 30 * 24 * 60 * 60

    public var id: Int64
    public var request: RemovalRequest
    public var messages: Int
    public var removedAt: Date
    public var gone: Date { removedAt.addingTimeInterval(Self.keptFor) }

    public init(id: Int64, request: RemovalRequest, messages: Int, removedAt: Date) {
        self.id = id; self.request = request; self.messages = messages; self.removedAt = removedAt
    }
}
