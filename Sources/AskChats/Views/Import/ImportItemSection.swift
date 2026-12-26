import AskChatsCore
import SwiftUI

/// One export: what was found, and the answers that can be corrected.
struct ImportItemSection: View {
    let model: AppModel
    let item: ImportItem
    @State private var typing = false
    @State private var typed = ""

    private var importer: ImportModel { model.phoneImport }

    var body: some View {
        Section {
            header
            Picker(Strings.Import.number, selection: number) {
                if item.account == nil, !typing {
                    Text(Strings.Import.chooseNumber).tag(Choice.none)
                }
                ForEach(accounts, id: \.self) { account in
                    Text(title(account)).tag(Choice.account(account))
                }
                Text(Strings.Import.anotherNumber).tag(Choice.other)
            }
            if typing {
                TextField(Strings.Import.numberField, text: $typed)
                    .onChange(of: typed) { _, text in
                        Task { await importer.setAccount(ImportModel.account(typed: text), for: item.id) }
                    }
            }
            Picker(Strings.Import.chat, selection: chat) {
                Text(Strings.Import.automaticChat).tag(String?.none)
                ForEach(item.matches) { match in
                    Text(match.name).tag(String?.some(match.id))
                }
            }
            Picker(Strings.Import.owner, selection: owner) {
                if item.owner == .unknown {
                    Text(Strings.Import.chooseOwner).tag(ImportOwner.unknown)
                }
                ForEach(item.people, id: \.name) { person in
                    Text(Strings.Import.person(person.name, person.messageCount)).tag(ImportOwner.name(person.name))
                }
                Text(Strings.Import.wroteNothing).tag(ImportOwner.wroteNothing)
            }
            if orders.count > 1 {
                Picker(Strings.Import.dateOrder, selection: dateOrder) {
                    ForEach(orders, id: \.self) { order in
                        Text(Strings.Import.order(order)).tag(order)
                    }
                }
            }
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                DirectionalText(item.chatName).font(.headline)
                Text(summary).font(.callout).foregroundStyle(.secondary).monospacedDigit()
                Text(item.fileName).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            }
            Spacer()
            Button(Strings.Import.remove) { importer.remove(item.id) }
                .controlSize(.small)
                .accessibilityLabel("\(Strings.Import.remove) \(item.chatName)")
        }
    }

    private var summary: String {
        [
            Strings.Chat.messageCount(item.messageCount), Strings.Import.dates(item.firstDate, item.lastDate),
            Strings.Import.files(present: item.filesPresent, missing: item.filesMissing),
        ]
        .filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// No order fits every date in a broken export; then all are offered.
    private var orders: [ExportDateOrder] {
        item.possibleDateOrders.isEmpty ? ExportDateOrder.allCases : item.possibleDateOrders
    }

    private enum Choice: Hashable {
        case none, account(AccountID), other
    }

    private var accounts: [AccountID] {
        let known = model.numbers
        guard let chosen = item.account, !typing, !known.contains(chosen) else { return known }
        return known + [chosen]
    }

    private func title(_ account: AccountID) -> String {
        let number = PhoneFormat.isolated(account)
        return model.summary(account)?.label.map { "\($0) · \(number)" } ?? number
    }

    private var number: Binding<Choice> {
        Binding(
            get: { typing ? .other : item.account.map(Choice.account) ?? .none },
            set: { choice in
                typing = choice == .other
                let account: AccountID? = if case .account(let id) = choice { id } else { nil }
                typed = ""
                Task { await importer.setAccount(account, for: item.id) }
            })
    }

    private var chat: Binding<String?> {
        Binding(get: { item.chatID }, set: { importer.setChat($0, for: item.id) })
    }

    private var owner: Binding<ImportOwner> {
        Binding(get: { item.owner }, set: { importer.setOwner($0, for: item.id) })
    }

    private var dateOrder: Binding<ExportDateOrder> {
        Binding(
            get: { item.dateOrder },
            set: { order in Task { await importer.setDateOrder(order, for: item.id) } })
    }
}
