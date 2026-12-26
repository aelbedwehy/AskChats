import Foundation
import Testing
@testable import AskChatsCore

/// Reads an XLSX the way another program would: unzip, then parse every part.
private func unzippedInsightBook(_ file: URL, in scratch: Scratch) throws -> [String: XMLDocument] {
    let folder = scratch.path("unzipped-\(UUID().uuidString)")
    let unzip = Process()
    unzip.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
    unzip.arguments = ["-q", file.path, "-d", folder.path]
    try unzip.run()
    unzip.waitUntilExit()
    #expect(unzip.terminationStatus == 0)
    var parts: [String: XMLDocument] = [:]
    let names = ["[Content_Types].xml", "_rels/.rels", "xl/workbook.xml", "xl/_rels/workbook.xml.rels",
                 "xl/styles.xml", "xl/worksheets/sheet1.xml"]
    for name in names {
        parts[name] = try XMLDocument(data: Data(contentsOf: folder.appendingPathComponent(name)))
    }
    return parts
}

private let insightTable = ExportTable(
    name: "Payments: all/one", columns: ["Name", "Phone", "Amount", "When", "Note"],
    rows: [
        [.text("=HYPERLINK(\"x\")"), .phone("+201000000021"), .number(1500.5),
         .date(Date(timeIntervalSince1970: 1_798_329_600)), .text("سطر\nتاني, \"quoted\" <&> _x0041_ \u{1}")],
        [.text("@cmd"), .phone("+2 =1+1"), .number(-5), .empty, .text("-2+3")],
    ])

@Suite struct InsightTableFileTests {
    @Test func csvKeepsPhonesAndStopsFormulas() {
        let data = TableFile.csv(insightTable, timeZone: .gmt)
        #expect(data.starts(with: [0xEF, 0xBB, 0xBF]))
        let text = String(decoding: data.dropFirst(3), as: UTF8.self)
        #expect(text.hasPrefix("\"Name\",\"Phone\",\"Amount\",\"When\",\"Note\"\r\n"))
        #expect(text.contains("\"'=HYPERLINK(\"\"x\"\")\",\"\t+201000000021\",1500.5,2026-12-27 00:00,"))
        #expect(text.contains("\"سطر\nتاني, \"\"quoted\"\" <&> _x0041_ \u{1}\""))
        #expect(text.contains("\"'@cmd\",\"'+2 =1+1\",-5,,\"'-2+3\"\r\n"))
    }

    @Test func xlsxIsAValidBookWithRealNumbersAndDates() throws {
        let scratch = try Scratch()
        let file = try TableFile.write(insightTable, as: .xlsx, to: scratch.path("t.xlsx"), rightToLeft: true, timeZone: .gmt)
        let parts = try unzippedInsightBook(file, in: scratch)
        let sheet = try #require(parts["xl/worksheets/sheet1.xml"])
        func nodes(_ path: String) throws -> [XMLElement] { try sheet.nodes(forXPath: path).compactMap { $0 as? XMLElement } }
        func cell(_ reference: String) throws -> XMLElement { try #require(try nodes("//*[local-name()='c'][@r='\(reference)']").first) }
        #expect(try nodes("//*[local-name()='sheetView']").first?.attribute(forName: "rightToLeft")?.stringValue == "1")
        #expect(try nodes("//*[local-name()='row']").count == 3)
        #expect(try cell("A2").stringValue == "=HYPERLINK(\"x\")")
        #expect(try nodes("//*[local-name()='f']").isEmpty)
        #expect(try cell("B2").attribute(forName: "t")?.stringValue == "inlineStr")
        #expect(try cell("B2").stringValue == "+201000000021")
        #expect(try cell("C2").attribute(forName: "t") == nil)
        #expect(try cell("C2").stringValue == "1500.5")
        #expect(try cell("D2").stringValue == "46383.00000000")
        #expect(try cell("E2").stringValue == "سطر\nتاني, \"quoted\" <&> _x005F_x0041_ ")
        #expect(try nodes("//*[local-name()='c'][@r='D3']").isEmpty)
        let name = try parts["xl/workbook.xml"]?.nodes(forXPath: "//*[local-name()='sheet']/@name").first?.stringValue
        #expect(name == "Payments allone")
        #expect(TableFile.columnName(25) == "Z" && TableFile.columnName(26) == "AA" && TableFile.columnName(701) == "ZZ")
        #expect(ZipArchive.checksum(Data("123456789".utf8)) == 0xCBF4_3926)
    }

    @Test func newFilesArePrivateAndNeverReplaceOld() throws {
        let scratch = try Scratch()
        try scratch.write("keep me", to: "t.csv")
        try FileManager.default.createSymbolicLink(at: scratch.path("t 2.csv"), withDestinationURL: scratch.path("elsewhere"))
        let written = try TableFile.write(insightTable, as: .csv, to: scratch.path("t.csv"))
        #expect(written.lastPathComponent == "t 3.csv")
        #expect(try String(contentsOf: scratch.path("t.csv"), encoding: .utf8) == "keep me")
        #expect(!FileManager.default.fileExists(atPath: scratch.path("elsewhere").path))
        let mode = try FileManager.default.attributesOfItem(atPath: written.path)[.posixPermissions] as? Int
        #expect(mode == 0o600)
    }

    @Test func buildsTablesAndContactCards() throws {
        let store = try memoryStore()
        try insightMerge(
            store, [insightMessage("p", insightCustomer, nil, 1, kind: .image)],
            contacts: [Contact(id: insightCustomer, phone: "201000000021", name: "منى; أحمد,\nEND:VCARD")])
        try insightPicture(store, "p", insightCustomer, words: insightReceipt("250", reference: "333344445555"))
        let payments = ExportTable.payments(try Payments.find(store))
        let customers = try Customers.list(store).customers
        let table = ExportTable.customers(customers)
        for built in [payments, table] { #expect(built.rows.allSatisfy { $0.count == built.columns.count }) }
        #expect(payments.rows.first?.contains(.number(250)) == true)
        #expect(payments.rows.first?.contains(.phone("+201000000021")) == true)
        #expect(table.columns.contains("Paid EGP") && table.rows.first?.contains(.number(250)) == true)
        #expect(ExportTable.customers([]).columns.contains("Paid EGP"))

        let cards = customers.compactMap(ContactCard.init)
        #expect(ExportTable.contacts(cards).rows.first?.last == .phone("+201000000021"))
        let long = ContactCard(name: String(repeating: "محمد ", count: 30), phone: "201000000022")
        let text = String(decoding: VCard.data(cards + [long]), as: UTF8.self)
        #expect(text.components(separatedBy: "\r\nEND:VCARD\r\n").count == 3)
        #expect(text.contains("FN:منى\\; أحمد\\,\\nEND:VCARD\r\n"))
        #expect(text.contains("TEL;TYPE=CELL:+201000000021\r\n"))
        #expect(text.components(separatedBy: "\r\n").allSatisfy { $0.utf8.count <= 75 })
        #expect(text.replacingOccurrences(of: "\r\n ", with: "").contains(long.name!))
    }
}
