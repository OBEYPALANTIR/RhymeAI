import AVFoundation
import Foundation
import Testing
@testable import Writers_Block

/// A stopped take opens a review card: its 44-bar waveform and peak come from the
/// take's metering, UnBlock rolls into the clock on a fixed schedule, and Save,
/// Delete and Undo move the take between the card, the song and the Trash.
struct RecordingReviewTests {

    // MARK: - Waveform and peak

    @Test func waveformAlwaysHasFortyFourBarsBetweenTheFloorAndOne() {
        for samples in [[], [Float(0.5)], (0..<10).map { Float($0) / 10 }, (0..<1000).map { _ in Float.random(in: 0...1) }] {
            let bars = RecordingReviewSnapshot.waveformBars(from: samples)
            #expect(bars.count == 44)
            #expect(bars.allSatisfy { (0.06...1).contains($0) })
        }
    }

    @Test func eachBarIsTheSquareRootOfItsBucketsLoudestSample() {
        // 88 samples: two per bar, the louder one first.
        var samples: [Float] = []
        for index in 0..<44 {
            samples.append(Float(index) / 43)
            samples.append(0)
        }
        let bars = RecordingReviewSnapshot.waveformBars(from: samples)
        #expect(bars[0] == 0.06)  // silence keeps the floor
        #expect(abs(bars[43] - 1) < 0.0001)
        #expect(abs(bars[20] - (Double(Float(20) / 43)).squareRoot()) < 0.0001)
        // Louder buckets never draw shorter bars.
        #expect(zip(bars, bars.dropFirst()).allSatisfy { $0 <= $1 })
    }

    @Test func aShortTakeRepeatsItsSamplesAcrossTheBars() {
        let bars = RecordingReviewSnapshot.waveformBars(from: [0.25, 1])
        #expect(bars.count == 44)
        #expect(bars.first == 0.5)
        #expect(bars.last == 1)
    }

    @Test func peakIsWholeDecibelsFullScaleFlooredAtTwoPercent() {
        #expect(RecordingReviewSnapshot.peakDecibels(1) == 0)
        #expect(RecordingReviewSnapshot.peakDecibels(0.5) == -6)
        #expect(RecordingReviewSnapshot.peakDecibels(0.1) == -20)
        #expect(RecordingReviewSnapshot.peakDecibels(0.02) == -34)
        #expect(RecordingReviewSnapshot.peakDecibels(0) == -34)
    }

