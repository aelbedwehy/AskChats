import Foundation
import GRDB
import Testing
@testable import AskChatsCore

@Suite struct PhoneExportImportTests {
    private typealias F = PhoneExportFixtures
    private let omar = "201000000009@c.us"

    /// A contact as a sync would have saved it.
    private func saveContact(_ world: PhoneExportWorld, name: String = "Omar Test", phone: String = "201000000009") throws {
        let contact = Contact(id: phone + "@c.us", phone: phone, name: name)
        _ = try world.store.merge(PullBatch(contacts: [contact]), into: accountA, at: day(0))
    }

    private func synced(_ world: PhoneExportWorld, _ messages: [Message], chat: Chat? = nil) throws {
        let batch = PullBatch(chats: chat.map { [$0] } ?? [], messages: messages)
        _ = try world.store.merge(batch, into: accountA, at: day(400))
    }

    private func real(
        _ stanza: String, _ world: PhoneExportWorld, chat: String? = nil, text: String? = nil, minute: Int, second: Int = 20,
        fromMe: Bool = false, kind: MessageKind = .text, media: MediaInfo? = nil
    ) -> Message {
        Message(
            key: MessageKey(chatID: chat ?? omar, stanzaID: stanza), isFromMe: fromMe,
            sentAt: world.date(26, 22, minute, second), kind: kind, sourceType: kind.rawValue, text: text, media: media)
    }

    @Test func previewGuessesNumberChatAndOwner() throws {
        let world = try PhoneExportWorld()
        try saveContact(world)
        try synced(world, [real("A", world, text: "later", minute: 40)])
        let preview = try PhoneExportPreview.make(world.zip(F.android, files: [F.photoName: F.photo]), store: world.store, timeZone: world.zone)
        #expect(preview.chatName == "Omar Test" && !preview.isGroup)
        #expect(preview.messageCount == 4 && preview.participants.map(\.name) == ["Omar Test", "Shop Owner"])
        #expect(preview.participants.map(\.messageCount) == [2, 1])
        #expect(preview.firstDate == world.date(26, 22, 15) && preview.lastDate == world.date(26, 22, 18))
        #expect(preview.mediaPresent == 1 && preview.mediaMissing == 0 && !preview.isDateOrderAmbiguous)
        #expect(preview.suggestion.account == accountA && preview.suggestion.ownerName == "Shop Owner")
        #expect(preview.suggestion.chatID == omar && preview.matches.map(\.reason) == [.contact])
    }

    @Test func manyFilesAtOnce() throws {
        let world = try PhoneExportWorld()
        let other = F.android.replacingOccurrences(of: "Omar Test", with: "Sami Test")
        let batch = try PhoneExportPreview.load(
            [try world.text(F.android), try world.text(other, named: "WhatsApp Chat with Sami Test.txt"), try world.text("nothing")],
            store: world.store)
        #expect(batch.previews.map(\.suggestion.ownerName) == ["Shop Owner", "Shop Owner"])
        #expect(batch.previews.map(\.mediaMissing) == [1, 1])
        #expect(batch.failures.count == 1)
    }

    @Test func importingTwiceAddsNothing() throws {
        let world = try PhoneExportWorld()
        let zip = try world.zip(F.android, files: [F.photoName: F.photo])
        let first = try world.importExport(zip)
        #expect(first.added == 4 && first.filesSaved == 1 && first.filesMissing == 0)
        #expect(first.chatID.hasPrefix("export-") && first.chatID.hasSuffix("@askchats"))
        let again = try world.importExport(zip)
        #expect(again.chatID == first.chatID && again.added == 0 && again.updated == 0)

        let messages = try world.messages(first.chatID)
        #expect(messages.map(\.kind) == [.system, .text, .text, .image])
        #expect(messages.map(\.isFromMe) == [false, false, true, false])
        #expect(messages[3].text == "the receipt" && messages[3].media?.mimeType == "image/jpeg")
        let path = try #require(messages[3].media?.archivedPath)
        #expect(try Data(contentsOf: #require(world.media.url(for: path))) == F.photo)
        let chats = try world.store.chats(account: accountA, nameFilter: "")
        #expect(chats.map(\.chat.name) == ["Omar Test"] && chats[0].chat.kind == .person)
        #expect(try world.store.mediaWanted(account: accountA, kinds: [.image], limit: 10).isEmpty)
    }

