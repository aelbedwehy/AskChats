import Foundation

public struct PhoneExportParticipant: Hashable, Sendable {
    public var name: String
    public var messageCount: Int
}

/// What the user confirmed or corrected before importing one export.
public struct PhoneExportChoices: Sendable, Equatable {
    public var account: AccountID?
    /// An archived chat. `nil` lets the importer match the name or make a new chat. Clear it when changing the number.
    public var chatID: String?
    public var chatName: String
    /// Which participant is the user. `nil` when they wrote nothing in the chat.
    public var ownerName: String?
    public var dateOrder: ExportDateOrder
    /// The export holds local times without a zone.
    public var timeZone: TimeZone

    public init(account: AccountID?, chatID: String?, chatName: String, ownerName: String?,
                dateOrder: ExportDateOrder, timeZone: TimeZone = .current) {
        self.account = account; self.chatID = chatID; self.chatName = chatName; self.ownerName = ownerName
        self.dateOrder = dateOrder; self.timeZone = timeZone
    }
}

/// One export, read but not yet written anywhere.
public struct PhoneExportPreview: Sendable, Identifiable {
    public var id: URL { url }
    public var url: URL { export.url }
    public var chatName: String
    public var isGroup: Bool
    public var participants: [PhoneExportParticipant]
    public var messageCount: Int
    public var firstDate: Date?
    public var lastDate: Date?
    /// Files the chat mentions that are in the export, and those that are not.
    public var mediaPresent: Int
    public var mediaMissing: Int
    public var possibleDateOrders: [ExportDateOrder]
    public var dateOrder: ExportDateOrder
    public var isDateOrderAmbiguous: Bool { possibleDateOrders.count != 1 }
    /// The best guess. `account` and `ownerName` are `nil` when the user has to say.
    public var suggestion: PhoneExportChoices
    /// Archived chats of the suggested number that fit the name.
    public var matches: [PhoneExportChatMatch]

    let export: PhoneExport
    var transcript: PhoneExportTranscript

    /// The same export with the dates read another way.
    public func reading(as order: ExportDateOrder) -> PhoneExportPreview {
        var copy = self
        copy.transcript = PhoneExportParser.parse(
            export.text, dateOrder: order, knownSenders: participants.map(\.name), files: export.fileNames)
        copy.dateOrder = order
        copy.suggestion.dateOrder = order
        copy.setDates(timeZone: suggestion.timeZone)
        return copy
    }

    /// The chats to offer after the user picks another number.
    public func matches(for account: AccountID, in store: ArchiveStore) throws -> [PhoneExportChatMatch] {
        try store.phoneExportDirectory(account: account).matches(name: chatName, isGroup: isGroup)
    }

    private mutating func setDates(timeZone: TimeZone) {
        let times = transcript.lines.map(\.time)
        firstDate = times.min().flatMap { $0.date(in: timeZone) }
        lastDate = times.max().flatMap { $0.date(in: timeZone) }
    }
}

extension PhoneExportPreview {
    public struct Failure: Sendable {
        public var url: URL
        public var message: String
    }

    public struct Batch: Sendable {
        public var previews: [PhoneExportPreview]
        public var failures: [Failure]
    }

    /// Reads many exports; one that cannot be read does not stop the others.
    public static func load(_ urls: [URL], store: ArchiveStore, timeZone: TimeZone = .current) throws -> Batch {
        var guesser = try ExportGuesser(store: store)
        var read: [(PhoneExport, PhoneExportTranscript)] = []
        var failures: [Failure] = []
        for url in urls {
            do {
                read.append(try parse(url, known: guesser.knownNames))
            } catch {
                failures.append(Failure(url: url, message: error.localizedDescription))
            }
        }
        guesser.noteCommonParticipant(read.map(\.1.participants))
        let previews = try read.map { try guesser.preview($0.0, $0.1, timeZone: timeZone) }
        return Batch(previews: previews, failures: failures)
    }

    public static func make(_ url: URL, store: ArchiveStore, timeZone: TimeZone = .current) throws -> PhoneExportPreview {
        let guesser = try ExportGuesser(store: store)
        let (export, transcript) = try parse(url, known: guesser.knownNames)
        return try guesser.preview(export, transcript, timeZone: timeZone)
    }

    private static func parse(_ url: URL, known: [String]) throws -> (PhoneExport, PhoneExportTranscript) {
        let export = try PhoneExport.open(url)
        let transcript = PhoneExportParser.parse(
            export.text, knownSenders: known + [export.fileChatName].compactMap { $0 }, files: export.fileNames)
        guard !transcript.lines.isEmpty else { throw PhoneExportError.notAnExport }
        return (export, transcript)
    }

    fileprivate init(export: PhoneExport, transcript: PhoneExportTranscript, chatName: String, isGroup: Bool,
                     suggestion: PhoneExportChoices, matches: [PhoneExportChatMatch]) {
        self.export = export
        self.transcript = transcript
        self.chatName = chatName
        self.isGroup = isGroup
        self.suggestion = suggestion
        self.matches = matches
        let counts = Dictionary(grouping: transcript.lines.compactMap(\.sender), by: { $0 }).mapValues(\.count)
        participants = transcript.participants.map { PhoneExportParticipant(name: $0, messageCount: counts[$0] ?? 0) }
        messageCount = transcript.lines.count
        let present = transcript.lines.count { line in
            line.attachment.map { export.fileSize(of: $0) != nil } ?? false
        }
        mediaPresent = present
        mediaMissing = transcript.lines.count { $0.attachment != nil || $0.isOmittedMedia || Self.isLeftOut($0) } - present
        possibleDateOrders = transcript.possibleDateOrders
        dateOrder = transcript.dateOrder
        setDates(timeZone: suggestion.timeZone)
    }

