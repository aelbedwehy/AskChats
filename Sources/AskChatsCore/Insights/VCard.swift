import Foundation

/// vCard 3.0, which iPhone, Android, Google Contacts and Mac Contacts all import.
public enum VCard {
    private static let lineBytes = 75

    public static func data(_ cards: [ContactCard]) -> Data {
        let lines = cards.flatMap { card -> [String] in
            let phone = "+" + card.phone.filter { $0.isASCII && $0.isNumber }
            let name = escaped(card.name.nonEmpty ?? phone)
            return ["BEGIN:VCARD", "VERSION:3.0", "N:;\(name);;;", "FN:\(name)", "TEL;TYPE=CELL:\(phone)", "END:VCARD"]
        }
        return Data(lines.map { folded($0) + "\r\n" }.joined().utf8)
    }

    /// Returns where the file is; an existing file is never replaced.
    @discardableResult
    public static func write(_ cards: [ContactCard], to url: URL) throws -> URL {
        try NewFile.write(data(cards), to: url)
    }

    /// A name from a chat must not be able to add fields or cards.
    private static func escaped(_ text: String) -> String {
        var result = ""
        for character in text {
            if character.isNewline { result += "\\n"; continue }
            if "\\;,".contains(character) { result += "\\" }
            if !character.unicodeScalars.contains(where: { $0.value < 0x20 }) { result.append(character) }
        }
        return result
    }

    /// Long lines go on with a leading space, without cutting a letter in half.
    private static func folded(_ line: String) -> String {
        var result = "", length = 0
        for scalar in line.unicodeScalars {
            let size = String(scalar).utf8.count
            if length + size > lineBytes {
                result += "\r\n "
                length = 1
            }
            result.unicodeScalars.append(scalar)
            length += size
        }
        return result
    }
}
