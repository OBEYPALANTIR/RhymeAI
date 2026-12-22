import SwiftUI
import SwiftData
import UniformTypeIdentifiers

/// Settings row metrics: the iOS sheet's touch sizes, or the Mac's standard
/// preference rows (13pt text, tight rows, controls at their own height).
enum SettingsMetrics {
    #if os(macOS)
    static let rowFont: Font = .body
    static let actionFont: Font = .body
    // 28pt controls + 4pt = a 32pt row pitch.
    static let rowSpacing: CGFloat = RhymeAITokens.Spacing.xxs
    static let exampleHugSpacing: CGFloat = RhymeAITokens.Spacing.xxs
    static let exampleGroupSpacing: CGFloat = RhymeAITokens.Spacing.sm
    static let sectionHeadingSpacing: CGFloat = RhymeAITokens.Spacing.sm
    static let buttonLabelMinHeight: CGFloat? = nil
    // The Mac shell's small radii: cards like a grouped Form, fields like text fields.
    static let groupRadius: CGFloat = RhymeAITokens.Radius.sm
    static let fieldRadius: CGFloat = RhymeAITokens.Radius.xs
    static let chipRadius: CGFloat = RhymeAITokens.Radius.xs
    #else
    // Setting names lead the page (Android: 16sp medium); actions sit one step below.
    static let rowFont: Font = .body.weight(.medium)
    static let actionFont: Font = .subheadline.weight(.medium)
    static let rowSpacing: CGFloat = RhymeAITokens.Spacing.md
    // Editor & Analysis rhythm, shared by every group: heading, control-to-example hug, item gap.
    static let exampleHugSpacing: CGFloat = RhymeAITokens.Spacing.sm
    static let exampleGroupSpacing: CGFloat = RhymeAITokens.Spacing.lg
    static let sectionHeadingSpacing: CGFloat = RhymeAITokens.Spacing.sm
    static let buttonLabelMinHeight: CGFloat? = RhymeAITokens.Touch.minimum
    static let groupRadius: CGFloat = RhymeAITokens.Radius.xl
    static let fieldRadius: CGFloat = RhymeAITokens.Radius.lg
    static let chipRadius: CGFloat = RhymeAITokens.Radius.md
    #endif
}

struct RhymeSegmentedControl<Option: Hashable>: View {
    @Namespace private var selectionAnimation
    @Environment(\.appAppearanceStyle) private var appearance
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var suppressSelectionAnimation = false

    let options: [Option]
    @Binding var selection: Option
    let accessibilityIdentifier: String
    /// Spoken name of the whole control, e.g. "Appearance".
    let label: String
    let title: (Option) -> String
    /// Controls whether a change from the current option to a new option slides
    /// on the presentation spring. Appearance switches across light and dark
    /// disable this so the segmented control's palette snaps with the rest of
    /// the window instead of animating through a low-contrast mid-frame.
    var animatesSelection: (Option, Option) -> Bool = { _, _ in true }

