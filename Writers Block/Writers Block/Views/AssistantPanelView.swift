import SwiftUI

struct AssistantPanelView: View {
    @EnvironmentObject private var viewModel: EditorViewModel
    @EnvironmentObject private var downloads: GGUFDownloadManager
    @ObservedObject private var inferenceStatus = LocalInferenceStatus.shared
    @State private var readiness = LocalReadiness.current()
    @State private var showModelSetup = false
    @State private var activeHelp: FeatureHelp?
    @State private var rhymeOptionsExpanded = false
    @AppStorage("assistant.targetLineStressExpanded") private var stressDetailExpanded = false
    /// When the spinner burst into ink; cleared once the burst is over.
    @State private var burstStart: Date?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.appAppearanceStyle) private var appearance
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    var isInline: Bool = false
    /// Height the host keeps clear below the panel: the home-indicator inset,
    /// or the keyboard while it is up. The compact sheet ignores the safe
    /// area, so its host has to pass this in; the inline column leaves it 0.
    var bottomInset: CGFloat = 0
    /// Optional sheet grabber pinned above the Assistant title inside the
    /// frosted header so scrolled content blurs beneath both.
    var topHandle: AnyView? = nil
    var onDismiss: (() -> Void)?
    var onOpenSettings: (() -> Void)?

    var body: some View {
        let rhymeContext = viewModel.rhymeContext

        Group {
            if isInline {
                inlineContent(rhymeContext: rhymeContext)
            } else {
                sheetContent(rhymeContext: rhymeContext)
            }
        }
        .foregroundStyle(appearance.palette.primaryInk)
        .onAppear {
            viewModel.positionSeededProsodyCursorForUITests()
        }
        .task {
            while !Task.isCancelled {
                readiness = LocalReadiness.current()
                try? await Task.sleep(for: .seconds(2))
            }
        }
        .sheet(isPresented: $showModelSetup) {
            SettingsView()
        }
        .sheet(item: $activeHelp) { help in
            FeatureHelpSheet(help: help)
        }
    }

    private var suggestionDisabled: Bool {
        !viewModel.isLoading && (viewModel.lyrics.isEmpty || (viewModel.selectedProvider == .local && !readiness.canGenerate))
    }

    private var localStatusTitle: String {
        if inferenceStatus.loadingCount > 0 { return "Loading model" }
        if viewModel.isLoading { return "Writing locally" }
        if showsSuggestionsError { return "Try again" }
        if downloads.activeDownloadID != nil && !readiness.canGenerate { return "Downloading model" }
        return readiness.title
    }

    private func sheetContent(rhymeContext: RhymeContext) -> some View {
        panelScrollView(rhymeContext: rhymeContext) {
            VStack(spacing: 0) {
                if let topHandle {
                    topHandle
                }
                // A plain title row rather than a navigation bar: the bar added a
                // second band of top chrome under the drag handle.
                HStack {
                    Text("Assistant")
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()

                    if let onDismiss {
                        closeButton(label: "Close Assistant", identifier: "closeAssistantButton", action: onDismiss)
                    }
                }
                .padding(.leading, RhymeAITokens.Rhythm.section)
                .padding(.trailing, RhymeAITokens.Rhythm.tight)
                .frame(minHeight: RhymeAITokens.Touch.minimum)
            }
            .frostedBarSurface()
        }
        .background {
            AppWritingBackground()
        }
    }

    private func inlineContent(rhymeContext: RhymeContext) -> some View {
        panelScrollView(rhymeContext: rhymeContext) {
            HStack {
                // The icon gives way at accessibility sizes so the word
                // "Assistant" keeps one line in the 380pt column.
                Group {
                    if dynamicTypeSize.isAccessibilitySize {
                        Text("Assistant")
                    } else {
                        Label("Assistant", systemImage: "pencil")
                    }
                }
                .font(.headline)
                Spacer()

                if let onDismiss {
                    closeButton(label: "Hide Assistant", identifier: "hideInlineAssistantButton", action: onDismiss)
                }
            }
            // Same 44pt controls and 8pt vertical padding as the editor top
            // bar, so the two bottom dividers meet as one line.
            .frame(minHeight: RhymeAITokens.Touch.minimum)
            .padding(.vertical, RhymeAITokens.Spacing.xs)
            .padding(.leading, RhymeAITokens.Rhythm.section)
            .padding(.trailing, RhymeAITokens.Rhythm.tight)
            // Frosted over scrolled controls, flat against the column divider.
            .frostedBarSurface()
        }
        .background {
            AppWritingBackground()
        }
    }

    private func closeButton(label: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(appearance.palette.secondaryInk)
                .frame(width: RhymeAITokens.Touch.minimum, height: RhymeAITokens.Touch.minimum)
        }
        .buttonStyle(.rhymePress)
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }

    private func panelScrollView<TopHeader: View>(
        rhymeContext: RhymeContext,
        @ViewBuilder topHeader: () -> TopHeader
    ) -> some View {
        let headerView = topHeader()
        return ScrollViewReader { scroll in
            // The primary action stays reachable below the scrolling controls.
            // The scroll view ends at the bar rather than running under it, so
            // the last content is never hidden and nothing sits behind the
            // button where a tap or VoiceOver focus could land on it.
            VStack(spacing: 0) {
                ScrollView {
                    panelControls(rhymeContext: rhymeContext)
                        .padding(RhymeAITokens.Rhythm.section)
                        .liquidGlassGroup(spacing: RhymeAITokens.Spacing.md)
                }
                .safeAreaInset(edge: .top, spacing: 0) {
                    headerView
                }
                .accessibilityIdentifier("assistantScrollView")

                suggestBar
            }
            // Results arrive below the controls, which can be off-screen now
            // that the button no longer sits directly above them.
            .onChange(of: viewModel.suggestions.isEmpty) { _, isEmpty in
                if !isEmpty { revealResults(scroll) }
            }
            #if os(macOS)
            .onChange(of: viewModel.errorMessage) { _, error in
                if error != nil { revealResults(scroll) }
            }
            #else
            // Only a failed request scrolls; other editor errors share
            // errorMessage and must not move the panel off its top.
            .onChange(of: viewModel.suggestionsFailed) { _, failed in
                if failed { revealResults(scroll) }
            }
            #endif
        }
    }

    /// iOS offers "Try again" only after a suggestions request failed; the Mac
    /// keeps its rule of any error.
    private var showsSuggestionsError: Bool {
        #if os(macOS)
        viewModel.errorMessage != nil
        #else
        viewModel.suggestionsFailed
        #endif
    }

    private func revealResults(_ scroll: ScrollViewProxy) {
        withRhymeAnimation(RhymeAITokens.Motion.state, reduceMotion: reduceMotion) {
            scroll.scrollTo(Self.resultsAnchor, anchor: .top)
        }
    }

    private static let resultsAnchor = "assistantResults"
    private static let writingAnnouncement = "Writing suggestions"

    /// The Suggestions section is on screen while any slot is: a line that
    /// arrived, or a ghost still waiting for one.
    private var showsSuggestions: Bool {
        SuggestionInkLineMotion.slotCount(arrived: viewModel.suggestions.count, isLoading: viewModel.isLoading) > 0
    }

    // MARK: - Suggest Button — turns into Stop while streaming
    private var suggestBar: some View {
        Button {
            if viewModel.isLoading {
                viewModel.cancelSuggestions()
            } else {
                viewModel.getSuggestions()
            }
        } label: {
            let isDisabled = suggestionDisabled
            // Stop and Suggest Next Line cross-fade in place on the state
            // tier; under Reduce Motion the swap is instant.
            ZStack {
                if viewModel.isLoading {
                    HStack {
                        ProgressView()
                            .tint(appearance.palette.onAction)
                        Text("Stop")
                    }
                    .transition(.opacity)
                } else {
                    HStack {
                        Image(systemName: "sparkles")
                        Text("Suggest Next Line")
                    }
                    .transition(.opacity)
                }

                if let burstStart {
                    // A hidden copy of the Stop label puts the burst at the
                    // spinner's centre; the dots may fly past the button.
                    HStack {
                        ProgressView()
                            .hidden()
                            .overlay { InkBurstView(start: burstStart, ink: appearance.palette.primaryInk) }
                        Text("Stop").hidden()
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .task(id: burstStart) {
                        try? await Task.sleep(for: .seconds(InkBurstMotion.duration))
                        self.burstStart = nil
                    }
                }
            }
            .rhymeAnimation(RhymeAITokens.Motion.state, value: viewModel.isLoading)
            .font(.body.weight(.semibold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, RhymeAITokens.Rhythm.tight)
            .frame(minHeight: RhymeAITokens.Rhythm.primary)
            #if os(macOS)
            .foregroundStyle(appearance.palette.onAction)
            .appearanceActionSurface(cornerRadius: RhymeAITokens.Radius.md)
            .opacity(isDisabled ? 0.45 : 1)
            #else
            .appearanceActionSurface(cornerRadius: RhymeAITokens.Radius.md, isEnabled: !isDisabled)
            #endif
        }
        .disabled(suggestionDisabled)
        // One name even mid cross-fade, when both labels are on screen.
        .accessibilityLabel(viewModel.isLoading ? "Stop" : "Suggest Next Line")
        .buttonStyle(.rhymePress)
        .padding(.horizontal, RhymeAITokens.Rhythm.section)
        .padding(.top, RhymeAITokens.Rhythm.tight)
        .padding(.bottom, RhymeAITokens.Rhythm.tight + bottomInset)
        .background(appearance.palette.canvas)
        .overlay(Divider(), alignment: .top)
        .rhymeAnimation(RhymeAITokens.Motion.state, value: bottomInset)
    }

    private func panelControls(rhymeContext: RhymeContext) -> some View {
        VStack(alignment: .leading, spacing: RhymeAITokens.Rhythm.section) {
            // MARK: - Context & Theme
            VStack(alignment: .leading, spacing: RhymeAITokens.Rhythm.related) {
                featureHelpLabel("Context & Theme", help: .contextTheme)

                TextField("What is this song about?", text: $viewModel.theme, axis: .vertical)
                    .lineLimit(3...6)
                    .textFieldStyle(.plain)
                    .padding(RhymeAITokens.Rhythm.related)
                    .liquidGlassSurface(
                        cornerRadius: RhymeAITokens.Radius.md,
                        interactive: true
                    )
            }

            Divider()

            // MARK: - Target Line
            VStack(alignment: .leading, spacing: RhymeAITokens.Rhythm.related) {
                labelRowLayout {
                    featureHelpLabel("Target Line", help: .targetLine)

                    if !stacksLabelRows { Spacer() }

                    if let targetLine = rhymeContext.targetLine {
                        let syllables = SyllableCounter.countText(targetLine)
                        Text(syllableCountBadgeText(syllables))
                            .font(.caption.monospaced())
                            .foregroundStyle(appearance.palette.secondaryInk)
                            .padding(.horizontal, RhymeAITokens.Rhythm.tight)
                            .padding(.vertical, RhymeAITokens.Rhythm.tight)
                            .liquidGlassSurface(cornerRadius: RhymeAITokens.Radius.xs, fallbackOpacity: 0.08)
                            .accessibilityLabel(syllableCountAccessibilityLabel(syllables))
                    }
                }

                Group {
                    if let targetLine = rhymeContext.targetLine {
                        VStack(alignment: .leading, spacing: RhymeAITokens.Rhythm.related) {
                            Text(viewModel.isHighlightEnabled
                                ? AttributedString("\"")
                                    + RhymeMatchText.attributed(
                                        targetLine,
                                        highlight: Color(hex: appearance.analysisRhymeHexValues[4]),
                                        font: .system(.body, design: .serif).italic()
                                    )
                                    + AttributedString("\"")
                                : AttributedString("\"\(targetLine)\""))
                                .font(.system(.body, design: .serif))
                                .italic()
                                .foregroundStyle(appearance.palette.primaryInk)

                            if viewModel.isStressPreviewEnabled {
                                stressDisclosure(for: targetLine)
                            }
                        }
                    } else {
                        Text("New rhyme sound: no earlier line to match")
                            .font(.caption)
                            .foregroundStyle(appearance.palette.secondaryInk)
                            .italic()
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(RhymeAITokens.Rhythm.standard)
                .liquidGlassSurface(cornerRadius: RhymeAITokens.Radius.sm)
            }

            // MARK: - Rhyme Options
            // Scheme, density, and complexity live behind one disclosure so the
            // panel leads with the writing flow; the header summary keeps the
            // current tuning visible while collapsed.
            VStack(alignment: .leading, spacing: RhymeAITokens.Rhythm.standard) {
                Button {
                    // Opening settles from the header on the 420ms spring;
                    // closing is a crisp 160ms dismissal.
                    withRhymeAnimation(
                        rhymeOptionsExpanded ? RhymeAITokens.Motion.dismiss : RhymeAITokens.Motion.settle,
                        reduceMotion: reduceMotion
                    ) {
                        rhymeOptionsExpanded.toggle()
                    }
                } label: {
                    HStack(spacing: RhymeAITokens.Rhythm.related) {
                        let title = Text("Rhyme Options")
                            .font(Self.sectionHeadingFont)
                            .foregroundStyle(appearance.palette.secondaryInk)
                        // Non-breaking spaces keep each middot with the word
                        // before it, so a wrapped summary never starts with one.
                        let summary = Text("\(viewModel.rhymeScheme.label)\u{00a0}\u{00b7} \(viewModel.rhymeType.shortName)\u{00a0}\u{00b7} \(viewModel.rhymeComplexity.label)")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(appearance.palette.action)
                        // One row when title and summary both fit whole;
                        // otherwise the summary stacks under the title.
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: RhymeAITokens.Rhythm.related) {
                                title
                                Spacer(minLength: 0)
                                summary
                            }
                            VStack(alignment: .leading, spacing: RhymeAITokens.Rhythm.tight) {
                                title
                                summary
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        Image(systemName: "chevron.down")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(appearance.palette.secondaryInk)
                            .rotationEffect(.degrees(rhymeOptionsExpanded ? 180 : 0))
                    }
                    .frame(minHeight: RhymeAITokens.Touch.minimum)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.rhymePress)
                .accessibilityLabel(rhymeOptionsExpanded ? "Collapse rhyme options" : "Expand rhyme options")

                if rhymeOptionsExpanded {
                VStack(alignment: .leading, spacing: RhymeAITokens.Rhythm.standard) {
                // MARK: - Rhyme Scheme
                VStack(alignment: .leading, spacing: RhymeAITokens.Rhythm.related) {
                    labelRowLayout {
                        featureHelpLabel("Rhyme Scheme", help: .rhymeScheme)

                        if !stacksLabelRows { Spacer() }

                        Picker("Scheme", selection: $viewModel.rhymeScheme) {
                            ForEach(RhymeScheme.allCases, id: \.self) { scheme in
                                Text(scheme.label).tag(scheme)
                            }
                        }
                        .pickerStyle(.menu)
                        .tint(appearance.palette.action)
                    }

                    if viewModel.rhymeScheme == .custom {
                        TextField("e.g. AABBCC", text: $viewModel.customRhymeScheme)
                            .textFieldStyle(.plain)
                            .textInputAutocapitalization(.characters)
                            .padding(RhymeAITokens.Rhythm.related)
                            .frame(minHeight: RhymeAITokens.Touch.minimum)
                            .liquidGlassSurface(
                                cornerRadius: RhymeAITokens.Radius.md,
                                interactive: true
                            )
                            .onChange(of: viewModel.customRhymeScheme) { _, newValue in
                                viewModel.customRhymeScheme = newValue.uppercased().filter { $0.isLetter }
                            }
                    }

                }

                // MARK: - Rhyme Density
                VStack(alignment: .leading, spacing: RhymeAITokens.Rhythm.related) {
                    featureHelpLabel("Rhyme Density", help: .rhymeDensity)

                    RhymeSegmentedControl(
                        options: RhymeType.allCases,
                        selection: $viewModel.rhymeType,
                        accessibilityIdentifier: "rhymeDensityPicker",
                        label: "Rhyme Density",
                        title: \.shortName
                    )
                }

                // MARK: - Complexity
                VStack(alignment: .leading, spacing: RhymeAITokens.Rhythm.related) {
                    labelRowLayout {
                        featureHelpLabel("Complexity", help: .complexity)
                        if !stacksLabelRows { Spacer() }
                        Text(viewModel.rhymeComplexity.label)
                            .font(.caption)
                            .foregroundStyle(appearance.palette.action)
                    }

                    Slider(
                        value: Binding(
                            get: { Double(viewModel.rhymeComplexity.rawValue) },
                            set: { viewModel.rhymeComplexity = RhymeComplexity(rawValue: Int($0)) ?? .moderate }
                        ),
                        in: 0...2,
                        step: 1
                    )
                    .tint(appearance.palette.action)

                    Text(viewModel.rhymeComplexity.description)
                        .font(.caption)
                        .foregroundStyle(appearance.palette.secondaryInk)
                }
                }
                // Drops 13pt out of the header as it fades in; leaves by fading.
                .transition(reduceMotion ? .opacity : .asymmetric(
                    insertion: .opacity.combined(with: .offset(y: -RhymeAITokens.Rhythm.related)),
                    removal: .opacity
                ))
                }

                // Visual stanza display stays visible: it is feedback on the
                // lyrics, not a tuning control.
                if !viewModel.lyrics.isEmpty {
                    RhymeSchemeDisplayView(
                        rhymeContext: rhymeContext,
                        activeScheme: viewModel.activeRhymeScheme
                    )
                }
            }

            // Beat Grid tempo controls remain in the panel (not Settings) so the
            // user can adjust tempo while editing without leaving the assistant.
            // Visible only when Beat Grid is enabled (controlled in Settings).
            if viewModel.isBeatGridEnabled {
                VStack(alignment: .leading, spacing: RhymeAITokens.Rhythm.related) {
                    featureHelpLabel("Beat Grid", help: .beatGrid)
                        .accessibilityAddTraits(.isHeader)

                    BeatGridTempoControl(bpm: $viewModel.beatGridBpm)

                    if !viewModel.lyrics.isEmpty {
                        BeatGridPreviewView(lyrics: viewModel.lyrics, bpm: viewModel.beatGridBpm)
                    }
                }
            }

            if viewModel.selectedProvider == .local {
                VStack(alignment: .leading, spacing: RhymeAITokens.Rhythm.related) {
                    // Settings' on-device glyph: an iPhone on iOS, the desktop on the Mac.
                    Label(localStatusTitle, systemImage: SettingsLocalModelSection.onDeviceGlyph)
                        .font(Self.sectionHeadingFont)
                        .foregroundStyle(appearance.palette.secondaryInk)
                    Text(readiness.detail).font(.caption).foregroundStyle(appearance.palette.secondaryInk)
                    // A secondary action surface: as plain text in the ink-coloured
                    // tint it read as a caption.
                    Button {
                        #if os(macOS)
                        // The Mac shows Settings in its own window, on the tab for the model.
                        UserDefaults.standard.set("ai", forKey: "macSettingsTab")
                        viewModel.showSettingsSheet = true
                        #else
                        showModelSetup = true
                        #endif
                    } label: {
                        secondaryActionLabel("Local model setup", ink: appearance.palette.primaryInk)
                    }
                    .secondaryActionButtonStyle(tint: appearance.palette.action)
                }
                .accessibilityIdentifier("localAIReadiness")
            }

            // MARK: - Results
            VStack(alignment: .leading, spacing: RhymeAITokens.Rhythm.standard) {
            // MARK: - Error
            if let error = viewModel.errorMessage {
                let recoveryAction = AIErrorRecoveryAction(errorMessage: error)
                VStack(alignment: .leading, spacing: RhymeAITokens.Rhythm.related) {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(appearance.palette.error)

                    Button {
                        switch recoveryAction {
                        case .openSettings:
                            #if os(macOS)
                            // An API key or cloud provider: the Settings window opens on its tab.
                            UserDefaults.standard.set("ai", forKey: "macSettingsTab")
                            #endif
                            if let onOpenSettings {
                                onOpenSettings()
                            } else {
                                viewModel.showSettingsSheet = true
                            }
                        case .setUpModel:
                            #if os(macOS)
                            // As "Local model setup": the Mac's Settings tabs have no Done in a
                            // sheet, so the Settings window opens on the tab for the model.
                            UserDefaults.standard.set("ai", forKey: "macSettingsTab")
                            viewModel.showSettingsSheet = true
                            #else
                            showModelSetup = true
                            #endif
                        case .retry:
                            viewModel.getSuggestions()
                        }
                    } label: {
                        secondaryActionLabel(
                            recoveryAction == .openSettings ? "Open Settings" : recoveryAction == .setUpModel ? "Set up model" : "Retry",
                            ink: recoveryAction == .retry ? appearance.palette.error : appearance.palette.primaryInk
                        )
                    }
                    .secondaryActionButtonStyle(tint: recoveryAction == .retry ? appearance.palette.error : appearance.palette.action)
                }
                .padding(RhymeAITokens.Rhythm.standard)
                .frame(maxWidth: .infinity, alignment: .leading)
                .liquidGlassSurface(
                    cornerRadius: RhymeAITokens.Radius.sm,
                    tint: appearance.palette.error,
                    fallbackOpacity: 0.08
                )
            }

            // MARK: - Suggestions
            // One ghost card opens in the first slot when a request starts.
            // Each arriving line takes the ghost's slot in place, cross-fading
            // out of it, while the next ghost opens below; the ghost still
            // waiting when writing stops leaves on the dismiss tier.
            let arrived = viewModel.suggestions.count
            let placeholderCount = SuggestionInkLineMotion.placeholderCount(
                arrived: arrived,
                isLoading: viewModel.isLoading
            )
            if showsSuggestions {
                VStack(alignment: .leading, spacing: RhymeAITokens.Rhythm.standard) {
                    VStack(alignment: .leading, spacing: RhymeAITokens.Rhythm.related) {
                        HStack(alignment: .firstTextBaseline, spacing: RhymeAITokens.Rhythm.related) {
                            Text("Suggestions")
                                .font(Self.sectionHeadingFont)
                                .foregroundStyle(appearance.palette.secondaryInk)
                                .accessibilityAddTraits(.isHeader)

                            if viewModel.isLoading {
                                Text("Writing…")
                                    .font(.caption)
                                    .foregroundStyle(appearance.palette.secondaryInk)
                                    .accessibilityLabel(Self.writingAnnouncement)
                                    .accessibilityIdentifier("suggestionsWriting")
                                    .transition(.opacity)
                            }
                        }

                        Text("AI-generated · review before use")
                            .font(.caption.italic())
                            .foregroundStyle(appearance.palette.secondaryInk)
                    }

                    ForEach(viewModel.suggestions) { suggestion in
                        SuggestionCardView(
                            suggestion: suggestion.text,
                            rhymeTier: suggestion.tier,
                            isHookRepeat: suggestion.isHookRepeat,
                            highlightRhyme: viewModel.isHighlightEnabled,
                            showProsody: viewModel.isStressPreviewEnabled,
                            onUse: {
                                viewModel.insertSuggestion(suggestion.text)
                                if !isInline { viewModel.showAssistantSheet = false }
                            },
                            onKeep: { viewModel.keepAlternate(suggestion.text) },
                            isKept: viewModel.companion.alternates.contains(where: { $0.text == suggestion.text.trimmingCharacters(in: .whitespacesAndNewlines) })
                        )
                        // A landing line cross-fades in place, on the state tier below.
                        .transition(.opacity)
                    }

                    // Identified by slot, so the filled slot's ghost fades out
                    // as its line fades in and the next slot's ghost fades in.
                    ForEach(arrived..<(arrived + placeholderCount), id: \.self) { slot in
                        SuggestionPlaceholderCardView(
                            slot: slot,
                            showProsody: viewModel.isStressPreviewEnabled
                        )
                        .transition(.opacity)
                    }
                }
                .rhymeAnimation(RhymeAITokens.Motion.state, value: arrived)
                // Writing starts on the state tier; when it stops, the ghost
                // still waiting leaves on the dismiss tier.
                .rhymeAnimation(viewModel.isLoading ? RhymeAITokens.Motion.state : RhymeAITokens.Motion.dismiss, value: viewModel.isLoading)
                .transition(.opacity)
            }
            }
            .id(Self.resultsAnchor)
            // The section opens on the state tier and, when a request ends
            // with no lines, fades away on the dismiss tier.
            .rhymeAnimation(viewModel.isLoading ? RhymeAITokens.Motion.state : RhymeAITokens.Motion.dismiss, value: showsSuggestions)
            // Only a stream that ends on its own with lines bursts the spinner
            // into ink; Stop, any other cancel, errors and empty answers do not.
            .onChange(of: viewModel.completedSuggestionsRequestID) { _, completed in
                if completed != nil, !reduceMotion { burstStart = .now }
            }
            .onChange(of: viewModel.isLoading) { _, isLoading in
                guard isLoading else { return }
                // A caption inserted into the hierarchy is not read on its own,
                // so tell VoiceOver that writing has started, as the Word
                // Inspector does for its results.
                AccessibilityNotification.Announcement(Self.writingAnnouncement).post()
            }
        }
    }

    /// Stress pattern and IPA are reference detail: collapsed until asked
    /// for, and the choice is remembered.
    @ViewBuilder
    private func stressDisclosure(for targetLine: String) -> some View {
        Button {
            withRhymeAnimation(RhymeAITokens.Motion.settle, reduceMotion: reduceMotion) {
                stressDetailExpanded.toggle()
            }
        } label: {
            HStack(spacing: RhymeAITokens.Rhythm.tight) {
                Text(stressDetailExpanded ? "Hide stress pattern" : "Show stress pattern")
                Image(systemName: "chevron.down")
                    .rotationEffect(.degrees(stressDetailExpanded ? 180 : 0))
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(appearance.palette.secondaryInk)
            .frame(minHeight: RhymeAITokens.Touch.minimum)
        }
        .buttonStyle(.rhymePress)
        .accessibilityIdentifier("targetLineStressDisclosure")

        if stressDetailExpanded {
            AssistantProsodyPreviewView(text: targetLine)
                .transition(.opacity)
        }
    }

    /// The one heading style for every assistant section: no decorative icon,
    /// secondary ink, so the controls below carry the weight.
    static let sectionHeadingFont: Font = .subheadline.weight(.medium)

    /// iOS draws secondary actions as an outlined capsule on the panel's
    /// surfaces; the Mac keeps its system bordered button.
    @ViewBuilder
    private func secondaryActionLabel(_ title: String, ink: Color) -> some View {
        #if os(iOS)
        Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(ink)
            .padding(.horizontal, RhymeAITokens.Rhythm.standard)
            .frame(minHeight: RhymeAITokens.Touch.minimum)
            .liquidGlassSurface(cornerRadius: RhymeAITokens.Radius.pill, interactive: true)
        #else
        Text(title)
            .frame(minHeight: RhymeAITokens.Touch.minimum)
        #endif
    }

    private func featureHelpLabel(
        _ text: String,
        help: FeatureHelp,
        font: Font = AssistantPanelView.sectionHeadingFont,
        color: Color? = nil
    ) -> some View {
        HStack(spacing: RhymeAITokens.Rhythm.tight) {
            Text(text)
                .font(font)
                .foregroundStyle(color ?? appearance.palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
            helpButton(help)
        }
    }

    /// At accessibility sizes a label and its control share no row: the
    /// control moves under the label (and its help button), so the label
    /// keeps the full width and wraps only between words.
    private var stacksLabelRows: Bool {
        dynamicTypeSize.isAccessibilitySize
    }

    private var labelRowLayout: AnyLayout {
        stacksLabelRows
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: RhymeAITokens.Rhythm.tight))
            : AnyLayout(HStackLayout())
    }

    private func toggleHelpRow(
        _ text: String,
        help: FeatureHelp,
        isOn: Binding<Bool>
    ) -> some View {
        HStack {
            featureHelpLabel(text, help: help, font: .subheadline)
            Spacer()
            Toggle("", isOn: isOn)
                .labelsHidden()
                .tint(appearance.palette.toggleTint)
                .accessibilityLabel(text)
        }
    }

    private func helpButton(_ help: FeatureHelp) -> some View {
        Button {
            activeHelp = help
        } label: {
            ZStack {
                Image(systemName: "questionmark.circle")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(appearance.palette.secondaryInk)
            }
            .frame(width: RhymeAITokens.Touch.minimum, height: RhymeAITokens.Touch.minimum, alignment: .center)
        }
        .buttonStyle(.rhymePress)
        .contentShape(Rectangle())
        .accessibilityLabel("\(help.title) help")
    }
}

/// The ink burst when writing ends: fourteen dots fly from the Stop spinner's
/// centre on an ease-out cubic, dropping as they go and never passing the
/// reach, keeping their size until the last 30% fades and shrinks them to
/// 40%, around a blot that collapses on the same curve. Offsets are in units
/// of `reach`.
enum InkBurstMotion {
    struct Dot: Equatable {
        var offset: CGPoint
        var radius: CGFloat
        var alpha: Double
    }

    static let duration: TimeInterval = 0.48
    static let dotCount = 14
    static let reach: CGFloat = 44
    static let dotRadius: CGFloat = 2.2
    static let blotRadius: CGFloat = 6
    static let drop: CGFloat = 0.18

    /// The fourteen dots, then the blot while it has any size; nothing once the burst is over.
    static func dots(elapsed: TimeInterval) -> [Dot] {
        let p = elapsed / duration
        guard p >= 0, p < 1 else { return [] }
        let eased = 1 - pow(1 - p, 3)
        let alpha = p < 0.7 ? 1 : 1 - (p - 0.7) / 0.3
        var dots = (0..<dotCount).map { i -> Dot in
            let angle = Double(i) * 2 * .pi / Double(dotCount) + Double((i * 7) % 14) / 14 * 0.35
            let distance = eased * (0.72 + 0.28 * Double((i * 5) % 3) / 2)
            var x = cos(angle) * distance
            var y = sin(angle) * distance + Double(drop) * p * p
            let length = (x * x + y * y).squareRoot()
            if length > 1 { x /= length; y /= length }
            return Dot(offset: CGPoint(x: x, y: y), radius: dotRadius * CGFloat(0.4 + 0.6 * alpha), alpha: alpha)
        }
        let blot = blotRadius * CGFloat(1 - eased)
        if blot > 0 { dots.append(Dot(offset: .zero, radius: blot, alpha: 1 - p)) }
        return dots
    }
}

/// Draws `InkBurstMotion` around its own centre, in a square wide enough for the reach.
private struct InkBurstView: View {
    let start: Date
    let ink: Color

    var body: some View {
        let side = 2 * (InkBurstMotion.reach + InkBurstMotion.blotRadius)
        TimelineView(.animation) { context in
            Canvas { canvas, size in
                let centre = CGPoint(x: size.width / 2, y: size.height / 2)
                for dot in InkBurstMotion.dots(elapsed: context.date.timeIntervalSince(start)) {
                    let at = CGPoint(x: centre.x + dot.offset.x * InkBurstMotion.reach, y: centre.y + dot.offset.y * InkBurstMotion.reach)
                    let circle = CGRect(x: at.x - dot.radius, y: at.y - dot.radius, width: 2 * dot.radius, height: 2 * dot.radius)
                    canvas.fill(Path(ellipseIn: circle), with: .color(ink.opacity(dot.alpha)))
                }
            }
        }
        .frame(width: side, height: side)
    }
}

#Preview {
    AssistantPanelView()
        .environmentObject(EditorViewModel())
}

private extension View {
    @ViewBuilder
    func secondaryActionButtonStyle(tint: Color) -> some View {
        #if os(iOS)
        buttonStyle(.rhymePress)
        #else
        buttonStyle(.bordered).tint(tint)
        #endif
    }
}
