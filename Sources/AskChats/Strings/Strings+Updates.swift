extension Strings {
    enum Update {
        static let section = "Updates"
        static let version = "Version"
        static let developmentBuild = "Development build"
        static let lastCheck = "Last check"
        static let never = "Never"
        static let automatic = "Update AskChats automatically"
        static let check = "Check for Updates…"
        static let checking = "Checking for a newer version…"
        static let upToDate = "AskChats is up to date."
        static let failed = "Could not check for updates. Make sure this Mac is online; AskChats tries again later."
        static let demo = "Updates are off in demo mode."
        static let notAnApp = "Updates are off outside the app. Build it with scripts/build-app.sh and open that."
        static let moveToApplications = "To get updates, quit AskChats, move it to Applications and open it there."
        static let notConfigured = "This copy cannot update itself. Download AskChats again from its releases page."
        static func downloading(_ version: String) -> String { "Getting version \(version)…" }
        static func waiting(_ version: String) -> String {
            "Version \(version) is ready. AskChats restarts when the current work is done."
        }
        static func installing(_ version: String) -> String { "Installing version \(version)…" }

        static func note(_ state: UpdateState) -> String? {
            switch state {
            case .idle: nil
            case .checking: checking
            case .upToDate: upToDate
            case .downloading(let version): downloading(version)
            case .waiting(let version): waiting(version)
            case .installing(let version): installing(version)
            case .failed: failed
            case .off(.demo): demo
            case .off(.notAnApp): notAnApp
            case .off(.wrongPlace): moveToApplications
            case .off(.notConfigured): notConfigured
            }
        }
    }
}
