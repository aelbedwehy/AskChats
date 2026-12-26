import Foundation
import Testing
@testable import AskChatsCore

private func archive(_ count: Int) throws -> (ArchiveStore, Scratch, MediaFolder) {
    let store = try memoryStore()
    let messages = (1...count).map { number in
        message("m\(number)", at: day(Double(number)), kind: .image, media: MediaInfo(mimeType: "image/jpeg"))
    }
    _ = try store.merge(PullBatch(messages: messages), into: accountA, at: day(0))
    let scratch = try Scratch()
    return (store, scratch, MediaFolder(root: scratch.path("media")))
}

private func fetch(
    _ store: ArchiveStore, _ folder: MediaFolder, _ reader: SetupFakeReader, limit: Int = 100
) async throws -> MediaSyncResult {
    try await MediaSync.fetchMissing(
        account: accountA, reader: reader, store: store, folder: folder, kinds: [.image], limit: limit,
        sleep: { _ in })
}

private actor Asked {
    private(set) var stanzas: [String] = []
    func add(_ stanza: String) -> Int { stanzas.append(stanza); return stanzas.count }
}

private let picture = MediaFile(data: Data("invented".utf8), fileExtension: "jpg")

@Suite struct SetupMediaSyncTests {
    @Test func savesNewestFirstAndCountsTheRest() async throws {
        let (store, _, folder) = try archive(5)
        let asked = Asked()
        var reader = SetupFakeReader()
        reader.files = { request in
            _ = await asked.add(request.key.stanzaID)
            if request.key.stanzaID == "m4" { throw SourceError.fileUnavailable }
            return picture
        }
        let result = try await fetch(store, folder, reader, limit: 3)
        #expect(result == MediaSyncResult(saved: 2, unavailable: 1, remaining: 2))
        #expect(await asked.stanzas == ["m5", "m4", "m3"])
        let next = try store.mediaWanted(account: accountA, kinds: [.image], limit: 10)
        #expect(next.map(\.key.stanzaID) == ["m2", "m1"])
        let later = try store.mediaWanted(account: accountA, kinds: [.image], limit: 10, now: .now + 2 * 86_400)
        #expect(later.map(\.key.stanzaID) == ["m4", "m2", "m1"])
    }

    @Test func stopsWhenWhatsAppIsNoLongerReadyWithoutBlamingTheFiles() async throws {
        let (store, _, folder) = try archive(3)
        let asked = Asked()
        var reader = SetupFakeReader()
        reader.files = { request in
            if await asked.add(request.key.stanzaID) > 1 { throw SourceError.notReady(.needsWhatsAppTab) }
            return picture
        }
        let result = try await fetch(store, folder, reader)
        #expect(result.saved == 1 && result.unavailable == 0 && result.remaining == 2)
        #expect(result.stopped == .sourceNotReady("Open web.whatsapp.com in this browser first."))
    }

    @Test func aSourceThatKeepsFailingIsNotAskedForever() async throws {
        let (store, _, folder) = try archive(8)
        var reader = SetupFakeReader()
        reader.files = { _ in throw SourceError.scriptFailed("no") }
        let result = try await fetch(store, folder, reader)
        #expect(result.unavailable == 4 && result.remaining == 4)
        #expect(result.stopped != nil)
        reader.state = { _ in SyncState(isConnected: false, isSyncing: false, newestMessageAt: nil) }
        #expect(try await fetch(store, folder, reader).unavailable == 0)
    }

    @Test func stopsOnCancellation() async throws {
        let (store, _, folder) = try archive(3)
        var reader = SetupFakeReader()
        reader.files = { _ in throw CancellationError() }
        let result = try await fetch(store, folder, reader)
        #expect(result == MediaSyncResult(remaining: 3, stopped: .cancelled))
    }

    @Test func readsNothingFromANumberThatIsOffOrNotTheOneSignedIn() async throws {
        let (store, _, folder) = try archive(1)
        var reader = SetupFakeReader()
        reader.account = { _ in accountB }
        await #expect(throws: SourceError.accountChanged(expected: accountA, found: accountB)) {
            try await fetch(store, folder, reader)
        }
        try store.setMode(.never, for: accountA)
        await #expect(throws: BackupError.numberIsOff(accountA)) { try await fetch(store, folder, reader) }
    }
}
