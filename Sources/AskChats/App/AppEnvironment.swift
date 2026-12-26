import Foundation
import AskChatsCore

/// All wiring between the interface and the rest of the app.
struct AppEnvironment: Sendable {
    typealias Transfer = @Sendable (URL) async throws -> Void

    var isDemo: Bool
    var archive: any ArchiveReading
    var scanner: any SourceScanner
    var runner: any SyncRunning
    /// `nil` when the archive lives in memory.
    var archiveFolder: URL?
    /// Where the tool, agents and Firefox reach the app. `nil` in the demo.
    var link: URL?
    /// Erases deleted chats whose 30 days are over.
    var upkeep: @Sendable () async -> Void = {}
    var exportArchive: Transfer
    var importArchive: Transfer

    static func live() throws -> AppEnvironment {
        let folders = try AppFolders.live()
        let store = try ArchiveStore(url: folders.database)
        let media = folders.media
        let exportArchive: Transfer = { url in
            try ArchiveExporter.exportArchive(store: store, accounts: try store.accounts().map(\.id), to: url, mediaRoot: media)
        }
        let importArchive: Transfer = { url in
            _ = try ArchiveImporter.importArchive(from: url, into: store, mediaRoot: media)
        }

        let bridge = FirefoxBridge.shared
        let opener = SourceOpener(hasOpenTab: { source in
            guard source.kind == .firefox else { return false }
            return await bridge.tabs().contains { $0.number == source.account }
        })
        let runner = SyncRunner(
            store: store, media: MediaFolder(root: media), freshener: Freshener(opener: opener),
            makeReader: { try SourceReaderFactory.reader(for: $0, firefox: bridge) })

        return AppEnvironment(
            isDemo: false, archive: store, scanner: CombinedScanner(environment: .live()),
            runner: runner,
            archiveFolder: folders.root, link: folders.link,
            // A failure here changes nothing the user sees; the next check tries again.
            upkeep: { try? store.eraseExpiredRemovals(media: MediaFolder(root: media)) },
            exportArchive: exportArchive, importArchive: importArchive
        )
    }

    static func demo(_ scenario: DemoScenario = .standard) -> AppEnvironment {
        let archive = DemoArchive(isEmpty: scenario == .emptyArchive || scenario == .noWhatsApp)
        return AppEnvironment(
            isDemo: true, archive: archive,
            scanner: DemoScanner(findsNothing: scenario == .noWhatsApp),
            runner: DemoBackupRunner(archive: archive),
            archiveFolder: nil, exportArchive: { _ in }, importArchive: { _ in }
        )
    }
}
