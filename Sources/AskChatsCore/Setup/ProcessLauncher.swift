import Foundation

/// Starts programs, so tests can record what would run instead.
public protocol ProcessLauncher: Sendable {
    /// Returns once the program has ended; throws when it could not run or reported failure.
    func run(_ executable: URL, arguments: [String]) async throws
}

public struct ProcessLaunchFailed: Error, Equatable, LocalizedError {
    public init() {}
    public var errorDescription: String? { "macOS could not open the app. Open it yourself, then try again." }
}

public struct SystemProcessLauncher: ProcessLauncher {
    public init() {}

    public func run(_ executable: URL, arguments: [String]) async throws {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            process.terminationHandler = { finished in
                continuation.resume(with: finished.terminationStatus == 0 ? .success(()) : .failure(ProcessLaunchFailed()))
            }
            do {
                try process.run()
            } catch {
                process.terminationHandler = nil
                continuation.resume(throwing: ProcessLaunchFailed())
            }
        }
    }
}

extension ProcessLauncher {
    func open(_ arguments: [String]) async throws {
        try await run(URL(fileURLWithPath: "/usr/bin/open"), arguments: arguments)
    }
}
