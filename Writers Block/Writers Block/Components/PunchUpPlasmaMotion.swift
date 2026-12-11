import CoreGraphics
import Foundation

/// Pure deterministic phase machine, geometry, and CoreGraphics rendering for the
/// Punch Up rewrite highlight: a rainbow plasma (cyan, electric blue, violet,
/// magenta, coral, gold; 2.4 s churn loop) that engulfs the selected word while
/// the rewrite loads, then parts outward in shimmering wisps as the replacement
/// word materialises out of it. Rephrase and Harder Rhyme keep Gradient Floor
/// (`RewriteGradientFloorMotion`); this overlay draws above the lyric text and
/// only for Punch Up.
nonisolated enum PunchUpPlasmaMotion {
    /// One full churn of the plasma lobes.
    static let loopDuration: CFTimeInterval = 2.4
    /// Ease-out engulf of the selected word (coverage 0 -> 1).
    static let consumeDuration: CFTimeInterval = 0.38
    /// Peak over the new word, then part and dissipate (within the 500 ms utilitarian cap).
    static let emergeDuration: CFTimeInterval = 0.48
    /// Share of the emerge spent at full plasma before it parts.
    static let emergePeakHold: CGFloat = 0.2
    /// Calm translucent tint alpha used under Reduce Motion so the word stays legible.
    static let reduceMotionAlpha: CGFloat = 0.44
    /// How far shimmering wisps may travel past the word rect, in points.
    static let wispOutset: CGFloat = 8
    /// Frozen loop position for the Reduce Motion static tint.
    static let stableProgress: CGFloat = 0.22
    static let lobeCount = 6
    static let wispCount = 5

    // MARK: - Palette

    nonisolated struct RGB: Equatable {
        let r: CGFloat
        let g: CGFloat
        let b: CGFloat

        init(r: CGFloat, g: CGFloat, b: CGFloat) {
            self.r = r
            self.g = g
            self.b = b
        }

        init(hex: UInt32) {
            self.init(
                r: CGFloat((hex >> 16) & 0xFF) / 255,
                g: CGFloat((hex >> 8) & 0xFF) / 255,
                b: CGFloat(hex & 0xFF) / 255
            )
        }

        var hex: UInt32 {
            func byte(_ value: CGFloat) -> UInt32 { UInt32((min(max(value, 0), 1) * 255).rounded()) }
            return byte(r) << 16 | byte(g) << 8 | byte(b)
        }

        func mixed(with other: RGB, _ amount: CGFloat) -> RGB {
            RGB(
                r: r + (other.r - r) * amount,
                g: g + (other.g - g) * amount,
                b: b + (other.b - b) * amount
            )
        }
    }

    /// Cyan, electric blue, violet, magenta, coral, luminous gold.
    static let palette: [RGB] = [
        RGB(hex: 0x00D4FF),
        RGB(hex: 0x2979FF),
        RGB(hex: 0x9D4EDD),
        RGB(hex: 0xFF006E),
        RGB(hex: 0xFF7700),
        RGB(hex: 0xFFD166),
    ]

    /// Per-appearance tuning: Ink and Paper are light canvases; Graphite is dark
    /// and lifts the palette slightly so the plasma glows rather than dulls.
    nonisolated struct Appearance: Equatable {
        let baseAlpha: CGFloat
        let lobeAlpha: CGFloat
        let wispAlpha: CGFloat
        let lift: CGFloat
    }

    static func appearance(isDark: Bool) -> Appearance {
        isDark
            ? Appearance(baseAlpha: 0.74, lobeAlpha: 0.88, wispAlpha: 0.80, lift: 0.10)
            : Appearance(baseAlpha: 0.80, lobeAlpha: 0.92, wispAlpha: 0.72, lift: 0)
    }

    // MARK: - Phases

    nonisolated enum Phase: Equatable {
        /// No plasma: not Punch Up, an error, a cancel, an apply, or Focus mode.
        case idle
        /// Loading: the plasma engulfs the word over `consumeDuration`.
        case consuming
        /// Fully covered and churning until the rewrite arrives (or Reduce Motion's static tint).
        case churning
        /// The rewrite arrived: plasma peaks, then parts over `emergeDuration`.
        case emerging
        /// The emerge finished; the calm review highlight stands alone.
        case settled
    }

    /// One highlight's plasma lifecycle. `apply` takes what the highlight says;
    /// `advance` takes display-link / timer time. No clocks, no views.
    nonisolated struct Timeline: Equatable {
        private(set) var phase: Phase = .idle
        private(set) var phaseElapsed: CFTimeInterval = 0
        private(set) var loopProgress: CGFloat = 0
        private(set) var reduceMotion = false
        /// The reveal counter when this load began; a later one means the word arrived.
        private var baselineRevealID = 0

        /// The plasma is on screen (a static tint under Reduce Motion counts).
        var isVisible: Bool {
            phase == .consuming || phase == .churning || phase == .emerging
        }

        /// A display link or timer should be running.
        var isAnimating: Bool { isVisible && !reduceMotion }

        var coverage: CGFloat {
            switch phase {
            case .idle, .settled: 0
            case .consuming: PunchUpPlasmaMotion.easeOut(CGFloat(phaseElapsed / PunchUpPlasmaMotion.consumeDuration))
            case .churning, .emerging: 1
            }
        }

        /// 0 until the word arrives, then 0 -> 1 over `emergeDuration`.
        var emergeProgress: CGFloat {
            phase == .emerging ? PunchUpPlasmaMotion.clamp01(CGFloat(phaseElapsed / PunchUpPlasmaMotion.emergeDuration)) : 0
        }

        var frame: Frame? {
            guard isVisible else { return nil }
            return PunchUpPlasmaMotion.frame(
                coverage: coverage,
                emerge: emergeProgress,
                loopProgress: reduceMotion ? PunchUpPlasmaMotion.stableProgress : loopProgress,
                reduceMotion: reduceMotion
            )
        }

        /// Folds in what the highlight now says. A rewrite that is not Punch Up,
        /// or that failed, clears the plasma at once; a Retry re-enters consume.
        mutating func apply(
            isLoading: Bool,
            isPunchUp: Bool,
            isError: Bool = false,
            revealID: Int,
            reduceMotion: Bool
        ) {
            self.reduceMotion = reduceMotion
            guard isPunchUp, !isError else {
                reset()
                return
            }
            if isLoading {
                switch phase {
                case .consuming, .churning:
                    break
                case .idle, .emerging, .settled:
                    phase = .consuming
                    phaseElapsed = 0
                    baselineRevealID = revealID
                }
                // Reduce Motion: a static tint, no engulf.
                if reduceMotion { phase = .churning }
                return
            }
            switch phase {
            case .consuming, .churning:
                if revealID != baselineRevealID {
                    // The word arrived: instant under Reduce Motion, else emerge.
                    phase = reduceMotion ? .settled : .emerging
                    phaseElapsed = 0
                } else {
                    // Loading ended without a word (cancel): drop the plasma.
                    reset()
                }
            case .emerging:
                if reduceMotion {
                    phase = .settled
                    phaseElapsed = 0
                }
            case .idle, .settled:
                break
            }
        }

        mutating func reset() {
            phase = .idle
            phaseElapsed = 0
        }

        mutating func advance(by elapsed: CFTimeInterval) {
            guard elapsed > 0, isVisible else { return }
            if !reduceMotion {
                loopProgress = PunchUpPlasmaMotion.advancedProgress(from: loopProgress, elapsed: elapsed)
            }
            phaseElapsed += elapsed
            switch phase {
            case .consuming where phaseElapsed >= PunchUpPlasmaMotion.consumeDuration:
                phase = .churning
                phaseElapsed = 0
            case .emerging where phaseElapsed >= PunchUpPlasmaMotion.emergeDuration:
                phase = .settled
                phaseElapsed = 0
            default:
                break
            }
        }
    }

    // MARK: - Frame geometry

    /// A churning colour lobe; centre and radii are fractions of the word rect.
    nonisolated struct Lobe: Equatable {
        let centerX: CGFloat
        let centerY: CGFloat
        let radiusX: CGFloat
        let radiusY: CGFloat
        let color: RGB
        let alpha: CGFloat
    }

    /// A shimmering wisp that drifts outward while the plasma parts.
    nonisolated struct Wisp: Equatable {
        let centerX: CGFloat
        let centerY: CGFloat
        let radiusX: CGFloat
        let radiusY: CGFloat
        let color: RGB
        let alpha: CGFloat
    }

    nonisolated struct Frame: Equatable {
        /// How much of the word the plasma has engulfed, 0...1.
        let coverage: CGFloat
        /// The emerge progress, 0 while loading.
        let emerge: CGFloat
        /// Overall plasma opacity: rises with coverage, falls as it dissipates.
        let alpha: CGFloat
        /// Points the clip grows past the word rect so wisps can escape it.
        let clipOutset: CGFloat
        let lobes: [Lobe]
        let wisps: [Wisp]
    }

    static func clamp01(_ value: CGFloat) -> CGFloat { min(max(value, 0), 1) }

    static func easeOut(_ t: CGFloat) -> CGFloat {
        let inverse = 1 - clamp01(t)
        return 1 - inverse * inverse * inverse
    }

    static func smoothstep(_ t: CGFloat) -> CGFloat {
        let x = clamp01(t)
        return x * x * (3 - 2 * x)
    }

    static func normalize(_ progress: CGFloat) -> CGFloat {
        let mod = progress.truncatingRemainder(dividingBy: 1)
        return mod < 0 ? mod + 1 : mod
    }

    static func advancedProgress(from progress: CGFloat, elapsed: CFTimeInterval) -> CGFloat {
        guard elapsed > 0 else { return normalize(progress) }
        return normalize(progress + CGFloat(elapsed / loopDuration))
    }

    /// Full while the word arrives, then falls to nothing as the plasma parts.
    static func emergeAlpha(_ emerge: CGFloat) -> CGFloat {
        guard emerge > emergePeakHold else { return 1 }
        return 1 - smoothstep((emerge - emergePeakHold) / (1 - emergePeakHold))
    }

    /// Every churn frequency is an integer, so `frame(loopProgress: 0)` equals `frame(loopProgress: 1)`.
    static func frame(
        coverage: CGFloat,
        emerge: CGFloat,
        loopProgress: CGFloat,
        reduceMotion: Bool = false
    ) -> Frame {
        let coverage = clamp01(coverage)
        let emerge = clamp01(emerge)
        let angle = normalize(loopProgress) * 2 * .pi
        let spread = 1 + 0.9 * smoothstep(emerge)
        let size = (0.28 + 0.72 * coverage) * (1 + 0.55 * smoothstep(emerge))

        let lobes = (0..<lobeCount).map { index -> Lobe in
            let offset = CGFloat(index) / CGFloat(lobeCount) * 2 * .pi
            let baseX = 0.5 + 0.30 * cos(angle * (index.isMultiple(of: 2) ? 1 : 2) + offset)
            let baseY = 0.5 + 0.36 * sin(angle * (index.isMultiple(of: 3) ? 2 : 1) + offset + 0.9)
            return Lobe(
                centerX: 0.5 + (baseX - 0.5) * spread,
                centerY: 0.5 + (baseY - 0.5) * spread,
                radiusX: (0.55 + 0.10 * sin(angle * 2 + offset)) * size,
                radiusY: (0.80 + 0.12 * cos(angle + offset * 2)) * size,
                color: palette[index % palette.count],
                alpha: 1
            )
        }

        let wisps: [Wisp] = emerge > 0 ? (0..<wispCount).map { index in
            let fraction = CGFloat(index) / CGFloat(wispCount)
            let theta = fraction * 2 * .pi + 0.5
            let distance = 0.15 + 0.85 * emerge
            let shimmer = 0.65 + 0.35 * sin(2 * .pi * (3 * emerge + fraction))
            return Wisp(
                centerX: 0.5 + 0.8 * distance * cos(theta),
                centerY: 0.5 + 0.62 * distance * sin(theta),
                radiusX: 0.14 + 0.10 * emerge,
                radiusY: 0.36,
                color: palette[(index + 1) % palette.count],
                alpha: max(0, sin(.pi * emerge)) * shimmer
            )
        } : []

        return Frame(
            coverage: coverage,
            emerge: emerge,
            alpha: reduceMotion ? reduceMotionAlpha : coverage * emergeAlpha(emerge),
            clipOutset: reduceMotion ? 0 : wispOutset * smoothstep(emerge * 2),
            lobes: lobes,
            wisps: reduceMotion ? [] : wisps
        )
    }
}

