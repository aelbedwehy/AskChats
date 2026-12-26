import AppKit
import UniformTypeIdentifiers

extension AppModel {
    /// Asks for the exported chats and shows what is in them. The demo shows invented ones.
    func importFromPhone() {
        var urls: [URL] = []
        if !environment.isDemo {
            let panel = NSOpenPanel()
            panel.message = Strings.Import.panelMessage
            panel.prompt = Strings.Import.choose
            panel.allowsMultipleSelection = true
            panel.canChooseDirectories = true
            panel.allowedContentTypes = [.zip, .plainText, .folder]
            guard panel.runModal() == .OK else { return }
            urls = panel.urls
        }
        Task { await phoneImport.open(urls) }
    }
}
