import Foundation
@testable import AskChatsCore

/// Records what would have been started.
actor SetupFakeLauncher: ProcessLauncher {
    private(set) var runs: [[String]] = []
    func run(_ executable: URL, arguments: [String]) async throws { runs.append([executable.path] + arguments) }
}

/// A clock that only moves when somebody sleeps.
final class SetupClock: @unchecked Sendable {
    private let lock = NSLock()
    private var date = Date(timeIntervalSinceReferenceDate: 800_000_000)
    let start = Date(timeIntervalSinceReferenceDate: 800_000_000)
    var now: Date { lock.withLock { date } }
    var elapsed: TimeInterval { now.timeIntervalSince(start) }
    func advance(_ duration: Duration) {
        let parts = duration.components
        lock.withLock { date += Double(parts.seconds) + Double(parts.attoseconds) / 1e18 }
    }
}

/// Answers by the fake time, as a WhatsApp that changes while it is waited for.
struct SetupFakeReader: SourceReader {
    var clock = SetupClock()
    var account: @Sendable (TimeInterval) throws -> AccountID = { _ in accountA }
    var state: @Sendable (TimeInterval) throws -> SyncState = { _ in
        SyncState(isConnected: true, isSyncing: false, newestMessageAt: nil)
    }
    var files: @Sendable (MediaRequest) async throws -> MediaFile = { _ in throw SourceError.fileUnavailable }

    func currentAccount() async throws -> AccountID { try account(clock.elapsed) }
    func pull(options: PullOptions, into sink: any PullSink) async throws {}
    func syncState() async throws -> SyncState { try state(clock.elapsed) }
    func file(for request: MediaRequest) async throws -> MediaFile { try await files(request) }
}

actor SetupFakeOpener: WhatsAppOpening {
    private let running: Bool
    private let outcome: OpenOutcome
    private(set) var opened = 0

    init(running: Bool = true, outcome: OpenOutcome = .opened) { self.running = running; self.outcome = outcome }

    func isRunning(_ source: DetectedSource) async -> Bool { running }
    func open(_ source: DetectedSource) async throws -> OpenOutcome {
        opened += 1
        return outcome
    }
}

func setupSource(
    _ kind: SourceKind = .chromiumBrowser, bundleID: String = "com.google.Chrome", profile: String? = "Default",
    account: AccountID? = accountA, folder: URL? = nil
) -> DetectedSource {
    DetectedSource(
        id: "setup", kind: kind, appName: "Test Browser", bundleID: bundleID, profileID: profile, account: account,
        readiness: .ready, dataLocation: folder)
}
