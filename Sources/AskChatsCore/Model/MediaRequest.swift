import Foundation

/// A message whose file is not in the archive yet.
public struct MediaRequest: Identifiable, Hashable, Sendable {
    /// Database row of the message.
    public var id: Int64
    public var key: MessageKey
    public var isFromMe: Bool
    public var senderID: String?
    public var kind: MessageKind
    public var media: MediaInfo
    public var sentAt: Date?

    public init(id: Int64, key: MessageKey, isFromMe: Bool, senderID: String?, kind: MessageKind, media: MediaInfo, sentAt: Date?) {
        self.id = id; self.key = key; self.isFromMe = isFromMe; self.senderID = senderID
        self.kind = kind; self.media = media; self.sentAt = sentAt
    }
}

/// An archived picture whose words have not been read yet.
public struct PictureToRead: Identifiable, Hashable, Sendable {
    public var id: Int64
    /// Path inside the media folder.
    public var path: String
    public init(id: Int64, path: String) { self.id = id; self.path = path }
}
