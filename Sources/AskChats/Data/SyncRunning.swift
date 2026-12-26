import AskChatsCore

/// Runs one approved sync. The demo pretends; the real one is `SyncRunner`.
protocol SyncRunning: Sendable {
    func run(
        _ source: DetectedSource, approval: BackupApproval, onStep: @escaping @Sendable (SyncStep) async -> Void
    ) async throws -> SyncReport
}

extension SyncRunner: SyncRunning {}
