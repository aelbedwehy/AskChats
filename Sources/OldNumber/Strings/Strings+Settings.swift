extension Strings {
    enum Settings {
        static let general = "General"
        static let openAtLogin = "Open OldNumber at login"
        static let loginNeedsApproval = "Allow OldNumber under System Settings > General > Login Items."
        static let demoLogin = "Off in demo mode."
        static let reminderSection = "Weekly reminder"
        static let reminder = "Remind me to back up"
        static let day = "Day"
        static let time = "Time"
        static let reminderHelp = "A reminder only asks. It never starts a backup. OldNumber must be running."
        static let notificationsDenied = "Notifications are off. Allow OldNumber under System Settings > Notifications."
        static let demoReminder = "Demo mode sends no notifications."
        static let archiveSection = "Archive"
        static let location = "Stored in"
        static let demoLocation = "Memory only (demo)"
        static let showInFinder = "Show in Finder"
        static let export = "Export…"
        static let exportTitle = "Export the archive"
        static let exportName = "OldNumber archive.oldnumber"
        static let importAction = "Import…"
        static let importTitle = "Import an archive"
        static let exported = "Exported."
        static let imported = "Imported."
        static let working = "Working…"
        static let demoTransfer = "Demo mode: no file was read or written."
    }

    enum Menu {
        static let backUpNow = "Back up now…"
        static let open = "Open OldNumber"
        static let settings = "Settings…"
        static let quit = "Quit OldNumber"
        static let label = "OldNumber backups"
    }

    enum Notification {
        static let title = "Time to back up WhatsApp"
        static let body = "Nothing is read until you confirm the number."
        static let action = "Back up now…"
    }
}
