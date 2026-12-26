import Foundation

/// What a sync is doing right now, in the order the steps happen.
public enum SyncStep: Codable, Hashable, Sendable {
    case openingWhatsApp
    case waitingForWhatsApp
    case receivingMessages
    case readingMessages(done: Int, total: Int)
    case savingFiles(done: Int, total: Int)
    case readingPictures(done: Int)
}

/// What one sync brought in.
public struct SyncReport: Codable, Hashable, Sendable {
    public var account: AccountID
    /// The app and profile the number was read from.
    public var source: String
    public var finishedAt: Date
    public var messages: MergeResult
    /// The latest message WhatsApp itself had.
    public var newestMessageAt: Date?
    /// `false` when WhatsApp was still receiving after the time limit, so newer messages may be missing.
    public var isUpToDate: Bool
    /// `false` when the source cannot tell whether WhatsApp was connected, such as a quiet Mac app.
    public var isConfirmed = true
    public var filesSaved = 0
    public var filesMissing = 0
    public var picturesRead = 0
    /// Things that went wrong after the messages were safely stored.
    public var notes: [String] = []

    public init(
        account: AccountID, source: String, finishedAt: Date, messages: MergeResult, newestMessageAt: Date?, isUpToDate: Bool
    ) {
        self.account = account; self.source = source; self.finishedAt = finishedAt; self.messages = messages
        self.newestMessageAt = newestMessageAt; self.isUpToDate = isUpToDate
    }
}

extension DetectedSource {
    /// The app, and the profile when it has one.
    public var title: String { [appName, profileName].compactMap { $0 }.joined(separator: " · ") }

    /// Whether a sync can start here: it is ready, or only needs WhatsApp to be opened.
    public var canSync: Bool {
        switch readiness {
        case .ready, .needsAppOpen, .needsWhatsAppTab, .needsConnection: account != nil
        case .needsSetting, .needsPermission, .notSupportedYet: false
        }
    }
}

extension [DetectedSource] {
    /// Where to read a number from. The Mac app comes first: its file is read without touching WhatsApp,
    /// and it holds more history than WhatsApp Web.
    public func best(for account: AccountID) -> DetectedSource? {
        let matching = filter { $0.account == account }
        return matching.first { $0.canSync && $0.kind == .whatsAppMacApp }
            ?? matching.first { $0.readiness == .ready } ?? matching.first { $0.canSync } ?? matching.first
    }
}
