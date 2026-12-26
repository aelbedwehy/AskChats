import AskChatsCore
import Foundation

/// Keeps the previews Core made until the user has chosen, then imports them.
actor LivePhoneImporter: PhoneImporting {
    private let store: ArchiveStore
    private let media: MediaFolder
    private var previews: [URL: PhoneExportPreview] = [:]

    init(store: ArchiveStore, media: MediaFolder) {
        self.store = store
        self.media = media
    }

    func load(_ urls: [URL]) async throws -> ImportBatch {
        let batch = try PhoneExportPreview.load(urls, store: store)
        previews = Dictionary(batch.previews.map { ($0.url, $0) }, uniquingKeysWith: { first, _ in first })
        return ImportBatch(
            items: batch.previews.map(Self.item),
            failures: batch.failures.map { ImportFailure(fileName: $0.url.lastPathComponent, message: $0.message) })
    }

    func reading(_ item: ImportItem, as order: ExportDateOrder) async throws -> ImportItem {
        let preview = try preview(item).reading(as: order)
        previews[item.id] = preview
        var changed = item
        changed.dateOrder = order
        changed.firstDate = preview.firstDate
        changed.lastDate = preview.lastDate
        changed.messageCount = preview.messageCount
        return changed
    }

    func matches(for item: ImportItem, account: AccountID) async throws -> [ImportChat] {
        try preview(item).matches(for: account, in: store).map { ImportChat(id: $0.id, name: $0.name) }
    }

    func run(_ item: ImportItem) async throws -> ImportOutcome {
        let choices = PhoneExportChoices(
            account: item.account, chatID: item.chatID, chatName: item.chatName, ownerName: item.owner.name,
            dateOrder: item.dateOrder)
        let result = try PhoneExportImporter.run(try preview(item), choices: choices, store: store, mediaFolder: media)
        return ImportOutcome(
            chatName: item.chatName, added: result.added, updated: result.updated,
            alreadySynced: result.alreadySynced, filesSaved: result.filesSaved, filesMissing: result.filesMissing)
    }

    func discard() async { previews = [:] }

    private func preview(_ item: ImportItem) throws -> PhoneExportPreview {
        guard let preview = previews[item.id] else { throw PhoneExportError.notAnExport }
        return preview
    }

    private static func item(_ preview: PhoneExportPreview) -> ImportItem {
        ImportItem(
            id: preview.url, chatName: preview.chatName, isGroup: preview.isGroup,
            people: preview.participants.map { ImportPerson(name: $0.name, messageCount: $0.messageCount) },
            messageCount: preview.messageCount, firstDate: preview.firstDate, lastDate: preview.lastDate,
            filesPresent: preview.mediaPresent, filesMissing: preview.mediaMissing,
            possibleDateOrders: preview.possibleDateOrders, dateOrder: preview.dateOrder,
            account: preview.suggestion.account,
            owner: preview.suggestion.ownerName.map(ImportOwner.name) ?? .unknown,
            chatID: preview.suggestion.chatID,
            matches: preview.matches.map { ImportChat(id: $0.id, name: $0.name) })
    }
}
