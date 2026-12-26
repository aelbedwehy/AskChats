import Foundation
import Testing
@testable import AskChatsCore

@Suite struct SyncModeTests {
    @Test func aNewNumberIsAskedAbout() throws {
        let store = try memoryStore()
        #expect(try store.mode(for: accountA) == .ask)
        #expect(try BackupApproval.standing(for: accountA, in: store) == nil)
    }

    @Test func onlyAnAutomaticNumberHasAStandingYes() throws {
        let store = try memoryStore()
        try store.setMode(.automatic, for: accountA)
        try store.setMode(.never, for: accountB)
        #expect(try BackupApproval.standing(for: accountA, in: store)?.account == accountA)
        #expect(try BackupApproval.standing(for: accountB, in: store) == nil)
        #expect(try store.accounts().map(\.mode) == [.automatic, .never])
    }

    @Test func aNumberThatIsOffIsNotReadEvenWithAYes() async throws {
        let store = try memoryStore()
        try store.setMode(.never, for: accountA)
        let reader = CountingReader(live: accountA)
        await #expect(throws: BackupError.numberIsOff(accountA)) {
            try await BackupEngine(store: store).run(reader, sourceID: "t", approval: BackupApproval(userApproved: accountA))
        }
        #expect(await reader.pulls == 0)
    }
}

private actor CountingReader: SourceReader {
    let live: AccountID
    private(set) var pulls = 0
    init(live: AccountID) { self.live = live }
    func currentAccount() -> AccountID { live }
    func pull(options: PullOptions, into sink: any PullSink) async throws { pulls += 1 }
}

@Suite struct RemovalTests {
    private let chatTwo = "201000000022@c.us"

    private func filled() throws -> ArchiveStore {
        let store = try memoryStore()
        _ = try store.merge(batch(
            message("old", text: "قديم", at: day(0)), message("new", text: "جديد", at: day(10)),
            message("other", chat: chatTwo, text: "قديم برضه", at: day(0))), into: accountA, at: day(10))
        return store
    }

    @Test func previewCountsWithoutChangingAnything() throws {
        let store = try filled()
        let preview = try store.previewRemoval(RemovalRequest(account: accountA, before: day(5)))
        #expect(preview == RemovalPreview(chats: 2, messages: 2, oldest: day(0), newest: day(0), through: preview.through))
        #expect(try store.accounts().first?.messageCount == 3)
    }

    @Test func whatArrivesAfterThePreviewIsNotRemoved() throws {
        let store = try filled()
        let request = RemovalRequest(account: accountA, chatID: chatOne)
        let agreed = request.limited(to: try store.previewRemoval(request))
        _ = try store.merge(batch(message("late", text: "وصلت دلوقتي", at: day(1))), into: accountA, at: day(11))
        #expect(try store.remove(agreed)?.messages == 2)
        #expect(try allMessages(store).map(\.message.key.stanzaID) == ["late"])
    }

    @Test func removedMessagesDisappearEverywhereAndComeBack() throws {
        let store = try filled()
        let removal = try #require(try store.remove(RemovalRequest(account: accountA, before: day(5)), at: day(11)))
        #expect(removal.messages == 2)
        #expect(try store.search("قديم", account: nil, limit: 10).isEmpty)
        #expect(try allMessages(store).map(\.message.text) == ["جديد"])
        #expect(try store.chats(account: accountA, nameFilter: "").map(\.id) == [chatOne])
        #expect(try store.accounts().first?.messageCount == 1)

        try store.restore(removal: removal.id)
        #expect(try store.search("قديم", account: nil, limit: 10).count == 2)
        #expect(try store.removals().isEmpty)
    }

    @Test func theNextBackupDoesNotBringRemovedMessagesBack() throws {
        let store = try filled()
        _ = try store.remove(RemovalRequest(account: accountA, chatID: chatOne), at: day(11))
        let again = try store.merge(batch(message("old", text: "قديم", at: day(0))), into: accountA, at: day(12))
        #expect(again == MergeResult())
        #expect(try allMessages(store).isEmpty)
        #expect(try store.missing(from: [MessageKey(chatID: chatOne, stanzaID: "old")], account: accountA).isEmpty)
    }

    @Test func nothingMatchingLeavesNoTrace() throws {
        let store = try filled()
        #expect(try store.remove(RemovalRequest(account: accountB)) == nil)
        #expect(try store.removals().isEmpty)
    }

