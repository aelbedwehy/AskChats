import AskChatsCore

enum DemoScenario: Equatable, Sendable {
    case standard, emptyArchive, noWhatsApp, firstRun, syncing
}

/// Pretends to read messages. Reads and writes nothing outside the demo archive.
struct DemoBackupRunner: SyncRunning {
    static let total = 12_480
    private static let step = 800
    static let heldStep = SyncStep.readingMessages(done: 2_400, total: 9_100)

    let archive: DemoArchive
    /// Stays at this step, for a screenshot of a running sync.
    var holdAt: SyncStep?

    func run(
        _ source: DetectedSource, approval: BackupApproval, onStep: @escaping @Sendable (SyncStep) async -> Void
    ) async throws -> SyncReport {
        guard source.canSync else { throw SourceError.notReady(source.readiness) }
        await onStep(.openingWhatsApp)
        try await Task.sleep(for: .milliseconds(300))
        if let holdAt {
            await onStep(holdAt)
            try await Task.sleep(for: .seconds(3_600))
        }
        for done in stride(from: 0, through: Self.total, by: Self.step) {
            await onStep(.readingMessages(done: done, total: Self.total))
            try await Task.sleep(for: .milliseconds(60))
        }
        archive.recordBackup(of: approval.account)
        return Self.report(for: approval.account, source: source.title)
    }

    static func report(for account: AccountID, source: String) -> SyncReport {
        var report = SyncReport(
            account: account, source: source, finishedAt: .now,
            messages: MergeResult(added: 142, updated: 3, keptAfterDeletion: 1), newestMessageAt: .now, isUpToDate: true)
        report.filesSaved = 18
        report.picturesRead = 12
        return report
    }
}
