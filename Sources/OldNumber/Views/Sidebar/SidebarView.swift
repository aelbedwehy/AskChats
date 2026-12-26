import OldNumberCore
import SwiftUI

struct SidebarView: View {
    let model: AppModel
    @State private var renaming: AccountID?
    @State private var newLabel = ""

    var body: some View {
        // Read here, not inside the binding, so the list redraws when the selection changes elsewhere.
        let current = model.sidebarSelection
        let selection = Binding(get: { current }, set: { item in Task { await model.select(item) } })
        return List(selection: selection) {
            Section(Strings.Sidebar.numbers) {
                if model.accounts.isEmpty {
                    hint(Strings.Sidebar.noNumbers)
                }
                ForEach(model.accounts) { account in
                    AccountRow(account: account)
                        .tag(SidebarItem.account(account.id))
                        .contextMenu { accountMenu(account) }
                }
            }
            Section(Strings.Sidebar.thisMac) {
                if model.sources.isEmpty {
                    hint(model.hasScanned ? Strings.Sidebar.noneFound : Strings.Sidebar.looking)
                }
                ForEach(model.sources) { source in
                    SourceRow(source: source).tag(SidebarItem.source(source.id))
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if model.environment.isDemo { DemoBadge().padding(Theme.Spacing.m) }
        }
        .alert(Strings.Sidebar.renameTitle, isPresented: isRenaming) {
            TextField(Strings.Sidebar.renamePlaceholder, text: $newLabel)
            Button(Strings.Sidebar.save) { saveName() }
            Button(Strings.App.cancel, role: .cancel) {}
        }
    }

    private var isRenaming: Binding<Bool> {
        Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })
    }

    private func hint(_ text: String) -> some View {
        Text(text).font(.callout).foregroundStyle(.secondary).selectionDisabled()
    }

    @ViewBuilder private func accountMenu(_ account: AccountSummary) -> some View {
        Button(Strings.Sidebar.rename) {
            newLabel = account.label ?? ""
            renaming = account.id
        }
        Button(Strings.Menu.backUpNow) {
            Task { await model.askToBackUp(account.id) }
        }
    }

    private func saveName() {
        guard let account = renaming else { return }
        let label = newLabel
        Task { await model.rename(account, to: label) }
    }
}

struct AccountRow: View {
    let account: AccountSummary

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
            Text(account.label ?? PhoneFormat.isolated(account.id))
                .font(.body.weight(.medium))
                .lineLimit(1)
            if account.label != nil {
                Text(PhoneFormat.isolated(account.id)).font(.caption).monospacedDigit()
            }
            Text(Formatting.lastBackup(account.lastBackupAt, now: .now))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, Theme.Spacing.xxs)
        .accessibilityElement(children: .combine)
    }
}

struct SourceRow: View {
    let source: DetectedSource

    var body: some View {
        let info = ReadinessInfo(source.readiness, appName: source.appName)
        Label {
            VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                Text(title).lineLimit(1)
                Text(info.isReady ? number : info.title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        } icon: {
            Image(systemName: source.kind == .whatsAppMacApp ? "macwindow" : "globe")
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(info.title)
    }

    private var title: String {
        source.profileName.map { "\(source.appName) · \($0)" } ?? source.appName
    }

    private var number: String {
        source.account.map(PhoneFormat.isolated) ?? Strings.Sidebar.unknownNumber
    }
}

struct DemoBadge: View {
    var body: some View {
        Label(Strings.App.demoBadge, systemImage: "theatermasks")
            .font(.callout.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, Theme.Spacing.m)
            .padding(.vertical, Theme.Spacing.xs)
            .background(Theme.Colors.demoBadge, in: Capsule())
            .help(Strings.App.demoHelp)
            .accessibilityHint(Strings.App.demoHelp)
    }
}
