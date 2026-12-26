import Foundation
import Testing
@testable import OldNumberCore

/// A source whose signed-in number and messages the test decides. Records whether anything was read.
private actor FakeReader: SourceReader {
    let live: AccountID
    let messages: [Message]
    let failure: SourceError?
    private(set) var pulls = 0

    init(live: AccountID, messages: [Message] = [], failure: SourceError? = nil) {
        self.live = live; self.messages = messages; self.failure = failure
    }

    func currentAccount() -> AccountID { live }

    func pull(options: PullOptions, into sink: any PullSink) async throws {
        pulls += 1
        let missing = try await sink.missing(from: messages.map(\.key))
        let wanted = messages.filter { missing.contains($0.key) || ($0.sentAt ?? .distantPast) >= options.recheckSince }
        try await sink.receive(PullBatch(messages: wanted))
        if let failure { throw failure }
    }
}

@Suite struct BackupEngineTests {
    private let shop = AccountID(rawValue: "201000000001")!
    private let other = AccountID(rawValue: "201000000002")!
    private let now = Date(timeIntervalSince1970: 1_798_000_000)

    private func text(_ id: String, _ body: String?, daysAgo: Double = 1, deleted: Bool = false) -> Message {
        Message(key: MessageKey(chatID: "201000000009@c.us", stanzaID: id), isFromMe: false,
                sentAt: now.addingTimeInterval(-daysAgo * 86_400), kind: deleted ? .deleted : .text,
                sourceType: deleted ? "revoked" : "chat", text: body, isDeletedAtSource: deleted)
    }

    @Test func readsNothingWhenAnotherNumberIsSignedIn() async throws {
        let store = try ArchiveStore(inMemory: ())
        let reader = FakeReader(live: other, messages: [text("A", "سر")])
        await #expect(throws: SourceError.accountChanged(expected: shop, found: other)) {
            try await BackupEngine(store: store).run(
                reader, sourceID: "test", approval: BackupApproval(userApproved: shop, at: now), now: now)
        }
        #expect(await reader.pulls == 0)
        #expect(try store.accounts().isEmpty)
    }

    @Test func anOldOrFutureApprovalIsRefused() async throws {
        let store = try ArchiveStore(inMemory: ())
        for age in [601.0, -5.0] {
            let reader = FakeReader(live: shop, messages: [text("A", "hi")])
            await #expect(throws: BackupError.approvalExpired) {
                try await BackupEngine(store: store).run(
                    reader, sourceID: "test",
                    approval: BackupApproval(userApproved: shop, at: now.addingTimeInterval(-age)), now: now)
            }
            #expect(await reader.pulls == 0)
        }
    }

    @Test func aSecondBackupAddsOnlyWhatIsNewAndKeepsDeletedText() async throws {
        let store = try ArchiveStore(inMemory: ()), engine = BackupEngine(store: store)
        let first = [text("A", "السعر ١٥٠ جنيه"), text("B", "تمام"), text("OLD", "قديمة", daysAgo: 200)]
        let one = try await engine.run(FakeReader(live: shop, messages: first), sourceID: "test",
                                       approval: BackupApproval(userApproved: shop, at: now), now: now)
        #expect(one == MergeResult(added: 3))

        let later = now.addingTimeInterval(7 * 86_400)
        let second = [text("A", nil, deleted: true), text("B", "تمام"), text("OLD", "قديمة", daysAgo: 200), text("C", "جديدة")]
        let two = try await engine.run(FakeReader(live: shop, messages: second), sourceID: "test",
                                       approval: BackupApproval(userApproved: shop, at: later), now: later)
        #expect(two.added == 1)
        #expect(two.keptAfterDeletion == 1)
        let kept = try #require(try store.messages(account: shop, chatID: "201000000009@c.us", before: nil, limit: 10)
            .first { $0.message.key.stanzaID == "A" })
        #expect(kept.message.text == "السعر ١٥٠ جنيه")
        #expect(kept.message.isDeletedAtSource)
    }

    @Test func aFailedBackupKeepsWhatArrivedAndIsNotShownAsDone() async throws {
        let store = try ArchiveStore(inMemory: ())
        let reader = FakeReader(live: shop, messages: [text("A", "hi")], failure: .scriptFailed("closed"))
        await #expect(throws: SourceError.scriptFailed("closed")) {
            try await BackupEngine(store: store).run(
                reader, sourceID: "test", approval: BackupApproval(userApproved: shop, at: now), now: now)
        }
        let summary = try #require(try store.accounts().first)
        #expect(summary.messageCount == 1)
        #expect(summary.lastBackupAt == nil)
        #expect(try store.runs(account: shop, limit: 1).first?.error != nil)
    }

    /// A blocked number is replaced by a new one: both stay readable, side by side.
    @Test func aReplacedNumberKeepsItsOwnArchive() async throws {
        let store = try ArchiveStore(inMemory: ()), engine = BackupEngine(store: store)
        for (account, body) in [(shop, "من الرقم القديم"), (other, "من الرقم الجديد")] {
            _ = try await engine.run(FakeReader(live: account, messages: [text("A", body)]), sourceID: "test",
                                     approval: BackupApproval(userApproved: account, at: now), now: now)
        }
        #expect(try store.accounts().count == 2)
        #expect(try store.messages(account: shop, chatID: "201000000009@c.us", before: nil, limit: 5).first?.message.text == "من الرقم القديم")
        #expect(try store.search("الرقم", account: nil, limit: 10).count == 2)
        #expect(try store.search("الرقم", account: other, limit: 10).count == 1)
    }
}
