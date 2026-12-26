import SwiftUI

enum SettingsTab: Hashable { case general, sync, agents, archive, updates, browsers }

struct SettingsView: View {
    let model: AppModel
    let reminder: ReminderController
    let loginItem: LoginItem
    let updater: Updater
    let router: WindowRouter

    var body: some View {
        TabView(selection: Bindable(model).settingsTab) {
            tab(.general, Strings.Settings.general, "gearshape") {
                general
                ReminderSection(reminder: reminder)
            }
            tab(.sync, Strings.Files.tab, "arrow.triangle.2.circlepath") {
                FilesSection(preferences: model.environment.preferences)
            }
            tab(.agents, Strings.Agents.tab, "sparkles") {
                AgentsSections(model: model)
            }
            tab(.archive, Strings.Settings.archiveSection, "archivebox", scrolls: model.removals.count > 3) {
                ArchiveSection(model: model, router: router)
                DeletionsSection(model: model)
            }
            tab(.browsers, Strings.Browsers.tab, "globe") {
                BrowsersSections(model: model)
            }
            tab(.updates, Strings.Update.section, "arrow.down.circle") {
                UpdateSection(updater: updater)
            }
        }
        .frame(width: Theme.Size.settingsWidth)
        .onAppear { loginItem.refresh() }
    }

    private func tab(
        _ tag: SettingsTab, _ title: String, _ symbol: String, scrolls: Bool = false,
        @ViewBuilder content: () -> some View
    ) -> some View {
        Form(content: content)
            .formStyle(.grouped)
            .frame(width: Theme.Size.settingsWidth)
            .frame(height: scrolls ? Theme.Size.settingsScrollHeight : nil)
            .fixedSize(horizontal: false, vertical: !scrolls)
            .tabItem { Label(title, systemImage: symbol) }
            .tag(tag)
    }

    private var general: some View {
        Section(Strings.Settings.general) {
            Toggle(
                Strings.Settings.openAtLogin,
                isOn: Binding(get: { loginItem.isEnabled }, set: { loginItem.setEnabled($0) })
            )
            .disabled(loginItem.isDemo)
            if loginItem.isDemo {
                note(Strings.Settings.demoLogin)
            } else if loginItem.needsApproval {
                note(Strings.Settings.loginNeedsApproval)
            }
            if let error = loginItem.errorMessage {
                note(error)
            }
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.callout).foregroundStyle(.secondary)
    }
}
