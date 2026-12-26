import Foundation
import UniformTypeIdentifiers

/// What a file in an export is, going by its name.
enum ExportMedia {
    /// Endings the system does not always know.
    private static let mimeTypes = ["opus": "audio/ogg", "webp": "image/webp", "vcf": "text/vcard", "m4a": "audio/mp4"]

    static func kind(of name: String) -> MessageKind {
        let upper = name.uppercased()
        let ending = fileExtension(of: name)
        if ending == "vcf" { return .contact }
        // iPhone: `00000012-PHOTO-…`. Android: `IMG-20261226-WA0001`.
        let byMarker: [(String, MessageKind)] = [
            ("-PHOTO-", .image), ("-VIDEO-", .video), ("-AUDIO-", .voice), ("-STICKER-", .sticker), ("-GIF-", .gif),
        ]
        if upper.prefixMatch(of: /[0-9]{8}-/) != nil, let hit = byMarker.first(where: { upper.dropFirst(8).hasPrefix($0.0) }) {
            return hit.1
        }
        if let match = upper.prefixMatch(of: /(IMG|VID|PTT|AUD|STK|DOC)-[0-9]{8}-WA/) {
            switch match.1 {
            case "IMG": return .image
            case "VID": return .video
            case "PTT": return .voice
            case "AUD": return ending == "opus" ? .voice : .audio
            case "STK": return .sticker
            default: return .document
            }
        }
        switch ending {
        case "jpg", "jpeg", "png", "heic": return .image
        case "gif": return .gif
        case "webp": return .sticker
        case "mp4", "mov", "3gp": return .video
        case "opus": return .voice
        case "mp3", "m4a", "aac", "ogg", "amr", "wav": return .audio
        default: return .document
        }
    }

    static func fileExtension(of name: String) -> String { (name as NSString).pathExtension.lowercased() }

    static func mimeType(of name: String) -> String? {
        let ending = fileExtension(of: name)
        return mimeTypes[ending] ?? UTType(filenameExtension: ending)?.preferredMIMEType
    }

    /// The name the user knows: iPhone puts a number before a document's own name.
    static func displayName(_ name: String, kind: MessageKind) -> String {
        guard kind == .document, name.prefixMatch(of: /[0-9]{8}-/) != nil else { return name }
        return String(name.dropFirst(9))
    }
}
