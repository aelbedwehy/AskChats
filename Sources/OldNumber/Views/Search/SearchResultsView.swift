import OldNumberCore
import SwiftUI

struct SearchResultsView: View {
    let model: AppModel
    @State private var selection: String?

    private var search: SearchModel { model.search }
    private var isCurrent: Bool { search.resultsQuery == search.trimmedQuery }

    var body: some View {
        VStack(spacing: 0) {
            scopePicker
            results
        }
        .task(id: TaskKey(query: search.trimmedQuery, scope: search.scope, account: model.currentAccount)) {
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            await search.run(client: model.client, current: model.currentAccount, all: model.accounts.map(\.id))
        }
        .onChange(of: selection) { _, new in open(new) }
    }

    private struct TaskKey: Equatable {
        var query: String
        var scope: SearchScope
        /// Only matters when searching one number.
        var account: AccountID?
    }

    private var scopePicker: some View {
        Picker(Strings.Search.scope, selection: Bindable(search).scope) {
            Text(Strings.Search.thisNumber).tag(SearchScope.thisNumber)
            Text(Strings.Search.allNumbers).tag(SearchScope.allNumbers)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .padding(Theme.Spacing.s)
    }

    @ViewBuilder private var results: some View {
        if let error = search.errorMessage {
            ContentUnavailableView(
                Strings.App.errorTitle, systemImage: "exclamationmark.triangle", description: Text(error))
        } else if isCurrent && search.chats.isEmpty && search.hits.isEmpty {
            ContentUnavailableView(
                Strings.Empty.noResultsTitle, systemImage: "magnifyingglass",
                description: Text(Strings.Empty.noResultsHelp(search.trimmedQuery)))
        } else {
            list
        }
    }

    private var list: some View {
        List(selection: $selection) {
            if !search.chats.isEmpty {
                Section(Strings.Search.chats) {
                    ForEach(search.chats) { match in
                        ChatRow(summary: match.summary, subtitle: numberName(match.account))
                            .tag("chat:" + match.id)
                    }
                }
            }
            if !search.hits.isEmpty {
                Section(Strings.Search.messages) {
                    ForEach(search.hits) { hit in
                        SearchHitRow(hit: hit, numberName: search.scope == .allNumbers ? numberName(hit.account) : nil)
                            .tag("hit:\(hit.id)")
                    }
                }
            }
        }
        .listStyle(.inset)
    }

    private func numberName(_ account: AccountID) -> String {
        model.summary(account)?.label ?? PhoneFormat.isolated(account)
    }

    private func open(_ tag: String?) {
        if let match = search.chats.first(where: { "chat:" + $0.id == tag }) {
            Task { await model.openMatch(match) }
        } else if let hit = search.hits.first(where: { "hit:\($0.id)" == tag }) {
            Task { await model.openHit(hit) }
        }
    }
}

struct SearchHitRow: View {
    let hit: SearchHit
    var numberName: String?

    private var message: Message { hit.message.message }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
            HStack(alignment: .firstTextBaseline) {
                Text(hit.chat.name).font(.body.weight(.medium)).lineLimit(1)
                Spacer(minLength: Theme.Spacing.xs)
                if let date = message.sentAt {
                    Text(Formatting.listDate(date, now: .now))
                        .font(.caption).foregroundStyle(.secondary).fixedSize()
                }
            }
            Text(excerpt).font(.callout).foregroundStyle(.secondary).lineLimit(2)
            if let numberName {
                Text(numberName).font(.caption).foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, Theme.Spacing.xs)
        .accessibilityElement(children: .combine)
    }

    private var excerpt: String {
        let text = (message.text ?? Strings.Chat.kindName(message.kind))
            .replacingOccurrences(of: "\n", with: " ")
        let sender = message.isFromMe ? Strings.Chat.you : message.senderName
        return sender.map { "\($0): \(text)" } ?? text
    }
}
