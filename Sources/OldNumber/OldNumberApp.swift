import OldNumberCore
import SwiftUI

@main
struct OldNumberApp: App {
    static let mainWindowID = "main"
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    init() {
        // Otherwise AppKit takes argument values such as `confirm` for files to open and shows no window.
        UserDefaults.standard.register(defaults: ["NSTreatUnknownArgumentsAsOpen": "NO"])
    }

    var body: some Scene {
        Window(Strings.App.name, id: Self.mainWindowID) {
            RootView(launch: delegate.launch) { model in MainWindow(model: model) }
        }
        .defaultSize(Theme.Size.mainWindow)
        .commands { AppCommands(model: delegate.launch.model) }

        Settings {
            RootView(launch: delegate.launch) { model in
                SettingsView(model: model, reminder: delegate.launch.reminder, loginItem: delegate.launch.loginItem)
            }
        }

        MenuBarExtra {
            if let model = delegate.launch.model {
                MenuBarContent(model: model)
            } else {
                Button(Strings.Menu.quit) { NSApp.terminate(nil) }
            }
        } label: {
            MenuBarLabel(router: delegate.launch.router)
        }
        .menuBarExtraStyle(.menu)
    }
}

/// Shows the content, or why the archive could not be opened.
struct RootView<Content: View>: View {
    let launch: Launch
    @ViewBuilder let content: (AppModel) -> Content

    var body: some View {
        if let model = launch.model {
            content(model).tint(Theme.Colors.accent)
        } else {
            ContentUnavailableView(
                Strings.App.openFailedTitle, systemImage: "exclamationmark.triangle",
                description: Text(launch.failure ?? ""))
                .frame(minWidth: 480, minHeight: 320)
        }
    }
}

struct AppCommands: Commands {
    let model: AppModel?

    var body: some Commands {
        CommandGroup(after: .textEditing) {
            Button(Strings.Search.prompt) { model?.search.isPresented = true }
                .keyboardShortcut("f")
        }
        CommandGroup(after: .toolbar) {
            Button(Strings.App.refresh) {
                Task { await model?.rescan() }
            }
            .keyboardShortcut("r")
        }
    }
}
