import AskChatsCore
import Foundation

/// Everything the screens ask of this Mac beyond the archive. The demo and tests supply their own,
/// so neither ever touches a browser or a setting.
struct Machine: Sendable {
    struct FirefoxState: Equatable, Sendable {
        /// The file that lets Firefox start AskChats' helper is in place.
        var helperInstalled = false
        /// The add-on is talking to the app right now.
        var connected = false
    }

    /// Every installed browser with all its profiles.
    var browsers: @Sendable () async -> [InstalledBrowser]
    /// Whether "Allow JavaScript from Apple Events" is on in one Chromium profile.
    var allowsAppleEvents: @Sendable (_ bundleID: String, _ profileID: String) async -> Bool
    var setAppleEvents: @Sendable (_ on: Bool, _ bundleID: String, _ profiles: [String]) async throws -> ChromiumSetupResult
    var firefox: @Sendable () async -> FirefoxState
    var installFirefoxHelper: @Sendable () throws -> Void
    var removeFirefoxHelper: @Sendable () throws -> Void
    /// Called at every launch: the app may have moved since the user set Firefox up.
    var refreshFirefoxHelper: @Sendable () -> Void
    /// Shows the bundled add-on to Firefox. `false` when this build carries none.
    var openFirefoxAddOn: @Sendable (_ profileFolder: URL?) async throws -> Bool
    var openWhatsApp: @Sendable (DetectedSource) async throws -> Void
    var openFullDiskAccess: @Sendable () async -> Void
    /// Shows macOS's own question about controlling a browser.
    var allowControl: @Sendable (_ bundleID: String) async -> Void
    var pause: @Sendable (Duration) async throws -> Void
}
