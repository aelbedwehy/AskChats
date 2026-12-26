import Foundation

enum MessageText {
    static let largeEmojiLimit = 3

    /// True for a message made of one to three emoji and nothing else, which is shown larger.
    static func isShortEmojiOnly(_ text: String) -> Bool {
        let characters = text.filter { !$0.isWhitespace }
        guard (1...largeEmojiLimit).contains(characters.count) else { return false }
        return characters.allSatisfy { character in
            guard let first = character.unicodeScalars.first else { return false }
            if first.properties.isEmojiPresentation { return true }
            return first.properties.isEmoji && character.unicodeScalars.contains("\u{FE0F}")
        }
    }

    /// Web links only: other schemes (file, tel, custom apps) are never made clickable.
    static func linked(_ text: String) -> AttributedString {
        var result = AttributedString(text)
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else {
            return result
        }
        let full = NSRange(text.startIndex..., in: text)
        for match in detector.matches(in: text, range: full) {
            guard let url = match.url, ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
                  let range = Range(match.range, in: text),
                  let target = Range(range, in: result) else { continue }
            result[target].link = url
            result[target].underlineStyle = .single
        }
        return result
    }
}
