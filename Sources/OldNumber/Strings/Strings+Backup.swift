extension Strings {
    enum Backup {
        static let question = "Back up this number?"
        static let confirm = "Back Up"
        static let confirmHelp = "Command-Return"
        static let which = "Number"
        static let readOnly = "OldNumber only reads. Nothing in WhatsApp is opened, marked as read or changed."
        static let never = "Never backed up"
        static let runningTitle = "Backing up"
        static let preparing = "Checking the signed-in number…"
        static let keepOpen = "Keep WhatsApp open until this finishes."
        static let stop = "Stop"
        static let finishedTitle = "Backup finished"
        static let failedTitle = "Backup did not finish"
        static let nothingNew = "Everything was already archived."
        static let tryAgain = "Try Again…"
        static let notReadyTitle = "Not ready to back up"
        static func backedUp(_ when: String) -> String { "Backed up \(when)" }
        static func foundIn(_ place: String) -> String { "Found in \(place)" }
        static func progress(done: Int, total: Int) -> String {
            "\(done.formatted(.number.locale(Strings.locale))) of \(total.formatted(.number.locale(Strings.locale))) messages"
        }
        static func summary(added: Int, updated: Int, kept: Int) -> String {
            guard added + updated + kept > 0 else { return nothingNew }
            return "\(added) new, \(updated) updated, \(kept) kept after deletion"
        }
    }

    enum Failure {
        static let stopped = "The backup was stopped."
        static let stoppedNext = "What was already read is kept. Run it again to read the rest."
        static let accountChangedNext = "Sign that number back in, or start again and approve the new number."
        static let unreadableNext = "Open WhatsApp, wait until the chats appear, then try again."
        static let notReadyNext = "Fix that, press Refresh, then back up again."
        static let scriptNext = "Check that the WhatsApp tab is open and finished loading, then try again."
        static let dataNext = "WhatsApp may have changed. Nothing was lost; check for a newer version of OldNumber."
        static let expiredNext = "Start the backup again and confirm the number."
        static let generalNext = "Nothing was removed from the archive. Try again."
        static func notOnThisMac(_ number: String) -> String {
            "\(number) is not signed in on this Mac. Sign it in at web.whatsapp.com or in WhatsApp, then try again."
        }
    }

    enum Source {
        static let title = "Source"
        static let app = "App"
        static let profile = "Profile"
        static let number = "Number"
        static let status = "Status"
        static let lastBackup = "Last backup"
        static let backUp = "Back Up This Number…"
        static let checkAgain = "Check Again"
        static let allowAccess = "Allow Access…"
        static let noProfile = "Default"
        static let readyTitle = "Ready to back up"
        static let readyHelp = "OldNumber reads this WhatsApp only after you confirm the number."
        static let noTabTitle = "WhatsApp is not open"
        static let settingTitle = "One setting is off"
        static let permissionTitle = "macOS permission needed"
        static let unsupportedTitle = "Not supported yet"
        static func appClosedTitle(_ app: String) -> String { "\(app) is closed" }
        static func appClosedHelp(_ app: String) -> String { "Open \(app), then press Check Again." }
        static func noTabHelp(_ app: String) -> String { "Open web.whatsapp.com in \(app), then press Check Again." }
    }
}
