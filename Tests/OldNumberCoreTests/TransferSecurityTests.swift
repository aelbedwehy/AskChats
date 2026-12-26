import Foundation
import Testing
@testable import OldNumberCore

@Suite struct TransferSecurityTests {
    private let messagesFile = "accounts/201000000001/messages.jsonl"

    private func rewrite(_ sample: SampleArchive, _ name: String, _ change: (String) -> String) throws {
        let file = sample.package.appendingPathComponent(name)
        let text = try String(contentsOf: file, encoding: .utf8)
        let changed = change(text)
        #expect(changed != text)
        try Data(changed.utf8).write(to: file)
    }

    private func expectRejected(_ sample: SampleArchive, sourceLocation: SourceLocation = #_sourceLocation) throws {
        let target = try memoryStore()
        #expect(throws: TransferError.self, sourceLocation: sourceLocation) {
            try ArchiveImporter.importArchive(from: sample.package, into: target, mediaRoot: sample.scratch.path("in"))
        }
        #expect(try target.accounts().isEmpty, "nothing may be written", sourceLocation: sourceLocation)
    }

    @Test(arguments: ["../escape.jpg", "/etc/hosts", "a/../../b", "a//b", "./a", ""])
    func unsafeArchivedPathsAreRejected(path: String) throws {
        let sample = try SampleArchive()
        try sample.export()
        let escaped = path.replacingOccurrences(of: "/", with: "\\/")
        try rewrite(sample, messagesFile) {
            $0.replacingOccurrences(of: "\"archivedPath\":\"201000000001\\/pic.jpg\"", with: "\"archivedPath\":\"\(escaped)\"")
        }
        try expectRejected(sample)
    }

    @Test(arguments: ["media/201000000001/pic.jpg", "media/201000000001", "accounts/201000000001/chats.jsonl", "manifest.json"])
    func symlinksInThePackageAreRejected(name: String) throws {
        let sample = try SampleArchive()
        try sample.export()
        let victim = sample.package.appendingPathComponent(name)
        let outside = sample.scratch.path("outside-\(victim.lastPathComponent)")
        try FileManager.default.moveItem(at: victim, to: outside)
        try FileManager.default.createSymbolicLink(at: victim, withDestinationURL: outside)
        try expectRejected(sample)
    }

    @Test func symlinkInTheMediaFolderIsNotWrittenThrough() throws {
        let sample = try SampleArchive()
        try sample.export()
        let root = sample.scratch.path("in")
        let elsewhere = sample.scratch.path("elsewhere")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: elsewhere, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: root.appendingPathComponent("201000000001"), withDestinationURL: elsewhere)
        #expect(throws: TransferError.self) {
            try ArchiveImporter.importArchive(from: sample.package, into: memoryStore(), mediaRoot: root)
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: elsewhere.path).isEmpty)
    }

    @Test func exportNeverFollowsAPathOutOfTheMediaFolder() throws {
        let sample = try SampleArchive()
        try sample.scratch.write("private", to: "private.txt")
        let media = MediaInfo(archivedPath: "../private.txt")
        _ = try sample.store.merge(batch(message("x", text: nil, kind: .document, media: media)), into: accountA, at: day(3))
        #expect(try sample.export().missingMedia == 1)
        let leaked = sample.package.appendingPathComponent("private.txt")
        #expect(!FileManager.default.fileExists(atPath: leaked.path))
    }

    @Test func unknownVersionIsRejected() throws {
        let sample = try SampleArchive()
        try sample.export()
        try rewrite(sample, "manifest.json") { $0.replacingOccurrences(of: "\"formatVersion\":1", with: "\"formatVersion\":2") }
        #expect(throws: TransferError.unsupportedVersion(2)) { try ArchiveImporter.inspect(url: sample.package) }
        try expectRejected(sample)
    }

    @Test(arguments: ["../../x", "12", "20100000000a"])
    func badAccountIDIsRejected(id: String) throws {
        let sample = try SampleArchive()
        try sample.export()
        try rewrite(sample, "manifest.json") { $0.replacingOccurrences(of: accountB.rawValue, with: id) }
        try expectRejected(sample)
    }

    @Test func badLineIsReportedWithFileAndNumber() throws {
        let sample = try SampleArchive()
        try sample.export()
        try rewrite(sample, messagesFile) { text in
            var lines = text.split(separator: "\n").map(String.init)
            lines[2] = "{not json"
            return lines.joined(separator: "\n") + "\n"
        }
        let error = #expect(throws: TransferError.self) {
            try ArchiveImporter.importArchive(from: sample.package, into: memoryStore(), mediaRoot: sample.scratch.path("in"))
        }
        guard case .badLine(let file, let line, _) = error else {
            Issue.record("expected a bad line, got \(String(describing: error))")
            return
        }
        #expect(file == messagesFile)
        #expect(line == 3)
        try expectRejected(sample)
    }

    @Test func truncatedFileIsRejected() throws {
        let sample = try SampleArchive()
        try sample.export()
        try rewrite(sample, messagesFile) { $0.split(separator: "\n").dropLast().joined(separator: "\n") + "\n" }
        try expectRejected(sample)
    }

    @Test func somethingThatIsNotAPackageIsRejected() throws {
        let scratch = try Scratch()
        let file = try scratch.write("hello", to: "x.oldnumber")
        #expect(throws: TransferError.notAPackage) { try ArchiveImporter.inspect(url: file) }
        #expect(throws: TransferError.notAPackage) { try ArchiveImporter.inspect(url: scratch.url) }
    }
}
