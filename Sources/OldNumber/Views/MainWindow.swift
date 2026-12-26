import OldNumberCore
import SwiftUI

struct MainWindow: View {
    let model: AppModel

    var body: some View {
        NavigationSplitView {
            SidebarView(model: model)
                .navigationSplitViewColumnWidth(min: 200, ideal: 250, max: 320)
        } content: {
            ChatListColumn(model: model)
                .navigationSplitViewColumnWidth(min: 260, ideal: 310, max: 420)
        } detail: {
            detail.navigationSplitViewColumnWidth(min: 380, ideal: 640)
        }
        .searchable(
            text: Bindable(model.search).query, isPresented: Bindable(model.search).isPresented,
            prompt: Strings.Search.prompt)
        .toolbar { toolbar }
        .sheet(item: Bindable(model.backup).request) { request in
            BackupSheet(model: model, request: request)
        }
        .alert(Strings.App.errorTitle, isPresented: hasError) {
            Button(Strings.App.ok) { model.errorMessage = nil }
        } message: {
            Text(model.errorMessage ?? "")
        }
        .frame(minWidth: Theme.Size.mainWindowMinimum.width, minHeight: Theme.Size.mainWindowMinimum.height)
    }

    @ViewBuilder private var detail: some View {
        if let source = model.selectedSource {
            SourceDetailView(model: model, source: source)
        } else if let conversation = model.conversation {
            ConversationView(model: conversation).id(ObjectIdentifier(conversation))
        } else {
            ContentUnavailableView(
                Strings.Empty.chooseChatTitle, systemImage: "bubble.left.and.bubble.right",
                description: Text(Strings.Empty.chooseChatHelp))
        }
    }

    private var hasError: Binding<Bool> {
        Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Button {
                Task { await model.rescan() }
            } label: {
                Label(Strings.App.refresh, systemImage: "arrow.clockwise")
            }
            .help(Strings.App.refreshHelp)
            .disabled(model.isScanning)

            Button {
                if let account = model.currentAccount {
                    Task { await model.askToBackUp(account) }
                } else if let source = model.selectedSource {
                    model.ask(source)
                }
            } label: {
                Label(Strings.App.backUp, systemImage: "square.and.arrow.down")
            }
            .help(Strings.App.backUpHelp)
            .disabled(model.currentAccount == nil && model.selectedSource?.account == nil)
        }
    }
}
