import Foundation

public struct MediaSyncResult: Sendable, Equatable {
    public enum Stop: Sendable, Equatable {
        case cancelled
        /// WhatsApp stopped answering; the text says what to do.
        case sourceNotReady(String)
    }

    public var saved: Int
    /// Tried, not saved, and noted in the archive.
    public var unavailable: Int
    /// Still missing and not tried this time.
    public var remaining: Int
    /// `nil` when everything asked for was tried.
    public var stopped: Stop?

    public init(saved: Int = 0, unavailable: Int = 0, remaining: Int = 0, stopped: Stop? = nil) {
        self.saved = saved; self.unavailable = unavailable; self.remaining = remaining; self.stopped = stopped
    }
}

/// Copies the files of archived messages, newest first and slowly, so WhatsApp is not hurried.
public enum MediaSync {
    /// This many unexplained failures in a row mean the fault is not in the files.
    static let failureLimit = 5
    private static let notAnswering = "WhatsApp stopped answering. Open it and sync again."

    public static func fetchMissing(
        account: AccountID, reader: any SourceReader, store: ArchiveStore, folder: MediaFolder,
        kinds: Set<MessageKind>, limit: Int, pause: Duration = .milliseconds(500),
        sleep: @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
        onProgress: @Sendable (_ done: Int, _ total: Int) async -> Void = { _, _ in }
    ) async throws -> MediaSyncResult {
        guard try store.mode(for: account) != .never else { throw BackupError.numberIsOff(account) }
        let wanted = try store.mediaWanted(account: account, kinds: kinds, limit: .max)
        let batch = wanted.prefix(max(limit, 0))
        var result = MediaSyncResult(remaining: wanted.count)
        guard !batch.isEmpty else { return result }
        let live = try await reader.currentAccount()
        guard live == account else { throw SourceError.accountChanged(expected: account, found: live) }

        var failuresInARow = 0
        await onProgress(0, batch.count)
        for (index, request) in batch.enumerated() {
            do {
                if index > 0 { try await sleep(pause) }
                try Task.checkCancellation()
                // The user can switch a number off while a long copy runs.
                guard try store.mode(for: account) != .never else { throw BackupError.numberIsOff(account) }
            } catch is CancellationError {
                result.stopped = .cancelled
                return result
            }
            let file: MediaFile?
            var reason = "not available"
            do {
                file = try await reader.file(for: request)
            } catch is CancellationError {
                result.stopped = .cancelled
                return result
            } catch SourceError.fileUnavailable {
                file = nil
                failuresInARow = 0
            } catch is MediaTooLarge, PageFileError.tooLarge {
                // The source answered and chose not to hand it over.
                file = nil
                reason = "too large"
                failuresInARow = 0
            } catch let error as SourceError where endsTheRun(error) {
                result.stopped = .sourceNotReady(error.errorDescription ?? notAnswering)
                return result
            } catch {
                failuresInARow += 1
                guard failuresInARow < failureLimit, await isReady(reader) else {
                    result.stopped = .sourceNotReady(notAnswering)
                    return result
                }
                file = nil
                reason = "could not be read"
            }
            if let file {
                let path = try folder.save(file.data, account: account, fileExtension: file.fileExtension)
                try store.mediaSaved(request.id, path: path)
                result.saved += 1
                failuresInARow = 0
            } else {
                try store.mediaFailed(request.id, reason: reason)
                result.unavailable += 1
            }
            result.remaining -= 1
            await onProgress(index + 1, batch.count)
        }
        return result
    }

    private static func endsTheRun(_ error: SourceError) -> Bool {
        switch error {
        case .notReady, .accountUnreadable, .accountChanged: true
        case .scriptFailed, .unexpectedData, .fileUnavailable: false
        }
    }

    private static func isReady(_ reader: any SourceReader) async -> Bool {
        (try? await reader.syncState())?.isConnected == true
    }
}
