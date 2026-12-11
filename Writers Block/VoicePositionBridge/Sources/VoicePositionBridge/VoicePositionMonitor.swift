import Foundation
#if os(iOS) && VOICE_POSITION_KIT_AVAILABLE && canImport(VoicePositionKit)
import VoicePositionKit
#endif

/// Committed horizontal direction of the user's voice relative to the iPhone.
public enum VoicePositionSide: String, Equatable, Sendable {
    case left
    case ahead
    case right
}

/// Estimated voice distance from the iPhone (available for the desk pose when
/// `VoicePosition.mfxl` is bundled).
public enum VoicePositionDistance: String, Equatable, Sendable {
    case small
    case large
}

/// Device pose sensed for the direction/distance classifier.
public enum VoicePositionPose: String, Equatable, Sendable {
    case hand
    case desk
}

/// Thin wrapper around Libraries.dev's `VoicePositionKit` (iOS 17+, iPhone).
/// Compiles to a zero-overhead no-op on macOS or when the gitignored local kit
/// is absent (e.g. CI or a fresh public clone).
@MainActor
public final class VoicePositionMonitor {
    #if os(iOS) && VOICE_POSITION_KIT_AVAILABLE && canImport(VoicePositionKit)
    // Instantiate a fresh `VoicePosition` per start because VoicePositionKit 0.2
    // computes `ownsMeter = self.meter == nil && !meter.isRunning` and retains
    // `self.meter` across `stop()`, which would skip `meter.stop()` on reuse.
    private var voice: VoicePosition?
    private var storedReadsDistance = true
    private var isRunning = false
    private var isStarting = false
    private var runGeneration: UInt64 = 0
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
        return (voice ?? VoicePosition()).isModelLoaded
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

    public var side: VoicePositionSide? {
        #if os(iOS) && VOICE_POSITION_KIT_AVAILABLE && canImport(VoicePositionKit)
        guard isRunning, let side = voice?.side else { return nil }
        switch side {
        case .left: return .left
        case .ahead: return .ahead
        case .right: return .right
        }
        #else
        return nil
        #endif
    }

    public var distance: VoicePositionDistance? {
        #if os(iOS) && VOICE_POSITION_KIT_AVAILABLE && canImport(VoicePositionKit)
        guard isRunning, let distance = voice?.distance else { return nil }
        switch distance {
        case .small: return .small
        case .large: return .large
        }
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

    public var pose: VoicePositionPose {
        #if os(iOS) && VOICE_POSITION_KIT_AVAILABLE && canImport(VoicePositionKit)
        switch voice?.pose {
        case .desk: return .desk
        case .hand, .none: return .hand
        }
        #else
        return .hand
        #endif
    }

    public var level: Double {
        #if os(iOS) && VOICE_POSITION_KIT_AVAILABLE && canImport(VoicePositionKit)
        return isRunning ? (voice?.level ?? 0) : 0
        #else
        return 0
        #endif
    }

    /// Set false while the app plays its own audio so the distance model holds
    /// instead of reading speaker output.
    public var readsDistance: Bool {
        get {
            #if os(iOS) && VOICE_POSITION_KIT_AVAILABLE && canImport(VoicePositionKit)
            return storedReadsDistance
            #else
            return true
            #endif
        }
        set {
            #if os(iOS) && VOICE_POSITION_KIT_AVAILABLE && canImport(VoicePositionKit)
            storedReadsDistance = newValue
            voice?.readsDistance = newValue
            #endif
        }
    }

    /// Starts stereo voice-position sensing if `VoicePositionKit` is linked.
    /// Errors (mono mic, denied permission, simulator) are ignored so memo
    /// recording never fails when stereo direction sensing is unavailable.
    public func start() async {
        #if os(iOS) && VOICE_POSITION_KIT_AVAILABLE && canImport(VoicePositionKit)
        guard !isRunning && !isStarting else { return }
        isStarting = true
        runGeneration &+= 1
        let generation = runGeneration
        let instance = VoicePosition()
        instance.readsDistance = storedReadsDistance
        voice = instance
        do {
            try await instance.start()
            isStarting = false
            if generation == runGeneration && !Task.isCancelled {
                isRunning = true
            } else {
                instance.stop()
                if voice === instance { voice = nil }
                isRunning = false
            }
        } catch {
            instance.stop()
            if voice === instance { voice = nil }
            isStarting = false
            isRunning = false
        }
        #endif
    }

    public func stop() {
        #if os(iOS) && VOICE_POSITION_KIT_AVAILABLE && canImport(VoicePositionKit)
        runGeneration &+= 1
        let active = voice
        voice = nil
        isRunning = false
        active?.stop()
        #endif
    }
}
