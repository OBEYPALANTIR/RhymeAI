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
    func syllableGuideStatusNoteShowsOnlyWhileUnderlinesArePreviewed() {
        #expect(EditorExampleCopy.syllableGuideStatusNote(enabled: false, rhymesEnabled: false) == nil)
        #expect(EditorExampleCopy.syllableGuideStatusNote(enabled: false, rhymesEnabled: true) == nil)
        #expect(EditorExampleCopy.syllableGuideStatusNote(enabled: true, rhymesEnabled: false) == nil)
        #expect(
            EditorExampleCopy.syllableGuideStatusNote(enabled: true, rhymesEnabled: true)
                == "Underlined with Rhyme Families"
        )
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

    @Test
    func dominantHandGlideKeepsMicOnOuterEdgeAndClusterOneWidth() {
        let mic: CGFloat = 30
        let pill: CGFloat = 96
        let spacing: CGFloat = 8

        let left = DominantHandGlide.clusterOffsets(micWidth: mic, pillWidth: pill, spacing: spacing, progress: 0)
        #expect(left.mic == 0)
        #expect(left.pill == mic + spacing)

        let right = DominantHandGlide.clusterOffsets(micWidth: mic, pillWidth: pill, spacing: spacing, progress: 1)
        #expect(right.mic == pill + spacing)
        #expect(right.pill == 0)

        // Mid-glide both stay inside the cluster, and spring overshoot never pushes past either edge.
        let clusterWidth = mic + spacing + pill
        for progress: CGFloat in [-0.05, 0.25, 0.5, 0.75, 1.05] {
            let offsets = DominantHandGlide.clusterOffsets(micWidth: mic, pillWidth: pill, spacing: spacing, progress: progress)
            #expect((0...(clusterWidth - mic)).contains(offsets.mic))
            #expect((0...(clusterWidth - pill)).contains(offsets.pill))
        }

        #expect(DominantHandGlide.offset(available: 300, child: 134, progress: 0) == 0)
        #expect(DominantHandGlide.offset(available: 300, child: 134, progress: 1.05) == 166)
        #expect(DominantHandGlide.offset(available: 100, child: 134, progress: 1) == 0)
    }
}
