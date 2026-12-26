import Foundation
import AskChatsCore

/// All wiring between the interface and the rest of the app.
struct AppEnvironment: Sendable {
    typealias Transfer = @Sendable (URL) async throws -> Void
    typealias NumberExport = @Sendable (AccountID, URL) async throws -> Void

    var isDemo: Bool
    var archive: any ArchiveReading
    var scanner: any SourceScanner
    var runner: any SyncRunning
    var machine: Machine
    var importer: any PhoneImporting
    var agents: [any AgentConnecting]
    var preferences: Preferences
    /// `nil` when the archive lives in memory.
    var archiveFolder: URL?
    /// Where the tool, agents and Firefox reach the app. `nil` in the demo.
    var link: URL?
    /// Erases deleted chats whose 30 days are over.
    var upkeep: @Sendable () async -> Void = {}
    var exportArchive: Transfer
    var importArchive: Transfer
    /// One number on its own, in the same form as the whole archive.
    var exportNumber: NumberExport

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
        let preferences = Preferences.live()
        let runner = SyncRunner(
            store: store, media: MediaFolder(root: media), settings: { preferences.syncSettings },
            freshener: Freshener(opener: opener),
            makeReader: { try SourceReaderFactory.reader(for: $0, firefox: bridge) })

        var discovery = ScanEnvironment.live()
        discovery.safariNumbers = { SafariScanner.numbers(lastReadFromSafariIn: store) }

        return AppEnvironment(
            isDemo: false, archive: store, scanner: CombinedScanner(environment: discovery),
            runner: runner, machine: .live(),
            importer: LivePhoneImporter(store: store, media: MediaFolder(root: media)),
            agents: AgentConnectAdapter.agents(), preferences: preferences,
            archiveFolder: folders.root, link: folders.link,
            // A failure here changes nothing the user sees; the next check tries again.
            upkeep: { try? store.eraseExpiredRemovals(media: MediaFolder(root: media)) },
            exportArchive: exportArchive, importArchive: importArchive,
            exportNumber: { account, url in
                try ArchiveExporter.exportArchive(store: store, accounts: [account], to: url, mediaRoot: media)
            }
        )
    }

    static func demo(_ scenario: DemoScenario = .standard) -> AppEnvironment {
        let archive = DemoArchive(isEmpty: [.emptyArchive, .noWhatsApp, .firstRun].contains(scenario))
        let mac = DemoMac(findsNothing: scenario == .noWhatsApp)
        let preferences = Preferences.memory()
        if scenario != .firstRun { preferences.setFlag(.firstRunDone) }
        return AppEnvironment(
            isDemo: true, archive: archive,
            scanner: DemoScanner(mac: mac),
            runner: DemoBackupRunner(archive: archive, holdAt: scenario == .syncing ? DemoBackupRunner.heldStep : nil),
            machine: mac.machine, importer: DemoImporter(), agents: DemoAgent.all(), preferences: preferences,
            archiveFolder: nil, exportArchive: { _ in }, importArchive: { _ in }, exportNumber: { _, _ in }
        )
    }
}
