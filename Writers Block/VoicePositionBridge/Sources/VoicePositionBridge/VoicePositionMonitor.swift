import AVFoundation
import Foundation
import os
#if os(iOS) && VOICE_POSITION_KIT_AVAILABLE && canImport(VoicePositionKit)
import VoicePositionKit
#endif

/// Thin wrapper around Libraries.dev's `VoicePositionKit` (iOS 17+, iPhone).
/// Compiles to a zero-overhead no-op on macOS or when the gitignored local kit
/// is absent (e.g. CI or a fresh public clone).
///
/// Audio session ownership stays with the host app's serial queue: call
/// `configureBuiltInStereoIfCurrentInput(_:)` right after activating a recording
/// session (before starting `AVAudioRecorder`) and
/// `restoreBuiltInInputPreferenceIfNeeded(_:)` when deactivating or switching
/// to playback. `start()` and `stop()` never mutate `AVAudioSession`.
@MainActor
public final class VoicePositionMonitor {
    #if os(iOS) && VOICE_POSITION_KIT_AVAILABLE && canImport(VoicePositionKit)
    // Instantiate a fresh `VoicePosition` per start because VoicePositionKit 0.2
    // computes `ownsMeter = self.meter == nil && !meter.isRunning` and retains
    // `self.meter` across `stop()`, which would skip `meter.stop()` on reuse.
    private var voice: VoicePosition?
    private var isRunning = false
    private var runGeneration: UInt64 = 0
    private var activeStartTask: Task<Void, Never>?

    private static let sessionPreferenceLock = OSAllocatedUnfairLock(initialState: false)
    #endif

    public init() {}

    /// True when the local `VoicePositionKit` package is linked on iOS.
    public var isKitAvailable: Bool {
        #if os(iOS) && VOICE_POSITION_KIT_AVAILABLE && canImport(VoicePositionKit)
        return true
        #else
        return false
        #endif
    }

    /// True when `VoicePosition.mfxl` was found and loaded from `Bundle.main`.
    public var isModelLoaded: Bool {
        #if os(iOS) && VOICE_POSITION_KIT_AVAILABLE && canImport(VoicePositionKit)
        return PositionModelFile.bundled != nil
        #else
        return false
        #endif
    }

    /// Committed side: -1 (left) ... 1 (right), or nil while quiet / mono / unavailable.
    public var pan: Double? {
        #if os(iOS) && VOICE_POSITION_KIT_AVAILABLE && canImport(VoicePositionKit)
        return isRunning ? voice?.pan : nil
        #else
        return nil
        #endif
    }

    /// Distance belief before committing: 0 (small) ... 1 (large), or nil.
    public var distanceBelief: Double? {
        #if os(iOS) && VOICE_POSITION_KIT_AVAILABLE && canImport(VoicePositionKit)
        return isRunning ? voice?.distanceBelief : nil
        #else
        return nil
        #endif
    }

    /// True when distance is `.large` or the far belief has begun to build.
    public var soundsFar: Bool {
        #if os(iOS) && VOICE_POSITION_KIT_AVAILABLE && canImport(VoicePositionKit)
        return isRunning && (voice?.soundsFar ?? false)
        #else
        return false
        #endif
    }

    #if os(iOS)
    /// Configures the built-in mic's stereo polar pattern ONLY when `.builtInMic`
    /// is already the active route input. Never calls `setPreferredInput`, so
    /// wired headset, USB, and Bluetooth microphones remain untouched.
    /// Must run on the host's audio-session serial queue before `AVAudioRecorder` starts.
    public nonisolated static func configureBuiltInStereoIfCurrentInput(_ session: AVAudioSession) {
        #if VOICE_POSITION_KIT_AVAILABLE && canImport(VoicePositionKit)
        guard session.currentRoute.inputs.first?.portType == .builtInMic,
              let builtIn = session.availableInputs?.first(where: { $0.portType == .builtInMic })
        else { return }
        let stereoSources = builtIn.dataSources?.filter {
            $0.supportedPolarPatterns?.contains(.stereo) == true
        } ?? []
        guard let source = stereoSources.first(where: { $0.orientation == .front }) ?? stereoSources.first else {
            return
        }
        try? source.setPreferredPolarPattern(.stereo)
        try? builtIn.setPreferredDataSource(source)
        try? session.setPreferredInputOrientation(.portrait)
        sessionPreferenceLock.withLock { $0 = true }
        #endif
    }

    /// Restores the built-in mic's preferred data source when a previous recording
    /// configured stereo capture. Safe to call unconditionally on teardown.
    public nonisolated static func restoreBuiltInInputPreferenceIfNeeded(_ session: AVAudioSession) {
        #if VOICE_POSITION_KIT_AVAILABLE && canImport(VoicePositionKit)
        let shouldRestore = sessionPreferenceLock.withLock { configured -> Bool in
            guard configured else { return false }
            configured = false
            return true
        }
        guard shouldRestore,
              let builtIn = session.availableInputs?.first(where: { $0.portType == .builtInMic })
        else { return }
        try? builtIn.setPreferredDataSource(nil)
        #endif
    }
    #endif

    /// Starts stereo voice-position sensing if `VoicePositionKit` is linked.
    /// Serializes against any cancelled in-flight start so a rapid stop -> start
    /// or interruption -> resume never drops the replacement start.
    public func start() async {
        #if os(iOS) && VOICE_POSITION_KIT_AVAILABLE && canImport(VoicePositionKit)
        guard !isRunning else { return }
        let previousTask = activeStartTask
        runGeneration &+= 1
        let generation = runGeneration
        let task = Task { @MainActor [weak self] in
            if let previousTask {
                await previousTask.value
            }
            guard let self, self.runGeneration == generation, !Task.isCancelled else { return }
            let instance = VoicePosition()
            self.voice = instance
            do {
                try await instance.start()
                if self.runGeneration == generation && !Task.isCancelled {
                    self.isRunning = true
                } else {
                    instance.stop()
                    if self.voice === instance { self.voice = nil }
                    self.isRunning = false
                }
            } catch {
                instance.stop()
                if self.voice === instance { self.voice = nil }
                self.isRunning = false
            }
        }
        activeStartTask = task
        await task.value
        if runGeneration == generation {
            activeStartTask = nil
        }
        #endif
    }

    public func stop() {
        #if os(iOS) && VOICE_POSITION_KIT_AVAILABLE && canImport(VoicePositionKit)
        runGeneration &+= 1
        activeStartTask?.cancel()
        let active = voice
        voice = nil
        isRunning = false
        active?.stop()
        #endif
    }
}
