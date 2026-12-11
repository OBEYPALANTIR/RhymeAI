#if os(macOS)
import SwiftUI
import SwiftData

/// The sidebar's Recordings: every song's voice memos, grouped by song, newest
/// first. The iOS songs drawer's Recordings tab as a Mac page: search, play and
/// pause, rename, move to Trash (with Undo), and open a song or its recordings.
struct MacRecordingsView: View {
    @EnvironmentObject private var viewModel: EditorViewModel
    @EnvironmentObject private var workspace: MacWorkspaceModel
    @Environment(\.appAppearanceStyle) private var appearance
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query(sort: \SongProject.updatedAt, order: .reverse) private var projects: [SongProject]
    @State private var folders: [Folder] = []
    @State private var searchText = ""
    @State private var selection: String?
    @State private var renamingItem: Item?
    @State private var renameText = ""
    @State private var undoToast: UndoToast?

    /// One recording as the list shows it.
    struct Item: Identifiable, Equatable {
        let url: URL
        let projectId: String
        let displayName: String
        let date: Date
        var id: String { url.absoluteString }
    }

    /// A song's recordings, newest first.
    struct Folder: Identifiable, Equatable {
        let id: String
        let title: String
        let items: [Item]
        /// No stored song has the recordings' song id.
        let songDeleted: Bool
    }

    private struct UndoToast: Identifiable {
        let id = UUID()
        let undo: () -> Void
    }

    static let deletedSongTitle = "Deleted song"

    var body: some View {
        let shown = Self.filter(folders, query: searchText)
        Group {
            if folders.isEmpty {
                EmptyStateView(
                    systemImage: "mic.slash",
                    title: "No recordings yet.",
                    caption: "Record from a song's Recordings menu in the toolbar or the Song menu."
                )
                .padding(.top, RhymeAITokens.Spacing.md)
                .frame(maxHeight: .infinity, alignment: .top)
                .accessibilityIdentifier("macRecordingsEmpty")
            } else if shown.isEmpty {
                EmptyStateView(systemImage: "magnifyingglass", title: "No recordings match your search.", compact: true)
                    .padding(.top, RhymeAITokens.Spacing.md)
                    .frame(maxHeight: .infinity, alignment: .top)
            } else {
                list(shown)
            }
        }
        .frame(maxWidth: RhymeAITokens.Layout.editorMaxWidth)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .transition(.opacity)
        .rhymeAnimation(RhymeAITokens.Motion.state, value: folders.isEmpty)
        .safeAreaInset(edge: .top, spacing: 0) {
            header
                .frame(maxWidth: RhymeAITokens.Layout.editorMaxWidth)
                .frame(maxWidth: .infinity)
                .frostedBarSurface(edge: .top, ignoresSafeArea: false)
        }
        .background { AppWritingBackground() }
        .overlay(alignment: .bottom) {
            if let undoToast {
                undoToastView(undoToast)
                    .padding(RhymeAITokens.Spacing.md)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .onAppear(perform: reload)
        // Takes finished, imported, renamed or trashed anywhere: the list follows.
        .onChange(of: viewModel.voiceMemoService.publishedRevision) { _, _ in reload() }
        .onChange(of: viewModel.recordingListsSuspended) { _, _ in reload() }
        .onChange(of: projects.map(\.title)) { _, _ in reload() }
        .alert("Rename Recording", isPresented: Binding(
            get: { renamingItem != nil },
            set: { if !$0 { renamingItem = nil } }
        )) {
            TextField("Name", text: $renameText)
                .autocorrectionDisabled()
            Button("Rename") { commitRename() }
            Button("Cancel", role: .cancel) { renamingItem = nil }
        } message: {
            Text("Enter a new name for this recording.")
        }
        .alert("Recording Error", isPresented: Binding(
            get: { viewModel.voiceMemoService.lastError != nil },
            set: { if !$0 { viewModel.voiceMemoService.lastError = nil } }
        )) {
            Button("OK", role: .cancel) { viewModel.voiceMemoService.lastError = nil }
        } message: {
            Text(viewModel.voiceMemoService.lastError ?? "")
        }
        .accessibilityIdentifier("macRecordings")
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: RhymeAITokens.Spacing.sm) {
            Text("Recordings")
                .font(.title2.weight(.semibold))
                .foregroundStyle(appearance.palette.primaryInk)
                .accessibilityAddTraits(.isHeader)
            searchField
        }
        .padding(.horizontal, RhymeAITokens.Spacing.md)
        .padding(.top, RhymeAITokens.Spacing.md)
        .padding(.bottom, RhymeAITokens.Spacing.sm)
    }

    private var searchField: some View {
        HStack(spacing: RhymeAITokens.Spacing.xs) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(appearance.palette.secondaryInk)
                .accessibilityHidden(true)
            TextField(
                "Search recordings",
                text: $searchText,
                prompt: Text("Search recordings").foregroundStyle(appearance.palette.placeholder)
            )
            .textFieldStyle(.plain)
            .foregroundStyle(appearance.palette.primaryInk)
            .accessibilityIdentifier("macRecordingsSearch")
            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(appearance.palette.secondaryInk)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, RhymeAITokens.Spacing.sm)
        .frame(minHeight: RhymeAITokens.Touch.minimum)
        .surfaceLevel(.raised, cornerRadius: RhymeAITokens.Radius.lg)
    }

