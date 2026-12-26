import AskChatsCore
import Foundation
import Testing
@testable import AskChats

private let sales = AccountID(rawValue: "201000000001")!
private let coaching = AccountID(rawValue: "201000000002")!

private func fixSyncSource(_ account: AccountID, _ readiness: Readiness = .ready) -> DetectedSource {
    DetectedSource(id: "firefox/\(account.rawValue)", kind: .firefox, appName: "Firefox", bundleID: "x",
                   account: account, readiness: readiness)
}

/// Holds every sync until it is let go, and notes whether two ever run at once.
private actor FixSyncHeldRunner: SyncRunning {
    private(set) var started: [AccountID] = []
    private(set) var overlapped = false
    private var isRunning = false
    private var isOpen = false
    private var failing: Bool
    init(failing: Bool = false) { self.failing = failing; isOpen = failing }

    func release() { isOpen = true }

    func run(_ source: DetectedSource, approval: BackupApproval, onStep: @escaping @Sendable (SyncStep) async -> Void) async throws -> SyncReport {
        overlapped = overlapped || isRunning
        isRunning = true
        defer { isRunning = false }
        started.append(approval.account)
        while !isOpen { try await Task.sleep(for: .milliseconds(5)) }
        if failing { throw SourceError.fileUnavailable }
        return DemoBackupRunner.report(for: approval.account, source: source.title)
    }
}

@MainActor private func eventually(_ condition: () async -> Bool) async -> Bool {
    for _ in 0..<400 {
        if await condition() { return true }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return false
}

private func text(_ stanza: String) -> PullBatch {
    PullBatch(messages: [Message(
        key: MessageKey(chatID: "201000000009@c.us", stanzaID: stanza), isFromMe: false,
        sentAt: Date(timeIntervalSince1970: 1_000_000), kind: .text, sourceType: "chat", text: "x")])
}

@MainActor private func linked(_ mode: SyncMode) throws -> (AgentLink, AppModel, ArchiveStore) {
    let store = try ArchiveStore(inMemory: ())
    try store.setMode(mode, for: sales)
    var environment = AppEnvironment.demo()
    environment.archive = store
    let model = AppModel(environment: environment)
    return (AgentLink(model: model, version: "1", showWindow: {}), model, store)
}

@MainActor private func agentSets(_ link: AgentLink, _ mode: SyncMode) async throws {
    _ = try await link.answer("setMode", .encoding(ModeCommand(account: sales, mode: mode)))
}

@MainActor @Suite struct FixSyncRemovalTests {
    @Test func anAgentsRemovalCoversOnlyWhatTheQuestionShowed() async throws {
        let (link, model, store) = try linked(.ask)
        _ = try store.merge(text("shown"), into: sales, at: .now)
        _ = try await link.answer("remove", .encoding(RemovalRequest(account: sales)))
        _ = try store.merge(text("later"), into: sales, at: .now)
        let question = try #require(model.sync.questions.first)
        await model.answer(question, yes: true)
        #expect(try store.removals().map(\.messages) == [1])
    }

    @Test func theDeleteSheetDeletesOnlyWhatItCounted() async throws {
        let store = try ArchiveStore(inMemory: ())
        _ = try store.merge(text("shown"), into: sales, at: .now)
        let deletion = DeletionModel(client: ArchiveClient(archive: store), account: sales)
        await deletion.load()
        #expect(deletion.preview?.messages == 1)
        _ = try store.merge(text("later"), into: sales, at: .now)
        #expect(await deletion.delete())
        #expect(try store.removals().map(\.messages) == [1])
    }
}

@MainActor @Suite struct FixSyncQueueTests {
    @Test func aQueuedSyncStopsAtOnceAndTheNextStillWaitsItsTurn() async throws {
        let runner = FixSyncHeldRunner()
        let sync = SyncCenter(runner: runner, client: ArchiveClient(archive: try ArchiveStore(inMemory: ())))
        func start(_ account: AccountID) -> Task<SyncReport, any Error> {
            Task { try await sync.run(fixSyncSource(account), account: account, approve: { BackupApproval(userApproved: account) }) }
        }
        let third = AccountID(rawValue: "201000000003")!
        let first = start(sales)
        #expect(await eventually { await runner.started == [sales] })
        let second = start(coaching)
        #expect(await eventually { sync.progress[coaching] == .waiting })
        second.cancel()
        var stopped = false
        let watch = Task { _ = await second.result; stopped = true }
        #expect(await eventually { stopped }, "Stop must not wait for the sync in front.")
        #expect(sync.activity?.account == sales && sync.isBusy)
        let last = start(third)
        try await Task.sleep(for: .milliseconds(40))
        #expect(await runner.started == [sales])
        await runner.release()
        _ = try await first.value
        _ = try await last.value
        await watch.value
        #expect(await runner.started == [sales, third])
        #expect(await !runner.overlapped)
        #expect(!sync.isBusy && sync.activity == nil)
    }
}

@MainActor @Suite struct FixSyncRetryTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func decide(
        caughtHoursAgo: Double? = nil, attemptHoursAgo: Double? = nil, syncedHoursAgo: Double? = nil,
        readiness: Readiness = .ready
    ) -> SyncPlan.Decision {
        func ago(_ hours: Double?) -> Date? { hours.map { now.addingTimeInterval(-$0 * 3600) } }
        let summary = AccountSummary(
            id: sales, label: nil, chatCount: 1, messageCount: 1, lastBackupAt: ago(syncedHoursAgo), mode: .automatic,
            caughtUpAt: ago(caughtHoursAgo))
        return SyncPlan.decide(
            sales, summary: summary, sources: [fixSyncSource(sales, readiness)],
            trigger: .timer(now: now, every: 3 * 3600), lastAttempt: ago(attemptHoursAgo))
    }

    @Test func theTimerCountsTheLastAttemptAndTheLastCaughtUpSync() {
        #expect(decide(attemptHoursAgo: 1) == .skip)
        #expect(decide(attemptHoursAgo: 4) == .start(fixSyncSource(sales)))
        #expect(decide(attemptHoursAgo: 5, readiness: .needsAppOpen) == .skip)
        #expect(decide(attemptHoursAgo: 25, readiness: .needsAppOpen) == .start(fixSyncSource(sales, .needsAppOpen)))
        #expect(decide(caughtHoursAgo: 1) == .skip)
        // A sync that did not catch up, with no attempt noted, does not make the number recent.
        #expect(decide(syncedHoursAgo: 1) == .start(fixSyncSource(sales)))
    }

    @Test func aFailingNumberIsNotRetriedEveryTenMinutesEvenAfterARelaunch() async throws {
        let store = try ArchiveStore(inMemory: ())
        try store.setMode(.automatic, for: sales)
        let preferences = Preferences.memory(), runner = FixSyncHeldRunner(failing: true)
        func launch() -> SyncCenter {
            let sync = SyncCenter(runner: runner, client: ArchiveClient(archive: store), preferences: preferences)
            sync.lookAround = { ((try? store.accounts()) ?? [], [fixSyncSource(sales, .needsAppOpen)]) }
            return sync
        }
        let first = launch()
        await first.sync(nil, trigger: .timer(now: .now, every: 600))
        #expect(await eventually { !first.answer(known: []).isRunning && !first.isBusy })
        await launch().sync(nil, trigger: .timer(now: .now + 700, every: 600))
        try await Task.sleep(for: .milliseconds(40))
        #expect(await runner.started == [sales])
    }
}

