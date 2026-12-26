extension WebMapper {
    static func text(_ kind: MessageKind, row: JSONObject) -> String? {
        switch kind {
        case .poll: poll(row)
        case .location: location(row)
        case .call: call(row)
        case .contact: contactCard(row)
        // A media body is a thumbnail; the words are in the caption.
        case _ where kind.isMedia: row.string("caption")
        default: row.string("body") ?? row.string("caption")
        }
    }

    private static func poll(_ row: JSONObject) -> String? {
        let options = row.strings("pollOptions").map { "• \($0)" }
        let lines = [row.string("pollName")].compactMap { $0 } + options
        return lines.isEmpty ? nil : lines.joined(separator: "\n")
    }

    private static func location(_ row: JSONObject) -> String? {
        var lines = [row.string("loc"), row.string("caption")].compactMap { $0 }
        if let latitude = row.number("lat"), let longitude = row.number("lng") {
            lines.append("\(latitude), \(longitude)")
        }
        return lines.isEmpty ? nil : lines.joined(separator: "\n")
    }

    private static func call(_ row: JSONObject) -> String {
        var text = row.bool("isVideoCall") ? "Video call" : "Voice call"
        if let outcome = row.string("callOutcome") { text += ": \(outcome)" }
        if let seconds = row.integer("callDuration"), seconds > 0 {
            let rest = seconds % 60
            text += ", \(seconds / 60):\(rest < 10 ? "0" : "")\(rest)"
        }
        return text
    }

    private static func contactCard(_ row: JSONObject) -> String? {
        let lines = row.objects("contacts").map { card in
            ([card.string("name")].compactMap { $0 } + card.strings("phones")).joined(separator: " ")
        }.filter { !$0.isEmpty }
        return lines.isEmpty ? nil : lines.joined(separator: "\n")
    }
}
