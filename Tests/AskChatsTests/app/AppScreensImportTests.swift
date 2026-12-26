import AskChatsCore
import Foundation
import Testing
@testable import AskChats

/// The live importer against Core, with an invented export in a temporary folder.
@Suite struct LivePhoneImporterTests {
    private let account = AccountID(rawValue: "201000000001")!
    private let other = AccountID(rawValue: "201000000002")!

    @Test func anExportIsPreviewedReadAnotherWayAndImportedOnce() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("askchats-app-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("WhatsApp Chat with Sample Customer.txt")
        try """
        03/04/2026, 10:00 - Sample Customer: Hello
        03/04/2026, 10:01 - Sample Shop: Welcome
        """.write(to: file, atomically: true, encoding: .utf8)

        let store = try ArchiveStore(inMemory: ())
        try store.setMode(.ask, for: account)
        try store.setMode(.ask, for: other)
        let importer = LivePhoneImporter(store: store, media: MediaFolder(root: folder.appendingPathComponent("media")))

        let batch = try await importer.load([file, folder.appendingPathComponent("missing.zip")])
        var item = try #require(batch.items.first)
        #expect(batch.items.count == 1 && batch.failures.map(\.fileName) == ["missing.zip"])
        #expect(item.messageCount == 2 && item.people.map(\.name) == ["Sample Customer", "Sample Shop"])
        #expect(item.possibleDateOrders.count > 1)

        let order: ExportDateOrder = item.dateOrder == .dayMonthYear ? .monthDayYear : .dayMonthYear
        let changed = try await importer.reading(item, as: order)
        #expect(changed.dateOrder == order && changed.firstDate != item.firstDate)
        #expect(try await importer.matches(for: changed, account: other).isEmpty)

        item = changed
        item.account = account
        item.owner = .name("Sample Shop")
        #expect(try await importer.run(item).added == 2)
        #expect(try await importer.run(item).added == 0)
        #expect(try store.accounts().first { $0.id == account }?.messageCount == 2)
    }
}
