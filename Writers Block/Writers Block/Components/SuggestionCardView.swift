import SwiftUI

func suggestionRhymeBadgeLabel(rhymeTier: Int, isHookRepeat: Bool) -> String? {
    if isHookRepeat { return "Hook" }
    switch rhymeTier {
    case 3: return "Slant"
    case 2: return "Perfect"
    case 1: return "Near"
    default: return nil
    }
}

/// "Slant rhyme", "Hook rhyme": the badge as VoiceOver reads it.
func suggestionRhymeBadgeAccessibilityLabel(rhymeTier: Int, isHookRepeat: Bool) -> String? {
    suggestionRhymeBadgeLabel(rhymeTier: rhymeTier, isHookRepeat: isHookRepeat).map { "\($0) rhyme" }
}

/// "12 syl" on screen, "12 syllables" to VoiceOver.
func syllableCountBadgeText(_ count: Int) -> String { "\(count) syl" }

func syllableCountAccessibilityLabel(_ count: Int) -> String {
    "\(count) \(count == 1 ? "syllable" : "syllables")"
}

struct SuggestionCardView: View {
    @Environment(\.appAppearanceStyle) private var appearance

    let suggestion: String
    /// Rhyme quality tier: 3 = slant, 2 = perfect/multi, 1 = near, 0 = unverified (no badge shown).
    var rhymeTier: Int = 0
    /// True when this is a chorus repeat and the end word matches the hook's established end word.
    var isHookRepeat: Bool = false
    let highlightRhyme: Bool
    var showProsody: Bool = false
    let onUse: () -> Void
    let onKeep: () -> Void
    var isKept: Bool = false

    var body: some View {
        let prosody = ProsodyAnalyzer.analyzeLine(suggestion)
        VStack(alignment: .leading, spacing: RhymeAITokens.Rhythm.related) {
            HStack(alignment: .top, spacing: RhymeAITokens.Rhythm.related) {
                VStack(alignment: .leading, spacing: RhymeAITokens.Rhythm.related) {
                    highlightedText
                        .font(.system(.body, design: .serif))
                        .foregroundStyle(appearance.palette.primaryInk)
                        .lineSpacing(4)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    if showProsody {
                        SuggestionProsodyPreviewView(prosody: prosody)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: RhymeAITokens.Rhythm.tight) {
                    // Monochrome like the syllable badge (Android: neutral surface
                    // pill); the word carries the tier, not a hue.
                    if let badge = tierBadgeLabel {
                        Text(badge)
                            .font(.system(.caption, design: .rounded).weight(.medium))
                            .foregroundStyle(appearance.palette.secondaryInk)
                            .padding(.horizontal, RhymeAITokens.Rhythm.tight)
                            .padding(.vertical, RhymeAITokens.Rhythm.tight)
                            .background(appearance.palette.raisedSurface, in: RoundedRectangle(cornerRadius: RhymeAITokens.Radius.xs, style: .continuous))
                            .accessibilityLabel(suggestionRhymeBadgeAccessibilityLabel(rhymeTier: rhymeTier, isHookRepeat: isHookRepeat) ?? badge)
                    }

                    Text(syllableCountBadgeText(prosody.syllableCount))
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(appearance.palette.secondaryInk)
                        .padding(.horizontal, RhymeAITokens.Rhythm.tight)
                        .padding(.vertical, RhymeAITokens.Rhythm.tight)
                        .background(appearance.palette.raisedSurface, in: RoundedRectangle(cornerRadius: RhymeAITokens.Radius.xs, style: .continuous))
                        .accessibilityLabel(syllableCountAccessibilityLabel(prosody.syllableCount))

                }
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: RhymeAITokens.Rhythm.standard) { suggestionActions }
                    .fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: RhymeAITokens.Rhythm.tight) { suggestionActions }
            }
        }
        .padding(RhymeAITokens.Rhythm.standard)
        .liquidGlassSurface(cornerRadius: RhymeAITokens.Radius.md, fallbackOpacity: 0.06)
    }

    @ViewBuilder
    private var suggestionActions: some View {
        Button(action: onUse) {
            Label("Use line", systemImage: "plus")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(appearance.palette.onSuccess)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, RhymeAITokens.Spacing.md)
                .padding(.vertical, RhymeAITokens.Spacing.xxs)
                .frame(minHeight: RhymeAITokens.Touch.minimum)
                .background(appearance.palette.success, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.rhymePress)
        .accessibilityIdentifier("useSuggestionButton")
        Button(action: onKeep) {
            Label(isKept ? "Kept" : "Keep for later", systemImage: isKept ? "bookmark.fill" : "bookmark")
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: RhymeAITokens.Touch.minimum)
        }
        .disabled(isKept)
        .accessibilityHint(isKept ? "Saved in Song Notebook, Alternates" : "Saves to Song Notebook without changing your lyrics")
        .accessibilityIdentifier("keepSuggestionButton")
    }

    // "hook" overrides "perfect" on chorus repeats.
    private var tierBadgeLabel: String? {
        suggestionRhymeBadgeLabel(rhymeTier: rhymeTier, isHookRepeat: isHookRepeat)
    }

    @ViewBuilder
    private var highlightedText: some View {
        if highlightRhyme {
            // The appearance's violet rhyme colour: the previous fixed pale
            // indigo was about 1.8:1 on the light appearances.
            Text(RhymeMatchText.attributed(suggestion, highlight: Color(hex: appearance.analysisRhymeHexValues[4])))
        } else {
            Text(suggestion)
        }
    }
}

private struct SuggestionProsodyPreviewView: View {
    @Environment(\.appAppearanceStyle) private var appearance
    let prosody: LineProsody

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
