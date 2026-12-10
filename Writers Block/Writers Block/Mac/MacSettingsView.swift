#if os(macOS)
import SwiftUI

/// The Settings window's tabs, stored so the window opens on the tab it last
/// showed. Shared code that sends the writer to a tab names it here.
enum MacSettingsTab: String, CaseIterable {
    case general, ai, backup, editor

    /// `UserDefaults` key of the tab the Settings window shows.
    static let storageKey = "macSettingsTab"

    /// The tab holding an iOS Settings page.
    init(_ destination: SettingsDestination) {
        switch destination {
        case .aiModels: self = .ai
        case .editor: self = .editor
        case .backup: self = .backup
        }
    }

    /// Makes `tab` the one the Settings window opens on.
    static func select(_ tab: MacSettingsTab, in defaults: UserDefaults = .standard) {
        defaults.set(tab.rawValue, forKey: storageKey)
    }
}

/// The Settings window: the iOS sections in Mac tabs. Everything applies as it
/// changes, as Mac preferences do: API keys save through the iOS Save path
/// when their field is committed, when the tab changes and when the window
/// closes, so a typed key is never dropped. A key that fails to save is shown
/// on every tab, and after the window closes in an alert.
extension SettingsView {
    var macBody: some View {
        TabView(selection: $macSettingsTab) {
            Tab("General", systemImage: "gearshape", value: MacSettingsTab.general) {
                MacSettingsPage(error: saveError, saved: savedConfirmation) {
                    AppearanceSettingsSection()
                    MenuBarCaptureSetting()
                }
            }
            Tab("AI & Models", systemImage: "sparkles", value: MacSettingsTab.ai) {
                MacSettingsPage(error: saveError, saved: savedConfirmation) {
                    providerSection
                    providerSpecificSection
                    modelSection
                }
                .onDisappear(perform: saveKeysIfChanged)
            }
            // The iOS hub's names and glyphs, and Backup open as its iOS page is.
            Tab("Backup", systemImage: "externaldrive.badge.icloud", value: MacSettingsTab.backup) {
                MacSettingsPage(error: saveError, saved: savedConfirmation) {
                    SettingsCloudBackupSection(alwaysExpanded: true)
                }
            }
            Tab("Editor & Analysis", systemImage: "textformat", value: MacSettingsTab.editor) {
                MacSettingsPage(error: saveError, saved: savedConfirmation) {
                    SettingsEditorSection(activeHelp: $activeHelp)
                }
            }
        }
        // The window's tab bar on the page's ground, so Paper and Graphite show no seam.
        .toolbarBackground(appearance.palette.canvas, for: .windowToolbar)
        .toolbarBackground(.visible, for: .windowToolbar)
        .preferredColorScheme(appearance.preferredColorScheme)
        .onAppear(perform: loadSettingsState)
        .onDisappear(perform: saveKeysOnClose)
        .sheet(item: $activeHelp) { help in
            FeatureHelpSheet(help: help)
                .frame(minWidth: 420, idealWidth: 480, minHeight: 320)
        }
    }

    /// The window is closing, so its error line can no longer be seen: a key
    /// that did not save is reported in an alert that can reopen Settings.
    private func saveKeysOnClose() {
        guard hasUnsavedKeys, !saveAll() else { return }
        let message = saveError ?? "Couldn't save the API key in the Keychain. Try again after unlocking the device."
        DispatchQueue.main.async {
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = "API Key Not Saved"
            alert.informativeText = message
            alert.addButton(withTitle: "Open Settings")
            alert.addButton(withTitle: "Cancel")
            if alert.runModal() == .alertFirstButtonReturn {
                macSettingsTab = .ai
                openSettingsWindow()
            }
        }
    }
}

/// One Settings tab: the sections on the writing background, scrolling when
/// taller than the window, under the API key save error or its Saved
/// confirmation (the iOS Save bar's two states) when there is one.
private struct MacSettingsPage<Content: View>: View {
    @Environment(\.appAppearanceStyle) private var appearance
    let error: String?
    var saved = false
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: RhymeAITokens.Spacing.md) {
                if let error {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(appearance.palette.error)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("settingsSaveError")
                } else if saved {
                    // The tick in the success colour; the word in ink, which keeps its contrast on Paper.
                    Label {
                        Text("Saved")
                    } icon: {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(appearance.palette.success)
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(appearance.palette.secondaryInk)
                    .transition(.opacity)
                    .accessibilityIdentifier("settingsSavedConfirmation")
                }
                content
            }
            .padding(RhymeAITokens.Spacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .rhymeAnimation(RhymeAITokens.Motion.state, value: saved)
        }
        .foregroundStyle(appearance.palette.primaryInk)
        .background { AppWritingBackground() }
    }
}
#endif
