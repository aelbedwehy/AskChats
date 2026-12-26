import Foundation
import Testing
@testable import OldNumberCore

@Suite struct ChatExporterTests {
    private func sampleStore() throws -> ArchiveStore {
        let store = try memoryStore()
        let media = MediaInfo(fileName: "<b>.pdf")
        let pull = PullBatch(
            chats: [Chat(id: chatOne, kind: .person, name: "<script>alert('x')</script> & منى")],
            messages: [
                message("1", text: "<img src=x onerror=\"y\">", at: day(1), sender: chatOne),
                message("2", text: "مرحبا\nبكرة", at: day(2)),
                message("3", text: nil, at: day(3), kind: .document, media: media),
                message("4", text: "removed later", at: day(4)),
            ],
            reactions: [Reaction(message: MessageKey(chatID: chatOne, stanzaID: "2"), senderID: "me", emoji: "👍")])
        _ = try store.merge(pull, into: accountA, at: day(5))
        _ = try store.merge(batch(message("4", text: nil, kind: .deleted, deleted: true)), into: accountA, at: day(6))
        return store
    }

    @Test func plainTextListsMessagesInOrder() throws {
        let scratch = try Scratch()
        let file = scratch.path("chat.txt")
        try ChatExporter.writeText(store: sampleStore(), account: accountA, chatID: chatOne, to: file, timeZone: .gmt)
        let text = try String(contentsOf: file, encoding: .utf8)
        #expect(text.contains("مرحبا"))
        #expect(text.contains("[Document] <b>.pdf") || text.contains("<b>.pdf"))
        #expect(text.contains("(deleted in WhatsApp)"))
        #expect(text.contains("👍"))
        let first = try #require(text.range(of: "onerror"))
        let last = try #require(text.range(of: "removed later"))
        #expect(first.lowerBound < last.lowerBound)
    }

    @Test func htmlEscapesEverythingAndLoadsNothing() throws {
        let scratch = try Scratch()
        let file = scratch.path("chat.html")
        try ChatExporter.writeHTML(store: sampleStore(), account: accountA, chatID: chatOne, to: file, timeZone: .gmt)
        let html = try String(contentsOf: file, encoding: .utf8)
        #expect(!html.contains("<script"))
        #expect(!html.contains("<img"))
        #expect(!html.contains("<b>"))
        #expect(html.contains("&lt;script&gt;"))
        #expect(html.contains("&amp; منى"))
        #expect(html.components(separatedBy: "<article").count == 5)
        #expect(html.components(separatedBy: "dir=\"auto\"").count >= 5)
        #expect(html.contains("prefers-color-scheme: dark"))
        #expect(!html.contains("http://") && !html.contains("https://"))
        #expect(html.hasSuffix("</html>\n"))
    }

    @Test func writingAgainReplacesTheEarlierFile() throws {
        let scratch = try Scratch()
        let file = try scratch.write("old contents", to: "chat.txt")
        try ChatExporter.writeText(store: sampleStore(), account: accountA, chatID: chatOne, to: file)
        let text = try String(contentsOf: file, encoding: .utf8)
        #expect(!text.contains("old contents"))
        #expect(try FileManager.default.contentsOfDirectory(atPath: scratch.url.path) == ["chat.txt"])
    }

    @Test func unknownChatGivesAnEmptyDocument() throws {
        let scratch = try Scratch()
        let file = scratch.path("none.html")
        try ChatExporter.writeHTML(store: memoryStore(), account: accountA, chatID: chatOne, to: file)
        #expect(try String(contentsOf: file, encoding: .utf8).contains("</html>"))
    }
}
