import AskChatsCore
import Foundation
import Testing
@testable import AskChatsToolKit

@Suite struct FixSyncFreshnessTests {
    @Test func answersSayHowFarTheArchiveIsCaughtUpNotWhenItLastSynced() async throws {
        let home = try ToolHome()
        let store = try home.fill()
        // Number A: caught up two days ago, synced again since without catching up. B: never synced.
        try store.setCaughtUp(toolNumberA, at: toolDaysAgo(2))
        let reply = try await toolCall(home, "list_chats", ["number": .string("sales")])
        let entry = try #require(reply.data["data_as_of"]?.list?.first)
        #expect(entry["caught_up_at"]?.text?.hasPrefix("2026-12-24T12:00") == true)
        #expect(entry["last_sync_at"]?.text?.hasPrefix("2026-12-26T11:31") == true)
        #expect(reply.summary.contains("Sales: 2026-12-24 12:00"))
        #expect(reply.summary.contains("newer messages may be missing"))
        let overview = try await toolCall(home, "overview", ["number": .string("sales")])
        let number = try #require(overview.data["numbers"]?.list?.first)
        #expect(number["caught_up_at"]?.text?.hasPrefix("2026-12-24T12:00") == true)
    }
}
