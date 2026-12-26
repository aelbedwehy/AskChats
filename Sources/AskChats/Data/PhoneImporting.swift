import AskChatsCore
import Foundation

/// Which name in an export is the user. Never guessed when the export does not say.
enum ImportOwner: Hashable, Sendable {
    case unknown
    case name(String)
    case wroteNothing

    var name: String? { if case .name(let name) = self { name } else { nil } }
}

struct ImportPerson: Hashable, Sendable {
    var name: String
    var messageCount: Int
}

struct ImportChat: Identifiable, Hashable, Sendable {
    var id: String
    var name: String
}

/// One export as read, with the choices the user can still correct.
struct ImportItem: Identifiable, Equatable, Sendable {
    var id: URL
    var chatName: String
    var isGroup: Bool
    var people: [ImportPerson]
    var messageCount: Int
    var firstDate: Date?
    var lastDate: Date?
    var filesPresent: Int
    var filesMissing: Int
    var possibleDateOrders: [ExportDateOrder]
    var dateOrder: ExportDateOrder
    var account: AccountID?
    var owner: ImportOwner
    /// `nil` lets the importer match the name or make a new chat.
    var chatID: String?
    var matches: [ImportChat]

    var fileName: String { id.lastPathComponent }
}

struct ImportFailure: Equatable, Sendable {
    var fileName: String
    var message: String
}

struct ImportBatch: Sendable {
    var items: [ImportItem]
    var failures: [ImportFailure]
}

struct ImportOutcome: Equatable, Sendable {
    var chatName: String
    var added: Int
    var updated: Int
    var alreadySynced: Int
    var filesSaved: Int
    var filesMissing: Int
}

/// Reads and writes chats exported from the phone, away from the main thread.
protocol PhoneImporting: Sendable {
    func load(_ urls: [URL]) async throws -> ImportBatch
    /// The same export with day and month read another way.
    func reading(_ item: ImportItem, as order: ExportDateOrder) async throws -> ImportItem
    /// The archived chats of another number that fit.
    func matches(for item: ImportItem, account: AccountID) async throws -> [ImportChat]
    func run(_ item: ImportItem) async throws -> ImportOutcome
    /// Forgets what was read.
    func discard() async
}
