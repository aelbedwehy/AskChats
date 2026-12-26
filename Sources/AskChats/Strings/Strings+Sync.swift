import AskChatsCore

extension Strings {
    enum Sync {
        static let opening = "Opening WhatsApp to get the latest messages…"
        static let waiting = "Waiting for WhatsApp to connect…"
        static let receiving = "WhatsApp is receiving new messages…"

        static func step(_ step: SyncStep?) -> String {
            switch step {
            case nil: Backup.preparing
            case .openingWhatsApp: opening
            case .waitingForWhatsApp: waiting
            case .receivingMessages: receiving
            case .readingMessages(let done, let total): Backup.progress(done: done, total: total)
            case .savingFiles(let done, let total): "Saving files: \(count(done)) of \(count(total))"
            case .readingPictures(let done): "Reading the words in pictures: \(count(done))"
            }
        }

        private static func count(_ number: Int) -> String { number.formatted(.number.locale(Strings.locale)) }
    }
}

extension SyncStep {
    /// How far a step with a known end is.
    var fraction: Double? {
        switch self {
        case .readingMessages(let done, let total), .savingFiles(let done, let total):
            total > 0 ? Double(min(done, total)) / Double(total) : nil
        default: nil
        }
    }
}
