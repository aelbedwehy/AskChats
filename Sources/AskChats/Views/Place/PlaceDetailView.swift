import AskChatsCore
import SwiftUI

/// One browser profile or app: what is in it and the one next step.
struct PlaceDetailView: View {
    let model: AppModel
    let place: Place

    var body: some View {
        Form {
            Section {
                LabeledContent(Strings.Setup.app, value: place.source.appName)
                if let profile = place.source.profileName {
                    LabeledContent(Strings.Setup.profile, value: profile)
                }
                LabeledContent(Strings.Setup.number, value: number)
                if let account = place.account {
                    LabeledContent(Strings.Setup.lastSync, value: lastSync(account))
                }
            }
            Section(Strings.Setup.nextStep) {
                PlaceStepView(model: model, place: place)
            }
        }
        .formStyle(.grouped)
        .navigationTitle(place.source.appName)
        .task(id: place.id) { await watch() }
        .onChange(of: place.id) { model.places.problem = nil }
    }

    private var number: String {
        if let account = place.account { return PhoneFormat.isolated(account) }
        return place.hasWhatsApp ? Strings.Setup.noNumberYet : Strings.Setup.noWhatsAppHere
    }

    private func lastSync(_ account: AccountID) -> String {
        Formatting.lastSync(model.summary(account)?.lastBackupAt, now: .now)
    }

    /// "Connected" shows by itself once the add-on calls in.
    private func watch() async {
        guard place.kind == .firefox else { return }
        while !Task.isCancelled {
            await model.places.refreshFirefox()
            try? await Task.sleep(for: .seconds(2))
        }
    }
}
