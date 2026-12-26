import AskChatsCore
import SwiftUI

/// A number in the sidebar: name, state and mode.
struct NumberRow: View {
    let model: AppModel
    let account: AccountID

    var body: some View {
        let mode = model.mode(account)
        let label = model.summary(account)?.label
        HStack(alignment: .top, spacing: Theme.Spacing.xs) {
            VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                Text(label ?? PhoneFormat.isolated(account))
                    .font(.body.weight(.medium))
                    .lineLimit(1)
                if label != nil {
                    Text(PhoneFormat.isolated(account)).font(.caption).monospacedDigit()
                }
                // "5 min ago" has to move on while nothing else changes.
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    NumberStateLine(state: model.state(of: account, now: max(context.date, .now)), lineLimit: 2)
                        .font(.caption)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: mode.symbol)
                .font(.caption)
                .foregroundStyle(.secondary)
                .help(mode.title)
                .accessibilityLabel(mode.title)
        }
        .padding(.vertical, Theme.Spacing.xxs)
        .accessibilityElement(children: .combine)
    }
}
