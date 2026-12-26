import Foundation

extension String? {
    /// `nil` for a missing or empty string, so "empty never replaces a value" has one meaning.
    var nonEmpty: String? {
        switch self {
        case .some(let value) where !value.isEmpty: value
        default: nil
        }
    }
}

extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
}

/// Folds Arabic and Latin spelling variants and the three kinds of digits. Used for both the search index and the query.
enum SearchText {
    private static let letters: [Unicode.Scalar: Unicode.Scalar] = [
        "أ": "ا", "إ": "ا", "آ": "ا", "ٱ": "ا", "ى": "ي", "ة": "ه", "ؤ": "و", "ئ": "ي",
    ]

    /// Tashkeel, Quranic marks, tatweel and invisible direction marks.
    private static let dropped: [ClosedRange<UInt32>] = [
        0x0610...0x061A, 0x061C...0x061C, 0x0640...0x0640, 0x064B...0x065F, 0x0670...0x0670,
        0x06D6...0x06DC, 0x06DF...0x06E8, 0x06EA...0x06ED, 0x200E...0x200F, 0x2066...0x2069,
    ]

    /// Arabic-Indic and Persian digits.
    private static func westernDigit(_ scalar: Unicode.Scalar) -> Unicode.Scalar? {
        switch scalar.value {
        case 0x0660...0x0669: Unicode.Scalar(scalar.value - 0x0660 + 0x30)
        case 0x06F0...0x06F9: Unicode.Scalar(scalar.value - 0x06F0 + 0x30)
        default: nil
        }
    }

    static func normalize(_ text: String) -> String {
        var scalars = String.UnicodeScalarView()
        for scalar in text.precomposedStringWithCanonicalMapping.unicodeScalars {
            if dropped.contains(where: { $0.contains(scalar.value) }) { continue }
            scalars.append(letters[scalar] ?? westernDigit(scalar) ?? scalar)
        }
        return String(scalars).lowercased()
    }

    /// An FTS5 expression built only from quoted runs of letters and digits, so user input is never syntax.
    static func matchExpression(for query: String) -> String? {
        let wordCharacters = CharacterSet.alphanumerics
        let words = normalize(query).unicodeScalars
            .split { !wordCharacters.contains($0) }
            .filter { $0.contains { !$0.properties.isDefaultIgnorableCodePoint && $0.properties.generalCategory != .nonspacingMark } }
            .prefix(32)
            .map { "\"\(String($0))\"" }
        guard !words.isEmpty else { return nil }
        return words.joined(separator: " ") + "*"
    }
}