    @Test func aLongerExportAddsOnlyWhatIsNewAndKeepsWhatWasDeleted() throws {
        let world = try PhoneExportWorld()
        let repeated = "26/12/2026, 10:20 pm - Omar Test: ok\n"
        let first = try world.importExport(world.text(F.android + repeated + repeated))
        #expect(first.added == 6)
        let longer = (F.android + repeated + repeated + repeated)
            .replacingOccurrences(of: "Omar Test: hello", with: "Omar Test: This message was deleted")
            .replacingOccurrences(of: "Shop Owner: welcome", with: "Shop Owner: welcome back <This message was edited>")
        let second = try world.importExport(world.text(longer))
        #expect(second.added == 1)
        let messages = try world.messages(first.chatID)
        #expect(messages.count == 7)
        let hello = try #require(messages.first { $0.text == "hello" })
        #expect(hello.isDeletedAtSource)
        #expect(messages.contains { $0.text == "welcome back" && $0.isEdited })
        #expect(try world.importExport(world.text(F.android + repeated + repeated)).added == 0)
    }

    @Test func withAndWithoutMediaAreOneChat() throws {
        for isMediaFirst in [false, true] {
            let world = try PhoneExportWorld()
            let with = try world.zip(F.android, files: [F.photoName: F.photo])
            let without = try world.text(F.androidWithoutMedia)
            let first = try world.importExport(isMediaFirst ? with : without)
            let second = try world.importExport(isMediaFirst ? without : with)
            #expect(second.added == 0)
            let messages = try world.messages(first.chatID)
            #expect(messages.count == 4)
            #expect(messages[3].kind == .image && messages[3].text == "the receipt")
            #expect(messages[3].media?.archivedPath != nil && !messages[3].isDeletedAtSource)
            #expect(try world.importExport(without).added == 0)
            #expect(try world.importExport(with).added == 0)
            #expect(try world.messages(first.chatID) == messages)
        }
    }

    @Test func syncedMessagesAreSkippedOneToOne() throws {
        let world = try PhoneExportWorld()
        try saveContact(world)
        let export = F.android + "26/12/2026, 10:20 pm - Omar Test: ok\n26/12/2026, 10:20 pm - Omar Test: ok\n"
        try synced(world, [
            real("A", world, text: "Hello", minute: 16, second: 59),
            real("B", world, text: "the receipt", minute: 18, kind: .image, media: MediaInfo(mimeType: "image/jpeg", byteCount: Int64(F.photo.count))),
            real("C", world, text: "ok", minute: 20),
            real("D", world, text: "welcome", minute: 17, fromMe: false),
        ])
        let result = try world.importExport(world.zip(export, files: [F.photoName: F.photo]))
        // "Hello", the picture and one "ok"; the system note, "welcome" from the other side and the second "ok" are new.
        #expect(result.chatID == omar && result.alreadySynced == 3 && result.added == 3 && result.filesSaved == 1)
        let messages = try world.messages(omar)
        #expect(messages.count == 7)
        #expect(messages.first { $0.key.stanzaID == "B" }?.media?.archivedPath != nil)
        #expect(try world.importExport(world.zip(export, files: [F.photoName: F.photo])).added == 0)
    }

    @Test func whatTheUserRemovedStaysRemoved() throws {
        let world = try PhoneExportWorld()
        let url = try world.text(F.android)
        let first = try world.importExport(url)
        _ = try world.store.remove(RemovalRequest(account: accountA, chatID: first.chatID), at: day(0))
        #expect(try world.importExport(url).added == 0)
        try world.store.eraseExpiredRemovals(media: world.media)
        #expect(try world.importExport(url).added == 0)
        #expect(try world.messages(first.chatID).isEmpty)
    }

    @Test func correctingTheOwnerFixesInsteadOfDoubling() throws {
        let world = try PhoneExportWorld()
        let url = try world.text(F.android)
        let first = try world.importExport(url, owner: "Omar Test")
        let second = try world.importExport(url)
        #expect(second.added == 0)
        #expect(try world.messages(first.chatID).map(\.isFromMe) == [false, false, true, false])
    }

