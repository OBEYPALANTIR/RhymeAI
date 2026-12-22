#if os(iOS)
import ActivityKit
import Foundation

/// The Live Activity for the voice memo take recording now: started with the take,
/// updated when it pauses, resumes, its song is renamed or it stops, and ended as
/// saved or failed once publication resolves.
final class VoiceMemoLiveActivity {
    typealias State = VoiceMemoActivityAttributes.ContentState

    /// How long an ended activity stays up before the system removes it.
    static let endedDisplayTime: TimeInterval = 4
    /// Safety bound if a stopped take never reports a publication outcome (e.g. test fakes).
    static let stopFallbackDelay: Duration = .seconds(5)

    private var activity: Activity<VoiceMemoActivityAttributes>?
    private var take: VoiceMemoTake?
    private var state: State?
    /// The still-active activity showing `.stopped` while `AVAudioRecorder` finishes
    /// and publishes, so `finishPublication` can call `end` once with `.saved`/`.failed`.
    private var stopping: (activity: Activity<VoiceMemoActivityAttributes>, projectId: String, state: State)?
    private var stopFallbackTask: Task<Void, Never>?
    /// Serializes ActivityKit `update`/`end` calls in arrival order.
    private var pendingOperation: Task<Void, Never>?

    /// Brings the activity in line with `next`, the service's current take.
    func sync(take next: VoiceMemoTake?, songTitle: (String) -> String, now: Date = Date()) {
        let previous = take
        take = next
        guard let next else {
            if let previous {
                markStopped(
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
        enqueue { await activity.update(ActivityContent(state: content, staleDate: nil)) }
    }

    /// Ends the still-active `.stopped` activity with `.saved` or `.failed` once
    /// recording finish and publication actually resolve.
    func finishPublication(projectId: String, saved: Bool) {
        guard let stopping, stopping.projectId == projectId else { return }
        self.stopping = nil
        stopFallbackTask?.cancel()
        stopFallbackTask = nil
        var final = stopping.state
        final.phase = saved ? .saved : .failed
        end(stopping.activity, showing: final)
    }

    private func start(_ content: State, projectId: String, now: Date) {
        stopFallbackTask?.cancel()
        stopFallbackTask = nil
        if let stale = stopping?.activity {
            stopping = nil
            enqueue { await stale.end(nil, dismissalPolicy: .immediate) }
        }
        if let stale = activity {
            activity = nil
            enqueue { await stale.end(nil, dismissalPolicy: .immediate) }
        }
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

    /// Keeps the activity active on `.stopped` until `finishPublication` resolves,
    /// because ActivityKit ignores updates after `Activity.end`.
    private func markStopped(projectId: String, showing stoppedState: State) {
        state = nil
        guard let activity else { return }
        self.activity = nil
        stopping = (activity, projectId, stoppedState)
        enqueue { await activity.update(ActivityContent(state: stoppedState, staleDate: nil)) }
        stopFallbackTask?.cancel()
        stopFallbackTask = Task { [weak self] in
            try? await Task.sleep(for: Self.stopFallbackDelay)
            guard !Task.isCancelled, let self,
                  let pending = self.stopping,
                  pending.activity.id == activity.id else { return }
            self.stopping = nil
            self.stopFallbackTask = nil
            self.end(pending.activity, showing: pending.state)
        }
    }

    private func end(_ activity: Activity<VoiceMemoActivityAttributes>, showing final: State) {
        let dismissal = ActivityUIDismissalPolicy.after(Date().addingTimeInterval(Self.endedDisplayTime))
        enqueue {
            guard activity.activityState == .active else { return }
            await activity.end(ActivityContent(state: final, staleDate: nil), dismissalPolicy: dismissal)
        }
    }

    private func enqueue(_ operation: @escaping @MainActor () async -> Void) {
        let previous = pendingOperation
        pendingOperation = Task { @MainActor in
            await previous?.value
            await operation()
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
