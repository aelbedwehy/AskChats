import Foundation
import Testing
@testable import AskChatsCore

/// 100,000 messages in 4,000 chats over 200 days, with claims, receipts and ordinary talk.
@Suite(.serialized) struct InsightPerformanceTests {
    private static let talk = [
        "صباح الخير يا فندم", "تمام شكرا", "بعت لك التفاصيل", "can you send the schedule?", "السعر كام", "ok 👍",
        "هحول بكرة ان شاء الله", "the session is at 7 pm", "ana gay bokra", "رقم 12 في الدور التالت",
    ]

    private func batch(_ range: Range<Int>) -> PullBatch {
        PullBatch(messages: range.map { index in
            let chat = "2010\(10_000_000 + index % 4_000)@c.us"
            let isPicture = index % 25 == 0
            // One in ten holds a payment word and a number, each text different, so each one is parsed.
            let text = switch index % 100 {
            case 7: "حولت \(100 + index % 900) جنيه"
            case 11, 31, 51, 71, 91: "بعتلك الأوردر رقم \(index) على العنوان"
            case 13, 33, 53, 73: "I sent \(index % 40) photos, message \(index)"
            default: Self.talk[index % Self.talk.count]
            }
            var made = message(
                "s\(index)", chat: chat, text: isPicture ? nil : text, at: day(Double(index) / 500),
                kind: isPicture ? .image : .text, media: isPicture ? MediaInfo(mimeType: "image/jpeg") : nil)
            made.isFromMe = index % 3 == 0
            return made
        })
    }

    private func timed<T>(_ label: String, _ work: () throws -> T) rethrows -> (value: T, seconds: Double) {
        let clock = ContinuousClock()
        let start = clock.now
        let value = try work()
        let duration = (clock.now - start).components
        let seconds = Double(duration.seconds) + Double(duration.attoseconds) / 1e18
        print("TIMING insights \(label): \(String(format: "%.3f", seconds)) s")
        return (value, seconds)
    }

    @Test(.timing) func answersQuicklyOverAHundredThousandMessages() throws {
        let scratch = try Scratch()
        let store = try ArchiveStore(url: scratch.path("big/archive.sqlite"))
        for start in stride(from: 0, to: 100_000, by: 2_000) {
            _ = try store.merge(batch(start..<start + 2_000), into: start < 60_000 ? accountA : accountB, at: day(300))
        }
        // 4,000 pictures: a quarter are receipts.
        try store.database.write { db in
            try db.execute(sql: "UPDATE message SET archivedPath = 'x/' || id WHERE kind = 'image'")
            let ids = try Int64.fetchAll(db, sql: "SELECT id FROM message WHERE kind = 'image'")
            for (index, id) in ids.enumerated() {
                let words = index % 4 == 0
                    ? "InstaPay\nTransaction Successful\n\(100 + index % 900) EGP\nReference Number \(500_000_000 + index)\n26 Dec 2026"
                    : "Menu of week \(index)\nBreakfast 2 eggs\nLunch 150 grams chicken\nDinner 200 grams fish\nWater 3 litres"
                try MediaQueries.saveText(db, id: id, text: words, at: day(300))
            }
        }
        let payments = try timed("payments") { try Payments.find(store) }
        let month = try timed("payments, one month") { try Payments.find(store, PaymentQuery(from: day(100), to: day(130))) }
        let customers = try timed("customers") { try Customers.list(store) }
        let today = try timed("overview, one day") { try Overview.make(store, from: day(199), to: day(200)) }
        let whole = try timed("overview, everything") { try Overview.make(store, from: day(0), to: day(200)) }
        let fresh = try timed("new messages") { try NewMessages.since(store) }
        let after = try timed("new messages after a cursor") { try NewMessages.since(store, "m1:1000", limit: 200) }
        let cards = try timed("contacts") { try ContactCard.list(store) }

        #expect(payments.value.payments.count > 1_500)
        #expect(!month.value.payments.isEmpty)
        #expect(customers.value.total == 4_000 && customers.value.customers.count == 100)
        #expect(today.value.total.messagesIn > 0 && whole.value.total.newCustomers == 4_000)
        #expect(fresh.value.chats.flatMap(\.messages).count == 200 && after.value.hasMore)
        #expect(cards.value.count == 4_000)
        // Generous limits: tests run unoptimised and beside each other.
        for seconds in [payments.seconds, month.seconds, customers.seconds, today.seconds, whole.seconds] {
            #expect(seconds < 6)
        }
        #expect(fresh.seconds < 1 && after.seconds < 1 && cards.seconds < 1)
    }
}
