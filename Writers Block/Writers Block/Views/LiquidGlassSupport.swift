import SwiftUI

enum RhymeAITokens {
    static let phi: CGFloat = 1.618
    static let inversePhi: CGFloat = 0.618
    static let phiSquared: CGFloat = 2.618

    enum Spacing {
        static let hairline: CGFloat = 1
        static let xxs: CGFloat = 4
        static let xs: CGFloat = 8
        static let sm: CGFloat = 12
        static let md: CGFloat = 20
        static let lg: CGFloat = 24
        static let xl: CGFloat = 32
        static let xxl: CGFloat = 52
    }

    /// Golden-ratio spacing ladder (8·13·21·34·55, each step ≈ ×φ), one meaning
    /// per step. Android mirror: `DesignTokens.Rhythm`.
    enum Rhythm {
        /// Icon to label, badge padding.
        static let tight: CGFloat = 8
        /// Heading to caption, label to its control, text to badge, field inset, the two scribble lines.
        static let related: CGFloat = 13
        /// Card padding, gap between cards and sub-groups, section heading to first card.
        static let standard: CGFloat = 21
        /// Between panel sections, and the panel's edge padding.
        static let section: CGFloat = 34
        /// The primary action's height.
        static let primary: CGFloat = 55
    }

    enum Touch {
        /// A finger's target on iOS; on the Mac, a pointer's: the standard row height.
        #if os(macOS)
        static let minimum: CGFloat = 28
        #else
        static let minimum: CGFloat = 44
        #endif
        static let comfortable: CGFloat = 56
        static let prominent: CGFloat = 82
    }

    enum Radius {
        static let xs: CGFloat = 6
        static let sm: CGFloat = 8
        static let md: CGFloat = 12
        static let lg: CGFloat = 16
        static let xl: CGFloat = 22
        static let pill: CGFloat = 52
    }

    enum Layout {
        /// The Welcome cards' column on wide windows.
        static let welcomeMaxWidth: CGFloat = 660
        static let assistantColumnWidth: CGFloat = 380
        static let assistantReadableWidth: CGFloat = 420
        static let assistantSheetHandleArea: CGFloat = Touch.minimum
        static let assistantSheetHandleWidth: CGFloat = 52
        static let assistantSheetHandleHeight: CGFloat = 4
        static let editorMaxWidth: CGFloat = 740
        static let editorBottomRest: CGFloat = 200

        /// The bars that share the slot under the writing column (rewrite chips,
        /// rewrite review, "Line added") swap in place, so they share one width
        /// and one shape: a pill on one line, the 22pt card radius once they wrap.
        static let accessoryBarMaxWidth: CGFloat = assistantReadableWidth

        static func accessoryBarRadius(wraps: Bool) -> CGFloat {
            wraps ? Radius.xl : Radius.pill
        }

        /// Regular-width side columns (the inline assistant, the songs drawer)
        /// take the minor golden share (38.2%) of the window, never under 380pt.
        static func sideColumnWidth(for windowWidth: CGFloat) -> CGFloat {
            max(assistantColumnWidth, (windowWidth * (1 - RhymeAITokens.inversePhi)).rounded())
        }

        /// The narrowest window that keeps the editor at least as wide as the
        /// 380pt side column beside it (760pt). Narrower regular-width windows
        /// (Split View, Stage Manager) use the single-column editor and sheet.
        static let sideColumnMinimumWindowWidth: CGFloat = assistantColumnWidth * 2

        static func fitsSideColumn(windowWidth: CGFloat) -> Bool {
            windowWidth >= sideColumnMinimumWindowWidth
        }
    }

    enum Motion {
        // Golden-ratio duration ladder: 0.16 ×φ ≈0.26 ×φ ≈0.42 (φ=1.618). Utilitarian tiers ≤0.50s.
        static let feedbackDuration: TimeInterval = 0.16
        static let stateDuration: TimeInterval = 0.260
        static let presentationDuration: TimeInterval = 0.26
        static let settleDuration: TimeInterval = 0.420

        static let feedback: Animation = .easeInOut(duration: feedbackDuration)
        static let dismiss: Animation = .easeInOut(duration: feedbackDuration)
        static let state: Animation = .easeInOut(duration: stateDuration)
        static let dialog: Animation = .easeInOut(duration: stateDuration)
        static let presentation: Animation = .spring(response: presentationDuration, dampingFraction: 0.88)
        static let settle: Animation = .spring(response: settleDuration, dampingFraction: 0.80)

