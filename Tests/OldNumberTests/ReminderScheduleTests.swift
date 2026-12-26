import Foundation
import Testing
@testable import OldNumber

private func calendar(_ zone: String) -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: zone)!
    return calendar
}

private func date(_ iso: String) -> Date {
    ISO8601DateFormatter().date(from: iso)!
}

private let cairo = calendar("Africa/Cairo")
private let schedule = ReminderSchedule.standard

struct ReminderScheduleTests {
    // 2026-12-31 is a Thursday. Cairo is UTC+2 in winter.
    @Test func nextDueIsThursdayAtNine() {
        let next = schedule.nextDue(after: date("2026-12-26T12:00:00+02:00"), calendar: cairo)
        #expect(next == date("2026-12-31T21:00:00+02:00"))
    }

    @Test func nextDueMovesAWeekOnceTheTimeHasPassed() {
        let next = schedule.nextDue(after: date("2026-12-31T21:00:00+02:00"), calendar: cairo)
        #expect(next == date("2027-01-07T21:00:00+02:00"))
    }

    @Test func nothingIsPendingBeforeTheFirstDueTime() {
        let state = ReminderState(since: date("2026-12-26T12:00:00+02:00"))
        let now = date("2026-12-31T20:59:00+02:00")
        #expect(schedule.pendingDue(now: now, state: state, calendar: cairo) == nil)
    }

    @Test func turningItOnDoesNotFireForLastWeek() {
        let now = date("2026-12-26T12:00:00+02:00")
        #expect(schedule.pendingDue(now: now, state: ReminderState(since: now), calendar: cairo) == nil)
    }

    @Test func aTimeMissedWhileAsleepIsStillPending() {
        let state = ReminderState(since: date("2026-12-26T12:00:00+02:00"))
        let now = date("2027-01-02T08:00:00+02:00")
        #expect(schedule.pendingDue(now: now, state: state, calendar: cairo) == date("2026-12-31T21:00:00+02:00"))
    }

    @Test func severalMissedWeeksGiveOneReminderForTheLatest() {
        let state = ReminderState(since: date("2026-12-26T12:00:00+02:00"))
        let now = date("2027-02-01T10:00:00+02:00")
        #expect(schedule.pendingDue(now: now, state: state, calendar: cairo) == date("2027-01-28T21:00:00+02:00"))
    }

    @Test func aHandledTimeIsNotShownAgain() {
        let due = date("2026-12-31T21:00:00+02:00")
        let state = ReminderState(since: date("2026-12-26T12:00:00+02:00"), lastHandledDue: due)
        let now = date("2027-01-01T09:00:00+02:00")
        #expect(schedule.pendingDue(now: now, state: state, calendar: cairo) == nil)
    }

    @Test func aLateDeliveryDoesNotSwallowTheNextWeek() {
        // Missed on Thursday, shown the following Wednesday, and the next Thursday still counts.
        let state = ReminderState(
            since: date("2026-12-26T12:00:00+02:00"), lastHandledDue: date("2026-12-31T21:00:00+02:00"))
        let now = date("2027-01-07T21:00:30+02:00")
        #expect(schedule.pendingDue(now: now, state: state, calendar: cairo) == date("2027-01-07T21:00:00+02:00"))
    }

    @Test func movingTimeZoneDoesNotRepeatTheSameWeek() {
        let state = ReminderState(
            since: date("2026-12-26T12:00:00+02:00"), lastHandledDue: date("2026-12-31T21:00:00+02:00"))
        // Flying west: 21:00 on the same Thursday arrives a second time, hours later.
        let london = calendar("Europe/London")
        let now = date("2026-12-31T21:05:00+00:00")
        #expect(schedule.pendingDue(now: now, state: state, calendar: london) == nil)
    }

    @Test func movingTimeZoneUsesTheNewWallClock() {
        let next = schedule.nextDue(after: date("2026-12-26T12:00:00Z"), calendar: calendar("Asia/Riyadh"))
        #expect(next == date("2026-12-31T21:00:00+03:00"))
    }

    @Test func aDaylightSavingChangeKeepsTheWallClockTime() {
        let next = schedule.nextDue(after: date("2027-04-23T12:00:00+02:00"), calendar: cairo)
        #expect(next.map { cairo.component(.hour, from: $0) } == 21)
    }

    @Test func aClockHourThatDoesNotExistStillFires() {
        // New York jumps from 02:00 to 03:00 on Sunday 2027-03-14.
        let newYork = calendar("America/New_York")
        let early = ReminderSchedule(weekday: 1, hour: 2, minute: 30)
        let next = early.nextDue(after: date("2027-03-13T12:00:00-05:00"), calendar: newYork)
        #expect(next.map { newYork.component(.day, from: $0) } == 14)
    }

    @Test func turningTheClockBackDoesNotRepeatAReminder() {
        let state = ReminderState(
            since: date("2026-12-26T12:00:00+02:00"), lastHandledDue: date("2026-12-31T21:00:00+02:00"))
        let now = date("2026-12-31T21:00:00+02:00").addingTimeInterval(-3_600)
        #expect(schedule.pendingDue(now: now, state: state, calendar: cairo) == nil)
    }

    @Test func aClockThatWasFarAheadDoesNotSilenceReminders() {
        let now = date("2026-12-26T12:00:00+02:00")
        let wrong = ReminderState(since: date("2031-01-01T00:00:00Z"), lastHandledDue: date("2031-01-02T00:00:00Z"))
        let repaired = ReminderSchedule.repaired(wrong, now: now)
        #expect(repaired == ReminderState(since: now))
        let later = date("2026-12-31T21:30:00+02:00")
        #expect(schedule.pendingDue(now: later, state: repaired, calendar: cairo) != nil)
    }
}

@MainActor
struct LaunchOptionsTests {
    @Test func screensApplyOnlyToDemoMode() {
        let normal = LaunchOptions(arguments: ["OldNumber", "--screen", "confirm"])
        #expect(!normal.isDemo)
        #expect(normal.screen == .main)
    }

    @Test func demoArgumentsAreRead() {
        let options = LaunchOptions(arguments: ["OldNumber", "--demo", "--screen", "search", "--appearance", "dark"])
        #expect(options.isDemo)
        #expect(options.screen == .search)
        #expect(options.appearance == .dark)
    }
}
