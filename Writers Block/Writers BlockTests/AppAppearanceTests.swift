import SwiftUI
import Testing
@testable import Writers_Block

struct AppAppearanceTests {
    @Test
    func rawValuesRoundTrip() {
        let expectedValues: [(String, AppAppearanceStyle)] = [
            ("ink", .ink),
            ("paper", .paper),
            ("graphite", .graphite),
        ]

        for (rawValue, style) in expectedValues {
            #expect(style.rawValue == rawValue)
            #expect(AppAppearanceStyle(rawValue: rawValue) == style)
        }
    }

    @Test
    func storageKeyAndDisplayNamesAreStable() {
        #expect(AppAppearanceStyle.storageKey == "appAppearanceStyle")
        #expect(AppAppearanceStyle.allCases.map(\.displayName) == ["Ink", "Paper", "Graphite"])
    }

    @Test
    func unknownValuesFallBackToInk() {
        #expect(AppAppearanceStyle.resolve(nil) == .ink)
        #expect(AppAppearanceStyle.resolve("neon") == .ink)
    }

    @Test
    func graphiteIsTheOnlyDarkAppearance() {
        #expect(AppAppearanceStyle.ink.preferredColorScheme == .light)
        #expect(AppAppearanceStyle.paper.preferredColorScheme == .light)
        #expect(AppAppearanceStyle.graphite.preferredColorScheme == .dark)
    }

    @Test
    func graphiteIsTheOnlyDarkAnalysisPalette() {
        #expect(!AppAppearanceStyle.ink.usesDarkAnalysisPalette)
        #expect(!AppAppearanceStyle.paper.usesDarkAnalysisPalette)
        #expect(AppAppearanceStyle.graphite.usesDarkAnalysisPalette)
    }

    @Test
    func textureGeometryIsCachedByAppearanceLayerAndResolvedSize() {
        let cache = AppearanceTexturePathCache()
        let phoneSize = CGRect(x: 0, y: 0, width: 393, height: 852)

        _ = cache.path(for: .paper, layer: .paperRules, in: phoneSize)
        _ = cache.path(for: .paper, layer: .paperRules, in: phoneSize)
        #expect(cache.generatedPathCount == 1)

        _ = cache.path(for: .paper, layer: .grain, in: phoneSize)
        _ = cache.path(for: .graphite, layer: .grain, in: phoneSize)
        _ = cache.path(
            for: .paper,
            layer: .paperRules,
            in: CGRect(x: 0, y: 0, width: 852, height: 393)
        )
        #expect(cache.generatedPathCount == 4)
    }