    var body: some View {
        #if os(macOS)
        // The Mac's own segmented control, at the standard size.
        Picker(label, selection: $selection) {
            ForEach(options, id: \.self) { option in
                Text(title(option)).tag(option)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
        .accessibilityIdentifier(accessibilityIdentifier)
        #else
        iOSBody
        #endif
    }

    @ViewBuilder
    private var iOSBody: some View {
        // More than two options cannot share a row at accessibility sizes
        // without truncating ("Gemi…", "Ope…", "Clau…"), so they stack.
        let stacked = dynamicTypeSize.isAccessibilitySize && options.count > 2
        let layout = stacked
            ? AnyLayout(VStackLayout(spacing: RhymeAITokens.Spacing.xxs))
            : AnyLayout(HStackLayout(spacing: RhymeAITokens.Spacing.xxs))
        let control = layout { segments }
            .padding(RhymeAITokens.Spacing.xxs)
            .background(
                appearance.palette.raisedSurface,
                in: RoundedRectangle(cornerRadius: RhymeAITokens.Radius.md, style: .continuous)
            )
            .outlineBorder(cornerRadius: RhymeAITokens.Radius.md)
            // Inner modifier runs after the outer `.rhymeAnimation` in SwiftUI's
            // top-down transaction flow, so any light/dark polarity change
            // (including sync from another iPad window) cancels animation here.
            .animation(nil, value: appearance.preferredColorScheme)
            // Only the sliding selection animates, scoped strictly inside this
            // control so parent tab switches (such as Trash) remain instant.
            .rhymeAnimation(
                suppressSelectionAnimation ? nil : RhymeAITokens.Motion.presentation,
                value: selection
            )

        if stacked {
            // Stacked segments no longer line up with a one-row segmented
            // control, so each button speaks for itself with its selected
            // trait.
            control
                .accessibilityElement(children: .contain)
                .accessibilityLabel(label)
                .accessibilityIdentifier(accessibilityIdentifier)
        } else {
            // Assistive technology and UI tests get the system segmented
            // control: one named group whose segments report selection and
            // position ("2 of 3"), laid out over the equal-width segments
            // drawn above.
            control
                .accessibilityRepresentation {
                    Picker(label, selection: Binding(get: { selection }, set: { select($0) })) {
                        ForEach(options, id: \.self) { option in
                            Text(title(option)).tag(option)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier(accessibilityIdentifier)
                }
        }
    }

    private func select(_ option: Option) {
        guard option != selection else { return }
        suppressSelectionAnimation = !animatesSelection(selection, option)
        selection = option
    }

    @ViewBuilder
    private var segments: some View {
        ForEach(options, id: \.self) { option in
            let isSelected = selection == option
            Button {
                select(option)
            } label: {
                Text(title(option))
                    .font(.caption.weight(isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? appearance.palette.onAction : appearance.palette.primaryInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                    .frame(maxWidth: .infinity, minHeight: RhymeAITokens.Touch.minimum)
                    .background {
                        if isSelected {
                            RoundedRectangle(cornerRadius: RhymeAITokens.Radius.sm, style: .continuous)
                                .fill(appearance.palette.action)
                                .matchedGeometryEffect(id: "selection", in: selectionAnimation)
                        }
                    }
            }
            .buttonStyle(.rhymePress)
            .accessibilityLabel(title(option))
            .accessibilityValue(isSelected ? "Selected" : "Not selected")
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        }
    }
}

struct SettingsSaveBar: View {
    let saved: Bool
    /// Only API keys wait for Save, so the button is live only while a typed
    /// key differs from the stored one.
    let hasChanges: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(
                saved ? "Saved" : "Save Key",
                systemImage: saved ? "checkmark.circle.fill" : "checkmark"
            )
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: RhymeAITokens.Touch.minimum)
            .appearanceActionSurface(cornerRadius: SettingsMetrics.fieldRadius, isEnabled: saved || hasChanges)
        }
        .buttonStyle(.rhymePress)
        .disabled(saved || !hasChanges)
        .accessibilityHint(hasChanges ? "Saves your API key" : "Nothing to save. Settings apply as you change them")
        .accessibilityIdentifier("saveSettingsButton")
    }
}

struct SettingsLocalModelSection: View {
    /// Shared with the assistant's on-device section so both screens show one glyph.
    #if os(macOS)
    static let onDeviceGlyph = "desktopcomputer"
    #else
    static let onDeviceGlyph = "iphone.gen3.radiowaves.left.and.right"
    #endif

    @EnvironmentObject private var viewModel: EditorViewModel
    @State private var customModelImporterPresented = false
    @State private var customImportError: String?
    @State private var modelToDelete: GGUFDownloadOption?
    @State private var customModelToDelete: GGUFCustomModel?

    @EnvironmentObject private var ggufDownloadManager: GGUFDownloadManager
    @ObservedObject private var inferenceStatus = LocalInferenceStatus.shared
    @Environment(\.appAppearanceStyle) private var appearance
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: RhymeAITokens.Spacing.md) {
            localStatusRow
            if AIService.ggufRunner.hasResidentModel {
                Button {
                    Task { await AIService.unloadGGUFRunner() }
                } label: {
                    Text("Unload Model").font(SettingsMetrics.actionFont)
                        .frame(minHeight: SettingsMetrics.buttonLabelMinHeight)
                }
                .buttonStyle(.bordered)
                .disabled(inferenceStatus.loadingCount > 0 || viewModel.isLoading || viewModel.rewriteLoading)
                .accessibilityIdentifier("unloadModel")
            }

            if GGUFModelService.isEngineAvailable {
                // Also while Gemma stays chosen with nothing installed (its model was deleted),
                // so Apple Intelligence can still be picked.
                if !ggufDownloadManager.installedModelFiles.isEmpty || ggufDownloadManager.engineChoice == .gemma {
                    enginePickerRow
                }

                customModelSelector

                SettingsSectionTitle("RhymeAI Gemma Downloads", systemImage: "arrow.down.circle")

                ForEach(GGUFDownloadCatalog.options) { option in
                    gemmaDownloadRow(option)
                }

                if let statusMessage = ggufDownloadManager.statusMessage {
                    Label(
                        statusMessage,
                        systemImage: ggufDownloadManager.activeDownloadID == nil
                            ? "checkmark.circle.fill"
                            : "arrow.down.circle.fill"
                    )
                    .font(.caption)
                    .foregroundStyle(ggufDownloadManager.activeDownloadID == nil ? appearance.palette.success : appearance.palette.secondaryInk)
                    .accessibilityIdentifier("gemmaDownloadMessage")
                }

                if let errorMessage = ggufDownloadManager.errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(appearance.palette.error)
                        .accessibilityIdentifier("gemmaDownloadError")
                }

                Text(ggufDownloadManager.installedModelFiles.isEmpty
                     ? "Download a RhymeAI-tuned Gemma model for private on-device suggestions. Downloads continue if you close Settings."
                     : "The selected GGUF model runs directly on this device with llama.cpp. Apple Intelligence remains available as an alternative."
                )
                .font(.caption)
                .foregroundStyle(appearance.palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Gemma downloads and the GGUF engine are unavailable in this build. Apple Intelligence remains the on-device local option.")
                    .font(.caption)
                    .foregroundStyle(appearance.palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("gemmaUnavailableMessage")
            }
        }
        .alert(
            Text("Delete \(modelToDelete?.title ?? "")?"),
            isPresented: Binding(get: { modelToDelete != nil }, set: { if !$0 { modelToDelete = nil } }),
            presenting: modelToDelete
        ) { option in
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                viewModel.cancelEditorAIWork()
                Task { await ggufDownloadManager.delete(option) }
            }
        } message: { option in
            let bytes = ggufDownloadManager.catalogBytesOnDisk[option.fileName] ?? 0
            Text("Frees \(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)) on this device. You can download it again later.")
        }
        .alert(
            Text("Delete \(customModelToDelete?.displayName ?? "")?"),
            isPresented: Binding(get: { customModelToDelete != nil }, set: { if !$0 { customModelToDelete = nil } }),
            presenting: customModelToDelete
        ) { model in
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                viewModel.cancelEditorAIWork()
                Task { await ggufDownloadManager.deleteCustom(model) }
            }
        } message: { _ in
            Text("Removes this imported model file from this device.")
        }
    }