    @Test func expiryErasesContentAndUnusedFilesButNotSharedOnes() throws {
        let scratch = try Scratch()
        let media = MediaFolder(root: scratch.path("media"))
        let alone = try media.save(Data("one".utf8), account: accountA, fileExtension: "jpg")
        let shared = try media.save(Data("two".utf8), account: accountA, fileExtension: "jpg")
        let store = try memoryStore()
        _ = try store.merge(batch(
            message("a", text: "secret", kind: .image, media: MediaInfo(archivedPath: alone)),
            message("b", kind: .image, media: MediaInfo(archivedPath: shared)),
            message("c", chat: chatTwo, kind: .image, media: MediaInfo(archivedPath: shared))), into: accountA, at: day(0))
        let removal = try #require(try store.remove(RemovalRequest(account: accountA, chatID: chatOne), at: day(1)))

        try store.eraseExpiredRemovals(media: media, now: day(30))
        #expect(media.url(for: alone) != nil)
        try store.eraseExpiredRemovals(media: media, now: day(32))
        #expect(media.url(for: alone) == nil)
        #expect(media.url(for: shared) != nil)
        #expect(throws: StoreError.unknownRemoval(removal.id)) { try store.restore(removal: removal.id) }
        let left = try store.database.read { try Int.fetchOne($0, sql: "SELECT COUNT(*) FROM message WHERE text = 'secret'") }
        #expect(left == 0)
        let again = try store.merge(batch(message("a", text: "secret")), into: accountA, at: day(33))
        #expect(again.added == 0)
    }

    @Test func removedMessagesAreNotExported() throws {
        let scratch = try Scratch()
        let store = try filled()
        _ = try store.remove(RemovalRequest(account: accountA, before: day(5)))
        let report = try ArchiveExporter.exportArchive(
            store: store, accounts: [accountA], to: scratch.path("x.askchats"), mediaRoot: scratch.path("media"))
        #expect(report.manifest.accounts.first?.counts.messages == 1)
        let text = scratch.path("chat.txt")
        try ChatExporter.writeText(store: store, account: accountA, chatID: chatOne, to: text)
        #expect(try !String(contentsOf: text, encoding: .utf8).contains("قديم"))
    }
}

@Suite struct MediaStoreTests {
    private func pictures() throws -> ArchiveStore {
        let store = try memoryStore()
        _ = try store.merge(batch(
            message("p1", text: nil, at: day(0), kind: .image, media: MediaInfo(mimeType: "image/jpeg")),
            message("p2", text: nil, at: day(1), kind: .image, media: MediaInfo(mimeType: "image/jpeg")),
            message("v", text: nil, at: day(2), kind: .voice, media: MediaInfo())), into: accountA, at: day(2))
        return store
    }

    @Test func asksForTheNewestMissingFilesAndGivesUpOnDeadOnes() throws {
        let store = try pictures()
        let wanted = try store.mediaWanted(account: accountA, kinds: [.image], limit: 10)
        #expect(wanted.map(\.key.stanzaID) == ["p2", "p1"])
        try store.mediaSaved(wanted[1].id, path: "x/y.jpg")
        try store.mediaFailed(wanted[0].id, reason: "expired", at: day(3))
        func due(_ date: Date) throws -> Bool {
            try !store.mediaWanted(account: accountA, kinds: [.image], limit: 10, now: date).isEmpty
        }
        #expect(try !due(day(3.5)))
        #expect(try due(day(4)))
        for _ in 1..<MediaQueries.attemptLimit { try store.mediaFailed(wanted[0].id, reason: "expired", at: day(4)) }
        #expect(try !due(day(400)))
    }

    @Test func wordsInPicturesAreFoundBySearch() throws {
        let store = try pictures()
        let id = try #require(try store.mediaWanted(account: accountA, kinds: [.image], limit: 1).first?.id)
        try store.mediaSaved(id, path: "x/y.jpg")
        #expect(try store.picturesToRead(limit: 5).map(\.id) == [id])
        try store.savePictureText(id, text: "تم تحويل ٥٠٠ جنيه")
        #expect(try store.picturesToRead(limit: 5).isEmpty)
        #expect(try store.search("تحويل", account: accountA, limit: 5).map(\.id) == [id])
    }

    @Test func theSameFileIsStoredOnceAndOddEndingsAreDropped() throws {
        let scratch = try Scratch()
        let media = MediaFolder(root: scratch.path("media"))
        let first = try media.save(Data("x".utf8), account: accountA, fileExtension: "JPG")
        #expect(try media.save(Data("x".utf8), account: accountA, fileExtension: "jpg") == first)
        #expect(first.hasPrefix("\(accountA.rawValue)/") && first.hasSuffix(".jpg"))
        #expect(try !media.save(Data("y".utf8), account: accountA, fileExtension: "../sh").contains("."))
        #expect(media.url(for: "../../etc/passwd") == nil)
    }
}

@Suite struct AppFoldersTests {
    @Test func movesAnArchiveFromBeforeTheRenameOnce() throws {
        let scratch = try Scratch()
        try scratch.write("db", to: "OldNumber/archive.sqlite")
        let folders = try AppFolders.live(applicationSupport: scratch.url)
        #expect(folders.root.lastPathComponent == "AskChats")
        #expect(try String(contentsOf: folders.database, encoding: .utf8) == "db")
        #expect(!FileManager.default.fileExists(atPath: scratch.path("OldNumber").path))
    }

    @Test func neverReplacesANewerArchive() throws {
        let scratch = try Scratch()
        try scratch.write("former", to: "OldNumber/archive.sqlite")
        try scratch.write("current", to: "AskChats/archive.sqlite")
        let folders = try AppFolders.live(applicationSupport: scratch.url)
        #expect(try String(contentsOf: folders.database, encoding: .utf8) == "current")
    }
}
