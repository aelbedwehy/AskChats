import OldNumberCore
import SwiftUI

struct BubbleView: View {
    let message: Message
    let showsSender: Bool
    let isHighlighted: Bool
    let maxWidth: CGFloat
    @Environment(\.layoutDirection) private var layoutDirection

    private var inner: CGFloat { maxWidth - 2 * Theme.Spacing.m }

    var body: some View {
        BubbleStack(maxWidth: inner) {
            header
            if let quote = quoted {
                QuoteView(text: quote).alignedToTrailing(isTrailing(quote))
            }
            BubbleContent(message: message)
                .alignedToTrailing(isTrailing(message.text))
            footer.alignedToTrailing(true)
        }
        .padding(.horizontal, Theme.Spacing.m)
        .padding(.vertical, Theme.Spacing.s)
        .background(fill, in: shape)
        .overlay(shape.strokeBorder(border, lineWidth: isHighlighted ? 2 : 0.5))
        .contextMenu {
            if let text = message.text {
                Button(Strings.Chat.copy) { Pasteboard.copy(text) }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(accessibilitySummary)
    }

    @ViewBuilder private var header: some View {
        if showsSender, let name = message.senderName ?? message.senderID {
            Text(name)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.Colors.sender(message.senderID ?? name))
                .lineLimit(1)
        }
        if message.isForwarded {
            Label(Strings.Chat.forwarded, systemImage: "arrowshape.turn.up.right")
                .font(.caption.italic())
                .foregroundStyle(.secondary)
        }
    }

    private var footer: some View {
        HStack(spacing: Theme.Spacing.xs) {
            if message.isDeletedAtSource && message.kind != .deleted {
                Label(Strings.Chat.deletedKept, systemImage: "archivebox")
                    .foregroundStyle(Theme.Colors.deletedMark)
            }
            if message.isStarred {
                Image(systemName: "star.fill").accessibilityLabel(Strings.Chat.starred)
            }
            if message.isEdited { Text(Strings.Chat.edited) }
            if let sentAt = message.sentAt { Text(Formatting.time(sentAt)).monospacedDigit() }
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
    }

    private var quoted: String? {
        guard message.quotedStanzaID != nil || message.quotedText != nil else { return nil }
        let text = message.quotedText ?? ""
        return text.isEmpty ? Strings.Chat.quotedUnknown : text
    }

    private func isTrailing(_ text: String?) -> Bool {
        guard let direction = text.flatMap(TextDirection.init(firstStrongIn:)) else { return false }
        return direction.layoutDirection != layoutDirection
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: Theme.Radius.bubble, style: .continuous)
    }

    private var fill: Color {
        message.isFromMe ? Theme.Colors.ownBubble : Theme.Colors.otherBubble
    }

    private var border: Color {
        isHighlighted ? Theme.Colors.highlight : Theme.Colors.bubbleBorder
    }

    private var accessibilitySummary: String {
        let who = message.isFromMe ? Strings.Chat.you : message.senderName ?? ""
        let when = message.sentAt.map { Formatting.time($0) } ?? ""
        return [who, when].filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

struct QuoteView: View {
    let text: String

    var body: some View {
        DirectionalText(text)
            .font(.callout)
            .foregroundStyle(.secondary)
            .lineLimit(3)
            .padding(.horizontal, Theme.Spacing.s)
            .padding(.vertical, Theme.Spacing.xs)
            .padding(.leading, 3)
            .background(Theme.Colors.quoteFill)
            .overlay(alignment: .leading) {
                Theme.Colors.quoteBar.frame(width: 3)
            }
            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.small))
    }
}
