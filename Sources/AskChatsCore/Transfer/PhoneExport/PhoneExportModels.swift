import Foundation

/// How the day, month and year are ordered in an export. The file itself never says.
public enum ExportDateOrder: String, Codable, Sendable, CaseIterable {
    case dayMonthYear, monthDayYear, yearMonthDay
}

/// A date and time as written in the file. A time zone is applied only when importing.
public struct ExportLocalTime: Hashable, Sendable, Comparable {
    public var year, month, day, hour, minute: Int
    /// `nil` when the export is only precise to the minute.
    public var second: Int?

    public init(year: Int, month: Int, day: Int, hour: Int, minute: Int, second: Int? = nil) {
        self.year = year; self.month = month; self.day = day
        self.hour = hour; self.minute = minute; self.second = second
    }

    public func date(in timeZone: TimeZone) -> Date? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar.date(from: DateComponents(
            year: year, month: month, day: day, hour: hour, minute: minute, second: second ?? 0))
    }

    public static func < (a: Self, b: Self) -> Bool {
        (a.year, a.month, a.day, a.hour, a.minute, a.second ?? 0)
            < (b.year, b.month, b.day, b.hour, b.minute, b.second ?? 0)
    }
}

/// One message of an export, before it belongs to a number or a chat.
public struct PhoneExportLine: Hashable, Sendable {
    public var time: ExportLocalTime
    /// The name as the phone showed it. `nil` for WhatsApp's own notes.
    public var sender: String?
    public var kind: MessageKind
    public var text: String?
    /// The file's name inside the export.
    public var attachment: String?
    /// The export only says that some file was left out; `text` holds its words.
    public var isOmittedMedia = false
    public var isEdited = false

    public init(time: ExportLocalTime, sender: String?, kind: MessageKind, text: String? = nil, attachment: String? = nil) {
        self.time = time; self.sender = sender; self.kind = kind; self.text = text; self.attachment = attachment
    }
}

/// The whole text of one export.
public struct PhoneExportTranscript: Sendable, Equatable {
    public var lines: [PhoneExportLine]
    /// People who wrote something, in the order they first appear.
    public var participants: [String]
    /// The orders that fit every date. More than one means the user has to say which.
    public var possibleDateOrders: [ExportDateOrder]
    /// The order `lines` were read with.
    public var dateOrder: ExportDateOrder
    /// iPhone signs the first note with the chat's title, which helps when the file name does not say.
    public var titleHint: String?

    public var isDateOrderAmbiguous: Bool { possibleDateOrders.count != 1 }
}

/// Errors name the next step and never carry message text or file names.
public enum PhoneExportError: Error, Equatable, LocalizedError {
    case notAnExport
    case unsafeArchive
    case tooLarge
    case damaged
    case dateOrderImpossible
    case missingNumber
    case missingOwner

    public var errorDescription: String? {
        switch self {
        case .notAnExport:
            "This is not a chat exported from WhatsApp. On the phone, open the chat, choose Export chat, and pick that file."
        case .unsafeArchive:
            "The export was refused because it holds links or unsafe file paths. Export the chat again from the phone."
        case .tooLarge: "The export is too large to import. Export the chat again without media."
        case .damaged:
            "The zip file is damaged, locked or in an unusual format. Export the chat again from the phone."
        case .dateOrderImpossible:
            "The dates in this export cannot be read in that order. Choose the other order of day and month."
        case .missingNumber: "Choose which of your numbers this chat belongs to, then import again."
        case .missingOwner: "Choose which of the names in this chat is yours, then import again."
        }
    }
}
