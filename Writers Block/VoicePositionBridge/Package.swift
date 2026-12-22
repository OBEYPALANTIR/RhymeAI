// swift-tools-version: 5.9
import Foundation
import PackageDescription

// Optional local bridge for Libraries.dev's VoicePositionKit (Model License).
// VoicePositionKit is never committed to this public repository. When its Swift
// sources are unpacked locally under `LocalVendor/VoicePositionKit/` (gitignored),
// this manifest compiles `VoicePositionKit` against the local session-respecting
// `VoiceCore` target (MIT, adapted from Libraries.dev @ 9194b0e2 so it never
// mutates AVAudioSession mid-take); when absent (CI or a fresh public clone),
// it builds a zero-dependency no-op stub.
let vendorSources = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent()
    .appendingPathComponent("LocalVendor/VoicePositionKit/VoicePosition.swift")
    .standardizedFileURL
    .path
let hasLocalKit = FileManager.default.fileExists(atPath: vendorSources)

var targets: [Target] = []

if hasLocalKit {
    targets.append(
        .target(
            name: "VoicePositionAudioCore",
            path: "Sources/VoicePositionAudioCore"
        )
    )
    targets.append(
        .target(
            name: "VoicePositionKit",
            dependencies: ["VoicePositionAudioCore"],
            path: "LocalVendor/VoicePositionKit",
            swiftSettings: [.unsafeFlags(["-module-alias", "VoiceCore=VoicePositionAudioCore"])]
        )
    )
    targets.append(
        .target(
            name: "VoicePositionBridge",
            dependencies: ["VoicePositionKit"],
            swiftSettings: [.define("VOICE_POSITION_KIT_AVAILABLE")]
        )
    )
} else {
    targets.append(
        .target(
            name: "VoicePositionBridge"
        )
    )
}

let package = Package(
    name: "VoicePositionBridge",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "VoicePositionBridge", targets: ["VoicePositionBridge"]),
    ],
    targets: targets
)
