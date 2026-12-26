import SwiftUI

struct UpdateSection: View {
    let updater: Updater

    var body: some View {
        Section(Strings.Update.section) {
            LabeledContent(Strings.Update.version, value: updater.version)
            if !updater.isOff {
                LabeledContent(Strings.Update.lastCheck, value: lastCheck)
                Toggle(
                    Strings.Update.automatic,
                    isOn: Binding(get: { updater.isAutomatic }, set: { updater.setAutomatic($0) }))
            }
            if let note = Strings.Update.note(updater.state) {
                Text(note).font(.callout).foregroundStyle(.secondary)
            }
            Button(Strings.Update.check) { updater.checkNow() }
                .disabled(!updater.canCheck)
        }
    }

    private var lastCheck: String {
        updater.lastCheck?.formatted(
            Date.FormatStyle(date: .abbreviated, time: .shortened).locale(Strings.locale))
            ?? Strings.Update.never
    }
}

extension View {
    /// One line under the window when this copy cannot update because of where it runs from.
    func moveToApplicationsHint(_ updater: Updater) -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) {
            if updater.state == .off(.wrongPlace) {
                Text(Strings.Update.moveToApplications)
                    .font(.callout)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(.bar)
            }
        }
    }
}
