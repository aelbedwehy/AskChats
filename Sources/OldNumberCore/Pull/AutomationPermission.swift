import AppKit
import Foundation

/// macOS's "may OldNumber control this app" decision.
public enum AutomationPermission {
    public enum Status: Sendable, Equatable {
        case granted, denied
        /// Sending a script now would show the system prompt.
        case notAsked
        /// The app is not running or macOS could not say.
        case unavailable
    }

    /// Never prompts.
    public static func status(bundleID: String) -> Status { determine(bundleID, askingUser: false) }

    /// Shows the system prompt when the user has not decided yet. Call only when the user asks for it,
    /// with the app running. Waits for the answer, away from the main thread.
    public static func request(bundleID: String) async -> Status {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(returning: determine(bundleID, askingUser: true))
            }
        }
    }

    private static func determine(_ bundleID: String, askingUser: Bool) -> Status {
        let target = NSAppleEventDescriptor(bundleIdentifier: bundleID)
        guard let address = target.aeDesc else { return .unavailable }
        let result = AEDeterminePermissionToAutomateTarget(address, typeWildCard, typeWildCard, askingUser)
        return switch Int(result) {
        case Int(noErr): .granted
        case -1743: .denied
        case -1744: .notAsked
        default: .unavailable
        }
    }
}
