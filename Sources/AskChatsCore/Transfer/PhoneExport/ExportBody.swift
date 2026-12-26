import Foundation

/// What the words after `Name: ` mean.
enum ExportBody {
    struct Part: Equatable {
        var kind: MessageKind
        var text: String?
        var attachment: String?
        var isOmittedMedia = false
    }

    /// One line can carry several iPhone attachments, so more than one part can come back.
    static func parts(_ raw: String, hasSender: Bool, files: Set<String>) -> (parts: [Part], isEdited: Bool) {
        var body = ExportText.trimmed(raw)
        var isEdited = false
        for tag in ExportPhrases.edited where body.contains(">") {
            let plain = ExportText.trimmed(ExportText.withoutMarks(body))
            guard plain.lowercased().hasSuffix(tag), let start = body.lastIndex(of: "<") else { continue }
            body = ExportText.trimmed(String(body[..<start]))
            isEdited = true
        }
        // The phone puts a left-to-right mark before its own words.
        let isMarked = raw.unicodeScalars.first == "\u{200E}"
        if let parts = attachments(body, files: files) { return (parts, isEdited) }
        return ([special(body, raw: raw, hasSender: hasSender, isMarked: isMarked)], isEdited)
    }

    static func isSystemNote(_ text: String) -> Bool {
        let phrase = ExportText.phrase(text)
        return ExportPhrases.systemNotes.contains { phrase.contains($0) }
    }

    private static func special(_ body: String, raw: String, hasSender: Bool, isMarked: Bool) -> Part {
        let phrase = ExportText.phrase(body)
        if ExportPhrases.omittedMedia.contains(phrase.split(separator: "\n").first.map(String.init) ?? "") {
            return Part(kind: .text, text: ExportText.withoutMarks(body), isOmittedMedia: true)
        }
        if let part = omitted(body) { return part }
        if ExportPhrases.deleted.contains(phrase) { return Part(kind: .deleted) }
        if let part = poll(body) ?? location(body, isMarked: isMarked) { return part }
        if let call = call(phrase, isMarked: isMarked || !hasSender) { return Part(kind: .call, text: call) }
        if !hasSender || (isMarked && isSystemNote(body)) {
            return Part(kind: .system, text: ExportText.withoutMarks(body))
        }
        return Part(kind: .text, text: body.nonEmpty)
    }

    /// `image omitted`, alone or after a caption with the phone's mark in between.
    private static func omitted(_ body: String) -> Part? {
        var marker = Substring(body), caption = ""
        if let mark = body.unicodeScalars.lastIndex(of: "\u{200E}") {
            caption = ExportText.trimmed(String(body.unicodeScalars[..<mark]))
            marker = Substring(body.unicodeScalars[mark...])
        }
        let phrase = ExportText.phrase(String(marker)).trimmingCharacters(in: CharacterSet(charactersIn: "<>"))
        guard let kind = ExportPhrases.omittedKinds[phrase] else { return nil }
        return Part(kind: kind, text: isDocumentSummary(caption) ? nil : caption.nonEmpty)
    }

    /// `Report.pdf • 2 pages`, which the phone writes before a document.
    private static func isDocumentSummary(_ caption: String) -> Bool {
        ExportText.withoutMarks(caption).wholeMatch(of: /.+ • [0-9٠-٩]+ (?:pages?|صفحة|صفحات|صفحتان)/) != nil
    }

    private static func attachments(_ body: String, files: Set<String>) -> [Part]? {
        android(body, files: files).map { [$0] } ?? iPhone(body, files: files)
    }

    /// `name.ext (file attached)`, with any caption on the lines below.
    private static func android(_ body: String, files: Set<String>) -> Part? {
        let lines = body.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
        guard let first = lines.first else { return nil }
        let line = ExportText.trimmed(ExportText.withoutMarks(String(first)))
        guard line.hasSuffix(")"), let open = line.lastIndex(of: "(") else { return nil }
        let name = String(line[..<open]).trimmingCharacters(in: .whitespaces)
        let note = line[line.index(after: open)...].dropLast().lowercased()
        guard !name.isEmpty, ExportPhrases.attachedNotes.contains(note) || files.contains(name) else { return nil }
        var caption = lines.count > 1 ? ExportText.trimmed(String(lines[1])) : ""
        if caption == name { caption = "" }
        return Part(kind: ExportMedia.kind(of: name), text: caption.nonEmpty, attachment: name)
    }

