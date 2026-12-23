import SwiftData
import SwiftUI

/// The first-run tutorial: five short pages, the same on iPhone, iPad, Mac and Android.
struct TutorialView: View {
    enum Exit {
        case done
        /// "I’ve used Writers Block before": on to Backup settings, where Drive is connected.
        case restore
    }

    /// False when replayed from Settings, where the writer is no newcomer.
    var offersRestore = true
    let onExit: (Exit) -> Void

    @State private var page = TutorialPage.welcome
    @Query private var songs: [SongProject]
    @Environment(\.appAppearanceStyle) private var appearance
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @AccessibilityFocusState private var titleFocused: Bool
    @ScaledMetric(relativeTo: .title) private var titleSize = 28.0

    var body: some View {
        VStack(spacing: 0) {
            topBar
            GeometryReader { proxy in
                ScrollView {
                    VStack(spacing: RhymeAITokens.Spacing.xl) {
                        // The words come first when they need the room: large text or a short window.
                        if !dynamicTypeSize.isAccessibilitySize, proxy.size.height >= 440 {
                            TutorialArt(page: page)
                                .frame(height: 280)
                                .accessibilityHidden(true)
                        }
                        words
                    }
                    .frame(maxWidth: .infinity, minHeight: proxy.size.height)
                    .id(page)
                    .transition(.opacity)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            footer
        }
        .padding(.horizontal, RhymeAITokens.Spacing.lg)
        .padding(.vertical, RhymeAITokens.Spacing.md)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(appearance.palette.canvas.ignoresSafeArea())
        .rhymeAnimation(RhymeAITokens.Motion.state, value: page)
        .onChange(of: page) { _, _ in titleFocused = true }
        // iCloud can deliver a returning writer's songs after launch: they are not new here.
        .onChange(of: songs.isEmpty) { _, isEmpty in
            if !isEmpty, offersRestore, page == .welcome { onExit(.done) }
        }
        .preferredColorScheme(appearance.preferredColorScheme)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tutorial")
    }

    private var topBar: some View {
        HStack {
            if let previous = page.previous {
                Button { page = previous } label: {
                    Image(systemName: "chevron.left")
                        .font(.body.weight(.semibold))
                        .frame(minWidth: RhymeAITokens.Touch.minimum, minHeight: RhymeAITokens.Touch.minimum)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Previous page")
                .accessibilityIdentifier("tutorialPrevious")
            }
            Spacer()
            Button { onExit(.done) } label: {
                Text("Skip")
                    .font(.body.weight(.medium))
                    .frame(minWidth: RhymeAITokens.Touch.minimum, minHeight: RhymeAITokens.Touch.minimum)
                    .contentShape(Rectangle())
            }
            .keyboardShortcut(.cancelAction)
            .accessibilityIdentifier("tutorialSkip")
        }
        .buttonStyle(.plain)
        .foregroundStyle(appearance.palette.primaryInk)
    }

    private var words: some View {
        VStack(spacing: RhymeAITokens.Spacing.sm) {
            Text(page.title)
                .font(.system(size: titleSize, weight: .semibold))
                .foregroundStyle(appearance.palette.primaryInk)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($titleFocused)
                .accessibilityIdentifier("tutorialTitle")
            Text(page.body)
                .font(.body)
                .foregroundStyle(appearance.palette.secondaryInk)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: 440)
    }

    private var footer: some View {
        VStack(spacing: RhymeAITokens.Spacing.md) {
            HStack(spacing: RhymeAITokens.Spacing.sm) {
                ForEach(TutorialPage.allCases, id: \.self) { step in
                    Capsule()
                        .fill(step == page ? appearance.palette.action : appearance.palette.outlineStrong)
                        .frame(width: step == page ? 20 : 8, height: 8)
                }
            }
            .accessibilityElement()
            .accessibilityLabel("Page \(page.rawValue + 1) of \(TutorialPage.allCases.count)")
            .accessibilityIdentifier("tutorialProgress")

            Button {
                if let next = page.next { page = next } else { onExit(.done) }
            } label: {
                Text(page.primaryAction)
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: RhymeAITokens.Touch.minimum)
                    #if os(iOS)
                    .appearanceActionSurface(cornerRadius: RhymeAITokens.Radius.pill)
                    #endif
            }
            #if os(iOS)
            .buttonStyle(.rhymePress)
            #else
            .buttonStyle(.borderedProminent)
            #endif
            .keyboardShortcut(.defaultAction)
            .accessibilityIdentifier("tutorialPrimary")

            if offersRestore {
                // Keeps its place on later pages, so the main button never moves.
                Button { onExit(.restore) } label: {
                    Text("I’ve used Writers Block before")
                        .multilineTextAlignment(.center)
                        .font(.body.weight(.medium))
                        .frame(maxWidth: .infinity, minHeight: RhymeAITokens.Touch.minimum)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(appearance.palette.primaryInk)
                .opacity(page == .welcome ? 1 : 0)
                .disabled(page != .welcome)
                .accessibilityHidden(page != .welcome)
                .accessibilityIdentifier("tutorialUsedBefore")
            }
        }
        .frame(maxWidth: 440)
    }
}

/// Each page's picture, drawn from the app's own controls. Decorative: the words say it all.
private struct TutorialArt: View {
    let page: TutorialPage
    @Environment(\.appAppearanceStyle) private var appearance

    var body: some View {
        switch page {
        case .welcome: notes
        case .startSong: start
        case .oneLiners: oneLiner
        case .unBlock: suggestion
        case .backup: backup
        }
    }

    private var notes: some View {
        Grid(horizontalSpacing: 12, verticalSpacing: 12) {
            GridRow { note("Paper Moon", .apricot); note("Salt Water", .sage) }
            GridRow { note("Porch Light", .lilac); note("Borrowed Train", .sky) }
        }
    }

    private func note(_ title: String, _ swatch: SongSwatch) -> some View {
        Text(title)
            .font(.system(size: 16, weight: .bold))
            .foregroundStyle(Color(hex: 0x1a1917))
            .padding(14)
            .frame(width: 132, height: 120, alignment: .topLeading)
            .background(swatch.color, in: UnevenRoundedRectangle(
                topLeadingRadius: 8, bottomLeadingRadius: 8, bottomTrailingRadius: 20, topTrailingRadius: 8
            ))
    }

    private var start: some View {
        #if os(macOS)
        VStack(alignment: .leading, spacing: RhymeAITokens.Spacing.sm) {
            sidebarRow("New Song", "plus", prominent: true)
            sidebarRow("Import Song", "square.and.arrow.down")
            sidebarRow("Song Templates", "doc.text")
        }
        .padding(RhymeAITokens.Spacing.md)
        .frame(width: 240)
        .background(appearance.palette.surfaceHigh, in: RoundedRectangle(cornerRadius: RhymeAITokens.Radius.lg))
        .overlay(RoundedRectangle(cornerRadius: RhymeAITokens.Radius.lg).stroke(appearance.palette.outline))
        #else
        VStack(alignment: .trailing, spacing: 12) {
            ForEach([LibraryAction.template, .importSong, .newSong], id: \.self) { action in
                HStack(spacing: 12) {
                    Text(action.title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(appearance.palette.primaryInk)
                    icon(action.icon, size: 48)
                }
                .padding(.trailing, 8)
            }
            Quill().fill(appearance.palette.onAction)
                .frame(width: 64, height: 64)
                .background(appearance.palette.action, in: Circle())
        }
        #endif
    }

    #if os(macOS)
    private func sidebarRow(_ title: String, _ symbol: String, prominent: Bool = false) -> some View {
        Label(title, systemImage: symbol)
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(prominent ? appearance.palette.onAction : appearance.palette.primaryInk)
            .padding(.horizontal, RhymeAITokens.Spacing.md)
            .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
            .background(prominent ? appearance.palette.action : .clear, in: RoundedRectangle(cornerRadius: RhymeAITokens.Radius.md))
    }
    #endif

    private func icon(_ symbol: String, size: CGFloat) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 20, weight: .medium))
            .foregroundStyle(appearance.palette.onAction)
            .frame(width: size, height: size)
            .background(appearance.palette.action, in: Circle())
    }

    private var oneLiner: some View {
        VStack(spacing: RhymeAITokens.Spacing.lg) {
            card(Text("Leave the porch light on for the part of me that’s late"))
            HStack(spacing: 12) {
                icon("mic.fill", size: 56)
                Text("One Liners")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(appearance.palette.primaryInk)
            }
        }
    }

    private var suggestion: some View {
        VStack(spacing: RhymeAITokens.Spacing.md) {
            card(Text("and every door I pass stays \(Text("shut").bold().underline())"))
            Label("On this device", systemImage: "lock.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(appearance.palette.primaryInk)
                .padding(.horizontal, RhymeAITokens.Spacing.md)
                .padding(.vertical, RhymeAITokens.Spacing.sm)
                .overlay(Capsule().stroke(appearance.palette.outlineStrong))
        }
    }

    private func card(_ line: Text) -> some View {
        line
            .font(.system(size: 20, design: .serif))
            .foregroundStyle(appearance.palette.primaryInk)
            .fixedSize(horizontal: false, vertical: true)
            .padding(RhymeAITokens.Spacing.lg)
            .frame(width: 280, alignment: .leading)
            .background(appearance.palette.surfaceHigh, in: RoundedRectangle(cornerRadius: RhymeAITokens.Radius.lg))
            .overlay(RoundedRectangle(cornerRadius: RhymeAITokens.Radius.lg).stroke(appearance.palette.outline))
    }

    private var backup: some View {
        Image(systemName: "externaldrive.badge.icloud")
            .font(.system(size: 52, weight: .medium))
            .foregroundStyle(appearance.palette.primaryInk)
            .frame(width: 128, height: 128)
            .background(appearance.palette.surfaceHigh, in: RoundedRectangle(cornerRadius: RhymeAITokens.Radius.xl))
            .overlay(RoundedRectangle(cornerRadius: RhymeAITokens.Radius.xl).stroke(appearance.palette.outline))
    }
}
