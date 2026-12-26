import Foundation

/// One line of an export as the message it would become, before its file is read.
struct ExportDraft {
    var message: Message
    var probe: ExportProbe
    /// The file's name, when the export holds it.
    var file: String?
    var isOmitted: Bool
}

struct ExportDraftBuilder {
    var export: PhoneExport
    var directory: ExportDirectory
    var chatID: String
    var isGroup: Bool
    var choices: PhoneExportChoices

    func drafts(_ lines: [PhoneExportLine]) -> [ExportDraft] {
        let owner = choices.ownerName.map(ExportText.nameKey)
        var seen: [String: Int] = [:]
        var senderIDs: [String: String?] = [:]
        return lines.map { line in
            let senderKey = line.sender.map(ExportText.nameKey) ?? ""
            let isFromMe = line.kind != .system && !senderKey.isEmpty && senderKey == owner
            let attachment = line.attachment.map(PhoneExport.key)
            let text = line.text.map { $0.precomposedStringWithCanonicalMapping }
            // The same line of the same export always gives the same ID. The chat is not part of it, because the
            // message's identity already holds the chat, and a chat can move to its real ID later. Nor is the
            // direction, so importing again after correcting the owner fixes messages instead of doubling them.
            let identity = [
                Self.stamp(line.time), senderKey,
                attachment ?? "\(line.kind.rawValue)\u{1f}\(ExportText.withoutMarks(text ?? ""))",
            ].joined(separator: "\u{1f}")
            let occurrence = (seen[identity] ?? 0) + 1
            seen[identity] = occurrence
            let stanza = ImportedMessage.stanzaPrefix + ExportDirectory.hash("\(identity)\u{1f}\(occurrence)")

            var sender: String?
            if !isFromMe, let name = line.sender {
                if let known = senderIDs[senderKey] {
                    sender = known
                } else {
                    sender = senderID(name)
                    senderIDs[senderKey] = sender
                }
            }
            let isLeftOut = line.isOmittedMedia || (line.attachment == nil && line.kind.isMedia)
            var media: MediaInfo?
            var file: String?
            if let attachment {
                let size = export.fileSize(of: attachment)
                file = size == nil ? nil : attachment
                media = MediaInfo(
                    mimeType: ExportMedia.mimeType(of: attachment),
                    fileName: ExportMedia.displayName(attachment, kind: line.kind), byteCount: size.map(Int64.init))
            } else if line.kind.isMedia {
                media = MediaInfo()
            }
            let date = line.time.date(in: choices.timeZone)
            let isToTheMinute = line.time.second == nil
            let message = Message(
                key: MessageKey(chatID: chatID, stanzaID: stanza), senderID: sender,
                senderName: line.kind == .system ? nil : isFromMe ? choices.ownerName : line.sender, isFromMe: isFromMe,
                sentAt: date, kind: line.kind,
                sourceType: ImportedMessage.sourceType(isToTheMinute: isToTheMinute, isOmitted: isLeftOut),
                text: text, media: media, isEdited: line.isEdited, isDeletedAtSource: line.kind == .deleted)
            let words = line.isOmittedMedia
                ? text?.split(separator: "\n").dropFirst().joined(separator: "\n") : text
            let probe = ExportProbe(
                time: date?.timeIntervalSinceReferenceDate ?? 0, isToTheMinute: isToTheMinute, isFromMe: isFromMe,
                kind: line.kind, text: ExportText.comparable(words), isAnyMedia: line.isOmittedMedia,
                isDeleted: line.kind == .deleted, byteCount: media?.byteCount,
                documentName: line.kind == .document ? media?.fileName.map(ExportText.nameKey) : nil)
            return ExportDraft(message: message, probe: probe, file: file, isOmitted: isLeftOut)
        }
    }

    private func senderID(_ name: String) -> String? {
        if !isGroup, !ImportedMessage.isImported(chatID: chatID) { return chatID }
        if let digits = ExportText.phoneDigits(name) { return digits + "@c.us" }
        let targets = directory.contactTargets(name: name)
        return targets.count == 1 ? targets.first : nil
    }

    private static func stamp(_ time: ExportLocalTime) -> String {
        "\(time.year)-\(time.month)-\(time.day) \(time.hour):\(time.minute):\(time.second ?? -1)"
    }
}