        /// Expressive spring for the mic↔pill choreography and the UnBlock FAB
        /// fall-down — a ~0.4s glide with a subtle settle (no hard snap). Drives the
        /// pill stretch, glyph crossfade, and FAB fall on one clock.
        /// Android equivalent: `DesignTokens.Motion.expressiveSpring()`
        /// (dampingRatio 0.76, stiffness 247 ≈ (2π / 0.40)²).
        static let expressive: Animation = .spring(response: 0.40, dampingFraction: 0.76)
        static let recording: Animation = expressive
    }
}

struct RhymeAIPressButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Reports press begin and end, including a press that ends outside the control.
    var onPressingChanged: ((Bool) -> Void)?

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            // A custom style only hit-tests what the label draws, so a 44pt
            // frame around a glyph or a line of text would otherwise leave
            // just the ink tappable.
            .contentShape(Rectangle())
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .opacity(configuration.isPressed ? 0.86 : 1)
            // Down on the 160ms feedback tier, as ink meets paper; back up on the
            // presentation spring, so the release settles instead of snapping.
            .animation(
                reduceMotion ? nil : (configuration.isPressed ? RhymeAITokens.Motion.feedback : RhymeAITokens.Motion.presentation),
                value: configuration.isPressed
            )
            .onChange(of: configuration.isPressed) { _, isPressed in
                onPressingChanged?(isPressed)
            }
    }
}

extension ButtonStyle where Self == RhymeAIPressButtonStyle {
    static var rhymePress: RhymeAIPressButtonStyle { RhymeAIPressButtonStyle() }
}

private struct GatedAnimationModifier<V: Equatable>: ViewModifier {
    let animation: Animation?
    let value: V
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.animation(reduceMotion ? nil : animation, value: value)
    }
}

extension View {
    /// `.animation(_, value:)` that respects the OS reduce-motion setting.
    func rhymeAnimation<V: Equatable>(_ animation: Animation?, value: V) -> some View {
        modifier(GatedAnimationModifier(animation: animation, value: value))
    }
}

/// `withAnimation` wrapper that honours reduce-motion. Pass the environment value from the call site.
func withRhymeAnimation<Result>(_ animation: Animation?, reduceMotion: Bool, _ body: () throws -> Result) rethrows -> Result {
    if reduceMotion {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        return try withTransaction(transaction, body)
    }
    return try withAnimation(animation, body)
}


private struct LiquidGlassSurfaceModifier<S: InsettableShape>: ViewModifier {
    @Environment(\.appAppearanceStyle) private var appearance
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    let shape: S
    let tint: Color?
    let interactive: Bool
    let fallbackOpacity: Double

    func body(content: Content) -> some View {
        let palette = appearance.palette
        let border = colorSchemeContrast == .increased || interactive
            ? palette.outlineStrong
            : palette.outline
        let surface = interactive ? palette.raisedSurface : palette.surface

        content
            .background(surface, in: shape)
            .overlay {
                if let tint {
                    shape
                        .fill(tint.opacity(fallbackOpacity))
                        .allowsHitTesting(false)
                }
            }
            .overlay(
                shape.strokeBorder(border, lineWidth: 1)
            )
    }
}

private struct AppearanceActionSurfaceModifier: ViewModifier {
    @Environment(\.appAppearanceStyle) private var appearance

    let cornerRadius: CGFloat
    let isEnabled: Bool

    func body(content: Content) -> some View {
        let palette = appearance.palette
        content
            .foregroundStyle(isEnabled ? palette.onAction : palette.disabledInk)
            .background(
                isEnabled ? palette.action : palette.raisedSurface,
                in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            )
    }
}

/// Depth by tone: the page, a raised slab a half step off it, and a floating
/// card with a hairline and a soft ink shadow. Android mirror: `SurfaceLevel`.
enum SurfaceLevel {
    case page
    case raised
    case floating
}

private struct SurfaceLevelModifier<S: InsettableShape>: ViewModifier {
    @Environment(\.appAppearanceStyle) private var appearance
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    let level: SurfaceLevel
    let shape: S

