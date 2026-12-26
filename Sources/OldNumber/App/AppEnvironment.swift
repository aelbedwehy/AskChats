import Foundation
import OldNumberCore

/// All wiring between the interface and the rest of the app.
struct AppEnvironment: Sendable {
    typealias Transfer = @Sendable (URL) async throws -> Void

    var isDemo: Bool
    var archive: any ArchiveReading
    var scanner: any SourceScanner
    var backups: any BackupRunning
    /// `nil` when the archive lives in memory.
    var archiveFolder: URL?
    var exportArchive: Transfer
    var importArchive: Transfer

    static func live() throws -> AppEnvironment {
        let folder = URL.applicationSupportDirectory.appending(path: "OldNumber", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(
            at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]
        )
        let store = try ArchiveStore(url: folder.appending(path: "archive.sqlite"))

        let media = folder.appending(path: "media", directoryHint: .isDirectory)
        let exportArchive: Transfer = { url in
            try ArchiveExporter.exportArchive(store: store, accounts: try store.accounts().map(\.id), to: url, mediaRoot: media)
        }
        let importArchive: Transfer = { url in
            _ = try ArchiveImporter.importArchive(from: url, into: store, mediaRoot: media)
        }

        return AppEnvironment(
            isDemo: false, archive: store, scanner: CombinedScanner(environment: .live()),
            backups: EngineBackupRunner(engine: BackupEngine(store: store), makeReader: SourceReaderFactory.reader(for:)),
            archiveFolder: folder, exportArchive: exportArchive, importArchive: importArchive
        )
    }

    static func demo(_ scenario: DemoScenario = .standard) -> AppEnvironment {
        let archive = DemoArchive(isEmpty: scenario == .emptyArchive || scenario == .noWhatsApp)
        return AppEnvironment(
            isDemo: true, archive: archive,
            scanner: DemoScanner(findsNothing: scenario == .noWhatsApp),
            backups: DemoBackupRunner(archive: archive),
            archiveFolder: nil, exportArchive: { _ in }, importArchive: { _ in }
        )
    }
}
