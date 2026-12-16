import SwiftUI

// The card a take opens when it stops: name it, play it back and scrub through it,
// then Save (keeps it under its name) or Delete (moves it to the Trash, with Undo on
// the toast). It grows out of the UnBlock + mic cluster on the settle curve over a
// dim scrim; tapping the scrim saves. Dark appearances use the design's elevated
// graphite gradient; light ones keep the page's own surfaces and inks.

/// The confirmation a review leaves behind: "Take 3 saved to <Song>" for 2.2 s, or
/// "Take 3 deleted" with Undo for 3.5 s.
struct RecordingReviewToast: Equatable, Identifiable {
    enum Kind: Equatable { case saved, deleted }

    let id = UUID()
    let kind: Kind
    let message: String

    var offersUndo: Bool { kind == .deleted }

    /// How long it stays; VoiceOver gets longer to reach Undo.
    func duration(voiceOverRunning: Bool = false) -> TimeInterval {
        switch kind {
        case .saved: voiceOverRunning ? 4 : 2.2
        case .deleted: voiceOverRunning ? 10 : 3.5
        }
    }

    static func saved(name: String, songTitle: String) -> Self {
        Self(kind: .saved, message: "\(name) saved to \(songTitle)")
    }

    static func deleted(name: String) -> Self {
        Self(kind: .deleted, message: "\(name) deleted")
    }
}

enum RecordingReviewFormat {
    /// "Recorded 3:42 PM · in Break it to Me".
    static func metadata(recordedAt: Date, songTitle: String, locale: Locale = .current) -> String {
        let time = recordedAt.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(locale))
        return "Recorded \(time) · in \(songTitle)"
    }

    static func durationChip(_ duration: TimeInterval) -> String {
        "\(VoiceMemoClock.text(duration)) long"
    }

    static func peakChip(_ decibels: Int) -> String {
        "Peak \(decibels) dB"
    }

    /// The scrubber's spoken value: "0:03 of 0:08".
    static func position(_ position: TimeInterval, of duration: TimeInterval) -> String {
        "\(VoiceMemoClock.text(position)) of \(VoiceMemoClock.text(duration))"
    }

    /// One VoiceOver swipe moves a tenth of the take, at least a second.
    static func adjustedPosition(_ position: TimeInterval, duration: TimeInterval, increment: Bool) -> TimeInterval {
        let step = max(1, duration / 10)
        return min(duration, max(0, position + (increment ? step : -step)))
    }
}

/// The review card's colours: the design's graphite values on dark appearances,
/// the palette's on light ones.
struct RecordingReviewColors {
    let palette: AppAppearancePalette

    var cardTop: Color { palette.isDark ? Color(hex: 0x262625) : palette.surface }
    var cardBottom: Color { palette.isDark ? Color(hex: 0x1C1C1B) : palette.surfaceLow }
    var chip: Color { palette.raisedSurface }
    var unplayed: Color { palette.isDark ? Color(hex: 0x48483F) : palette.outline }
    var played: Color { MicPauseMorph.recordingAccent(palette) }
    var playhead: Color { palette.primaryInk }
    var deleteInk: Color { palette.isDark ? Color(hex: 0xFF8A80) : palette.recording }
    var deleteBorder: Color { palette.isDark ? Color(hex: 0x3A3A37) : palette.outline }
    var scrim: Color { Color(red: 10 / 255, green: 10 / 255, blue: 9 / 255).opacity(0.5) }
}

struct RecordingReviewCard: View {
    @Environment(\.appAppearanceStyle) private var appearance
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let snapshot: RecordingReviewSnapshot
    let songTitle: String
    let service: VoiceMemoService
    let onSave: (String) -> Void
    let onDelete: (String) -> Void
    /// The name as typed; the editor owns it so a tap on the scrim saves what was typed.
    @Binding var name: String

    @State private var renaming = false
    @State private var position: TimeInterval = 0
    @State private var wasPlaying = false
    @FocusState private var nameFocused: Bool

    static let cornerRadius: CGFloat = 28
    static let playButtonSize: CGFloat = 56
    static let waveformHeight: CGFloat = 40

