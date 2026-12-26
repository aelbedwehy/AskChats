/// Where a reader looks for signed-in WhatsApp pages.
protocol PageFinder: Sendable {
    /// Throws when there is nowhere to look, saying what the user can do.
    func find() async throws -> PageSearch
}

struct FoundPage: Sendable {
    var page: any WhatsAppPage
    var account: AccountID
}

struct PageSearch: Sendable {
    var pages: [FoundPage]
    /// Why some page could not say its number, for when none could.
    var failure: (any Error)?
}
