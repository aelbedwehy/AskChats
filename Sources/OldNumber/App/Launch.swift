import OldNumberCore

/// Everything built once at startup.
@MainActor
final class Launch {
    let options: LaunchOptions
    let model: AppModel?
    let failure: String?
    let reminder: ReminderController
    let loginItem: LoginItem
    let router = WindowRouter()

    init(options: LaunchOptions) {
        self.options = options
        reminder = ReminderController(isDemo: options.isDemo)
        loginItem = LoginItem(isDemo: options.isDemo)
        do {
            let environment = try options.isDemo ? .demo(options.demoScenario) : AppEnvironment.live()
            model = AppModel(environment: environment)
            failure = nil
        } catch {
            model = nil
            failure = error.localizedDescription
        }
    }
}