    @Test
    func grainPlacesOneStableMarkPerGridCell() {
        // 16pt rows; 16pt columns on Ink, 22pt elsewhere.
        let rect = CGRect(x: 0, y: 0, width: 352, height: 160)
        func markCount(_ path: CGPath) -> Int {
            var count = 0
            path.applyWithBlock { element in
                if element.pointee.type == .moveToPoint { count += 1 }
            }
            return count
        }

        #expect(markCount(AppearanceTexturePathCache.grainPath(appearance: .ink, in: rect)) == 22 * 10)
        #expect(markCount(AppearanceTexturePathCache.grainPath(appearance: .paper, in: rect)) == 16 * 10)
        #expect(markCount(AppearanceTexturePathCache.grainPath(appearance: .graphite, in: rect)) == 16 * 10)
        #expect(
            AppearanceTexturePathCache.grainPath(appearance: .paper, in: rect)
                == AppearanceTexturePathCache.grainPath(appearance: .paper, in: rect)
        )
    }

    @Test
    func lightRhymePaletteMatchesApprovedContrastSafeTokens() {
        #expect(AppAppearanceStyle.ink.analysisRhymeHexValues == [
            0xB91C1C,
            0x92400E,
            0x166534,
            0x0369A1,
            0x6D28D9,
            0xBE185D,
            0x9A3412,
            0x155E75,
            0x056D4E,
            0x7E22CE,
            0x854D0E,
            0x3F6212,
        ])
        #expect(AppAppearanceStyle.paper.analysisRhymeHexValues == AppAppearanceStyle.ink.analysisRhymeHexValues)
    }

    @Test
    func statusColorsAdaptToTheResolvedAppearance() {
        #expect(AppAppearanceStyle.ink.statusWarningHexValue == 0x92400E)
        #expect(AppAppearanceStyle.paper.statusWarningHexValue == 0x92400E)
        #expect(AppAppearanceStyle.graphite.statusWarningHexValue == 0xFFB95B)
        #expect(AppAppearanceStyle.ink.statusSuccessHexValue == 0x047857)
        #expect(AppAppearanceStyle.paper.statusSuccessHexValue == 0x047857)
        #expect(AppAppearanceStyle.graphite.statusSuccessHexValue == 0x6EE7B7)
        #expect(AppAppearanceStyle.ink.statusOnSuccessHexValue == 0xFFFFFF)
        #expect(AppAppearanceStyle.paper.statusOnSuccessHexValue == 0xFFFFFF)
        #expect(AppAppearanceStyle.graphite.statusOnSuccessHexValue == 0x003824)
        for style in [AppAppearanceStyle.ink, .paper, .graphite] {
            #expect(Self.hex(style.palette.success) == style.statusSuccessHexValue)
            #expect(Self.hex(style.palette.onSuccess) == style.statusOnSuccessHexValue)
            #expect(Self.contrast(style.statusSuccessHexValue, style.statusOnSuccessHexValue) >= 4.5, "\(style) onSuccess on success")
            #expect(Self.contrast(style.statusSuccessHexValue, Self.hex(style.palette.surface)) >= 3, "\(style) success fill on card surface")
        }
        #expect(AppAppearanceStyle.ink.statusErrorHexValue == 0xB3261E)
        #expect(AppAppearanceStyle.graphite.statusErrorHexValue == 0xFFB4AB)
    }

    @Test
    func placeholderColorsRemainReadableOnInteractiveSurfaces() {
        #expect(AppAppearanceStyle.ink.placeholderHexValue == 0x5E5E58)
        #expect(AppAppearanceStyle.paper.placeholderHexValue == 0x5D574E)
        #expect(AppAppearanceStyle.graphite.placeholderHexValue == 0xAAA49A)
    }

    /// WCAG non-text contrast (3:1): a switch's on track against its white
    /// thumb and the canvas, and disabled labels against the canvas and the
    /// raised surface they sit on, read from the palettes, against the ratios DESIGN.md states.
    @Test
    func switchTracksAndDisabledInkMeetNonTextContrast() {
        for style in [AppAppearanceStyle.ink, .paper, .graphite] {
            let canvas = Self.hex(style.palette.canvas)
            let raised = Self.hex(style.palette.raisedSurface)
            #expect(Self.hex(style.palette.disabledInk) == style.disabledInkHexValue)
            #expect(Self.contrast(style.switchTrackHexValue, 0xFFFFFF) >= 3, "\(style) track to thumb")
            #expect(Self.contrast(style.switchTrackHexValue, canvas) >= 3, "\(style) track to canvas")
            // DESIGN.md: at least 4.1:1 on the canvas and 3.3:1 on the raised surface.
            #expect(Self.contrast(style.disabledInkHexValue, canvas) >= 4.1, "\(style) disabled ink on canvas")
            #expect(Self.contrast(style.disabledInkHexValue, raised) >= 3.3, "\(style) disabled ink on raised")
        }
        // DESIGN.md: the Graphite track is 4.5:1 to the thumb and at least 3.9:1 to the canvas.
        let graphiteCanvas = Self.hex(AppAppearanceStyle.graphite.palette.canvas)
        #expect(Self.contrast(AppAppearanceStyle.graphite.switchTrackHexValue, 0xFFFFFF) >= 4.5)
        #expect(Self.contrast(AppAppearanceStyle.graphite.switchTrackHexValue, graphiteCanvas) >= 3.9)
        // Ink and Paper keep their action-coloured tracks.
        #expect(AppAppearanceStyle.ink.switchTrackHexValue == 0x050505)
        #expect(AppAppearanceStyle.paper.switchTrackHexValue == 0x302E2A)
    }

    @Test
    func lightEmeraldAndSelectedLyricsMeetAAContrastAcrossAppearances() {
        #expect(AppAppearanceStyle.analysisRhymeHexValues(dark: false)[8] == 0x056D4E)
        #expect(AppAppearanceStyle.analysisSyllableHexValue(for: 1, dark: false) == 0x056D4E)
        #expect(AppAppearanceStyle.ink.statusSuccessHexValue == 0x047857)

        for style in AppAppearanceStyle.allCases {
            let canvas = Self.hex(style.palette.canvas)
            let selection = style.lyricSelectionHexValue
            let primary = Self.hex(style.palette.primaryInk)
            let surface = Self.hex(style.palette.surface)
            let rhymes = style.analysisRhymeHexValues
            let syllables = style.analysisSyllableHexValues
            for background in [canvas, selection] {
                for foreground in [primary] + rhymes + syllables {
                    let ratio = Self.contrast(foreground, background)
                    #expect(ratio >= 4.5, "\(style): \(String(foreground, radix: 16)) on \(String(background, radix: 16)) is \(ratio):1")
                }
            }
            let trashErrorRatio = Self.contrast(style.statusErrorHexValue, surface)
            #expect(trashErrorRatio >= 4.5, "\(style) Delete Forever error on surface is \(trashErrorRatio):1")
            let trashDisabledRatio = Self.contrast(style.disabledInkHexValue, surface)
            #expect(trashDisabledRatio >= 3.3, "\(style) Delete Forever disabled on surface is \(trashDisabledRatio):1")
        }
    }

    /// A palette colour back as its sRGB hex value.
    private static func hex(_ color: Color) -> UInt32 {
        let resolved = color.resolve(in: EnvironmentValues())
        func byte(_ c: Float) -> UInt32 { UInt32((Double(c) * 255).rounded()) }
        return byte(resolved.red) << 16 | byte(resolved.green) << 8 | byte(resolved.blue)
    }

    private static func contrast(_ a: UInt32, _ b: UInt32) -> Double {
        func luminance(_ hex: UInt32) -> Double {
            func channel(_ shift: UInt32) -> Double {
                let c = Double((hex >> shift) & 0xFF) / 255
                return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * channel(16) + 0.7152 * channel(8) + 0.0722 * channel(0)
        }
        let (l1, l2) = (luminance(a), luminance(b))
        return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
    }
}
