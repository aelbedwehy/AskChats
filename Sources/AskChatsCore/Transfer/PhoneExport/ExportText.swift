import Foundation

/// Small text rules shared by the parser, the preview and the matcher.
enum ExportText {
    /// Invisible direction marks the phone sprinkles around its own words, names and numbers.
    static func isMark(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x061C, 0x200E, 0x200F, 0x202A...0x202E, 0x2066...0x2069, 0xFEFF: true
        default: false
        }
    }

    static func withoutMarks(_ text: String) -> String {
        guard text.unicodeScalars.contains(where: isMark) else { return text }
        return String(String.UnicodeScalarView(text.unicodeScalars.filter { !isMark($0) }))
    }

    /// Trims spaces and marks from both ends only, so text that mixes directions keeps its inner marks.
    static func trimmed(_ text: String) -> String {
        let scalars = text.unicodeScalars
        let skipped: (Unicode.Scalar) -> Bool = { isMark($0) || $0.properties.isWhitespace }
        guard let first = scalars.firstIndex(where: { !skipped($0) }),
              let last = scalars.lastIndex(where: { !skipped($0) }) else { return "" }
        return String(scalars[first...last])
    }

    /// For comparing against the phrase table.
    static func phrase(_ text: String) -> String {
        var result = trimmed(withoutMarks(text)).lowercased()
        while result.hasSuffix(".") { result.removeLast() }
        return result
    }

    /// The digits of a name that is only a phone number.
    static func phoneDigits(_ name: String) -> String? {
        var digits = ""
        for scalar in name.unicodeScalars {
            if let value = scalar.properties.numericType == .decimal ? scalar.properties.numericValue : nil {
                digits += String(Int(value))
            } else if !(isMark(scalar) || scalar.properties.isWhitespace || "+-().".unicodeScalars.contains(scalar)) {
                return nil
            }
        }
        return (8...15).contains(digits.count) ? digits : nil
    }

    /// Equal keys mean the same name, across file names (which lose punctuation), contacts and senders.
    static func nameKey(_ name: String) -> String {
        if let digits = phoneDigits(name) { return digits }
        let folded = SearchText.normalize(withoutMarks(name))
        let dropped = CharacterSet(charactersIn: ":/\\_-*?\"<>|.~").union(.whitespacesAndNewlines)
        let kept = String(String.UnicodeScalarView(folded.unicodeScalars.filter { !dropped.contains($0) }))
        return kept.isEmpty ? folded : kept
    }

    /// Message text as two different sources would agree on it.
    static func comparable(_ text: String?) -> String {
        guard var result = text, !result.isEmpty else { return "" }
        if result.contains("@") {
            // A mention is a name on the phone and a number on the web.
            result = result.replacing(/@\u{2068}[^\u{2068}\u{2069}]*\u{2069}|@[0-9]{5,}/, with: "@")
        }
        return SearchText.normalize(withoutMarks(result))
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}
