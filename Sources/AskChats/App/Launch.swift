import AskChatsCore

/// Everything built once at startup.
@MainActor
final class Launch {
    let options: LaunchOptions
    let model: AppModel?
    let failure: String?
    let reminder: ReminderController
    let loginItem: LoginItem
    let router = WindowRouter()
    let updater: Updater
    /// Jobs that an update must not cut off.
    let work = WorkTracker()

    init(options: LaunchOptions) {
        self.options = options
        reminder = ReminderController(isDemo: options.isDemo)
        loginItem = LoginItem(isDemo: options.isDemo)
        do {
            var environment = try options.isDemo ? .demo(options.demoScenario) : AppEnvironment.live()
            environment.exportArchive = work.tracking(environment.exportArchive)
            environment.importArchive = work.tracking(environment.importArchive)
            model = AppModel(environment: environment, work: work)
            failure = nil
        } catch {
            model = nil
            failure = error.localizedDescription
        }
        updater = .live(isDemo: options.isDemo) { [work, model] in
            work.isBusy || model?.sync.isBusy == true
        }
    }
}
