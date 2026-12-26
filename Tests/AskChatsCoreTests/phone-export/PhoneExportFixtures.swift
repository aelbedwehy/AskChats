import Foundation
import zlib
@testable import AskChatsCore

/// Invented exports in the forms WhatsApp writes them.
enum PhoneExportFixtures {
    static let lrm = "\u{200E}", rlm = "\u{200F}", narrow = "\u{202F}"

    static let iPhone = [
        "[26/12/2026, 10:15:30\(narrow)PM] Omar Test: \(lrm)Messages and calls are end-to-end encrypted.",
        "[26/12/2026, 10:16:00\(narrow)PM] Omar Test: hello",
        "[26/12/2026, 10:17:05\(narrow)PM] Shop Owner: two lines",
        "second line: still the same message",
        "\(lrm)[26/12/2026, 10:18:00\(narrow)PM] Omar Test: \(lrm)<attached: 00000012-PHOTO-2026-12-26-22-18-00.jpg>",
    ].joined(separator: "\r\n") + "\r\n"

    static let android = """
        26/12/2026, 10:15 pm - Messages and calls are end-to-end encrypted. Tap to learn more.
        26/12/2026, 10:16 pm - Omar Test: hello
        26/12/2026, 10:17 pm - Shop Owner: welcome
        26/12/2026, 10:18 pm - Omar Test: IMG-20261226-WA0001.jpg (file attached)
        the receipt

        """

    static let androidWithoutMedia = """
        26/12/2026, 10:15 pm - Messages and calls are end-to-end encrypted. Tap to learn more.
        26/12/2026, 10:16 pm - Omar Test: hello
        26/12/2026, 10:17 pm - Shop Owner: welcome
        26/12/2026, 10:18 pm - Omar Test: <Media omitted>
        the receipt

        """

    static let arabic = [
        "٢٦\(rlm)/١٢\(rlm)/٢٠٢٦، ١٠:١٥ ص - \(rlm)الرسائل والمكالمات مشفرة تمامًا بين الطرفين.",
        "٢٦\(rlm)/١٢\(rlm)/٢٠٢٦، ١٠:١٦ م - أحمد تجربة: \(rlm)IMG-20261226-WA0002.jpg (الملف مرفق)",
        "٢٧\(rlm)/١٢\(rlm)/٢٠٢٦، ١٢:٠٥ ص - المحل: <تم استبعاد الوسائط>",
        "٢٧\(rlm)/١٢\(rlm)/٢٠٢٦، ١:٠٠ م - أحمد تجربة: تم حذف هذه الرسالة",
        "٢٧\(rlm)/١٢\(rlm)/٢٠٢٦، ١:٠١ م - المحل: تمام <تم تعديل هذه الرسالة>",
    ].joined(separator: "\n")

    static let photo = Data("not really a picture".utf8)
    static let photoName = "IMG-20261226-WA0001.jpg"
}

/// Writes zip files with stored entries, including ones a well-behaved tool would never make.
struct PhoneExportZipEntry {
    var name: String
    var data: Data
    /// A Unix file type and mode.
    var mode = 0o100600
    var declaredSize: Int?
}

enum PhoneExportZipWriter {
    static func write(_ entries: [PhoneExportZipEntry], to url: URL) throws {
        var body = Data(), list = Data()
        for entry in entries {
            let name = Data(entry.name.utf8)
            let checksum = entry.data.withUnsafeBytes { crc32(0, $0.bindMemory(to: UInt8.self).baseAddress, uInt($0.count)) }
            let offset = body.count
            let size = entry.declaredSize ?? entry.data.count
            body += le(0x0403_4b50, 4) + le(20, 2) + le(0, 8) + le(Int(checksum), 4)
            body += le(entry.data.count, 4) + le(size, 4) + le(name.count, 2) + le(0, 2)
            body += name + entry.data
            list += le(0x0201_4b50, 4) + le(0x0314, 2) + le(20, 2) + le(0, 8) + le(Int(checksum), 4)
            list += le(entry.data.count, 4) + le(size, 4) + le(name.count, 2) + le(0, 8)
            list += le(entry.mode << 16, 4) + le(offset, 4) + name
        }
        var zip = body + list
        zip += le(0x0605_4b50, 4) + le(0, 4) + le(entries.count, 2) + le(entries.count, 2)
        zip += le(list.count, 4) + le(body.count, 4) + le(0, 2)
        try zip.write(to: url)
    }

    private static func le(_ value: Int, _ count: Int) -> Data {
        Data((0..<count).map { UInt8(truncatingIfNeeded: value >> (8 * $0)) })
    }
}

/// A scratch folder, an archive and a media folder for one test.
struct PhoneExportWorld {
    let scratch: Scratch
    let store: ArchiveStore
    let media: MediaFolder
    let zone = TimeZone(identifier: "Africa/Cairo")!

    init() throws {
        scratch = try Scratch()
        store = try memoryStore()
        media = MediaFolder(root: scratch.path("media"))
    }

    func text(_ content: String, named name: String = "WhatsApp Chat with Omar Test.txt") throws -> URL {
        try scratch.write(content, to: "\(UUID().uuidString)/\(name)")
    }

    func zip(_ content: String, files: [String: Data] = [:], named name: String = "WhatsApp Chat with Omar Test.zip") throws -> URL {
        let folder = scratch.path(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(name)
        let entries = [PhoneExportZipEntry(name: "_chat.txt", data: Data(content.utf8))]
            + files.map { PhoneExportZipEntry(name: $0.key, data: $0.value) }
        try PhoneExportZipWriter.write(entries, to: url)
        return url
    }

    @discardableResult
    func importExport(
        _ url: URL, into account: AccountID = accountA, owner: String? = "Shop Owner",
        change: (inout PhoneExportChoices) -> Void = { _ in }
    ) throws -> PhoneExportImportResult {
        let preview = try PhoneExportPreview.make(url, store: store, timeZone: zone)
        var choices = preview.suggestion
        choices.account = account
        choices.ownerName = owner
        change(&choices)
        return try PhoneExportImporter.run(preview, choices: choices, store: store, mediaFolder: media)
    }

    func messages(_ chatID: String) throws -> [Message] {
        try allMessages(store, accountA, chat: chatID).map(\.message)
    }

    /// The moment a clock in the export's zone showed.
    func date(_ day: Int, _ hour: Int, _ minute: Int, _ second: Int = 0) -> Date {
        ExportLocalTime(year: 2026, month: 12, day: day, hour: hour, minute: minute, second: second).date(in: zone)!
    }
}
