import SwiftUI

private let providerSectionAnimation = RhymeAITokens.Motion.presentation

/// The iOS Settings pages below the hub.
enum SettingsDestination: String, Hashable {
    case aiModels, editor, backup
}

struct SettingsView: View {
    @EnvironmentObject private var viewModel: EditorViewModel
    @EnvironmentObject private var ggufDownloadManager: GGUFDownloadManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.appAppearanceStyle) var appearance
    #if !os(macOS)
    @EnvironmentObject private var persistenceState: AppPersistenceState
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @AppStorage(DominantHand.storageKey) private var dominantHandRawValue = DominantHand.right.rawValue
    #endif

    @State private var editingKeys: [String: String] = [:]
    /// Keys as last read from or written to the Keychain. API keys are the
    /// only settings that wait for Save; everything else applies as it changes.
    @State private var storedKeys: [String: String] = [:]
    @State private var confirmingUnsavedKeys = false
    @State private var showKey = false
    @State var savedConfirmation = false
    @State var saveError: String?
    @State var activeHelp: FeatureHelp?
    /// iOS: the pages pushed over the hub. Typed keys live on this view, so
    /// they survive going back to the hub.
    @State private var path: [SettingsDestination]
    /// iOS: replayed over Settings, which is still here with any typed key when it closes.
    @State private var showingTutorial = false
    #if os(macOS)
    /// The Settings window opens on the tab it last showed, as Mac apps do.
    @AppStorage(MacSettingsTab.storageKey) var macSettingsTab: MacSettingsTab = .general
    @FocusState private var apiKeyFieldFocused: Bool
    @Environment(\.openSettings) var openSettingsWindow
    #endif

    /// `initialDestination` opens iOS Settings straight on that page, with the
    /// hub one Back away. The Mac window ignores it and uses `macSettingsTab`.
    init(initialDestination: SettingsDestination? = nil) {
        _path = State(initialValue: initialDestination.map { [$0] } ?? [])
    }

    var body: some View {
        #if os(macOS)
        macBody
        #else
        NavigationStack(path: $path) {
            settingsPage("Settings") {
                AppearanceSettingsSection()
                hubCard
                Text("Settings apply right away. API keys wait for Save.")
                    .font(.caption)
                    .foregroundStyle(appearance.palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, RhymeAITokens.Spacing.xs)
            }
            .navigationDestination(for: SettingsDestination.self) { destination in
                switch destination {
                case .aiModels:
                    settingsPage("AI & Models") {
                        providerSection
                        providerSpecificSection
                        modelSection
                    }
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        if showsKeySaveBar {
                            keySaveBar
                                .transition(.opacity)
                        }
                    }
                    .rhymeAnimation(RhymeAITokens.Motion.state, value: showsKeySaveBar)
                case .editor:
                    settingsPage("Editor & Analysis") {
                        SettingsEditorSection(activeHelp: $activeHelp)
                    }
                case .backup:
                    settingsPage("Backup") {
                        SettingsCloudBackupSection(alwaysExpanded: true)
                    }
                }
            }
        }
        .confirmationDialog(
            "Save your API key before closing?",
            isPresented: $confirmingUnsavedKeys,
            titleVisibility: .visible
        ) {
            Button("Save") {
                if saveAll() {
                    dismiss()
                } else {
                    let nextPath = Self.pathAfterClosePromptSave(saved: false, currentPath: path)
                    if path != nextPath {
                        path = nextPath
                    }
                }
            }
            Button("Discard Changes", role: .destructive) { dismiss() }
            Button("Keep Editing", role: .cancel) {}
        } message: {
            Text("The key you typed has not been saved. Your other settings are already applied.")
        }
        // A swipe would otherwise drop a typed key without asking.
        .interactiveDismissDisabled(hasUnsavedKeys)
        // On the stack, not a page: going back to the hub must not reload the keys.
        .onAppear(perform: loadSettingsState)
        .sheet(item: $activeHelp) { help in
            FeatureHelpSheet(help: help)
        }
        .sheet(item: $viewModel.firstRunRestoreOffer) { offer in
            FirstRunRestoreSheet(offer: offer)
        }
        .fullScreenCover(isPresented: $showingTutorial) {
            TutorialView(offersRestore: false) { exit in
                viewModel.finishTutorial(exit)
                showingTutorial = false
            }
                .environment(\.appAppearanceStyle, appearance)
        }
        .preferredColorScheme(appearance.preferredColorScheme)
        #endif
    }

    #if !os(macOS)
    /// One Settings screen: its sections scrolling on the writing background
    /// under the frosted bar, with its title and Done.
    private func settingsPage<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: RhymeAITokens.Spacing.lg) {
                content()
            }
            .padding(.horizontal, RhymeAITokens.Spacing.lg)
            .padding(.vertical, RhymeAITokens.Spacing.md)
        }
        .foregroundStyle(appearance.palette.primaryInk)
        .background {
            AppWritingBackground()
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(
            FrostedBarSurfacePolicy.usesSolidFallback(
                reduceTransparency: reduceTransparency,
                increasedContrast: colorSchemeContrast == .increased
            )
                ? AnyShapeStyle(appearance.palette.canvas)
                : AnyShapeStyle(.bar),
            for: .navigationBar
        )
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(appearance.preferredColorScheme, for: .navigationBar)
        .toolbar {
            // iPadOS draws toolbar buttons on a shared glass capsule, which
            // failed the contrast audit on hardware. Without it, Done is the
            // action colour on the canvas toolbar, the pair used across the app.
            // Trailing, so Back keeps the leading edge on the pages below the hub.
            if #available(iOS 26.0, *) {
                ToolbarItem(placement: .topBarTrailing) { doneButton }
                    .sharedBackgroundVisibility(.hidden)
            } else {
                ToolbarItem(placement: .topBarTrailing) { doneButton }
            }
            // The system bar title ignores Dynamic Type; this one follows it
            // up to the bar's cap.
            ToolbarItem(placement: .principal) {
                Text(title)
                    .font(.headline)
                    .lineLimit(1)
                    .dynamicTypeSize(topBarTypeSize)
                    .accessibilityAddTraits(.isHeader)
            }
        }
    }

    private var hubCard: some View {
        VStack(spacing: 0) {
            hubRow(.aiModels, title: "AI & Models", systemImage: "sparkles", status: aiStatus, id: "settingsHubAiRow")
            Divider()
            hubRow(.editor, title: "Editor & Analysis", systemImage: "textformat", status: editorStatus, id: "settingsHubEditorRow")
            Divider()
            hubRow(.backup, title: "Backup", systemImage: "externaldrive.badge.icloud", status: backupStatus, id: "settingsHubBackupRow")
            Divider()
            Button { showingTutorial = true } label: {
                hubRowLabel(title: "Show Tutorial", systemImage: "questionmark.circle", status: "A quick look around Writers Block")
            }
            .buttonStyle(.rhymePress)
            .accessibilityIdentifier("settingsHubTutorialRow")
        }
        .padding(.vertical, RhymeAITokens.Spacing.xs)
        .liquidGlassSurface(cornerRadius: SettingsMetrics.groupRadius)
    }

    private func hubRow(_ destination: SettingsDestination, title: String, systemImage: String, status: String, id: String) -> some View {
        NavigationLink(value: destination) {
            hubRowLabel(title: title, systemImage: systemImage, status: status)
        }
        .buttonStyle(.rhymePress)
        .accessibilityIdentifier(id)
    }

    private func hubRowLabel(title: String, systemImage: String, status: String) -> some View {
        HStack(spacing: RhymeAITokens.Spacing.md) {
            Image(systemName: systemImage)
                .font(.body.weight(.semibold))
                .foregroundStyle(appearance.palette.primaryInk)
                .frame(width: 32, height: 32)
                .background(
                    appearance.palette.raisedSurface,
                    in: RoundedRectangle(cornerRadius: RhymeAITokens.Radius.md, style: .continuous)
                )
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(appearance.palette.primaryInk)
                Text(status)
                    .font(.caption)
                    .foregroundStyle(appearance.palette.secondaryInk)
                    // One line at standard sizes; a large-text status wraps instead of
                    // truncating to a word or two.
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 1)
            }
            .multilineTextAlignment(.leading)

            Spacer(minLength: 0)

            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(appearance.palette.secondaryInk)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, RhymeAITokens.Spacing.md)
        .padding(.vertical, RhymeAITokens.Spacing.sm)
        .frame(maxWidth: .infinity, minHeight: RhymeAITokens.Touch.minimum, alignment: .leading)
        .contentShape(Rectangle())
    }

    private var aiStatus: String {
        Self.aiStatus(
            provider: viewModel.selectedProvider,
            modelName: viewModel.selectedModel.displayName,
            localModelName: Self.localModelName(
                engine: ggufDownloadManager.engineChoice,
                engineAvailable: GGUFModelService.isEngineAvailable,
                selectedFileName: ggufDownloadManager.selectedModelFileName,
                customModels: GGUFCustomModelRegistry.models()
            ),
            hasUnsavedKeys: hasUnsavedKeys
        )
    }

    private var editorStatus: String {
        Self.editorStatus(
            toggles: [
                viewModel.useWholeSongContext,
                viewModel.isHighlightEnabled,
                viewModel.isSyllableColoringEnabled,
                viewModel.isStressPreviewEnabled,
                viewModel.isRhymeHighlightEnabled,
                viewModel.isBeatGridEnabled,
            ],
            hand: DominantHand.resolve(dominantHandRawValue)
        )
    }

    private var backupStatus: String {
        Self.backupStatus(iCloud: persistenceState.cloudSyncStatus, drive: viewModel.backupStatus)
    }

    private var showsKeySaveBar: Bool {
        Self.showsKeySaveBar(hasUnsavedKeys: hasUnsavedKeys, savedConfirmation: savedConfirmation, saveError: saveError)
    }

    /// AI & Models only: Save Key and Discard while a typed key waits, then
    /// "Saved" for a moment, or the Keychain error.
    private var keySaveBar: some View {
        VStack(alignment: .leading, spacing: RhymeAITokens.Spacing.sm) {
            if let saveError {
                Label(saveError, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(appearance.palette.error)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("settingsSaveError")
            }

            if hasUnsavedKeys {
                Text("Your API key is not saved yet. Other settings apply as you change them.")
                    .font(.caption)
                    .foregroundStyle(appearance.palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("settingsUnsavedKeyNote")
            }

            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: RhymeAITokens.Spacing.sm))
                : AnyLayout(HStackLayout(spacing: RhymeAITokens.Spacing.sm))
            layout {
                if hasUnsavedKeys {
                    Button {
                        editingKeys = storedKeys
                        saveError = nil
                    } label: {
                        Text("Discard")
                            .font(.headline)
                            .foregroundStyle(appearance.palette.primaryInk)
                            .padding(.horizontal, RhymeAITokens.Spacing.lg)
                            .frame(maxWidth: dynamicTypeSize.isAccessibilitySize ? .infinity : nil, minHeight: RhymeAITokens.Touch.minimum)
                            .background(
                                appearance.palette.raisedSurface,
                                in: RoundedRectangle(cornerRadius: SettingsMetrics.fieldRadius, style: .continuous)
                            )
                            .outlineBorder(cornerRadius: SettingsMetrics.fieldRadius)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.rhymePress)
                    .accessibilityHint("Clears the API key you typed")
                    .accessibilityIdentifier("discardSettingsKeyButton")
                }
                SettingsSaveBar(saved: savedConfirmation, hasChanges: hasUnsavedKeys, action: { saveAll() })
            }
        }
        .padding(.horizontal, RhymeAITokens.Spacing.lg)
        .padding(.vertical, RhymeAITokens.Spacing.sm)
        .frame(maxWidth: .infinity)
        .background(appearance.palette.surface)
        .overlay(alignment: .top) { Divider() }
    }

    private var doneButton: some View {
        Button {
            if hasUnsavedKeys {
                confirmingUnsavedKeys = true
            } else {
                dismiss()
            }
        } label: {
            Text("Done")
                .font(.body)
                .foregroundStyle(appearance.palette.action)
                .lineLimit(1)
                .dynamicTypeSize(topBarTypeSize)
        }
    }

    private var topBarTypeSize: DynamicTypeSize {
        Self.barTypeSize(for: dynamicTypeSize, isCompact: horizontalSizeClass == .compact)
    }
    #endif

    /// The title and Done grow with the user's text size, capped at XXX Large
    /// on a compact width so they still fit the bar; never smaller as the
    /// size grows.
    static func barTypeSize(for size: DynamicTypeSize, isCompact: Bool) -> DynamicTypeSize {
        isCompact ? min(size, .xxxLarge) : size
    }

    // MARK: - Hub status lines

    /// "Local · Apple Intelligence", "Claude · Claude Sonnet 4.5", with
    /// " · Unsaved key" while a typed key waits for Save.
    static func aiStatus(provider: AIProvider, modelName: String, localModelName: String, hasUnsavedKeys: Bool) -> String {
        let status = provider == .local ? "Local · \(localModelName)" : "\(provider.displayName) · \(modelName)"
        return hasUnsavedKeys ? "\(status) · Unsaved key" : status
    }

    /// The on-device model that runs Local suggestions: Apple Intelligence
    /// unless the Gemma engine is chosen (and built in), then the chosen GGUF.
    static func localModelName(
        engine: GGUFEngineChoice,
        engineAvailable: Bool,
        selectedFileName: String?,
        customModels: [GGUFCustomModel]
    ) -> String {
        guard engineAvailable, engine == .gemma else { return GGUFEngineChoice.appleIntelligence.displayName }
        guard let selectedFileName else { return "No Gemma model" }
        return GGUFDownloadCatalog.options.first { $0.fileName == selectedFileName }?.title
            ?? customModels.first { $0.fileName == selectedFileName }?.displayName
            ?? "No Gemma model"
    }

    /// "4 active · Right hand": how many Editor switches are on, and the hand.
    static func editorStatus(toggles: [Bool], hand: DominantHand) -> String {
        "\(toggles.filter { $0 }.count) active · \(hand.displayName) hand"
    }

    /// "iCloud On · Drive connected".
    static func backupStatus(iCloud: CloudSyncStatus, drive: BackupStatus) -> String {
        let cloud = switch iCloud {
        case .checking: "iCloud Checking…"
        case .on: "iCloud On"
        case .temporarilyUnavailable: "iCloud Paused"
        case .noAccount, .restricted, .localOnlyFallback: "iCloud Off"
        }
        let driveStatus = switch drive {
        case .notConnected: "Drive not connected"
        case .connected(.none): "Drive not backed up yet"
        case .connected: "Drive connected"
        case .pending: "Drive waiting to back up"
        case .backingUp: "Drive backing up…"
        case .failed: "Drive needs attention"
        }
        return "\(cloud) · \(driveStatus)"
    }

    /// The AI & Models save bar shows only while there is something to say:
    /// a typed key, the brief "Saved", or a Keychain error.
    static func showsKeySaveBar(hasUnsavedKeys: Bool, savedConfirmation: Bool, saveError: String?) -> Bool {
        hasUnsavedKeys || savedConfirmation || saveError != nil
    }

    /// When saving from the close prompt fails outside AI & Models, route back
    /// to AI & Models so the inline Keychain error in the save bar is visible.
    static func pathAfterClosePromptSave(saved: Bool, currentPath: [SettingsDestination]) -> [SettingsDestination] {
        guard !saved else { return currentPath }
        return currentPath == [.aiModels] ? currentPath : [.aiModels]
    }

    var providerSection: some View {
        VStack(alignment: .leading, spacing: RhymeAITokens.Spacing.md) {
            SettingsSectionTitle("AI Provider", systemImage: "sparkles")

            RhymeSegmentedControl(
                options: AIProvider.allCases,
                selection: Binding(
                    get: { viewModel.selectedProvider },
                    set: saveProvider
                ),
                accessibilityIdentifier: "providerPicker",
                label: "AI Provider",
                title: \.displayName
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(RhymeAITokens.Spacing.md)
        .liquidGlassSurface(cornerRadius: SettingsMetrics.groupRadius)
    }

    @ViewBuilder
    var providerSpecificSection: some View {
        if viewModel.selectedProvider == .local {
            SettingsLocalModelSection()
                .transition(.opacity)
        } else {
            apiKeySection
                .transition(.opacity)
        }
    }

    private var apiKeySection: some View {
        VStack(alignment: .leading, spacing: RhymeAITokens.Spacing.md) {
            SettingsSectionTitle("\(viewModel.selectedProvider.displayName) API Key", systemImage: "key")

            HStack(spacing: RhymeAITokens.Spacing.xs) {
                Group {
                    if showKey {
                        TextField("API Key", text: apiKeyBinding)
                    } else {
                        SecureField("API Key", text: apiKeyBinding)
                    }
                }
                .font(.system(.body, design: .monospaced))
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .textFieldStyle(.plain)
                #if os(macOS)
                // Mac preferences apply as they change: a key saves when the
                // field is committed with Return or loses focus.
                .focused($apiKeyFieldFocused)
                .onSubmit { saveKeysIfChanged() }
                .onChange(of: apiKeyFieldFocused) { _, focused in
                    if !focused { saveKeysIfChanged() }
                }
                #endif

                Button {
                    showKey.toggle()
                } label: {
                    Image(systemName: showKey ? "eye.slash" : "eye")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(appearance.palette.secondaryInk)
                        .frame(width: RhymeAITokens.Touch.minimum, height: RhymeAITokens.Touch.minimum)
                }
                .buttonStyle(.rhymePress)
                .accessibilityLabel(showKey ? "Hide API key" : "Show API key")
            }
            .padding(.horizontal, RhymeAITokens.Spacing.sm)
            .frame(minHeight: RhymeAITokens.Touch.minimum)
            .liquidGlassSurface(cornerRadius: SettingsMetrics.fieldRadius, interactive: true)

            Text(viewModel.selectedProvider.keyHint)
                .font(.caption)
                .foregroundStyle(appearance.palette.secondaryInk)

            Text(viewModel.cloudAISharingDisclosure)
                .font(.caption)
                .foregroundStyle(appearance.palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)

            Toggle(
                "Allow theme, line, and selection sharing",
                isOn: Binding(
                    get: { viewModel.hasCloudAISharingConsent(scope: .selectedContext) },
                    set: { viewModel.setCloudAISharingConsent($0, scope: .selectedContext) }
                )
            )
            .tint(consentTint)
            .accessibilityIdentifier("cloudAISelectedContextConsent")

            Toggle(
                "Allow full lyric sharing",
                isOn: Binding(
                    get: { viewModel.hasCloudAISharingConsent(scope: .wholeSong) },
                    set: { viewModel.setCloudAISharingConsent($0, scope: .wholeSong) }
                )
            )
            .tint(consentTint)
            .accessibilityIdentifier("cloudAIWholeSongConsent")
        }
        .padding(RhymeAITokens.Spacing.md)
        .liquidGlassSurface(cornerRadius: SettingsMetrics.groupRadius)
    }

    var modelSection: some View {
        VStack(alignment: .leading, spacing: RhymeAITokens.Spacing.md) {
            SettingsSectionTitle("Model", systemImage: "cpu")

            Picker("Model", selection: Binding(
                get: { viewModel.selectedModel },
                set: viewModel.saveModel
            )) {
                ForEach(AIModel.models(for: viewModel.selectedProvider)) { model in
                    Text(model.displayName).tag(model)
                }
            }
            .pickerStyle(.menu)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, RhymeAITokens.Spacing.sm)
            .frame(minHeight: RhymeAITokens.Touch.minimum)
            .liquidGlassSurface(cornerRadius: SettingsMetrics.fieldRadius, interactive: true)

            // Cloud model ids are what the provider's docs call the model; the
            // on-device placeholder id ("local-model") means nothing to a writer.
            if viewModel.selectedProvider != .local {
                Text(viewModel.selectedModel.id)
                    .font(.caption.monospaced())
                    .foregroundStyle(appearance.palette.secondaryInk)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
        }
        .padding(RhymeAITokens.Spacing.md)
        .liquidGlassSurface(cornerRadius: SettingsMetrics.groupRadius)
    }

    private var apiKeyBinding: Binding<String> {
        Binding(
            get: { editingKeys[viewModel.selectedProvider.rawValue] ?? "" },
            set: { editingKeys[viewModel.selectedProvider.rawValue] = $0 }
        )
    }

    private func saveProvider(_ provider: AIProvider) {
        withRhymeAnimation(providerSectionAnimation, reduceMotion: reduceMotion) {
            viewModel.saveProvider(provider)
        }
    }

    var hasUnsavedKeys: Bool {
        editingKeys != storedKeys
    }

    func loadSettingsState() {
        // The sheet reappears after a help sheet closes; a key being typed
        // must survive that.
        if !hasUnsavedKeys {
            for provider in AIProvider.allCases {
                editingKeys[provider.rawValue] = viewModel.apiKey(for: provider)
            }
            storedKeys = editingKeys
        }
        viewModel.refreshCloudBackupState()
        ggufDownloadManager.refreshInstalledModels()
    }

    /// The Save path, run only when a typed key differs from the Keychain's.
    func saveKeysIfChanged() {
        if hasUnsavedKeys { saveAll() }
    }

    /// The palette's toggle tint, like every other switch: the switch track on
    /// iOS (4.5:1 to the thumb on Graphite), the action colour on the Mac's checkboxes.
    private var consentTint: Color {
        appearance.palette.toggleTint
    }

    /// The keys to write, in provider order: only keys the writer changed. An
    /// untouched key that read as empty (a Keychain read failure) must not be
    /// saved as a removal.
    static func changedKeys(editing: [String: String], stored: [String: String]) -> [(AIProvider, String)] {
        AIProvider.allCases.compactMap { provider in
            guard let key = editing[provider.rawValue], key != stored[provider.rawValue] else { return nil }
            return (provider, key)
        }
    }

    @discardableResult
    func saveAll() -> Bool {
        savedConfirmation = false
        saveError = nil
        for (provider, key) in Self.changedKeys(editing: editingKeys, stored: storedKeys) {
            guard viewModel.saveApiKey(provider: provider, key: key) else {
                let action = key.isEmpty ? "remove" : "save"
                saveError = "Couldn't \(action) the \(provider.displayName) API key in the Keychain. Try again after unlocking the device."
                return false
            }
            storedKeys[provider.rawValue] = key
        }
        savedConfirmation = true
        Task {
            try? await Task.sleep(for: .seconds(2))
            savedConfirmation = false
        }
        return true
    }
}

#Preview {
    SettingsView()
        .environmentObject(EditorViewModel())
        .environmentObject(AppPersistenceState(persistenceDegraded: false, cloudSyncStatus: .on, usesCloudBackedStore: true))
        .environmentObject(GGUFDownloadManager())
}
