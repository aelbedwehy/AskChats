import AskChatsCore
import SwiftUI

/// Delete one chat, or everything of a number before a date, after showing what that is.
struct DeleteSheet: View {
    let model: AppModel
    @Bindable var deletion: DeletionModel

    var body: some View {
        VStack(spacing: Theme.Spacing.l) {
            if model.environment.isDemo { DemoBadge() }
            VStack(spacing: Theme.Spacing.xs) {
                Text(Strings.Delete.title).font(.title3.weight(.semibold))
                Text(model.name(deletion.account)).foregroundStyle(.secondary)
            }
            choices
            found
            Text(Strings.Question.untouched)
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button(Strings.App.cancel, role: .cancel) { model.deletion = nil }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button(Strings.Delete.confirm, role: .destructive) {
                    Task { await model.finishDeleting(deletion) }
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .disabled(!deletion.canDelete)
            }
            .controlSize(.large)
        }
        .padding(Theme.Spacing.xl)
        .frame(width: Theme.Size.sheetWidth)
        .task { await deletion.load() }
        .onChange(of: deletion.request) { Task { await deletion.refresh() } }
    }

    private var choices: some View {
        Grid(alignment: .leading, horizontalSpacing: Theme.Spacing.s, verticalSpacing: Theme.Spacing.s) {
            GridRow {
                Text(Strings.Delete.what).gridColumnAlignment(.trailing)
                Picker(Strings.Delete.what, selection: $deletion.scope) {
                    Text(Strings.Delete.oneChat).tag(DeletionModel.Scope.oneChat)
                    Text(Strings.Delete.beforeDate).tag(DeletionModel.Scope.beforeDate)
                }
                .labelsHidden()
            }
            GridRow {
                switch deletion.scope {
                case .oneChat:
                    Text(Strings.Delete.chat)
                    Picker(Strings.Delete.chat, selection: $deletion.chatID) {
                        Text(Strings.Delete.chooseChat).tag(String?.none)
                        ForEach(deletion.chats) { summary in
                            Text(summary.chat.name).tag(String?.some(summary.id))
                        }
                    }
                    .labelsHidden()
                case .beforeDate:
                    Text(Strings.Delete.date)
                    DatePicker(Strings.Delete.date, selection: $deletion.before, displayedComponents: .date)
                        .labelsHidden()
                }
            }
        }
    }

    @ViewBuilder private var found: some View {
        if let message = deletion.errorMessage {
            Text(message).foregroundStyle(Theme.Colors.deletedMark)
        } else if deletion.request == nil {
            EmptyView()
        } else if let preview = deletion.preview {
            if preview.messages > 0 {
                RemovalPreviewGrid(preview: preview)
            } else {
                Text(Strings.Delete.nothing).foregroundStyle(.secondary)
            }
        } else {
            Text(Strings.Delete.counting).foregroundStyle(.secondary)
        }
    }
}
