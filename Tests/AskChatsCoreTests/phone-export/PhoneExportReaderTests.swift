import Foundation
import Testing
@testable import AskChatsCore

@Suite struct PhoneExportReaderTests {
    private typealias F = PhoneExportFixtures

    @Test func opensZipFolderAndText() throws {
        let world = try PhoneExportWorld()
        let zip = try PhoneExport.open(world.zip(F.android, files: [F.photoName: F.photo]))
        #expect(zip.fileChatName == "Omar Test" && zip.text == F.android)
        #expect(zip.fileNames == [F.photoName])
        #expect(try zip.data(of: F.photoName) == F.photo)
        #expect(try zip.data(of: "missing.jpg") == nil)

        let folder = world.scratch.path("WhatsApp Chat - Omar Test")
        try world.scratch.write(F.android, to: "WhatsApp Chat - Omar Test/_chat.txt")
        try world.scratch.write("a document", to: "WhatsApp Chat - Omar Test/notes.txt")
        let opened = try PhoneExport.open(folder)
        #expect(opened.fileChatName == "Omar Test" && opened.text == F.android && opened.fileNames == ["notes.txt"])

        let text = try PhoneExport.open(world.text(F.android, named: "دردشة واتساب مع أحمد تجربة (1).txt"))
        #expect(text.fileChatName == "أحمد تجربة" && text.fileNames.isEmpty)
    }

    @Test func opensACompressedZipAndCleansUp() throws {
        let world = try PhoneExportWorld()
        let long = String(repeating: F.android, count: 2000)
        try world.scratch.write(long, to: "in/_chat.txt")
        let zip = world.scratch.path("WhatsApp Chat with Omar Test.zip")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        process.arguments = ["-q", "-j", zip.path, world.scratch.path("in/_chat.txt").path]
        try process.run()
        process.waitUntilExit()
        #expect(try PhoneExport.open(zip).text == long)
        let left = try FileManager.default.contentsOfDirectory(atPath: FileManager.default.temporaryDirectory.path)
        #expect(!left.contains { $0.hasPrefix("askchats-export-") })
    }

    private func zip(_ entries: [PhoneExportZipEntry]) throws -> (PhoneExportWorld, URL) {
        let world = try PhoneExportWorld()
        let url = world.scratch.path("chat.zip")
        let chat = PhoneExportZipEntry(name: "_chat.txt", data: Data(F.android.utf8))
        try PhoneExportZipWriter.write([chat] + entries, to: url)
        return (world, url)
    }

    @Test(arguments: ["../escape.jpg", "/etc/hosts", "a/../../b.jpg", "a\\..\\b.jpg"])
    func traversalIsRefused(name: String) throws {
        let (world, url) = try zip([PhoneExportZipEntry(name: name, data: F.photo)])
        #expect(throws: PhoneExportError.unsafeArchive) { try PhoneExport.open(url) }
        _ = world
    }

    @Test func linksAreRefused() throws {
        let (world, url) = try zip([PhoneExportZipEntry(name: "a.jpg", data: Data("/etc/hosts".utf8), mode: 0o120755)])
        #expect(throws: PhoneExportError.unsafeArchive) { try PhoneExport.open(url) }
        let folder = world.scratch.path("folder")
        try world.scratch.write(F.android, to: "folder/_chat.txt")
        try FileManager.default.createSymbolicLink(
            at: folder.appendingPathComponent("a.jpg"), withDestinationURL: URL(fileURLWithPath: "/etc/hosts"))
        #expect(throws: PhoneExportError.unsafeArchive) { try PhoneExport.open(folder) }
    }

    @Test func limitsHold() throws {
        let (world, url) = try zip([PhoneExportZipEntry(name: "a.jpg", data: F.photo)])
        #expect(throws: PhoneExportError.tooLarge) { try PhoneExport.open(url, limits: ExportLimits(files: 1)) }
        #expect(throws: PhoneExportError.tooLarge) { try PhoneExport.open(url, limits: ExportLimits(bytes: 100)) }
        #expect(throws: PhoneExportError.tooLarge) { try PhoneExport.open(url, limits: ExportLimits(textBytes: 10)) }
        _ = world
    }

    @Test func aFileLargerThanDeclaredIsRefused() throws {
        let (world, url) = try zip([PhoneExportZipEntry(name: "a.jpg", data: F.photo, declaredSize: 3)])
        let export = try PhoneExport.open(url)
        #expect(throws: PhoneExportError.damaged) { try export.data(of: "a.jpg") }
        _ = world
    }

    @Test func otherFilesAreRefused() throws {
        let world = try PhoneExportWorld()
        #expect(throws: PhoneExportError.damaged) {
            try PhoneExport.open(world.scratch.write("not a zip at all, only words", to: "x.zip"))
        }
        #expect(throws: PhoneExportError.notAnExport) { try PhoneExport.open(world.scratch.write("x", to: "x.pdf")) }
        #expect(throws: PhoneExportError.notAnExport) {
            try PhoneExportPreview.make(world.text("shopping list"), store: world.store)
        }
    }

    @Test(arguments: [
        ("WhatsApp Chat with Omar", "Omar"), ("WhatsApp Chat - Omar Test", "Omar Test"),
        ("محادثة واتساب مع المحل", "المحل"), ("WhatsApp Chat with +20 100 000 0009", "+20 100 000 0009"),
    ])
    func chatNames(file: String, name: String) {
        #expect(PhoneExport.chatName(fromFileName: file) == name)
    }
}
