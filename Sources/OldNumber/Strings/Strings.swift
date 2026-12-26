import Foundation

/// All interface text, kept together so Arabic can be added later.
enum Strings {
    static let locale = Locale(identifier: "en_US")

    enum App {
        static let name = "OldNumber"
        static let demoBadge = "Demo data"
        static let demoHelp = "Invented chats. Nothing on this Mac is read or changed."
        static let refresh = "Refresh"
        static let refreshHelp = "Look for WhatsApp on this Mac again"
        static let backUp = "Back Up…"
        static let backUpHelp = "Back up the selected number"
        static let ok = "OK"
        static let cancel = "Cancel"
        static let done = "Done"
        static let errorTitle = "Something went wrong"
        static let openFailedTitle = "OldNumber could not open its archive"
    }

    enum Sidebar {
        static let numbers = "Numbers"
        static let thisMac = "On this Mac"
        static let looking = "Looking…"
        static let noneFound = "No WhatsApp found"
        static let noNumbers = "Nothing archived yet"
        static let unknownNumber = "Number not known yet"
        static let rename = "Rename…"
        static let renameTitle = "Name this number"
        static let renamePlaceholder = "Shop, Support, Personal…"
        static let save = "Save"
        static let showDetails = "Source details"
    }

    enum Time {
        static let today = "Today"
        static let yesterday = "Yesterday"
        static let todayInSentence = "today"
        static let yesterdayInSentence = "yesterday"
        static func daysAgo(_ days: Int) -> String { "\(days) days ago" }
    }

    enum Empty {
        static let archiveTitle = "Nothing archived yet"
        static let archiveHelp = "Pick a WhatsApp under On this Mac and back it up. Its chats will show here."
        static let noWhatsAppTitle = "No WhatsApp found"
        static let noWhatsAppHelp = "Sign in at web.whatsapp.com in Chrome or Safari, or in the WhatsApp Mac app, then press Refresh."
        static let chooseChatTitle = "Choose a chat"
        static let chooseChatHelp = "Archived messages can be read here, even if the number is gone."
        static let numberNotArchivedTitle = "Not archived yet"
        static let numberNotArchivedHelp = "Back up this number to read its chats here."
        static let noResultsTitle = "No results"
        static func noResultsHelp(_ query: String) -> String { "Nothing matches “\(query)”." }
    }
}
