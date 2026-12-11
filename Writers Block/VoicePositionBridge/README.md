# VoicePositionBridge (Optional Local Kit Integration)

Wraps Libraries.dev's **Voice Position (beta)** (`VoicePositionKit`, iOS 17+ iPhone stereo microphones) so `Writers Block` can steer the editor recording pill's `VoiceGlow` beam toward the speaker's horizontal direction (`pan`) and react to estimated desk distance (`soundsFar` / `distanceBelief`) without ever committing proprietary Model-License files to this public repository.

## Audio session ownership

`VoicePositionBridge` compiles `VoicePositionKit` against a local MIT-attributed, session-respecting `VoiceCore` target (`Sources/VoiceCore/`) rather than upstream `VoiceCore.VoiceMeter`. That keeps `AVAudioSession` exclusively under `VoiceMemoAudioSessionTransitions`'s serial queue:

- Recording stays non-mixable (`.defaultToSpeaker`, never `.mixWithOthers`) so other apps' audio cannot bleed into voice memos.
- Built-in stereo capture is requested only when `.builtInMic` is already the active route input (never calling `setPreferredInput`), leaving wired headset, USB, and Bluetooth microphones untouched.
- Stopping or pausing on interruptions tears down the read-only `AVAudioEngine` observer without calling `AVAudioSession.setActive(false)`.

## Local setup (optional)

1. Download **VoicePositionKit** (`VoicePositionKit-iOS-0.2.zip`, Install tab) and the **VoicePosition model** (`VoicePosition-2.0.zip`, Model only tab) from https://libraries.dev/voice-position (free account).
2. Copy the Swift files from `VoicePositionKit/Sources/VoicePositionKit/` into:
   `Writers Block/VoicePositionBridge/LocalVendor/VoicePositionKit/`
   (alongside `LICENSE-MODEL.md` in `LocalVendor/`).
3. Copy `VoicePosition.mfxl` into:
   `Writers Block/Writers Block/Resources/VoicePosition.mfxl`
4. After adding or removing `LocalVendor/`, run **File → Packages → Reset Package Caches** in Xcode (or `xcodebuild -resolvePackageDependencies`) so SwiftPM re-evaluates `Package.swift`.

Both paths are listed in `.gitignore` and must never be committed to a public repository. When those local files are absent (such as in GitHub Actions CI or a fresh clone), `VoicePositionBridge` compiles a zero-dependency no-op stub and `FloatingMicButton` keeps `.rest` motion.

## License & Release Builds

`VoicePositionKit` and `VoicePosition.mfxl` are governed by the **Libraries.dev Model License** (`LICENSE-MODEL.md`): free for development, prototypes, and non-commercial apps; commercial releases require Libraries.dev Pro, Business, or Enterprise.

> **Important:** Archiving or building Release from a local checkout that contains `LocalVendor/` or `Resources/VoicePosition.mfxl` will link `VoicePositionKit` and bundle `VoicePosition.mfxl` into that archive. Remove both local paths (and reset package caches) before creating a commercial App Store / TestFlight distribution build unless covered by a Libraries.dev commercial license.
