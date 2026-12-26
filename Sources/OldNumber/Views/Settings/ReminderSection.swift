import SwiftUI

struct ReminderSection: View {
    let reminder: ReminderController

    var body: some View {
        Section(Strings.Settings.reminderSection) {
            Toggle(
                Strings.Settings.reminder,
                isOn: Binding(
                    get: { reminder.isEnabled },
                    set: { enabled in Task { await reminder.setEnabled(enabled) } }))
            Picker(Strings.Settings.day, selection: weekday) {
                ForEach(1...7, id: \.self) { day in
                    Text(Self.dayName(day)).tag(day)
                }
            }
            .disabled(!reminder.isEnabled)
            DatePicker(Strings.Settings.time, selection: time, displayedComponents: .hourAndMinute)
                .disabled(!reminder.isEnabled)
            note(Strings.Settings.reminderHelp)
            if reminder.isDemo { note(Strings.Settings.demoReminder) }
            if reminder.isDenied { note(Strings.Settings.notificationsDenied) }
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.callout).foregroundStyle(.secondary)
    }

    private static func dayName(_ weekday: Int) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Strings.locale
        return calendar.weekdaySymbols[weekday - 1]
    }

    private var weekday: Binding<Int> {
        Binding(
            get: { reminder.schedule.weekday },
            set: { day in
                var schedule = reminder.schedule
                schedule.weekday = day
                reminder.setSchedule(schedule)
            })
    }

    private var time: Binding<Date> {
        Binding(
            get: {
                Calendar.current.date(
                    bySettingHour: reminder.schedule.hour, minute: reminder.schedule.minute, second: 0,
                    of: .now) ?? .now
            },
            set: { date in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                var schedule = reminder.schedule
                schedule.hour = parts.hour ?? schedule.hour
                schedule.minute = parts.minute ?? schedule.minute
                reminder.setSchedule(schedule)
            })
    }
}
