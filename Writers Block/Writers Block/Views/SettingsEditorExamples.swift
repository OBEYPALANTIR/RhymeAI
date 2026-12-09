import SwiftUI

struct EditorExampleState: Equatable {
    let badge: String
    let caption: String
}

enum EditorExampleCopy {
    static let syllableSample = "Ordinary quiet melody in rain"
    static let rhymeSample = "Light in the rain\nNight and refrain"
    static let assistantContextLine = "[Verse 1] Melody in light and rain · [Chorus] …"
    static let assistantSample = "Beneath the rain"
    static let beatGridSampleBpm = 90

    private static func toggleState(
        enabled: Bool,
        onCaption: String,
        offCaption: String
    ) -> EditorExampleState {
        EditorExampleState(
            badge: enabled ? "On" : "Off",
            caption: enabled ? onCaption : offCaption
        )
    }

    static func dominantHandState(_ hand: DominantHand) -> EditorExampleState {
        let badge = hand.displayName
        let caption: String = switch hand {
        case .left: "UnBlock, mic, and counts sit on the left."
        case .right: "UnBlock, mic, and counts sit on the right."
        }
        return EditorExampleState(badge: badge, caption: caption)
    }

    static func syllableGuideState(enabled: Bool, rhymesEnabled: Bool) -> EditorExampleState {
        toggleState(
            enabled: enabled,
            onCaption: rhymesEnabled
                ? "Colored syllable underlines beneath words."
                : "Words colored by syllable count (1–4+).",
            offCaption: "Plain lyrics with no syllable marks."
        )
    }

    static func rhymeFamiliesState(enabled: Bool) -> EditorExampleState {
        toggleState(
            enabled: enabled,
            onCaption: "Matching rhyme sounds share a color.",
            offCaption: "Plain lyrics without rhyme family colors."
        )
    }

    static func wholeSongContextState(enabled: Bool) -> EditorExampleState {
        toggleState(
            enabled: enabled,
            onCaption: "Sends full lyric context to the assistant.",
            offCaption: "Sends current stanza and theme only."
        )
    }

    static func stressIpaState(enabled: Bool) -> EditorExampleState {
        toggleState(
            enabled: enabled,
            onCaption: "Shows stress pattern and IPA below each suggestion.",
            offCaption: "Shows suggestion lines without prosody breakdown."
        )
    }

    static func highlightRhymesState(enabled: Bool) -> EditorExampleState {
        toggleState(
            enabled: enabled,
            onCaption: "Highlights the rhyming end word in each suggestion.",
            offCaption: "Plain serif suggestions without end-word highlight."
        )
    }

    static func beatGridState(enabled: Bool) -> EditorExampleState {
        toggleState(
            enabled: enabled,
            onCaption: "Shows beat count, bar fit, and duration at \(beatGridSampleBpm) BPM.",
            offCaption: "Plain suggestions without beat timing bars."
        )
    }

    static func attributedLyrics(from text: String, spans: [LyricsColorSpan], font: Font) -> AttributedString {
        var result = AttributedString(text)
        result.font = font
        for span in spans {
            guard let stringRange = Range(span.range, in: text),
                  let lower = AttributedString.Index(stringRange.lowerBound, within: result),
                  let upper = AttributedString.Index(stringRange.upperBound, within: result) else {
                continue
            }
            let range = lower..<upper
            if let foreground = span.foreground {
                result[range].foregroundColor = foreground
                result[range].font = font.weight(.semibold)
            }
            if let underline = span.underline {
                result[range].underlineStyle = Text.LineStyle(pattern: .solid, color: underline)
            }
        }
        return result
    }
}

private struct ExampleStatePill: View {
    @Environment(\.appAppearanceStyle) private var appearance

    let label: String
    let active: Bool

    var body: some View {
        HStack(spacing: 4) {
            if active {
                Image(systemName: "checkmark")
                    .font(.caption.weight(.bold))
            }
            Text(label)
                .font(.caption.weight(active ? .semibold : .medium))
        }
        .foregroundStyle(active ? appearance.palette.onAction : appearance.palette.primaryInk)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(
            active ? appearance.palette.action : appearance.palette.raisedSurface,
            in: Capsule()
        )
    }
}

