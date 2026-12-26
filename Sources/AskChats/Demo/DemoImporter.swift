import AskChatsCore
import Foundation

/// Two invented exports and one file that is not one. No file is read.
struct DemoImporter: PhoneImporting {
    func load(_ urls: [URL]) async throws -> ImportBatch {
        let now = Date.now
        func day(_ ago: Int) -> Date { now.addingTimeInterval(TimeInterval(-86_400 * ago)) }
        let adel = ImportItem(
            id: URL(fileURLWithPath: "/demo/WhatsApp Chat - أستاذ عادل.zip"), chatName: "أستاذ عادل", isGroup: false,
            people: [ImportPerson(name: "أستاذ عادل", messageCount: 214), ImportPerson(name: "Nile Print", messageCount: 190)],
            messageCount: 404, firstDate: day(420), lastDate: day(35), filesPresent: 31, filesMissing: 4,
            possibleDateOrders: [.dayMonthYear, .monthDayYear], dateOrder: .dayMonthYear,
            account: DemoNumbers.shop, owner: .unknown, chatID: nil, matches: [])
        let team = ImportItem(
            id: URL(fileURLWithPath: "/demo/WhatsApp Chat with Delivery team.txt"), chatName: "Delivery team",
            isGroup: true,
            people: [ImportPerson(name: "Youssef", messageCount: 812), ImportPerson(name: "Nada", messageCount: 640),
                     ImportPerson(name: "Shop", messageCount: 502)],
            messageCount: 1_954, firstDate: day(700), lastDate: day(3), filesPresent: 0, filesMissing: 0,
            possibleDateOrders: [.dayMonthYear], dateOrder: .dayMonthYear,
            account: DemoNumbers.shop, owner: .name("Shop"), chatID: DemoData.longChatID,
            matches: [ImportChat(id: DemoData.longChatID, name: "Delivery team")])
        return ImportBatch(
            items: [adel, team],
            failures: [ImportFailure(
                fileName: "holiday-photos.zip", message: PhoneExportError.notAnExport.localizedDescription)])
    }

    func reading(_ item: ImportItem, as order: ExportDateOrder) async throws -> ImportItem {
        var changed = item
        changed.dateOrder = order
        return changed
    }

    func matches(for item: ImportItem, account: AccountID) async throws -> [ImportChat] { [] }

    func run(_ item: ImportItem) async throws -> ImportOutcome {
        try await Task.sleep(for: .milliseconds(400))
        return ImportOutcome(
            chatName: item.chatName, added: item.messageCount, updated: 0, alreadySynced: 0,
            filesSaved: item.filesPresent, filesMissing: item.filesMissing)
    }

    func discard() async {}
}