    /// `image omitted` and the like.
    private static func isLeftOut(_ line: PhoneExportLine) -> Bool {
        line.attachment == nil && !line.isOmittedMedia && line.kind.isMedia
    }
}

/// Guesses the number, the chat and which participant is the user.
private struct ExportGuesser {
    private static let selfNames: Set<String> = ["you", "أنت", "انت"]
    private static let groupNotes = ["created group", "created this group", "added you", "أنشأ المجموعة", "أنشأ مجموعة", "أضافك"]

    private let store: ArchiveStore
    private let accounts: [AccountSummary]
    private let owners: [(account: AccountID, name: String)]
    private var directories: [AccountID: ExportDirectory] = [:]
    private var commonParticipant: String?
    /// Saved names that hold `: `, which a line alone cannot be split by.
    let knownNames: [String]

    init(store: ArchiveStore) throws {
        self.store = store
        accounts = try store.accounts()
        owners = try store.phoneExportOwnerNames()
        for account in accounts { directories[account.id] = try store.phoneExportDirectory(account: account.id) }
        let saved = directories.values.flatMap { $0.contacts.compactMap(\.name) + $0.chats.map(\.name) }
        knownNames = saved.filter { $0.contains(": ") } + owners.map(\.name)
    }

    /// The one name that wrote in every chat given at once is most likely the user.
    mutating func noteCommonParticipant(_ all: [[String]]) {
        guard all.count > 1 else { return }
        var common = Set(all[0])
        for names in all.dropFirst() { common.formIntersection(names) }
        commonParticipant = common.count == 1 ? common.first : nil
    }

    func preview(_ export: PhoneExport, _ transcript: PhoneExportTranscript, timeZone: TimeZone) throws -> PhoneExportPreview {
        let names = transcript.participants
        let hint = transcript.titleHint.flatMap { Self.selfNames.contains($0.lowercased()) ? nil : $0 }
        let title = export.fileChatName ?? hint
        let ownEvidence = evidence(names)
        var owner = ownEvidence?.name
        let others = names.filter { $0 != owner }
        let name = title.map { title in
            // The sender's spelling keeps what a file name cannot hold.
            names.first { $0 != owner && ExportText.nameKey($0) == ExportText.nameKey(title) } ?? title
        } ?? (others.count == 1 ? others[0] : others.sorted().joined(separator: ", ").nonEmpty ?? "Imported chat")

        var isGroup = looksLikeGroup(transcript, name: name, hasTitle: title != nil)
        if !isGroup, directories.values.allSatisfy({ $0.matches(name: name, isGroup: false).isEmpty }),
           directories.values.contains(where: { !$0.matches(name: name, isGroup: true).isEmpty }) {
            isGroup = true
        }
        if owner == nil, !isGroup {
            let rest = names.filter { ExportText.nameKey($0) != ExportText.nameKey(name) }
            if title != nil, rest.count == 1 { owner = rest[0] }
        }
        if owner == nil, let commonParticipant, names.contains(commonParticipant),
           ExportText.nameKey(commonParticipant) != ExportText.nameKey(name) {
            owner = commonParticipant
        }

        let withChat = accounts.filter { account in
            directories[account.id]?.matches(name: name, isGroup: isGroup).isEmpty == false
        }
        let account = ownEvidence?.account ?? (withChat.count == 1 ? withChat[0].id : nil)
            ?? (accounts.count == 1 ? accounts[0].id : nil)
        let matches = account.flatMap { directories[$0] }?.matches(name: name, isGroup: isGroup) ?? []
        let suggestion = PhoneExportChoices(
            account: account, chatID: matches.count == 1 ? matches[0].id : nil, chatName: name, ownerName: owner,
            dateOrder: transcript.dateOrder, timeZone: timeZone)
        return PhoneExportPreview(export: export, transcript: transcript, chatName: name, isGroup: isGroup,
                                  suggestion: suggestion, matches: matches)
    }

    /// A participant who is known to be the user, and the number that says so.
    private func evidence(_ names: [String]) -> (name: String, account: AccountID?)? {
        if let you = names.first(where: { Self.selfNames.contains($0.lowercased()) }) { return (you, nil) }
        for name in names {
            let key = ExportText.nameKey(name)
            if let account = accounts.first(where: { $0.id.rawValue == key }) { return (name, account.id) }
            if let account = accounts.first(where: { $0.label.map(ExportText.nameKey) == key }) { return (name, account.id) }
        }
        for name in names {
            let used = Set(owners.filter { ExportText.nameKey($0.name) == ExportText.nameKey(name) }.map(\.account))
            if !used.isEmpty { return (name, used.count == 1 ? used.first : nil) }
        }
        return nil
    }

    private func looksLikeGroup(_ transcript: PhoneExportTranscript, name: String, hasTitle: Bool) -> Bool {
        let names = transcript.participants
        if names.count > 2 { return true }
        let isNoted = transcript.lines.contains { line in
            line.kind == .system && Self.groupNotes.contains { line.text?.lowercased().contains($0) == true }
        }
        if isNoted { return true }
        // Two writers and neither is the chat's title. A number is never a group's title here.
        return hasTitle && names.count == 2 && ExportText.phoneDigits(name) == nil
            && !names.contains { ExportText.nameKey($0) == ExportText.nameKey(name) }
    }
}
