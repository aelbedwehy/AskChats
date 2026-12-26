import OldNumberCore
import SwiftUI

struct MenuBarContent: View {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        if model.environment.isDemo {
            Text(Strings.App.demoBadge)
            Divider()
        }
        ForEach(model.knownAccounts, id: \.self) { account in
            Section(title(account)) {
                Text(Formatting.lastBackup(model.summary(account)?.lastBackupAt, now: .now))
                Button(Strings.Menu.backUpNow) {
                    openMain()
                    Task { await model.askToBackUp(account) }
                }
            }
        }
        if model.knownAccounts.isEmpty {
            Text(Strings.Sidebar.noneFound)
        }
        Divider()
        Button(Strings.Menu.open) { openMain() }
        Button(Strings.Menu.settings) {
            openSettings()
            NSApp.activate()
        }
        Divider()
        Button(Strings.Menu.quit) { NSApp.terminate(nil) }
    }

    private func title(_ account: AccountID) -> String {
        let number = PhoneFormat.isolated(account)
        return model.summary(account)?.label.map { "\($0) · \(number)" } ?? number
    }

    private func openMain() {
        openWindow(id: OldNumberApp.mainWindowID)
        NSApp.activate()
    }
}

/// Always alive, so it can open the window when the reminder is clicked with no window on screen.
struct MenuBarLabel: View {
    let router: WindowRouter
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Image(systemName: "archivebox")
            .accessibilityLabel(Strings.Menu.label)
            .onAppear {
                router.openMain = {
                    openWindow(id: OldNumberApp.mainWindowID)
                    NSApp.activate()
                }
                router.openSettings = { openSettings() }
            }
    }
}

@MainActor
final class WindowRouter {
    var openMain: () -> Void = {}
    var openSettings: () -> Void = {}
}
