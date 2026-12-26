import Foundation

/// Turns the text of an export into messages. No files, no database.
public enum PhoneExportParser {
    private static let longestName = 80
    /// Where a name's colon is looked for. Every colon tried costs a look at the text before it.
    private static let nameSearch = 200

    /// - Parameters:
    ///   - dateOrder: The user's correction. `nil` takes what the whole file says.
    ///   - knownSenders: Names that may hold `: `, such as the chat's own name.
    ///   - files: Names of the files that came with the export.
    public static func parse(
        _ text: String, dateOrder: ExportDateOrder? = nil, knownSenders: [String] = [], files: Set<String> = []
    ) -> PhoneExportTranscript {
        let blocks = blocks(of: text)
        let headers = blocks.map(\.header)
        let possible = ExportDates.possibleOrders(headers)
        let order = ExportDates.choose(headers, possible: possible, wanted: dateOrder)
        let known = Set(knownSenders.map(ExportText.nameKey))

        var lines: [PhoneExportLine] = []
        var participants: [String] = []
        var seen: Set<String> = []
        var titleHint: String?
        for block in blocks {
            var (sender, body) = split(block.text, known: known)
            let (parts, isEdited) = ExportBody.parts(body, hasSender: sender != nil, files: files)
            if parts.first?.kind == .system {
                let note = ExportText.phrase(body)
                if titleHint == nil, note.contains("end-to-end encrypted") || note.contains("مشفر") { titleHint = sender }
                sender = nil
            }
            if let sender, seen.insert(sender).inserted { participants.append(sender) }
            let time = ExportDates.time(block.header, order)
            for part in parts {
                var line = PhoneExportLine(
                    time: time, sender: sender, kind: part.kind, text: part.text, attachment: part.attachment)
                line.isOmittedMedia = part.isOmittedMedia
                line.isEdited = isEdited
                lines.append(line)
            }
        }
        return PhoneExportTranscript(
            lines: lines, participants: participants, possibleDateOrders: possible, dateOrder: order,
            titleHint: titleHint)
    }

    /// Each header with its text. A line without a header continues the message above it.
    private static func blocks(of text: String) -> [(header: ExportHeader, text: String)] {
        var blocks: [(header: ExportHeader, text: String)] = []
        var isBracketed: Bool?
        // Split on scalars: `\r\n` is a single character to Swift.
        for piece in text.unicodeScalars.split(separator: "\n", omittingEmptySubsequences: false) {
            var line = Substring(piece)
            if line.unicodeScalars.last == "\r" { line = Substring(line.unicodeScalars.dropLast()) }
            // One file has one style; the other one inside it is something a person pasted.
            if let header = ExportHeader(line), header.isBracketed == isBracketed ?? header.isBracketed {
                isBracketed = header.isBracketed
                blocks.append((header, header.rest))
            } else if !blocks.isEmpty {
                blocks[blocks.count - 1].text += "\n" + line
            }
        }
        // The line break that ends the file is not part of the last message.
        if let last = blocks.indices.last {
            while blocks[last].text.unicodeScalars.last == "\n" { blocks[last].text.unicodeScalars.removeLast() }
        }
        return blocks
    }

    /// `Name: words`. Without a name it is one of WhatsApp's notes.
    private static func split(_ text: String, known: Set<String>) -> (sender: String?, body: String) {
        let scalars = text.unicodeScalars
        let firstLine = scalars.prefix(nameSearch).prefix { $0 != "\n" }
        var colons: [String.UnicodeScalarView.Index] = []
        for index in firstLine.indices where scalars[index] == ":" {
            let next = scalars.index(after: index)
            if next == scalars.endIndex || scalars[next] == " " || scalars[next] == "\n" { colons.append(index) }
        }
        guard let first = colons.first else { return (nil, text) }
        func name(upTo colon: String.UnicodeScalarView.Index) -> String { String(scalars[..<colon]) }
        let colon = colons.last { known.contains(ExportText.nameKey(name(upTo: $0))) } ?? first
        var sender = ExportText.trimmed(ExportText.withoutMarks(name(upTo: colon)))
        // The phone writes `~ ` before the name of someone who is not a contact.
        if sender.hasPrefix("~") { sender = ExportText.trimmed(String(sender.dropFirst())) }
        let lower = sender.lowercased()
        guard !sender.isEmpty, sender.count <= longestName,
              !ExportPhrases.quotingNotes.contains(where: lower.contains) else { return (nil, text) }
        var start = scalars.index(after: colon)
        if start < scalars.endIndex, scalars[start] == " " { start = scalars.index(after: start) }
        return (sender, String(scalars[start...]))
    }
}