@MainActor @Suite struct FixSyncNoticeTests {
    @Test func anAgentMakingANumberMoreCarefulIsShownAndCanBeUndone() async throws {
        let (link, model, store) = try linked(.automatic)
        try await agentSets(link, .ask)
        try await agentSets(link, .never)
        #expect(model.agentChanges == [AgentModeChange(account: sales, previous: .automatic, mode: .never)])
        await model.undo(try #require(model.agentChanges.first))
        #expect(try store.mode(for: sales) == .automatic)
        #expect(model.agentChanges.isEmpty)
    }

    @Test func theUsersOwnChoiceEndsTheNotice() async throws {
        let (link, model, _) = try linked(.ask)
        try await agentSets(link, .never)
        #expect(model.agentChanges.count == 1)
        await model.choose(.ask, for: sales)
        #expect(model.agentChanges.isEmpty)
    }
}

@Suite struct FixSyncWordingTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func state(synced: Double, caughtUp: Double?, _ progress: SyncProgress? = nil) -> NumberState {
        NumberState.of(
            lastSync: now.addingTimeInterval(-60 * synced), caughtUp: caughtUp.map { now.addingTimeInterval(-60 * $0) },
            progress: progress, isAsked: false, now: now)
    }

    @Test func onlyACaughtUpSyncIsCalledUpToDate() {
        #expect(state(synced: 5, caughtUp: 5).text == "Up to date · 5 min ago")
        #expect(state(synced: 5, caughtUp: nil) == NumberState(text: "Synced 5 min ago, not confirmed up to date", tone: .plain))
        #expect(state(synced: 5, caughtUp: 200).text == "Synced 5 min ago, not confirmed up to date")
    }

    @Test func aSyncThatDidNotCatchUpSaysWhy() {
        var report = SyncReport(
            account: sales, source: "x", finishedAt: now.addingTimeInterval(-300), messages: MergeResult(),
            newestMessageAt: now.addingTimeInterval(-7_200), isUpToDate: false)
        #expect(state(synced: 5, caughtUp: nil, .done(report)).text == "Synced 5 min ago, WhatsApp was still receiving")
        report.isConfirmed = false
        let unknown = state(synced: 5, caughtUp: nil, .done(report))
        #expect(unknown.text == "Synced 5 min ago, up to its newest message")
        #expect(unknown.detail?.contains("cannot tell") == true && unknown.detail?.contains("newest message") == true)
    }
}
