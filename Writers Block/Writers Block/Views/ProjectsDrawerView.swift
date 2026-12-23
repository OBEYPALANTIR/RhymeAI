import SwiftUI
import SwiftData
import UniformTypeIdentifiers

// The iPhone and iPad Song Library; the Mac window has its own sidebar.
#if !os(macOS)
private let projectDrawerDismissDuration: TimeInterval = RhymeAITokens.Motion.feedbackDuration

enum ProjectsDrawerPresentation {
    case startScreen
    case overlay
    case persistentSidebar
    case transientSidebar

    var isSidebar: Bool {
        self == .persistentSidebar || self == .transientSidebar
    }

    var dismissesAfterNavigation: Bool {
        self == .overlay || self == .transientSidebar
    }
}

struct ProjectsDrawerView: View {
    @Binding var isPresented: Bool
    let presentation: ProjectsDrawerPresentation
    let onOpenTrash: (() -> Void)?
    @EnvironmentObject private var viewModel: EditorViewModel
    @Query(sort: \SongProject.updatedAt, order: .reverse) private var projects: [SongProject]
    @State private var searchText = ""
    @State private var libraryControlsHeight: CGFloat = 0
    @State private var fileImporterPresented = false
    @State private var drawerError: String?
    @State private var drawerVisible = false
    @State private var isClosing = false
    @State private var undoToast: UndoToast?
    @State private var trashBinPresented = false
    @State private var selecting = false
    @State private var selection: Set<String> = []
    @State private var filter: String?
    @State private var sheet: LibrarySheet?
    @State private var menuOpen = false
    @State private var drag: LibraryDrag?
    @State private var tossing: [String: Int] = [:]
    @State private var visibleCards: Set<String> = []
    @State private var crumpled = false
    @State private var gulp = false
    @FocusState private var searching: Bool
    @State private var activeTab: DrawerTab = .songs
    // Recordings folders refresh when the Recordings tab is shown and after delete/rename.
    @State private var recordingFolders: [RecordingFolder] = []
    @State private var reloadGeneration = 0
    @State private var expandedFolders: Set<String> = []
    @State private var isSelectingRecordings = false
    @State private var selectedRecordingIDs: Set<String> = []
    @State private var pendingBulkDelete = false
    // Rename alert state — non-nil means the alert is showing.
    @State private var renamingItem: RecordingItem?
    @State private var renameText: String = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.appAppearanceStyle) private var appearance

    init(
        isPresented: Binding<Bool>,
        presentation: ProjectsDrawerPresentation = .overlay,
        onOpenTrash: (() -> Void)? = nil
    ) {
        _isPresented = isPresented
        self.presentation = presentation
        self.onOpenTrash = onOpenTrash
    }

    private enum DrawerTab: String, CaseIterable {
        case songs = "Songs"
        case recordings = "Recordings"
    }

    // Flat memo URL plus resolved project title, used inside a grouped folder.
    nonisolated private struct RecordingItem: Identifiable, Sendable {
        let id: String          // memo URL absoluteString
        let url: URL
        let projectId: String
        let projectTitle: String // "Deleted song" when projectId not in SwiftData
        /// The recording's name (A36: metadata; the file is `<id>.<ext>`).
        let displayName: String
        let date: Date
    }

    private struct UndoToast: Identifiable {
        let id = UUID()
        let message: String
        /// A leading glyph in the success colour at the save indicator's 80%, e.g. the Restore tick.
        var systemImage: String? = nil
        var actionLabel = "Undo"
        let action: (() -> Void)?
    }

    nonisolated private struct RecordingFolder: Identifiable, Sendable {
        let id: String          // projectId
        let title: String
        let items: [RecordingItem]
    }

    private func showUndoToast(_ message: String, systemImage: String? = nil, actionLabel: String = "Undo", undo: (() -> Void)?) {
        withRhymeAnimation(RhymeAITokens.Motion.state, reduceMotion: reduceMotion) {
            undoToast = UndoToast(message: message, systemImage: systemImage, actionLabel: actionLabel, action: undo)
        }
    }

    private func trashRecordingWithUndo(_ item: RecordingItem) {
        guard let trashed = viewModel.voiceMemoService.trashMemo(at: item.url, projectId: item.projectId) else {
            reloadRecordings()
            return
        }
        reloadRecordings()
        showUndoToast("Recording moved to Trash") {
            viewModel.voiceMemoService.restoreTrashedMemo(trashed)
            reloadRecordings()
        }
    }

    private func undoToastView(_ toast: UndoToast) -> some View {
        let stacked = dynamicTypeSize.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout()) : AnyLayout(HStackLayout())
        return layout {
            if let systemImage = toast.systemImage {
                Image(systemName: systemImage)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(appearance.palette.success.opacity(EditorViewConstants.TopBar.savedStatusOpacity))
                    .accessibilityHidden(true)
            }
            Text(toast.message)
                .font(.subheadline)
                .foregroundStyle(appearance.palette.primaryInk)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 4 : 2)
            if !stacked { Spacer(minLength: RhymeAITokens.Spacing.sm) }
            if let action = toast.action {
                Button {
                    withRhymeAnimation(RhymeAITokens.Motion.dismiss, reduceMotion: reduceMotion) {
                        action()
                        undoToast = nil
                    }
                } label: {
                    Text(toast.actionLabel)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(appearance.palette.action)
                        .frame(minWidth: RhymeAITokens.Touch.minimum, minHeight: RhymeAITokens.Touch.minimum)
                }
                .buttonStyle(.rhymePress)
            }
        }
        .padding(.horizontal, RhymeAITokens.Spacing.lg)
        .padding(.vertical, RhymeAITokens.Spacing.sm)
        .frame(minHeight: RhymeAITokens.Touch.minimum)
        // A toast, not a banner: on iPad it otherwise spans the whole screen.
        .frame(maxWidth: RhymeAITokens.Layout.assistantReadableWidth)
        .liquidGlassSurface(cornerRadius: RhymeAITokens.Radius.lg)
        .toastShadow()
        // Auto-dismiss after 4s; a new toast restarts the clock via its id.
        .task(id: toast.id) {
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard undoToast?.id == toast.id else { return }
            withRhymeAnimation(RhymeAITokens.Motion.dismiss, reduceMotion: reduceMotion) {
                undoToast = nil
            }
        }
    }

    private var filteredProjects: [SongProject] {
        SongProject.matching(projects, searchText: searchText, tag: selecting ? nil : filter)
    }

    private var filteredRecordingFolders: [RecordingFolder] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return recordingFolders }

        return recordingFolders.compactMap { folder in
            if folder.title.localizedCaseInsensitiveContains(query) {
                return folder
            }

            let matchingItems = folder.items.filter { item in
                displayLabel(item).localizedCaseInsensitiveContains(query)
            }

            return matchingItems.isEmpty
                ? nil
                : RecordingFolder(id: folder.id, title: folder.title, items: matchingItems)
        }
    }

    var body: some View {
        Group {
            if presentation.isSidebar {
                sidebarSurface
            } else {
                fullLibrarySurface
            }
        }
        .fileImporter(
            isPresented: $fileImporterPresented,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { result in
            handleImport(result)
        }
    }

    private var isStartScreen: Bool { presentation == .startScreen }

    private var fullLibrarySurface: some View {
        ZStack {
            Group {
                if isStartScreen {
                    drawerContent(topInset: 0, bottomInset: 0)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(AppWritingBackground())
                } else {
                    overlayPanel
                }
            }
            .accessibilityHidden(trashBinPresented)

            if trashBinPresented {
                TrashBinView(onDismiss: {
                    withRhymeAnimation(RhymeAITokens.Motion.dismiss, reduceMotion: reduceMotion) {
                        trashBinPresented = false
                    }
                }, onRestored: { restored in
                    if restored.count == 1, let song = restored.first {
                        let title = song.title.isEmpty ? "Untitled Song" : song.title
                        showUndoToast("Restored “\(title)”", systemImage: "checkmark", actionLabel: "Open") {
                            viewModel.loadProject(song)
                            dismissAfterNavigation()
                        }
                    } else {
                        showUndoToast("\(restored.count) songs restored", systemImage: "checkmark", undo: nil)
                    }
                })
                .transition(reduceMotion ? .opacity : .move(edge: .trailing).combined(with: .opacity))
                .zIndex(2)
            }

            if let toast = undoToast {
                undoToastView(toast)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .padding(.horizontal, RhymeAITokens.Spacing.lg)
                    .containerRelativeFrame(.horizontal, alignment: .leading) { width, _ in
                        isStartScreen ? width : overlayPanelWidth(for: width)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(
                        .bottom,
                        activeTab == .songs ? 114 : RhymeAITokens.Touch.minimum + RhymeAITokens.Spacing.lg + RhymeAITokens.Spacing.sm
                    )
                    .transition(reduceMotion ? .opacity : .offset(y: RhymeAITokens.Spacing.lg).combined(with: .opacity))
                    .zIndex(3)
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            viewModel.importDroppedFiles(urls, opened: dismissAfterNavigation)
        }
    }

    private var overlayPanel: some View {
        GeometryReader { proxy in
            let drawerWidth = overlayPanelWidth(for: proxy.size.width)

            ZStack(alignment: .leading) {
                // The palette scrim: ink on Ink and Paper, a deeper black on
                // Graphite, where black at 42% barely set the panel apart.
                appearance.palette.scrim.opacity(drawerVisible ? 1 : 0)
                    .ignoresSafeArea()
                    // The panel is still off-screen until the open
                    // animation starts on the next run-loop tick; a tap
                    // in that gap must not dismiss a drawer nobody saw.
                    .onTapGesture { if drawerVisible { closeDrawer() } }
                    // VoiceOver reaches the scrim as a close control, as
                    // UIKit does for a popover's dimming view.
                    .accessibilityElement()
                    .accessibilityLabel("Dismiss songs drawer")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { closeDrawer() }

                drawerContent(topInset: proxy.safeAreaInsets.top, bottomInset: 0)
                    .frame(width: drawerWidth)
                    .frame(maxHeight: .infinity)
                    // The background opts out of hit testing, so without a
                    // shape of its own the panel's padding and gaps let taps
                    // fall through to the scrim and dismiss the drawer.
                    .contentShape(Rectangle())
                    // The shadow belongs to the panel surface. Applied to
                    // the content it also rendered under every control,
                    // which read as grey smudges on the light appearances.
                    // The panel floats on the high surface over the scrim.
                    .background {
                        appearance.palette.surfaceHigh
                            .shadow(color: appearance.palette.shadowInk.opacity(0.35), radius: 26, x: 10, y: 0)
                            // A dark shadow vanishes on Graphite's canvas; the
                            // hairline keeps the panel edge in every appearance.
                            .overlay(alignment: .trailing) {
                                Rectangle()
                                    .fill(appearance.palette.outline)
                                    .frame(width: RhymeAITokens.Spacing.hairline)
                            }
                            .ignoresSafeArea()
                    }
                    // Push-style reveal: while the trash screen slides in from
                    // the right, the drawer slides toward the left like a
                    // navigation push instead of sitting still under an overlay.
                    .offset(x: drawerVisible ? (trashBinPresented ? -drawerWidth * 0.3 : 0) : -drawerWidth)
            }
        }
        // The keyboard stays up so a writer keeps their place when switching
        // songs; the bottom edge stops there so the feather clears it.
        .ignoresSafeArea(.container, edges: [.top, .horizontal])
        .onAppear {
            DispatchQueue.main.async {
                withRhymeAnimation(RhymeAITokens.Motion.presentation, reduceMotion: reduceMotion) {
                    drawerVisible = true
                }
            }
        }
    }

    /// Full width on compact; on regular width a leading side panel on the
    /// golden split, with the scrim over the rest of the window.
    private func overlayPanelWidth(for windowWidth: CGFloat) -> CGFloat {
        horizontalSizeClass == .regular
            ? RhymeAITokens.Layout.sideColumnWidth(for: windowWidth)
            : windowWidth
    }

    private var sidebarSurface: some View {
        GeometryReader { proxy in
            ZStack {
                drawerContent(
                    topInset: proxy.safeAreaInsets.top,
                    bottomInset: proxy.safeAreaInsets.bottom
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if let toast = undoToast {
                    undoToastView(toast)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                        .padding(.horizontal, RhymeAITokens.Spacing.md)
                        .padding(
                            .bottom,
                            activeTab == .songs ? 114 : RhymeAITokens.Touch.minimum + RhymeAITokens.Spacing.xl
                        )
                        .transition(reduceMotion ? .opacity : .offset(y: RhymeAITokens.Spacing.lg).combined(with: .opacity))
                }
            }
        }
        .background(AppWritingBackground())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("ipadProjectsSidebar")
    }

    private func drawerContent(topInset: CGFloat, bottomInset: CGFloat) -> some View {
        let resolvedTopInset = isStartScreen ? 0 : (topInset > 0 ? topInset : 45)

        return Group {
            if activeTab == .songs {
                library(top: resolvedTopInset, bottom: bottomInset)
            } else {
                recordingPanel(top: resolvedTopInset, bottom: bottomInset)
            }
        }
        .onChange(of: activeTab) { _, tab in
            if tab == .recordings { reloadRecordings() }
        }
        .onChange(of: viewModel.voiceMemoService.publishedRevision) { _, _ in
            if activeTab == .recordings { reloadRecordings() }
        }
    }

    private func recordingPanel(top resolvedTopInset: CGFloat, bottom bottomInset: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: RhymeAITokens.Spacing.sm) {
                searchField()

                presentationButton
            }
                .padding(.top, RhymeAITokens.Spacing.lg)

            // Tab picker — spans Songs and Recordings
            RhymeSegmentedControl(
                options: DrawerTab.allCases,
                selection: $activeTab,
                accessibilityIdentifier: "drawerTabPicker",
                label: "Tab",
                title: \.rawValue
            )
            .padding(.top, RhymeAITokens.Spacing.sm)

            recordingsTabContent
        }
        .padding(.horizontal, RhymeAITokens.Spacing.lg)
        .padding(.top, resolvedTopInset + RhymeAITokens.Spacing.sm)
        .padding(.bottom, bottomInset + RhymeAITokens.Spacing.lg)
    }

    // MARK: - Song Library

    private var selectedSongs: [SongProject] { projects.filter { selection.contains($0.id) } }
    private var trashVisible: Bool { drag != nil || !tossing.isEmpty || gulp }
    private var heading: String {
        selecting ? (selection.isEmpty ? "Select songs" : "\(selection.count) selected") : "Song Library"
    }

    private func library(top: CGFloat, bottom: CGFloat) -> some View {
        let tags = SongProject.sortedTags(projects)
        let backdrop = Animation.timingCurve(0.4, 0, 0.2, 1, duration: menuOpen || reduceMotion ? 0.26 : 0.16)
        return GeometryReader { proxy in
            let target = CGPoint(x: proxy.size.width / 2, y: proxy.size.height - bottom - 50)
            ZStack(alignment: .bottom) {
                VStack(spacing: 12) {
                    if !dynamicTypeSize.isAccessibilitySize { libraryHeader }
                    songGrid(tags: tags, target: target)
                }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if selecting && !trashVisible {
                        selectionBar.padding(.vertical, 8).padding(.bottom, bottom)
                            .background(appearance.palette.surface)
                    }
                }
                .padding(.top, top + 8)
                .blur(radius: menuOpen && !reduceMotion ? 12 : 0)
                .animation(backdrop, value: menuOpen)
                .accessibilityHidden(menuOpen)
                .disabled(!tossing.isEmpty || gulp)

                if trashVisible {
                    trashTarget(target)
                        .position(target)
                        .allowsHitTesting(false)
                }

                appearance.palette.scrim.opacity(menuOpen ? 1 : 0)
                    .ignoresSafeArea()
                    .animation(backdrop, value: menuOpen)
                    .onTapGesture { menuOpen = false }
                    .allowsHitTesting(menuOpen)
                    .accessibilityHidden(true)

                if !trashVisible && !selecting {
                    SongLibraryFeatherMenu(open: $menuOpen, perform: perform)
                        .padding(.bottom, bottom + 20)
                        .padding(.top, top)
                        .onChange(of: menuOpen) { _, open in
                            if open { searching = false; undoToast = nil }
                        }
                }
            }
            .coordinateSpace(name: "songBoard")
            .background(appearance.palette.canvas)
            // Clipping at the safe area would leave the status bar and home
            // indicator undimmed.
            .mask { Rectangle().ignoresSafeArea() }
        }
        .buttonStyle(.plain)
        .foregroundStyle(appearance.palette.primaryInk)
        .sheet(item: $sheet) { mode in
            SongLibrarySheets(mode: mode, songs: selectedSongs, tags: tags, finish: endSelection)
                .dynamicTypeSize(dynamicTypeSize)
        }
        .onChange(of: selection.count) { _, count in
            AccessibilityNotification.Announcement("\(count) selected").post()
        }
        .onChange(of: tags) { _, current in
            if let filter, !current.contains(filter) { self.filter = nil }
        }
        .onChange(of: projects.map(\.id)) { _, ids in
            selection.formIntersection(ids)
            if selection.isEmpty { sheet = nil }
        }
        .accessibilityAction(.escape) {
            if menuOpen { menuOpen = false } else if selecting { endSelection() } else { closeDrawer() }
        }
    }

    private var libraryHeader: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 4))
        return layout {
            Text(heading)
                .font(.system(.title, design: .serif, weight: .bold))
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(.opacity)
                .accessibilityAddTraits(.isHeader)
            headerActions
        }
        .padding(.horizontal, 20)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.26), value: heading)
    }

    private var headerActions: some View {
        HStack(spacing: 4) {
            Spacer(minLength: 0)
            Button {
                searching = false
                if selecting { endSelection() } else { selecting = true; filter = nil }
            } label: {
                Text(selecting ? "Done" : "Select")
                    .font(.callout.weight(.semibold))
                    .fixedSize()
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            if !selecting {
                Menu {
                    Button("Recordings", systemImage: "waveform") { activeTab = .recordings }
                    if !isStartScreen {
                        Button("Go to Song Library", systemImage: "rectangle.grid.2x2") {
                            viewModel.goToStartMenu()
                        }
                    }
                    Button("Trash", systemImage: "trash") {
                        viewModel.purgeExpiredTrashedProjects()
                        undoToast = nil
                        if let onOpenTrash { onOpenTrash() }
                        else { withAnimation(reduceMotion ? nil : RhymeAITokens.Motion.presentation) { trashBinPresented = true } }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(appearance.palette.secondaryInk)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }.accessibilityLabel(isStartScreen ? "Recordings and Trash" : "Song Library options")
            }
            presentationButton
        }
    }

    private var presentationButton: some View {
        Button {
            if isStartScreen {
                searching = false
                viewModel.showSettingsSheet = true
            } else {
                closeDrawer()
            }
        } label: {
            Image(systemName: isStartScreen ? "gearshape" : "xmark")
                .font(.body.weight(.semibold))
                .foregroundStyle(appearance.palette.secondaryInk)
                .frame(width: RhymeAITokens.Touch.minimum, height: RhymeAITokens.Touch.minimum)
                .contentShape(Rectangle())
        }
        .buttonStyle(.rhymePress)
        .accessibilityLabel(isStartScreen ? "Settings" : "Close drawer")
    }

    private var emptyLibraryTitle: String {
        if projects.isEmpty { return "No saved songs yet." }
        if searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, let filter { return "No songs tagged #\(filter)." }
        return "No songs match your search."
    }

    private func songGrid(tags: [String], target: CGPoint) -> some View {
        let songs = filteredProjects
        let columns: [GridItem]
        if dynamicTypeSize.isAccessibilitySize {
            columns = [GridItem(.flexible())]
        } else if isStartScreen && horizontalSizeClass == .regular {
            columns = [GridItem(.adaptive(minimum: 210, maximum: 340), spacing: 12)]
        } else {
            columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: 2)
        }
        return GeometryReader { viewport in
            ScrollView {
                VStack(spacing: 0) {
                    libraryControls(tags: tags)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
                            libraryControlsHeight = $0
                        }

                    if songs.isEmpty {
                        EmptyStateView(systemImage: projects.isEmpty ? "music.note" : "magnifyingglass",
                                       title: emptyLibraryTitle,
                                       caption: projects.isEmpty ? "Tap the feather to start a new song." : nil)
                            .padding(.horizontal, 20)
                            .frame(
                                maxWidth: .infinity,
                                minHeight: max(0, viewport.size.height - libraryControlsHeight),
                                alignment: Alignment(horizontal: .center, vertical: .upperGolden)
                            )
                    } else {
                        LazyVGrid(columns: columns, spacing: 12) {
                            ForEach(songs, id: \.persistentModelID) { song in
                                SongLibraryStickyCard(song: song, isCurrent: !isStartScreen && viewModel.isEditingSong(song),
                                                      selecting: selecting, selected: selection.contains(song.id),
                                                      target: target, drag: $drag, tossIndex: tossing[song.id], crumpled: crumpled) {
                                    if selecting {
                                        if !selection.insert(song.id).inserted { selection.remove(song.id) }
                                    } else {
                                        viewModel.loadProject(song)
                                        dismissAfterNavigation()
                                    }
                                } customize: {
                                    searching = false
                                    selection = [song.id]
                                    selecting = true
                                    filter = nil
                                    sheet = .customize
                                } trash: {
                                    toss([song])
                                }
                                .onScrollVisibilityChange(threshold: 0.01) { [id = song.id] visible in
                                    if visible { visibleCards.insert(id) } else { visibleCards.remove(id) }
                                }
                                .transition(reduceMotion ? .opacity : .scale(scale: 0.6).combined(with: .opacity))
                            }
                        }
                        .animation(reduceMotion ? nil : RhymeAITokens.Motion.settle, value: songs.map(\.id))
                        .padding(.horizontal, 20)
                        .padding(.bottom, 160)
                    }
                }
            }
            .accessibilityIdentifier(isStartScreen ? "songLibraryStartGrid" : "songLibraryDrawerGrid")
            .scrollDismissesKeyboard(.interactively)
            .scrollClipDisabled(trashVisible)
        }
    }

    private func libraryControls(tags: [String]) -> some View {
        VStack(spacing: 0) {
            if dynamicTypeSize.isAccessibilitySize {
                libraryHeader.padding(.bottom, 12)
            }
            searchField(cornerRadius: 14)
                .focused($searching)
                .submitLabel(.search)
                .font(.callout)
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
            if !tags.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        filterChip(nil)
                        ForEach(tags, id: \.self) { filterChip($0) }
                    }
                    .padding(.horizontal, 20)
                }
                .scrollIndicators(.hidden)
                .padding(.bottom, 12)
            }
            if let message = drawerError ?? viewModel.projectDeletionNotice {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(appearance.palette.error)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 12)
            }
        }
    }

    private func filterChip(_ tag: String?) -> some View {
        let ids = selecting ? Set(SongProject.matching(projects, searchText: "", tag: tag).map(\.id)) : []
        let on = selecting ? !ids.isEmpty && ids.isSubset(of: selection) : filter == tag
        return LibraryChip(title: tag.map { "#" + $0 } ?? "All", state: on ? .full : .off) {
            if !selecting { filter = tag }
            else if on { selection.subtract(ids) }
            else { selection.formUnion(ids) }
        }
    }

    private var selectionBar: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 8))
            : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            selectionActions
            deleteButton
        }
        .buttonStyle(LibraryBarStyle())
        .font(.callout.bold())
        .padding(.horizontal, 20)
    }

    private var selectionActions: some View {
        HStack(spacing: 10) {
            Button("# Tag") { sheet = .tag }
                .disabled(selection.isEmpty)
            Button("Edit") { sheet = .customize }
                .disabled(selection.count != 1)
        }
    }

    private var deleteButton: some View {
        Button { toss(selectedSongs) } label: {
            Label(selection.isEmpty ? "Delete" : "Delete \(selection.count)", systemImage: "trash")
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, minHeight: 52)
                .foregroundStyle(appearance.palette.canvas)
                .background(appearance.palette.error, in: RoundedRectangle(cornerRadius: 26))
        }
        .disabled(selection.isEmpty)
    }

    private struct LibraryBarStyle: ButtonStyle {
        @Environment(\.isEnabled) private var enabled
        @Environment(\.appAppearanceStyle) private var appearance

        func makeBody(configuration: Configuration) -> some View {
            configuration.label.frame(minWidth: 76, minHeight: 52)
                .background(appearance.palette.raisedSurface, in: RoundedRectangle(cornerRadius: 26))
                .overlay { RoundedRectangle(cornerRadius: 26).strokeBorder(appearance.palette.outline) }
                .opacity(enabled ? (configuration.isPressed ? 0.8 : 1) : 0.45)
        }
    }

    private func trashTarget(_ target: CGPoint) -> some View {
        let hover = drag?.hovering(target) == true
        return LibraryTrashTarget(hover: hover, gulp: gulp)
            .frame(maxWidth: .infinity).padding(.horizontal, 16)
            .overlay(alignment: .bottom) {
                if let drag {
                    Text(hover ? "Let go to delete" : drag.moved ? "Drag to the trash to delete" : "Drag to the trash, or let go to customize")
                        .font(.footnote.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(8).background(appearance.palette.surfaceHigh, in: RoundedRectangle(cornerRadius: 16))
                        .offset(y: -82)
                }
            }
    }

    private func endSelection() {
        selecting = false
        selection.removeAll()
    }

    private func perform(_ action: LibraryAction) {
        drawerError = nil
        switch action {
        case .newSong:
            viewModel.newProject()
            dismissAfterNavigation()
        case .importSong: fileImporterPresented = true
        case .template:
            dismissAfterNavigation()
            viewModel.showTemplatesSheet = true
        case .oneLiners: OneLinerRouter.shared.request(.open)
        }
    }

    private func toss(_ songs: [SongProject]) {
        guard !songs.isEmpty, tossing.isEmpty else { return }
        let message = songs.count == 1 ? "\(songs[0].libraryTitle) deleted" : "\(songs.count) songs deleted"
        crumpled = drag != nil
        var index = 0
        for song in songs {
            tossing[song.id] = index
            if visibleCards.contains(song.id) { index += 1 }
        }
        let delay = reduceMotion ? 200 : 340 + 60 * max(0, index - 1)
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(delay))
            guard let batch = viewModel.moveProjectsToTrash(songs) else {
                tossing = [:]
                drawerError = viewModel.projectDeletionNotice == nil ? viewModel.errorMessage ?? "Couldn’t delete songs." : nil
                return
            }
            drawerError = nil
            gulp = true
            tossing = [:]
            endSelection()
            try? await Task.sleep(for: .milliseconds(380))
            showUndoToast(message) {
                if !viewModel.undoSongTrash(batch) { drawerError = "Couldn’t undo. Check Trash." }
            }
            try? await Task.sleep(for: .milliseconds(40))
            gulp = false
        }
    }

    // MARK: - Recordings Tab

    /// Text-only toolbar actions still need the minimum touch target.
    private func recordingsToolbarLabel(_ title: String) -> some View {
        Text(title)
            .frame(minWidth: RhymeAITokens.Touch.minimum, minHeight: RhymeAITokens.Touch.minimum)
    }

    private var recordingsTabContent: some View {
        Group {
            if !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && filteredRecordingFolders.isEmpty {
                ScrollView {
                    EmptyStateView(systemImage: "magnifyingglass", title: "No recordings match your search.", compact: true)
                        .padding(.top, RhymeAITokens.Spacing.md)
                }
            } else if recordingFolders.isEmpty {
                ScrollView {
                    EmptyStateView(systemImage: "mic.slash", title: "No recordings yet.", caption: "\(PlatformWording.tap) the mic in the editor to record a voice memo.")
                        .padding(.top, RhymeAITokens.Spacing.md)
                }
            } else {
                VStack(spacing: RhymeAITokens.Spacing.xs) {
                    HStack {
                        Spacer()
                        if isSelectingRecordings {
                            Button {
                                isSelectingRecordings = false
                                selectedRecordingIDs = []
                            } label: {
                                recordingsToolbarLabel("Cancel")
                            }
                            .buttonStyle(.rhymePress)

                            Button(role: .destructive) {
                                pendingBulkDelete = true
                            } label: {
                                recordingsToolbarLabel("Delete (\(selectedRecordingIDs.count))")
                            }
                            .buttonStyle(.rhymePress)
                            .disabled(selectedRecordingIDs.isEmpty)
                        } else {
                            Button {
                                isSelectingRecordings = true
                            } label: {
                                recordingsToolbarLabel("Select")
                            }
                            .buttonStyle(.rhymePress)
                        }
                    }
                    .padding(.horizontal, RhymeAITokens.Spacing.xs)
                    .padding(.top, RhymeAITokens.Spacing.xs)

                    List {
                        ForEach(filteredRecordingFolders) { folder in
                            Section {
                                folderHeaderRow(folder)
                                    .listRowBackground(Color.clear)
                                    .listRowSeparator(.hidden)

                                if isRecordingFolderExpanded(folder) {
                                    ForEach(folder.items) { item in
                                        recordingRow(
                                            item,
                                            isSelecting: isSelectingRecordings,
                                            isSelected: selectedRecordingIDs.contains(item.id),
                                            onSelectionChanged: { selected in
                                                if selected {
                                                    selectedRecordingIDs.insert(item.id)
                                                } else {
                                                    selectedRecordingIDs.remove(item.id)
                                                }
                                            }
                                        )
                                        .listRowBackground(Color.clear)
                                        .listRowSeparator(.hidden)
                                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                            Button(role: .destructive) {
                                                trashRecordingWithUndo(item)
                                            } label: {
                                                Label("Delete", systemImage: "trash")
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                }
            }
        }
        .rhymeAnimation(RhymeAITokens.Motion.state, value: recordingFolders.isEmpty)
        .alert("Recording Error", isPresented: Binding(
            get: { viewModel.voiceMemoService.lastError != nil },
            set: { if !$0 { viewModel.voiceMemoService.lastError = nil } }
        )) {
            Button("OK", role: .cancel) { viewModel.voiceMemoService.lastError = nil }
        } message: {
            Text(viewModel.voiceMemoService.lastError ?? "")
        }
        // Rename alert — presented when renamingItem is non-nil.
        .alert("Rename Recording", isPresented: Binding(
            get: { renamingItem != nil },
            set: { if !$0 { renamingItem = nil } }
        )) {
            TextField("Name", text: $renameText)
                .autocorrectionDisabled()
            Button("Rename") {
                if let item = renamingItem {
                    do {
                        try viewModel.voiceMemoService.renameMemo(at: item.url, to: renameText)
                        reloadRecordings()
                    } catch {
                        viewModel.voiceMemoService.lastError = "Couldn't rename recording: \(error.localizedDescription)"
                    }
                }
                renamingItem = nil
            }
            Button("Cancel", role: .cancel) {
                renamingItem = nil
            }
        } message: {
            Text("Enter a new name for this recording.")
        }
        .confirmationDialog("Delete Recordings?", isPresented: $pendingBulkDelete, titleVisibility: .visible) {
            Button("Move to Trash", role: .destructive) {
                let selectedIDs = selectedRecordingIDs
                recordingFolders
                    .flatMap(\.items)
                    .filter { selectedIDs.contains($0.id) }
                    .forEach { viewModel.voiceMemoService.trashMemo(at: $0.url, projectId: $0.projectId) }
                pendingBulkDelete = false
                isSelectingRecordings = false
                selectedRecordingIDs = []
                reloadRecordings()
            }
            Button("Cancel", role: .cancel) { pendingBulkDelete = false }
        } message: {
            Text("\(selectedRecordingIDs.count) recordings will move to Trash and be fully deleted after 30 days.")
        }
    }

    private var isSearchingRecordings: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func isRecordingFolderExpanded(_ folder: RecordingFolder) -> Bool {
        isSearchingRecordings || expandedFolders.contains(folder.id)
    }

    private func folderHeaderRow(_ folder: RecordingFolder) -> some View {
        HStack(spacing: RhymeAITokens.Spacing.sm) {
            VStack(alignment: .leading, spacing: RhymeAITokens.Spacing.xs) {
                Text(folder.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(folder.title == "Deleted song" ? appearance.palette.secondaryInk : appearance.palette.primaryInk)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                Text("\(folder.items.count) \(folder.items.count == 1 ? "recording" : "recordings")")
                    .font(.caption)
                    .foregroundStyle(appearance.palette.secondaryInk)
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(appearance.palette.secondaryInk)
                .rotationEffect(.degrees(isRecordingFolderExpanded(folder) ? 90 : 0))
                .accessibilityHidden(true)
        }
        .frame(minHeight: RhymeAITokens.Touch.comfortable)
        .padding(.vertical, RhymeAITokens.Spacing.sm)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityValue(isRecordingFolderExpanded(folder) ? "Expanded" : "Collapsed")
        .accessibilityAddTraits(.isButton)
        .onTapGesture {
            withRhymeAnimation(RhymeAITokens.Motion.settle, reduceMotion: reduceMotion) {
                if expandedFolders.contains(folder.id) {
                    expandedFolders.remove(folder.id)
                } else {
                    expandedFolders.insert(folder.id)
                }
            }
        }
    }

    private func recordingRow(
        _ item: RecordingItem,
        isSelecting: Bool,
        isSelected: Bool,
        onSelectionChanged: @escaping (Bool) -> Void
    ) -> some View {
        HStack(spacing: RhymeAITokens.Spacing.sm) {
            if isSelecting {
                Button {
                    onSelectionChanged(!isSelected)
                } label: {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(isSelected ? appearance.palette.action : appearance.palette.secondaryInk)
                        .frame(width: RhymeAITokens.Touch.minimum, height: RhymeAITokens.Touch.minimum)
                }
                .buttonStyle(.rhymePress)
                .accessibilityLabel(isSelected ? "Deselect recording" : "Select recording")
            }

            VoiceMemoPlayPauseButton(url: item.url, service: viewModel.voiceMemoService)

            VStack(alignment: .leading, spacing: RhymeAITokens.Spacing.xxs) {
                Text(displayLabel(item))
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                VoiceMemoPlaybackProgress(url: item.url, service: viewModel.voiceMemoService)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                let stem = (item.displayName as NSString).deletingPathExtension
                renameText = isTimestampStem(stem) ? "" : stem
                renamingItem = item
            } label: {
                Image(systemName: "pencil")
                    .font(.body)
                    .foregroundStyle(appearance.palette.secondaryInk)
                    .frame(width: RhymeAITokens.Touch.minimum, height: RhymeAITokens.Touch.minimum)
            }
            .buttonStyle(.rhymePress)
            .accessibilityLabel("Rename recording")
        }
        .padding(.vertical, RhymeAITokens.Spacing.xxs)
        .padding(.leading, RhymeAITokens.Spacing.md)
        .contentShape(Rectangle())
        .onTapGesture {
            if isSelecting {
                onSelectionChanged(!isSelected)
            }
        }
    }

    /// True when the stem is a pure millisecond-epoch timestamp (all digits,
    /// 13 chars — matches the `VoiceMemoService.newMemoURL` naming scheme).
    private func isTimestampStem(_ stem: String) -> Bool {
        stem.count == 13 && stem.allSatisfy(\.isNumber)
    }

    /// Display label beneath the project title in a recording row.
    /// Shows the custom display name when it isn't a raw timestamp; otherwise
    /// falls back to the human-readable date string.
    private func displayLabel(_ item: RecordingItem) -> String {
        let stem = (item.displayName as NSString).deletingPathExtension
        if isTimestampStem(stem) {
            return formattedDate(stem: stem)
        }
        return stem
    }

    private static let recordingDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()

    private func formattedDate(stem: String) -> String {
        if let ms = Double(stem) {
            let date = Date(timeIntervalSince1970: ms / 1000)
            return Self.recordingDateFormatter.string(from: date)
        }
        return stem
    }

    /// Song IDs are not unique once CloudKit syncs two copies of a song, so the
    /// newest copy names the folder (ties: the smaller shown title), whatever
    /// order the rows arrive in.
    static func recordingFolderTitles(for projects: [SongProject]) -> [String: String] {
        let entries = projects.map { ($0.id, (date: $0.updatedAt, title: $0.title.isEmpty ? "Untitled Song" : $0.title)) }
        return Dictionary(entries) { a, b in
            a.date != b.date ? (a.date > b.date ? a : b) : (a.title <= b.title ? a : b)
        }.mapValues(\.title)
    }

    private func reloadRecordings() {
        // Snapshot SwiftData-backed project titles on the main actor before
        // doing file-system work in a detached task.
        let titleMap = Self.recordingFolderTitles(for: projects)
        reloadGeneration += 1
        guard !viewModel.recordingListsSuspended else {
            recordingFolders = []
            return
        }
        // Names and dates come from the recordings' metadata (A36).
        let items = viewModel.recordingItems()
        recordingFolders = Dictionary(grouping: items, by: \.projectId).map { projectId, songItems in
            let title = titleMap[projectId] ?? "Deleted song"
            return RecordingFolder(id: projectId, title: title, items: songItems.map {
                RecordingItem(id: $0.id, url: $0.url, projectId: projectId, projectTitle: title, displayName: $0.displayName, date: $0.date)
            }.sorted { $0.date > $1.date })
        }.sorted { ($0.items.first?.date ?? .distantPast) > ($1.items.first?.date ?? .distantPast) }
    }

    private func searchField(cornerRadius: CGFloat = RhymeAITokens.Radius.lg) -> some View {
        HStack(spacing: RhymeAITokens.Spacing.xs) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(appearance.palette.secondaryInk)

            TextField(
                "",
                text: $searchText,
                prompt: Text(activeTab == .songs ? "Search songs" : "Search recordings")
                    .foregroundStyle(appearance.palette.placeholder)
            )
                .textInputAutocapitalization(.never)
                .foregroundStyle(appearance.palette.primaryInk)

            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(appearance.palette.secondaryInk)
                        .frame(width: RhymeAITokens.Touch.minimum, height: RhymeAITokens.Touch.minimum)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.rhymePress)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, RhymeAITokens.Spacing.sm)
        .frame(minHeight: RhymeAITokens.Touch.minimum)
        .surfaceLevel(.raised, cornerRadius: cornerRadius)
    }

    private func closeDrawer() {
        guard !isStartScreen else { return }
        if presentation.isSidebar {
            isPresented = false
            return
        }

        guard !isClosing else { return }
        isClosing = true
        withRhymeAnimation(RhymeAITokens.Motion.dismiss, reduceMotion: reduceMotion) {
            drawerVisible = false
        }
        let removalDelay = reduceMotion ? 0 : projectDrawerDismissDuration
        DispatchQueue.main.asyncAfter(deadline: .now() + removalDelay) {
            isPresented = false
        }
    }

    private func dismissAfterNavigation() {
        guard presentation.dismissesAfterNavigation else { return }
        closeDrawer()
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            do {
                if try viewModel.importSongFile(at: url) {
                    dismissAfterNavigation()
                } else {
                    viewModel.fileImportError = viewModel.errorMessage ?? "Could not import the selected song."
                }
            } catch {
                viewModel.fileImportError = "Could not import this file. Pick a RhymeAI project JSON."
            }
        case .failure:
            viewModel.fileImportError = "Could not open the selected file."
        }
    }
}

#Preview {
    ProjectsDrawerView(isPresented: .constant(true))
        .environmentObject(EditorViewModel())
        .modelContainer(for: [SongProject.self, TrashedSongProject.self, OneLiner.self, TrashedOneLiner.self], inMemory: true)
}
#endif

extension SongProject {
    /// The song search of the drawer and the Mac sidebar: title (or
    /// "Untitled Song"), lyrics and theme, ignoring case.
    static func matching(_ projects: [SongProject], searchText: String, tag: String? = nil) -> [SongProject] {
        let projects = tag.map { tag in projects.filter { $0.tags.contains(tag) } } ?? projects
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return projects }

        return projects.filter { project in
            let title = project.title.isEmpty ? "Untitled Song" : project.title
            return title.localizedCaseInsensitiveContains(query)
                || project.lyrics.localizedCaseInsensitiveContains(query)
                || project.theme.localizedCaseInsensitiveContains(query)
        }
    }
}
