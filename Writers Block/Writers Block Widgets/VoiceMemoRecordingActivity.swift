#if os(iOS)
import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

/// The Live Activity while a song's voice memo records away from its editor: the
/// song, the clock (still while an interruption holds the take) and Stop. Tapping
/// it opens the song. System motion only.
struct VoiceMemoRecordingActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: VoiceMemoActivityAttributes.self) { context in
            let palette = AppAppearanceStyle.resolve(context.attributes.appearance).palette
            VoiceMemoActivityBanner(state: context.state, palette: palette)
                .activityBackgroundTint(palette.surface)
                .activitySystemActionForegroundColor(palette.primaryInk)
                .widgetURL(VoiceMemoPendingAction.openRecording.url)
        } dynamicIsland: { context in
            // The island is always dark, so it takes Graphite's ink.
            let palette = AppAppearanceStyle.graphite.palette
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VoiceMemoActivityGlyph(phase: context.state.phase, palette: palette)
                        .font(.title3)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VoiceMemoActivityClock(state: context.state)
                        .foregroundStyle(palette.secondaryInk)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VoiceMemoActivityBody(state: context.state, palette: palette)
                }
            } compactLeading: {
                VoiceMemoActivityGlyph(phase: context.state.phase, palette: palette)
            } compactTrailing: {
                switch context.state.phase {
                case .recording:
                    VoiceMemoActivityClock(state: context.state)
                        .foregroundStyle(palette.secondaryInk)
                case .paused:
                    Text("Paused").font(.caption2.weight(.semibold))
                case .stopped:
                    Text("Stopped").font(.caption2.weight(.semibold))
                case .saved:
                    Text("Saved").font(.caption2.weight(.semibold))
                case .failed:
                    Text("Failed").font(.caption2.weight(.semibold))
                }
            } minimal: {
                VoiceMemoActivityGlyph(phase: context.state.phase, palette: palette)
            }
            .widgetURL(VoiceMemoPendingAction.openRecording.url)
        }
    }
}

private struct VoiceMemoActivityBanner: View {
    let state: VoiceMemoActivityAttributes.ContentState
    let palette: AppAppearancePalette

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(spacing: 13) {
                Text("WB")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(palette.canvas)
                    .frame(width: 34, height: 34)
                    .background(palette.primaryInk, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .accessibilityHidden(true)
                Text("Writers Block · Voice Memo")
                    .font(.system(size: 13))
                    .foregroundStyle(palette.secondaryInk)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if state.phase == .recording || state.phase == .paused {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(palette.recording)
                            .frame(width: 8, height: 8)
                            .opacity(state.phase == .recording ? 1 : 0.4)
                        VoiceMemoActivityClock(state: state)
                            .foregroundStyle(palette.secondaryInk)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            VoiceMemoActivityBody(state: state, palette: palette)
        }
        .padding(21)
        .foregroundStyle(palette.primaryInk)
    }
}

/// Status, song and Stop while the take records or waits; the outcome once it ends.
private struct VoiceMemoActivityBody: View {
    let state: VoiceMemoActivityAttributes.ContentState
    let palette: AppAppearancePalette

    var body: some View {
        switch state.phase {
        case .stopped:
            Label("Recording stopped", systemImage: "stop.circle")
                .font(.system(size: 15, weight: .semibold))
                .lineLimit(2)
        case .saved:
            Label("Saved to \(state.songTitle)", systemImage: "checkmark")
                .font(.system(size: 15, weight: .semibold))
                .lineLimit(2)
        case .failed:
            Label("Couldn't save recording", systemImage: "exclamationmark.triangle")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(palette.error)
                .lineLimit(2)
        case .recording, .paused:
            HStack(spacing: 13) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(state.phase == .paused ? "Recording paused" : "Recording")
                        .font(.system(size: 15, weight: .semibold))
                    Text(state.songTitle)
                        .font(.system(size: 17))
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                Button(intent: StopVoiceMemoIntent()) {
                    Label("Stop", systemImage: "stop.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .padding(.horizontal, 21)
                        .frame(height: 44)
                        // Recording ink on a tint of itself, as the in-app bar's Stop: the
                        // dark palettes' recording red is too light to carry white text.
                        .foregroundStyle(palette.recording)
                        .background(palette.recording.opacity(0.16), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Stop recording")
                .accessibilityHint("Saves the take to \(state.songTitle)")
            }
        }
    }
}

private struct VoiceMemoActivityGlyph: View {
    let phase: VoiceMemoActivityAttributes.ContentState.Phase
    let palette: AppAppearancePalette

    var body: some View {
        switch phase {
        case .recording:
            Image(systemName: "record.circle")
                .foregroundStyle(palette.recording)
                .accessibilityLabel("Recording")
        case .paused:
            Image(systemName: "pause.circle.fill")
                .foregroundStyle(palette.recording)
                .accessibilityLabel("Recording paused")
        case .stopped:
            Image(systemName: "stop.circle")
                .foregroundStyle(palette.secondaryInk)
                .accessibilityLabel("Recording stopped")
        case .saved:
            Image(systemName: "checkmark")
                .foregroundStyle(palette.primaryInk)
                .accessibilityLabel("Saved")
        case .failed:
            Image(systemName: "exclamationmark.triangle")
                .foregroundStyle(palette.error)
                .accessibilityLabel("Couldn't save recording")
        }
    }
}

/// The take's clock: the system counts it up while recording (no update per
/// second), and it stands still at what was captured while paused.
private struct VoiceMemoActivityClock: View {
    let state: VoiceMemoActivityAttributes.ContentState

    var body: some View {
        Group {
            if state.phase == .recording {
                Text(timerInterval: state.timerAnchor...Date.distantFuture, countsDown: false)
            } else {
                Text(state.pausedClockText)
            }
        }
        .font(.system(size: 13).monospacedDigit())
        .monospaced()
        .multilineTextAlignment(.trailing)
        .frame(width: 40, alignment: .trailing)
    }
}

#Preview("Recording", as: .content, using: VoiceMemoActivityAttributes(projectId: "song", startedAt: .now, appearance: "graphite")) {
    VoiceMemoRecordingActivity()
} contentStates: {
    VoiceMemoActivityAttributes.ContentState(songTitle: "Gas Station Gospel", phase: .recording, timerAnchor: .now.addingTimeInterval(-42), elapsedWhenPaused: 0)
    VoiceMemoActivityAttributes.ContentState(songTitle: "Gas Station Gospel", phase: .paused, timerAnchor: .now, elapsedWhenPaused: 42)
    VoiceMemoActivityAttributes.ContentState(songTitle: "Gas Station Gospel", phase: .saved, timerAnchor: .now, elapsedWhenPaused: 61)
}
#endif