    private var customModelSelector: some View {
        VStack(alignment: .leading, spacing: RhymeAITokens.Spacing.sm) {
            SettingsSectionTitle("Custom Models", systemImage: "externaldrive")
            ForEach(GGUFCustomModelRegistry.models().filter { ggufDownloadManager.installedModelFiles.contains($0.fileName) }) { model in
                HStack(spacing: RhymeAITokens.Spacing.xs) {
                    Button {
                        viewModel.cancelEditorAIWork()
                        if ggufDownloadManager.selectCustom(model) {
                            viewModel.saveProvider(.local)
                            viewModel.saveModel(.localModel)
                        }
                    } label: {
                        Label(model.displayName, systemImage: ggufDownloadManager.selectedModelFileName == model.fileName ? "checkmark.circle.fill" : "externaldrive")
                            .frame(maxWidth: .infinity, minHeight: SettingsMetrics.buttonLabelMinHeight, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("customGGUF.\(model.id)")

                    Button(role: .destructive) {
                        customModelToDelete = model
                    } label: {
                        Image(systemName: "trash")
                            .foregroundStyle(appearance.palette.error)
                            .frame(minWidth: RhymeAITokens.Touch.minimum, minHeight: RhymeAITokens.Touch.minimum)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Delete \(model.displayName)")
                    .accessibilityIdentifier("deleteCustomGGUF.\(model.id)")
                }
            }
            Button {
                customModelImporterPresented = true
            } label: {
                Label("Import GGUF Model", systemImage: "square.and.arrow.down")
                    .frame(minHeight: SettingsMetrics.buttonLabelMinHeight)
                    .contentShape(Rectangle())
            }
            .accessibilityIdentifier("importCustomGGUFModel")
            if let customImportError { Text(customImportError).foregroundStyle(appearance.palette.error) }
        }
        .disabled(ggufDownloadManager.activeDownloadID != nil || ggufDownloadManager.isRestoringDownloads || ggufDownloadManager.isVerifying ||
                  ggufDownloadManager.deletingModelFileName != nil)
        .fileImporter(isPresented: $customModelImporterPresented, allowedContentTypes: [.data], allowsMultipleSelection: false) { result in
            switch result {
            case .success(let urls):
                guard let source = urls.first else { return }
                customImportError = nil
                viewModel.cancelEditorAIWork()
                Task {
                    if await ggufDownloadManager.importCustomModel(from: source) {
                        viewModel.saveProvider(.local)
                        viewModel.saveModel(.localModel)
                    }
                }
            case .failure(let error):
                customImportError = error.localizedDescription
            }
        }
    }

    private var localStatusRow: some View {
        HStack(alignment: .top, spacing: RhymeAITokens.Spacing.md) {
            Image(systemName: Self.onDeviceGlyph)
                .font(.title2)
                .foregroundStyle(appearance.palette.action)
                .frame(width: RhymeAITokens.Touch.minimum, height: RhymeAITokens.Touch.minimum)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: RhymeAITokens.Spacing.xs) {
                Text("Apple Foundation Models")
                    .font(.headline)

                Text("Runs suggestions on-device when Apple Intelligence is available. No API key is needed.")
                    .font(.caption)
                    .foregroundStyle(appearance.palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(RhymeAITokens.Spacing.md)
        .liquidGlassSurface(cornerRadius: SettingsMetrics.groupRadius)
    }

    private var enginePickerRow: some View {
        VStack(alignment: .leading, spacing: RhymeAITokens.Spacing.sm) {
            SettingsSectionTitle("On-Device Engine", systemImage: "cpu")

            RhymeSegmentedControl(
                options: GGUFEngineChoice.allCases,
                selection: Binding(
                    get: { ggufDownloadManager.engineChoice },
                    set: { choice in
                        viewModel.cancelEditorAIWork()
                        ggufDownloadManager.selectEngine(choice)
                    }
                ),
                accessibilityIdentifier: "ggufEnginePicker",
                label: "On-Device Engine",
                title: \.displayName
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(RhymeAITokens.Spacing.md)
        .liquidGlassSurface(cornerRadius: SettingsMetrics.groupRadius)
    }

    private func gemmaDownloadRow(_ option: GGUFDownloadOption) -> some View {
        let isDownloaded = ggufDownloadManager.installedModelFiles.contains(option.fileName)
        let isSelected = ggufDownloadManager.selectedModelFileName == option.fileName
        let isDownloading = ggufDownloadManager.activeDownloadID == option.id
        let isOnDisk = ggufDownloadManager.catalogBytesOnDisk[option.fileName] != nil

        return VStack(alignment: .leading, spacing: 0) {
            Button {
                if isDownloading {
                    ggufDownloadManager.pauseDownload()
                } else if isDownloaded {
                    viewModel.cancelEditorAIWork()
                    ggufDownloadManager.select(option)
                } else {
                    ggufDownloadManager.start(option)
                }
            } label: {
                VStack(alignment: .leading, spacing: RhymeAITokens.Spacing.sm) {
                    // Beside each other at standard sizes; stacked at accessibility
                    // sizes, where a row left the title one or two letters wide.
                    let stacked = dynamicTypeSize.isAccessibilitySize
                    let rowLayout = stacked
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: RhymeAITokens.Spacing.sm))
                        : AnyLayout(HStackLayout(alignment: .center, spacing: RhymeAITokens.Spacing.md))
                    rowLayout {
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "arrow.down.circle.fill")
                            .font(.title3)
                            .foregroundStyle(isSelected ? appearance.palette.success : appearance.palette.action)
                            .frame(width: 36, height: 36)

                        VStack(alignment: .leading, spacing: 3) {
                            Text(option.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(appearance.palette.primaryInk)

                            if option.isRecommended {
                                Text("Recommended")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(appearance.palette.action)
                            }

                            Text("\(option.subtitle) · \(option.size)")
                                .font(.caption)
                                .foregroundStyle(appearance.palette.secondaryInk)
                        }
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)

                        if !stacked {
                            Spacer(minLength: RhymeAITokens.Spacing.sm)
                        }

                        Text(downloadActionTitle(isDownloaded: isDownloaded, isSelected: isSelected, isDownloading: isDownloading))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(isSelected ? appearance.palette.success : appearance.palette.primaryInk)
                            .fixedSize()
                            .padding(.horizontal, RhymeAITokens.Spacing.sm)
                            .padding(.vertical, 7)
                            .liquidGlassSurface(cornerRadius: SettingsMetrics.chipRadius)
                    }

                    if isDownloading {
                        ProgressView(value: ggufDownloadManager.progress)
                            .tint(appearance.palette.action)
                            .accessibilityValue("\(Int(ggufDownloadManager.progress * 100)) percent")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, RhymeAITokens.Spacing.md)
                .padding(.horizontal, RhymeAITokens.Spacing.md)
                .padding(.bottom, isOnDisk ? RhymeAITokens.Spacing.xs : RhymeAITokens.Spacing.md)
                .contentShape(Rectangle())
            }
            .buttonStyle(.rhymePress)
            .disabled(ggufDownloadManager.isRestoringDownloads || ggufDownloadManager.isPausing ||
                      ggufDownloadManager.isVerifying || ggufDownloadManager.deletingModelFileName != nil ||
                      (ggufDownloadManager.activeDownloadID != nil && !isDownloading))
            .accessibilityIdentifier("gemmaDownload.\(option.id)")

            // A stale same-name file (previous version) is not installed but is still deletable.
            // Placed inside the card below the action row so it never overlaps at XXXL sizes.
            if isOnDisk {
                HStack {
                    Spacer(minLength: 0)
                    Button {
                        modelToDelete = option
                    } label: {
                        Label("Delete", systemImage: "trash")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(appearance.palette.error)
                            .padding(.horizontal, RhymeAITokens.Spacing.sm)
                            .frame(minWidth: RhymeAITokens.Touch.minimum, minHeight: RhymeAITokens.Touch.minimum)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.rhymePress)
                    // Off while this entry downloads (cancel that first) or a local model is loading or generating.
                    .disabled(isDownloading || ggufDownloadManager.isRestoringDownloads || ggufDownloadManager.isVerifying ||
                              ggufDownloadManager.deletingModelFileName != nil || inferenceStatus.loadingCount > 0 || viewModel.isLoading || viewModel.rewriteLoading)
                    .accessibilityLabel("Delete \(option.title)")
                    .accessibilityIdentifier("gemmaDelete.\(option.id)")
                }
                .padding(.horizontal, RhymeAITokens.Spacing.sm)
                .padding(.bottom, RhymeAITokens.Spacing.xs)
            }
        }
        .liquidGlassSurface(cornerRadius: SettingsMetrics.fieldRadius, interactive: !isSelected)
    }

    private func downloadActionTitle(isDownloaded: Bool, isSelected: Bool, isDownloading: Bool) -> String {
        if isDownloading { return "Pause" }
        if isSelected { return "Selected" }
        if isDownloaded { return "Use" }
        return "Download"
    }
}

struct SettingsEditorSection: View {
    @AppStorage(EditorFontScale.storageKey) private var fontSize = Double(EditorFontScale.defaultSize)
    @EnvironmentObject private var viewModel: EditorViewModel
    @Environment(\.appAppearanceStyle) private var appearance
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Binding var activeHelp: FeatureHelp?
    @AppStorage(DominantHand.storageKey) private var dominantHandRawValue = DominantHand.right.rawValue
    @AppStorage(OneLinerInstantAction.storageKey) private var oneLinerInstantActionRawValue = OneLinerInstantAction.keyboard.rawValue

    var body: some View {
        VStack(alignment: .leading, spacing: RhymeAITokens.Spacing.lg) {
            editorGroup("Editor font size", systemImage: "textformat.size") {
                let size = EditorFontScale.clamped(CGFloat(fontSize))
                VStack(alignment: .leading, spacing: SettingsMetrics.exampleHugSpacing) {
                    Text("\(Int(size)) pt").monospacedDigit()
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: RhymeAITokens.Spacing.sm) { zoomButtons(size) }
                        VStack(alignment: .leading) { zoomButtons(size) }
                    }
                    .buttonStyle(.bordered)
                    .font(SettingsMetrics.actionFont)
                }
            }
            #if !os(macOS)
            // Puts UnBlock + mic and the One Liners Record + Type on this side.
            // The Mac has no floating clusters, so the setting is iOS-only.
            editorGroup("Dominant hand", systemImage: "hand.raised") {
                VStack(alignment: .leading, spacing: SettingsMetrics.exampleHugSpacing) {
                    RhymeSegmentedControl(
                        options: DominantHand.allCases,
                        selection: Binding(
                            get: { DominantHand.resolve(dominantHandRawValue) },
                            set: { dominantHandRawValue = $0.rawValue }
                        ),
                        accessibilityIdentifier: "dominantHandPicker",
                        label: "Dominant hand",
                        title: \.displayName
                    )
                    // Physical sides: Left reads on the left in right-to-left layouts too.
                    .environment(\.layoutDirection, .leftToRight)

                    DominantHandExampleBox(hand: DominantHand.resolve(dominantHandRawValue))
                }
            }
            #endif

            // What opening One Liners starts at once. Record and Type requests ignore it.
            editorGroup("One Liners", systemImage: "text.quote") {
                VStack(alignment: .leading, spacing: SettingsMetrics.exampleHugSpacing) {
                    RhymeSegmentedControl(
                        options: OneLinerInstantAction.allCases,
                        selection: Binding(
                            get: { OneLinerInstantAction.resolve(oneLinerInstantActionRawValue) },
                            set: { oneLinerInstantActionRawValue = $0.rawValue }
                        ),
                        accessibilityIdentifier: "oneLinerInstantActionPicker",
                        label: "One Liners instant action",
                        title: \.displayName
                    )

                    OneLinerInstantActionExampleBox(action: OneLinerInstantAction.resolve(oneLinerInstantActionRawValue))
                }
            }

            editorGroup("Lyrics", systemImage: "textformat") {
                editorToolRow("Syllable Guide", help: .underlineSyllables, isOn: binding(viewModel.isSyllableColoringEnabled, setter: viewModel.saveIsSyllableColoringEnabled)) {
                    SyllableGuideExampleBox(
                        enabled: viewModel.isSyllableColoringEnabled,
                        rhymesEnabled: viewModel.isRhymeHighlightEnabled
                    )
                }

                editorToolRow("Rhyme Families", help: .colorRhymes, isOn: binding(viewModel.isRhymeHighlightEnabled, setter: viewModel.saveIsRhymeHighlightEnabled)) {
                    RhymeFamiliesExampleBox(enabled: viewModel.isRhymeHighlightEnabled)
                }

                // The colour key, reachable without hunting for the right "?" beside a toggle.
                Button {
                    activeHelp = .colorKey
                } label: {
                    Label {
                        Text(FeatureHelp.colorKey.title)
                            .foregroundStyle(appearance.palette.primaryInk)
                    } icon: {
                        Image(systemName: "paintpalette")
                            .foregroundStyle(appearance.palette.action)
                    }
                    .font(SettingsMetrics.actionFont)
                    .frame(maxWidth: .infinity, minHeight: RhymeAITokens.Touch.minimum, alignment: .leading)
                }
                .buttonStyle(.rhymePress)
                .accessibilityHint("Shows what the syllable and rhyme colors mean")
                .accessibilityIdentifier("syllableRhymeGuideButton")
            }

            editorGroup("Assistant", systemImage: "sparkles") {
                editorToolRow("Whole Song Context", help: .wholeSongContext, isOn: binding(viewModel.useWholeSongContext, setter: viewModel.saveUseWholeSongContext)) {
                    WholeSongContextExampleBox(enabled: viewModel.useWholeSongContext)
                }

                editorToolRow("Stress + IPA", help: .stressIPA, isOn: binding(viewModel.isStressPreviewEnabled, setter: viewModel.saveIsStressPreviewEnabled)) {
                    StressIpaExampleBox(enabled: viewModel.isStressPreviewEnabled)
                }

                editorToolRow("Highlight Suggestion Rhymes", help: .highlightRhymes, isOn: binding(viewModel.isHighlightEnabled, setter: viewModel.saveIsHighlightEnabled)) {
                    HighlightRhymesExampleBox(enabled: viewModel.isHighlightEnabled)
                }

                editorToolRow("Beat Grid", help: .beatGrid, isOn: binding(viewModel.isBeatGridEnabled, setter: viewModel.saveIsBeatGridEnabled)) {
                    BeatGridExampleBox(enabled: viewModel.isBeatGridEnabled)
                }
            }
        }
        .accessibilityIdentifier("editorSettingsSection")
    }

    private func binding(_ value: Bool, setter: @escaping (Bool) -> Void) -> Binding<Bool> {
        Binding(get: { value }, set: setter)
    }

    @ViewBuilder private func zoomButtons(_ size: CGFloat) -> some View {
        Button(action: EditorFontScale.zoomOut) { Text("Smaller").frame(minHeight: SettingsMetrics.buttonLabelMinHeight) }
            .disabled(size <= EditorFontScale.minSize)
        Button(action: EditorFontScale.reset) { Text("Actual Size").frame(minHeight: SettingsMetrics.buttonLabelMinHeight) }
            .disabled(size == EditorFontScale.defaultSize)
        Button(action: EditorFontScale.zoomIn) { Text("Bigger").frame(minHeight: SettingsMetrics.buttonLabelMinHeight) }
            .disabled(size >= EditorFontScale.maxSize)
    }

    /// One Editor & Analysis card: heading, then its items on the shared group rhythm.
    private func editorGroup<Content: View>(
        _ title: String,
        systemImage: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: SettingsMetrics.sectionHeadingSpacing) {
            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    Text(title)
                } else {
                    Label(title, systemImage: systemImage)
                        .labelStyle(.titleAndIcon)
                }
            }
            .font(.title3.bold())
            .foregroundStyle(appearance.palette.primaryInk)
            .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: SettingsMetrics.exampleGroupSpacing) {
                content()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(RhymeAITokens.Spacing.md)
        .liquidGlassSurface(cornerRadius: SettingsMetrics.groupRadius)
    }

    private func editorToolRow<Example: View>(
        _ text: String,
        help: FeatureHelp,
        isOn: Binding<Bool>,
        @ViewBuilder example: () -> Example
    ) -> some View {
        VStack(alignment: .leading, spacing: SettingsMetrics.exampleHugSpacing) {
            settingsToggleRow(text, help: help, isOn: isOn)
            example()
        }
    }

    private func settingsToggleRow(_ text: String, help: FeatureHelp, isOn: Binding<Bool>) -> some View {
        HStack {
            HStack(spacing: RhymeAITokens.Spacing.xs) {
                Text(text)
                    .font(SettingsMetrics.rowFont)
                    .foregroundStyle(appearance.palette.primaryInk)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    activeHelp = help
                } label: {
                    Image(systemName: "questionmark.circle")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(appearance.palette.secondaryInk)
                        .frame(minWidth: RhymeAITokens.Touch.minimum, minHeight: RhymeAITokens.Touch.minimum, alignment: .leading)
                }
                .buttonStyle(.rhymePress)
                .accessibilityLabel("\(help.title) help")
            }

            Spacer()

            Toggle("", isOn: isOn)
                .labelsHidden()
                .tint(appearance.palette.toggleTint)
                .accessibilityLabel(text)
        }
    }
}