private struct SettingsOnOffExampleBox<OnContent: View, OffContent: View>: View {
    @Environment(\.appAppearanceStyle) private var appearance
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    let state: EditorExampleState
    let enabled: Bool
    let onStatusNote: String?
    let accessibilityTitle: String
    let accessibilityIdentifier: String
    @ViewBuilder let onContent: OnContent
    @ViewBuilder let offContent: OffContent

    init(
        state: EditorExampleState,
        enabled: Bool,
        onStatusNote: String? = nil,
        accessibilityTitle: String,
        accessibilityIdentifier: String,
        @ViewBuilder onContent: () -> OnContent,
        @ViewBuilder offContent: () -> OffContent
    ) {
        self.state = state
        self.enabled = enabled
        self.onStatusNote = onStatusNote
        self.accessibilityTitle = accessibilityTitle
        self.accessibilityIdentifier = accessibilityIdentifier
        self.onContent = onContent()
        self.offContent = offContent()
    }

    private var dividerColor: Color {
        colorSchemeContrast == .increased ? appearance.palette.outlineStrong : appearance.palette.outline
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: RhymeAITokens.Spacing.xs) {
                ViewThatFits(in: .horizontal) {
                    onHeaderRow
                    VStack(alignment: .leading, spacing: 4) {
                        ExampleStatePill(label: "On", active: enabled)
                        if let onStatusNote {
                            Text(onStatusNote)
                                .font(.caption)
                                .foregroundStyle(appearance.palette.secondaryInk)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                onContent
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(RhymeAITokens.Spacing.sm)

            Rectangle()
                .fill(dividerColor)
                .frame(height: 1)

            VStack(alignment: .leading, spacing: RhymeAITokens.Spacing.xs) {
                ExampleStatePill(label: "Off", active: !enabled)
                offContent
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(RhymeAITokens.Spacing.sm)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            appearance.palette.canvas,
            in: RoundedRectangle(cornerRadius: SettingsMetrics.fieldRadius, style: .continuous)
        )
        .outlineBorder(cornerRadius: SettingsMetrics.fieldRadius)
        .rhymeAnimation(RhymeAITokens.Motion.state, value: state)
        // One combined element keeps assistive tech concise and prevents sample copy from colliding with toggles.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityTitle)
        .accessibilityValue("\(state.badge). \(state.caption)")
        .accessibilityIdentifier(accessibilityIdentifier)
    }

    private var onHeaderRow: some View {
        HStack(spacing: RhymeAITokens.Spacing.xs) {
            ExampleStatePill(label: "On", active: enabled)
            if let onStatusNote {
                Text(onStatusNote)
                    .font(.caption)
                    .foregroundStyle(appearance.palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }
}

private struct LyricsExampleKey: Equatable {
    let rhymeEnabled: Bool
    let syllablesEnabled: Bool
    let dark: Bool
}

private struct LyricsSampleText: View {
    @Environment(\.appAppearanceStyle) private var appearance
    @State private var spans: [LyricsColorSpan] = []

    let text: String
    let rhymeEnabled: Bool
    let syllablesEnabled: Bool

    var body: some View {
        let taskKey = LyricsExampleKey(
            rhymeEnabled: rhymeEnabled,
            syllablesEnabled: syllablesEnabled,
            dark: appearance.usesDarkAnalysisPalette
        )

        Text(EditorExampleCopy.attributedLyrics(
            from: text,
            spans: spans,
            font: .subheadline
        ))
        .foregroundStyle(appearance.palette.primaryInk)
        .lineSpacing(4)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .task(id: taskKey) {
            let computed = await LyricsHighlighting.spans(
                text: text,
                rhymeEnabled: rhymeEnabled,
                syllablesEnabled: syllablesEnabled,
                isDark: appearance.usesDarkAnalysisPalette
            )
            guard !Task.isCancelled else { return }
            spans = computed
        }
    }
}

#if !os(macOS)
struct DominantHandExampleBox: View {
    @Environment(\.appAppearanceStyle) private var appearance

    let hand: DominantHand

    var body: some View {
        let state = EditorExampleCopy.dominantHandState(hand)
        let horizontalAlignment: HorizontalAlignment = hand == .left ? .leading : .trailing

        VStack(alignment: .leading, spacing: RhymeAITokens.Spacing.sm) {
            HStack(spacing: RhymeAITokens.Spacing.xs) {
                Text("Example")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(appearance.palette.secondaryInk)
                Spacer(minLength: 0)
                ExampleStatePill(label: state.badge, active: true)
            }

            // Physical left/right stays fixed across locales; outer well carries the single border.
            VStack(alignment: horizontalAlignment, spacing: RhymeAITokens.Spacing.sm) {
                Text("14w · 21s")
                    .font(.caption)
                    .foregroundStyle(appearance.palette.secondaryInk)

                VStack(alignment: .leading, spacing: 5) {
                    RoundedRectangle(cornerRadius: RhymeAITokens.Radius.xs, style: .continuous)
                        .fill(appearance.palette.raisedSurface)
                        .frame(height: 6)
                        .frame(maxWidth: 190, alignment: .leading)
                    RoundedRectangle(cornerRadius: RhymeAITokens.Radius.xs, style: .continuous)
                        .fill(appearance.palette.raisedSurface.opacity(0.75))
                        .frame(height: 6)
                        .frame(maxWidth: 140, alignment: .leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: 6) {
                    if hand == .left {
                        miniMicBadge
                        miniUnBlockPill
                    } else {
                        miniUnBlockPill
                        miniMicBadge
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: horizontalAlignment == .leading ? .leading : .trailing)
            .padding(RhymeAITokens.Spacing.sm)
            .background(
                appearance.palette.surfaceLow,
                in: RoundedRectangle(cornerRadius: SettingsMetrics.chipRadius, style: .continuous)
            )
            .environment(\.layoutDirection, .leftToRight)

            Text(state.caption)
                .font(.caption)
                .foregroundStyle(appearance.palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(RhymeAITokens.Spacing.sm)
        .background(
            appearance.palette.canvas,
            in: RoundedRectangle(cornerRadius: SettingsMetrics.fieldRadius, style: .continuous)
        )
        .outlineBorder(cornerRadius: SettingsMetrics.fieldRadius)
        .rhymeAnimation(RhymeAITokens.Motion.state, value: state)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Dominant hand example")
        .accessibilityValue("\(state.badge). \(state.caption)")
        .accessibilityIdentifier("editorDominantHandExample")
    }

    private var miniUnBlockPill: some View {
        Label("UnBlock", systemImage: "pencil")
            .font(.caption.weight(.semibold))
            .foregroundStyle(appearance.palette.onAction)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(appearance.palette.action, in: Capsule())
    }

    private var miniMicBadge: some View {
        Image(systemName: "mic.fill")
            .font(.caption.weight(.semibold))
            .foregroundStyle(appearance.palette.onAction)
            .frame(width: 24, height: 24)
            .background(appearance.palette.action, in: Circle())
    }
}
#endif

struct SyllableGuideExampleBox: View {
    @Environment(\.appAppearanceStyle) private var appearance

    let enabled: Bool
    let rhymesEnabled: Bool

    var body: some View {
        let state = EditorExampleCopy.syllableGuideState(enabled: enabled, rhymesEnabled: rhymesEnabled)

        SettingsOnOffExampleBox(
            state: state,
            enabled: enabled,
            onStatusNote: rhymesEnabled ? "Underlined with Rhyme Families" : nil,
            accessibilityTitle: "Syllable Guide example",
            accessibilityIdentifier: "editorSyllableGuideExample"
        ) {
            LyricsSampleText(
                text: EditorExampleCopy.syllableSample,
                rhymeEnabled: rhymesEnabled,
                syllablesEnabled: true
            )
        } offContent: {
            Text(EditorExampleCopy.syllableSample)
                .font(.subheadline)
                .foregroundStyle(appearance.palette.primaryInk)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct RhymeFamiliesExampleBox: View {
    @Environment(\.appAppearanceStyle) private var appearance

    let enabled: Bool

    var body: some View {
        let state = EditorExampleCopy.rhymeFamiliesState(enabled: enabled)

        SettingsOnOffExampleBox(
            state: state,
            enabled: enabled,
            accessibilityTitle: "Rhyme Families example",
            accessibilityIdentifier: "editorRhymeFamiliesExample"
        ) {
            LyricsSampleText(
                text: EditorExampleCopy.rhymeSample,
                rhymeEnabled: true,
                syllablesEnabled: false
            )
        } offContent: {
            Text(EditorExampleCopy.rhymeSample)
                .font(.subheadline)
                .foregroundStyle(appearance.palette.primaryInk)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct WholeSongContextExampleBox: View {
    @Environment(\.appAppearanceStyle) private var appearance

    let enabled: Bool

    var body: some View {
        let state = EditorExampleCopy.wholeSongContextState(enabled: enabled)

        SettingsOnOffExampleBox(
            state: state,
            enabled: enabled,
            accessibilityTitle: "Whole Song Context example",
            accessibilityIdentifier: "editorWholeSongContextExample"
        ) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Sends full song")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(appearance.palette.primaryInk)
                Text(EditorExampleCopy.assistantContextLine)
                    .font(.caption)
                    .foregroundStyle(appearance.palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } offContent: {
            VStack(alignment: .leading, spacing: 2) {
                Text("Current stanza & theme only")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(appearance.palette.primaryInk)
                Text("Earlier verses stay local.")
                    .font(.caption)
                    .foregroundStyle(appearance.palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct StressIpaExampleBox: View {
    @Environment(\.appAppearanceStyle) private var appearance

    let enabled: Bool

    var body: some View {
        let state = EditorExampleCopy.stressIpaState(enabled: enabled)
        let sampleFont = Font.system(.subheadline, design: .serif)

        SettingsOnOffExampleBox(
            state: state,
            enabled: enabled,
            accessibilityTitle: "Stress + IPA example",
            accessibilityIdentifier: "editorStressIpaExample"
        ) {
            VStack(alignment: .leading, spacing: 3) {
                Text(EditorExampleCopy.assistantSample)
                    .font(sampleFont)
                    .foregroundStyle(appearance.palette.primaryInk)
                    .fixedSize(horizontal: false, vertical: true)
                AssistantProsodyPreviewView(text: EditorExampleCopy.assistantSample)
            }
        } offContent: {
            Text(EditorExampleCopy.assistantSample)
                .font(sampleFont)
                .foregroundStyle(appearance.palette.primaryInk)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct HighlightRhymesExampleBox: View {
    @Environment(\.appAppearanceStyle) private var appearance

    let enabled: Bool

    var body: some View {
        let state = EditorExampleCopy.highlightRhymesState(enabled: enabled)
        let sampleFont = Font.system(.subheadline, design: .serif)

        SettingsOnOffExampleBox(
            state: state,
            enabled: enabled,
            accessibilityTitle: "Highlight Suggestion Rhymes example",
            accessibilityIdentifier: "editorHighlightRhymesExample"
        ) {
            Text(RhymeMatchText.attributed(
                EditorExampleCopy.assistantSample,
                highlight: Color(hex: appearance.analysisRhymeHexValues[4]),
                font: sampleFont
            ))
            .font(sampleFont)
            .foregroundStyle(appearance.palette.primaryInk)
            .fixedSize(horizontal: false, vertical: true)
        } offContent: {
            Text(EditorExampleCopy.assistantSample)
                .font(sampleFont)
                .foregroundStyle(appearance.palette.primaryInk)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct BeatGridExampleBox: View {
    @Environment(\.appAppearanceStyle) private var appearance

    let enabled: Bool

    var body: some View {
        let state = EditorExampleCopy.beatGridState(enabled: enabled)
        let sampleFont = Font.system(.subheadline, design: .serif)

        SettingsOnOffExampleBox(
            state: state,
            enabled: enabled,
            accessibilityTitle: "Beat Grid example",
            accessibilityIdentifier: "editorBeatGridExample"
        ) {
            BeatGridPreviewView(
                lyrics: EditorExampleCopy.assistantSample,
                bpm: EditorExampleCopy.beatGridSampleBpm
            )
        } offContent: {
            Text(EditorExampleCopy.assistantSample)
                .font(sampleFont)
                .foregroundStyle(appearance.palette.primaryInk)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
