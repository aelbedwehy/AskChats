import AppKit
import AskChatsCore
import SwiftUI
import UniformTypeIdentifiers

/// Everything that can be done with a number: the context menu and the header's More menu.
struct NumberMenu: View {
    let model: AppModel
    let account: AccountID

    private var hasMessages: Bool { (model.summary(account)?.messageCount ?? 0) > 0 }

    var body: some View {
        Button(Strings.Number.syncNow) {
            Task { await model.syncNow(account) }
        }
        .disabled(model.mode(account) == .never)
        ModePicker(model: model, account: account)
        Divider()
        Button(Strings.Sidebar.rename) { model.renaming = account }
        Button(Strings.Number.export) { export() }
            .disabled(!hasMessages)
        Button(Strings.Number.delete, role: .destructive) { model.startDeleting(account) }
            .disabled(!hasMessages)
    }

    private func export() {
        // The demo writes nothing, so it asks for no place to write to.
        guard let url = model.environment.isDemo ? URL(fileURLWithPath: "/demo") : chosenDestination() else { return }
        Task { await model.export(account, to: url) }
    }

    private func chosenDestination() -> URL? {
        let panel = NSSavePanel()
        panel.title = Strings.Number.exportTitle
        panel.nameFieldStringValue = Strings.Number.exportName(model.summary(account)?.label ?? account.rawValue)
        return panel.runModal() == .OK ? panel.url : nil
    }
}

struct ModePicker: View {
    let model: AppModel
    let account: AccountID

    var body: some View {
        let mode = model.mode(account)
        Picker(Strings.Mode.label, selection: Binding(
            get: { mode },
            set: { new in Task { await model.choose(new, for: account) } }
        )) {
            ForEach([SyncMode.automatic, .ask, .never], id: \.self) { choice in
                Text(choice.title).tag(choice)
            }
        }
        .help(mode.help)
    }
}

/// Renaming, and the one sentence before a number becomes automatic. Shared by the sidebar and the header.
private struct NumberDialogs: ViewModifier {
    let model: AppModel
    @State private var newLabel = ""

    func body(content: Content) -> some View {
        content
            .onChange(of: model.renaming) { _, account in
                if let account { newLabel = model.summary(account)?.label ?? "" }
            }
            .alert(Strings.Sidebar.renameTitle, isPresented: isRenaming, presenting: model.renaming) { account in
                TextField(Strings.Sidebar.renamePlaceholder, text: $newLabel)
                Button(Strings.Sidebar.save) {
                    let label = newLabel
                    Task { await model.rename(account, to: label) }
                }
                Button(Strings.App.cancel, role: .cancel) {}
            }
            .alert(
                Strings.Mode.confirmTitle(model.confirmingAutomatic.map(model.name) ?? ""),
                isPresented: isConfirming, presenting: model.confirmingAutomatic
            ) { account in
                Button(Strings.Mode.confirm) { Task { await model.confirmAutomatic(account) } }
                Button(Strings.App.cancel, role: .cancel) {}
            } message: { _ in
                Text(Strings.Mode.automaticHelp)
            }
    }

    private var isRenaming: Binding<Bool> {
        Binding(get: { model.renaming != nil }, set: { if !$0 { model.renaming = nil } })
    }

    private var isConfirming: Binding<Bool> {
        Binding(get: { model.confirmingAutomatic != nil }, set: { if !$0 { model.confirmingAutomatic = nil } })
    }
}

extension View {
    func numberDialogs(_ model: AppModel) -> some View { modifier(NumberDialogs(model: model)) }
}
