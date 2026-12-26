import Foundation
import Testing
@testable import OldNumberCore

@Suite struct HardeningTests {
    @Test func farFutureDatesInAPackageDoNotFreezeLaterBackups() throws {
        let scratch = try Scratch()
        let source = try memoryStore()
        _ = try source.merge(batch(message("1", text: "from the file")), into: accountA, at: .distantFuture)
        let package = scratch.path("f.oldnumber")
        try ArchiveExporter.exportArchive(store: source, accounts: [accountA], to: package, mediaRoot: scratch.url)

        let target = try memoryStore()
        _ = try ArchiveImporter.importArchive(from: package, into: target, mediaRoot: scratch.path("media"))
        let result = try target.merge(batch(message("1", text: "live edit")), into: accountA, at: .now)
        #expect(result == MergeResult(updated: 1))
        #expect(try allMessages(target).map(\.message.text) == ["live edit"])
    }

    @Test func nonFiniteNumbersAreDroppedSoExportStillWorks() throws {
        let scratch = try Scratch()
        let store = try memoryStore()
        let media = MediaInfo(duration: .infinity)
        let bad = message("1", text: nil, at: Date(timeIntervalSinceReferenceDate: .nan), kind: .voice, media: media)
        _ = try store.merge(batch(bad), into: accountA, at: day(1))
        let stored = try #require(try allMessages(store).first).message
        #expect(stored.sentAt == nil)
        #expect(stored.media?.duration == nil)
        let package = scratch.path("n.oldnumber")
        try ArchiveExporter.exportArchive(store: store, accounts: [accountA], to: package, mediaRoot: scratch.url)
        _ = try ArchiveImporter.importArchive(from: package, into: memoryStore(), mediaRoot: scratch.path("media"))
    }

    @Test func chatExportNeverReplacesAFolder() throws {
        let scratch = try Scratch()
        try scratch.write("mine", to: "folder/keep.txt")
        #expect(throws: TransferError.destinationExists) {
            try ChatExporter.writeText(store: memoryStore(), account: accountA, chatID: chatOne, to: scratch.path("folder"))
        }
        #expect(FileManager.default.fileExists(atPath: scratch.path("folder/keep.txt").path))
    }

    @Test(arguments: ["a/\u{301}/..", "/\u{301}etc", "../\u{301}x/..", "a\u{0}b", "a/", ".."])
    func pathsAreSplitTheWayTheFileSystemDoes(path: String) {
        #expect(throws: TransferError.unsafePath(path)) { try SafePaths.components(of: path) }
    }

    @Test(arguments: ["\u{1F600}", "\u{16FF0}", "\u{93E}", "x \u{E000}", String(repeating: "a ", count: 5_000)])
    func unusualSearchInputNeverThrows(query: String) throws {
        let store = try memoryStore()
        _ = try store.merge(batch(message("1")), into: accountA, at: day(1))
        _ = try store.search(query, account: nil, limit: 10)
    }
}
