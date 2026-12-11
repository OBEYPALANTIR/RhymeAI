import SwiftUI

/// A voice memo keeps recording wherever the writer goes: the start screen, the
/// songs drawer, One Liners, Settings, another song, the background. On iPhone and
/// iPad the take's own song shows it in the mic pill and everywhere else its Live
/// Activity does, so this bar appears only when an interruption holds the take
/// (Resume or Stop), or once one ended it (the notice). The Mac has no pill and no
/// Live Activity: there the bar shows every running take, on its own song's page
/// and on any other, where it also offers Open Song.
struct VoiceMemoRecordingBar: View {
    @EnvironmentObject private var viewModel: EditorViewModel
    @Environment(\.appAppearanceStyle) private var appearance
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The song this screen shows (the Mac's detail page), if any.
    var displayedSong: String?
    /// Mac: opens the recording song from a page that is not its own.
    var onOpenSong: ((String) -> Void)? = nil

    #if os(macOS)
    static let isMac = true
    #else
    static let isMac = false
    #endif

    /// Whether the bar shows the recording, rather than leaving it to the mic pill
    /// and the Live Activity. The Mac has neither, so there it shows every take.
    static func showsRecording(isRecording: Bool, isInterrupted: Bool, recordingProjectId: String?, displayedSong: String?, isMac: Bool = isMac) -> Bool {
        guard isRecording else { return false }
        return isInterrupted || isMac
    }

    /// Mac: the bar offers Open Song when the page shows anything but the take's song.
    static func offersOpenSong(recordingProjectId: String?, displayedSong: String?, isMac: Bool = isMac) -> Bool {
        isMac && recordingProjectId != nil && recordingProjectId != displayedSong
    }

    /// The recording clock as the mic pill shows it, m:ss.
    static func elapsedText(_ elapsed: TimeInterval) -> String {
        VoiceMemoClock.text(elapsed)
    }

    var body: some View {
        let service = viewModel.voiceMemoService
        let showsRecording = Self.showsRecording(
            isRecording: service.isRecording,
            isInterrupted: service.isInterrupted,
            recordingProjectId: service.recordingProjectId,
            displayedSong: displayedSong
        )
        // An empty stack has no size, so with nothing to show the screen keeps
        // its full height. The inset's height itself animates in
        // `VoiceMemoRecordingBarInset`; this animates the row's own entrance.
        VStack(spacing: 0) {
            if showsRecording, let projectId = service.recordingProjectId {
                recordingRow(service: service, projectId: projectId)
                    .padding(.horizontal, RhymeAITokens.Spacing.md)
                    .padding(.vertical, RhymeAITokens.Spacing.xs)
                    #if os(macOS)
                    .frame(maxWidth: .infinity)
                    .frostedBarSurface(edge: .top)
                    #endif
                    .transition(rowTransition)
            } else if !service.isRecording, let notice = service.notice {
                noticeRow(notice, service: service)
                    .padding(.horizontal, RhymeAITokens.Spacing.md)
                    .padding(.vertical, RhymeAITokens.Spacing.xs)
                    #if os(macOS)
                    .frame(maxWidth: .infinity)
                    .frostedBarSurface(edge: .top)
                    #endif
                    .transition(rowTransition)
            }
        }
        .rhymeAnimation(RhymeAITokens.Motion.state, value: showsRecording)
        .rhymeAnimation(RhymeAITokens.Motion.state, value: service.notice)
    }

    private var rowTransition: AnyTransition {
        reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity)
    }