nonisolated enum PunchUpPlasmaRenderer {
    private static let colorSpace = CGColorSpaceCreateDeviceRGB()

    /// Draws the plasma over `rects` (the selected or replacement word), clipped
    /// to each rounded rect grown by `frame.clipOutset`.
    static func draw(
        in context: CGContext,
        rects: [CGRect],
        cornerRadius: CGFloat,
        frame: PunchUpPlasmaMotion.Frame,
        isDark: Bool
    ) {
        guard !rects.isEmpty, frame.alpha > 0 || !frame.wisps.isEmpty else { return }
        let look = PunchUpPlasmaMotion.appearance(isDark: isDark)
        let white = PunchUpPlasmaMotion.RGB(r: 1, g: 1, b: 1)
        func tuned(_ color: PunchUpPlasmaMotion.RGB) -> PunchUpPlasmaMotion.RGB {
            look.lift > 0 ? color.mixed(with: white, look.lift) : color
        }
        let base = tuned(PunchUpPlasmaMotion.palette[1].mixed(with: PunchUpPlasmaMotion.palette[2], 0.5))

        for rect in rects {
            guard rect.width > 0, rect.height > 0 else { continue }
            let clipRect = rect.insetBy(dx: -frame.clipOutset, dy: -frame.clipOutset)
            let radius = min(cornerRadius + frame.clipOutset, clipRect.width / 2, clipRect.height / 2)
            context.saveGState()
            context.addPath(CGPath(roundedRect: clipRect, cornerWidth: radius, cornerHeight: radius, transform: nil))
            context.clip()

            // 1. Engulfing wash: grows from the word's centre with coverage.
            let reach = max(0.05, frame.coverage * (1 + 0.3 * frame.emerge))
            drawBlob(
                in: context,
                centerX: rect.midX,
                centerY: rect.midY,
                radiusX: rect.width * 0.75 * reach,
                radiusY: rect.height * 0.9 * reach,
                color: base,
                alpha: frame.alpha * look.baseAlpha,
                midStop: 0.6,
                midFactor: 0.85
            )

            // 2. Churning rainbow lobes.
            for lobe in frame.lobes {
                drawBlob(
                    in: context,
                    centerX: rect.minX + rect.width * lobe.centerX,
                    centerY: rect.minY + rect.height * lobe.centerY,
                    radiusX: max(1, rect.width * lobe.radiusX),
                    radiusY: max(1, rect.height * lobe.radiusY),
                    color: tuned(lobe.color),
                    alpha: frame.alpha * look.lobeAlpha * lobe.alpha,
                    midStop: 0.5,
                    midFactor: 0.5
                )
            }

            // 3. Shimmering wisps parting outward.
            for wisp in frame.wisps {
                drawBlob(
                    in: context,
                    centerX: rect.minX + rect.width * wisp.centerX,
                    centerY: rect.minY + rect.height * wisp.centerY,
                    radiusX: max(1, rect.width * wisp.radiusX),
                    radiusY: max(1, rect.height * wisp.radiusY),
                    color: tuned(wisp.color),
                    alpha: look.wispAlpha * wisp.alpha,
                    midStop: 0.5,
                    midFactor: 0.45
                )
            }
            context.restoreGState()
        }
    }

    /// An elliptical 3-stop radial gradient: `alpha` at the centre, `midFactor` of it at `midStop`, none at the edge.
    private static func drawBlob(
        in context: CGContext,
        centerX: CGFloat,
        centerY: CGFloat,
        radiusX: CGFloat,
        radiusY: CGFloat,
        color: PunchUpPlasmaMotion.RGB,
        alpha: CGFloat,
        midStop: CGFloat,
        midFactor: CGFloat
    ) {
        guard alpha > 0.001 else { return }
        let top = min(alpha, 1)
        let colors = [
            rgba(color, top),
            rgba(color, top * midFactor),
            rgba(color, 0),
        ] as CFArray
        let locations: [CGFloat] = [0, midStop, 1]
        guard let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: locations) else { return }
        context.saveGState()
        context.translateBy(x: centerX, y: centerY)
        context.scaleBy(x: radiusX, y: radiusY)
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

    private static func rgba(_ color: PunchUpPlasmaMotion.RGB, _ alpha: CGFloat) -> CGColor {
        CGColor(colorSpace: colorSpace, components: [color.r, color.g, color.b, alpha])!
    }
}
