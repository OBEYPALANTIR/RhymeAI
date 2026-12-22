import SwiftUI

struct EditorExampleState: Equatable {
    let stateLabel: String
    let caption: String

    var accessibilityValue: String { "\(stateLabel). \(caption)" }
}

enum EditorExampleCopy {
    static let syllableSample = "Ordinary quiet melody in rain"
    static let rhymeSample = "Light in the rain\nNight and refrain"
    static let assistantContextHeading = "Assistant sees"
    static let assistantContextLine = "[Verse 1] Melody in light and rain · [Chorus] …"
    static let assistantStanzaLine = "[Current stanza] Beneath the rain"
    static let assistantSample = "Beneath the rain"
    static let beatGridSampleBpm = 90
    // One type scale for every example: sample lines at `.callout` (Android 16sp),
    // everything around them at `.footnote` (Android 13sp caption).
    static let sampleFont = Font.callout
    static let serifSampleFont = Font.system(.callout, design: .serif)
    static let supportFont = Font.footnote

    private static func toggleState(
        enabled: Bool,
        onCaption: String,
        offCaption: String
    ) -> EditorExampleState {
        EditorExampleState(
            stateLabel: enabled ? "On" : "Off",
            caption: enabled ? onCaption : offCaption
        )
    }

    static func dominantHandState(_ hand: DominantHand) -> EditorExampleState {
        let caption: String = switch hand {
        case .left: "UnBlock, mic, and counts sit on the left."
        case .right: "UnBlock, mic, and counts sit on the right."
        }
        return EditorExampleState(stateLabel: hand.displayName, caption: caption)
    }

    static let oneLinerCapturePrompt = "Say it or type it"
    static let oneLinerListeningLabel = "Listening"

    static func oneLinerInstantActionState(_ action: OneLinerInstantAction) -> EditorExampleState {
        let caption: String = switch action {
        case .keyboard: "Opens One Liners ready to type with the keyboard up."
        case .mic: "Opens One Liners recording right away."
        }
        return EditorExampleState(stateLabel: action.displayName, caption: caption)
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

    /// The header note shows only while the live preview draws underlines instead of colored words.
    static func syllableGuideStatusNote(enabled: Bool, rhymesEnabled: Bool) -> String? {
        enabled && rhymesEnabled ? "Underlined with Rhyme Families" : nil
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

    static func attributedLyrics(
        from text: String,
        spans: [LyricsColorSpan],
        font: Font,
        underlines: Bool = true
    ) -> AttributedString {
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
            if underlines, let underline = span.underline {
                result[range].underlineStyle = Text.LineStyle(pattern: .solid, color: underline)
            }
        }
        return result
    }

    /// Only the underlines of [spans], over invisible text laid out exactly like the sample line.
    static func underlineLayer(from text: String, spans: [LyricsColorSpan], font: Font) -> AttributedString {
        var result = attributedLyrics(from: text, spans: spans, font: font)
        result.foregroundColor = .clear
        return result
    }
}

/// Where the Dominant hand example's counts and UnBlock + mic cluster sit as they glide between
/// Left (progress 0) and Right (progress 1). Matched on Android (`dominantHandClusterOffsets`).
enum DominantHandGlide {
    /// Leading edge of a `child`-wide item `progress` of the way across `available`.
    static func offset(available: CGFloat, child: CGFloat, progress: CGFloat) -> CGFloat {
        max(0, available - child) * min(max(progress, 0), 1)
    }

    /// The mic always ends on the outer edge, crossing beneath the pill; the cluster keeps its width.
    static func clusterOffsets(
        micWidth: CGFloat,
        pillWidth: CGFloat,
        spacing: CGFloat,
        progress: CGFloat
    ) -> (mic: CGFloat, pill: CGFloat) {
        let p = min(max(progress, 0), 1)
        return (mic: (pillWidth + spacing) * p, pill: (micWidth + spacing) * (1 - p))
    }
}

/// Motion for the examples, on the existing tiers: in on the state tier, out on the dismiss tier,
/// and opacity alone under Reduce Motion (where `rhymeAnimation` also turns the animation off).
private enum ExampleMotion {
    /// A secondary row opening beneath an anchored sample line.
    static func revealBelow(reduceMotion: Bool) -> AnyTransition {
        reduceMotion
            ? .opacity
            : .asymmetric(
                insertion: .opacity,
                removal: .opacity.animation(RhymeAITokens.Motion.dismiss)
            )
    }
}

/// Example well spacing, matched on Android (`ExampleBoxPadding` and friends).
private enum ExampleBoxMetrics {
    static let padding: CGFloat = 14
    static let stagePadding: CGFloat = 12
    static let spacing: CGFloat = 10
}

/// Shared anatomy for every Editor & Analysis example: one bordered well with an "Example" header
/// and an optional status note, one preview stage showing the current state, and a caption.
private struct SettingsExampleBox<Content: View>: View {
    @Environment(\.appAppearanceStyle) private var appearance