    private var colors: RecordingReviewColors { RecordingReviewColors(palette: appearance.palette) }
    private var isPlaying: Bool { service.isPlayingMemo(at: snapshot.url) }
    private var duration: TimeInterval { max(snapshot.duration, 0.1) }
    private var shownName: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? snapshot.name : trimmed
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            chips
            scrubber
            actions
        }
        .padding(18)
        .frame(maxWidth: RhymeAITokens.Layout.assistantReadableWidth)
        .background {
            RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
                .fill(LinearGradient(colors: [colors.cardTop, colors.cardBottom], startPoint: .top, endPoint: .bottom))
                .overlay {
                    RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
                        .strokeBorder(appearance.palette.isDark ? Color.white.opacity(0.05) : appearance.palette.outline.opacity(0.35), lineWidth: 1)
                }
                .shadow(color: Color.black.opacity(appearance.palette.isDark ? 0.6 : 0.18), radius: 20, y: 18)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Review recording")
        .accessibilityAddTraits(.isModal)
        .accessibilityIdentifier("recordingReviewCard")
        .onChange(of: snapshot.id) { _, _ in
            position = 0
            renaming = false
        }
        // Follow the player while it runs; at its natural end the playhead rests at the end.
        .task(id: isPlaying) {
            if isPlaying {
                wasPlaying = true
                while !Task.isCancelled, service.isPlayingMemo(at: snapshot.url) {
                    if let now = service.playbackPosition(at: snapshot.url) { position = now.elapsed }
                    try? await Task.sleep(for: .milliseconds(33))
                }
            } else if wasPlaying {
                wasPlaying = false
                // Only a run to the end rests the playhead there; a stop from outside
                // (the app leaving, an interruption) leaves it where it was.
                if service.playbackPosition(at: snapshot.url) == nil, position >= duration - 0.25 { position = duration }
            }
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .top, spacing: RhymeAITokens.Spacing.xs) {
            VStack(alignment: .leading, spacing: RhymeAITokens.Spacing.xxs) {
                if renaming {
                    TextField("Recording name", text: $name)
                        .font(.headline)
                        .textFieldStyle(.plain)
                        .focused($nameFocused)
                        .submitLabel(.done)
                        .onSubmit { endRename() }
                        .onKeyPress(.escape) { endRename(); return .handled }
                        .padding(.horizontal, 10)
                        .frame(minHeight: 30)
                        .background(appearance.palette.canvas, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(appearance.palette.outlineStrong, lineWidth: 1)
                        }
                        .padding(.leading, -10)
                        .accessibilityIdentifier("recordingReviewName")
                } else {
                    Text(shownName)
                        .font(.headline)
                        .foregroundStyle(appearance.palette.primaryInk)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(minHeight: 30, alignment: .leading)
                }
                Text(RecordingReviewFormat.metadata(recordedAt: snapshot.recordedAt, songTitle: songTitle))
                    .font(.footnote)
                    .foregroundStyle(appearance.palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                if renaming { endRename() } else { beginRename() }
            } label: {
                Image(systemName: renaming ? "checkmark" : "pencil")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(appearance.palette.secondaryInk)
                    .frame(width: RhymeAITokens.Touch.minimum, height: RhymeAITokens.Touch.minimum)
                    .contentShape(Circle())
            }
            .buttonStyle(.rhymePress)
            .padding(.top, -7)
            .padding(.trailing, -10)
            .accessibilityLabel(renaming ? "Done renaming" : "Rename recording")
            .accessibilityIdentifier("recordingReviewRename")
        }
    }

    private func beginRename() {
        if isPlaying { service.toggleReviewPlayback(from: position) }
        renaming = true
        nameFocused = true
    }

    private func endRename() {
        renaming = false
        nameFocused = false
    }

    // MARK: - Chips

    private var chips: some View {
        HStack(spacing: 6) {
            chip(RecordingReviewFormat.durationChip(snapshot.duration))
            chip(RecordingReviewFormat.peakChip(snapshot.peakDecibels))
        }
    }

    private func chip(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .monospacedDigit()
            .foregroundStyle(appearance.palette.secondaryInk)
            .padding(.horizontal, 10)
            .frame(minHeight: 24)
            .background(colors.chip, in: Capsule(style: .circular))
    }

    // MARK: - Scrubber

    private var scrubber: some View {
        VStack(spacing: 6) {
            RecordingReviewWaveform(
                bars: snapshot.waveform,
                progress: min(1, max(0, position / duration)),
                colors: colors
            )
            .frame(height: Self.waveformHeight)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in scrub(toX: value.location.x) }
            )
            .onGeometryChange(for: CGFloat.self, of: \.size.width) { scrubWidth = $0 }
            .accessibilityElement()
            .accessibilityLabel("Playback position")
            .accessibilityValue(RecordingReviewFormat.position(position, of: duration))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: seek(to: RecordingReviewFormat.adjustedPosition(position, duration: duration, increment: true))
                case .decrement: seek(to: RecordingReviewFormat.adjustedPosition(position, duration: duration, increment: false))
                @unknown default: break
                }
            }
            .accessibilityIdentifier("recordingReviewScrubber")

            HStack {
                Text(VoiceMemoClock.text(position))
                Spacer()
                Text(VoiceMemoClock.text(duration))
            }
            .font(.caption)
            .monospacedDigit()
            .foregroundStyle(appearance.palette.secondaryInk)
            .accessibilityHidden(true)
        }
    }

    @State private var scrubWidth: CGFloat = 1

    private func scrub(toX x: CGFloat) {
        seek(to: Double(min(1, max(0, x / max(1, scrubWidth)))) * duration)
    }

    private func seek(to time: TimeInterval) {
        position = time
        service.seekReview(to: time)
    }

    // MARK: - Actions

    private var actions: some View {
        HStack {
            Button {
                onDelete(shownName)
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "trash")
                        .font(.system(size: 15, weight: .semibold))
                    Text("Delete")
                        .font(.subheadline.weight(.semibold))
                }
                .foregroundStyle(colors.deleteInk)
                .padding(.leading, 12)
                .padding(.trailing, 16)
                .frame(minHeight: RhymeAITokens.Touch.minimum)
                .overlay { Capsule(style: .circular).strokeBorder(colors.deleteBorder, lineWidth: 1) }
                .contentShape(Capsule(style: .circular))
            }
            .buttonStyle(.rhymePress)
            .accessibilityIdentifier("recordingReviewDelete")

            Spacer(minLength: RhymeAITokens.Spacing.xs)

            Button {
                service.toggleReviewPlayback(from: position >= duration - 0.05 ? 0 : position)
            } label: {
                ZStack {
                    Image(systemName: "play.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .offset(x: 2)
                        .opacity(isPlaying ? 0 : 1)
                    Image(systemName: "pause.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .opacity(isPlaying ? 1 : 0)
                }
                .rhymeAnimation(reduceMotion ? nil : .timingCurve(0.4, 0, 0.2, 1, duration: 0.12), value: isPlaying)
                .foregroundStyle(appearance.palette.onAction)
                .frame(width: Self.playButtonSize, height: Self.playButtonSize)
                .background(appearance.palette.action, in: Circle())
                .shadow(color: Color.black.opacity(appearance.palette.isDark ? 0.45 : 0.16), radius: 8, y: 6)
                .contentShape(Circle())
            }
            .buttonStyle(.rhymePress)
            .accessibilityLabel(isPlaying ? "Pause playback" : "Play recording")
            .accessibilityIdentifier("recordingReviewPlay")

            Spacer(minLength: RhymeAITokens.Spacing.xs)

            Button {
                onSave(shownName)
            } label: {
                Text("Save")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(appearance.palette.onAction)
                    .padding(.horizontal, RhymeAITokens.Spacing.lg)
                    .frame(minHeight: RhymeAITokens.Touch.minimum)
                    .background(appearance.palette.action, in: Capsule(style: .circular))
                    .contentShape(Capsule(style: .circular))
            }
            .buttonStyle(.rhymePress)
            .accessibilityIdentifier("recordingReviewSave")
        }
    }
}

