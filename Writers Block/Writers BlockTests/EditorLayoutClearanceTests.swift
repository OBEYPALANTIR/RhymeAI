import CoreGraphics
import SwiftUI
import Testing
#if canImport(UIKit)
import SwiftData
import UIKit
#endif
@testable import Writers_Block

struct EditorLayoutClearanceTests {
    @Test
    func frostedTopBarExtendsIntoTopSafeAreaAndDividesBelow() {
        #expect(FrostedBarEdge.top.dividerAlignment == .bottom)
        #expect(FrostedBarEdge.top.ignoredSafeAreaEdges == .top)
    }

    @Test
    func frostedBottomBarExtendsIntoBottomSafeAreaAndDividesAbove() {
        #expect(FrostedBarEdge.bottom.dividerAlignment == .top)
        #expect(FrostedBarEdge.bottom.ignoredSafeAreaEdges == .bottom)
    }

    @Test
    func frostedBarSurfacePolicyFallsBackToSolidOnlyWhenAccessibilityRequiresIt() {
        #expect(!FrostedBarSurfacePolicy.usesSolidFallback(reduceTransparency: false, increasedContrast: false))
        #expect(FrostedBarSurfacePolicy.usesSolidFallback(reduceTransparency: true, increasedContrast: false))
        #expect(FrostedBarSurfacePolicy.usesSolidFallback(reduceTransparency: false, increasedContrast: true))
        #expect(FrostedBarSurfacePolicy.usesSolidFallback(reduceTransparency: true, increasedContrast: true))
    }

    @Test
    func frostedChromePillPolicyMatchesFrostedTintAndStrongBorderFallback() {
        #expect(FrostedBarSurfacePolicy.tintOpacity(for: .ink) == 0.40)
        #expect(FrostedBarSurfacePolicy.tintOpacity(for: .paper) == 0.40)
        #expect(FrostedBarSurfacePolicy.tintOpacity(for: .graphite) == 0.35)

        #expect(!FrostedBarSurfacePolicy.usesStrongBorder(reduceTransparency: false, increasedContrast: false))
        #expect(FrostedBarSurfacePolicy.usesStrongBorder(reduceTransparency: true, increasedContrast: false))
        #expect(FrostedBarSurfacePolicy.usesStrongBorder(reduceTransparency: false, increasedContrast: true))
        #expect(FrostedBarSurfacePolicy.usesStrongBorder(reduceTransparency: true, increasedContrast: true))
    }

    #if !os(macOS)
    @MainActor
    @Test
    func viewportBottomPaddingClearsOnlyKeyboardNeverFloatingButtons() {
        #expect(EditorView.viewportBottomPadding(keyboardVisible: false, keyboardHeight: 0) == 0)
        #expect(EditorView.viewportBottomPadding(keyboardVisible: false, keyboardHeight: 336) == 0)
        #expect(EditorView.viewportBottomPadding(keyboardVisible: true, keyboardHeight: 336) == 336)
    }

    @MainActor
    @Test
    func floatingActionClearanceReservesScrollSpaceWhenActionsAreVisible() {
        #expect(EditorView.iPhoneFloatingActionClearance(actionsVisible: false, keyboardVisible: false) == 0)
        #expect(EditorView.iPhoneFloatingActionClearance(actionsVisible: false, keyboardVisible: true) == 0)
        let phoneHiddenKeyboard = EditorView.iPhoneFloatingActionClearance(actionsVisible: true, keyboardVisible: false)
        let phoneShownKeyboard = EditorView.iPhoneFloatingActionClearance(actionsVisible: true, keyboardVisible: true)
        #expect(phoneHiddenKeyboard > RhymeAITokens.Touch.comfortable)
        #expect(phoneShownKeyboard > RhymeAITokens.Touch.comfortable)

        #expect(EditorView.iPadFloatingActionClearance(actionsVisible: false, isAccessibilitySize: false) == 0)
        let iPadStandard = EditorView.iPadFloatingActionClearance(actionsVisible: true, isAccessibilitySize: false)
        let iPadAccessibility = EditorView.iPadFloatingActionClearance(actionsVisible: true, isAccessibilitySize: true)
        #expect(iPadStandard > RhymeAITokens.Touch.comfortable)
        #expect(iPadAccessibility > iPadStandard)
    }

