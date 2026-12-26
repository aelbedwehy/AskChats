import AskChatsCore
import SwiftUI

/// What a removal would delete.
struct RemovalPreviewGrid: View {
    let preview: RemovalPreview

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: Theme.Spacing.l, verticalSpacing: Theme.Spacing.xs) {
            row(Strings.Delete.chats, Strings.Status.count(preview.chats))
            row(Strings.Delete.messages, Strings.Status.count(preview.messages))
            if let oldest = preview.oldest { row(Strings.Delete.first, Formatting.longDate(oldest)) }
            if let newest = preview.newest { row(Strings.Delete.last, Formatting.longDate(newest)) }
        }
        .monospacedDigit()
    }

    private func row(_ title: String, _ value: String) -> some View {
        GridRow {
            Text(title).foregroundStyle(.secondary).gridColumnAlignment(.trailing)
            Text(value)
        }
        .accessibilityElement(children: .combine)
    }
}
