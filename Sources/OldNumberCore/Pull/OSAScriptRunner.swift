import Foundation

/// Runs AppleScript in a separate `osascript` process. Inside the app, `NSAppleScript` waited forever for
/// a browser's reply when used away from the main thread; a process can be stopped when time is up.
public struct OSAScriptRunner: AppleScriptRunner {
    private let timeout: TimeInterval

    public init(timeout: TimeInterval = 60) { self.timeout = timeout }

    public func run(_ source: String, handler: String, arguments: [String]) async throws -> String {
        let script = Self.script(source, handler: handler, arguments: arguments)
        let timeout = timeout
        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(with: Result { try Self.execute(script, timeout: timeout) })
            }
        }
    }

    /// The handler plus one call to it. Arguments are escaped string literals, sent through standard input
    /// so that numbers and message IDs never appear in the system's process list.
    static func script(_ source: String, handler: String, arguments: [String]) -> String {
        let values = arguments.map(BrowserScripts.literal).joined(separator: ", ")
        return "\(source)\n\(handler)(\(values))\n"
    }

    private static func execute(_ script: String, timeout: TimeInterval) throws -> String {
        let process = Process(), input = Pipe(), output = Pipe(), errors = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-"]
        process.standardInput = input
        process.standardOutput = output
        process.standardError = errors
        try process.run()

        let expiry = Expiry(process)
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout) { expiry.stop() }
        let problem = Collected()
        let group = DispatchGroup()
        DispatchQueue.global().async(group: group) { problem.data = errors.fileHandleForReading.readDataToEndOfFile() }
        try? input.fileHandleForWriting.write(contentsOf: Data(script.utf8))
        try? input.fileHandleForWriting.close()
        let answer = output.fileHandleForReading.readDataToEndOfFile()
        group.wait()
        process.waitUntilExit()

        if expiry.finish() { throw AppleScriptError(number: -1712, message: "no answer in time") }
        guard process.terminationStatus == 0 else { throw error(from: String(decoding: problem.data, as: UTF8.self)) }
        let text = String(decoding: answer, as: UTF8.self)
        return text.hasSuffix("\n") ? String(text.dropLast()) : text
    }

    /// `osascript` writes `53:72: execution error: Not allowed. (-1743)`.
    static func error(from text: String) -> AppleScriptError {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let line = trimmed.range(of: "error: ").map { String(trimmed[$0.upperBound...]) } ?? trimmed
        guard let match = line.firstMatch(of: #/\((-?\d+)\)$/#), let number = Int(match.1) else {
            return AppleScriptError(number: 0, message: line)
        }
        return AppleScriptError(number: number, message: line[..<match.range.lowerBound].trimmingCharacters(in: .whitespaces))
    }
}

/// Written by one queue and read after its group has finished.
private final class Collected: @unchecked Sendable { var data = Data() }

/// Stops the process once if it runs too long, and never after it has finished.
private final class Expiry: @unchecked Sendable {
    private let lock = NSLock()
    private let process: Process
    private var expired = false
    private var finished = false

    init(_ process: Process) { self.process = process }

    func stop() {
        lock.withLock {
            guard !finished else { return }
            expired = true
            process.terminate()
        }
    }

    func finish() -> Bool { lock.withLock { finished = true; return expired } }
}