    @MainActor
    @Test
    func iPadSplitDividerExtendsAcrossTopAndBottomSafeAreas() throws {
        let suiteName = "EditorLayoutClearanceTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let viewModel = EditorViewModel(keychainStore: InMemoryKeychainStore(), defaults: defaults)
        viewModel.rhymeScheme = .abab
        viewModel.lyrics = (1...12).map { "Line \($0) of the verse" }.joined(separator: "\n")
        viewModel.cursorPosition = (viewModel.lyrics as NSString).length

        let size = CGSize(width: 1024, height: 768)
        let root = EditorView()
            .environmentObject(viewModel)
            .environmentObject(GGUFDownloadManager.shared)
            .environment(\.horizontalSizeClass, .regular)
            .environment(\.appAppearanceStyle, .graphite)
            .preferredColorScheme(.dark)
            .modelContainer(
                for: [SongProject.self, TrashedSongProject.self, SyncDeletionRecord.self, SyncRecordingDeletion.self, Recording.self, OneLiner.self, TrashedOneLiner.self],
                inMemory: true
            )

        let host = UIHostingController(rootView: root)
        host.overrideUserInterfaceStyle = .dark
        host.additionalSafeAreaInsets = UIEdgeInsets(top: 24, left: 0, bottom: 20, right: 0)
        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        window.overrideUserInterfaceStyle = .dark
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }
        host.view.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        host.view.layoutIfNeeded()

        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        format.preferredRange = .standard
        let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
        }
        let cgImage = try #require(image.cgImage)
        let widthPx = cgImage.width
        let heightPx = cgImage.height
        let bpp = 4
        let bpr = widthPx * bpp
        var bytes = [UInt8](repeating: 0, count: bpr * heightPx)
        // Render into an explicit 8-bit sRGB RGBA bitmap so wide-gamut simulators (16-bit half-float)
        // never scramble channel byte offsets.
        let colorSpace = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        try bytes.withUnsafeMutableBytes { rawBuffer in
            let baseAddress = try #require(rawBuffer.baseAddress)
            let bitmapContext = try #require(
                CGContext(
                    data: baseAddress,
                    width: widthPx,
                    height: heightPx,
                    bitsPerComponent: 8,
                    bytesPerRow: bpr,
                    space: colorSpace,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                )
            )
            bitmapContext.draw(cgImage, in: CGRect(x: 0, y: 0, width: widthPx, height: heightPx))
        }
        let scale = Int(format.scale)

        func luma(xPx: Int, yPx: Int) -> Int {
            let off = yPx * bpr + xPx * bpp
            return (Int(bytes[off]) + Int(bytes[off + 1]) + Int(bytes[off + 2])) / 3
        }

        // Find the continuous vertical split divider column (40%..75% of width) by requiring
        // the hairline peak across multiple body rows so cards or text cannot masquerade as it.
        let sampleYs = [180, 300, 420, 540].map { $0 * scale }
        var dividerXPx: Int?
        var bestMinDelta = 0
        for x in (widthPx * 40 / 100)...(widthPx * 75 / 100) {
            let minDelta = sampleYs.map { yPx -> Int in
                let center = luma(xPx: x, yPx: yPx)
                let left = luma(xPx: x - 6, yPx: yPx)
                let right = luma(xPx: x + 6, yPx: yPx)
                return min(center - left, center - right)
            }.min() ?? 0
            if minDelta > bestMinDelta {
                bestMinDelta = minDelta
                dividerXPx = x
            }
        }
        let xPx = try #require(dividerXPx)
        #expect(bestMinDelta >= 8, "Expected continuous vertical divider in body, got delta=\(bestMinDelta)")

        // Compare against the editor canvas on the left so frosted material variation on the
        // assistant bars does not make the top or bottom safe-area check simulator-dependent.
        let topYPx = 6 * scale
        let topCenter = luma(xPx: xPx, yPx: topYPx)
        let topLeft = luma(xPx: xPx - 6, yPx: topYPx)
        #expect(topCenter - topLeft >= 8, "Expected vertical divider to continue into top safe area (y=6pt), got left=\(topLeft) center=\(topCenter)")

        let bottomYPx = (Int(size.height) - 6) * scale
        let bottomCenter = luma(xPx: xPx, yPx: bottomYPx)
        let bottomLeft = luma(xPx: xPx - 6, yPx: bottomYPx)
        #expect(bottomCenter - bottomLeft >= 8, "Expected vertical divider to continue into bottom safe area (y=762pt), got left=\(bottomLeft) center=\(bottomCenter)")
    }
    #endif
}
