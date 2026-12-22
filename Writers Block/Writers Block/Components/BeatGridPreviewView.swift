import SwiftUI

// MARK: - Tempo control

/// BPM stepper + slider (40–220) with a tap-tempo button.
struct BeatGridTempoControl: View {
    @Environment(\.appAppearanceStyle) private var appearance
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @Binding var bpm: Int
    /// Rolling tap timestamps (milliseconds since reference) for tap-tempo.
    @State private var tapTimestamps: [TimeInterval] = []

    var body: some View {
        VStack(spacing: RhymeAITokens.Spacing.xs) {
            // At accessibility sizes the readout keeps its own line and the
            // controls drop below it, so neither is squeezed.
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: RhymeAITokens.Spacing.xs) {
                    bpmReadout
                    HStack(spacing: RhymeAITokens.Spacing.sm) {
                        tapButton
                        Spacer(minLength: 0)
                        stepper
                    }
                }
            } else {
                HStack(spacing: RhymeAITokens.Spacing.sm) {
                    bpmReadout
                    Spacer(minLength: RhymeAITokens.Spacing.xs)
                    tapButton
                    stepper
                }
            }

            Slider(value: Binding(
                get: { Double(bpm) },
                set: { bpm = Int($0) }
            ), in: 40...220, step: 1)
            .tint(appearance.palette.action)
            .accessibilityLabel("Tempo")
            .accessibilityValue("\(bpm) BPM")
        }
    }

    /// The tempo as visible text; the stepper below carries it for VoiceOver.
    private var bpmReadout: some View {
        HStack(alignment: .firstTextBaseline, spacing: RhymeAITokens.Spacing.xs) {
            Text("BPM")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(appearance.palette.secondaryInk)
            Text("\(bpm)")
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(appearance.palette.primaryInk)
        }
        .fixedSize()
        .accessibilityHidden(true)
    }

    private var tapButton: some View {
        Button {
            let now = Date().timeIntervalSince1970 * 1000
            let updated = Array((tapTimestamps + [now]).suffix(5))
            tapTimestamps = updated
            if let computed = BeatGrid.tapTempoBpm(timestamps: updated) {
                bpm = computed
            }
        } label: {
            Label("Tap", systemImage: "music.note")
                .font(.caption.weight(.medium))
                .foregroundStyle(appearance.palette.action)
                .frame(minWidth: RhymeAITokens.Touch.minimum, minHeight: RhymeAITokens.Touch.minimum)
        }
        .buttonStyle(.rhymePress)
        .accessibilityLabel("Tap tempo")
    }

    private var stepper: some View {
        Stepper("Tempo", value: $bpm, in: 40...220, step: 1)
            .labelsHidden()
            .fixedSize()
            .accessibilityLabel("Tempo")
            .accessibilityValue("\(bpm) BPM")
    }
}

// MARK: - Per-line preview

/// Renders the beat-grid preview strip for every lyric line.
///
/// Each row shows: truncated line text, a filled-segment bar visualization
/// (colored by fit classification), and a "N syl · M.m beats" label.
///
/// Recomputes only when `lyrics` or `bpm` change — same lazy let idiom
/// used elsewhere in the assistant panel.
struct BeatGridPreviewView: View {
    let lyrics: String
    let bpm: Int

    static func beatsText(_ beats: Double) -> String {
        String(format: "%.1f", beats)
    }

    var body: some View {
        let grid = BeatGrid.compute(lyrics: lyrics, bpm: bpm)
        if grid.lines.isEmpty { return AnyView(EmptyView()) }

        return AnyView(
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(grid.lines.enumerated()), id: \.offset) { _, line in
                    BeatGridLineRow(line: line)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        )
    }
}

// MARK: - Row

struct BeatGridLineRow: View {
    @Environment(\.appAppearanceStyle) private var appearance
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let line: BeatGrid.LineResult

    @ViewBuilder
    private var rowContent: some View {
        // At accessibility sizes the line keeps the full width and its bars and
        // count sit below it.
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: RhymeAITokens.Spacing.xxs) {
                lineText
                BeatGridTimingRow(line: line, fillsWidth: true)
            }
        } else {
            HStack(spacing: RhymeAITokens.Spacing.xs) {
                lineText
                    .frame(maxWidth: .infinity, alignment: .leading)
                BeatGridTimingRow(line: line, fillsWidth: false)
            }
        }
    }

    var body: some View {
        rowContent
            // One element per line, its fit said in words rather than by colour alone.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(line.text)
            .accessibilityValue(Self.accessibilityValue(syllables: line.syllableCount, beats: line.beats, fit: line.fit))
    }

    /// "12 syllables, 3.5 beats, tight".
    static func accessibilityValue(syllables: Int, beats: Double, fit: BeatGrid.Fit) -> String {
        let fitWord: String
        switch fit {
        case .fits: fitWord = "fits"
        case .tight: fitWord = "tight"
        case .overflow: fitWord = "overflow"
        }
        return "\(syllables) \(syllables == 1 ? "syllable" : "syllables"), \(BeatGridPreviewView.beatsText(beats)) \(beats == 1 ? "beat" : "beats"), \(fitWord)"
    }

    // Truncated line text
    private var lineText: some View {
        Text(line.text)
            .font(.caption)
            .lineLimit(1)
            .truncationMode(.tail)
            .foregroundStyle(appearance.palette.primaryInk)
    }
}

/// A line's beat bar and its "N syl · M.m beats" count, coloured by fit. Used beside the line, under
/// it at accessibility sizes, and under the Settings example's sample line.
struct BeatGridTimingRow: View {
    @Environment(\.appAppearanceStyle) private var appearance

    let line: BeatGrid.LineResult
    /// Pushes the count to the trailing edge when the row has the width to itself.
    var fillsWidth: Bool = false

    var body: some View {
        HStack(spacing: RhymeAITokens.Spacing.xs) {
            BeatSegmentsView(beats: line.beats, beatsPerBar: 4, color: fitColor)
            if fillsWidth { Spacer(minLength: 0) }
            Text("\(line.syllableCount) syl · \(BeatGridPreviewView.beatsText(line.beats)) beats")
                .font(.caption.monospacedDigit())
                .foregroundStyle(fitColor)
                .fixedSize()
        }
    }

    private var fitColor: Color {
        switch line.fit {
        case .fits:     return appearance.palette.success
        case .tight:    return appearance.palette.warning
        case .overflow: return appearance.palette.error
        }
    }
}

// MARK: - Beat Segments

private struct BeatSegmentsView: View {
    let beats: Double
    let beatsPerBar: Int
    let color: Color

    var body: some View {
        let totalSegments = max(beatsPerBar, Int(beats))
        let filledSegments = min(Int(beats), totalSegments)

        HStack(spacing: 2) {
            ForEach(0..<totalSegments, id: \.self) { i in
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(i < filledSegments ? color : color.opacity(0.15))
                    .frame(width: 8, height: 12)
                // Subtle gap between bars
                if i < totalSegments - 1 && (i + 1) % beatsPerBar == 0 {
                    Spacer().frame(width: 3)
                }
            }
        }
    }
}