    func body(content: Content) -> some View {
        let palette = appearance.palette
        let increasedContrast = colorSchemeContrast == .increased

        content
            // Fill and shadow live on the background only, so text and glyphs cast none.
            .background {
                switch level {
                case .page:
                    shape.fill(palette.surface)
                case .raised:
                    shape.fill(palette.surfaceLow)
                        // Pressed-paper edge: a 1pt highlight along the top, fading by the corners' end.
                        .overlay {
                            shape.inset(by: 0.5)
                                .stroke(palette.surface.opacity(0.6), lineWidth: 1)
                                .mask(alignment: .top) {
                                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                                        .frame(height: RhymeAITokens.Radius.md)
                                }
                        }
                case .floating:
                    shape.fill(palette.surfaceHigh)
                        .shadow(color: palette.shadowInk.opacity(0.08), radius: 3, y: 2)
                }
            }
            .overlay {
                // Tone alone is too faint a boundary under Increase Contrast.
                if increasedContrast, level != .page {
                    shape.strokeBorder(palette.outlineStrong, lineWidth: 1)
                } else if level == .floating {
                    shape.strokeBorder(palette.outline, lineWidth: RhymeAITokens.Spacing.hairline)
                }
            }
    }
}

/// Two-layer shadow for the floating chrome (UnBlock, mic, Record / Type):
/// a tight contact shadow plus a wide ambient one. Increase Contrast and
/// Reduce Transparency keep only the contact shadow.
private struct ChromeShadowModifier: ViewModifier {
    @Environment(\.appAppearanceStyle) private var appearance
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        let ink = appearance.palette.shadowInk
        let contactOnly = reduceTransparency || colorSchemeContrast == .increased

        content
            .shadow(color: ink.opacity(0.12), radius: 1, y: 1)
            .shadow(color: contactOnly ? .clear : ink.opacity(0.08), radius: 12, y: 6)
    }
}

/// Toasts (undo, recording-elsewhere) float over content: one soft shadow in
/// the palette's shadow ink, so Graphite never casts a cream glow. Increase
/// Contrast keeps it tight, since the toast's outline already carries the edge.
private struct ToastShadowModifier: ViewModifier {
    @Environment(\.appAppearanceStyle) private var appearance
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    func body(content: Content) -> some View {
        let ink = appearance.palette.shadowInk
        content.shadow(
            color: ink.opacity(colorSchemeContrast == .increased ? 0.12 : 0.18),
            radius: colorSchemeContrast == .increased ? 2 : 14,
            y: colorSchemeContrast == .increased ? 1 : 4
        )
    }
}

/// The outline of a custom interactive control: the light outline normally,
/// the strong one under Increase Contrast.
enum OutlineBorderPolicy {
    static func usesStrongOutline(colorSchemeContrast: ColorSchemeContrast) -> Bool {
        colorSchemeContrast == .increased
    }
}

private struct OutlineBorderModifier<S: InsettableShape>: ViewModifier {
    @Environment(\.appAppearanceStyle) private var appearance
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    let shape: S
    let lineWidth: CGFloat

    func body(content: Content) -> some View {
        let palette = appearance.palette
        content.overlay {
            shape.strokeBorder(
                OutlineBorderPolicy.usesStrongOutline(colorSchemeContrast: colorSchemeContrast) ? palette.outlineStrong : palette.outline,
                lineWidth: lineWidth
            )
        }
    }
}

/// One empty state for every list: glyph and text in secondary ink at 100%
/// (not the system grey), a sentence-case title, and a caption naming the next
/// step. `compact` is the quieter no-matches variant under an active search.
struct EmptyStateView: View {
    @Environment(\.appAppearanceStyle) private var appearance

    let systemImage: String
    let title: String
    var caption: String? = nil
    var compact = false