private struct QuarantineRecoveryView: View {
    @EnvironmentObject private var editor: EditorViewModel
    @Query(sort: \SongProject.updatedAt, order: .reverse) private var songs: [SongProject]
    @State private var recordings: [VoiceMemoService.QuarantinedRecording] = []
    @State private var pendingDelete: VoiceMemoService.QuarantinedRecording?
    @State private var working = false
    @State private var failure: String?

    var body: some View {
        VStack(alignment: .leading, spacing: RhymeAITokens.Spacing.sm) {
            if !recordings.isEmpty {
                Text("Quarantined Recordings").font(.headline)
                ForEach(recordings) { item in
                    Text(item.url.lastPathComponent).font(.body)
                    Text(item.modified.formatted()).font(.caption)
                    VStack(alignment: .leading, spacing: SettingsMetrics.exampleHugSpacing) {
                        Menu {
                            ForEach(songs) { song in
                                Button(destinationTitle(song)) {
                                    failure = nil
                                    working = true
                                    Task {
                                        defer { working = false }
                                        do { try await editor.restoreQuarantined(item, to: song.id) }
                                        catch { failure = error.localizedDescription }
                                        await reload()
                                    }
                                }
                            }
                        } label: {
                            Label("Restore to Song", systemImage: "arrow.uturn.backward")
                                .frame(minHeight: SettingsMetrics.buttonLabelMinHeight)
                        }
                        .disabled(songs.isEmpty)
                        Button(role: .destructive) { pendingDelete = item } label: {
                            Label("Delete Forever", systemImage: "trash")
                                .frame(minHeight: SettingsMetrics.buttonLabelMinHeight)
                        }
                    }
                    .font(SettingsMetrics.actionFont)
                    .disabled(working)
                    Divider()
                }
                if songs.isEmpty { Text("Create a song to restore recordings.").font(.caption) }
            }
            if let failure { Text(failure).font(.callout) }
        }
        .task { await reload() }
        .confirmationDialog("Delete this recording forever?", isPresented: Binding(
            get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }
        ), presenting: pendingDelete) { item in
            Button("Delete Forever", role: .destructive) {
                failure = nil
                do { try editor.deleteQuarantined(item) }
                catch { failure = error.localizedDescription }
                Task { await reload() }
            }
        } message: { item in
            Text("\(item.url.lastPathComponent) cannot be recovered after deletion.")
        }
    }

    private func destinationTitle(_ song: SongProject) -> String {
        let title = song.title.isEmpty ? "Untitled" : song.title
        guard songs.contains(where: { $0.id != song.id && $0.title == song.title }) else { return title }
        return "\(title) · \(song.updatedAt.formatted()) · \(song.id.prefix(6))"
    }

    private func reload() async {
        do { recordings = try await editor.quarantinedRecordings() }
        catch { failure = error.localizedDescription }
    }
}

