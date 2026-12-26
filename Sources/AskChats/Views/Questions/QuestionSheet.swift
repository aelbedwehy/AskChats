import AskChatsCore
import SwiftUI

/// Something an agent asked for. Nothing happens without a click here.
struct QuestionSheet: View {
    let model: AppModel
    let question: AppQuestion
    @State private var chatName: String?

    var body: some View {
        VStack(spacing: Theme.Spacing.l) {
            if model.environment.isDemo { DemoBadge() }
            Text(title)
                .font(.title3.weight(.semibold))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            number
            detail
            buttons
        }
        .padding(Theme.Spacing.xl)
        .frame(width: Theme.Size.sheetWidth)
        .task {
            guard case .remove(let request, _) = question, let chatID = request.chatID else { return }
            chatName = await model.removedChatName(chatID, account: request.account)
        }
    }

    private var account: AccountID {
        switch question {
        case .sync(let account), .automatic(let account): account
        case .remove(let request, _): request.account
        }
    }

    private var title: String {
        switch question {
        case .sync: Strings.Question.sync
        case .automatic: Strings.Question.automatic
        case .remove: Strings.Question.remove
        }
    }

    private var number: some View {
        VStack(spacing: Theme.Spacing.xs) {
            if let label = model.summary(account)?.label {
                Text(label).font(.headline).foregroundStyle(.secondary)
            }
            Text(PhoneFormat.isolated(account))
                .font(.system(size: Theme.Size.phoneFont, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .textSelection(.enabled)
                .accessibilityLabel("\(Strings.Backup.which) \(account.rawValue)")
        }
    }

    @ViewBuilder private var detail: some View {
        switch question {
        case .sync:
            note(Strings.Backup.readOnly)
        case .automatic:
            note(Strings.Mode.automaticHelp)
        case .remove(let request, let preview):
            VStack(spacing: Theme.Spacing.m) {
                Text(Strings.Delete.scope(request.chatID == nil ? nil : chatName ?? Strings.Delete.oneChatName,
                                          before: request.before))
                    .font(.headline)
                    .multilineTextAlignment(.center)
                RemovalPreviewGrid(preview: preview)
                note(Strings.Question.untouched)
            }
        }
    }

    private var buttons: some View {
        HStack {
            Button(refusal, role: .cancel) { answer(false) }
                .keyboardShortcut(.cancelAction)
            Spacer()
            // Command-Return, not Return: a question that appears while the user types must not be approved by it.
            approval
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.return, modifiers: .command)
                .help(Strings.Backup.confirmHelp)
        }
        .controlSize(.large)
    }

    private var refusal: String {
        if case .remove = question { Strings.Question.keep } else { Strings.Question.notNow }
    }

    @ViewBuilder private var approval: some View {
        switch question {
        case .sync:
            Button(Strings.Question.syncConfirm) { answer(true) }
        case .automatic:
            Button(Strings.Mode.confirm) { answer(true) }
        case .remove(_, let preview):
            Button(Strings.Question.delete(preview.messages), role: .destructive) { answer(true) }
                .tint(.red)
        }
    }

    private func answer(_ yes: Bool) {
        Task { await model.answer(question, yes: yes) }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }
}
