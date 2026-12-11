import CoreGraphics
import Foundation

/// Pure deterministic geometry, motion, and CoreGraphics rendering for the
/// Gradient Floor rewrite-loading highlight: two softly blurred, counter-drifting,
/// morphing colour lobes glowing upward from the bottom edge of each selected
/// lyric line (`#0073FF` floor -> `#FF0055` mid -> `#FF7700` crest, 3.0 s loop).
enum RewriteGradientFloorMotion {
    static let loopDuration: CFTimeInterval = 3.0
    static let stableProgress: CGFloat = 0.22

    static let lightIntensity: CGFloat = 0.56
    static let darkIntensity: CGFloat = 0.68
    static let macLightIntensity: CGFloat = 0.40
    static let macDarkIntensity: CGFloat = 0.50
    static let loadingBaseFillMultiplier: CGFloat = 0.55

    struct FloorLobe: Equatable {
        let centerX: CGFloat
        let centerY: CGFloat
        let radiusX: CGFloat
        let radiusY: CGFloat
    }

    struct Frame: Equatable {
        let primary: FloorLobe
        let secondary: FloorLobe
    }

    static func normalize(_ progress: CGFloat) -> CGFloat {
        let mod = progress.truncatingRemainder(dividingBy: 1)
        return mod < 0 ? mod + 1 : mod
    }

    static func advancedProgress(from progress: CGFloat, elapsed: CFTimeInterval) -> CGFloat {
        guard elapsed > 0 else { return normalize(progress) }
        return normalize(progress + CGFloat(elapsed / loopDuration))
    }

    static func intensity(isDark: Bool, overlaysText: Bool = false) -> CGFloat {
        if overlaysText {
            return isDark ? macDarkIntensity : macLightIntensity
        }
        return isDark ? darkIntensity : lightIntensity
    }

    static func frame(progress: CGFloat) -> Frame {
        let p = normalize(progress)
        let angle = p * 2 * .pi
        let primary = FloorLobe(
            centerX: 0.50 + 0.24 * sin(angle),
            centerY: 1.06,
            radiusX: 0.62 + 0.12 * cos(angle),
            radiusY: 0.72 + 0.14 * sin(angle + 0.8)
        )
        let secondary = FloorLobe(
            centerX: 0.50 - 0.26 * sin(angle + 0.7),
            centerY: 1.04,
            radiusX: 0.54 + 0.14 * sin(2 * angle + 0.4),
            radiusY: 0.64 + 0.14 * cos(angle - 0.5)
        )
        return Frame(primary: primary, secondary: secondary)
    }
}

enum RewriteGradientFloorRenderer {
    private static let colorSpace = CGColorSpaceCreateDeviceRGB()

    /// Draws the rounded selection highlight rect into `context`. When
    /// `isLoading` is true, renders the two-layer drifting Gradient Floor glow
    /// upward from the bottom edge beneath the crisp 1 pt border.
    static func draw(
        in context: CGContext,
        rects: [CGRect],
        cornerRadius: CGFloat,
        fill: CGColor,
        stroke: CGColor,
        isLoading: Bool,
        progress: CGFloat,
        intensity: CGFloat
    ) {
        guard !rects.isEmpty else { return }

        let baseFill: CGColor = {
            guard isLoading else { return fill }
            return fill.copy(alpha: fill.alpha * RewriteGradientFloorMotion.loadingBaseFillMultiplier) ?? fill
        }()
        let floorFrame = isLoading ? RewriteGradientFloorMotion.frame(progress: progress) : nil

        for rect in rects {
            guard rect.width > 0, rect.height > 0 else { continue }
            let clampedRadius = min(cornerRadius, rect.width / 2, rect.height / 2)
            let path = CGPath(
                roundedRect: rect,
                cornerWidth: clampedRadius,
                cornerHeight: clampedRadius,
                transform: nil
            )

            // 1. Calm base tint
            context.saveGState()
            context.setFillColor(baseFill)
            context.addPath(path)
            context.fillPath()
            context.restoreGState()

            // 2. Clipped Gradient Floor (3-stop bottom wash + two 3-stop morphing elliptical lobes)
            if let floorFrame {
                context.saveGState()
                context.addPath(path)
                context.clip()
                drawFloorWash(in: context, rect: rect, intensity: intensity)
                drawEllipticalLobe(
                    in: context,
                    rect: rect,
                    lobe: floorFrame.primary,
                    inner: rgba(0.0, 0.451, 1.0, intensity * 0.85),
                    mid: rgba(1.0, 0.0, 0.333, intensity * 0.68),
                    outer: rgba(1.0, 0.467, 0.0, 0.0)
                )
                drawEllipticalLobe(
                    in: context,
                    rect: rect,
                    lobe: floorFrame.secondary,
                    inner: rgba(1.0, 0.0, 0.333, intensity * 0.68),
                    mid: rgba(1.0, 0.467, 0.0, intensity * 0.44),
                    outer: rgba(1.0, 0.467, 0.0, 0.0)
                )
                context.restoreGState()
            }

            // 3. Crisp 1 pt outline
            context.saveGState()
            context.setStrokeColor(stroke)
            context.setLineWidth(1.0)
            context.addPath(path)
            context.strokePath()
            context.restoreGState()
        }
    }

    private static func drawFloorWash(in context: CGContext, rect: CGRect, intensity: CGFloat) {
        let colors = [
            rgba(1.0, 0.467, 0.0, 0.0),
            rgba(1.0, 0.0, 0.333, intensity * 0.34),
            rgba(0.0, 0.451, 1.0, intensity * 0.46),
        ] as CFArray
        let locations: [CGFloat] = [0.22, 0.68, 1.0]
        guard let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: locations) else {
            return
        }
        context.drawLinearGradient(
            gradient,
            start: CGPoint(x: rect.midX, y: rect.minY),
            end: CGPoint(x: rect.midX, y: rect.maxY),
            options: []
        )
    }

    private static func drawEllipticalLobe(
        in context: CGContext,
        rect: CGRect,
        lobe: RewriteGradientFloorMotion.FloorLobe,
        inner: CGColor,
        mid: CGColor,
        outer: CGColor
    ) {
        let cx = rect.minX + rect.width * lobe.centerX
        let cy = rect.minY + rect.height * lobe.centerY
        let rx = max(1, rect.width * lobe.radiusX)
        let ry = max(1, rect.height * lobe.radiusY)

        let colors = [inner, mid, outer] as CFArray
        let locations: [CGFloat] = [0.0, 0.50, 1.0]
        guard let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: locations) else {
            return
        }

        context.saveGState()
        context.translateBy(x: cx, y: cy)
        context.scaleBy(x: rx, y: ry)
        context.drawRadialGradient(
            gradient,
            startCenter: .zero,
            startRadius: 0,
            endCenter: .zero,
            endRadius: 1,
            options: []
        )
        context.restoreGState()
    }

    private static func rgba(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat) -> CGColor {
        CGColor(colorSpace: colorSpace, components: [r, g, b, a])!
    }
}
