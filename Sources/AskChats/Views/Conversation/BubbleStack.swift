import SwiftUI

/// Marks a part of a bubble that reads in the other direction from the layout around it.
private struct TrailingPartKey: LayoutValueKey {
    static let defaultValue = false
}

extension View {
    func alignedToTrailing(_ isTrailing: Bool) -> some View {
        layoutValue(key: TrailingPartKey.self, value: isTrailing)
    }
}

/// A vertical stack that is only as wide as its widest part, and lets each part pick its own side.
struct BubbleStack: Layout {
    var maxWidth: CGFloat
    var spacing = Theme.Spacing.xs

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = measure(subviews)
        let width = sizes.map(\.width).max() ?? 0
        let height = sizes.map(\.height).reduce(0, +) + spacing * CGFloat(max(0, sizes.count - 1))
        return CGSize(width: min(width, maxWidth), height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for (subview, size) in zip(subviews, measure(subviews)) {
            let isTrailing = subview[TrailingPartKey.self]
            subview.place(
                at: CGPoint(x: isTrailing ? bounds.maxX : bounds.minX, y: y),
                anchor: isTrailing ? .topTrailing : .topLeading,
                proposal: ProposedViewSize(width: size.width, height: size.height))
            y += size.height + spacing
        }
    }

    private func measure(_ subviews: Subviews) -> [CGSize] {
        subviews.map { $0.sizeThatFits(ProposedViewSize(width: maxWidth, height: nil)) }
    }
}
