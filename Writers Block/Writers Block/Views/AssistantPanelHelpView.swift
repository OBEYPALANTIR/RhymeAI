import SwiftUI

enum FeatureLegend {
    case syllables
    case rhymes
    /// Both keys, for the Syllable & Rhyme Guide opened from Settings.
    case all
}

enum FeatureHelp: String, Identifiable {
    case contextTheme
    case targetLine
    case rhymeScheme
    case rhymeDensity
    case complexity
    case wholeSongContext
    case highlightRhymes
    case underlineSyllables
    case stressIPA
    case colorRhymes
    case beatGrid
    case colorKey

    var id: String { rawValue }

    var title: String {
        switch self {
        case .contextTheme: return "Context & Theme"
        case .targetLine: return "Target Line"
        case .rhymeScheme: return "Rhyme Scheme"
        case .rhymeDensity: return "Rhyme Density"
        case .complexity: return "Complexity"
        case .wholeSongContext: return "Whole Song Context"
        case .highlightRhymes: return "Highlight Suggestion Rhymes"
        case .underlineSyllables: return "Syllable Guide"
        case .stressIPA: return "Stress + IPA"
        case .colorRhymes: return "Rhyme Families"
        case .beatGrid: return "Beat Grid"
        case .colorKey: return "Syllable & Rhyme Guide"
        }
    }

    var message: String {
        switch self {
        case .contextTheme:
            return "Adds a short topic or mood that steers the next line. It is sent with every suggestion request, together with the full lyric when Whole Song Context is on. Leave it empty and the assistant works from the lyrics alone."
        case .targetLine:
            return "The earlier line the next suggestion has to rhyme with, picked by your rhyme scheme for the line being added. It is empty when the next line starts a new rhyme sound."
        case .rhymeScheme:
            return "Chooses the pattern the song should follow. Common patterns like AABB pair nearby lines, while Custom lets you type your own letter pattern."
        case .rhymeDensity:
            return "Controls how tightly the suggestion should rhyme. Perfect is strict, Near gives a little room, and Slant is the most flexible."
        case .complexity:
            return "Changes how advanced the suggested lines should be. Simple keeps the language plain with no wordplay, Moderate uses a balanced vocabulary, and Complex asks for clever wordplay and intricate rhymes."
        case .wholeSongContext:
            return "Uses the full current lyric as context so suggestions fit the story, tone, and previous lines. Turning it off uses only the theme and target line."
        case .highlightRhymes:
            return "Highlights rhyme words in suggestions so matching sounds are easier to spot before you insert a line."
        case .underlineSyllables:
            return "Marks words by syllable count. Words carry their syllable color when Rhyme Families is off; when both guides are on, the count moves to an underline."
        case .stressIPA:
            return "Shows dictionary-backed syllable stress and IPA previews for the target line and suggestions. Primary stress is ˈDA, secondary stress is ˌDA, and unstressed syllables are da."
        case .colorRhymes:
            return "Colors identify words that share a rhyme sound. Matching colors belong to the same rhyme family."
        case .beatGrid:
            return "Shows how many beats each line fills at the current BPM. Lines that fit within one bar are normal, tight lines use one extra beat of grace, and overflow lines exceed the bar in red."
        case .colorKey:
            return "Rhyme Families colors words that share a rhyme sound. Syllable Guide marks each word by its syllable count: the word takes the color when Rhyme Families is off, and an underline carries it when both are on."
        }
    }

    var legend: FeatureLegend? {
        switch self {
        case .underlineSyllables: return .syllables
        case .colorRhymes: return .rhymes
        case .colorKey: return .all
        default: return nil
        }
    }
}

struct AssistantProsodyPreviewView: View {
    @Environment(\.appAppearanceStyle) private var appearance
    let text: String
    private var prosody: LineProsody { ProsodyAnalyzer.analyzeLine(text) }

