import OldNumberCore
import SwiftUI

struct SourceDetailView: View {
    let model: AppModel
    let source: DetectedSource

    private var info: ReadinessInfo { ReadinessInfo(source.readiness, appName: source.appName) }

    var body: some View {
        Form {
            Section {
                LabeledContent(Strings.Source.app, value: source.appName)
                LabeledContent(Strings.Source.profile, value: source.profileName ?? Strings.Source.noProfile)
                LabeledContent(Strings.Source.number, value: number)
                LabeledContent(Strings.Source.lastBackup, value: lastBackup)
            }
            Section(Strings.Source.status) {
                Label(info.title, systemImage: info.symbol)
                    .font(.headline)
                    .foregroundStyle(info.isReady ? Theme.Colors.accent : Theme.Colors.deletedMark)
                Text(info.instructions)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Section {
                buttons
            }
        }
        .formStyle(.grouped)
        .navigationTitle(source.appName)
        .navigationSubtitle(Strings.Source.title)
    }

    private var buttons: some View {
        HStack {
            Button(Strings.Source.checkAgain) {
                Task { await model.rescan() }
            }
            .disabled(model.isScanning)
            if canAskPermission {
                Button(Strings.Source.allowAccess) {
                    Task {
                        _ = await AutomationPermission.request(bundleID: source.bundleID)
                        await model.rescan()
                    }
                }
            }
            Spacer()
            Button(Strings.Source.backUp) { model.ask(source) }
                .buttonStyle(.borderedProminent)
                .disabled(!info.isReady || source.account == nil)
        }
    }

    /// macOS shows its own question; the user answers it there.
    private var canAskPermission: Bool {
        guard case .needsPermission = source.readiness, !model.environment.isDemo else { return false }
        return source.kind == .chromiumBrowser || source.kind == .safari
    }

    private var number: String {
        source.account.map(PhoneFormat.isolated) ?? Strings.Sidebar.unknownNumber
    }

    private var lastBackup: String {
        let date = source.account.flatMap { model.summary($0)?.lastBackupAt }
        return Formatting.lastBackup(date, now: .now)
    }
}
