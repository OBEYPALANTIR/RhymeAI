#if os(macOS)
import SwiftUI
import SwiftData

/// The menu bar's "Catch a One Liner": type a line and press Return to save it
/// to One Liners, or hand off to the window's record and open flows.
struct MacQuickCaptureView: View {
    /// `UserDefaults` key for the Settings › General toggle that shows this.
    static let shownKey = "showsMenuBarQuickCapture"

    @Environment(\.appAppearanceStyle) private var appearance
    @Environment(\.openWindow) private var openWindow
    let container: ModelContainer?
    @State private var text = ""
    @State private var status: (message: String, saved: Bool)?
    @FocusState private var fieldFocused: Bool

    var body: some View {
        let palette = appearance.palette
        VStack(alignment: .leading, spacing: RhymeAITokens.Spacing.sm) {
            Text("Catch a One Liner")
                .font(.headline)
                .foregroundStyle(palette.primaryInk)
            TextField("Type a line, then press Return", text: $text)
                .textFieldStyle(.roundedBorder)
                .focused($fieldFocused)
                .onSubmit(save)
                .disabled(container == nil)
                .accessibilityIdentifier("quickCaptureField")
            if let status {
                Label {
                    Text(status.message)
                } icon: {
                    // A subtle tick on a save, as the One Liners toast shows; a failure has none.
                    if status.saved {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(palette.success)
                    }
                }
                .font(.caption)
                .foregroundStyle(palette.secondaryInk)
                .accessibilityIdentifier("quickCaptureStatus")
            }
            HStack {
                Button {
                    MacEditorWindow.bringForward(openWindow: openWindow)
                    OneLinerRouter.shared.request(.record)
                } label: {
                    Label("Record", systemImage: "mic")
                }
                .disabled(container == nil)
                Spacer()
                Button("Open One Liners") {
                    MacEditorWindow.bringForward(openWindow: openWindow)
                    OneLinerRouter.shared.request(.open)
                }
            }
        }
        .padding(RhymeAITokens.Spacing.sm)
        .frame(width: 300)
        .modifier(MacQuickCaptureSurface())
        .onAppear { fieldFocused = true }
    }

    private func save() {
        let line = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !line.isEmpty, let container else { return }
        do {
            try OneLinersStore(context: container.mainContext).add(text: line)
            text = ""
            status = ("Saved to One Liners", true)
        } catch {
            status = ("Couldn't save the line. Try again.", false)
        }
    }
}

/// The popover's ground: frosted under the canvas veil, solid canvas under
/// Reduce Transparency or Increase Contrast.
private struct MacQuickCaptureSurface: ViewModifier {
    @Environment(\.appAppearanceStyle) private var appearance
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    func body(content: Content) -> some View {
        let palette = appearance.palette
        content.background {
            Group {
                if FrostedBarSurfacePolicy.usesSolidFallback(
                    reduceTransparency: reduceTransparency,
                    increasedContrast: colorSchemeContrast == .increased
                ) {
                    palette.canvas
                } else {
                    Rectangle()
                        .fill(.ultraThinMaterial)
                        .overlay(palette.canvas.opacity(FrostedBarSurfacePolicy.popoverTintOpacity(for: appearance)))
                }
            }
            .ignoresSafeArea()
        }
    }
}

/// Settings › General: whether the menu bar shows Catch a One Liner.
struct MenuBarCaptureSetting: View {
    @Environment(\.appAppearanceStyle) private var appearance
    @AppStorage(MacQuickCaptureView.shownKey) private var shown = true

    var body: some View {
        // A card like Appearance above it.
        VStack(alignment: .leading, spacing: RhymeAITokens.Spacing.sm) {
            // The heading every Settings tab's sections use.
            SettingsSectionTitle("Menu Bar", systemImage: "menubar.rectangle")
            Toggle("Show quick capture in the menu bar", isOn: $shown)
                .font(SettingsMetrics.rowFont)
                .foregroundStyle(appearance.palette.primaryInk)
                .accessibilityIdentifier("menuBarQuickCaptureToggle")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(RhymeAITokens.Spacing.md)
        .liquidGlassSurface(cornerRadius: SettingsMetrics.groupRadius)
    }
}

/// "Show Tutorial" in General: the tutorial opens over the editor window, as from Help.
struct TutorialSetting: View {
    @EnvironmentObject private var viewModel: EditorViewModel
    @Environment(\.appAppearanceStyle) private var appearance
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: RhymeAITokens.Spacing.sm) {
            SettingsSectionTitle("Tutorial", systemImage: "questionmark.circle")
            HStack {
                Text("A quick look around Writers Block")
                    .font(SettingsMetrics.rowFont)
                    .foregroundStyle(appearance.palette.primaryInk)
                Spacer()
                Button("Show Tutorial") {
                    MacEditorWindow.bringForward(openWindow: openWindow)
                    viewModel.replayTutorial()
                }
                .accessibilityIdentifier("settingsShowTutorial")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(RhymeAITokens.Spacing.md)
        .liquidGlassSurface(cornerRadius: SettingsMetrics.groupRadius)
    }
}

/// The editor is one window on the shared view model: bring it back if it
/// is open or minimized, and open it again only after it was closed.
enum MacEditorWindow {
    static func bringForward(openWindow: OpenWindowAction) {
        NSApp.activate()
        let editor = NSApp.windows.first { window in
            window.identifier?.rawValue.hasPrefix(Writers_BlockApp.editorWindowID) == true
                && (window.isVisible || window.isMiniaturized)
        }
        if let editor {
            if editor.isMiniaturized { editor.deminiaturize(nil) }
            editor.makeKeyAndOrderFront(nil)
        } else {
            openWindow(id: Writers_BlockApp.editorWindowID)
        }
    }
}
#endif
