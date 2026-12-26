import Foundation

extension TableFile {
    /// What a spreadsheet would run as a formula when a cell starts with it.
    private static let formulaStarts: Set<Unicode.Scalar> = ["=", "+", "-", "@", "\t", "\r", "\n", "＝", "＋", "－", "＠"]

    /// UTF-8 with a byte order mark, which Excel needs to show Arabic.
    public static func csv(_ table: ExportTable, timeZone: TimeZone = .current) -> Data {
        let dates = DateFormatter()
        dates.locale = Locale(identifier: "en_US_POSIX")
        dates.calendar = Calendar(identifier: .gregorian)
        dates.timeZone = timeZone
        dates.dateFormat = "yyyy-MM-dd HH:mm"
        var lines = [table.columns.map(guarded).joined(separator: ",")]
        for row in table.rows {
            lines.append(row.map { field($0, dates) }.joined(separator: ","))
        }
        return Data(("\u{FEFF}" + lines.joined(separator: "\r\n") + "\r\n").utf8)
    }

    private static func field(_ cell: ExportCell, _ dates: DateFormatter) -> String {
        switch cell {
        case .text(let text): guarded(text)
        case .phone(let phone): isPhone(phone) ? quoted("\t" + phone) : guarded(phone)
        case .number(let number): "\(number)"
        case .date(let date): dates.string(from: date)
        case .empty: ""
        }
    }

    /// A leading tab keeps a real number readable and stops it being read as a sum.
    private static func isPhone(_ text: String) -> Bool {
        let digits = text.first == "+" ? text.dropFirst() : text[...]
        return !digits.isEmpty && digits.allSatisfy { $0.isASCII && ($0.isNumber || $0 == " ") }
    }

    private static func guarded(_ text: String) -> String {
        let isRisky = text.unicodeScalars.first.map(formulaStarts.contains) ?? false
        return quoted(isRisky ? "'" + text : text)
    }

    /// Every text is quoted, so no separator inside it can start a new cell.
    private static func quoted(_ text: String) -> String {
        "\"" + text.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
