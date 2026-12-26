import SwiftUI

extension NumberState.Tone {
    var color: Color {
        switch self {
        case .good, .busy: Theme.Colors.accent
        case .plain: .secondary
        case .waiting, .problem: Theme.Colors.deletedMark
        }
    }
}

/// A symbol and the state in words. The words say everything; the colour only helps.
struct NumberStateLine: View {
    let state: NumberState
    var lineLimit: Int?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.xs) {
            Image(systemName: state.symbol)
                .imageScale(.small)
                .foregroundStyle(state.tone.color)
                .accessibilityHidden(true)
            Text(state.text)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .lineLimit(lineLimit)
                .fixedSize(horizontal: false, vertical: true)
                .help(state.detail ?? state.text)
        }
    }
}
