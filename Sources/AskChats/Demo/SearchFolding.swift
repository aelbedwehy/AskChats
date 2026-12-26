import Foundation

/// Case and Arabic spelling folding for the demo search. The real archive has its own.
enum SearchFolding {
    private static let replacements: [Unicode.Scalar: Unicode.Scalar] = [
        "أ": "ا", "إ": "ا", "آ": "ا", "ى": "ي", "ة": "ه",
    ]

    static func fold(_ text: String) -> String {
        var scalars = String.UnicodeScalarView()
        for scalar in text.lowercased().unicodeScalars {
            // Tashkeel and tatweel.
            if (0x064B...0x065F).contains(scalar.value) || scalar.value == 0x0640 { continue }
            scalars.append(replacements[scalar] ?? scalar)
        }
        return String(scalars).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
