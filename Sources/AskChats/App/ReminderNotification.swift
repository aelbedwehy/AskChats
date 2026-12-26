import Foundation
import UserNotifications

/// The local notification. Both tapping it and its button only open the confirmation.
@MainActor
final class ReminderNotification: NSObject, UNUserNotificationCenterDelegate {
    private static let category = "backup.reminder"
    private static let action = "backup.confirm"
    private let onOpen: @MainActor () -> Void

    init(onOpen: @escaping @MainActor () -> Void) {
        self.onOpen = onOpen
    }

    /// Registers handling without asking for permission.
    func register() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        let open = UNNotificationAction(
            identifier: Self.action, title: Strings.Notification.action, options: [.foreground])
        center.setNotificationCategories([
            UNNotificationCategory(identifier: Self.category, actions: [open], intentIdentifiers: []),
        ])
    }

    static func post() {
        let content = UNMutableNotificationContent()
        content.title = Strings.Notification.title
        content.body = Strings.Notification.body
        content.categoryIdentifier = category
        content.sound = .default
        let request = UNNotificationRequest(identifier: category, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let identifier = response.actionIdentifier
        if identifier != UNNotificationDismissActionIdentifier {
            Task { @MainActor in self.onOpen() }
        }
        completionHandler()
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }
}