    @Test func theTakeIsNamedForItsPlaceInTheSong() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("take-name-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        for name in ["a.m4a", "b.m4a", "notes.txt"] {
            try Data([0]).write(to: folder.appendingPathComponent(name))
        }
        #expect(RecordingReviewSnapshot.takeName(for: folder.appendingPathComponent("b.m4a")) == "Take 2")
    }

    // MARK: - Odometer

    @Test func lettersLeaveLeftToRightAtOnceAndReturnAfterTheClockClears() {
        let leaving = (0..<7).map { UnBlockOdometer.letterDelay(index: $0, recording: true) }
        let returning = (0..<7).map { UnBlockOdometer.letterDelay(index: $0, recording: false) }
        #expect(leaving.first == 0)
        #expect(abs(leaving[6] - 0.09) < 0.0001)
        #expect(abs(returning[0] - 0.1) < 0.0001)
        #expect(abs(returning[6] - 0.19) < 0.0001)
        #expect(UnBlockOdometer.letterRise == -7)
    }

    @Test func digitsLandFromTheColonOut() {
        let delays = (0..<5).map { UnBlockOdometer.digitDelay(index: $0, colonIndex: 2, recording: true) }
        #expect(delays == [0.24, 0.2, 0.16, 0.2, 0.24])
        #expect((0..<5).allSatisfy { UnBlockOdometer.digitDelay(index: $0, colonIndex: 2, recording: false) == 0 })
    }

    @Test func theClockReadsTwoDigitMinutesAndSeconds() {
        #expect(UnBlockOdometer.clockText(0) == "00:00")
        #expect(UnBlockOdometer.clockText(8.9) == "00:08")
        #expect(UnBlockOdometer.clockText(65) == "01:05")
        #expect(UnBlockOdometer.clockText(-3) == "00:00")
        #expect(UnBlockOdometer.clockText(.infinity) == "00:00")
    }

    // MARK: - Card copy

    @Test @MainActor func cardAndToastCopy() {
        #expect(RecordingReviewFormat.durationChip(8.4) == "0:08 long")
        #expect(RecordingReviewFormat.peakChip(-12) == "Peak -12 dB")
        #expect(RecordingReviewFormat.position(3, of: 8) == "0:03 of 0:08")
        let at = Calendar(identifier: .gregorian).date(from: DateComponents(timeZone: .current, year: 2026, month: 12, day: 16, hour: 15, minute: 42))!
        #expect(RecordingReviewFormat.metadata(recordedAt: at, songTitle: "Break it to Me", locale: Locale(identifier: "en_US"))
            .replacingOccurrences(of: "\u{202F}", with: " ") == "Recorded 3:42 PM · in Break it to Me")

        let saved = RecordingReviewToast.saved(name: "Take 3", songTitle: "Break it to Me")
        #expect(saved.message == "Take 3 saved to Break it to Me")
        #expect(!saved.offersUndo && saved.duration() == 2.2)
        let deleted = RecordingReviewToast.deleted(name: "Take 3")
        #expect(deleted.message == "Take 3 deleted")
        #expect(deleted.offersUndo && deleted.duration() == 3.5)
        #expect(deleted.duration(voiceOverRunning: true) > 3.5)
    }

    @Test func voiceOverScrubsATenthOfTheTakeAtLeastASecond() {
        #expect(RecordingReviewFormat.adjustedPosition(0, duration: 40, increment: true) == 4)
        #expect(RecordingReviewFormat.adjustedPosition(0, duration: 5, increment: true) == 1)
        #expect(RecordingReviewFormat.adjustedPosition(4.5, duration: 5, increment: true) == 5)
        #expect(RecordingReviewFormat.adjustedPosition(0.5, duration: 5, increment: false) == 0)
    }

    // MARK: - Save, Delete and Undo

    @Test @MainActor func aStoppedTakeOpensItsReviewOnceItIsSaved() async throws {
        let h = try ReviewHarness()
        defer { h.cleanUp() }
        let review = try await h.recordTake(seconds: 8)
        #expect(review.projectId == "song-a")
        #expect(review.name == "Take 1")
        #expect(review.duration == 8)
        #expect(review.waveform.count == 44)
        #expect(review.peakDecibels == -34)
        #expect(FileManager.default.fileExists(atPath: review.url.path))
        #expect(h.service.deletedReview == nil)
    }

    @Test @MainActor func saveKeepsTheTakeUnderItsNameAndClosesTheCard() async throws {
        let h = try ReviewHarness()
        defer { h.cleanUp() }
        let review = try await h.recordTake(seconds: 3)

        #expect(h.service.saveReview(name: "  Chorus idea  ") == "Chorus idea")
        #expect(h.service.pendingReview == nil)
        #expect(h.publisher.renamed.last?.name == "Chorus idea.m4a")
        #expect(h.publisher.renamed.last?.url == review.url)
        #expect(FileManager.default.fileExists(atPath: review.url.path))
        // Nothing left to save.
        #expect(h.service.saveReview(name: "again") == nil)
    }

    @Test @MainActor func aBlankNameSavesTheTakeNumber() async throws {
        let h = try ReviewHarness()
        defer { h.cleanUp() }
        _ = try await h.recordTake(seconds: 3)
        #expect(h.service.saveReview(name: "   ") == "Take 1")
        #expect(h.publisher.renamed.last?.name == "Take 1.m4a")
    }

    @Test @MainActor func deleteTrashesTheTakeAndUndoReopensItsCard() async throws {
        let h = try ReviewHarness()
        defer { h.cleanUp() }
        let review = try await h.recordTake(seconds: 5)

        #expect(h.service.deleteReview(name: "Verse sketch"))
        #expect(h.service.pendingReview == nil)
        #expect(!FileManager.default.fileExists(atPath: review.url.path))
        let deleted = try #require(h.service.deletedReview)
        #expect(deleted.snapshot.name == "Verse sketch")

        #expect(h.service.undoDeletedReview())
        let reopened = try #require(h.service.pendingReview)
        #expect(reopened.id == review.id)
        #expect(reopened.name == "Verse sketch")
        #expect(reopened.duration == review.duration)
        #expect(FileManager.default.fileExists(atPath: reopened.url.path))
        #expect(h.service.deletedReview == nil)
        // Undo is spent.
        #expect(!h.service.undoDeletedReview())
    }

    @Test @MainActor func afterTheUndoWindowTheTakeStaysInTheTrash() async throws {
        let h = try ReviewHarness()
        defer { h.cleanUp() }
        let review = try await h.recordTake(seconds: 2)
        #expect(h.service.deleteReview(name: review.name))
        h.service.forgetDeletedReview()
        #expect(!h.service.undoDeletedReview())
        #expect(h.service.pendingReview == nil)
        #expect(!FileManager.default.fileExists(atPath: review.url.path))
    }

    @Test @MainActor func undoDuringANewTakesReviewRestoresTheTakeAndKeepsTheNewCard() async throws {
        let h = try ReviewHarness()
        defer { h.cleanUp() }
        let first = try await h.recordTake(seconds: 2)
        #expect(h.service.deleteReview(name: "First"))
        let second = try await h.recordTake(seconds: 4)
        #expect(h.service.deletedReview?.snapshot.id == first.id)
        #expect(h.service.undoDeletedReview())
        #expect(FileManager.default.fileExists(atPath: first.url.path))
        #expect(h.service.pendingReview?.id == second.id)
        #expect(h.service.deletedReview == nil)
    }

    @Test @MainActor func aTakeThatFailsToFinishOpensNoReview() async throws {
        let h = try ReviewHarness()
        defer { h.cleanUp() }
        await h.service.startRecording(projectId: "song-a")
        let recorder = try #require(h.recorders.last)
        h.service.stopRecording()
        recorder.delegate?.audioRecorderDidFinishRecording?(recorder, successfully: false)
        try await Task.sleep(for: .milliseconds(50))
        #expect(h.service.pendingReview == nil)
    }
}

