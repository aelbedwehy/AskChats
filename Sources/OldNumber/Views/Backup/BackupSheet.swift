import OldNumberCore
import SwiftUI

/// Confirmation, progress and result of one backup.
struct BackupSheet: View {
    let model: AppModel
    let request: BackupRequest

    private var backup: BackupModel { model.backup }

    var body: some View {
        VStack(spacing: Theme.Spacing.l) {
            if model.environment.isDemo { DemoBadge() }
            number
            switch backup.stage {
            case .confirm: confirm
            case .running(let progress): running(progress)
            case .finished(let result): finished(result)
            case .failed(let advice): failed(advice)
            }
        }
        .padding(Theme.Spacing.xl)
        .frame(width: Theme.Size.sheetWidth)
        .interactiveDismissDisabled(backup.stage.isRunning)
    }

    private var number: some View {
        VStack(spacing: Theme.Spacing.xs) {
            if let label = request.label {
                Text(label).font(.headline).foregroundStyle(.secondary)
            }
            Text(PhoneFormat.isolated(request.account))
                .font(.system(size: Theme.Size.phoneFont, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .textSelection(.enabled)
                .accessibilityLabel("\(Strings.Backup.which) \(request.account.rawValue)")
            Text(Strings.Backup.foundIn(place)).font(.callout).foregroundStyle(.secondary)
            Text(Formatting.lastBackup(request.lastBackupAt, now: .now))
                .font(.callout).foregroundStyle(.secondary)
        }
    }

    private var place: String {
        request.source.profileName.map { "\(request.source.appName) · \($0)" } ?? request.source.appName
    }

    private var confirm: some View {
        VStack(spacing: Theme.Spacing.l) {
            Text(Strings.Backup.question).font(.title3.weight(.semibold))
            Text(Strings.Backup.readOnly)
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button(Strings.App.cancel, role: .cancel) { backup.close() }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                // Command-Return, not Return: a sheet opened from a reminder must not be approved by typing.
                Button(Strings.Backup.confirm) {
                    backup.start(approval: BackupApproval(userApproved: request.account))
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.return, modifiers: .command)
                .help(Strings.Backup.confirmHelp)
            }
            .controlSize(.large)
        }
    }

    private func running(_ progress: BackupProgress?) -> some View {
        VStack(spacing: Theme.Spacing.m) {
            Text(Strings.Backup.runningTitle).font(.title3.weight(.semibold))
            if let progress, progress.total > 0 {
                ProgressView(value: Double(min(progress.done, progress.total)), total: Double(progress.total))
                Text(Strings.Backup.progress(done: progress.done, total: progress.total))
                    .font(.callout).monospacedDigit()
            } else {
                ProgressView().controlSize(.small)
                Text(Strings.Backup.preparing).font(.callout)
            }
            Text(Strings.Backup.keepOpen).font(.callout).foregroundStyle(.secondary)
            Button(Strings.Backup.stop) { backup.stop() }
        }
    }

    private func finished(_ result: MergeResult) -> some View {
        VStack(spacing: Theme.Spacing.m) {
            Label(Strings.Backup.finishedTitle, systemImage: "checkmark.circle.fill")
                .font(.title3.weight(.semibold))
                .foregroundStyle(Theme.Colors.accent)
            Text(Formatting.summary(of: result)).multilineTextAlignment(.center)
            Button(Strings.App.done) { backup.close() }
                .keyboardShortcut(.defaultAction)
                .controlSize(.large)
        }
    }

    private func failed(_ advice: FailureAdvice) -> some View {
        VStack(spacing: Theme.Spacing.m) {
            Label(Strings.Backup.failedTitle, systemImage: "exclamationmark.triangle.fill")
                .font(.title3.weight(.semibold))
                .foregroundStyle(Theme.Colors.deletedMark)
            Text(advice.message).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Text(advice.nextStep)
                .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button(Strings.App.done) { backup.close() }.keyboardShortcut(.cancelAction)
                Spacer()
                Button(Strings.Backup.tryAgain) {
                    Task { await model.askToBackUp(request.account) }
                }
            }
            .controlSize(.large)
        }
    }
}
