import Foundation
import OldNumberCore

/// Every number, size and date shown in the interface goes through here.
enum Formatting {
    static func bytes(_ count: Int64, locale: Locale = Strings.locale) -> String {
        count.formatted(.byteCount(style: .file).locale(locale))
    }

    /// `0:07`, `3:25`, `1:02:09`.
    static func duration(_ seconds: Double) -> String {
        let total = seconds.isFinite ? Int(max(0, seconds).rounded()) : 0
        let hours = total / 3600
        let minutes = total % 3600 / 60
        let tail = String(format: "%02d", total % 60)
        return hours > 0 ? "\(hours):\(String(format: "%02d", minutes)):\(tail)" : "\(minutes):\(tail)"
    }

    static func time(_ date: Date, calendar: Calendar = .current, locale: Locale = Strings.locale) -> String {
        date.formatted(style(locale: locale, calendar: calendar).hour().minute())
    }

    static func longDate(_ date: Date, calendar: Calendar = .current, locale: Locale = Strings.locale) -> String {
        date.formatted(style(locale: locale, calendar: calendar).day().month(.wide).year())
    }

    static func shortDate(_ date: Date, calendar: Calendar = .current, locale: Locale = Strings.locale) -> String {
        date.formatted(style(locale: locale, calendar: calendar).day().month(.abbreviated).year())
    }

    /// Day separator text: Today, Yesterday, a weekday within the last week, or the full date.
    static func dayTitle(_ day: Date, now: Date, calendar: Calendar = .current, locale: Locale = Strings.locale) -> String {
        switch daysAgo(day, now: now, calendar: calendar) {
        case 0: Strings.Time.today
        case 1: Strings.Time.yesterday
        case 2...6: day.formatted(style(locale: locale, calendar: calendar).weekday(.wide))
        default: longDate(day, calendar: calendar, locale: locale)
        }
    }

    /// Compact date for chat rows: a time today, then Yesterday, a weekday, or a date.
    static func listDate(_ date: Date, now: Date, calendar: Calendar = .current, locale: Locale = Strings.locale) -> String {
        switch daysAgo(date, now: now, calendar: calendar) {
        case 0: time(date, calendar: calendar, locale: locale)
        case 1: Strings.Time.yesterday
        case 2...6: date.formatted(style(locale: locale, calendar: calendar).weekday(.abbreviated))
        default: shortDate(date, calendar: calendar, locale: locale)
        }
    }

    static func lastBackup(_ date: Date?, now: Date, calendar: Calendar = .current, locale: Locale = Strings.locale) -> String {
        guard let date else { return Strings.Backup.never }
        let days = daysAgo(date, now: now, calendar: calendar)
        switch days {
        case ...0: return Strings.Backup.backedUp(Strings.Time.todayInSentence)
        case 1: return Strings.Backup.backedUp(Strings.Time.yesterdayInSentence)
        case 2...30: return Strings.Backup.backedUp(Strings.Time.daysAgo(days))
        default: return Strings.Backup.backedUp(shortDate(date, calendar: calendar, locale: locale))
        }
    }

    static func summary(of result: MergeResult) -> String {
        Strings.Backup.summary(added: result.added, updated: result.updated, kept: result.keptAfterDeletion)
    }

    private static func daysAgo(_ date: Date, now: Date, calendar: Calendar) -> Int {
        let from = calendar.startOfDay(for: date)
        return calendar.dateComponents([.day], from: from, to: calendar.startOfDay(for: now)).day ?? 0
    }

    private static func style(locale: Locale, calendar: Calendar) -> Date.FormatStyle {
        Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
    }
}
