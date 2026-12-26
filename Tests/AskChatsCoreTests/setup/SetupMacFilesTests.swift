import Foundation
import Testing
@testable import AskChatsCore

private let friend = "201000000002"
private let chat = "\(friend)@c.us"

/// A home folder with one chat, and the media folder the app would keep beside the database.
private struct MacHome {
    let home: TempFolder
    let database: ChatStorageFixture
    let file: URL
    let media: String

    init() throws {
        home = try TempFolder()
        file = home.url.appendingPathComponent(ChatStorageFixture.path)
        database = try ChatStorageFixture(at: file)
        try database.session(1, "\(friend)@s.whatsapp.net", "Friend")
        media = (ChatStorageFixture.path as NSString).deletingLastPathComponent + "/Message"
    }

    func add(_ key: Int, path: String?, stanza: String? = "S") throws {
        try database.media(key, path: path)
        try database.message(key, stanza: stanza, session: 1, type: 1, media: key)
    }

    func reader(running: Bool = true, limit: Int = 1000) -> MacAppReader {
        MacAppReader(database: file, isRunning: { _ in running }, fileLimit: limit)
    }
}

private func request(_ stanza: String, chatID: String = chat) -> MediaRequest {
    MediaRequest(
        id: 1, key: MessageKey(chatID: chatID, stanzaID: stanza), isFromMe: false, senderID: nil, kind: .image,
        media: MediaInfo(), sentAt: nil)
}

@Suite struct SetupMacFilesTests {
    @Test func copiesADownloadedFile() async throws {
        let mac = try MacHome()
        try mac.add(1, path: "Media/x/a/photo.jpg")
        try mac.add(2, path: "Media/x/b/old.jpg", stanza: nil)
        try mac.home.file("\(mac.media)/Media/x/a/photo.jpg", Data("one".utf8))
        try mac.home.file("\(mac.media)/Media/x/b/old.jpg", Data("two".utf8))
        #expect(try await mac.reader().file(for: request("S")) == MediaFile(data: Data("one".utf8), fileExtension: "jpg"))
        #expect(try await mac.reader().file(for: request("mac-row-2")).data == Data("two".utf8))
        await #expect(throws: SourceError.fileUnavailable) {
            try await mac.reader().file(for: request("S", chatID: "201000000009@c.us"))
        }
    }

    @Test(arguments: [nil, "Media/x/not-downloaded.jpg", "../secret.txt", "Media/../../secret.txt", "/etc/hosts"])
    func neverLeavesTheMediaFolder(path: String?) async throws {
        let mac = try MacHome()
        try mac.add(1, path: path)
        try mac.home.folder("\(mac.media)/Media")
        try mac.home.file((ChatStorageFixture.path as NSString).deletingLastPathComponent + "/secret.txt", Data("s".utf8))
        await #expect(throws: SourceError.fileUnavailable) { try await mac.reader().file(for: request("S")) }
    }

    @Test func doesNotFollowLinks() async throws {
        let mac = try MacHome()
        try mac.add(1, path: "Media/link/secret.txt")
        try mac.add(2, path: "Media/file.txt", stanza: "T")
        let outside = try mac.home.folder("outside")
        try mac.home.file("outside/secret.txt", Data("s".utf8))
        let media = try mac.home.folder("\(mac.media)/Media")
        try FileManager.default.createSymbolicLink(at: media.appendingPathComponent("link"), withDestinationURL: outside)
        try FileManager.default.createSymbolicLink(
            at: media.appendingPathComponent("file.txt"), withDestinationURL: outside.appendingPathComponent("secret.txt"))
        for stanza in ["S", "T"] {
            await #expect(throws: SourceError.fileUnavailable) { try await mac.reader().file(for: request(stanza)) }
        }
    }

    @Test func leavesAFileThatIsTooLarge() async throws {
        let mac = try MacHome()
        try mac.add(1, path: "Media/big.bin")
        try mac.home.file("\(mac.media)/Media/big.bin", Data(count: 11))
        await #expect(throws: MediaTooLarge.self) { try await mac.reader(limit: 10).file(for: request("S")) }
        #expect(try await mac.reader(limit: 11).file(for: request("S")).data.count == 11)
    }

    @Test func saysWhetherMessagesAreStillArriving() async throws {
        let mac = try MacHome()
        try mac.database.message(1, stanza: "A", session: 1, date: 700_000_000)
        let reader = mac.reader()
        let first = try await reader.syncState()
        #expect(first == SyncState(
            isConnected: true, isSyncing: false, newestMessageAt: Date(timeIntervalSinceReferenceDate: 700_000_000),
            isConfirmed: false))
        // Older history arriving does not move the newest date, but is still arriving.
        try mac.database.message(2, stanza: "B", session: 1, date: 600_000_000)
        #expect(try await reader.syncState().isSyncing)
        #expect(try await !reader.syncState().isSyncing)
        let closed = try await mac.reader(running: false).syncState()
        #expect(!closed.isConnected && !closed.isSyncing && closed.newestMessageAt == first.newestMessageAt)
    }
}
