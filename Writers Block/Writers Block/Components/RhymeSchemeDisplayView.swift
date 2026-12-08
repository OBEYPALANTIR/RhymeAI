import SwiftUI

struct RhymeSchemeDisplayView: View {
    @Environment(\.appAppearanceStyle) private var appearance
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    // Scales with the caption letters so an accessibility-size letter is not clipped.
    @ScaledMetric(relativeTo: .caption) private var letterColumnWidth = RhymeAITokens.Spacing.md

    let rhymeContext: RhymeContext
    let activeScheme: String

    var body: some View {
        let rows = rhymeSchemeRows(context: rhymeContext, scheme: activeScheme)

        if rows.isEmpty {
            EmptyView()
        } else {
            // Sized to its content (about one scheme cycle): the assistant panel scrolls,
            // and a capped inner scroll view cut the last row in half at
            // accessibility sizes.
            VStack(alignment: .leading, spacing: RhymeAITokens.Spacing.hairline) {
                ForEach(rows.indices, id: \.self) { index in
                    let row = rows[index]
                    let isCurrent = row.isCurrent

                    HStack(spacing: RhymeAITokens.Spacing.sm) {
                        Text(row.letter ?? "")
                            .font(.system(.caption, design: .monospaced))
                            .fontWeight(.bold)
                            .foregroundColor(isCurrent ? appearance.palette.action : appearance.palette.secondaryInk)
                            .frame(width: letterColumnWidth, alignment: .leading)

                        if row.line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && isCurrent {
                            Text("Next line goes here")
                                .font(.system(.caption, design: .monospaced))
                                .italic()
                                .foregroundColor(appearance.palette.secondaryInk)
                        } else {
                            Text(row.line)
                                .font(.system(.caption, design: .monospaced))
                                .foregroundColor(isCurrent ? appearance.palette.primaryInk : appearance.palette.secondaryInk)
                                // Wraps at accessibility sizes instead of truncating.
                                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                                .truncationMode(.tail)
                        }

                        Spacer()
                    }
                    .padding(.vertical, RhymeAITokens.Spacing.hairline)
                    // One element per row, so VoiceOver reads the letter with its line.
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Self.accessibilityLabel(letter: row.letter, line: row.line, isCurrent: isCurrent))
                }
            }
            .padding(RhymeAITokens.Spacing.sm)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(appearance.palette.raisedSurface)
            .clipShape(RoundedRectangle(cornerRadius: RhymeAITokens.Radius.md, style: .continuous))
            .outlineBorder(cornerRadius: RhymeAITokens.Radius.md, lineWidth: RhymeAITokens.Spacing.hairline)
        }
    }

    /// "A, <line>, next line": the letter, the line, and whether it is the line being added.
    static func accessibilityLabel(letter: String?, line: String, isCurrent: Bool) -> String {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = [letter ?? "", trimmed, isCurrent ? "next line" : ""]
        return parts.filter { !$0.isEmpty }.joined(separator: ", ")
    }
}