    var body: some View {
        VStack(spacing: compact ? RhymeAITokens.Spacing.xs : RhymeAITokens.Spacing.sm) {
            Image(systemName: systemImage)
                .font(compact ? .body : .title2)
                .accessibilityHidden(true)
            VStack(spacing: RhymeAITokens.Spacing.xxs) {
                Text(title)
                    .font(.subheadline)
                    .lineLimit(nil)
                if let caption {
                    Text(caption)
                        .font(.caption)
                        .lineLimit(nil)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(appearance.palette.secondaryInk)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, compact ? RhymeAITokens.Spacing.md : RhymeAITokens.Touch.minimum)
        .padding(.horizontal, RhymeAITokens.Spacing.md)
    }
}

/// Policy for frosted bars and floating chrome pills over scrolled content.
enum FrostedBarSurfacePolicy {
    static func usesSolidFallback(reduceTransparency: Bool, increasedContrast: Bool) -> Bool {
        reduceTransparency || increasedContrast
    }

    /// The solid fallback is also where a frosted edge loses its blur, so the
    /// hairline steps up to the strong outline there.
    static func usesStrongBorder(reduceTransparency: Bool, increasedContrast: Bool) -> Bool {
        usesSolidFallback(reduceTransparency: reduceTransparency, increasedContrast: increasedContrast)
    }

    /// The appearance veil over the material: lighter on Graphite, where the
    /// material already darkens toward the canvas.
    static func tintOpacity(for appearance: AppAppearanceStyle) -> Double {
        appearance == .graphite ? 0.35 : 0.40
    }

    /// Popover veil (Quick Capture in the menu bar): strong enough that Paper
    /// and Ink keep their authored tone over dark or colorful desktop wallpaper.
    static func popoverTintOpacity(for appearance: AppAppearanceStyle) -> Double {
        appearance == .graphite ? 0.76 : 0.78
    }
}

enum FrostedBarEdge: Equatable {
    case top, bottom

    var dividerAlignment: Alignment { self == .top ? .bottom : .top }
    var ignoredSafeAreaEdges: Edge.Set { self == .top ? .top : .bottom }
}

/// The frosted fill every frosted surface shares: `.ultraThinMaterial` under
/// the appearance veil. On macOS 27 SwiftUI's material samples the window's own
/// content (a backdrop layer, never the desktop), and blurs scrolled text where
/// an `NSVisualEffectView` blending within the window drew nearly opaque.
private struct FrostedFill<S: Shape>: View {
    let shape: S
    let veil: Color
    let veilOpacity: Double

    var body: some View {
        shape
            .fill(.ultraThinMaterial)
            .overlay(shape.fill(veil.opacity(veilOpacity)))
    }
}

private struct FrostedBarSurfaceModifier: ViewModifier {
    @Environment(\.appAppearanceStyle) private var appearance
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    let edge: FrostedBarEdge
    let tint: Color?
    let showsDivider: Bool
    let ignoresSafeArea: Bool

    func body(content: Content) -> some View {
        let increasedContrast = colorSchemeContrast == .increased
        let solid = FrostedBarSurfacePolicy.usesSolidFallback(
            reduceTransparency: reduceTransparency,
            increasedContrast: increasedContrast
        )
        let veil = tint ?? appearance.palette.canvas

        content
            .background {
                Group {
                    if solid {
                        veil
                    } else {
                        FrostedFill(
                            shape: Rectangle(),
                            veil: veil,
                            veilOpacity: FrostedBarSurfacePolicy.tintOpacity(for: appearance)
                        )
                    }
                }
                .ignoresSafeArea(edges: ignoresSafeArea ? edge.ignoredSafeAreaEdges : [])
            }
            .overlay(alignment: edge.dividerAlignment) {
                if showsDivider {
                    divider(strong: FrostedBarSurfacePolicy.usesStrongBorder(
                        reduceTransparency: reduceTransparency,
                        increasedContrast: increasedContrast
                    ))
                }
            }
    }

    /// The Mac's system separator is a cool grey that seams on Paper, so the
    /// Mac draws the palette's hairline; iOS keeps the system divider.
    @ViewBuilder
    private func divider(strong: Bool) -> some View {
        #if os(macOS)
        Rectangle()
            .fill(strong ? appearance.palette.outlineStrong : appearance.palette.outline)
            .frame(height: RhymeAITokens.Spacing.hairline)
            .allowsHitTesting(false)
        #else
        Divider()
        #endif
    }
}

/// Floating chrome (the rewrite chips, rewrite review and "Line added" bars):
/// frosted under the appearance veil with a hairline and the chrome shadow.
/// Reduce Transparency and Increase Contrast make it a solid slab with the strong outline.
private struct FrostedChromeSurfaceModifier<S: InsettableShape>: ViewModifier {
    @Environment(\.appAppearanceStyle) private var appearance
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    let shape: S
    let isEnabled: Bool

    func body(content: Content) -> some View {
        let palette = appearance.palette
        let increasedContrast = colorSchemeContrast == .increased
        let solid = FrostedBarSurfacePolicy.usesSolidFallback(
            reduceTransparency: reduceTransparency,
            increasedContrast: increasedContrast
        )
        let strong = FrostedBarSurfacePolicy.usesStrongBorder(
            reduceTransparency: reduceTransparency,
            increasedContrast: increasedContrast
        )

        content
            .background {
                Group {
                    if solid {
                        shape.fill(isEnabled ? palette.surfaceHigh : palette.raisedSurface)
                    } else {
                        FrostedFill(
                            shape: shape,
                            veil: isEnabled ? palette.canvas : palette.raisedSurface,
                            veilOpacity: FrostedBarSurfacePolicy.tintOpacity(for: appearance)
                        )
                    }
                }
                .chromeShadow()
            }
            .overlay {
                shape.strokeBorder(strong ? palette.outlineStrong : palette.outline, lineWidth: RhymeAITokens.Spacing.hairline)
                    .allowsHitTesting(false)
            }
    }
}

#if os(macOS)
/// The window toolbar over a page: the system's own toolbar background is
/// hidden (on macOS 27 its colour fill still drew a bright band, FEF5E4 over
/// Paper's F3EEDF) and a frosted strip fills the top safe
/// area instead, so scrolled lyrics and cards blur under the toolbar in the
/// page's own tone. Reduce Transparency and Increase Contrast get the canvas.
private struct MacFrostedWindowToolbarModifier: ViewModifier {
    @Environment(\.appAppearanceStyle) private var appearance
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    func body(content: Content) -> some View {
        let solid = FrostedBarSurfacePolicy.usesSolidFallback(
            reduceTransparency: reduceTransparency,
            increasedContrast: colorSchemeContrast == .increased
        )

        content
            .toolbarBackground(.hidden, for: .windowToolbar)
            // With the inspector open, macOS 27 still draws a near-white titlebar
            // band (FEFDFA over Paper) despite the hidden toolbar background; a
            // transparent titlebar lets the frosted strip below show through, and
            // syncing window.appearance keeps toolbar text dark on Ink/Paper even
            // when macOS itself is in Dark Mode.
            .background {
                TransparentTitlebar(appearance: appearance)
                    .frame(width: 0, height: 0)
                    .accessibilityHidden(true)
            }
            .overlay(alignment: .top) {
                // A zero-height anchor on the safe area's top edge; its
                // background grows up through the toolbar's inset only.
                Color.clear
                    .frame(height: 0)
                    .background {
                        Group {
                            if solid {
                                appearance.palette.canvas
                            } else {
                                FrostedFill(
                                    shape: Rectangle(),
                                    veil: appearance.palette.canvas,
                                    veilOpacity: FrostedBarSurfacePolicy.tintOpacity(for: appearance)
                                )
                            }
                        }
                        .ignoresSafeArea(edges: .top)
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
    }
}

/// Makes the hosting window's titlebar transparent and syncs its NSAppearance
/// and backgroundColor to the user's chosen Writers Block appearance so both
/// full-size split windows and `.preference` Settings windows match without seams.
/// Diff-guarded so SwiftUI updates never mutate the window needlessly.
private struct TransparentTitlebar: NSViewRepresentable {
    let appearance: AppAppearanceStyle

    final class Probe: NSView {
        var appearanceStyle: AppAppearanceStyle = .ink
        private var appliedStyle: AppAppearanceStyle?
        private weak var appliedWindow: NSWindow?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            syncWindow()
        }

        func syncWindow() {
            guard let window else { return }
            if !window.titlebarAppearsTransparent {
                window.titlebarAppearsTransparent = true
            }
            let targetName: NSAppearance.Name = appearanceStyle.preferredColorScheme == .dark ? .darkAqua : .aqua
            if window.appearance?.name != targetName {
                window.appearance = NSAppearance(named: targetName)
            }
            if appliedWindow !== window || appliedStyle != appearanceStyle {
                appliedWindow = window
                appliedStyle = appearanceStyle
                window.backgroundColor = NSColor(appearanceStyle.palette.canvas)
            }
        }
    }

    func makeNSView(context: Context) -> Probe {
        let probe = Probe()
        probe.appearanceStyle = appearance
        return probe
    }

    func updateNSView(_ nsView: Probe, context: Context) {
        nsView.appearanceStyle = appearance
        nsView.syncWindow()
    }
}
#endif

extension View {
    func surfaceLevel<S: InsettableShape>(_ level: SurfaceLevel, shape: S) -> some View {
        modifier(SurfaceLevelModifier(level: level, shape: shape))
    }

    func surfaceLevel(_ level: SurfaceLevel, cornerRadius: CGFloat) -> some View {
        surfaceLevel(level, shape: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }

    func chromeShadow() -> some View {
        modifier(ChromeShadowModifier())
    }

    func toastShadow() -> some View {
        modifier(ToastShadowModifier())
    }

    /// A custom control's outline that turns strong under Increase Contrast.
    func outlineBorder<S: InsettableShape>(_ shape: S, lineWidth: CGFloat = 1) -> some View {
        modifier(OutlineBorderModifier(shape: shape, lineWidth: lineWidth))
    }

    func outlineBorder(cornerRadius: CGFloat, lineWidth: CGFloat = 1) -> some View {
        outlineBorder(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous), lineWidth: lineWidth)
    }

    func liquidGlassSurface<S: InsettableShape>(
        shape: S,
        tint: Color? = nil,
        interactive: Bool = false,
        fallbackOpacity: Double = 0.05
    ) -> some View {
        modifier(
            LiquidGlassSurfaceModifier(
                shape: shape,
                tint: tint,
                interactive: interactive,
                fallbackOpacity: fallbackOpacity
            )
        )
    }

    func liquidGlassSurface(
        cornerRadius: CGFloat,
        tint: Color? = nil,
        interactive: Bool = false,
        fallbackOpacity: Double = 0.05
    ) -> some View {
        liquidGlassSurface(
            shape: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous),
            tint: tint,
            interactive: interactive,
            fallbackOpacity: fallbackOpacity
        )
    }

    /// The action fill. A disabled action drops to the raised surface with the
    /// disabled ink, which keeps the label at 3:1 or more instead of fading it.
    func appearanceActionSurface(cornerRadius: CGFloat, isEnabled: Bool = true) -> some View {
        modifier(AppearanceActionSurfaceModifier(cornerRadius: cornerRadius, isEnabled: isEnabled))
    }

    @ViewBuilder
    func liquidGlassGroup(spacing: CGFloat = 16) -> some View {
        self
    }

    func frostedBarSurface(
        edge: FrostedBarEdge = .top,
        tint: Color? = nil,
        showsDivider: Bool = true,
        ignoresSafeArea: Bool = true
    ) -> some View {
        modifier(FrostedBarSurfaceModifier(
            edge: edge,
            tint: tint,
            showsDivider: showsDivider,
            ignoresSafeArea: ignoresSafeArea
        ))
    }

    /// Frosted floating chrome in a circular capsule (avoids continuous-capsule tangent ticks). `isEnabled` false veils it in the raised surface.
    func frostedChromePill(isEnabled: Bool = true) -> some View {
        modifier(FrostedChromeSurfaceModifier(shape: Capsule(style: .circular), isEnabled: isEnabled))
    }

    /// Frosted floating chrome in a continuous rounded rectangle or custom shape.
    func frostedChromeSurface<S: InsettableShape>(shape: S, isEnabled: Bool = true) -> some View {
        modifier(FrostedChromeSurfaceModifier(shape: shape, isEnabled: isEnabled))
    }

    func frostedChromeSurface(cornerRadius: CGFloat, isEnabled: Bool = true) -> some View {
        frostedChromeSurface(
            shape: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous),
            isEnabled: isEnabled
        )
    }

    #if os(macOS)
    /// The window toolbar frosted in the page's tone over scrolled content.
    func macFrostedWindowToolbar() -> some View {
        modifier(MacFrostedWindowToolbarModifier())
    }
    #endif
}

extension VerticalAlignment {
    private enum UpperGolden: AlignmentID {
        static func defaultValue(in d: ViewDimensions) -> CGFloat {
            d.height * (1 - RhymeAITokens.inversePhi)
        }
    }

    /// The upper golden line (38.2% down). As a frame's alignment it splits a
    /// container's spare height 38.2% above the content and 61.8% below.
    static let upperGolden = VerticalAlignment(UpperGolden.self)
}
