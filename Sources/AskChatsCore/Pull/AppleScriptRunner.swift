/// An error raised while running AppleScript, as the system numbered it.
public struct AppleScriptError: Error, Equatable {
    public let number: Int
    public let message: String
    public init(number: Int, message: String) { self.number = number; self.message = message }
}

public protocol AppleScriptRunner: Sendable {
    /// Calls the handler named `handler` (lower case) in `source`. The arguments must reach it as plain
    /// text values, whatever they contain.
    func run(_ source: String, handler: String, arguments: [String]) async throws -> String
}

extension SourceError {
    /// Turns a scripting failure into what the user can do about it.
    static func scripting(_ error: AppleScriptError, browser: BrowserApp) -> SourceError {
        if error.number == -1743 { return .notReady(.needsPermission(Guidance.automation(browser.name))) }
        if error.number == -600 || error.number == -609 { return .notReady(.needsAppOpen) }
        let message = error.message
        if message.contains("Allow JavaScript from Apple Events")
            || (message.contains("JavaScript") && message.contains("turned off")) {
            let steps = browser.engine == .safari ? SafariScanner.settingSteps
                : "In \(browser.name), turn on \(ChromiumBrowser.developerMenu(for: browser.bundleID)) "
                    + "> Allow JavaScript from Apple Events."
            return .notReady(.needsSetting(steps))
        }
        return .scriptFailed("AppleScript error \(error.number): \(Redaction.scrub(message))")
    }
}

/// Keeps numbers out of error messages, which end up in the backup history.
enum Redaction {
    static func scrub(_ text: String) -> String {
        String(text.replacing(#/\d{5,}/#, with: "…").prefix(200))
    }
}

extension ChromiumBrowser {
    static func developerMenu(for bundleID: String) -> String {
        known.first { $0.bundleID == bundleID }?.developerMenu ?? "View > Developer"
    }
}
