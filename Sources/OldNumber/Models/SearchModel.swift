import OldNumberCore
import Observation

struct ChatMatch: Identifiable, Hashable, Sendable {
    var account: AccountID
    var summary: ChatSummary
    var id: String { account.rawValue + "/" + summary.id }
}

enum SearchScope: Hashable, Sendable { case thisNumber, allNumbers }

@MainActor @Observable
final class SearchModel {
    static let hitLimit = 200

    var query = ""
    var scope = SearchScope.thisNumber
    var isPresented = false
    private(set) var chats: [ChatMatch] = []
    private(set) var hits: [SearchHit] = []
    /// The query the current results belong to.
    private(set) var resultsQuery = ""
    private(set) var errorMessage: String?

    var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    var isActive: Bool { !trimmedQuery.isEmpty }

    /// `current == nil` or the "All numbers" scope searches every archived number.
    func run(client: ArchiveClient, current: AccountID?, all: [AccountID]) async {
        let text = trimmedQuery
        let target = scope == .thisNumber ? current : nil
        guard !text.isEmpty else { return clear() }
        do {
            var matches: [ChatMatch] = []
            for account in target.map({ [$0] }) ?? all {
                let found = try await client.chats(account: account, nameFilter: text)
                matches += found.map { ChatMatch(account: account, summary: $0) }
            }
            let foundHits = try await client.search(text, account: target, limit: Self.hitLimit)
            // A newer keystroke has taken over.
            guard !Task.isCancelled, text == trimmedQuery else { return }
            chats = matches
            hits = foundHits
            resultsQuery = text
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
            resultsQuery = text
        }
    }

    private func clear() {
        chats = []
        hits = []
        resultsQuery = ""
        errorMessage = nil
    }
}
