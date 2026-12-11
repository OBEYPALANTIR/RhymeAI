// swift-tools-version: 5.9
import Foundation
import PackageDescription

// Optional local bridge for Libraries.dev's VoicePositionKit (Model License).
// VoicePositionKit is never committed to this public repository. When its Swift
// sources are unpacked locally under `LocalVendor/VoicePositionKit/` (gitignored),
// this manifest compiles `VoicePositionKit` against the exact pinned `Libraries.dev`
// revision shared with `Writers Block.xcodeproj`; when absent (CI or a fresh public
// clone), it builds a no-op stub so Xcode resolves and builds cleanly.
let vendorSources = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent()
    .appendingPathComponent("LocalVendor/VoicePositionKit/VoicePosition.swift")
    .standardizedFileURL
    .path
let hasLocalKit = FileManager.default.fileExists(atPath: vendorSources)

var packageDependencies: [Package.Dependency] = []
var targets: [Target] = []

if hasLocalKit {
    packageDependencies.append(
        .package(
            url: "https://github.com/Jakubantalik/Libraries.dev",
            revision: "9194b0e215390773abbc753da506b35a081ad501"
        )
    )
    targets.append(
        .target(
            name: "VoicePositionKit",
            dependencies: [.product(name: "VoiceCore", package: "Libraries.dev")],
            path: "LocalVendor/VoicePositionKit"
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
    dependencies: packageDependencies,
    targets: targets
)
