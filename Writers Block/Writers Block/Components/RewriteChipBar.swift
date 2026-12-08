import SwiftUI

struct RewriteChipBar: View {
    @Environment(\.appAppearanceStyle) private var appearance

    var onAction: (RewriteAction) -> Void
    /// When non-nil (single-word selection), the bar shows a leading look-up
    /// button into the Word Inspector. Multi-word selections leave it nil and
    /// the rewrite actions fill the bar.
    var onInspect: (() -> Void)? = nil

    var body: some View {
        // The first row whose padded labels fit whole: equal-width chips, then
        // chips sized to their labels, then (narrow screens, accessibility
        // sizes) a scrolling row that keeps the bar one line tall so it does
        // not cover the lyrics above the keyboard. Labels are never squeezed.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: RhymeAITokens.Spacing.xs) {
                inspectChip
                EqualWidthRow(spacing: RhymeAITokens.Spacing.xs) { actionChips(fill: true) }
            }
            HStack(spacing: RhymeAITokens.Spacing.xs) {
                inspectChip
                actionChips(fill: false)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: RhymeAITokens.Spacing.xs) {
                    inspectChip
                    actionChips(fill: false)
                }
            }
        }
        .padding(RhymeAITokens.Spacing.xs)
        .frame(maxWidth: RhymeAITokens.Layout.accessoryBarMaxWidth)
        // Always one line (the last fallback scrolls), so always the pill.
        .liquidGlassSurface(cornerRadius: RhymeAITokens.Layout.accessoryBarRadius(wraps: false))
        .liquidGlassGroup(spacing: RhymeAITokens.Spacing.sm)
        .accessibilityIdentifier("rewriteChipBar")
    }

    @ViewBuilder
    private var inspectChip: some View {
        if let onInspect {
            Button {
                onInspect()
            } label: {
                Image(systemName: "magnifyingglass")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(appearance.palette.action)
                    .frame(width: RhymeAITokens.Touch.minimum, height: RhymeAITokens.Touch.minimum)
                    .liquidGlassSurface(cornerRadius: RhymeAITokens.Radius.pill, interactive: true)
                    // Make the whole 44pt frame tappable. The bare glyph is
                    // only ~12pt, so taps near its edges fell through to the
                    // text view behind the bar — the look-up appeared dead.
                    .contentShape(Rectangle())
            }
            .buttonStyle(.rhymePress)
            .accessibilityLabel("Look up word")
            .accessibilityIdentifier("inspectAction")
        }
    }

    private func actionChips(fill: Bool) -> some View {
        ForEach(RewriteAction.allCases) { action in
            Button {
                onAction(action)
            } label: {
                Text(action.label)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(appearance.palette.action)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, RhymeAITokens.Rhythm.tight)
                    .frame(maxWidth: fill ? .infinity : nil, minHeight: RhymeAITokens.Touch.minimum)
                    .liquidGlassSurface(cornerRadius: RhymeAITokens.Radius.pill, interactive: true)
            }
            .buttonStyle(.rhymePress)
            .accessibilityIdentifier("rewriteAction_\(action.rawValue)")
        }
    }
}

/// One row of equal-width children. Its ideal width is the widest child's
/// ideal times the count (plus gaps), so `ViewThatFits` only picks it when
/// every label fits whole at that shared width.
struct EqualWidthRow: Layout {
    var spacing: CGFloat

    static func idealWidth(childWidths: [CGFloat], spacing: CGFloat) -> CGFloat {
        guard let widest = childWidths.max() else { return 0 }
        return widest * CGFloat(childWidths.count) + spacing * CGFloat(childWidths.count - 1)
    }

    static func fittedWidth(proposedWidth: CGFloat?, idealWidth: CGFloat) -> CGFloat {
        max(proposedWidth ?? idealWidth, idealWidth)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let ideals = subviews.map { $0.sizeThatFits(.unspecified) }
        let ideal = Self.idealWidth(childWidths: ideals.map(\.width), spacing: spacing)
        return CGSize(
            width: Self.fittedWidth(proposedWidth: proposal.width, idealWidth: ideal),
            height: ideals.map(\.height).max() ?? 0
        )
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard !subviews.isEmpty else { return }
        let width = (bounds.width - spacing * CGFloat(subviews.count - 1)) / CGFloat(subviews.count)
        for (index, subview) in subviews.enumerated() {
            subview.place(
                at: CGPoint(x: bounds.minX + CGFloat(index) * (width + spacing), y: bounds.midY),
                anchor: .leading,
                proposal: ProposedViewSize(width: width, height: bounds.height)
            )
        }
    }
}
