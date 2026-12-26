import Foundation

/// A refusal that says what to do next. Never holds message text or a full number.
public struct ToolError: Error, Equatable, LocalizedError, Sendable {
    /// The command's exit code.
    public enum Code: Int32, Sendable {
        case failed = 1, usage, notFound, ambiguous, unreachable
    }

    public var code: Code
    public var message: String

    public init(_ code: Code, _ message: String) {
        self.code = code
        self.message = message
    }

    public var errorDescription: String? { message }

    static func usage(_ message: String) -> ToolError { ToolError(.usage, message) }
    static func notFound(_ message: String) -> ToolError { ToolError(.notFound, message) }

    static let noArchive = ToolError(
        .notFound, "There is no archive yet. Open AskChats, connect a WhatsApp number and sync it once.")
    static let unreachable = ToolError(.unreachable, "AskChats did not start. Open the AskChats app, then try again.")
    static let notInstalled = ToolError(.unreachable, "AskChats could not be opened. Install it in Applications and open it once.")
}
