import SwiftUI
import SwiftData

struct ContentView: View {
    @EnvironmentObject private var viewModel: EditorViewModel
    @Environment(\.modelContext) private var modelContext
    #if !os(macOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.appAppearanceStyle) private var appearance
    /// One Liners sheet presented at the root for every entry point (drawer, toolbar, welcome, shortcut, widget, control, or link).
    @State private var oneLinersCoverPresented = false

    /// What the root does with a request for the One Liners screen.
    enum OneLinersCoverStep: Equatable {
        case present
        /// A Projects, Templates or Settings sheet is up: close it, then present.
        case closeSheetsFirst
        /// The first-run restore offer waits for an answer; present once it is gone.
        case wait
        /// Not the root's request (no request, or the screen or a capture takes it).
        case none
    }

    static func oneLinersCoverStep(handler: OneLinerRouter.Handler?, restoreOfferShown: Bool, sheetShown: Bool) -> OneLinersCoverStep {
        guard handler == .root else { return .none }
        if restoreOfferShown { return .wait }
        return sheetShown ? .closeSheetsFirst : .present
    }

    var body: some View {
        #if os(macOS)
        MacWorkspaceView()
        #else
        iOSBody
        #endif
    }

    #if !os(macOS)
    private var iOSBody: some View {
        Group {
            if viewModel.showWelcome {
                // A memo keeps recording after its song is closed; its Live Activity
                // keeps Stop in reach, and the bar shows only an interruption.
                WelcomeView()
                    .voiceMemoRecordingBar()
                    .transition(.opacity)
            } else {
                EditorView()
                    .transition(.opacity)
            }
        }
        .rhymeAnimation(RhymeAITokens.Motion.state, value: viewModel.showWelcome)
        .onAppear {
            viewModel.modelContext = modelContext
        }
        .onOpenURL { url in
            if let action = OneLinerPendingAction(url: url) { OneLinerRouter.shared.request(action) }
            if let action = VoiceMemoPendingAction(url: url) { VoiceMemoRouter.shared.request(action) }
        }
        .onChange(of: OneLinerRouter.shared.pending, initial: true) { _, _ in presentOneLinersIfRequested() }
        .onChange(of: VoiceMemoRouter.shared.pending, initial: true) { _, _ in openRecordingSongIfRequested() }
        .onChange(of: viewModel.firstRunRestoreOffer == nil) { _, _ in presentOneLinersIfRequested() }
        // The screen takes the request once it is up, so a request that could not be shown stays pending.
        .sheet(isPresented: $oneLinersCoverPresented) {
            OneLinersView(takesRequests: true)
                .voiceMemoRecordingBar()
                // Clears the drag indicator for the memo bar and the page alike.
                .safeAreaPadding(.top, RhymeAITokens.Layout.assistantSheetHandleArea)
                .environmentObject(viewModel)
                .environment(\.appAppearanceStyle, appearance)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .presentationBackground(appearance.palette.canvas)
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                viewModel.purgeExpiredTrashedProjects()
            }
        }
        .sheet(isPresented: $viewModel.showProjectsSheet) {
            ProjectsView()
                .voiceMemoRecordingBar()
        }
        .sheet(isPresented: $viewModel.showTemplatesSheet) {
            TemplatesView()
                .voiceMemoRecordingBar()
        }
        // Settings presents the offer itself while it is open.
        .sheet(item: Binding(
            get: { viewModel.showSettingsSheet ? nil : viewModel.firstRunRestoreOffer },
            set: { if $0 == nil, !viewModel.showSettingsSheet { viewModel.firstRunRestoreOffer = nil } }
        )) { offer in
            FirstRunRestoreSheet(offer: offer)
        }
        .sheet(isPresented: $viewModel.showSettingsSheet) {
            SettingsView()
                .voiceMemoRecordingBar()
                .frame(
                    minWidth: horizontalSizeClass == .regular ? RhymeAITokens.Layout.assistantReadableWidth : nil,
                    idealWidth: horizontalSizeClass == .regular ? 520 : nil,
                    minHeight: horizontalSizeClass == .regular ? 560 : nil
                )
        }
    }
    #endif
}

#if !os(macOS)
extension ContentView {
    /// The voice memo Live Activity was tapped: whatever covers the editor closes and
    /// the song the take records into opens.
    private func openRecordingSongIfRequested() {
        guard VoiceMemoRouter.shared.take(.openRecording) else { return }
        guard viewModel.openRecordingSong() else { return }
        oneLinersCoverPresented = false
        viewModel.showProjectsSheet = false
        viewModel.showTemplatesSheet = false
        viewModel.showSettingsSheet = false
    }

    private func presentOneLinersIfRequested() {
        let step = Self.oneLinersCoverStep(
            handler: OneLinerRouter.shared.handler(screenPresented: oneLinersCoverPresented),
            restoreOfferShown: viewModel.firstRunRestoreOffer != nil,
            sheetShown: viewModel.showProjectsSheet || viewModel.showTemplatesSheet || viewModel.showSettingsSheet
        )
        switch step {
        case .present:
            oneLinersCoverPresented = true
        case .closeSheetsFirst:
            viewModel.showProjectsSheet = false
            viewModel.showTemplatesSheet = false
            viewModel.showSettingsSheet = false
            // shortcut: a fixed wait for the sheet to finish closing; a presentation started sooner is refused.
            Task {
                try? await Task.sleep(for: .milliseconds(600))
                presentOneLinersIfRequested()
            }
        case .wait, .none:
            break
        }
    }
}

#Preview {
    ContentView()
        .environmentObject(EditorViewModel())
        .modelContainer(for: [SongProject.self, TrashedSongProject.self, SyncDeletionRecord.self, SyncRecordingDeletion.self, Recording.self, OneLiner.self, TrashedOneLiner.self], inMemory: true)
}
#endif