    /// `caption <attached: name>`, or the older `name <attached>`.
    private static func iPhone(_ body: String, files: Set<String>) -> [Part]? {
        guard body.contains("<") else { return nil }
        var names: [String] = []
        var caption = body
        // One run up to the `>`, trimmed afterwards: letting the pattern trim would make a hostile line cubic.
        for match in body.matches(of: /<[\u{200E}\u{200F} ]*([^:<>\n]{1,30}):([^<>\n]+)>/) {
            let label = ExportText.phrase(String(match.1))
            let name = ExportText.trimmed(String(match.2))
            guard !name.isEmpty, ExportPhrases.attachedLabels.contains(label) || files.contains(name)
                    || name.prefixMatch(of: /[0-9]{8}-/) != nil else { continue }
            names.append(name)
            caption = caption.replacingOccurrences(of: String(match.0), with: "")
        }
        if names.isEmpty, let match = body.wholeMatch(of: /(.+?) <([^<>:]+)>/),
           ExportPhrases.attachedLabels.contains(ExportText.phrase(String(match.2))) {
            names = [ExportText.trimmed(String(match.1))]
            caption = ""
        }
        guard !names.isEmpty else { return nil }
        caption = ExportText.trimmed(caption)
        if isDocumentSummary(caption) { caption = "" }
        return names.enumerated().map { index, name in
            Part(kind: ExportMedia.kind(of: name), text: index == 0 ? caption.nonEmpty : nil, attachment: name)
        }
    }

    /// Written the way the web source writes polls, so the two can be told to be the same.
    private static func poll(_ body: String) -> Part? {
        let lines = body.split(separator: "\n").map { ExportText.trimmed(String($0)) }
        guard lines.count > 1, ExportPhrases.pollTitles.contains(lines[0].lowercased()) else { return nil }
        let text = lines.dropFirst().map { line in
            let lower = line.lowercased()
            guard let label = ExportPhrases.pollOptions.first(where: lower.hasPrefix) else { return line }
            let option = line.dropFirst(label.count).replacing(/\([^()]*\)\s*$/, with: "")
            return "• " + ExportText.trimmed(String(option))
        }
        return Part(kind: .poll, text: text.joined(separator: "\n"))
    }

    private static func location(_ body: String, isMarked: Bool) -> Part? {
        if ExportPhrases.liveLocation.contains(ExportText.phrase(body)) { return Part(kind: .location) }
        guard body.contains("https://") else { return nil }
        let plain = ExportText.trimmed(ExportText.withoutMarks(body))
        // The link ends the message, so only the last word is searched.
        let word = plain.lastIndex(where: \.isWhitespace).map(plain.index(after:)) ?? plain.startIndex
        guard let link = plain[word...].firstRange(of: /https:\/\/(?:maps\.google\.com|foursquare\.com)\//) else { return nil }
        let before = ExportText.trimmed(String(plain[..<link.lowerBound]))
        // Only the bare label is the phone's own. Words typed after it, such as an address, stay a text message.
        let isLabel = ExportPhrases.locationLabels.contains(before.lowercased())
        // A named place is `Name: link`, which the phone marks as its own.
        let isPlace = before.hasSuffix(":") && (isMarked || body.unicodeScalars.contains("\u{200E}"))
        guard isLabel || isPlace else { return nil }
        var lines: [String] = []
        if !isLabel { lines.append(String(before.dropLast())) }
        if let point = plain[link.lowerBound...].firstMatch(of: /q=(-?[0-9.]+),(-?[0-9.]+)/) {
            lines.append("\(point.1), \(point.2)")
        }
        return Part(kind: .location, text: lines.isEmpty ? nil : lines.joined(separator: "\n"))
    }

    private static func call(_ phrase: String, isMarked: Bool) -> String? {
        let words = ExportPhrases.missedCalls + (isMarked ? ExportPhrases.calls : [])
        guard let word = words.first(where: phrase.hasPrefix) else { return nil }
        let rest = phrase.dropFirst(word.count)
        guard rest.isEmpty || rest.hasPrefix(",") || rest.hasPrefix(".") else { return nil }
        return word.prefix(1).uppercased() + word.dropFirst() + rest
    }
}
