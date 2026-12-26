import AskChatsCore
import Foundation
import Observation

/// Import of chats exported from the phone: read, let the user correct, then write.
@MainActor @Observable
final class ImportModel {
    enum Stage: Equatable {
        case reading
        case choosing
        case importing(done: Int, total: Int)
        case finished([ImportOutcome])
    }

    private(set) var isPresented = false
    private(set) var stage = Stage.reading
    private(set) var items: [ImportItem] = []
    private(set) var failures: [ImportFailure] = []

    @ObservationIgnored var onFinish: () async -> Void = {}

    private let importer: any PhoneImporting
    private let work: WorkTracker

    init(importer: any PhoneImporting, work: WorkTracker) {
        self.importer = importer
        self.work = work
    }

    var isWorking: Bool {
        switch stage {
        case .reading, .importing: true
        case .choosing, .finished: false
        }
    }

    /// Every chat needs a number and an answer to "Which one is you?".
    var canImport: Bool { stage == .choosing && !items.isEmpty && items.allSatisfy(Self.isComplete) }

    /// A number typed for a phone that was lost or is not on this Mac, in any digits and spacing.
    static func account(typed text: String) -> AccountID? {
        AccountID(rawValue: text.compactMap(\.wholeNumberValue).map(String.init).joined())
    }

    static func isComplete(_ item: ImportItem) -> Bool { item.account != nil && item.owner != .unknown }

    func open(_ urls: [URL]) async {
        guard !(isPresented && isWorking) else { return }
        isPresented = true
        stage = .reading
        items = []
        failures = []
        work.begin()
        defer { work.end() }
        do {
            let batch = try await importer.load(urls)
            items = batch.items
            failures = batch.failures
        } catch {
            failures = [ImportFailure(fileName: "", message: error.localizedDescription)]
        }
        stage = .choosing
    }

    func setAccount(_ account: AccountID?, for id: ImportItem.ID) async {
        guard let index = index(id), items[index].account != account else { return }
        items[index].account = account
        // A chat of the old number means nothing on the new one.
        items[index].chatID = nil
        items[index].matches = []
        guard let account else { return }
        let item = items[index]
        let matches = (try? await importer.matches(for: item, account: account)) ?? []
        if let index = self.index(id), items[index].account == account { items[index].matches = matches }
    }

    func setChat(_ chatID: String?, for id: ImportItem.ID) {
        if let index = index(id) { items[index].chatID = chatID }
    }

    func setOwner(_ owner: ImportOwner, for id: ImportItem.ID) {
        if let index = index(id) { items[index].owner = owner }
    }

    func setDateOrder(_ order: ExportDateOrder, for id: ImportItem.ID) async {
        guard let index = index(id), items[index].dateOrder != order else { return }
        do {
            let changed = try await importer.reading(items[index], as: order)
            guard let index = self.index(id) else { return }
            // Keep the other answers; only what the reading changes is taken over.
            items[index].dateOrder = changed.dateOrder
            items[index].firstDate = changed.firstDate
            items[index].lastDate = changed.lastDate
            items[index].messageCount = changed.messageCount
        } catch {
            failures.append(ImportFailure(fileName: items[index].fileName, message: error.localizedDescription))
        }
    }

    func remove(_ id: ImportItem.ID) {
        items.removeAll { $0.id == id }
    }

    /// Imports one chat after the other; one that fails does not stop the rest.
    func start() async {
        guard canImport else { return }
        let chosen = items
        var done: [ImportOutcome] = []
        work.begin()
        defer { work.end() }
        for (position, item) in chosen.enumerated() {
            stage = .importing(done: position, total: chosen.count)
            do {
                done.append(try await importer.run(item))
            } catch {
                failures.append(ImportFailure(fileName: item.fileName, message: error.localizedDescription))
            }
        }
        items = []
        await onFinish()
        stage = .finished(done)
    }

    func close() async {
        guard !isWorking else { return }
        isPresented = false
        items = []
        failures = []
        await importer.discard()
    }

    private func index(_ id: ImportItem.ID) -> Int? { items.firstIndex { $0.id == id } }
}