    var body: some View {
        if prosody.syllableCount > 0 {
            VStack(alignment: .leading, spacing: RhymeAITokens.Spacing.hairline) {
                if !prosody.feet.isEmpty {
                    Text(prosody.feet)
                }
                if !prosody.ipa.isEmpty {
                    Text("/\(prosody.ipa)/")
                }
            }
            .font(.caption.monospaced())
            .foregroundStyle(appearance.palette.secondaryInk)
            .lineLimit(3)
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct FeatureHelpSheet: View {
    let help: FeatureHelp
    @Environment(\.dismiss) private var dismiss
    @Environment(\.appAppearanceStyle) private var appearance

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: RhymeAITokens.Spacing.lg) {
                    Text(help.message)
                        .font(.body)
                        .foregroundStyle(appearance.palette.primaryInk)
                        .fixedSize(horizontal: false, vertical: true)

                    switch help.legend {
                    case .syllables:
                        SyllableLegendView()
                    case .rhymes:
                        RhymeLegendView()
                    case .all:
                        RhymeLegendView()
                        SyllableLegendView()
                    case nil:
                        EmptyView()
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(RhymeAITokens.Spacing.md)
            }
            .scrollBounceBehavior(.basedOnSize)
            .background(AppWritingBackground())
            .navigationTitle(help.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

private struct SyllableLegendView: View {
    @Environment(\.appAppearanceStyle) private var appearance

    var body: some View {
        VStack(alignment: .leading, spacing: RhymeAITokens.Spacing.sm) {
            Text("Syllable colors")
                .font(.subheadline.weight(.semibold))

            SyllableLegendRow(color: syllableColor(1), label: "1 syllable")
            SyllableLegendRow(color: syllableColor(2), label: "2 syllables")
            SyllableLegendRow(color: syllableColor(3), label: "3 syllables")
            SyllableLegendRow(color: syllableColor(4), label: "4+ syllables")
        }
        .padding(RhymeAITokens.Spacing.md)
        .liquidGlassSurface(cornerRadius: RhymeAITokens.Radius.md)
    }

    private func syllableColor(_ count: Int) -> Color {
        Color(hex: AppAppearanceStyle.analysisSyllableHexValue(for: count, dark: appearance.usesDarkAnalysisPalette))
    }
}

private struct SyllableLegendRow: View {
    @Environment(\.appAppearanceStyle) private var appearance
    let color: Color
    let label: String

    var body: some View {
        HStack(spacing: RhymeAITokens.Spacing.sm) {
            Capsule()
                .fill(color)
                .frame(width: 28, height: 4)
            Text(label)
                .font(.caption)
                .foregroundStyle(appearance.palette.secondaryInk)
        }
    }
}

private struct RhymeLegendView: View {
    @Environment(\.appAppearanceStyle) private var appearance

    /// All twelve family colors, in the order the highlighter assigns them.
    private var palette: [Color] {
        appearance.analysisRhymeHexValues.map { Color(hex: $0) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: RhymeAITokens.Spacing.sm) {
            Text("Rhyme family colors")
                .font(.subheadline.weight(.semibold))

            Text("Matching colors belong to the same rhyme family. Families take these twelve colors in turn.")
                .font(.caption)
                .foregroundStyle(appearance.palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)

            // Wraps at large type sizes instead of running off the sheet.
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: RhymeAITokens.Spacing.md), spacing: RhymeAITokens.Spacing.xs)],
                alignment: .leading,
                spacing: RhymeAITokens.Spacing.xs
            ) {
                ForEach(Array(palette.enumerated()), id: \.offset) { _, color in
                    Circle()
                        .fill(color)
                        .frame(width: RhymeAITokens.Spacing.md, height: RhymeAITokens.Spacing.md)
                        .overlay(
                            Circle()
                                .strokeBorder(appearance.palette.outline, lineWidth: RhymeAITokens.Spacing.hairline)
                        )
                }
            }
            .accessibilityHidden(true)
        }
        .padding(RhymeAITokens.Spacing.md)
        .liquidGlassSurface(cornerRadius: RhymeAITokens.Radius.md)
    }
}
