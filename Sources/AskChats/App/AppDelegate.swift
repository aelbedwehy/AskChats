import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let launch = Launch(options: UpdateTest.options(LaunchOptions(arguments: CommandLine.arguments)))
    private var notification: ReminderNotification?
    private var agentLink: AgentLink?
    private var autoSync: AutoSync?

    func applicationDidFinishLaunching(_ aNotification: Notification) {
        applyAppearance()
        // Run outside an app bundle there is no menu bar identity; this makes the window usable.
        if Bundle.main.bundleIdentifier == nil { NSApp.setActivationPolicy(.regular) }
        registerReminder()
        // Before the guard: an app that cannot open its archive must still be able to get a fix.
        launch.updater.start()
        guard let model = launch.model else { return }
        Task {
            await model.start()
            await DemoScreens.show(launch.options, in: model, router: launch.router)
            connect(model)
        }
    }

    func applicationWillTerminate(_ aNotification: Notification) { agentLink?.stop() }

    private func connect(_ model: AppModel) {
        guard let url = model.environment.link else { return }
        let link = AgentLink(model: model, version: launch.updater.version) { [launch] in launch.router.openMain() }
        // Another copy of the app is already answering and syncing, so this one only shows the archive.
        guard link.start(at: url) else { return }
        agentLink = link
        // Only the copy that answers points Firefox at its own helper.
        model.environment.machine.refreshFirefoxHelper()
        let sync = AutoSync(model: model)
        sync.start()
        autoSync = sync
    }

    /// The menu bar item and the reminder keep working with the window closed.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    private func applyAppearance() {
        guard let appearance = launch.options.appearance else { return }
        NSApp.appearance = NSAppearance(named: appearance == .dark ? .darkAqua : .aqua)
    }

    private func registerReminder() {
        // Notifications need a bundle, and demo mode sends none.
        guard !launch.options.isDemo, Bundle.main.bundleIdentifier != nil else { return }
        let handler = ReminderNotification { [launch] in
            launch.router.openMain()
            Task { await launch.model?.askAboutMostOverdue() }
        }
        handler.register()
        notification = handler
        launch.reminder.startWatching()
    }
}
