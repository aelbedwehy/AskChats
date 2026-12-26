import Foundation
import UniformTypeIdentifiers

/// The two questions asked of a page outside a pull, turned into the reader's types.
extension WhatsAppPage {
    func syncState() async throws -> SyncState {
        let reply = try await call(.state)
        return SyncState(
            isConnected: reply.bool("connected"), isSyncing: reply.bool("syncing"),
            newestMessageAt: reply.number("newest").map { Date(timeIntervalSince1970: $0) })
    }

    func file(for request: MediaRequest) async throws -> MediaFile {
        let id = "\(request.isFromMe)_\(request.key.chatID)_\(request.key.stanzaID)"
        let reply = try await call(.file(messageID: id))
        guard let text = reply.string("data") else { throw SourceError.fileUnavailable }
        guard let data = Data(base64Encoded: text) else {
            throw SourceError.unexpectedData("a file did not arrive whole")
        }
        return MediaFile(data: data, fileExtension: FileEnding.of(
            name: request.media.fileName, mimeType: reply.string("mimetype") ?? request.media.mimeType))
    }
}

enum FileEnding {
    /// What WhatsApp sends most, where the system would choose an unusual ending or none.
    private static let usual = [
        "audio/ogg": "ogg", "audio/mp4": "m4a", "audio/mpeg": "mp3", "image/jpeg": "jpg", "image/webp": "webp",
        "video/mp4": "mp4",
    ]

    /// A document keeps the ending of its name; other files are named after their type.
    static func of(name: String?, mimeType: String?) -> String? {
        if let ending = name.map({ ($0 as NSString).pathExtension }), !ending.isEmpty { return ending.lowercased() }
        guard let type = mimeType?.split(separator: ";").first?.trimmingCharacters(in: .whitespaces).lowercased() else {
            return nil
        }
        return usual[type] ?? UTType(mimeType: type)?.preferredFilenameExtension
    }
}