    @Test func theNextPreviewRemembersTheOwner() throws {
        let world = try PhoneExportWorld()
        try world.importExport(world.text(F.android))
        let other = F.android.replacingOccurrences(of: "Omar Test", with: "Sami Test")
        let preview = try PhoneExportPreview.make(world.text(other, named: "_chat.txt"), store: world.store)
        #expect(preview.suggestion.ownerName == "Shop Owner" && preview.chatName == "Sami Test")
        #expect(preview.suggestion.account == accountA)
    }

    @Test func choicesThatAreMissingAreAskedFor() throws {
        let world = try PhoneExportWorld()
        let url = try world.text(F.android)
        #expect(throws: PhoneExportError.missingNumber) { try world.importExport(url) { $0.account = nil } }
        #expect(throws: PhoneExportError.missingOwner) { try world.importExport(url, owner: nil) }
        #expect(throws: PhoneExportError.dateOrderImpossible) {
            try world.importExport(url) { $0.dateOrder = .monthDayYear }
        }
        #expect(try world.store.accounts().isEmpty)
    }

    @Test func unknownChatsGetAnIDFromTheirNumberOrContact() throws {
        let world = try PhoneExportWorld()
        let number = try world.importExport(
            world.text(F.android.replacingOccurrences(of: "Omar Test", with: "+20 100 000 0009"),
                       named: "WhatsApp Chat with +20 100 000 0009.txt"))
        #expect(number.chatID == omar)
        try saveContact(world, name: "Sami Test", phone: "201000000010")
        let named = try world.importExport(
            world.text(F.android.replacingOccurrences(of: "Omar Test", with: "Sami Test"),
                       named: "WhatsApp Chat with Sami Test.txt"))
        #expect(named.chatID == "201000000010@c.us")
    }

    @Test func groupsKeepTheirSenders() throws {
        let world = try PhoneExportWorld()
        let text = F.android + "26/12/2026, 10:21 pm - +20 100 000 0009: hi all\n"
        let url = try world.text(text, named: "WhatsApp Chat with Friday team.txt")
        #expect(try PhoneExportPreview.make(url, store: world.store).isGroup)
        let result = try world.importExport(url)
        let chat = try #require(try world.store.chats(account: accountA, nameFilter: "").first)
        #expect(chat.chat.kind == .group && chat.chat.name == "Friday team")
        #expect(try world.messages(result.chatID).last?.senderID == omar)
    }

    // MARK: After a sync

    private func removalCount(_ world: PhoneExportWorld) throws -> Int {
        try world.store.database.read { try Int.fetchOne($0, sql: "SELECT COUNT(*) FROM removal") ?? 0 }
    }

    @Test func reconcilingRemovesCopiesAndHandsOverFiles() throws {
        let world = try PhoneExportWorld()
        try saveContact(world)
        try world.importExport(world.zip(F.android, files: [F.photoName: F.photo]))
        let image = try #require(try allMessages(world.store, accountA, chat: omar).last)
        try world.store.savePictureText(image.rowID, text: "paid 500")
        try synced(world, [
            real("A", world, text: "hello", minute: 16),
            real("B", world, text: "the receipt", minute: 18, kind: .image, media: MediaInfo(mimeType: "image/jpeg")),
        ])
        let result = try PhoneExportReconciler.run(world.store, account: accountA, media: world.media)
        #expect(result == PhoneExportReconciliation(removed: 2, movedChats: 0))
        let messages = try world.messages(omar)
        #expect(messages.count == 4)
        let path = try #require(messages.first { $0.key.stanzaID == "B" }?.media?.archivedPath)
        #expect(world.media.url(for: path) != nil)
        #expect(try world.store.search("paid", account: accountA, limit: 5).map(\.message.message.key.stanzaID) == ["B"])
        #expect(try world.store.search("hello", account: accountA, limit: 5).count == 1)
        #expect(try removalCount(world) == 0)
        #expect(try PhoneExportReconciler.run(world.store, account: accountA) == PhoneExportReconciliation())
    }

    @Test func reconcilingNeedsATwin() throws {
        let world = try PhoneExportWorld()
        try saveContact(world)
        try world.importExport(world.text(F.android))
        try synced(world, [
            real("A", world, text: "something else", minute: 16),
            real("B", world, text: "hello", minute: 18),
            real("C", world, text: "welcome", minute: 17, fromMe: false),
        ])
        #expect(try PhoneExportReconciler.run(world.store, account: accountA).removed == 0)
        #expect(try world.messages(omar).count == 7)
    }

    @Test func aChatMovesWhenItsContactAppears() throws {
        let world = try PhoneExportWorld()
        let url = try world.text(F.android)
        let first = try world.importExport(url)
        #expect(try PhoneExportReconciler.run(world.store, account: accountA).movedChats == 0)
        try saveContact(world)
        try synced(world, [real("A", world, text: "hello", minute: 16)])
        let result = try PhoneExportReconciler.run(world.store, account: accountA)
        #expect(result == PhoneExportReconciliation(removed: 1, movedChats: 1))
        #expect(try world.messages(first.chatID).isEmpty)
        #expect(try world.messages(omar).count == 4)
        #expect(try world.store.chats(account: accountA, nameFilter: "").map(\.chat.name) == ["Omar Test"])
        #expect(try removalCount(world) == 0)
        let again = try world.importExport(url)
        #expect(again.chatID == omar && again.added == 0)
    }

    @Test func choosingTheRealChatLaterBringsTheEarlierImportAlong() throws {
        let world = try PhoneExportWorld()
        let url = try world.text(F.android)
        let first = try world.importExport(url)
        let second = try world.importExport(url) { $0.chatID = omar }
        #expect(second.added == 0)
        #expect(try world.messages(first.chatID).isEmpty)
        #expect(try world.messages(omar).count == 4)
    }

    @Test func aGroupMovesOnlyWithASharedMessage() throws {
        let world = try PhoneExportWorld()
        let text = F.android + "26/12/2026, 10:21 pm - Sami Test: hi all\n"
        let first = try world.importExport(world.text(text, named: "WhatsApp Chat with Friday team.txt"))
        let group = Chat(id: groupOne, kind: .group, name: "Friday team")
        try synced(world, [real("A", world, chat: groupOne, text: "unrelated", minute: 50)], chat: group)
        #expect(try PhoneExportReconciler.run(world.store, account: accountA).movedChats == 0)
        try synced(world, [real("B", world, chat: groupOne, text: "hi all", minute: 21)])
        let result = try PhoneExportReconciler.run(world.store, account: accountA)
        #expect(result == PhoneExportReconciliation(removed: 1, movedChats: 1))
        #expect(try world.messages(first.chatID).isEmpty && world.messages(groupOne).count == 6)
    }

    @Test(.timing) func nothingToDoIsFastOnALargeArchive() throws {
        let world = try PhoneExportWorld()
        try world.importExport(world.text(F.android)) { $0.chatID = omar }
        let messages = (0..<100_000).map { index in
            message("S\(index)", chat: omar, text: "m", at: day(Double(index) / 1000))
        }
        _ = try world.store.merge(PullBatch(messages: messages), into: accountA, at: day(400))
        let clock = ContinuousClock()
        let spent = try clock.measure {
            _ = try PhoneExportReconciler.run(world.store, account: accountA)
        }
        #expect(spent < .seconds(2))
    }

    @Test(.timing) func aLargeExportImportsInReasonableTime() throws {
        let world = try PhoneExportWorld()
        let lines = (0..<10_000).map { index in
            "\(1 + index / 500)/12/2026, \(10 + index % 500 / 50):\(10 + index % 50) - "
                + (index % 2 == 0 ? "Omar Test" : "Shop Owner") + ": message number \(index)"
        }
        let url = try world.text(lines.joined(separator: "\n"))
        let clock = ContinuousClock()
        var added = 0
        let first = try clock.measure { added = try world.importExport(url).added }
        let again = try clock.measure { added += try world.importExport(url).added }
        #expect(added == 10_000)
        #expect(first < .seconds(60) && again < .seconds(60))
    }
}
