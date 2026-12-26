import AskChatsCore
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
        if let activity = model.sync.activity {
            Text("\(model.name(activity.account)): \(Strings.Sync.step(activity.step))")
            Divider()
        }
        if !model.sync.questions.isEmpty {
            Button(Strings.Menu.questions) { openMain() }
            Divider()
        }
        ForEach(model.numbers, id: \.self) { account in
            Section(title(account)) {
                Text(model.state(of: account).text)
                Button(Strings.Menu.syncNow) {
                    // A number on "ask" is confirmed in the window, and a missing step is shown there.
                    if model.mode(account) != .automatic || model.placeNeedingSetup(account) != nil { openMain() }
                    Task { await model.syncNow(account) }
                }
                .disabled(model.mode(account) == .never)
            }
        }
        if model.numbers.isEmpty {
            Text(Strings.Sidebar.noNumbers)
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
        openWindow(id: AskChatsApp.mainWindowID)
        NSApp.activate()
    }
}

/// Always alive, so it can open the window when the reminder is clicked with no window on screen.
struct MenuBarLabel: View {
    let router: WindowRouter
    let model: AppModel?
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Image(systemName: model?.sync.activity == nil ? "archivebox" : "arrow.triangle.2.circlepath")
            .accessibilityLabel(Strings.Menu.label)
            .onAppear {
                router.openMain = {
                    openWindow(id: AskChatsApp.mainWindowID)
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
