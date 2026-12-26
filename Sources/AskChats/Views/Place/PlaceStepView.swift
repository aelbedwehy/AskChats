import AskChatsCore
import SwiftUI

/// What one place needs next: a short explanation and exactly one button.
struct PlaceStepView: View {
    let model: AppModel
    let place: Place

    private var places: PlacesModel { model.places }
    private var browser: String { place.source.appName }
    private var info: ReadinessInfo { ReadinessInfo(place.source.readiness, appName: browser) }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            step
            if let problem = places.problem, problem.bundleID == place.source.bundleID {
                note(problem.message).foregroundStyle(Theme.Colors.deletedMark)
            }
        }
    }

    @ViewBuilder private var step: some View {
        switch places.nextStep(for: place) {
        case .sync(let account):
            sync(account)
        case .setUpChromium:
            note(Strings.Setup.chromiumHelp(browser))
            if places.restarting == place.source.bundleID {
                waiting(Strings.Setup.restarting(browser))
            } else {
                button(Strings.Setup.setUp(browser)) { await places.setUpChromium(place.source.bundleID) }
                    .disabled(places.restarting != nil)
            }
        case .setUpFirefox:
            firefox
        case .openWhatsApp:
            note(Strings.Setup.linkHint)
            button(Strings.Setup.openWhatsApp) { await places.openWhatsApp(place) }
        case .openFullDiskAccess:
            note(info.instructions)
            note(Strings.Setup.fullDiskHelp)
            button(Strings.Setup.openFullDisk) { await places.openFullDiskAccess() }
        case .allowControl:
            note(info.instructions)
            button(Strings.Setup.allowAccess) { await places.allowControl(place) }
        case .checkAgain:
            note(info.instructions)
            button(Strings.Setup.checkAgain) { await model.rescan() }
        }
    }

    @ViewBuilder private func sync(_ account: AccountID) -> some View {
        if place.kind == .firefox, places.firefox.connected {
            Label(Strings.Setup.firefoxConnected, systemImage: "checkmark.circle.fill")
                .foregroundStyle(Theme.Colors.accent)
        }
        if model.mode(account) == .never {
            note(Strings.Mode.neverHelp)
        } else {
            note(info.instructions)
            button(Strings.Number.syncNow) { await model.syncNow(account) }
        }
    }

    @ViewBuilder private var firefox: some View {
        note(Strings.Setup.firefoxHelp)
        switch places.firefoxStage {
        case .opening:
            waiting(Strings.Setup.firefoxOpening)
        case .waiting:
            waiting(Strings.Setup.firefoxWaiting)
        case .noAddOn:
            note(Strings.Setup.firefoxNoAddOn).foregroundStyle(Theme.Colors.deletedMark)
        case .timedOut:
            note(Strings.Setup.firefoxTimedOut).foregroundStyle(Theme.Colors.deletedMark)
            setUpFirefox
        case .failed(let message):
            note(message).foregroundStyle(Theme.Colors.deletedMark)
            setUpFirefox
        case .idle:
            setUpFirefox
        }
    }

    private var setUpFirefox: some View {
        button(Strings.Setup.firefox) { places.setUpFirefox(profileID: place.source.profileID) }
    }

    private func note(_ text: String) -> some View {
        Text(text).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
    }

    private func waiting(_ text: String) -> some View {
        HStack(spacing: Theme.Spacing.s) {
            ProgressView().controlSize(.small)
            note(text)
        }
        .accessibilityElement(children: .combine)
    }

    private func button(_ title: String, action: @escaping () async -> Void) -> some View {
        Button(title) { Task { await action() } }
            .buttonStyle(.borderedProminent)
    }
}
