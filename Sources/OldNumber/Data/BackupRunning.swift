import Foundation
import OldNumberCore

/// Runs one approved backup.
protocol BackupRunning: Sendable {
    func run(
        source: DetectedSource, approval: BackupApproval,
        onProgress: @escaping @Sendable (BackupProgress) async -> Void
    ) async throws -> MergeResult
}

/// The real runner: `BackupEngine` with the reader that fits the source.
struct EngineBackupRunner: BackupRunning {
    let engine: BackupEngine
    let makeReader: @Sendable (DetectedSource) throws -> any SourceReader

    func run(
        source: DetectedSource, approval: BackupApproval,
        onProgress: @escaping @Sendable (BackupProgress) async -> Void
    ) async throws -> MergeResult {
        guard source.readiness == .ready else { throw SourceError.notReady(source.readiness) }
        return try await engine.run(try makeReader(source), sourceID: source.id, approval: approval, onProgress: onProgress)
    }
}
