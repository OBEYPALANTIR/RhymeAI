#if os(macOS)
import SwiftUI

/// Menu bar commands for the Mac app, on the same view model actions the
/// window's controls use. Each item is disabled when it cannot act.
struct MacAppCommands: Commands {
    @ObservedObject var viewModel: EditorViewModel
    @ObservedObject var workspace: MacWorkspaceModel
    @Environment(\.openWindow) private var openWindow
    @AppStorage(EditorFontScale.storageKey) private var editorFontSize = Double(EditorFontScale.defaultSize)

    var body: some Commands {
        let state = MacCommandState(viewModel: viewModel, workspace: workspace)

        CommandGroup(replacing: .newItem) {
            Button("New Song") {
                showEditorWindow()
                workspace.detail = .editor
                viewModel.newProject()
            }
            .keyboardShortcut("n")
            Button("New One Liner") {
                showEditorWindow()
                OneLinerRouter.shared.request(.type)
            }
            .keyboardShortcut("n", modifiers: [.command, .shift])
            Button("Record One Liner") {
                showEditorWindow()
                OneLinerRouter.shared.request(.record)
            }
            .keyboardShortcut("r", modifiers: [.command, .shift])
        }
        CommandGroup(replacing: .saveItem) {
            // Replacing this group drops the system Close, so it is put back: the same
            // nil-targeted performClose(_:) as AppKit's item, which the key window
            // answers as it does its close button (MacWorkspaceView's onDisappear saves).
            Button("Close") { NSApp.sendAction(#selector(NSWindow.performClose(_:)), to: nil, from: nil) }
                .keyboardShortcut("w")
            // A save that cannot run or fails says why in the workspace's Couldn't Save alert.
            Button("Save") { workspace.save(viewModel) }
                .keyboardShortcut("s")
                .disabled(!state.songOpen)
        }
        CommandGroup(replacing: .importExport) {
            Button("Import Song…") {
                showEditorWindow()
                workspace.songImporterPresented = true
            }
            Button("Import Audio…") { workspace.audioImporterPresented = true }
                .disabled(!state.songOpen)
            Divider()
            Button("Export…") { viewModel.showExportSheet = true }
                .keyboardShortcut("e", modifiers: [.command, .shift])
                .disabled(!state.canExport)
        }

        // Edit › Undo and Redo stay AppKit's: they go to the first responder, so
        // the lyric editor steps the app's lyric history (LyricsNSTextView) and
        // the title and every other field undo their own typing.

        CommandGroup(replacing: .sidebar) {
            Button(workspace.sidebarVisibility == .detailOnly ? "Show Sidebar" : "Hide Sidebar") {
                workspace.toggleSidebar()
            }
            .keyboardShortcut("s", modifiers: [.command, .control])
            .disabled(!workspace.windowOpen)
            Button(workspace.assistantVisible ? "Hide Assistant" : "Show Assistant") {
                workspace.toggleAssistant()
            }
            .keyboardShortcut("0", modifiers: [.command, .option])
            .disabled(!state.songOpen)
            Divider()
            Toggle("Rhyme Families", isOn: Binding(
                get: { viewModel.isRhymeHighlightEnabled },
                set: { viewModel.saveIsRhymeHighlightEnabled($0) }
            ))
            .disabled(!state.songOpen)
            Toggle("Syllable Guide", isOn: Binding(
                get: { viewModel.isSyllableColoringEnabled },
                set: { viewModel.saveIsSyllableColoringEnabled($0) }
            ))
            .disabled(!state.songOpen)
            // Not ⌥⌘F, the Edit › Find menu's Find and Replace.
            Toggle("Focus", isOn: $workspace.isFocusMode)
                .keyboardShortcut("f", modifiers: [.command, .shift])
                .disabled(!state.songOpen)
            Divider()
            Button("Bigger Text") { EditorFontScale.zoomIn() }
                .keyboardShortcut("+", modifiers: .command)
                .disabled(!state.songOpen || CGFloat(editorFontSize) >= EditorFontScale.maxSize)
            Button("Smaller Text") { EditorFontScale.zoomOut() }
                .keyboardShortcut("-", modifiers: .command)
                .disabled(!state.songOpen || CGFloat(editorFontSize) <= EditorFontScale.minSize)
            Button("Actual Size") { EditorFontScale.reset() }
                .keyboardShortcut("0", modifiers: .command)
                .disabled(!state.songOpen || CGFloat(editorFontSize) == EditorFontScale.defaultSize)
            Divider()
            // The sidebar's pages, in its order.
            Button("Song") { show(.editor) }
                .keyboardShortcut("1")
            Button("One Liners") {
                showEditorWindow()
                // The sidebar's path: One Liners opens on the writer's instant capture.
                if workspace.detail != .oneLiners { OneLinerRouter.shared.request(.open) }
            }
            .keyboardShortcut("2")
            Button("Recordings") { show(.recordings) }
                .keyboardShortcut("3")
            Button("Trash") { show(.trash) }
                .keyboardShortcut("4")
            Divider()
        }

        CommandGroup(after: .help) {
            Button("Show Tutorial") {
                showEditorWindow()
                viewModel.replayTutorial()
            }
        }

        CommandMenu("Song") {
            Button("Suggest Next Line") { workspace.suggestNextLine(viewModel) }
                .keyboardShortcut("u", modifiers: [.command, .shift])
                .disabled(!state.canSuggest)
            Button("Cancel Generation") { workspace.cancelGeneration(viewModel) }
            .keyboardShortcut(".")
            .disabled(!state.canCancelGeneration)
            Divider()
            ForEach(RewriteAction.allCases) { action in
                Button(action.label) { viewModel.requestRewrite(action) }
                    .disabled(!state.canRewrite)
            }
            Divider()
            Menu("Insert Section") {
                ForEach(SectionMap.standardLabels, id: \.self) { label in
                    Button(label) { viewModel.insertSection(label) }
                }
            }
            .disabled(!state.canInsertSection)
            Button("Word Inspector") { viewModel.openInspectorForSelection() }
                .keyboardShortcut("i", modifiers: [.command, .control])
                .disabled(!state.canInspectWord)
            // The iOS song menu's: the selected lines go to the Song Notebook.
            Button("Keep Selection") { viewModel.keepAlternate(viewModel.selectedLyrics) }
                .disabled(!state.canKeepSelection)
            Divider()
            Button("Song Notebook") { viewModel.showNotebook = true }
                .keyboardShortcut("b", modifiers: [.command, .shift])
                .disabled(!state.songOpen)
            Button("Song Recordings") { workspace.showRecordings(for: viewModel) }
                .disabled(!state.songOpen)
            MacStopRecordingCommand(voiceMemoService: viewModel.voiceMemoService)
        }
    }

    private func show(_ detail: MacWorkspaceModel.Detail) {
        showEditorWindow()
        workspace.detail = detail
    }

    private func showEditorWindow() {
        MacEditorWindow.bringForward(openWindow: openWindow)
    }
}
#else
import SwiftUI

struct EditorCommands: Commands {
    @ObservedObject var viewModel: EditorViewModel
    @FocusedValue(\.unblockAction) private var suggest
    @FocusedValue(\.focusModeAction) private var focus

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Song") { viewModel.newProject() }.keyboardShortcut("n")
            Button("New One Liner") { OneLinerRouter.shared.request(.type) }
                .keyboardShortcut("n", modifiers: [.command, .shift])
            Button("Record One Liner") { OneLinerRouter.shared.request(.record) }
                .keyboardShortcut("r", modifiers: [.command, .shift])
        }
        CommandMenu("Song") {
            Button("Focus") { focus?.perform() }
                .keyboardShortcut("f", modifiers: [.command, .shift]).disabled(focus == nil)
            Button("Song Notebook") { viewModel.showNotebook = true }
                .keyboardShortcut("b", modifiers: [.command, .shift]).disabled(focus == nil)
            Button("Suggest Next Line") { suggest?.perform() }
                .keyboardShortcut("u", modifiers: [.command, .shift])
                .disabled(suggest == nil || viewModel.lyrics.isEmpty || viewModel.isLoading)
            Button("Word Inspector") { viewModel.openInspectorForSelection() }
                .keyboardShortcut("i", modifiers: [.command, .control])
                .disabled(focus == nil || viewModel.singleWordSelection == nil)
            Divider()
            Button("Bigger Text") { EditorFontScale.zoomIn() }.keyboardShortcut("+")
            Button("Smaller Text") { EditorFontScale.zoomOut() }.keyboardShortcut("-")
            Button("Actual Size") { EditorFontScale.reset() }.keyboardShortcut("0")
        }
    }
}
#endif
