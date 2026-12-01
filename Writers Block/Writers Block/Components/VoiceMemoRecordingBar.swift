import SwiftUI

/// A voice memo keeps recording wherever the writer goes: the start screen, the
/// songs drawer, One Liners, Settings, another song, the background. This bar says
/// a take is recording, names the song it is saved to, shows its time and stops it.
/// Where the take's own song is open with its mic pill on screen the pill already
/// shows all that, so the bar stays away unless an interruption holds the take.
/// Once a take ends without the writer stopping it, the bar carries the notice.
struct VoiceMemoRecordingBar: View {
    @EnvironmentObject private var viewModel: EditorViewModel
    @Environment(\.appAppearanceStyle) private var appearance

    /// The song whose mic pill is on screen with this bar, if any.
    var songShowingMic: String?

    /// Whether the bar shows the recording, rather than leaving it to the mic pill.
    static func showsRecording(isRecording: Bool, isInterrupted: Bool, recordingProjectId: String?, songShowingMic: String?) -> Bool {
        guard isRecording else { return false }
        if isInterrupted { return true }
        guard let songShowingMic else { return true }
        return recordingProjectId != songShowingMic
    }

    /// The recording clock as the mic pill shows it, m:ss.
    static func elapsedText(_ elapsed: TimeInterval) -> String {
        let total = max(0, Int(elapsed))
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    var body: some View {
        let service = viewModel.voiceMemoService
        let showsRecording = Self.showsRecording(
            isRecording: service.isRecording,
            isInterrupted: service.isInterrupted,
            recordingProjectId: service.recordingProjectId,
            songShowingMic: songShowingMic
        )
        Group {
            if showsRecording, let projectId = service.recordingProjectId {
                recordingRow(service: service, projectId: projectId)
            } else if !service.isRecording, let notice = service.notice {
                noticeRow(notice, service: service)
            }
        }
        // A Group gives its modifiers to its children: with nothing to show the bar
        // has no size and the screen keeps its full height.
        .padding(.horizontal, RhymeAITokens.Spacing.md)
        .padding(.vertical, RhymeAITokens.Spacing.xs)
        .rhymeAnimation(RhymeAITokens.Motion.state, value: showsRecording)
    }

    private func recordingRow(service: VoiceMemoService, projectId: String) -> some View {
        let palette = appearance.palette
        let songTitle = viewModel.recordingSongTitle(for: projectId)
        return HStack(spacing: RhymeAITokens.Spacing.sm) {
            Image(systemName: service.isInterrupted ? "pause.circle.fill" : "record.circle")
                .font(.body.weight(.semibold))
                .foregroundStyle(palette.recording)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(service.isInterrupted ? "Recording paused" : "Recording")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.primaryInk)
                Text(songTitle)
                    .font(.caption)
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(1)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: RhymeAITokens.Spacing.xs)
            Text(Self.elapsedText(service.recordingElapsed))
                .font(.system(.caption, design: .monospaced).weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(palette.secondaryInk)
            if service.isInterrupted {
                Button {
                    Task { await service.resumeRecording() }
                } label: {
                    Text("Resume")
                        .font(.subheadline.weight(.semibold))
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
                    .frame(minWidth: RhymeAITokens.Touch.minimum, minHeight: RhymeAITokens.Touch.minimum)
            }
            .buttonStyle(.rhymePress)
            .accessibilityLabel("Stop recording")
            .accessibilityHint("Saves the take to \(songTitle)")
            .accessibilityIdentifier("memoRecordingBarStop")
        }
        .padding(.horizontal, RhymeAITokens.Spacing.md)
        .liquidGlassSurface(cornerRadius: RhymeAITokens.Radius.md)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("memoRecordingBar")
        .transition(.opacity)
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
        .liquidGlassSurface(cornerRadius: RhymeAITokens.Radius.md)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("memoRecordingNotice")
        .transition(.opacity)
    }
}

extension View {
    /// The voice memo bar above this screen's content, while a memo records (or
    /// one ended with a notice). `songShowingMic` is the open song whose mic pill
    /// is on this screen, if any.
    func voiceMemoRecordingBar(songShowingMic: String? = nil) -> some View {
        safeAreaInset(edge: .top, spacing: 0) {
            VoiceMemoRecordingBar(songShowingMic: songShowingMic)
        }
    }
}
