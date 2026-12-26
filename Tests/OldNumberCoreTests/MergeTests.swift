import Foundation
import Testing
@testable import OldNumberCore

@Suite struct MergeTests {
    @Test func sameBatchTwiceAddsAndUpdatesNothing() throws {
        let store = try memoryStore()
        let media = MediaInfo(mimeType: "image/jpeg", fileName: "a.jpg", byteCount: 10, archivedPath: "a/a.jpg")
        let pull = PullBatch(
            contacts: [Contact(id: chatOne, phone: "201000000011", name: "منى")],
            chats: [Chat(id: chatOne, kind: .person, name: "منى")],
            messages: [message("1", text: "أهلاً"), message("2", text: nil, kind: .image, media: media)],
            reactions: [Reaction(message: MessageKey(chatID: chatOne, stanzaID: "1"), senderID: "me", emoji: "👍")]
        )
        let first = try store.merge(pull, into: accountA, at: day(1))
        let second = try store.merge(pull, into: accountA, at: day(2))
        #expect(first == MergeResult(added: 2))
        #expect(second == MergeResult())
        #expect(try allMessages(store).count == 2)
        #expect(try allMessages(store)[0].reactions.count == 1)
    }

    @Test func editReplacesTextAndKeepsThePreviousVersion() throws {
        let store = try memoryStore()
        _ = try store.merge(batch(message("1", text: "old words")), into: accountA, at: day(1))
        let result = try store.merge(batch(message("1", text: "new words", edited: true)), into: accountA, at: day(2))
        let stored = try #require(try allMessages(store).first)
        #expect(result == MergeResult(updated: 1))
        #expect(stored.message.text == "new words")
        #expect(stored.message.isEdited)
        #expect(try store.editHistory(messageRowID: stored.rowID).map(\.text) == ["old words"])
    }

    @Test func deletionAfterArchiveKeepsContent() throws {
        let store = try memoryStore()
        _ = try store.merge(batch(message("1", text: "keep me")), into: accountA, at: day(1))
        let gone = batch(message("1", text: nil, kind: .deleted, deleted: true))
        let result = try store.merge(gone, into: accountA, at: day(2))
        let again = try store.merge(gone, into: accountA, at: day(3))
        let stored = try #require(try allMessages(store).first).message
        #expect(result == MergeResult(keptAfterDeletion: 1))
        #expect(again == MergeResult())
        #expect(stored.text == "keep me")
        #expect(stored.kind == .text)
        #expect(stored.isDeletedAtSource)
    }

    @Test func vanishingTextCountsAsDeletion() throws {
        let store = try memoryStore()
        let media = MediaInfo(fileName: "p.jpg", archivedPath: "p.jpg")
        _ = try store.merge(batch(message("1", text: "caption", kind: .image, media: media)), into: accountA, at: day(1))
        let result = try store.merge(batch(message("1", text: "", kind: .unknown)), into: accountA, at: day(2))
        let stored = try #require(try allMessages(store).first).message
        #expect(result.keptAfterDeletion == 1)
        #expect(stored.text == "caption")
        #expect(stored.kind == .image)
        #expect(stored.media?.archivedPath == "p.jpg")
        #expect(stored.isDeletedAtSource)
    }

    @Test func emptyValuesNeverReplaceValues() throws {
        let store = try memoryStore()
        let full = MediaInfo(mimeType: "audio/ogg", byteCount: 5, duration: 3, archivedPath: "v.ogg")
        _ = try store.merge(batch(message("1", text: nil, kind: .voice, media: full, sender: "x@lid")), into: accountA, at: day(1))
        let result = try store.merge(
            batch(message("1", text: nil, at: nil, kind: .voice, media: MediaInfo())), into: accountA, at: day(2))
        let stored = try #require(try allMessages(store).first).message
        #expect(result == MergeResult())
        #expect(stored.media == full)
        #expect(stored.senderID == "x@lid")
        #expect(stored.sentAt == day(0))
    }

