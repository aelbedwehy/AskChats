import SwiftUI

/// A slim line at the bottom of the window while a number is being synced.
struct SyncStatusBar: View {
    let model: AppModel

    var body: some View {
        if let activity = model.sync.activity {
            VStack(spacing: 0) {
                Divider()
                HStack(spacing: Theme.Spacing.s) {
                    ProgressView().controlSize(.small).accessibilityHidden(true)
                    Text(model.name(activity.account)).fontWeight(.medium).lineLimit(1)
                    Text(Strings.Sync.step(activity.step))
                        .foregroundStyle(.secondary).monospacedDigit().lineLimit(1)
                    Spacer(minLength: Theme.Spacing.m)
                    if let part = activity.step?.fraction {
                        ProgressView(value: part).frame(width: Theme.Size.statusProgress)
                    }
                }
                .font(.callout)
                .padding(.horizontal, Theme.Spacing.m)
                .padding(.vertical, Theme.Spacing.s)
            }
            .background(.bar)
            .accessibilityElement(children: .combine)
        }
    }
}
