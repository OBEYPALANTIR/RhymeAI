import Foundation
import SwiftUI
import Testing
@testable import Writers_Block

struct SettingsEditorExamplesTests {
    @Test
    func dominantHandStateReflectsSelectedSide() {
        let left = EditorExampleCopy.dominantHandState(.left)
        let right = EditorExampleCopy.dominantHandState(.right)

        #expect(left.badge == "Left")
        #expect(left.caption.contains("left"))
        #expect(right.badge == "Right")
        #expect(right.caption.contains("right"))
    }

    @Test
    func syllableGuideStateReflectsOnOffAndRhymeUnderlines() {
        let off = EditorExampleCopy.syllableGuideState(enabled: false, rhymesEnabled: false)
        let coloredWords = EditorExampleCopy.syllableGuideState(enabled: true, rhymesEnabled: false)
        let underlined = EditorExampleCopy.syllableGuideState(enabled: true, rhymesEnabled: true)

        #expect(off.badge == "Off")
        #expect(off.caption.contains("no syllable marks"))

        #expect(coloredWords.badge == "On")
        #expect(coloredWords.caption.contains("colored by syllable count"))

        #expect(underlined.badge == "On")
        #expect(underlined.caption.contains("underlines"))
    }

    @Test
    func rhymeAndAssistantToggleStatesTrackOnAndOff() {
        #expect(EditorExampleCopy.rhymeFamiliesState(enabled: true).badge == "On")
        #expect(EditorExampleCopy.rhymeFamiliesState(enabled: false).badge == "Off")

        #expect(EditorExampleCopy.wholeSongContextState(enabled: true).badge == "On")
        #expect(EditorExampleCopy.wholeSongContextState(enabled: false).badge == "Off")

        #expect(EditorExampleCopy.stressIpaState(enabled: true).badge == "On")
        #expect(EditorExampleCopy.stressIpaState(enabled: false).badge == "Off")

        #expect(EditorExampleCopy.highlightRhymesState(enabled: true).badge == "On")
        #expect(EditorExampleCopy.highlightRhymesState(enabled: false).badge == "Off")

        let gridOn = EditorExampleCopy.beatGridState(enabled: true)
        #expect(gridOn.badge == "On")
        #expect(gridOn.caption.contains("\(EditorExampleCopy.beatGridSampleBpm) BPM"))
        #expect(EditorExampleCopy.beatGridState(enabled: false).badge == "Off")
    }

    @Test
    func sampleCopyMatchesSyllablesRhymesProsodyAndBeatGrid() async {
        let syllableSpans = await LyricsHighlighting.spans(
            text: EditorExampleCopy.syllableSample,
            rhymeEnabled: false,
            syllablesEnabled: true,
            isDark: false
        )
        #expect(syllableSpans.count == 5)
        let distinctSyllableColors = Set(syllableSpans.compactMap(\.foreground))
        #expect(distinctSyllableColors.count == 4)

        let rhymeSpans = await LyricsHighlighting.spans(
            text: EditorExampleCopy.rhymeSample,
            rhymeEnabled: true,
            syllablesEnabled: false,
            isDark: false
        )
        let distinctRhymeColors = Set(rhymeSpans.compactMap(\.foreground))
        #expect(distinctRhymeColors.count >= 2)

        let grid = BeatGrid.compute(
            lyrics: EditorExampleCopy.assistantSample,
            bpm: EditorExampleCopy.beatGridSampleBpm
        )
        #expect(grid.lines.count == 1)
        #expect(grid.lines[0].syllableCount == 4)
        #expect(grid.lines[0].fit == .fits)

        let prosody = ProsodyAnalyzer.analyzeLine(EditorExampleCopy.assistantSample)
        #expect(prosody.syllableCount == 4)
        #expect(!prosody.feet.isEmpty)
        #expect(!prosody.ipa.isEmpty)
    }
}
