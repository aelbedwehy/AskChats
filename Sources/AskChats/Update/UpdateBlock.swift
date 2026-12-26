import Foundation

/// Why this copy of the app does not update itself.
enum UpdateBlock: Equatable, Sendable {
    case demo
    /// Run with `swift run` or as a bare binary.
    case notAnApp
    /// Opened from the disk image, or moved aside by macOS before the user moved it anywhere.
    case wrongPlace
    /// Built without a feed address or a signing key.
    case notConfigured

    struct Copy: Equatable, Sendable {
        var bundle: URL
        var identifier: String?
        var feed: String?
        var publicKey: String?
        var isReadOnlyVolume: Bool
    }

    static func reason(for copy: Copy, isDemo: Bool) -> UpdateBlock? {
        if isDemo { return .demo }
        if copy.identifier == nil || copy.bundle.pathExtension != "app" { return .notAnApp }
        if copy.isReadOnlyVolume || copy.bundle.path.contains("/AppTranslocation/") { return .wrongPlace }
        if (copy.feed ?? "").isEmpty || (copy.publicKey ?? "").isEmpty { return .notConfigured }
        return nil
    }
}

extension UpdateBlock.Copy {
    init(_ bundle: Bundle) {
        self.init(
            bundle: bundle.bundleURL,
            identifier: bundle.bundleIdentifier,
            feed: bundle.object(forInfoDictionaryKey: "SUFeedURL") as? String,
            publicKey: bundle.object(forInfoDictionaryKey: "SUPublicEDKey") as? String,
            isReadOnlyVolume: (try? bundle.bundleURL.resourceValues(forKeys: [.volumeIsReadOnlyKey]))?
                .volumeIsReadOnly == true
        )
    }
}

/// The build made by `scripts/test-update.sh`: it updates itself but only ever shows invented data.
/// The mark is part of the signed Info.plist, and the released app's identifier never honours it.
enum UpdateTest {
    static let releasedIdentifier = "com.elbedwehy.askchats"

    static func isActive(identifier: String?, mark: Any?) -> Bool {
        identifier != releasedIdentifier && mark as? Bool == true
    }

    static func isActive(_ bundle: Bundle = .main) -> Bool {
        isActive(identifier: bundle.bundleIdentifier, mark: bundle.object(forInfoDictionaryKey: "AskChatsUpdateTest"))
    }

    /// Keeps the test build away from the real archive, browsers and WhatsApp.
    static func options(_ options: LaunchOptions) -> LaunchOptions {
        var result = options
        if isActive() { result.isDemo = true }
        return result
    }
}
