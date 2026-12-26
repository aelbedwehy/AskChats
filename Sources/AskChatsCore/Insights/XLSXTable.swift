import Foundation

extension TableFile {
    /// Cell styles, in the order `styles.xml` lists them.
    private enum Style: Int { case plain, header, date, amount, text, whole }

    private static let cellLimit = 32_767
    private static let main = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
    private static let relations = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
    private static let package = "http://schemas.openxmlformats.org/package/2006"
    private static let kind = "application/vnd.openxmlformats-officedocument.spreadsheetml"
    private static let header = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n"

    /// One sheet with a bold first row. Texts are inline, numbers and dates are real ones.
    public static func xlsx(_ table: ExportTable, rightToLeft: Bool = false, timeZone: TimeZone = .current) -> Data {
        let parts: [(String, String)] = [
            ("[Content_Types].xml", """
                <Types xmlns="\(package)/content-types">\
                <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>\
                <Default Extension="xml" ContentType="application/xml"/>\
                <Override PartName="/xl/workbook.xml" ContentType="\(kind).sheet.main+xml"/>\
                <Override PartName="/xl/styles.xml" ContentType="\(kind).styles+xml"/>\
                <Override PartName="/xl/worksheets/sheet1.xml" ContentType="\(kind).worksheet+xml"/></Types>
                """),
            ("_rels/.rels", """
                <Relationships xmlns="\(package)/relationships">\
                <Relationship Id="rId1" Type="\(relations)/officeDocument" Target="xl/workbook.xml"/></Relationships>
                """),
            ("xl/workbook.xml", """
                <workbook xmlns="\(main)" xmlns:r="\(relations)"><sheets>\
                <sheet name="\(escaped(sheetName(table.name)))" sheetId="1" r:id="rId1"/></sheets></workbook>
                """),
            ("xl/_rels/workbook.xml.rels", """
                <Relationships xmlns="\(package)/relationships">\
                <Relationship Id="rId1" Type="\(relations)/worksheet" Target="worksheets/sheet1.xml"/>\
                <Relationship Id="rId2" Type="\(relations)/styles" Target="styles.xml"/></Relationships>
                """),
            ("xl/styles.xml", styles),
            ("xl/worksheets/sheet1.xml", sheet(table, rightToLeft: rightToLeft, timeZone: timeZone)),
        ]
        return ZipArchive.make(parts.map { (name: $0.0, data: Data((header + $0.1).utf8)) })
    }

    private static var styles: String {
        let formats = [0, 0, 164, 4, 49, 3]
        let cells = formats.enumerated().map { index, format in
            "<xf numFmtId=\"\(format)\" fontId=\"\(index == Style.header.rawValue ? 1 : 0)\" fillId=\"0\" borderId=\"0\" xfId=\"0\""
                + (format == 0 ? "" : " applyNumberFormat=\"1\"") + (index == 1 ? " applyFont=\"1\"" : "") + "/>"
        }.joined()
        return """
            <styleSheet xmlns="\(main)"><numFmts count="1"><numFmt numFmtId="164" formatCode="yyyy-mm-dd hh:mm"/></numFmts>\
            <fonts count="2"><font><sz val="11"/><name val="Calibri"/></font>\
            <font><b/><sz val="11"/><name val="Calibri"/></font></fonts>\
            <fills count="2"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill></fills>\
            <borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>\
            <cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>\
            <cellXfs count="\(formats.count)">\(cells)</cellXfs>\
            <cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles></styleSheet>
            """
    }

    private static func sheet(_ table: ExportTable, rightToLeft: Bool, timeZone: TimeZone) -> String {
        var rows = row(1, table.columns.map { inline($0, .header) })
        for (index, cells) in table.rows.enumerated() {
            rows += row(index + 2, cells.map { cell($0, timeZone) })
        }
        let width = max(table.columns.count, 1)
        return """
            <worksheet xmlns="\(main)"><sheetViews><sheetView workbookViewId="0"\(rightToLeft ? " rightToLeft=\"1\"" : "")>\
            <pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/></sheetView></sheetViews>\
            <sheetFormatPr defaultRowHeight="15"/><cols><col min="1" max="\(width)" width="20" customWidth="1"/></cols>\
            <sheetData>\(rows)</sheetData></worksheet>
            """
    }

    /// `body` holds each cell without its reference, which is added here.
    private static func row(_ number: Int, _ cells: [String]) -> String {
        let written = cells.enumerated().map { index, body in
            body.isEmpty ? "" : "<c r=\"\(columnName(index))\(number)\"\(body)</c>"
        }.joined()
        return "<row r=\"\(number)\">\(written)</row>"
    }

    static func columnName(_ index: Int) -> String {
        var rest = index, name = ""
        repeat {
            name = String(Unicode.Scalar(UInt8(65 + rest % 26))) + name
            rest = rest / 26 - 1
        } while rest >= 0
        return name
    }

    private static func cell(_ cell: ExportCell, _ timeZone: TimeZone) -> String {
        switch cell {
        case .text(let text): inline(text, .plain)
        case .phone(let phone): inline(phone, .text)
        case .number(let number): " s=\"\(style(of: number).rawValue)\"><v>\(number)</v>"
        case .date(let date): " s=\"\(Style.date.rawValue)\"><v>\(serial(date, timeZone))</v>"
        case .empty: ""
        }
    }

    /// Counts stay counts; money with piasters shows both digits.
    private static func style(of number: Decimal) -> Style {
        var value = number, rounded = Decimal()
        NSDecimalRound(&rounded, &value, 0, .plain)
        return rounded == number ? .whole : .amount
    }

    private static func inline(_ text: String, _ style: Style) -> String {
        " s=\"\(style.rawValue)\" t=\"inlineStr\"><is><t xml:space=\"preserve\">\(escaped(text))</t></is>"
    }

    /// Days since 30 December 1899 as wall-clock time, which is how spreadsheets keep dates.
    static func serial(_ date: Date, _ timeZone: TimeZone) -> String {
        let local = date.timeIntervalSince1970 + Double(timeZone.secondsFromGMT(for: date))
        return String(format: "%.8f", locale: Locale(identifier: "en_US_POSIX"), local / 86_400 + 25_569)
    }

    private static func sheetName(_ name: String) -> String {
        let clean = name.filter { !"[]:*?/\\'".contains($0) }
        return clean.isEmpty ? "Sheet1" : String(clean.prefix(31))
    }

    /// Message text can hold anything, so characters XML cannot carry are dropped.
    private static func escaped(_ text: String) -> String {
        var result = ""
        for scalar in String(text.prefix(cellLimit)).unicodeScalars {
            switch scalar {
            case "&": result += "&amp;"
            case "<": result += "&lt;"
            case ">": result += "&gt;"
            case "\"": result += "&quot;"
            case "\r": result += "&#13;"
            case "\t", "\n": result.unicodeScalars.append(scalar)
            default:
                if scalar.value >= 0x20, scalar.value != 0xFFFE, scalar.value != 0xFFFF { result.unicodeScalars.append(scalar) }
            }
        }
        // Excel reads "_x0041_" as an escaped letter unless its first underscore is escaped itself.
        return result.replacingOccurrences(of: "_(?=x[0-9A-Fa-f]{4}_)", with: "_x005F_", options: .regularExpression)
    }
}