    // MARK: - List

    private func list(_ shown: [Folder]) -> some View {
        List(selection: $selection) {
            ForEach(shown) { folder in
                folderHeader(folder)
                    .padding(.top, folder.id == shown.first?.id ? 0 : RhymeAITokens.Spacing.sm)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .selectionDisabled(true)
                ForEach(folder.items) { item in
                    row(item)
                        .tag(item.id)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .contextMenu { rowMenu(item, folder: folder) }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        // Delete moves the selected recording to Trash, as its right-click item does.
        .onDeleteCommand {
            guard let item = shown.flatMap(\.items).first(where: { $0.id == selection }) else { return }
            trash(item)
        }
    }

    private func folderHeader(_ folder: Folder) -> some View {
        HStack(spacing: RhymeAITokens.Spacing.sm) {
            VStack(alignment: .leading, spacing: RhymeAITokens.Spacing.xxs) {
                Text(folder.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(folder.songDeleted ? appearance.palette.secondaryInk : appearance.palette.primaryInk)
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                Text("\(folder.items.count) \(folder.items.count == 1 ? "recording" : "recordings")")
                    .font(.caption)
                    .foregroundStyle(appearance.palette.secondaryInk)
            }
            Spacer(minLength: RhymeAITokens.Spacing.sm)
            if !folder.songDeleted {
                Button("Open Song") { openSong(folder) }
                    .buttonStyle(.borderless)
                    .foregroundStyle(appearance.palette.action)
                    .help("Open \(folder.title)")
                    .accessibilityIdentifier("macRecordingsOpenSong")
            }
        }
        .padding(.vertical, RhymeAITokens.Spacing.xs)
        .contextMenu {
            if !folder.songDeleted {
                Button("Open Song") { openSong(folder) }
                Button("Show Song Recordings") {
                    workspace.recordingSong = SongRecordingTarget(id: folder.id, title: folder.title)
                }
            }
        }
    }

    private func row(_ item: Item) -> some View {
        HStack(spacing: RhymeAITokens.Spacing.sm) {
            VoiceMemoPlayPauseButton(url: item.url, service: viewModel.voiceMemoService)
            VStack(alignment: .leading, spacing: RhymeAITokens.Spacing.xxs) {
                Text(Self.displayLabel(item.displayName))
                    .font(.subheadline)
                    .foregroundStyle(appearance.palette.primaryInk)
                    .lineLimit(1)
                VoiceMemoPlaybackProgress(url: item.url, service: viewModel.voiceMemoService)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                startRename(item)
            } label: {
                Image(systemName: "pencil")
                    .foregroundStyle(appearance.palette.secondaryInk)
                    .frame(width: RhymeAITokens.Touch.minimum, height: RhymeAITokens.Touch.minimum)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .help("Rename")
            .accessibilityLabel("Rename recording")
        }
        .padding(.vertical, RhymeAITokens.Spacing.xxs)
    }

    @ViewBuilder
    private func rowMenu(_ item: Item, folder: Folder) -> some View {
        Button(viewModel.voiceMemoService.isPlayingMemo(at: item.url) ? "Pause" : "Play") {
            viewModel.voiceMemoService.togglePlayback(url: item.url)
        }
        .disabled(viewModel.voiceMemoService.isRecording)
        Button("Rename…") { startRename(item) }
        if !folder.songDeleted {
            Divider()
            Button("Open Song") { openSong(folder) }
        }
        Divider()
        Button("Move to Trash", role: .destructive) { trash(item) }
    }

    private func undoToastView(_ toast: UndoToast) -> some View {
        HStack(spacing: RhymeAITokens.Spacing.sm) {
            Text("Recording moved to Trash")
                .font(.subheadline)
                .foregroundStyle(appearance.palette.primaryInk)
            Spacer(minLength: RhymeAITokens.Spacing.sm)
            Button("Undo") {
                withRhymeAnimation(RhymeAITokens.Motion.dismiss, reduceMotion: reduceMotion) {
                    toast.undo()
                    undoToast = nil
                }
            }
            .buttonStyle(.borderless)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(appearance.palette.action)
        }
        .padding(.horizontal, RhymeAITokens.Spacing.lg)
        .padding(.vertical, RhymeAITokens.Spacing.sm)
        .frame(maxWidth: RhymeAITokens.Layout.assistantReadableWidth)
        .liquidGlassSurface(cornerRadius: RhymeAITokens.Radius.lg)
        .toastShadow()
        .task(id: toast.id) {
            try? await Task.sleep(for: .seconds(4))
            guard undoToast?.id == toast.id else { return }
            withRhymeAnimation(RhymeAITokens.Motion.dismiss, reduceMotion: reduceMotion) { undoToast = nil }
        }
    }

    // MARK: - Actions

    private func openSong(_ folder: Folder) {
        workspace.openSong(id: folder.id, in: viewModel)
    }

    private func startRename(_ item: Item) {
        let stem = (item.displayName as NSString).deletingPathExtension
        renameText = Self.isTimestampStem(stem) ? "" : stem
        renamingItem = item
    }

    private func commitRename() {
        guard let item = renamingItem else { return }
        renamingItem = nil
        do {
            _ = try viewModel.voiceMemoService.renameMemo(at: item.url, to: renameText)
        } catch {
            viewModel.voiceMemoService.lastError = "Couldn't rename recording: \(error.localizedDescription)"
        }
        reload()
    }

    private func trash(_ item: Item) {
        guard let trashed = viewModel.voiceMemoService.trashMemo(at: item.url, projectId: item.projectId) else {
            reload()
            return
        }
        reload()
        withRhymeAnimation(RhymeAITokens.Motion.state, reduceMotion: reduceMotion) {
            undoToast = UndoToast {
                viewModel.voiceMemoService.restoreTrashedMemo(trashed)
                reload()
            }
        }
    }

    private func reload() {
        let items = viewModel.recordingItems().map {
            Item(url: $0.url, projectId: $0.projectId, displayName: $0.displayName, date: $0.date)
        }
        folders = Self.folders(items, titles: Self.folderTitles(for: projects))
        if let selection, !folders.contains(where: { $0.items.contains { $0.id == selection } }) {
            self.selection = nil
        }
    }

    // MARK: - Rules

    /// The drawer's folder naming: song ids repeat once CloudKit syncs two copies
    /// of a song, so the newest copy names the folder (ties: the smaller title).
    static func folderTitles(for projects: [SongProject]) -> [String: String] {
        let entries = projects.map { ($0.id, (date: $0.updatedAt, title: $0.title.isEmpty ? "Untitled Song" : $0.title)) }
        return Dictionary(entries) { a, b in
            a.date != b.date ? (a.date > b.date ? a : b) : (a.title <= b.title ? a : b)
        }.mapValues(\.title)
    }

    /// Recordings grouped by song, each song's newest first, the song with the
    /// newest take first. A song no longer stored is "Deleted song".
    static func folders(_ items: [Item], titles: [String: String]) -> [Folder] {
        Dictionary(grouping: items, by: \.projectId).map { projectId, songItems in
            let storedTitle = titles[projectId]
            return Folder(
                id: projectId,
                title: storedTitle ?? deletedSongTitle,
                items: songItems.sorted { $0.date > $1.date },
                songDeleted: storedTitle == nil
            )
        }
        .sorted { ($0.items.first?.date ?? .distantPast) > ($1.items.first?.date ?? .distantPast) }
    }

    /// The drawer's search: a song whose title matches keeps all its recordings;
    /// otherwise only the recordings whose names match.
    static func filter(_ folders: [Folder], query: String) -> [Folder] {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return folders }
        return folders.compactMap { folder in
            if folder.title.localizedCaseInsensitiveContains(query) { return folder }
            let items = folder.items.filter { displayLabel($0.displayName).localizedCaseInsensitiveContains(query) }
            return items.isEmpty ? nil : Folder(id: folder.id, title: folder.title, items: items, songDeleted: folder.songDeleted)
        }
    }

    /// A take's default name is its millisecond timestamp (`VoiceMemoService.newMemoURL`).
    static func isTimestampStem(_ stem: String) -> Bool {
        stem.count == 13 && stem.allSatisfy(\.isNumber)
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()

    /// The recording's name, or its date and time while it has only the default name.
    static func displayLabel(_ displayName: String) -> String {
        let stem = (displayName as NSString).deletingPathExtension
        guard isTimestampStem(stem), let ms = Double(stem) else { return stem }
        return dateFormatter.string(from: Date(timeIntervalSince1970: ms / 1000))
    }
}
#endif
