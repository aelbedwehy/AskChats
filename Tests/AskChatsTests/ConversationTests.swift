import AppKit
import AskChatsCore
import Testing
@testable import AskChats

@MainActor
struct ConversationTests {
    private let archive = DemoArchive()

    private func longChat() async throws -> ConversationModel {
        let client = ArchiveClient(archive: archive)
        let chats = try await client.chats(account: DemoNumbers.shop)
        let chat = try #require(chats.first { $0.id == DemoData.longChatID }).chat
        return ConversationModel(client: client, account: DemoNumbers.shop, chat: chat)
    }

    private var messageTotal: Int { DemoData.longHistoryCount }

    @Test func demoHasOneLongChat() throws {
        let chats = try archive.chats(account: DemoNumbers.shop, nameFilter: "")
        #expect(chats.first { $0.id == DemoData.longChatID }?.messageCount == messageTotal)
        #expect(try archive.accounts().map(\.chatCount).reduce(0, +) == 12)
    }

    @Test func olderPagesReachTheStartWithoutRepeats() async throws {
        let model = try await longChat()
        await model.openLatest()
        #expect(model.messageCount == ConversationModel.pageSize)
        while model.hasOlder {
            await model.loadOlder()
        }
        #expect(model.messageCount == messageTotal)
        let ids = model.rows.compactMap { row -> Int64? in
            if case .message(let archived, _) = row { archived.rowID } else { nil }
        }
        #expect(Set(ids).count == messageTotal)
        #expect(ids == ids.sorted())
    }

    @Test func openingASearchResultCanPageBothWays() async throws {
        let model = try await longChat()
        let all = try archive.messages(
            account: DemoNumbers.shop, chatID: DemoData.longChatID, before: nil, limit: messageTotal)
        await model.open(at: all[1_000])
        #expect(model.focus.rowID == all[1_000].rowID)
        await model.loadOlder()
        while model.hasNewer {
            await model.loadNewer()
        }
        #expect(model.messageCount == messageTotal - (1_000 - ConversationModel.pageSize * 3 / 2))
    }

    @Test func insertingOlderMessagesDoesNotMoveTheVisibleOne() async throws {
        let model = try await longChat()
        await model.openLatest()
        let scroller = ConversationScroller()
        scroller.scrollView.frame = NSRect(x: 0, y: 0, width: 640, height: 500)
        let style = RowStyle(bubbleWidth: 456, highlight: nil, layoutDirection: .leftToRight, now: .now)
        scroller.update(rows: model.rows, focus: model.focus, style: style)

        // Scroll up into the middle of the first page.
        let clip = scroller.scrollView.contentView
        clip.scroll(to: NSPoint(x: 0, y: 700))
        let before = try #require(scroller.currentAnchor())

        await model.loadOlder()
        scroller.update(rows: model.rows, focus: model.focus, style: style)
        let after = try #require(scroller.currentAnchor())

        #expect(after.rowID == before.rowID)
        #expect(abs(after.offset - before.offset) < 1)
        #expect(clip.bounds.minY > 700)
    }

    /// A table estimates rows it has not reached, which would move content later. Every position must be exact.
    @Test func rowPositionsAreExactAfterSeveralPages() async throws {
        let model = try await longChat()
        await model.openLatest()
        let scroller = ConversationScroller()
        scroller.scrollView.frame = NSRect(x: 0, y: 0, width: 640, height: 600)
        let style = RowStyle(bubbleWidth: 456, highlight: nil, layoutDirection: .leftToRight, now: .now)
        for _ in 0..<4 {
            scroller.update(rows: model.rows, focus: model.focus, style: style)
            let applied = scroller.table.frame.height
            let exact = scroller.rows.indices.reduce(CGFloat(0)) { $0 + scroller.table.rect(ofRow: $1).height }
            #expect(abs(applied - exact) < 1)
            await model.loadOlder()
        }
    }

    @Test func aSearchResultStaysCentredWhileTheViewSettles() async throws {
        let model = try await longChat()
        let all = try archive.messages(
            account: DemoNumbers.shop, chatID: DemoData.longChatID, before: nil, limit: messageTotal)
        await model.open(at: all[1_000])
        let scroller = ConversationScroller()
        scroller.scrollView.frame = NSRect(x: 0, y: 0, width: 640, height: 200)
        let style = RowStyle(bubbleWidth: 456, highlight: nil, layoutDirection: .leftToRight, now: .now)
        scroller.update(rows: model.rows, focus: model.focus, style: style)
        scroller.scrollView.frame = NSRect(x: 0, y: 0, width: 640, height: 600)
        scroller.scrollView.layoutSubtreeIfNeeded()

        let index = try #require(scroller.rows.firstIndex { $0.id == .message(all[1_000].rowID) })
        let visible = scroller.scrollView.contentView.bounds
        #expect(abs(scroller.table.rect(ofRow: index).midY - visible.midY) < 2)
    }

    @Test func aNewChatOpensAtTheNewestMessage() async throws {
        let model = try await longChat()
        await model.openLatest()
        let scroller = ConversationScroller()
        scroller.scrollView.frame = NSRect(x: 0, y: 0, width: 640, height: 500)
        let style = RowStyle(bubbleWidth: 456, highlight: nil, layoutDirection: .leftToRight, now: .now)
        scroller.update(rows: model.rows, focus: model.focus, style: style)
        let visibleBottom = scroller.scrollView.contentView.bounds.maxY
        let contentBottom = scroller.table.frame.height + scroller.scrollView.contentInsets.bottom
        #expect(abs(visibleBottom - contentBottom) < 2)
    }
}

@MainActor
struct BackupModelTests {
    private let request = BackupRequest(source: DemoScanner.sources[0], account: DemoNumbers.shop)

    private func model() -> BackupModel {
        let archive = DemoArchive()
        return BackupModel(sync: SyncCenter(runner: DemoBackupRunner(archive: archive), client: ArchiveClient(archive: archive)))
    }

    @Test func askingDoesNotStartAnything() {
        let backup = model()
        backup.ask(request)
        #expect(backup.stage == .confirm)
    }

    @Test func anApprovalForAnotherNumberStartsNothing() {
        let backup = model()
        backup.ask(request)
        backup.start(approval: BackupApproval(userApproved: DemoNumbers.warehouse))
        #expect(backup.stage == .confirm)
    }

    @Test func aConfirmedBackupRunsAndReportsTheResult() async throws {
        let backup = model()
        backup.ask(request)
        backup.start(approval: BackupApproval(userApproved: DemoNumbers.shop))
        while backup.stage.isRunning { try await Task.sleep(for: .milliseconds(20)) }
        guard case .finished(let report) = backup.stage else {
            Issue.record("The backup did not finish.")
            return
        }
        #expect(report.messages == MergeResult(added: 142, updated: 3, keptAfterDeletion: 1))
    }
}
