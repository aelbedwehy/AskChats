import OldNumberCore

enum DemoScenario: Equatable, Sendable {
    case standard, emptyArchive, noWhatsApp
}

/// Pretends to read messages. Reads and writes nothing outside the demo archive.
struct DemoBackupRunner: BackupRunning {
    static let total = 12_480
    private static let step = 800

    let archive: DemoArchive
    func run(
        source: DetectedSource, approval: BackupApproval,
        onProgress: @escaping @Sendable (BackupProgress) async -> Void
    ) async throws -> MergeResult {
        guard source.readiness == .ready else { throw SourceError.notReady(source.readiness) }
        for done in stride(from: 0, through: Self.total, by: Self.step) {
            await onProgress(BackupProgress(done: done, total: Self.total))
            try await Task.sleep(for: .milliseconds(60))
        }
        archive.recordBackup(of: approval.account)
        return MergeResult(added: 142, updated: 3, keptAfterDeletion: 1)
    }
}