struct SettingsCloudBackupSection: View {
    @EnvironmentObject private var viewModel: EditorViewModel
    @EnvironmentObject private var persistenceState: AppPersistenceState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.appAppearanceStyle) private var appearance
    @Environment(\.openURL) private var openURL
    @State private var isExpanded = false
    @State private var migratePromptShown = false
    @State private var migratePassphrase = ""
    @State private var importerShown = false
    @State private var exporterShown = false
    @State private var pendingExport: BackupExportFile?
    @State private var earlierBackupsShown = false
    /// The iOS Backup page is this section's own screen, so it shows the
    /// controls without a disclosure; the Mac tab keeps the disclosure.
    var alwaysExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if alwaysExpanded {
                header
                    .frame(maxWidth: .infinity, alignment: .leading)
                backupControls
                    .padding(.top, RhymeAITokens.Spacing.md)
            } else {
                Button {
                    withRhymeAnimation(RhymeAITokens.Motion.settle, reduceMotion: reduceMotion) {
                        isExpanded.toggle()
                    }
                } label: {
                    HStack(spacing: RhymeAITokens.Spacing.md) {
                        header

                        Spacer(minLength: 0)

                        Image(systemName: "chevron.down")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(appearance.palette.secondaryInk)
                            .rotationEffect(.degrees(isExpanded ? 180 : 0))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.rhymePress)
                .accessibilityIdentifier("cloudBackupDisclosure")
                .accessibilityLabel(isExpanded ? "Collapse backup" : "Expand backup")

                // Clipped so the controls reveal below the header instead of
                // sliding over it and the card above.
                VStack(spacing: 0) {
                    if isExpanded {
                        backupControls
                            .padding(.top, RhymeAITokens.Spacing.md)
                            .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                    }
                }
                // Full width so the clip only grows downward, not from the leading edge.
                .frame(maxWidth: .infinity, alignment: .leading)
                .clipped()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(RhymeAITokens.Spacing.md)
        .liquidGlassSurface(cornerRadius: SettingsMetrics.groupRadius)
        .alert("Migrate older encrypted backup", isPresented: $migratePromptShown) {
            SecureField("Backup passphrase", text: $migratePassphrase)
                .accessibilityIdentifier("migratePassphrase")
            Button("Cancel", role: .cancel) { migratePassphrase = "" }
            Button("Migrate") {
                let passphrase = migratePassphrase
                migratePassphrase = ""
                Task { await viewModel.migrateLegacyBackup(passphrase: passphrase) }
            }
        } message: {
            Text("Enter the passphrase of your older encrypted backup. It is used once to move that backup to the new format and is not kept.")
        }
        .alert(
            "Back up with no songs here?",
            isPresented: Binding(get: { viewModel.emptyBackupConfirmation != nil }, set: { if !$0 { viewModel.emptyBackupConfirmation = nil } }),
            presenting: viewModel.emptyBackupConfirmation
        ) { _ in
            Button("Cancel", role: .cancel) {}
            Button("Back Up Anyway") {
                Task { await viewModel.backUpNow(confirmedEmptyMerge: true) }
            }
        } message: { remoteSongs in
            Text("This device has no songs. Google Drive's \(remoteSongs) \(remoteSongs == 1 ? "song" : "songs") would be merged with nothing. Restore from backup to bring them here instead.")
        }
        .sheet(isPresented: $earlierBackupsShown) {
            EarlierBackupsSheet()
        }
        .fileImporter(isPresented: $importerShown, allowedContentTypes: [.zip, .json], allowsMultipleSelection: false) { result in
            let data: Data
            do {
                guard let url = try result.get().first else { return }
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                data = try Data(contentsOf: url)
            } catch {
                viewModel.reportBackupFileFailure("Import failed: couldn't read the chosen file.", error)
                return
            }
            Task { await viewModel.importBackupFile(data) }
        }
        .fileExporter(
            isPresented: $exporterShown,
            item: pendingExport,
            contentTypes: [.zip],
            defaultFilename: pendingExport?.fileName
        ) { result in
            finishExport()
            if case .failure(let error) = result {
                viewModel.reportBackupFileFailure("Export failed: the file couldn't be saved.", error)
            }
        } onCancellation: {
            finishExport()
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: RhymeAITokens.Spacing.xs) {
            SettingsSectionTitle("Backup", systemImage: "externaldrive.badge.icloud")
            cloudSyncStatusRow
            providerStatusRow
        }
    }

    private func finishExport() {
        pendingExport?.removeTemporaryFiles()
        pendingExport = nil
    }

    // The Mac keeps its 32pt preference-row pitch; iOS keeps 12pt between touch rows.
    #if os(macOS)
    private static let backupRowSpacing = SettingsMetrics.rowSpacing
    #else
    private static let backupRowSpacing = RhymeAITokens.Spacing.sm
    #endif

    private var backupControls: some View {
        VStack(alignment: .leading, spacing: Self.backupRowSpacing) {
            QuarantineRecoveryView()
            if case .failed = viewModel.backupStatus {
                row("Retry", systemImage: "arrow.clockwise", id: "backupRetry", enabled: viewModel.canRunCloudBackup) {
                    Task { await viewModel.backUpNow() }
                }
            }
            if viewModel.cloudBackupConnected {
                row("Disconnect", systemImage: "link.badge.minus", id: "disconnectGoogleDrive", enabled: !viewModel.cloudBackupIsWorking) {
                    Task { await viewModel.disconnectGoogleDrive() }
                }
            } else {
                row("Connect Google Drive", systemImage: "link.badge.plus", id: "connectGoogleDrive", enabled: viewModel.cloudBackupConfigured) {
                    Task { await viewModel.connectGoogleDrive() }
                }
            }
            row("Back up now", systemImage: "arrow.up.doc.fill", id: "backUpNow", enabled: viewModel.canRunCloudBackup) {
                Task { await viewModel.backUpNow() }
            }
            row("Restore from backup", systemImage: "arrow.down.doc.fill", id: "restoreFromBackup", enabled: viewModel.canRunCloudBackup) {
                Task { await viewModel.restoreBackupNow() }
            }
            if viewModel.cloudBackupConnected {
                row("Recover an earlier backup…", systemImage: "clock.arrow.circlepath", id: "recoverEarlierBackup", enabled: viewModel.canRunCloudBackup) {
                    earlierBackupsShown = true
                }
            }
            if viewModel.legacyBackupNeedsPassphrase {
                row("Migrate older encrypted backup…", systemImage: "lock.open", id: "migrateLegacyBackup", enabled: viewModel.canRunCloudBackup) {
                    migratePromptShown = true
                }
            }
            row("Export all songs…", systemImage: "square.and.arrow.up", id: "exportAllSongs", enabled: !viewModel.cloudBackupIsWorking) {
                if let archive = viewModel.exportAllSongs() {
                    pendingExport = archive
                    exporterShown = true
                }
            }
            row("Import from file…", systemImage: "square.and.arrow.down", id: "importBackupFile", enabled: !viewModel.cloudBackupIsWorking) {
                importerShown = true
            }

            ForEach(viewModel.interruptedDrafts) { draft in
                DisclosureGroup("Interrupted draft · \(draft.title)") {
                    ShareLink(item: draft.text) { Label("Copy or share draft text", systemImage: "doc.on.doc") }
                    ForEach(draft.recordings, id: \.self) { file in
                        ShareLink(item: file) { Label(file.lastPathComponent, systemImage: "waveform") }
                    }
                }
            }

            if !viewModel.cloudBackupStatusText.isEmpty {
                Label(viewModel.cloudBackupStatusText, systemImage: viewModel.cloudBackupLastResultIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(viewModel.cloudBackupLastResultIsError ? appearance.palette.error : appearance.palette.success)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("cloudBackupStatus")
            }
            if viewModel.oversizedRecordingCount > 0 {
                let count = viewModel.oversizedRecordingCount
                Text("\(count) \(count == 1 ? "recording is" : "recordings are") over 16 MB and \(count == 1 ? "stays" : "stay") on this device only.")
                    .font(.caption)
                    .foregroundStyle(appearance.palette.secondaryInk)
                    .accessibilityIdentifier("oversizedRecordingsNote")
            }
            if !viewModel.recordingsNeedingAttention.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("These recordings couldn't move to their new file names because another file is in the way. Both are kept on this device.")
                        .font(.caption)
                        .foregroundStyle(appearance.palette.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(viewModel.recordingsNeedingAttention, id: \.self) { url in
                        HStack {
                            Text(viewModel.attentionLabel(for: url))
                                .font(.caption)
                                .lineLimit(2)
                            Spacer()
                            Button("Keep separately") { Task { await viewModel.keepRecordingSeparately(url) } }
                                .font(.caption.weight(.semibold))
                                .frame(minHeight: RhymeAITokens.Touch.minimum)
                                .accessibilityIdentifier("keepRecordingSeparately")
                        }
                    }
                }
                .accessibilityIdentifier("recordingsNeedingAttention")
            }
            if !viewModel.recordingNotes.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(viewModel.recordingNotes, id: \.self) { note in
                        Text(note)
                            .font(.caption)
                            .foregroundStyle(appearance.palette.secondaryInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Button("Check recordings again") { Task { _ = await viewModel.reconcileRecordings() } }
                        .font(.caption.weight(.semibold))
                        .frame(minHeight: RhymeAITokens.Touch.minimum)
                        .accessibilityIdentifier("checkRecordingsAgain")
                }
                .accessibilityIdentifier("recordingNotes")
            }
            if viewModel.recordingRecordsDamaged {
                VStack(alignment: .leading, spacing: 4) {
                    Text("A record of recordings changes is damaged, so recordings can't be changed. Every file is kept. Repairing sets a damaged move record aside; a deletion record without a time is never given one, so it is kept.")
                        .font(.caption)
                        .foregroundStyle(appearance.palette.error)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Repair recordings records") { Task { await viewModel.repairRecordingRecords() } }
                        .font(.caption.weight(.semibold))
                        .frame(minHeight: RhymeAITokens.Touch.minimum)
                        .accessibilityIdentifier("repairRecordingRecords")
                }
            }
            if viewModel.recordingAdoptionStalled {
                Text("Some recordings couldn't be read into the library yet. They stay on this device.")
                    .font(.caption)
                    .foregroundStyle(appearance.palette.secondaryInk)
                    .accessibilityIdentifier("recordingsStalledNote")
            }
            if !viewModel.cloudBackupConfigured {
                Text("Google Drive isn't set up in this build.")
                    .font(.caption)
                    .foregroundStyle(appearance.palette.secondaryInk)
            }
            Text("Songs, trash and recordings are backed up to your Google Drive's private app storage. API keys are never included. Songs and recordings also sync through iCloud.")
                .font(.caption)
                .foregroundStyle(appearance.palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("backupFooter")
        }
    }

    private func row(_ title: String, systemImage: String, id: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: RhymeAITokens.Touch.minimum, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.rhymePress)
        .disabled(!enabled)
        // Disabled ink, not a fade: a faded label fell near 2:1.
        .foregroundStyle(enabled ? AnyShapeStyle(HierarchicalShapeStyle.primary) : AnyShapeStyle(appearance.palette.disabledInk))
        .accessibilityIdentifier(id)
    }

    /// "Last backed up 2 minutes ago · Google Drive"; refreshed while visible.
    private var providerStatusRow: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let text = providerStatusText(now: context.date)
            Label {
                Text(text)
            } icon: {
                Image(systemName: providerStatusIcon)
                    // "just now" wears the success colour at the save indicator's 80%; the text stays in ink.
                    .foregroundStyle(providerStatusIconColor(now: context.date))
                    .symbolEffect(.rotate, isActive: isBackingUp && !reduceMotion)
            }
            .font(.caption)
            .foregroundStyle(isFailed ? appearance.palette.error : appearance.palette.secondaryInk)
            .fixedSize(horizontal: false, vertical: true)
            // Text and glyph cross-fade in place on the state tier instead of swapping in one frame.
            .contentTransition(.opacity)
            .rhymeAnimation(RhymeAITokens.Motion.state, value: text)
            .accessibilityIdentifier("backupProviderStatus")
        }
    }

    private var isFailed: Bool {
        if case .failed = viewModel.backupStatus { return true }
        return false
    }

    private var isBackingUp: Bool {
        if case .backingUp = viewModel.backupStatus { return true }
        return false
    }

    /// True while the row reads "Last backed up just now".
    static func isJustBackedUp(_ lastBackupAt: Date?, now: Date) -> Bool {
        guard let lastBackupAt else { return false }
        return now.timeIntervalSince(lastBackupAt) < 60
    }

    private func providerStatusIconColor(now: Date) -> Color {
        Self.providerStatusIconColor(viewModel.backupStatus, now: now, palette: appearance.palette)
    }

    /// The status glyph's colour: error while failed, the success colour at
    /// the save indicator's 80% while "just now", otherwise secondary ink.
    static func providerStatusIconColor(_ status: BackupStatus, now: Date, palette: AppAppearancePalette) -> Color {
        switch status {
        case .failed:
            return palette.error
        case .connected(let last) where isJustBackedUp(last, now: now):
            return palette.success.opacity(EditorViewConstants.TopBar.savedStatusOpacity)
        case .connected, .notConnected, .pending, .backingUp:
            return palette.secondaryInk
        }
    }

    private func providerStatusText(now: Date) -> String {
        switch viewModel.backupStatus {
        case .notConnected:
            return "Google Drive not connected"
        case .connected(let last):
            return "\(lastBackedUp(last, now: now)) · Google Drive"
        case .pending:
            return "Waiting to back up · Google Drive"
        case .backingUp:
            return "Backing up… · Google Drive"
        case .failed(let reason, _):
            return reason
        }
    }

    private func lastBackedUp(_ date: Date?, now: Date) -> String {
        guard let date else { return "Not backed up yet" }
        guard !Self.isJustBackedUp(date, now: now) else { return "Last backed up just now" }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return "Last backed up \(formatter.localizedString(for: date, relativeTo: now))"
    }

    private var providerStatusIcon: String {
        switch viewModel.backupStatus {
        case .notConnected: "externaldrive.badge.xmark"
        case .connected: "checkmark.circle"
        case .pending, .backingUp: "arrow.triangle.2.circlepath"
        case .failed: "exclamationmark.triangle.fill"
        }
    }

    #if canImport(UIKit)
    private static let iCloudSettingsURLString = UIApplication.openSettingsURLString
    #else
    private static let iCloudSettingsURLString = "x-apple.systempreferences:com.apple.preferences.AppleIDPrefPane"
    #endif

    @ViewBuilder
    private var cloudSyncStatusRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: RhymeAITokens.Spacing.xs) {
            Label(cloudSyncStatusText, systemImage: cloudSyncStatusIcon)
                .font(.caption)
                .foregroundStyle(appearance.palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("iCloudSyncStatus")
            if persistenceState.cloudSyncStatus == .noAccount,
               let settings = URL(string: Self.iCloudSettingsURLString) {
                Button("Open Settings") { openURL(settings) }
                    .font(.caption.weight(.semibold))
                    .accessibilityIdentifier("iCloudOpenSettings")
            }
        }
    }

    private var cloudSyncStatusText: String {
        switch persistenceState.cloudSyncStatus {
        case .checking: "iCloud sync: Checking…"
        case .on: "iCloud sync: On"
        case .noAccount: "iCloud sync: Off. Sign in to iCloud to sync songs."
        case .restricted: "iCloud sync: Off. iCloud is restricted on this device."
        case .localOnlyFallback: "iCloud sync: Off. The iCloud library could not be opened, so songs are saved on this device only."
        case .temporarilyUnavailable: "iCloud sync: Paused. iCloud is temporarily unavailable."
        }
    }

    private var cloudSyncStatusIcon: String {
        switch persistenceState.cloudSyncStatus {
        case .checking: "arrow.triangle.2.circlepath"
        case .on: "checkmark.icloud.fill"
        case .noAccount, .restricted, .localOnlyFallback, .temporarilyUnavailable: "icloud.slash"
        }
    }
}

