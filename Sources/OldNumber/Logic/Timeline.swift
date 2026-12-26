import Foundation
import OldNumberCore

enum TimelineRowID: Hashable, Sendable {
    case day(Date)
    case message(Int64)
}

/// One row of a conversation: a day separator or a message.
enum TimelineRow: Hashable, Sendable, Identifiable {
    case day(Date)
    case message(ArchivedMessage, showsSender: Bool)

    var id: TimelineRowID {
        switch self {
        case .day(let start): .day(start)
        case .message(let archived, _): .message(archived.rowID)
        }
    }

    /// Groups messages (in reading order) under day separators. Messages without a date stay with the day before them.
    static func rows(for messages: [ArchivedMessage], isGroup: Bool, calendar: Calendar) -> [TimelineRow] {
        var rows: [TimelineRow] = []
        var currentDay: Date?
        var previousSender: String?
        for archived in messages {
            let message = archived.message
            if let sentAt = message.sentAt {
                let day = calendar.startOfDay(for: sentAt)
                if day != currentDay {
                    rows.append(.day(day))
                    currentDay = day
                    previousSender = nil
                }
            }
            let sender = message.kind == .system || message.isFromMe ? nil : message.senderID ?? message.senderName
            rows.append(.message(archived, showsSender: isGroup && sender != nil && sender != previousSender))
            previousSender = sender
        }
        return rows
    }
}
