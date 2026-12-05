import SwiftUI

struct AppearanceSettingsSection: View {
    @Environment(\.appAppearanceBinding) private var appearance
    #if os(iOS)
    @State private var hostingWindow = HostingWindowBox()
    #endif

    private var appearanceSelection: Binding<AppAppearanceStyle> {
        Binding(
            get: { appearance.wrappedValue },
            set: { newAppearance in
                let oldAppearance = appearance.wrappedValue
                guard newAppearance != oldAppearance else { return }
                let dissolves = AppearanceCrossfade.dissolves(from: oldAppearance, to: newAppearance)
                #if os(iOS)
                AppearanceCrossfade.perform(in: hostingWindow.window, dissolves: dissolves) {
                    appearance.wrappedValue = newAppearance
                }
                #else
                AppearanceCrossfade.perform(dissolves: dissolves) {
                    appearance.wrappedValue = newAppearance
                }
                #endif
            }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: RhymeAITokens.Spacing.sm) {
            #if os(macOS)
            Label("Appearance", systemImage: "circle.lefthalf.filled")
                .font(.caption.weight(.semibold))
                .foregroundStyle(appearance.wrappedValue.palette.secondaryInk)
                .textCase(.uppercase)
            #else
            SettingsSectionTitle("Appearance", systemImage: "circle.lefthalf.filled")
            #endif

            RhymeSegmentedControl(
                options: AppAppearanceStyle.allCases,
                selection: appearanceSelection,
                accessibilityIdentifier: "appearancePicker",
                label: "Appearance",
                title: \.displayName,
                animatesSelection: AppearanceCrossfade.dissolves(from:to:)
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(RhymeAITokens.Spacing.md)
        .liquidGlassSurface(cornerRadius: SettingsMetrics.groupRadius)
        #if os(iOS)
        .background(HostingWindowFinder(box: hostingWindow))
        #endif
    }
}

#if os(iOS)
private final class HostingWindowBox {
    weak var window: UIWindow?
}

/// Captures the UIWindow hosting this section so multi-scene iPad windows
/// dissolve the window that received the tap, never another foreground scene.
private struct HostingWindowFinder: UIViewRepresentable {
    final class AnchorView: UIView {
        weak var box: HostingWindowBox?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            box?.window = window
        }
    }

    let box: HostingWindowBox

    func makeUIView(context: Context) -> AnchorView {
        let view = AnchorView(frame: .zero)
        view.isHidden = true
        view.isUserInteractionEnabled = false
        view.box = box
        return view
    }

    func updateUIView(_ uiView: AnchorView, context: Context) {
        uiView.box = box
        if let window = uiView.window {
            box.window = window
        }
    }
}
#endif

#Preview {
    AppearanceSettingsSection()
        .padding()
        .environment(\.appAppearanceStyle, .paper)
        .environment(\.appAppearanceBinding, .constant(.paper))
}
