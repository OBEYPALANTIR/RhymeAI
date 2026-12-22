import Foundation

/// One voice memo take while it records: the song it is saved to, fixed when it
/// starts, and how much audio it has captured.
///
/// An interruption (a call, Siri, another app taking the microphone) pauses the
/// recorder without ending it, so the clock pauses too: the elapsed time is the
/// audio captured, not the time since the take started. When the interruption
/// ends with the system's "should resume", the same take resumes and its file
/// grows; otherwise the take ends where it was and is kept.
nonisolated struct VoiceMemoTake: Equatable, Sendable {
    /// The song the take is saved to, whichever song is open when it stops.
    let projectId: String
    /// Audio captured before the running segment.
    private(set) var capturedBeforeSegment: TimeInterval = 0
    /// When the running segment started; nil while an interruption holds the take.
    private(set) var segmentStart: Date?

    init(projectId: String, startedAt: Date) {
        self.projectId = projectId
        segmentStart = startedAt
    }

    var isInterrupted: Bool { segmentStart == nil }

    /// When a clock started from zero would read the audio captured, while the take
    /// runs; nil while an interruption holds it.
    var clockStart: Date? { segmentStart?.addingTimeInterval(-capturedBeforeSegment) }

    /// The audio captured by `now`.
    func elapsed(at now: Date) -> TimeInterval {
        capturedBeforeSegment + (segmentStart.map { max(0, now.timeIntervalSince($0)) } ?? 0)
    }

    /// The recorder stopped capturing: the clock stops with it. A second began
    /// changes nothing.
    mutating func interrupt(at now: Date) {
        guard let start = segmentStart else { return }
        capturedBeforeSegment += max(0, now.timeIntervalSince(start))
        segmentStart = nil
    }

    /// The recorder captures again: the clock runs on from what was captured.
    mutating func resume(at now: Date) {
        guard isInterrupted else { return }
        segmentStart = now
    }

    enum InterruptionEnd: Equatable, Sendable {
        /// Re-activate the session and record on into the same file.
        case resume
        /// Stop, keep the take so far, and say why.
        case stopKeepingTake
        /// No interruption holds this take (an end without a began): nothing to do.
        case ignore
    }

    /// What the end of an interruption means for this take.
    func interruptionEnded(shouldResume: Bool) -> InterruptionEnd {
        guard isInterrupted else { return .ignore }
        return shouldResume ? .resume : .stopKeepingTake
    }
}
