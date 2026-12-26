import Foundation
import Testing
@testable import OldNumberCore

@Suite struct StoreFileTests {
    private func mode(_ url: URL) throws -> Int {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        return try #require(attributes[.posixPermissions] as? Int)
    }

    @Test func createsPrivateFolderAndFileAndReopens() throws {
        let scratch = try Scratch()
        let url = scratch.path("OldNumber/archive.sqlite")
        do {
            let store = try ArchiveStore(url: url)
            _ = try store.merge(batch(message("1")), into: accountA, at: day(1))
            #expect(try mode(URL(fileURLWithPath: url.path + "-wal")) == 0o600)
        }
        #expect(try mode(url.deletingLastPathComponent()) == 0o700)
        #expect(try mode(url) == 0o600)
        let reopened = try ArchiveStore(url: url)
        #expect(try allMessages(reopened).count == 1)
    }

    @Test func labelsRunsAndLastBackup() throws {
        let store = try memoryStore()
        try store.setLabel("Shop", for: accountA)
        let failed = try store.beginRun(account: accountA, sourceID: "chrome", at: day(1))
        try store.finishRun(failed, result: MergeResult(), error: "stopped", at: day(1))
        #expect(try store.accounts().first?.lastBackupAt == nil)
        let good = try store.beginRun(account: accountA, sourceID: "chrome", at: day(2))
        try store.finishRun(good, result: MergeResult(added: 3, updated: 2, keptAfterDeletion: 1), error: nil, at: day(3))

        let summary = try #require(try store.accounts().first)
        #expect(summary.label == "Shop")
        #expect(summary.lastBackupAt == day(3))
        let runs = try store.runs(account: accountA, limit: 10)
        #expect(runs.map(\.id) == [good, failed])
        #expect(runs[0].result == MergeResult(added: 3, updated: 2, keptAfterDeletion: 1))
        #expect(runs[1].error == "stopped")
        #expect(try store.runs(account: accountB, limit: 10).isEmpty)
        #expect(try store.runs(account: nil, limit: 1).count == 1)
        try store.setLabel("  ", for: accountA)
        #expect(try store.accounts().first?.label == nil)
    }

    @Test func finishingAnUnknownRunThrows() throws {
        let store = try memoryStore()
        #expect(throws: StoreError.unknownRun(99)) {
            try store.finishRun(99, result: MergeResult(), error: nil, at: day(1))
        }
    }
}
