import AskChatsCore
import Foundation

/// A mode an agent changed without asking, which it may only do towards more careful.
struct AgentModeChange: Identifiable, Equatable {
    var account: AccountID
    var previous: SyncMode
    var mode: SyncMode
    var id: AccountID { account }
}

/// What can be done with one number.
extension AppModel {
    /// Numbers in an order that does not jump when one of them is synced: the named ones first.
    var numbers: [AccountID] {
        knownAccounts.sorted { first, second in
            let isNamed = (summary(first)?.label != nil, summary(second)?.label != nil)
            if isNamed.0 != isNamed.1 { return isNamed.0 }
            return name(first).localizedStandardCompare(name(second)) == .orderedAscending
        }
    }

    func name(_ account: AccountID) -> String {
        summary(account)?.label ?? PhoneFormat.isolated(account)
    }

    func mode(_ account: AccountID) -> SyncMode { summary(account)?.mode ?? .ask }

    func state(of account: AccountID, now: Date = .now) -> NumberState {
        let isAsked = sync.questions.contains { question in
            if case .sync(account) = question { true } else { false }
        }
        return NumberState.of(
            lastSync: summary(account)?.lastBackupAt, caughtUp: summary(account)?.caughtUpAt,
            progress: sync.progress[account], isAsked: isAsked, now: now)
    }

    /// The place that must be set up before this number can sync, when there is one.
    func placeNeedingSetup(_ account: AccountID) -> Place? {
        guard let place = places.place(for: account, preferring: preferredSource(for: account)),
              places.nextStep(for: place).isSetup else { return nil }
        return place
    }

    var canSyncNow: Bool { currentAccount.map { mode($0) != .never } ?? false }

    /// Automatic numbers start at once; the others are confirmed first.
    func syncNow(_ account: AccountID) async {
        await reload()
        if mode(account) != .never, let place = placeNeedingSetup(account) {
            backup.close()
            await select(.place(place.id))
            return
        }
        switch mode(account) {
        case .never:
            notice = Strings.Mode.offNotice(name(account))
        case .automatic:
            await sync.sync([account], trigger: .user)
        case .ask:
            await askToBackUp(account)
        }
    }

    /// Turning a number automatic is confirmed first; the other modes only make it more careful.
    func choose(_ mode: SyncMode, for account: AccountID) async {
        guard mode != self.mode(account) else { return }
        if mode == .automatic {
            confirmingAutomatic = account
        } else {
            await setMode(mode, for: account)
        }
    }

    func confirmAutomatic(_ account: AccountID) async {
        confirmingAutomatic = nil
        await setMode(.automatic, for: account)
        await sync.sync([account], trigger: .user)
    }

    private func setMode(_ mode: SyncMode, for account: AccountID) async {
        do {
            try await client.setMode(mode, for: account)
            // A question the user has just answered by choosing a mode is not asked again.
            for question in sync.questions where mode == .never {
                if question == .sync(account) || question == .automatic(account) {
                    try await sync.answer(question, yes: false)
                }
            }
        } catch {
            errorMessage = error.localizedDescription
        }
        await reload()
    }

    /// A second change keeps the mode from before the first, which is what Undo should bring back.
    func noteAgentChange(_ account: AccountID, from previous: SyncMode, to mode: SyncMode) {
        let first = agentChanges.first { $0.account == account }?.previous
        agentChanges.removeAll { $0.account == account }
        agentChanges.append(AgentModeChange(account: account, previous: first ?? previous, mode: mode))
    }

    func undo(_ change: AgentModeChange) async {
        dismiss(change)
        await setMode(change.previous, for: change.account)
    }

    func dismiss(_ change: AgentModeChange) { agentChanges.removeAll { $0.id == change.id } }

    func answer(_ question: AppQuestion, yes: Bool) async {
        do {
            if yes, case .remove(let request, _) = question, let chatID = request.chatID {
                removedChatNames[chatID] = await removedChatName(chatID, account: request.account)
            }
            try await sync.answer(question, yes: yes)
            if yes, case .remove(let request, _) = question { closeConversation(of: request.account) }
        } catch {
            errorMessage = error.localizedDescription
        }
        await reload()
    }

    // MARK: Deleting

    func startDeleting(_ account: AccountID, chatID: String? = nil) {
        deletion = DeletionModel(client: client, account: account, chatID: chatID)
    }

    func finishDeleting(_ model: DeletionModel) async {
        let name = model.chatID.flatMap(model.chatName)
        guard await model.delete() else { return }
        if let chatID = model.chatID, let name { removedChatNames[chatID] = name }
        deletion = nil
        closeConversation(of: model.account)
        await reload()
        await reloadRemovals()
    }

    func reloadRemovals() async {
        do {
            removals = try await client.removals()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func restore(_ removal: Removal) async {
        do {
            try await client.restore(removal: removal.id)
        } catch {
            errorMessage = error.localizedDescription
        }
        closeConversation(of: removal.request.account)
        await reload()
        await reloadRemovals()
    }

    /// A chat emptied by a removal is no longer listed, so its name is remembered or worked out.
    func removedChatName(_ chatID: String, account: AccountID) async -> String {
        if let name = removedChatNames[chatID] { return name }
        if let chats = try? await client.chats(account: account), let found = chats.first(where: { $0.id == chatID }) {
            return found.chat.name
        }
        if chatID.hasSuffix("@c.us"), let person = AccountID(jid: chatID) { return PhoneFormat.isolated(person) }
        return chatID.hasSuffix("@g.us") ? Strings.Delete.aGroup : Strings.Delete.oneChat
    }

    // MARK: Exporting

    func export(_ account: AccountID, to url: URL) async {
        work.begin()
        defer { work.end() }
        do {
            try await environment.exportNumber(account, url)
            notice = environment.isDemo ? Strings.Settings.demoTransfer : Strings.Settings.exported
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: First run

    /// A new archive is met with one calm screen, once.
    var showsFirstRun: Bool {
        guard hasLoaded, !firstRunDone else { return false }
        return accounts.allSatisfy { $0.messageCount == 0 && $0.lastBackupAt == nil }
    }

    /// Turns the chosen numbers automatic and starts their first sync. The others stay on "ask".
    func finishFirstRun(automatic: Set<AccountID>) async {
        environment.preferences.setFlag(.firstRunDone)
        firstRunDone = true
        let chosen = numbers.filter(automatic.contains)
        for account in chosen { await setMode(.automatic, for: account) }
        if let first = numbers.first, currentAccount == nil { await select(.account(first)) }
        if !chosen.isEmpty { await sync.sync(chosen, trigger: .user) }
    }
}
