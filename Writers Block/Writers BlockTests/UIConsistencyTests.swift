import SwiftUI
import Testing
@testable import Writers_Block

/// The UI/UX consistency pass: one source for analysis colours, honest badge
/// and count wording, and the small policies the shared chrome helpers follow.
struct UIConsistencyTests {
    @Test
    func analysisColorsComeFromOneSource() {
        for style in AppAppearanceStyle.allCases {
            let dark = style.usesDarkAnalysisPalette
            #expect(style.analysisRhymeHexValues == AppAppearanceStyle.analysisRhymeHexValues(dark: dark))
            #expect(style.analysisSyllableHexValues == AppAppearanceStyle.analysisSyllableHexValues(dark: dark))
            #expect(style.analysisRhymeHexValues.count == 12)
            #expect(style.analysisSyllableHexValues.count == 4)
            // 1, 2, 3 syllables take their own slot; 4 and more share the last.
            let syllables = style.analysisSyllableHexValues
            #expect(AppAppearanceStyle.analysisSyllableHexValue(for: 1, dark: dark) == syllables[0])
            #expect(AppAppearanceStyle.analysisSyllableHexValue(for: 3, dark: dark) == syllables[2])
            #expect(AppAppearanceStyle.analysisSyllableHexValue(for: 4, dark: dark) == syllables[3])
            #expect(AppAppearanceStyle.analysisSyllableHexValue(for: 9, dark: dark) == syllables[3])
            // A word the counter scores 0 still gets a colour, not a crash.
            #expect(AppAppearanceStyle.analysisSyllableHexValue(for: 0, dark: dark) == syllables[0])
        }
    }

    @Test
    func rhymeFamilyColorIsStableAndFromThePalette() {
        for dark in [false, true] {
            let palette = AppAppearanceStyle.analysisRhymeHexValues(dark: dark)
            for key in ["EY1", "AY1 T", "OW1 N", ""] {
                let color = AppAppearanceStyle.analysisRhymeHexValue(forFamilyKey: key, dark: dark)
                #expect(palette.contains(color))
                #expect(color == AppAppearanceStyle.analysisRhymeHexValue(forFamilyKey: key, dark: dark))
            }
        }
        // The same family keeps its slot across the light and dark palettes.
        let light = AppAppearanceStyle.analysisRhymeHexValues(dark: false)
        let dark = AppAppearanceStyle.analysisRhymeHexValues(dark: true)
        let lightSlot = light.firstIndex(of: AppAppearanceStyle.analysisRhymeHexValue(forFamilyKey: "EY1", dark: false))
        let darkSlot = dark.firstIndex(of: AppAppearanceStyle.analysisRhymeHexValue(forFamilyKey: "EY1", dark: true))
        #expect(lightSlot == darkSlot)
    }

    @Test
    func tierBadgeIsCapitalizedAndSpokenAsARhyme() {
        #expect(suggestionRhymeBadgeAccessibilityLabel(rhymeTier: 3, isHookRepeat: false) == "Slant rhyme")
        #expect(suggestionRhymeBadgeAccessibilityLabel(rhymeTier: 2, isHookRepeat: false) == "Perfect rhyme")
        #expect(suggestionRhymeBadgeAccessibilityLabel(rhymeTier: 1, isHookRepeat: false) == "Near rhyme")
        #expect(suggestionRhymeBadgeAccessibilityLabel(rhymeTier: 0, isHookRepeat: false) == nil)
    }

    @Test
    func syllableCountsReadTheSameEverywhere() {
        #expect(syllableCountBadgeText(12) == "12 syl")
        #expect(syllableCountAccessibilityLabel(12) == "12 syllables")
        #expect(syllableCountAccessibilityLabel(1) == "1 syllable")
        #expect(BeatGridPreviewView.beatsText(3.5) == "3.5")
        #expect(BeatGridLineRow.accessibilityValue(syllables: 12, beats: 3.5, fit: .tight) == "12 syllables, 3.5 beats, tight")
        #expect(BeatGridLineRow.accessibilityValue(syllables: 2, beats: 2, fit: .fits) == "2 syllables, 2.0 beats, fits")
    }

    @Test
    func swipeHintFollowsTheLayoutDirection() {
        let leftToRight = OneLinersView.swipeHint(layoutDirection: .leftToRight)
        let rightToLeft = OneLinersView.swipeHint(layoutDirection: .rightToLeft)
        #expect(leftToRight.hasPrefix("Swipe right to send to a song, swipe left to trash"))
        #expect(rightToLeft.hasPrefix("Swipe left to send to a song, swipe right to trash"))
    }

    @Test
    func rhymeSchemeRowIsOneSpokenElement() {
        #expect(RhymeSchemeDisplayView.accessibilityLabel(letter: "A", line: "Under the moon", isCurrent: false) == "A, Under the moon")
        #expect(RhymeSchemeDisplayView.accessibilityLabel(letter: "B", line: "  ", isCurrent: true) == "B, next line")
        #expect(RhymeSchemeDisplayView.accessibilityLabel(letter: nil, line: "Bridge line", isCurrent: false) == "Bridge line")
    }

    @Test
    func accessoryBarsShareOneWidthAndShape() {
        #expect(RhymeAITokens.Layout.accessoryBarMaxWidth == RhymeAITokens.Layout.assistantReadableWidth)
        #expect(RhymeAITokens.Layout.accessoryBarRadius(wraps: false) == RhymeAITokens.Radius.pill)
        #expect(RhymeAITokens.Layout.accessoryBarRadius(wraps: true) == RhymeAITokens.Radius.xl)
        #expect(RhymeAITokens.Layout.welcomeMaxWidth == 660)
    }

    @Test
    func customBordersStrengthenUnderIncreaseContrast() {
        #expect(OutlineBorderPolicy.usesStrongOutline(colorSchemeContrast: .increased))
        #expect(!OutlineBorderPolicy.usesStrongOutline(colorSchemeContrast: .standard))
    }

    @Test
    func recordingElsewhereNamesTheSong() {
        #expect(FloatingMicButton.recordingElsewhereMessage(songTitle: "Night Drive") == "Recording in \u{201C}Night Drive\u{201D}")
        #expect(RecordingElsewhereToastPolicy.matchesActiveRecording(
            toastProjectId: "song-a",
            isRecording: true,
            activeProjectId: "song-a",
            currentProjectId: "song-b"
        ))
        #expect(!RecordingElsewhereToastPolicy.matchesActiveRecording(
            toastProjectId: "song-a",
            isRecording: false,
            activeProjectId: "song-a",
            currentProjectId: "song-b"
        ))
        #expect(!RecordingElsewhereToastPolicy.matchesActiveRecording(
            toastProjectId: "song-a",
            isRecording: true,
            activeProjectId: "song-a",
            currentProjectId: "song-a"
        ))
        #expect(!RecordingElsewhereToastPolicy.shouldAutoDismiss(isVoiceOverRunning: true))
        #expect(RecordingElsewhereToastPolicy.shouldAutoDismiss(isVoiceOverRunning: false))
    }

    @Test
    func colorKeyHelpShowsBothLegends() {
        #expect(FeatureHelp.colorKey.title == "Syllable & Rhyme Guide")
        #expect(FeatureHelp.colorKey.legend == .all)
        #expect(FeatureHelp.underlineSyllables.title == "Syllable Guide")
        #expect(FeatureHelp.colorRhymes.title == "Rhyme Families")
        #expect(FeatureHelp.highlightRhymes.title == "Highlight Suggestion Rhymes")
    }
}
