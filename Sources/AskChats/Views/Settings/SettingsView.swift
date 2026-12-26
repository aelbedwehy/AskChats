import SwiftUI

struct SettingsView: View {
    let model: AppModel
    let reminder: ReminderController
    let loginItem: LoginItem
    let updater: Updater

    var body: some View {
        Form {
            general
            ReminderSection(reminder: reminder)
            ArchiveSection(model: model)
            UpdateSection(updater: updater)
        }
        .formStyle(.grouped)
        .frame(width: Theme.Size.settingsWidth)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { loginItem.refresh() }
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
