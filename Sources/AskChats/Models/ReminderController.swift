import AppKit
import Observation
import UserNotifications

/// Keeps the reminder settings and shows the notification when one is due. It never starts a backup.
@MainActor @Observable
final class ReminderController {
    private enum Key {
        static let enabled = "reminder.enabled"
        static let schedule = "reminder.schedule"
        static let state = "reminder.state"
    }

    private(set) var isEnabled = false
    private(set) var schedule = ReminderSchedule.standard
    private(set) var isDenied = false
    let isDemo: Bool

    private let defaults: UserDefaults
    private var state = ReminderState(since: .now)
    private var timer: Timer?

    init(isDemo: Bool, defaults: UserDefaults = .standard) {
        self.isDemo = isDemo
        self.defaults = defaults
        guard !isDemo else { return }
        isEnabled = defaults.bool(forKey: Key.enabled)
        schedule = decode(ReminderSchedule.self, Key.schedule) ?? .standard
        state = decode(ReminderState.self, Key.state) ?? state
    }

    /// Checks now, every minute, and after sleep, clock changes and time zone changes.
    func startWatching() {
        guard !isDemo, timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.check() }
        }
        observe(NSWorkspace.didWakeNotification, in: NSWorkspace.shared.notificationCenter)
        observe(.NSSystemClockDidChange, in: .default)
        observe(.NSSystemTimeZoneDidChange, in: .default)
        check()
    }

    /// Permission is asked here and nowhere else.
    func setEnabled(_ enabled: Bool) async {
        isEnabled = enabled
        guard !isDemo else { return }
        defaults.set(enabled, forKey: Key.enabled)
        guard enabled else { return }
        restart()
        let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]))
        isDenied = granted != true
    }

    func setSchedule(_ new: ReminderSchedule) {
        guard new != schedule else { return }
        schedule = new
        guard !isDemo else { return }
        encode(new, Key.schedule)
        restart()
    }

    func check(now: Date = .now) {
        guard isEnabled, !isDemo else { return }
        NSTimeZone.resetSystemTimeZone()
        let repaired = ReminderSchedule.repaired(state, now: now)
        if repaired != state { save(repaired) }
        guard let due = schedule.pendingDue(now: now, state: state, calendar: .current) else { return }
        save(ReminderState(since: state.since, lastHandledDue: due))
        ReminderNotification.post()
    }

    /// A new time only counts from now, so turning it on does not fire for last week.
    private func restart() {
        save(ReminderState(since: .now))
    }

    private func observe(_ name: Notification.Name, in center: NotificationCenter) {
        center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.check() }
        }
    }

    private func save(_ new: ReminderState) {
        state = new
        encode(new, Key.state)
    }

    private func decode<T: Decodable>(_ type: T.Type, _ key: String) -> T? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(type, from: $0) }
    }

    private func encode(_ value: some Encodable, _ key: String) {
        // These two small value types always encode; a failure would only lose the last change.
        defaults.set(try? JSONEncoder().encode(value), forKey: key)
    }
}
