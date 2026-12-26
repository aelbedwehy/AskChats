import Foundation

/// What the command line tool and agents may ask of the running app. Reading the archive needs no command:
/// the tool opens the file itself. There is no command that sends, and none that answers a question for the user.
public enum AppCommand: String, Sendable, CaseIterable {
    /// `AppStatus`.
    case status
    /// `SyncCommand` -> `SyncAnswer`. Returns at once; `syncStatus` follows it.
    case sync
    case syncStatus
    /// `ModeCommand` -> `Decision`. Turning a number automatic waits for the user.
    case setMode
    /// `RemovalRequest` -> `RemovalAnswer`. Always waits for the user.
    case remove
    /// Brings the app's window to the front.
    case show
}

public struct SourceStatus: Codable, Hashable, Sendable {
    public var name: String
    public var isReady: Bool
    /// What is missing, when it is not ready.
    public var needs: String?
    public init(name: String, isReady: Bool, needs: String?) { self.name = name; self.isReady = isReady; self.needs = needs }
}

public struct NumberStatus: Codable, Hashable, Sendable {
    public var account: AccountID
    public var label: String?
    public var mode: SyncMode
    public var chats: Int
    public var messages: Int
    public var lastSyncAt: Date?
    public var sources: [SourceStatus]

    public init(account: AccountID, label: String?, mode: SyncMode, chats: Int, messages: Int, lastSyncAt: Date?, sources: [SourceStatus]) {
        self.account = account; self.label = label; self.mode = mode; self.chats = chats
        self.messages = messages; self.lastSyncAt = lastSyncAt; self.sources = sources
    }
}

public struct AppStatus: Codable, Hashable, Sendable {
    public var version: String
    public var numbers: [NumberStatus]
    /// Places where WhatsApp was found but the number could not be read.
    public var unknownSources: [SourceStatus]
    /// Questions waiting for the user's click in the app.
    public var openQuestions: Int

    public init(version: String, numbers: [NumberStatus], unknownSources: [SourceStatus], openQuestions: Int) {
        self.version = version; self.numbers = numbers; self.unknownSources = unknownSources; self.openQuestions = openQuestions
    }
}

public struct SyncCommand: Codable, Hashable, Sendable {
    /// `nil` means every number that is not set to never.
    public var accounts: [AccountID]?
    public init(accounts: [AccountID]? = nil) { self.accounts = accounts }
}

/// Where one number's sync stands.
public enum SyncProgress: Codable, Hashable, Sendable {
    case waiting
    case running(SyncStep?)
    case done(SyncReport)
    /// The app is asking the user about this number.
    case needsYes
    /// The number is set to never sync.
    case off
    case failed(String)
}

public struct NumberSync: Codable, Hashable, Sendable {
    public var account: AccountID
    public var label: String?
    public var state: SyncProgress
    public init(account: AccountID, label: String?, state: SyncProgress) { self.account = account; self.label = label; self.state = state }
}

public struct SyncAnswer: Codable, Hashable, Sendable {
    public var isRunning: Bool
    public var numbers: [NumberSync]
    public init(isRunning: Bool, numbers: [NumberSync]) { self.isRunning = isRunning; self.numbers = numbers }
}

public struct ModeCommand: Codable, Hashable, Sendable {
    public var account: AccountID
    public var mode: SyncMode
    public init(account: AccountID, mode: SyncMode) { self.account = account; self.mode = mode }
}

/// Whether something was done or waits for the user's click in the app.
public enum Decision: String, Codable, Hashable, Sendable { case done, waitingForUser, nothingToDo }

public struct RemovalAnswer: Codable, Hashable, Sendable {
    public var preview: RemovalPreview
    public var decision: Decision
    public init(preview: RemovalPreview, decision: Decision) { self.preview = preview; self.decision = decision }
}