    @Test func olderVersionNeverReplacesNewerOne() throws {
        let store = try memoryStore()
        _ = try store.merge(batch(message("1", text: "final", edited: true)), into: accountA, at: day(5))
        _ = try store.merge(batch(message("1", text: "draft")), into: accountA, at: day(1))
        let stored = try #require(try allMessages(store).first)
        #expect(stored.message.text == "final")
        #expect(try store.editHistory(messageRowID: stored.rowID).map(\.text) == ["draft"])
        #expect(!stored.message.isDeletedAtSource)
    }

    @Test(arguments: [false, true])
    func duplicateKeyInOneBatchKeepsTheRicherOne(richerFirst: Bool) throws {
        let store = try memoryStore()
        let rich = message("1", text: "words", kind: .image, media: MediaInfo(archivedPath: "a.jpg"))
        let poor = message("1", text: nil, kind: .image, media: MediaInfo())
        let pull = PullBatch(messages: richerFirst ? [rich, poor] : [poor, rich])
        let first = try store.merge(pull, into: accountA, at: day(1))
        let second = try store.merge(pull, into: accountA, at: day(2))
        let stored = try #require(try allMessages(store).first).message
        #expect(first == MergeResult(added: 1))
        #expect(second == MergeResult())
        #expect(stored.text == "words")
        #expect(stored.media?.archivedPath == "a.jpg")
        #expect(!stored.isDeletedAtSource)
    }

    /// One backup run stamps every batch with the same date.
    @Test(arguments: [false, true])
    func copiesSplitAcrossBatchesOfOneRunAreNotADeletion(richerFirst: Bool) throws {
        let store = try memoryStore()
        let copies = [message("1", text: "words"), message("1", text: nil)]
        var totals: [MergeResult] = []
        for run in 1...3 {
            var total = MergeResult()
            for copy in richerFirst ? copies : copies.reversed() {
                total = total + (try store.merge(batch(copy), into: accountA, at: day(Double(run))))
            }
            totals.append(total)
        }
        let stored = try #require(try allMessages(store).first).message
        #expect(stored.text == "words")
        #expect(!stored.isDeletedAtSource)
        #expect(totals[1] == MergeResult())
        #expect(totals[2] == MergeResult())
    }

    @Test func accountsWithTheSameChatStaySeparate() throws {
        let store = try memoryStore()
        _ = try store.merge(batch(message("1", text: "for A")), into: accountA, at: day(1))
        let result = try store.merge(batch(message("1", text: "for B")), into: accountB, at: day(1))
        #expect(result == MergeResult(added: 1))
        #expect(try allMessages(store, accountA).map(\.message.text) == ["for A"])
        #expect(try allMessages(store, accountB).map(\.message.text) == ["for B"])
        #expect(try store.accounts().map(\.messageCount) == [1, 1])
    }

    @Test func oneReactionPerSenderAndEmptyRemovesIt() throws {
        let store = try memoryStore()
        let key = MessageKey(chatID: chatOne, stanzaID: "1")
        _ = try store.merge(batch(message("1")), into: accountA, at: day(1))
        func react(_ emoji: String, at date: Date) throws {
            let pull = PullBatch(reactions: [Reaction(message: key, senderID: "s", emoji: emoji)])
            _ = try store.merge(pull, into: accountA, at: date)
        }
        try react("👍", at: day(2))
        try react("❤️", at: day(3))
        #expect(try allMessages(store)[0].reactions.map(\.emoji) == ["❤️"])
        try react("", at: day(4))
        #expect(try allMessages(store)[0].reactions.isEmpty)
        try react("👍", at: day(2))
        #expect(try allMessages(store)[0].reactions.isEmpty)
    }

    @Test func missingReturnsOnlyUnarchivedKeys() throws {
        let store = try memoryStore()
        _ = try store.merge(batch(message("1"), message("2")), into: accountA, at: day(1))
        let keys = (1...50_000).map { MessageKey(chatID: chatOne, stanzaID: String($0)) }
        let missing = try store.missing(from: keys, account: accountA)
        #expect(missing.count == 49_998)
        #expect(!missing.contains(keys[0]))
        #expect(try store.missing(from: keys, account: accountB).count == 50_000)
        #expect(try store.missing(from: [], account: accountA).isEmpty)
    }
}
