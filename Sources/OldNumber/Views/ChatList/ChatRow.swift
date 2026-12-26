import OldNumberCore
import SwiftUI

struct ChatRow: View {
    let summary: ChatSummary
    var subtitle: String?

    var body: some View {
        HStack(spacing: Theme.Spacing.s) {
            Avatar(chat: summary.chat)
            VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                HStack(alignment: .firstTextBaseline) {
                    Text(summary.chat.name)
                        .font(.body.weight(.medium))
                        .lineLimit(1)
                        .help(summary.chat.name)
                    Spacer(minLength: Theme.Spacing.xs)
                    if let date = summary.lastMessageAt {
                        Text(Formatting.listDate(date, now: .now))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize()
                    }
                }
                HStack(spacing: Theme.Spacing.xs) {
                    if summary.chat.isArchived {
                        Image(systemName: "archivebox").accessibilityLabel(Strings.Chat.archived)
                    }
                    Text(subtitle ?? preview)
                        .lineLimit(1)
                }
                .font(.callout)
                .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, Theme.Spacing.xs)
        .accessibilityElement(children: .combine)
    }

    private var preview: String {
        (summary.lastMessagePreview ?? "").replacingOccurrences(of: "\n", with: " ")
    }
}
