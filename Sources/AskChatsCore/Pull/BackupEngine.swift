import Foundation

/// Proof that the user said yes to backing up this exact number. Only UI code acting on a user's answer creates one.
public struct BackupApproval: Sendable {
    public let account: AccountID
    public let approvedAt: Date
    public init(userApproved account: AccountID, at date: Date = .now) { self.account = account; approvedAt = date }

    static let validity: TimeInterval = 10 * 60
    func isValid(at date: Date) -> Bool { (0...Self.validity).contains(date.timeIntervalSince(approvedAt)) }
}

public enum BackupError: Error, Equatable, LocalizedError {
    case approvalExpired
    public var errorDescription: String? { "The approval is too old. Confirm the number again." }
}

public struct BackupProgress: Sendable, Equatable {
    public var done: Int
    public var total: Int
    public init(done: Int, total: Int) { self.done = done; self.total = total }
}

/// Runs one backup: checks the approval, checks the live number against it, then merges what the reader finds.
public struct BackupEngine: Sendable {
    public static let recheckWindow: TimeInterval = 30 * 24 * 60 * 60
    private let store: ArchiveStore

    public init(store: ArchiveStore) { self.store = store }

    public func run(
        _ reader: any SourceReader, sourceID: String, approval: BackupApproval, now: Date = .now,
        onProgress: @escaping @Sendable (BackupProgress) async -> Void = { _ in }
    ) async throws -> MergeResult {
        guard approval.isValid(at: now) else { throw BackupError.approvalExpired }
        let live = try await reader.currentAccount()
        guard live == approval.account else {
            throw SourceError.accountChanged(expected: approval.account, found: live)
        }
        let run = try store.beginRun(account: live, sourceID: sourceID, at: now)
        let sink = StoreSink(store: store, account: live, mergedAt: now, onProgress: onProgress)
        do {
            try await reader.pull(options: PullOptions(recheckSince: now.addingTimeInterval(-Self.recheckWindow)), into: sink)
            let result = await sink.result
            try store.finishRun(run, result: result, error: nil, at: .now)
            return result
        } catch {
            try? store.finishRun(run, result: await sink.result, error: error.localizedDescription, at: .now)
            throw error
        }
    }
}

private actor StoreSink: PullSink {
    let store: ArchiveStore
    let account: AccountID
    let mergedAt: Date
    let onProgress: @Sendable (BackupProgress) async -> Void
    private(set) var result = MergeResult()

    init(store: ArchiveStore, account: AccountID, mergedAt: Date, onProgress: @escaping @Sendable (BackupProgress) async -> Void) {
        self.store = store; self.account = account; self.mergedAt = mergedAt; self.onProgress = onProgress
    }

    func missing(from keys: [MessageKey]) throws -> Set<MessageKey> { try store.missing(from: keys, account: account) }
    func receive(_ batch: PullBatch) throws { result = result + (try store.merge(batch, into: account, at: mergedAt)) }
    func progress(done: Int, total: Int) async { await onProgress(BackupProgress(done: done, total: total)) }
}
