import Foundation

/// What has already happened, so a reminder is shown once per week.
struct ReminderState: Codable, Equatable, Sendable {
    /// When the reminder was turned on or its time changed. Earlier due times do not count as missed.
    var since: Date
    /// The due time already shown. Storing the due time, not the delivery time, means a reminder shown
    /// late after sleep does not swallow the next week.
    var lastHandledDue: Date?
}

/// A weekly wall-clock time. The calendar passed in carries the time zone, so travel is handled by the caller
/// passing the current one.
struct ReminderSchedule: Codable, Equatable, Sendable {
    /// `Calendar` numbering: 1 is Sunday, 5 is Thursday.
    var weekday: Int
    var hour: Int
    var minute: Int

    static let standard = ReminderSchedule(weekday: 5, hour: 21, minute: 0)

    /// Two handled due times are never closer than this. It absorbs repeated clock hours and time zone moves.
    static let minimumSpacing: TimeInterval = 4 * 24 * 60 * 60
    private static let week: TimeInterval = 7 * 24 * 60 * 60

    func nextDue(after date: Date, calendar: Calendar) -> Date? {
        calendar.nextDate(
            after: date, matching: DateComponents(hour: hour, minute: minute, weekday: weekday),
            matchingPolicy: .nextTime, repeatedTimePolicy: .first, direction: .forward
        )
    }

    func lastDue(atOrBefore date: Date, calendar: Calendar) -> Date? {
        var found: Date?
        var cursor = date.addingTimeInterval(-2 * Self.week)
        while let due = nextDue(after: cursor, calendar: calendar), due <= date {
            found = due
            cursor = due
        }
        return found
    }

    /// The due time that is waiting to be shown, including one missed while the Mac slept or was off.
    /// Several missed weeks still give one reminder.
    func pendingDue(now: Date, state: ReminderState, calendar: Calendar) -> Date? {
        let state = Self.repaired(state, now: now)
        guard let due = lastDue(atOrBefore: now, calendar: calendar), due > state.since else { return nil }
        if let handled = state.lastHandledDue, due.timeIntervalSince(handled) < Self.minimumSpacing {
            return nil
        }
        return due
    }

    /// A clock that was far ahead and then corrected must not silence reminders until it catches up.
    static func repaired(_ state: ReminderState, now: Date) -> ReminderState {
        var repaired = state
        let limit = now.addingTimeInterval(week)
        if repaired.since > limit { repaired.since = now }
        if let handled = repaired.lastHandledDue, handled > limit { repaired.lastHandledDue = nil }
        return repaired
    }
}
