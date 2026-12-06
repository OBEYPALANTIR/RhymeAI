#if os(iOS)
import ActivityKit
import Foundation

/// The Live Activity for the voice memo take recording now: started with the take,
/// updated when it pauses, resumes or its song is renamed, and ended as saved.
final class VoiceMemoLiveActivity {
    typealias State = VoiceMemoActivityAttributes.ContentState

    /// How long an ended activity says "Saved" before the system removes it.
    static let endedDisplayTime: TimeInterval = 4

    private var activity: Activity<VoiceMemoActivityAttributes>?
    private var take: VoiceMemoTake?
    private var state: State?

    /// Brings the activity in line with `next`, the service's current take.
    func sync(take next: VoiceMemoTake?, songTitle: (String) -> String, now: Date = Date()) {
        let previous = take
        take = next
        guard let next else {
            if let previous { end(showing: Self.contentState(for: previous, songTitle: songTitle(previous.projectId), now: now, ended: true)) }
            return
        }
        let content = Self.contentState(for: next, songTitle: songTitle(next.projectId), now: now)
        guard previous != nil else { return start(content, projectId: next.projectId, now: now) }
        guard let activity, content != state else { return }
        state = content
        Task { await activity.update(ActivityContent(state: content, staleDate: nil)) }
    }

    private func start(_ content: State, projectId: String, now: Date) {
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

    private func end(showing final: State) {
        state = nil
        guard let activity else { return }
        self.activity = nil
        let dismissal = ActivityUIDismissalPolicy.after(Date().addingTimeInterval(Self.endedDisplayTime))
        Task { await activity.end(ActivityContent(state: final, staleDate: nil), dismissalPolicy: dismissal) }
    }

    /// What the activity shows for `take` at `now`: a running take anchors the
    /// system timer so it reads the audio captured; a paused or ended one keeps it still.
    static func contentState(for take: VoiceMemoTake, songTitle: String, now: Date, ended: Bool = false) -> State {
        let elapsed = take.elapsed(at: now)
        let phase: State.Phase = ended ? .saved : take.isInterrupted ? .paused : .recording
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
}
#endif