    let state: EditorExampleState
    let statusNote: String?
    let accessibilityTitle: String
    let accessibilityIdentifier: String
    @ViewBuilder let content: Content

    init(
        state: EditorExampleState,
        statusNote: String? = nil,
        accessibilityTitle: String,
        accessibilityIdentifier: String,
        @ViewBuilder content: () -> Content
    ) {
        self.state = state
        self.statusNote = statusNote
        self.accessibilityTitle = accessibilityTitle
        self.accessibilityIdentifier = accessibilityIdentifier
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: ExampleBoxMetrics.spacing) {
            if let statusNote {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: RhymeAITokens.Spacing.xs) {
                        exampleLabel
                        noteText(statusNote)
                    }
                    VStack(alignment: .leading, spacing: RhymeAITokens.Spacing.xxs) {
                        exampleLabel
                        noteText(statusNote)
                    }
                }
            } else {
                exampleLabel
            }

            content
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(ExampleBoxMetrics.stagePadding)
                .background(
                    appearance.palette.surfaceLow,
                    in: RoundedRectangle(cornerRadius: SettingsMetrics.chipRadius, style: .continuous)
                )
                // Rows opening beneath a sample line stay inside the stage while it grows.
                .clipShape(RoundedRectangle(cornerRadius: SettingsMetrics.chipRadius, style: .continuous))

            // Cross-fades in place; a change in line count eases with the state animation below.
            Text(state.caption)
                .font(EditorExampleCopy.supportFont)
                .foregroundStyle(appearance.palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(.opacity)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(ExampleBoxMetrics.padding)
        .background(
            appearance.palette.canvas,
            in: RoundedRectangle(cornerRadius: SettingsMetrics.fieldRadius, style: .continuous)
        )
        .outlineBorder(cornerRadius: SettingsMetrics.fieldRadius)
        .rhymeAnimation(RhymeAITokens.Motion.state, value: state)
        // One combined element keeps assistive tech concise and prevents sample copy from colliding with toggles.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityTitle)
        .accessibilityValue(state.accessibilityValue)
        .accessibilityIdentifier(accessibilityIdentifier)
    }

    private var exampleLabel: some View {
        Text("Example")
            .font(EditorExampleCopy.supportFont.weight(.medium))
            .foregroundStyle(appearance.palette.secondaryInk)
    }

    private func noteText(_ note: String) -> some View {
        Text(note)
            .font(EditorExampleCopy.supportFont)
            .foregroundStyle(appearance.palette.secondaryInk)
            .fixedSize(horizontal: false, vertical: true)
            .transition(.opacity)
    }
}

private struct LyricsExampleKey: Equatable {
    let rhymeEnabled: Bool
    let syllablesEnabled: Bool
    let dark: Bool
}

private struct LyricsSampleText: View {
    @Environment(\.appAppearanceStyle) private var appearance
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var spans: [LyricsColorSpan] = []
    /// The last spans that drew underlines, kept so switched-off underlines retract along their lines.
    @State private var underlineSpans: [LyricsColorSpan] = []
    @State private var underlineReveal: CGFloat = 0
    /// The first analysis lands without motion; only later switch changes animate.
    @State private var hasLoaded = false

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
            font: EditorExampleCopy.sampleFont,
            underlines: false
        ))
        .foregroundStyle(appearance.palette.primaryInk)
        .lineSpacing(4)
        .fixedSize(horizontal: false, vertical: true)
        // Plain ink and the analysis colours and weights interpolate in place.
        .contentTransition(.interpolate)
        .overlay(alignment: .topLeading) {
            Text(EditorExampleCopy.underlineLayer(
                from: text,
                spans: underlineSpans,
                font: EditorExampleCopy.sampleFont
            ))
            .lineSpacing(4)
            .fixedSize(horizontal: false, vertical: true)
            // Drawn left to right like a pen stroke on the state tier; retracts on the dismiss tier.
            .mask(alignment: .leading) {
                Rectangle().scaleEffect(x: underlineReveal, y: 1, anchor: .leading)
            }
            .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task(id: taskKey) {
            let computed = await LyricsHighlighting.spans(
                text: text,
                rhymeEnabled: rhymeEnabled,
                syllablesEnabled: syllablesEnabled,
                isDark: appearance.usesDarkAnalysisPalette
            )
            guard !Task.isCancelled else { return }
            let underlined = computed.contains { $0.underline != nil }
            if underlined { underlineSpans = computed }
            guard hasLoaded else {
                spans = computed
                underlineReveal = underlined ? 1 : 0
                hasLoaded = true
                return
            }
            withRhymeAnimation(RhymeAITokens.Motion.state, reduceMotion: reduceMotion) {
                spans = computed
            }
            withRhymeAnimation(
                underlined ? RhymeAITokens.Motion.state : RhymeAITokens.Motion.dismiss,
                reduceMotion: reduceMotion
            ) {
                underlineReveal = underlined ? 1 : 0
            }
        }
    }
}

