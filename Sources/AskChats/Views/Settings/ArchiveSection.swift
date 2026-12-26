import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct ArchiveSection: View {
    let model: AppModel
    let router: WindowRouter
    @State private var status: String?
    @State private var isWorking = false

    private var folder: URL? { model.environment.archiveFolder }

    var body: some View {
        Section(Strings.Settings.archiveSection) {
            LabeledContent(Strings.Settings.location) {
                Text(folder.map { ($0.path(percentEncoded: false) as NSString).abbreviatingWithTildeInPath }
                    ?? Strings.Settings.demoLocation)
                    .textSelection(.enabled)
                    .lineLimit(2)
                    .truncationMode(.middle)
            }
            HStack {
                Button(Strings.Settings.showInFinder) { showInFinder() }
                    .disabled(folder == nil)
                Spacer()
                Button(Strings.Settings.export) { chooseExport() }
                Button(Strings.Settings.importAction) { chooseImport() }
            }
            .disabled(isWorking)
            LabeledContent {
                Button(Strings.Import.settings) {
                    // The chats are checked and imported in the main window.
                    router.openMain()
                    model.importFromPhone()
                }
            } label: {
                Text(Strings.Import.title)
                Text(Strings.Import.settingsHelp)
            }
            if let status {
                Text(status).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
            }
        }
    }

    private func showInFinder() {
        guard let folder else { return }
        NSWorkspace.shared.activateFileViewerSelecting([folder])
    }

    private func chooseExport() {
        guard !model.environment.isDemo else { return status = Strings.Settings.demoTransfer }
        let panel = NSSavePanel()
        panel.title = Strings.Settings.exportTitle
        panel.nameFieldStringValue = Strings.Settings.exportName
        guard panel.runModal() == .OK, let url = panel.url else { return }
        run(model.environment.exportArchive, url: url, success: Strings.Settings.exported)
    }

    private func chooseImport() {
        guard !model.environment.isDemo else { return status = Strings.Settings.demoTransfer }
        let panel = NSOpenPanel()
        panel.title = Strings.Settings.importTitle
        // A .askchats archive is a folder, shown as one file once macOS knows the app.
        panel.canChooseDirectories = true
        panel.allowedContentTypes = [UTType(filenameExtension: "askchats") ?? .data]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        run(model.environment.importArchive, url: url, success: Strings.Settings.imported)
    }

    private func run(_ transfer: @escaping AppEnvironment.Transfer, url: URL, success: String) {
        isWorking = true
        status = Strings.Settings.working
        Task {
            do {
                try await transfer(url)
                status = success
                await model.reload()
            } catch {
                status = error.localizedDescription
            }
            isWorking = false
        }
    }
}
