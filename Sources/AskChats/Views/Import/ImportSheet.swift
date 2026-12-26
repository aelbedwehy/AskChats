import AskChatsCore
import SwiftUI

/// The chats read from the phone's exports, to check and correct before importing.
struct ImportSheet: View {
    let model: AppModel

    private var importer: ImportModel { model.phoneImport }

    var body: some View {
        VStack(spacing: Theme.Spacing.m) {
            if model.environment.isDemo { DemoBadge() }
            Text(title).font(.title3.weight(.semibold))
            switch importer.stage {
            case .reading:
                waiting(Strings.Import.reading)
            case .choosing:
                choosing
            case .importing(let done, let total):
                VStack(spacing: Theme.Spacing.s) {
                    ProgressView(value: Double(done), total: Double(max(total, 1)))
                    Text(Strings.Import.importing(done, of: total)).monospacedDigit()
                }
                .padding(.vertical, Theme.Spacing.l)
            case .finished(let outcomes):
                finished(outcomes)
            }
        }
        .padding(Theme.Spacing.l)
        .frame(width: Theme.Size.importWidth)
    }

    private var title: String {
        if case .finished = importer.stage { Strings.Import.finished } else { Strings.Import.title }
    }

    private func waiting(_ text: String) -> some View {
        VStack(spacing: Theme.Spacing.s) {
            ProgressView().controlSize(.small)
            Text(text)
        }
        .padding(.vertical, Theme.Spacing.xl)
    }

    private var choosing: some View {
        VStack(spacing: Theme.Spacing.m) {
            Form {
                ForEach(importer.items) { item in
                    ImportItemSection(model: model, item: item)
                }
                problems
            }
            .formStyle(.grouped)
            .frame(height: Theme.Size.importListHeight)
            HStack {
                Button(Strings.App.cancel, role: .cancel) { Task { await importer.close() } }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                if !importer.canImport, !importer.items.isEmpty {
                    Text(Strings.Import.answerAll).font(.callout).foregroundStyle(.secondary)
                }
                Button(Strings.Import.start) { Task { await importer.start() } }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!importer.canImport)
            }
        }
    }

    @ViewBuilder private var problems: some View {
        if !importer.failures.isEmpty {
            Section(Strings.Import.problems) {
                ForEach(Array(importer.failures.enumerated()), id: \.offset) { _, failure in
                    VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                        Text(failure.fileName).font(.callout.weight(.medium))
                        Text(failure.message).font(.callout).foregroundStyle(Theme.Colors.deletedMark)
                    }
                    .textSelection(.enabled)
                }
            }
        }
    }

    private func finished(_ outcomes: [ImportOutcome]) -> some View {
        VStack(spacing: Theme.Spacing.m) {
            Form {
                if outcomes.isEmpty {
                    Text(Strings.Import.nothing)
                }
                ForEach(Array(outcomes.enumerated()), id: \.offset) { _, outcome in
                    VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                        DirectionalText(outcome.chatName).font(.headline)
                        Text(Strings.Import.outcome(outcome)).font(.callout).foregroundStyle(.secondary)
                    }
                }
                problems
            }
            .formStyle(.grouped)
            .frame(height: Theme.Size.importListHeight)
            Button(Strings.App.done) { Task { await importer.close() } }
                .keyboardShortcut(.defaultAction)
                .controlSize(.large)
        }
    }
}
