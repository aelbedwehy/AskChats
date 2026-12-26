import Foundation
import Testing
@testable import OldNumberCore

/// An archive with two accounts, edits, a deletion, reactions, names and one media file.
struct SampleArchive {
    let scratch: Scratch
    let store: ArchiveStore
    var mediaRoot: URL { scratch.path("media") }
    var package: URL { scratch.path("backup.oldnumber") }

    init() throws {
        scratch = try Scratch()
        store = try memoryStore()
        try scratch.write("picture bytes", to: "media/201000000001/pic.jpg")
        let media = MediaInfo(mimeType: "image/jpeg", fileName: "pic.jpg", archivedPath: "201000000001/pic.jpg")
        let first = PullBatch(
            contacts: [Contact(id: chatOne, phone: "201000000011", name: "منى")],
            chats: [Chat(id: chatOne, kind: .person, name: "منى", isArchived: true)],
            messages: [
                message("1", text: "draft"), message("2", text: "to be deleted"),
                message("3", text: nil, at: nil, kind: .image, media: media),
                message("4", text: "سطر\nثاني", at: day(0.123456789), sender: chatOne),
            ],
            reactions: [Reaction(message: MessageKey(chatID: chatOne, stanzaID: "1"), senderID: "me", emoji: "👍")])
        _ = try store.merge(first, into: accountA, at: day(1))
        let changes = batch(message("1", text: "final", edited: true), message("2", text: nil, kind: .deleted, deleted: true))
        _ = try store.merge(changes, into: accountA, at: day(2))
        _ = try store.merge(batch(message("b1", text: "other number")), into: accountB, at: day(2))
        try store.setLabel("Shop", for: accountA)
        let run = try store.beginRun(account: accountA, sourceID: "test", at: day(2))
        try store.finishRun(run, result: MergeResult(), error: nil, at: day(2))
    }

    @discardableResult
    func export(accounts: [AccountID] = [accountA, accountB]) throws -> ExportReport {
        try ArchiveExporter.exportArchive(store: store, accounts: accounts, to: package, mediaRoot: mediaRoot)
    }
}

/// Messages without their row numbers, which differ between databases.
func contents(_ store: ArchiveStore, _ account: AccountID) throws -> [String] {
    try allMessages(store, account).map { "\($0.message) \($0.reactions)" }
}

@Suite struct TransferTests {
    @Test func exportThenImportRestoresEverything() throws {
        let sample = try SampleArchive()
        let report = try sample.export()
        #expect(report.missingMedia == 0)

        let manifest = try ArchiveImporter.inspect(url: sample.package)
        #expect(manifest == report.manifest)
        #expect(manifest.appName == "OldNumber")
        #expect(manifest.formatVersion == 1)
        #expect(manifest.accounts.map(\.id) == [accountA, accountB])
        #expect(manifest.accounts[0].counts == .init(contacts: 1, chats: 1, messages: 4, edits: 1, reactions: 1))

        let target = try memoryStore()
        let root = sample.scratch.path("restored-media")
        let result = try ArchiveImporter.importArchive(from: sample.package, into: target, mediaRoot: root)
        #expect(result == MergeResult(added: 5))
        for account in [accountA, accountB] {
            #expect(try contents(target, account) == contents(sample.store, account))
        }
        let summaries = try target.accounts()
        #expect(summaries.map(\.label) == ["Shop", nil])
        #expect(summaries[0].lastBackupAt == day(2))
        #expect(try target.chats(account: accountA, nameFilter: "").first?.chat.isArchived == true)
        let edited = try #require(try allMessages(target).first { $0.message.key.stanzaID == "1" })
        #expect(try target.editHistory(messageRowID: edited.rowID).map(\.text) == ["draft"])
        #expect(try String(contentsOf: root.appendingPathComponent("201000000001/pic.jpg"), encoding: .utf8) == "picture bytes")
    }

    @Test func importingTwiceAddsNothing() throws {
        let sample = try SampleArchive()
        try sample.export()
        let target = try memoryStore()
        let root = sample.scratch.path("restored-media")
        _ = try ArchiveImporter.importArchive(from: sample.package, into: target, mediaRoot: root)
        let second = try ArchiveImporter.importArchive(from: sample.package, into: target, mediaRoot: root)
        let same = try ArchiveImporter.importArchive(from: sample.package, into: sample.store, mediaRoot: sample.mediaRoot)
        #expect(second == MergeResult())
        #expect(same == MergeResult())
        let edited = try #require(try allMessages(target).first { $0.message.key.stanzaID == "1" })
        #expect(try target.editHistory(messageRowID: edited.rowID).count == 1)
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("201000000001").path) == ["pic.jpg"])
    }

    @Test func importingOverANewerArchiveLosesNothing() throws {
        let sample = try SampleArchive()
        try sample.export()
        let newer = batch(message("1", text: "newest", edited: true), message("9", text: "only here", at: day(9)))
        _ = try sample.store.merge(newer, into: accountA, at: day(20))
        let removed = PullBatch(reactions: [Reaction(message: MessageKey(chatID: chatOne, stanzaID: "1"), senderID: "me", emoji: "")])
        _ = try sample.store.merge(removed, into: accountA, at: day(20))
        let named = PullBatch(chats: [Chat(id: chatOne, kind: .person, name: "Mona New")])
        _ = try sample.store.merge(named, into: accountA, at: day(20))
        let before = try contents(sample.store, accountA)

        let result = try ArchiveImporter.importArchive(from: sample.package, into: sample.store, mediaRoot: sample.mediaRoot)
        #expect(result == MergeResult())
        #expect(try contents(sample.store, accountA) == before)
        #expect(try sample.store.chats(account: accountA, nameFilter: "").first?.chat.name == "Mona New")
    }

    @Test func differentFileAtTheSamePathIsNotOverwritten() throws {
        let sample = try SampleArchive()
        try sample.export()
        let root = sample.scratch.path("restored-media")
        try sample.scratch.write("something else", to: "restored-media/201000000001/pic.jpg")
        let target = try memoryStore()
        for _ in 1...2 {
            _ = try ArchiveImporter.importArchive(from: sample.package, into: target, mediaRoot: root)
        }
        let original = root.appendingPathComponent("201000000001/pic.jpg")
        #expect(try String(contentsOf: original, encoding: .utf8) == "something else")
        let path = try #require(try allMessages(target).compactMap(\.message.media?.archivedPath).first)
        #expect(path == "201000000001/pic-imported-1.jpg")
        #expect(try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8) == "picture bytes")
    }

    @Test func missingMediaIsReportedAndDoesNotStopTheExport() throws {
        let sample = try SampleArchive()
        try FileManager.default.removeItem(at: sample.mediaRoot.appendingPathComponent("201000000001/pic.jpg"))
        #expect(try sample.export().missingMedia == 1)
    }

    @Test func exportReplacesAnEarlierPackageButNothingElse() throws {
        let sample = try SampleArchive()
        try sample.export()
        try sample.export(accounts: [accountB])
        #expect(try ArchiveImporter.inspect(url: sample.package).accounts.map(\.id) == [accountB])

        let other = try sample.scratch.write("mine", to: "notes.txt")
        #expect(throws: TransferError.destinationExists) {
            try ArchiveExporter.exportArchive(store: sample.store, accounts: [accountB], to: other, mediaRoot: sample.mediaRoot)
        }
        #expect(try String(contentsOf: other, encoding: .utf8) == "mine")
    }
}