/// 44 bars in the take's shape: played bars in the recording accent, the rest muted,
/// with a 2 pt playhead.
struct RecordingReviewWaveform: View {
    let bars: [Double]
    let progress: Double
    let colors: RecordingReviewColors

    /// Where bar `index` of `count` sits and how tall it is, in a `size` box
    /// (the design's 330 × 40 viewBox, scaled).
    static func barRect(index: Int, count: Int, height level: Double, in size: CGSize) -> CGRect {
        let scaleX = size.width / 330, scaleY = size.height / 40
        let x = 2 + Double(index) * (326 / Double(max(1, count)))
        let h = max(3, level * 36)
        return CGRect(x: x * scaleX, y: (20 - h / 2) * scaleY, width: 3.6 * scaleX, height: h * scaleY)
    }

    var body: some View {
        Canvas { context, size in
            var path = Path()
            for (index, level) in bars.enumerated() {
                path.addRect(Self.barRect(index: index, count: bars.count, height: level, in: size))
            }
            context.fill(path, with: .color(colors.unplayed))
            let playedWidth = size.width * progress
            var played = context
            played.clip(to: Path(CGRect(x: 0, y: 0, width: playedWidth, height: size.height)))
            played.fill(path, with: .color(colors.played))
            let headX = min(size.width - 2, max(0, playedWidth))
            context.fill(Path(roundedRect: CGRect(x: headX, y: 0, width: 2, height: size.height), cornerRadius: 1), with: .color(colors.playhead))
        }
        .accessibilityHidden(true)
    }
}

/// The toast the review leaves: a check for Save, a trash can and Undo for Delete.
struct RecordingReviewToastView: View {
    @Environment(\.appAppearanceStyle) private var appearance
    let toast: RecordingReviewToast
    let onUndo: () -> Void

    var body: some View {
        HStack(spacing: RhymeAITokens.Spacing.sm) {
            Image(systemName: toast.kind == .saved ? "checkmark" : "trash")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(toast.kind == .saved ? appearance.palette.success : RecordingReviewColors(palette: appearance.palette).deleteInk)
                .accessibilityHidden(true)
            Text(toast.message)
                .font(.subheadline)
                .foregroundStyle(appearance.palette.primaryInk)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
            if toast.offersUndo {
                Button("Undo", action: onUndo)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(appearance.palette.primaryInk)
                    .frame(minWidth: RhymeAITokens.Touch.minimum, minHeight: RhymeAITokens.Touch.minimum)
                    .buttonStyle(.rhymePress)
                    .accessibilityIdentifier("recordingReviewUndo")
            }
        }
        .padding(.leading, 18)
        .padding(.trailing, toast.offersUndo ? RhymeAITokens.Spacing.xs : 18)
        .frame(minHeight: RhymeAITokens.Touch.minimum)
        .background(appearance.palette.raisedSurface, in: Capsule(style: .circular))
        .shadow(color: Color.black.opacity(appearance.palette.isDark ? 0.55 : 0.16), radius: 11, y: 8)
        .frame(maxWidth: RhymeAITokens.Layout.assistantReadableWidth)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("recordingReviewToast")
    }
}
