import Foundation
import Testing
@testable import AskChatsCore

@Suite struct PerformanceTests {
    private static let words = ["فاتورة", "موعد", "invoice", "delivery", "شكرا", "tomorrow", "العميل", "price"]

    private func messages(_ range: Range<Int>) -> PullBatch {
        PullBatch(messages: range.map { index in
            let word = Self.words[index % Self.words.count]
            return message(
                "s\(index)", chat: "20100000\(1000 + index % 200)@c.us",
                text: "common \(word) رسالة رقم \(index)", at: day(Double(index) / 1000))
        })
    }

    private func timed<T>(_ label: String, _ work: () throws -> T) rethrows -> (value: T, seconds: Double) {
        let clock = ContinuousClock()
        let start = clock.now
        let value = try work()
        let duration = (clock.now - start).components
        let seconds = Double(duration.seconds) + Double(duration.attoseconds) / 1e18
        print("TIMING \(label): \(String(format: "%.3f", seconds)) s")
        return (value, seconds)
    }

    @Test(.timing) func staysFastWithAHundredThousandMessages() throws {
        let scratch = try Scratch()
        let store = try ArchiveStore(url: scratch.path("big/archive.sqlite"))
        try timed("seed 100,000") {
            for start in stride(from: 0, to: 100_000, by: 1_000) {
                _ = try store.merge(messages(start..<start + 1_000), into: accountA, at: day(200))
            }
        }.value
        let merge = try timed("merge 1,000 new into 100,000") {
            try store.merge(messages(100_000..<101_000), into: accountA, at: day(201))
        }
        let repeated = try timed("merge the same 1,000 again") {
            try store.merge(messages(100_000..<101_000), into: accountA, at: day(202))
        }
        let keys = (0..<50_000).map { MessageKey(chatID: "20100000\(1000 + $0 * 4 % 200)@c.us", stanzaID: "s\($0 * 4)") }
        let missing = try timed("missing(from:) 50,000 keys") { try store.missing(from: keys, account: accountA) }
        let common = try timed("search, every message matches") { try store.search("common", account: nil, limit: 50) }
        let narrow = try timed("search, one in eight matches") { try store.search("فاتوره", account: accountA, limit: 50) }
        let rare = try timed("search, one match") { try store.search("رقم 77777", account: nil, limit: 50) }
        let chats = try timed("chat list") { try store.chats(account: accountA, nameFilter: "") }

        #expect(merge.value == MergeResult(added: 1_000))
        #expect(repeated.value == MergeResult())
        #expect(missing.value.count == 24_750)
        #expect(common.value.count == 50 && narrow.value.count == 50 && rare.value.count == 1)
        #expect(chats.value.count == 200)
        // Generous limits: tests run unoptimised and beside each other.
        #expect(merge.seconds < 1)
        #expect(common.seconds < 2)
    }
}