// MARK: - Harness

private final class ReviewTestRecorder: AVAudioRecorder {
    override func record() -> Bool { true }
    override func stop() {}
    override func pause() {}
}

/// A library that moves files the way the real one does, without SwiftData.
@MainActor
private final class FakeRecordingLibrary: RecordingPublishing {
    let root: URL
    private(set) var renamed: [(url: URL, name: String)] = []

    init(root: URL) { self.root = root }

    func publishFinished(_ staged: URL, projectId: String, preferredName: String, origin: Recording.Origin, id: String?, finishedAt: Date?) throws -> URL {
        let folder = root.appendingPathComponent("live/\(projectId)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let destination = folder.appendingPathComponent("\(id ?? UUID().uuidString).\(staged.pathExtension)")
        try FileManager.default.moveItem(at: staged, to: destination)
        return destination
    }

    func renameRecording(at url: URL, to displayName: String) throws {
        renamed.append((url, displayName))
    }

    func trashRecording(at url: URL, trashedAt: Date) throws -> TrashedVoiceMemo {
        let projectId = url.deletingLastPathComponent().lastPathComponent
        let folder = root.appendingPathComponent("trash/\(projectId)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let destination = folder.appendingPathComponent(url.lastPathComponent)
        try FileManager.default.moveItem(at: url, to: destination)
        return TrashedVoiceMemo(url: destination, projectId: projectId, originalName: url.lastPathComponent, deletedAt: trashedAt,
                                recordingId: url.deletingPathExtension().lastPathComponent)
    }

    func untrashRecording(_ trashed: TrashedVoiceMemo) throws -> URL {
        let destination = root.appendingPathComponent("live/\(trashed.projectId)/\(trashed.url.lastPathComponent)")
        try FileManager.default.moveItem(at: trashed.url, to: destination)
        return destination
    }

    func withGate<T>(_ body: () async throws -> T) async rethrows -> T { try await body() }

    func deleteTrashedFile(_ trashed: TrashedVoiceMemo, sha256: String, bytes: Int64) throws {
        try FileManager.default.removeItem(at: trashed.url)
    }
}

@MainActor
private final class ReviewHarness {
    let root: URL
    let publisher: FakeRecordingLibrary
    let service: VoiceMemoService
    private let clock: Box<Date>
    private let made: Box<[ReviewTestRecorder]>

    var recorders: [ReviewTestRecorder] { made.value }

    final class Box<Value>: @unchecked Sendable {
        var value: Value
        init(_ value: Value) { self.value = value }
    }

    init() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("recording-review-\(UUID().uuidString)", isDirectory: true)
        let clock = Box(Date(timeIntervalSince1970: 1_000))
        let made = Box<[ReviewTestRecorder]>([])
        self.clock = clock
        self.made = made
        publisher = FakeRecordingLibrary(root: root)
        service = VoiceMemoService(
            sessionTransitions: VoiceMemoAudioSessionTransitions(activateRecording: {}, activatePlayback: {}, deactivate: {}),
            stagingRoot: root.appendingPathComponent("staging", isDirectory: true),
            requestRecordingPermission: { true },
            makeRecorder: { url, delegate in
                let settings: [String: Any] = [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44_100, AVNumberOfChannelsKey: 1]
                guard let recorder = try? ReviewTestRecorder(url: url, settings: settings) else { return nil }
                recorder.delegate = delegate
                made.value.append(recorder)
                return recorder
            },
            now: { clock.value }
        )
        service.publisher = publisher
        service.offersReview = true
    }

    /// Records, stops and finishes a take of `seconds`; returns its review.
    func recordTake(seconds: TimeInterval) async throws -> RecordingReviewSnapshot {
        await service.startRecording(projectId: "song-a")
        let recorder = try #require(recorders.last)
        clock.value += seconds
        service.stopRecording()
        try Data([0, 1, 2]).write(to: recorder.url)
        recorder.delegate?.audioRecorderDidFinishRecording?(recorder, successfully: true)
        var tries = 0
        while service.pendingReview?.url.deletingPathExtension().lastPathComponent != recorder.url.deletingLastPathComponent().lastPathComponent,
              tries < 300 {
            tries += 1
            try await Task.sleep(for: .milliseconds(10))
        }
        return try #require(service.pendingReview)
    }

    func cleanUp() {
        try? FileManager.default.removeItem(at: root)
    }
}
