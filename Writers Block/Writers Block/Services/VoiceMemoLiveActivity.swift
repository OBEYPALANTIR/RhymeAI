#if os(iOS)
import ActivityKit
import Foundation

/// The Live Activity for the voice memo take recording now: started with the take,
/// updated when it pauses, resumes or its song is renamed, ended as stopped once
/// recording stops, and updated to saved or failed once publication resolves.
final class VoiceMemoLiveActivity {
    typealias State = VoiceMemoActivityAttributes.ContentState

    /// How long an ended activity stays up before the system removes it.
    static let endedDisplayTime: TimeInterval = 4

    private var activity: Activity<VoiceMemoActivityAttributes>?
    private var take: VoiceMemoTake?
    private var state: State?
    /// The activity ended as `.stopped` while `AVAudioRecorder` finishes and publishes,
    /// so its final outcome can be corrected to `.saved` or `.failed` once known.
    private var stopped: (activity: Activity<VoiceMemoActivityAttributes>, projectId: String, state: State)?

    /// Brings the activity in line with `next`, the service's current take.
    func sync(take next: VoiceMemoTake?, songTitle: (String) -> String, now: Date = Date()) {
        let previous = take
        take = next
        guard let next else {
            if let previous {
                end(
                    projectId: previous.projectId,
                    showing: Self.contentState(for: previous, songTitle: songTitle(previous.projectId), now: now, endedPhase: .stopped)
                )
            }
            return
        }
        let content = Self.contentState(for: next, songTitle: songTitle(next.projectId), now: now)
        guard previous != nil else { return start(content, projectId: next.projectId, now: now) }
        guard let activity, content != state else { return }
        state = content
        Task { await activity.update(ActivityContent(state: content, staleDate: nil)) }
    }

    /// Replaces the neutral `.stopped` outcome with `.saved` or `.failed` once
    /// recording finish and publication actually resolve.
    func finishPublication(projectId: String, saved: Bool) {
        guard let stopped, stopped.projectId == projectId else { return }
        self.stopped = nil
        var final = stopped.state
        final.phase = saved ? .saved : .failed
        Self.end(stopped.activity, showing: final)
    }

    private func start(_ content: State, projectId: String, now: Date) {
        stopped = nil
        if let stale = activity {
            Task { await stale.end(nil, dismissalPolicy: .immediate) }
        }
        activity = nil
        state = content
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let attributes = VoiceMemoActivityAttributes(
            projectId: projectId,
            startedAt: now,
            appearance: AppAppearanceStyle.resolve(UserDefaults.standard.string(forKey: AppAppearanceStyle.storageKey)).rawValue
        )
        // No activity (turned off, or the system refused) only means no Lock Screen view.
        activity = try? Activity.request(attributes: attributes, content: ActivityContent(state: content, staleDate: nil))
    }

    private func end(projectId: String, showing final: State) {
        state = nil
        guard let activity else { return }
        self.activity = nil
        stopped = (activity, projectId, final)
        Self.end(activity, showing: final)
    }

    /// Ending an ended activity again replaces its final content and dismissal time.
    private static func end(_ activity: Activity<VoiceMemoActivityAttributes>, showing final: State) {
        let dismissal = ActivityUIDismissalPolicy.after(Date().addingTimeInterval(Self.endedDisplayTime))
        Task {
            guard activity.activityState != .dismissed else { return }
            await activity.end(ActivityContent(state: final, staleDate: nil), dismissalPolicy: dismissal)
        }
    }

    /// What the activity shows for `take` at `now`: a running take anchors the
    /// system timer so it reads the audio captured; a paused or ended one keeps it still.
    static func contentState(for take: VoiceMemoTake, songTitle: String, now: Date, endedPhase: State.Phase? = nil) -> State {
        let elapsed = take.elapsed(at: now)
        let phase: State.Phase = endedPhase ?? (take.isInterrupted ? .paused : .recording)
        return State(
            songTitle: songTitle,
            phase: phase,
            timerAnchor: phase == .recording ? take.clockStart ?? now.addingTimeInterval(-elapsed) : now.addingTimeInterval(-elapsed),
            elapsedWhenPaused: phase == .recording ? 0 : elapsed
        )
    }
}
#else
import Foundation

/// macOS has no Live Activities: the toolbar and Song menu keep Stop in reach.
final class VoiceMemoLiveActivity {
    func sync(take next: VoiceMemoTake?, songTitle: (String) -> String, now: Date = Date()) {}
    func finishPublication(projectId: String, saved: Bool) {}
}
#endif
