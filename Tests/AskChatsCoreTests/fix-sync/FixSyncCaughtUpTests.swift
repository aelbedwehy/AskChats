import Foundation
import Testing
@testable import AskChatsCore

private let friend = "201000000002", member = "201000000003", me = "201000000001"

private struct FixSyncReader: SourceReader {
    var state: SyncState
    func currentAccount() async throws -> AccountID { accountA }
    func syncState() async throws -> SyncState { state }
    func pull(options: PullOptions, into sink: any PullSink) async throws {
        try await sink.receive(batch(message("a")))
    }
}

private final class FixSyncClock: @unchecked Sendable {
    private let lock = NSLock()
    private var time = Date.now
    var now: Date { lock.withLock { time } }
    func advance(_ duration: Duration) { lock.withLock { time += Double(duration.components.seconds) } }
}

private func sync(_ state: SyncState, into store: ArchiveStore) async throws -> SyncReport {
    let clock = FixSyncClock(), scratch = try Scratch()
    let runner = SyncRunner(
        store: store, media: MediaFolder(root: scratch.path("media")),
        freshener: Freshener(opener: SetupFakeOpener(), now: { clock.now }, sleep: { clock.advance($0) }),
        makeReader: { _ in FixSyncReader(state: state) })
    let source = DetectedSource(
        id: "mac", kind: .whatsAppMacApp, appName: "WhatsApp", bundleID: "net.whatsapp.WhatsApp", account: accountA,
        readiness: .ready)
    return try await runner.run(source, approval: BackupApproval(userApproved: accountA))
}

private func summary(_ store: ArchiveStore) throws -> AccountSummary { try #require(try store.accounts().first) }

@Suite struct FixSyncCaughtUpTests {
    @Test func onlyASyncThatWasUpToDateCountsAsCaughtUp() async throws {
        let store = try memoryStore()
        let behind = try await sync(SyncState(isConnected: true, isSyncing: true, newestMessageAt: day(0)), into: store)
        #expect(!behind.isUpToDate && behind.isConfirmed)
        #expect(try summary(store).caughtUpAt == nil && summary(store).lastBackupAt != nil)

        let unknown = try await sync(
            SyncState(isConnected: true, isSyncing: false, newestMessageAt: day(0), isConfirmed: false), into: store)
        #expect(!unknown.isUpToDate && !unknown.isConfirmed)
        #expect(try summary(store).caughtUpAt == nil)

        let current = try await sync(SyncState(isConnected: true, isSyncing: false, newestMessageAt: day(0)), into: store)
        #expect(current.isUpToDate && current.isConfirmed)
        let after = try summary(store)
        #expect(try #require(after.caughtUpAt) >= #require(after.lastBackupAt))
    }

    @Test func theMacAppIsConnectedForSureOnlyWhenSomethingArrives() async throws {
        let home = try TempFolder()
        let url = home.url.appendingPathComponent(ChatStorageFixture.path)
        let database = try ChatStorageFixture(at: url)
        try database.groups([[me, member], [me], [me]])
        try database.session(1, "\(friend)@s.whatsapp.net", "Friend")
        try database.message(1, stanza: "A", session: 1, text: "hi")
        let reader = MacAppReader(database: url, isRunning: { _ in true })
        #expect(try await !reader.syncState().isConfirmed)
        // Written on this Mac, so it says nothing about the connection.
        try database.message(2, stanza: "B", session: 1, fromMe: true, text: "mine")
        #expect(try await !reader.syncState().isConfirmed)
        try database.message(3, stanza: "C", session: 1, text: "arrived")
        #expect(try await reader.syncState().isConfirmed)
        #expect(try await reader.syncState().isConfirmed)
    }

    @Test func theOverviewSaysWhenEachNumberWasCaughtUp() async throws {
        let store = try memoryStore()
        _ = try store.merge(batch(message("a")), into: accountA, at: day(0))
        try store.setCaughtUp(accountA, at: day(2))
        let report = try Overview.make(store, from: day(-1), to: day(1))
        #expect(report.numbers.first?.caughtUpAt == day(2))
    }
}