    @ViewBuilder
    private func recordingRow(service: VoiceMemoService, projectId: String) -> some View {
        let songTitle = viewModel.recordingSongTitle(for: projectId)
        Group {
            // At accessibility sizes the status, song and clock keep the full
            // width and the buttons drop to a row of their own, so the song
            // title is not squeezed to a few letters.
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: RhymeAITokens.Spacing.xs) {
                    // Status, then glyph and clock, then the buttons, each on its own
                    // row, so no word ("Recording", the clock, Stop) breaks inside
                    // itself even at AX5. Resume and Stop stack when they don't fit.
                    recordingStatus(service: service, songTitle: songTitle, titleLineLimit: 2, showsClock: false, showsGlyph: false)
                    HStack(spacing: RhymeAITokens.Spacing.sm) {
                        recordingGlyph(service: service)
                        elapsedClock(service: service)
                    }
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: RhymeAITokens.Spacing.sm) {
                            Spacer(minLength: 0)
                            recordingButtons(service: service, projectId: projectId, songTitle: songTitle)
                        }
                        VStack(alignment: .trailing, spacing: RhymeAITokens.Spacing.xs) {
                            recordingButtons(service: service, projectId: projectId, songTitle: songTitle)
                        }
                        .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
                .padding(.vertical, RhymeAITokens.Spacing.xs)
            } else {
                HStack(spacing: RhymeAITokens.Spacing.sm) {
                    recordingStatus(service: service, songTitle: songTitle, titleLineLimit: 1)
                    recordingButtons(service: service, projectId: projectId, songTitle: songTitle)
                }
            }
        }
        .padding(.horizontal, RhymeAITokens.Spacing.md)
        #if !os(macOS)
        .liquidGlassSurface(cornerRadius: RhymeAITokens.Radius.md)
        #endif
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("memoRecordingBar")
    }

    /// The recording glyph, status, song and clock, on one line group.
    private func recordingStatus(service: VoiceMemoService, songTitle: String, titleLineLimit: Int, showsClock: Bool = true, showsGlyph: Bool = true) -> some View {
        let palette = appearance.palette
        return HStack(spacing: RhymeAITokens.Spacing.sm) {
            if showsGlyph {
                recordingGlyph(service: service)
            }
            VStack(alignment: .leading, spacing: 0) {
                Text(service.isInterrupted ? "Recording paused" : "Recording")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.primaryInk)
                Text(songTitle)
                    .font(.caption)
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(titleLineLimit)
                    .fixedSize(horizontal: false, vertical: titleLineLimit > 1)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: RhymeAITokens.Spacing.xs)
            if showsClock {
                elapsedClock(service: service)
            }
        }
    }

    private func recordingGlyph(service: VoiceMemoService) -> some View {
        Image(systemName: service.isInterrupted ? "pause.circle.fill" : "record.circle")
            .font(.body.weight(.semibold))
            .foregroundStyle(appearance.palette.recording)
            .accessibilityHidden(true)
    }

    private func elapsedClock(service: VoiceMemoService) -> some View {
        Text(Self.elapsedText(service.recordingElapsed))
            .font(.system(.caption, design: .monospaced).weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(appearance.palette.secondaryInk)
            .lineLimit(1)
            .fixedSize()
    }

    @ViewBuilder
    private func recordingButtons(service: VoiceMemoService, projectId: String, songTitle: String) -> some View {
        if let onOpenSong, Self.offersOpenSong(recordingProjectId: projectId, displayedSong: displayedSong) {
            Button {
                onOpenSong(projectId)
            } label: {
                Text("Open Song")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .fixedSize()
                    .frame(minWidth: RhymeAITokens.Touch.minimum, minHeight: RhymeAITokens.Touch.minimum)
            }
            .buttonStyle(.rhymePress)
            .accessibilityHint("Opens \(songTitle)")
            .accessibilityIdentifier("memoRecordingBarOpenSong")
        }
        if service.isInterrupted {
            Button {
                Task { await service.resumeRecording() }
            } label: {
                Text("Resume")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .fixedSize()
                    .frame(minWidth: RhymeAITokens.Touch.minimum, minHeight: RhymeAITokens.Touch.minimum)
            }
            .buttonStyle(.rhymePress)
            .accessibilityIdentifier("memoRecordingBarResume")
        }
        Button {
            service.stopRecording()
        } label: {
            Label("Stop", systemImage: "stop.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(appearance.palette.recording)
                .lineLimit(1)
                .fixedSize()
                .frame(minWidth: RhymeAITokens.Touch.minimum, minHeight: RhymeAITokens.Touch.minimum)
        }
        .buttonStyle(.rhymePress)
        .accessibilityLabel("Stop recording")
        .accessibilityHint("Saves the take to \(songTitle)")
        .accessibilityIdentifier("memoRecordingBarStop")
    }

    private func noticeRow(_ notice: String, service: VoiceMemoService) -> some View {
        HStack(spacing: RhymeAITokens.Spacing.sm) {
            Text(notice)
                .font(.subheadline)
                .foregroundStyle(appearance.palette.primaryInk)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: RhymeAITokens.Spacing.xs)
            Button {
                service.notice = nil
            } label: {
                Text("OK")
                    .font(.subheadline.weight(.semibold))
                    .frame(minWidth: RhymeAITokens.Touch.minimum, minHeight: RhymeAITokens.Touch.minimum)
            }
            .buttonStyle(.rhymePress)
            .accessibilityIdentifier("memoRecordingNoticeDismiss")
        }
        .padding(.horizontal, RhymeAITokens.Spacing.md)
        #if !os(macOS)
        .liquidGlassSurface(cornerRadius: RhymeAITokens.Radius.md)
        #endif
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("memoRecordingNotice")
    }
}

extension View {
    /// The voice memo bar above this screen's content, while an interruption holds
    /// a take (or one ended with a notice), and on the Mac while any take runs,
    /// with Open Song (`onOpenSong`) when `displayedSong` is not the take's song.
    func voiceMemoRecordingBar(displayedSong: String? = nil, onOpenSong: ((String) -> Void)? = nil) -> some View {
        modifier(VoiceMemoRecordingBarInset(displayedSong: displayedSong, onOpenSong: onOpenSong))
    }
}

/// Keeps the bar in the top safe-area inset, and eases the inset's height on the
/// state tier so the screen below slides rather than jumps when the bar comes
/// and goes. Reduce Motion snaps it.
private struct VoiceMemoRecordingBarInset: ViewModifier {
    let displayedSong: String?
    let onOpenSong: ((String) -> Void)?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var barHeight: CGFloat = 0

    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .top, spacing: 0) {
            VoiceMemoRecordingBar(displayedSong: displayedSong, onOpenSong: onOpenSong)
                // Measured at its own height, whatever the frame below offers.
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { height in
                    withRhymeAnimation(RhymeAITokens.Motion.state, reduceMotion: reduceMotion) {
                        barHeight = height
                    }
                }
                .frame(height: barHeight, alignment: .top)
                .clipped()
        }
    }
}
