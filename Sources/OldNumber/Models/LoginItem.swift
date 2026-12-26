import Observation
import ServiceManagement

@MainActor @Observable
final class LoginItem {
    private(set) var isEnabled = false
    private(set) var needsApproval = false
    private(set) var errorMessage: String?
    let isDemo: Bool

    init(isDemo: Bool) {
        self.isDemo = isDemo
        refresh()
    }

    func setEnabled(_ enabled: Bool) {
        guard !isDemo else { return }
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
        refresh()
    }

    func refresh() {
        guard !isDemo else { return }
        let status = SMAppService.mainApp.status
        needsApproval = status == .requiresApproval
        isEnabled = status == .enabled || needsApproval
    }
}