#if !os(macOS)
struct DominantHandExampleBox: View {
    @Environment(\.appAppearanceStyle) private var appearance

    let hand: DominantHand

    var body: some View {
        let state = EditorExampleCopy.dominantHandState(hand)
        let progress: CGFloat = hand == .right ? 1 : 0

        SettingsExampleBox(
            state: state,
            accessibilityTitle: "Dominant hand example",
            accessibilityIdentifier: "editorDominantHandExample"
        ) {
            // Physical left/right stays fixed across locales.
            VStack(alignment: .leading, spacing: RhymeAITokens.Spacing.sm) {
                HandGlideLayout(progress: progress) {
                    Text("14w · 21s")
                        .font(EditorExampleCopy.supportFont)
                        .foregroundStyle(appearance.palette.secondaryInk)
                }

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

                HandGlideLayout(progress: progress) {
                    HandClusterLayout(progress: progress, spacing: RhymeAITokens.Spacing.xs) {
                        miniMicBadge
                        miniUnBlockPill
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .environment(\.layoutDirection, .leftToRight)
            // The counts and the UnBlock + mic cluster glide across the page together.
            .rhymeAnimation(RhymeAITokens.Motion.presentation, value: hand)
        }
    }

    private var miniUnBlockPill: some View {
        Label("UnBlock", systemImage: "pencil")
            .font(EditorExampleCopy.supportFont.weight(.semibold))
            .foregroundStyle(appearance.palette.onAction)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(appearance.palette.action, in: Capsule())
    }

    private var miniMicBadge: some View {
        Image(systemName: "mic.fill")
            .font(EditorExampleCopy.supportFont.weight(.semibold))
            .foregroundStyle(appearance.palette.onAction)
            .frame(width: 30, height: 30)
            .background(appearance.palette.action, in: Circle())
    }
}

/// Places its one subview `progress` of the way across the offered width (0 left, 1 right).
private struct HandGlideLayout: Layout {
    var progress: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let child = subviews.first?.sizeThatFits(.unspecified) ?? .zero
        return CGSize(width: proposal.width ?? child.width, height: child.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let child = subviews.first else { return }
        let size = child.sizeThatFits(.unspecified)
        let x = DominantHandGlide.offset(available: bounds.width, child: size.width, progress: progress)
        child.place(at: CGPoint(x: bounds.minX + x, y: bounds.minY), proposal: ProposedViewSize(size))
    }
}

/// The mic (first subview) and UnBlock pill (second, drawn on top). The mic ends on the outer edge.
private struct HandClusterLayout: Layout {
    var progress: CGFloat
    let spacing: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        guard sizes.count == 2 else { return .zero }
        return CGSize(
            width: sizes[0].width + spacing + sizes[1].width,
            height: max(sizes[0].height, sizes[1].height)
        )
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        guard sizes.count == 2 else { return }
        let offsets = DominantHandGlide.clusterOffsets(
            micWidth: sizes[0].width,
            pillWidth: sizes[1].width,
            spacing: spacing,
            progress: progress
        )
        for (index, x) in [offsets.mic, offsets.pill].enumerated() {
            subviews[index].place(
                at: CGPoint(x: bounds.minX + x, y: bounds.midY),
                anchor: .leading,
                proposal: ProposedViewSize(sizes[index])
            )
        }
    }
}
#endif

/// A compact One Liners capture as it opens: a caret in an empty line with the keyboard up,
/// or a take already listening. Android mirror: `OneLinerInstantActionExampleBox`.
struct OneLinerInstantActionExampleBox: View {
    @Environment(\.appAppearanceStyle) private var appearance
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let action: OneLinerInstantAction

    /// Fixed bar heights (fractions of the tallest) so the waveform reads as speech, not noise.
    private static let waveform: [CGFloat] = [0.35, 0.7, 0.5, 1, 0.6, 0.85, 0.4, 0.65, 0.3]
    private static let waveformHeight: CGFloat = 16

    var body: some View {
        SettingsExampleBox(
            state: EditorExampleCopy.oneLinerInstantActionState(action),
            accessibilityTitle: "One Liners instant action example",
            accessibilityIdentifier: "oneLinerInstantActionExample"
        ) {
            ZStack(alignment: .topLeading) {
                Group {
                    switch action {
                    case .keyboard: keyboardStage
                    case .mic: micStage
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .id(action)
                .transition(reduceMotion
                    ? .opacity
                    : .asymmetric(
                        insertion: .opacity.combined(with: .offset(y: 6)),
                        removal: .opacity.animation(RhymeAITokens.Motion.dismiss)
                    ))
            }
            // The box's state animation cross-fades the two stages.
        }
    }

    private var keyboardStage: some View {
        HStack(spacing: RhymeAITokens.Spacing.sm) {
            HStack(spacing: 2) {
                RoundedRectangle(cornerRadius: 1, style: .continuous)
                    .fill(appearance.palette.primaryInk)
                    .frame(width: 2, height: 18)
                Text(EditorExampleCopy.oneLinerCapturePrompt)
                    .font(EditorExampleCopy.serifSampleFont)
                    .foregroundStyle(appearance.palette.secondaryInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: RhymeAITokens.Spacing.xs)
            Image(systemName: "keyboard")
                .font(EditorExampleCopy.supportFont.weight(.semibold))
                .foregroundStyle(appearance.palette.primaryInk)
        }
    }

    private var micStage: some View {
        HStack(spacing: RhymeAITokens.Spacing.sm) {
            Circle()
                .fill(appearance.palette.recording)
                .frame(width: 10, height: 10)
            HStack(alignment: .center, spacing: 3) {
                ForEach(Self.waveform.indices, id: \.self) { index in
                    Capsule()
                        .fill(appearance.palette.primaryInk.opacity(0.7))
                        .frame(width: 3, height: Self.waveformHeight * Self.waveform[index])
                }
            }
            .frame(height: Self.waveformHeight)
            Text(EditorExampleCopy.oneLinerListeningLabel)
                .font(EditorExampleCopy.supportFont.weight(.medium))
                .foregroundStyle(appearance.palette.primaryInk)
            Spacer(minLength: 0)
        }
        .frame(minHeight: 18)
    }
}

private struct SerifSampleLine: View {
    @Environment(\.appAppearanceStyle) private var appearance

    let text: AttributedString

    init(_ text: AttributedString) { self.text = text }
    init(_ text: String) { self.text = AttributedString(text) }

    var body: some View {
        Text(text)
            .font(EditorExampleCopy.serifSampleFont)
            .foregroundStyle(appearance.palette.primaryInk)
            .fixedSize(horizontal: false, vertical: true)
            // A change of colour or weight on the same words interpolates in place.
            .contentTransition(.interpolate)
    }
}

struct SyllableGuideExampleBox: View {
    let enabled: Bool
    let rhymesEnabled: Bool

    var body: some View {
        SettingsExampleBox(
            state: EditorExampleCopy.syllableGuideState(enabled: enabled, rhymesEnabled: rhymesEnabled),
            statusNote: EditorExampleCopy.syllableGuideStatusNote(enabled: enabled, rhymesEnabled: rhymesEnabled),
            accessibilityTitle: "Syllable Guide example",
            accessibilityIdentifier: "editorSyllableGuideExample"
        ) {
            LyricsSampleText(
                text: EditorExampleCopy.syllableSample,
                rhymeEnabled: enabled && rhymesEnabled,
                syllablesEnabled: enabled
            )
        }
    }
}

struct RhymeFamiliesExampleBox: View {
    let enabled: Bool

    var body: some View {
        SettingsExampleBox(
            state: EditorExampleCopy.rhymeFamiliesState(enabled: enabled),
            accessibilityTitle: "Rhyme Families example",
            accessibilityIdentifier: "editorRhymeFamiliesExample"
        ) {
            LyricsSampleText(
                text: EditorExampleCopy.rhymeSample,
                rhymeEnabled: enabled,
                syllablesEnabled: false
            )
        }
    }
}

struct WholeSongContextExampleBox: View {
    @Environment(\.appAppearanceStyle) private var appearance
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let enabled: Bool

    var body: some View {
        SettingsExampleBox(
            state: EditorExampleCopy.wholeSongContextState(enabled: enabled),
            accessibilityTitle: "Whole Song Context example",
            accessibilityIdentifier: "editorWholeSongContextExample"
        ) {
            // The caption states the rule; the stage shows the context snippet the assistant receives.
            VStack(alignment: .leading, spacing: RhymeAITokens.Spacing.xxs) {
                Text(EditorExampleCopy.assistantContextHeading)
                    .font(EditorExampleCopy.supportFont.weight(.medium))
                    .foregroundStyle(appearance.palette.secondaryInk)
                // Widening the scope lifts the whole-song line in from below; narrowing it settles
                // the stanza line in from above. The heading stays put.
                ZStack(alignment: .topLeading) {
                    Text(enabled ? EditorExampleCopy.assistantContextLine : EditorExampleCopy.assistantStanzaLine)
                        .font(EditorExampleCopy.sampleFont)
                        .foregroundStyle(appearance.palette.primaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .id(enabled)
                        .transition(scopeTransition)
                }
            }
        }
    }

    private var scopeTransition: AnyTransition {
        reduceMotion
            ? .opacity
            : .asymmetric(
                insertion: .opacity.combined(with: .offset(y: enabled ? 6 : -6)),
                removal: .opacity.animation(RhymeAITokens.Motion.dismiss)
            )
    }
}

struct StressIpaExampleBox: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let enabled: Bool

    var body: some View {
        SettingsExampleBox(
            state: EditorExampleCopy.stressIpaState(enabled: enabled),
            accessibilityTitle: "Stress + IPA example",
            accessibilityIdentifier: "editorStressIpaExample"
        ) {
            // The suggestion line stays anchored; stress and IPA open beneath it.
            VStack(alignment: .leading, spacing: 0) {
                SerifSampleLine(EditorExampleCopy.assistantSample)
                if enabled {
                    AssistantProsodyPreviewView(text: EditorExampleCopy.assistantSample)
                        .padding(.top, RhymeAITokens.Spacing.xxs)
                        .transition(ExampleMotion.revealBelow(reduceMotion: reduceMotion))
                }
            }
        }
    }
}

struct HighlightRhymesExampleBox: View {
    @Environment(\.appAppearanceStyle) private var appearance

    let enabled: Bool

    var body: some View {
        SettingsExampleBox(
            state: EditorExampleCopy.highlightRhymesState(enabled: enabled),
            accessibilityTitle: "Highlight Suggestion Rhymes example",
            accessibilityIdentifier: "editorHighlightRhymesExample"
        ) {
            // One line whose end word changes colour in place; "Beneath the " never moves.
            SerifSampleLine(enabled
                ? RhymeMatchText.attributed(
                    EditorExampleCopy.assistantSample,
                    highlight: Color(hex: appearance.analysisRhymeHexValues[4]),
                    font: EditorExampleCopy.serifSampleFont
                )
                : AttributedString(EditorExampleCopy.assistantSample))
        }
    }
}

struct BeatGridExampleBox: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let enabled: Bool

    var body: some View {
        SettingsExampleBox(
            state: EditorExampleCopy.beatGridState(enabled: enabled),
            accessibilityTitle: "Beat Grid example",
            accessibilityIdentifier: "editorBeatGridExample"
        ) {
            // The suggestion line stays anchored; the beat bar and count open beneath it.
            VStack(alignment: .leading, spacing: 0) {
                SerifSampleLine(EditorExampleCopy.assistantSample)
                if enabled, let line = BeatGrid.compute(
                    lyrics: EditorExampleCopy.assistantSample,
                    bpm: EditorExampleCopy.beatGridSampleBpm
                ).lines.first {
                    BeatGridTimingRow(line: line)
                        .padding(.top, RhymeAITokens.Spacing.xxs)
                        .transition(ExampleMotion.revealBelow(reduceMotion: reduceMotion))
                }
            }
        }
    }
}