/// "Recover an earlier backup": the backup versions Google Drive kept, newest
/// first. Choosing one only asks for confirmation; "Recover" then has Drive keep
/// that version permanently and adds its songs to this device as new songs.
struct EarlierBackupsSheet: View {
    @EnvironmentObject private var viewModel: EditorViewModel
    @Environment(\.appAppearanceStyle) private var appearance
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: RhymeAITokens.Spacing.sm) {
                    if viewModel.cloudBackupLastResultIsError, !viewModel.cloudBackupStatusText.isEmpty {
                        Label(viewModel.cloudBackupStatusText, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(appearance.palette.error)
                            .accessibilityIdentifier("earlierBackupsError")
                    }
                    if let revisions = viewModel.backupRevisions {
                        if revisions.isEmpty {
                            Text("Google Drive has no earlier versions of this backup.")
                                .font(.body)
                                .foregroundStyle(appearance.palette.secondaryInk)
                                .accessibilityIdentifier("earlierBackupsEmpty")
                        }
                        ForEach(revisions, id: \.key) { revision in
                            Button {
                                viewModel.recoveryToConfirm = revision
                            } label: {
                                Text(EditorViewModel.revisionLabel(revision))
                                    .font(.body)
                                    .foregroundStyle(appearance.palette.primaryInk)
                                    .frame(maxWidth: .infinity, minHeight: RhymeAITokens.Touch.minimum, alignment: .leading)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("earlierBackup")
                        }
                    } else {
                        ProgressView("Looking for earlier backups…")
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(RhymeAITokens.Spacing.lg)
            }
            .background(appearance.palette.canvas)
            .navigationTitle("Earlier Backups")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .task { await viewModel.loadBackupRevisions() }
        .alert(
            "Recover this backup?",
            isPresented: Binding(get: { viewModel.recoveryToConfirm != nil }, set: { if !$0 { viewModel.recoveryToConfirm = nil } }),
            presenting: viewModel.recoveryToConfirm
        ) { revision in
            Button("Cancel", role: .cancel) {}
            Button("Recover") {
                dismiss()
                Task { await viewModel.recoverBackupRevision(revision) }
            }
        } message: { revision in
            Text("Backup from \(EditorViewModel.revisionLabel(revision)). This asks Drive to keep that version permanently (nothing is deleted or rewritten), then adds its songs that aren't on this device as new songs.")
        }
    }
}

/// "Restore your songs?" — offered once Drive holds songs this device lacks.
struct FirstRunRestoreSheet: View {
    @EnvironmentObject private var viewModel: EditorViewModel
    @Environment(\.appAppearanceStyle) private var appearance
    let offer: FirstRunRestoreOffer

    var body: some View {
        VStack(alignment: .leading, spacing: RhymeAITokens.Spacing.lg) {
            Text("Restore your songs?")
                .font(.title2.weight(.semibold))
                .foregroundStyle(appearance.palette.primaryInk)
            Text("We found \(count(offer.songs, "song")) and \(count(offer.recordings, "recording")) in your Google Drive backup.")
                .font(.body)
                .foregroundStyle(appearance.palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("firstRunRestoreBody")
            VStack(spacing: RhymeAITokens.Spacing.sm) {
                Button {
                    Task { await viewModel.acceptFirstRunRestore() }
                } label: {
                    Text("Restore")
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
                .accessibilityIdentifier("firstRunRestore")
                Button {
                    viewModel.declineFirstRunRestore()
                } label: {
                    Text("Not now")
                        .frame(maxWidth: .infinity, minHeight: RhymeAITokens.Touch.minimum)
                }
                .accessibilityIdentifier("firstRunNotNow")
            }
        }
        .padding(RhymeAITokens.Spacing.lg)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(appearance.palette.canvas)
        .presentationDetents([.medium])
        .interactiveDismissDisabled()
    }

    private func count(_ value: Int, _ noun: String) -> String {
        "\(value) \(noun)\(value == 1 ? "" : "s")"
    }
}

struct SettingsSectionTitle: View {
    @Environment(\.appAppearanceStyle) private var appearance
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let title: String
    let systemImage: String

    init(_ title: String, systemImage: String) {
        self.title = title
        self.systemImage = systemImage
    }

    var body: some View {
        Group {
            // At accessibility sizes the icon gives its width to the title, so
            // a one-word heading such as APPEARANCE is not hyphenated.
            if dynamicTypeSize.isAccessibilitySize {
                Text(title)
            } else {
                Label(title, systemImage: systemImage)
                    .labelStyle(.titleAndIcon)
            }
        }
        .font(.footnote.weight(.semibold))
        .foregroundStyle(appearance.palette.secondaryInk)
        .textCase(.uppercase)
    }
}
