import SwiftUI
import SwiftData
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif
import UniformTypeIdentifiers

func compactEditorStatsText(wordCount: Int, syllableCount: Int) -> String {
    "\(wordCount)w · \(syllableCount)s"
}

/// Shared with the drawer toast and the Backup row, which mirror the save indicator's 80%.
enum EditorViewConstants {
    enum UnBlockChrome {
        static let expandedButtonWidth: CGFloat = 136
        static let expandedWordmarkWidth: CGFloat = 76
        static let transitionScale: CGFloat = 0.92
        static let surfaceFallbackOpacity: Double = 0.35
    }

    enum AssistantSheet {
        static let dragMinimumDistance: CGFloat = 8
        static let closeThresholdMinimum: CGFloat = 96
        static let closeThresholdMaximum: CGFloat = 180
        static let closeThresholdHeightRatio: CGFloat = 0.18
        static let backSwipeMinimumDistance: CGFloat = 18
        static let backSwipeStartX: CGFloat = 32
        static let backSwipeTranslation: CGFloat = 60
        static let restingOffset: CGFloat = 0
        static let grabberOpacity: Double = 0.45
    }

    enum EditorLayout {
        static let lyricsMinimumHeight: CGFloat = 400
        static let stackSpacing: CGFloat = 0
        static let accessoryZIndex: Double = 1.5
        static let floatingButtonZIndex: Double = 1
        static let assistantSheetZIndex: Double = 2
        static let noAccessoryHeight: CGFloat = 0
        static let noSelectionAvoidanceInset: CGFloat = 0
    }

    enum Keyboard {
        static let hiddenHeight: CGFloat = 0
    }

    enum TopBar {
        static let saveProgressScale: CGFloat = 0.6
        static let savedStatusOpacity: Double = 0.8
        static let disabledExportOpacity: Double = 0.4
        static let enabledExportOpacity: Double = 1.0
    }

    enum InsertionHighlight {
        /// How long "Use line" keeps its mark before it dries into the page (PARITY: Android holds the same).
        static let holdDuration: TimeInterval = 2.0
    }

    enum ControlChrome {
        static let iconSize: CGFloat = 17
    }

    enum RewriteReview {
        static let progressScale: CGFloat = 0.72
        static let statusMinimumScale: CGFloat = 0.82
        static let actionButtonMinWidth: CGFloat = 72
        static let statusLineLimit = 1
        static let noTopInset: CGFloat = 0
    }

    enum Wordmark {
        static let verticalSpacing: CGFloat = 1
        static let underlineWidth: CGFloat = 58
        static let underlineHeight: CGFloat = 5
    }

    enum Scribble {
        static let start = CGPoint(x: 0, y: 0.55)
        static let firstPeak = CGPoint(x: 0.18, y: 0.25)
        static let centerDip = CGPoint(x: 0.42, y: 0.78)
        static let secondPeak = CGPoint(x: 0.68, y: 0.28)
        static let end = CGPoint(x: 1, y: 0.58)
        static let strokeOpacity: Double = 0.9
        static let strokeWidth: CGFloat = 1.2

        static func point(_ unitPoint: CGPoint, in size: CGSize) -> CGPoint {
            CGPoint(x: size.width * unitPoint.x, y: size.height * unitPoint.y)
        }
    }
}

#if !os(macOS)
/// A menu bar action run by the focused editor window. Equal per editor, so
/// the closure is not re-published on every update.
struct EditorMenuAction: Equatable {
    let editorID: UUID
    let perform: () -> Void

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.editorID == rhs.editorID }
}

extension FocusedValues {
    /// The menu bar's Song › UnBlock for the focused editor window.
    @Entry var focusModeAction: EditorMenuAction?
    @Entry var unblockAction: EditorMenuAction?
}

#endif

/// The tablet assistant's two places: the writer's show/hide choice for the
/// inline column, and the bottom panel used below the side-column width.
struct TabletAssistantVisibility: Equatable {
    var inlineColumn: Bool
    var sheet: Bool

    /// Reaching the side-column width closes the panel and keeps the choice.
    func crossing(toSideColumns sideColumns: Bool) -> Self {
        sideColumns ? Self(inlineColumn: inlineColumn, sheet: false) : self
    }
}

// The iPhone and iPad editor. The Mac window is `MacWorkspaceView`.
#if !os(macOS)
struct EditorView: View {
    @EnvironmentObject private var viewModel: EditorViewModel
    @Environment(\.modelContext) private var modelContext
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.appAppearanceStyle) private var appearance
    @State private var writingScrollPosition = ScrollPosition(y: 0)
    @State private var restoringScroll = false
    @State private var keyboardIsVisible = false
    @State private var keyboardHeight: CGFloat = EditorViewConstants.Keyboard.hiddenHeight
    @State private var assistantSheetDragOffset: CGFloat = EditorViewConstants.AssistantSheet.restingOffset
    @State private var assistantSheetIsDismissing = false
    @State private var assistantSheetLifecycleTask: Task<Void, Never>?
    @State private var recordingSong: SongRecordingTarget?
    /// The mic was tapped while another song's take records: name it, with Open and Stop.
    private struct RecordingElsewhereToastTarget: Equatable {
        let projectId: String
        let songTitle: String
    }

    @State private var recordingElsewhereToastTarget: RecordingElsewhereToastTarget?
    @State private var recordingReviewToast: RecordingReviewToast?
    /// The review card's name field, kept here so the scrim's save keeps what was typed.
    @State private var recordingReviewName = ""
    @State private var projectDrawerOpen: Bool = false
    @State private var lyricsEditorIsFocused = false
    /// The song open whose title field holds focus. Keyed by the open token
    /// because SwiftUI does not learn that the lyrics text view took the focus:
    /// a stale value never matches the next open's re-created title field.
    @FocusState private var titleFocusedOpen: EditorViewModel.EditorOpen?
    /// The New Song open whose title focus has already been granted, so a
    /// re-created editor does not raise the keyboard again.
    @State private var focusedNewSongOpen: EditorViewModel.EditorOpen?
    @State private var rewriteAccessoryHeight: CGFloat = EditorViewConstants.EditorLayout.noAccessoryHeight
    @State private var topBarHeight: CGFloat = EditorViewConstants.RewriteReview.noTopInset
    @AppStorage(DominantHand.storageKey) private var dominantHandRawValue = DominantHand.right.rawValue
    @Environment(\.layoutDirection) private var layoutDirection
    @State private var inlineAssistantVisible = true
    @State private var isFocusMode = false
    @State private var menuActionID = UUID()
    /// Starts unbounded so a full-screen iPad never flashes the single column.
    @State private var windowWidth: CGFloat = .infinity

    var body: some View {
        Group {
            // Split by size class only: crossing the side-column width keeps
            // the same editor subtree, so the lyric view keeps focus and scroll.
            if horizontalSizeClass == .regular {
                iPadLayout
            } else {
                iPhoneLayout
            }
        }
        .onGeometryChange(for: CGFloat.self, of: \.size.width) { windowWidth = $0 }
        .dropDestination(for: URL.self) { urls, _ in
            viewModel.importDroppedFiles(urls) { viewModel.errorMessage = $0 }
        }
        .focusedSceneValue(\.focusModeAction, EditorMenuAction(editorID: menuActionID) { isFocusMode.toggle() })
        .focusedSceneValue(\.unblockAction, EditorMenuAction(editorID: menuActionID, perform: showAssistantAndGetSuggestions))
        .onChange(of: usesSideColumns, initial: true) { _, sideColumns in
            guard sideColumns else { return }
            // The sheet belongs to the single-column width. Drop a pending
            // presentation and close an open sheet; the writer's choice to
            // show or hide the inline column stands.
            assistantSheetLifecycleTask?.cancel()
            assistantSheetIsDismissing = false
            let next = TabletAssistantVisibility(
                inlineColumn: inlineAssistantVisible,
                sheet: viewModel.showAssistantSheet
            ).crossing(toSideColumns: true)
            if viewModel.showAssistantSheet != next.sheet { viewModel.showAssistantSheet = next.sheet }
        }
        .foregroundStyle(appearance.palette.primaryInk)
        // The drawer covers the editor; keep VoiceOver inside the drawer.
        .accessibilityHidden(projectDrawerOpen)
        .background {
            AppWritingBackground()
        }
        .overlay {
            if projectDrawerOpen {
                ProjectsDrawerView(isPresented: $projectDrawerOpen)
            }
        }
        // A stopped take opens its review card over everything, growing out of the cluster.
        .overlay { recordingReviewLayer }
        // Only a take held by an interruption (or the notice that one ended it) shows a
        // bar; otherwise the editor or the Live Activity carries the take.
        .voiceMemoRecordingBar()
        .onChange(of: viewModel.recordingSongOpenCount) { _, _ in
            projectDrawerOpen = false
            recordingSong = nil
            isFocusMode = false
        }
        .onAppear {
            viewModel.modelContext = modelContext
            if viewModel.showAssistantSheet {
                assistantSheetDragOffset = EditorViewConstants.AssistantSheet.restingOffset
            }
        }
        .modifier(EditorSheetsModifier(recordingSong: $recordingSong))
    }

    // MARK: - iPad Layout (split view)

    private var iPadLayout: some View {
        trackingAssistantSheet(HStack(spacing: EditorViewConstants.EditorLayout.stackSpacing) {
            // Editor column
            ZStack(alignment: .bottom) {
                editorScrollView
                    .safeAreaInset(edge: .top, spacing: EditorViewConstants.EditorLayout.stackSpacing) {
                        topBar
                    }
                    .safeAreaInset(edge: .bottom, spacing: EditorViewConstants.EditorLayout.stackSpacing) {
                        rewriteAccessoryBar
                            .padding(.horizontal, RhymeAITokens.Spacing.md)
                            .padding(.bottom, RhymeAITokens.Spacing.sm)
                    }
                    .allowsHitTesting(!assistantSheetIsActive)
                    .accessibilityHidden(assistantSheetIsActive)

                iPadEditorActions
                    // Scoped to the floating actions: on the row it also animated
                    // the inline assistant column, reflowing the lyrics on Focus.
                    .rhymeAnimation(RhymeAITokens.Motion.state, value: editorActionsVisible)
                    .zIndex(EditorViewConstants.EditorLayout.floatingButtonZIndex)
            }
            .frame(maxWidth: .infinity)

            if inlineAssistantIsOpen {
                // Runs under the status bar and home indicator, where the assistant's
                // header surface already extends, so the column seam never breaks.
                Divider()
                    .ignoresSafeArea(.container, edges: .vertical)

                AssistantPanelView(
                    isInline: true,
                    onDismiss: hideInlineAssistant
                )
                .containerRelativeFrame(.horizontal) { windowWidth, _ in
                    RhymeAITokens.Layout.sideColumnWidth(for: windowWidth)
                }
                .transition(.opacity)
            }
        }
        // Below the side-column width the assistant is the bottom panel,
        // over the same editor column.
        .overlay {
            if !usesSideColumns {
                assistantSheetOverlay
            }
        }
        .rhymeAnimation(assistantSheetTransitionAnimation, value: viewModel.showAssistantSheet))
    }

    // MARK: - iPhone Layout (FAB + sheet)

    private var iPhoneLayout: some View {
        trackingAssistantSheet(ZStack(alignment: .bottom) {
            AppWritingBackground()

            editorScrollView
                .padding(.bottom, Self.viewportBottomPadding(keyboardVisible: keyboardIsVisible, keyboardHeight: keyboardHeight))
                .safeAreaInset(edge: .top, spacing: EditorViewConstants.EditorLayout.stackSpacing) {
                    topBar
                        .onGeometryChange(for: CGFloat.self, of: \.size.height) { topBarHeight = $0 }
                }
                .allowsHitTesting(!assistantSheetIsActive)
                .accessibilityHidden(assistantSheetIsActive)

            rewriteAccessoryBar
                // Bounds an error bar that can scroll to the space below the toolbar; other bars keep their layout.
                .padding(.top, InlineRewriteReviewBar.scrollsError(viewModel.rewriteError, at: dynamicTypeSize) ? topBarHeight + RhymeAITokens.Spacing.xs : EditorViewConstants.RewriteReview.noTopInset)
                .padding(.horizontal, RhymeAITokens.Spacing.md)
                .padding(.bottom, keyboardIsVisible ? keyboardHeight + RhymeAITokens.Spacing.xs : RhymeAITokens.Spacing.sm)
                .zIndex(EditorViewConstants.EditorLayout.accessoryZIndex)

            assistantFloatingButton
                .zIndex(EditorViewConstants.EditorLayout.floatingButtonZIndex)

            assistantSheetOverlay
                .zIndex(EditorViewConstants.EditorLayout.assistantSheetZIndex)
        }
        .rhymeAnimation(assistantSheetTransitionAnimation, value: viewModel.showAssistantSheet)
        .rhymeAnimation(RhymeAITokens.Motion.state, value: editorActionsVisible)
        .ignoresSafeArea(.keyboard, edges: .bottom))
        .simultaneousGesture(assistantBackSwipeGesture, including: assistantSheetIsActive ? .all : .subviews)
    }

    /// Keyboard and lifecycle tracking for the assistant sheet, shared by the
    /// compact layout and the regular layout below the side-column width.
    private func trackingAssistantSheet(_ content: some View) -> some View {
        content
            #if canImport(UIKit)
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { notification in
                if let frame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect {
                    keyboardHeight = frame.height
                }
                keyboardIsVisible = true
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
                keyboardIsVisible = false
                keyboardHeight = EditorViewConstants.Keyboard.hiddenHeight
            }
            #endif
            .onChange(of: viewModel.showAssistantSheet) { _, isPresented in
                if isPresented {
                    assistantSheetLifecycleTask?.cancel()
                    assistantSheetIsDismissing = false
                    assistantSheetDragOffset = EditorViewConstants.AssistantSheet.restingOffset
                } else if !assistantSheetIsDismissing {
                    holdAssistantDismissalGate()
                }
            }
    }

    private var assistantModalOpen: Bool {
        viewModel.showSettingsSheet ||
            viewModel.showExportSheet ||
            viewModel.showNotebook ||
            viewModel.showInspector ||
            viewModel.showProjectsSheet ||
            viewModel.showTemplatesSheet ||
            viewModel.showOneLinersSheet ||
            viewModel.firstRunRestoreOffer != nil ||
            viewModel.cloudAISharingRequest != nil ||
            recordingSong != nil ||
            projectDrawerOpen
    }

    private var assistantSheetIsActive: Bool {
        guard !usesSideColumns else { return false }
        return viewModel.showAssistantSheet || assistantSheetIsDismissing
    }

    private var assistantSheetTransitionAnimation: Animation {
        viewModel.showAssistantSheet ? RhymeAITokens.Motion.presentation : RhymeAITokens.Motion.dismiss
    }

    private var editorActionsVisible: Bool {
        !isFocusMode && viewModel.insertionFeedbackID == nil && !assistantSheetIsActive &&
            !assistantModalOpen &&
            !viewModel.hasActiveRewrite &&
            !shouldShowRewriteChipBar
    }

    private var historyControlsVisible: Bool {
        !assistantSheetIsActive && !assistantModalOpen && !viewModel.hasActiveRewrite
            && !shouldShowRewriteChipBar && !isRecordingCurrentSong
    }

    /// A take is recording into the open song, so its recording glow is on screen.
    private var isRecordingCurrentSong: Bool {
        Self.isRecordingCurrentSong(
            isRecording: viewModel.voiceMemoService.isRecording,
            recordingProjectId: viewModel.voiceMemoService.recordingProjectId,
            currentProjectId: viewModel.currentProjectId
        )
    }

    static func isRecordingCurrentSong(isRecording: Bool, recordingProjectId: String?, currentProjectId: String?) -> Bool {
        FloatingMicButton.recordingState(isRecording: isRecording, recordingProjectId: recordingProjectId, projectId: currentProjectId) == .recordingHere
    }

    private var usesCompactControlChrome: Bool {
        horizontalSizeClass == .compact && dynamicTypeSize.isAccessibilitySize
    }

    @ViewBuilder
    private var iPadEditorActions: some View {
        if editorActionsVisible {
            VStack {
                Spacer()
                editorActionCluster
                    .frame(maxWidth: .infinity, alignment: clusterOnLeadingEdge ? .leading : .trailing)
                .padding(.horizontal, RhymeAITokens.Spacing.md)
                .padding(.bottom, RhymeAITokens.Spacing.md)
            }
            .transition(reduceMotion ? .opacity : .scale(scale: EditorViewConstants.UnBlockChrome.transitionScale, anchor: dominantHand.clusterAnchor(in: layoutDirection)).combined(with: .opacity))
        }
    }

    @ViewBuilder
    private var assistantFloatingButton: some View {
        // Hidden when the assistant sheet is up, a modal is up, or an inline
        // rewrite is being reviewed. It also yields to the selection rewrite
        // bar: on iPhone both are anchored to the bottom, so the FAB would
        // otherwise show through behind the chip bar. (Android keeps its FAB up
        // during selection because its bottom-end FAB and centered chip bar do
        // not overlap.) Keyboard does NOT hide the button — it rides above it.
        // The mic button shares this exact condition so both appear/disappear together.
        if editorActionsVisible {
            VStack {
                Spacer()
                editorActionCluster
                    .frame(maxWidth: .infinity, alignment: clusterOnLeadingEdge ? .leading : .trailing)
                .padding(.horizontal, RhymeAITokens.Spacing.md)
                .padding(.bottom, keyboardIsVisible
                         ? keyboardHeight + RhymeAITokens.Spacing.sm
                         : RhymeAITokens.Spacing.md)
            }
            .transition(reduceMotion ? .opacity : .scale(scale: EditorViewConstants.UnBlockChrome.transitionScale, anchor: dominantHand.clusterAnchor(in: layoutDirection)).combined(with: .opacity))
        }
    }

    static func viewportBottomPadding(keyboardVisible: Bool, keyboardHeight: CGFloat) -> CGFloat {
        keyboardVisible ? keyboardHeight : 0
    }

    static func iPadFloatingActionClearance(actionsVisible: Bool, isAccessibilitySize: Bool) -> CGFloat {
        guard actionsVisible else { return 0 }
        let actionHeight: CGFloat = isAccessibilitySize ? 96 : RhymeAITokens.Touch.comfortable
        return actionHeight + RhymeAITokens.Spacing.md + RhymeAITokens.Spacing.sm
    }

    static func iPhoneFloatingActionClearance(actionsVisible: Bool, keyboardVisible: Bool) -> CGFloat {
        guard actionsVisible else { return 0 }
        let actionBottomSpacing = keyboardVisible ? RhymeAITokens.Spacing.sm : RhymeAITokens.Spacing.md
        return actionBottomSpacing + RhymeAITokens.Touch.comfortable + RhymeAITokens.Spacing.sm
    }

    private var activeFloatingActionClearance: CGFloat {
        if horizontalSizeClass == .regular {
            return Self.iPadFloatingActionClearance(
                actionsVisible: editorActionsVisible,
                isAccessibilitySize: dynamicTypeSize.isAccessibilitySize
            )
        } else {
            return Self.iPhoneFloatingActionClearance(
                actionsVisible: editorActionsVisible,
                keyboardVisible: keyboardIsVisible
            )
        }
    }

    private var dominantHand: DominantHand { DominantHand.resolve(dominantHandRawValue) }

    /// The dominant hand's physical edge, as a semantic edge for this layout direction.
    private var clusterOnLeadingEdge: Bool { dominantHand.usesLeadingEdge(in: layoutDirection) }

    private var activeRecordingElsewhereTarget: RecordingElsewhereToastTarget? {
        guard let target = recordingElsewhereToastTarget,
              RecordingElsewhereToastPolicy.matchesActiveRecording(
                  toastProjectId: target.projectId,
                  isRecording: viewModel.voiceMemoService.isRecording,
                  activeProjectId: viewModel.voiceMemoService.recordingProjectId,
                  currentProjectId: viewModel.currentProjectId
              ) else {
            return nil
        }
        return target
    }

    /// The round mic sits outermost at the dominant hand's edge, UnBlock inside it.
    private var editorActionCluster: some View {
        VStack(alignment: clusterOnLeadingEdge ? .leading : .trailing, spacing: RhymeAITokens.Spacing.sm) {
            if let target = activeRecordingElsewhereTarget {
                recordingElsewhereToast(target: target)
                    .transition(.opacity)
            }
            HStack(spacing: RhymeAITokens.Spacing.sm) {
                if clusterOnLeadingEdge {
                    micButton
                    unblockButton
                } else {
                    unblockButton
                    micButton
                }
            }
            .dynamicTypeSize(usesCompactControlChrome ? .large : dynamicTypeSize)
        }
        .rhymeAnimation(RhymeAITokens.Motion.state, value: activeRecordingElsewhereTarget != nil)
        // The take ended (or moved here): clear any stale toast state at once.
        .onChange(of: viewModel.voiceMemoService.isRecording) { _, isRecording in
            if !isRecording { recordingElsewhereToastTarget = nil }
        }
        .onChange(of: viewModel.voiceMemoService.recordingProjectId) { _, activeId in
            if let target = recordingElsewhereToastTarget,
               !RecordingElsewhereToastPolicy.matchesActiveRecording(
                   toastProjectId: target.projectId,
                   isRecording: viewModel.voiceMemoService.isRecording,
                   activeProjectId: activeId,
                   currentProjectId: viewModel.currentProjectId
               ) {
                recordingElsewhereToastTarget = nil
            }
        }
        .onChange(of: viewModel.currentProjectId) { _, currentId in
            if let target = recordingElsewhereToastTarget,
               !RecordingElsewhereToastPolicy.matchesActiveRecording(
                   toastProjectId: target.projectId,
                   isRecording: viewModel.voiceMemoService.isRecording,
                   activeProjectId: viewModel.voiceMemoService.recordingProjectId,
                   currentProjectId: currentId
               ) {
                recordingElsewhereToastTarget = nil
            }
        }
    }

    // MARK: - Recording review

    /// The design's grow-out-of-the-pill entrance (420 ms settle) and 160 ms exit.
    private var recordingReviewTransition: AnyTransition {
        let anchor = UnitPoint(x: clusterOnLeadingEdge ? 0.2 : 0.8, y: 1)
        let insertion: AnyTransition = reduceMotion
            ? .opacity
            : .scale(scale: 0.86, anchor: anchor).combined(with: .offset(y: 24)).combined(with: .opacity)
        let removal: AnyTransition = reduceMotion
            ? .opacity
            : .scale(scale: 0.86, anchor: anchor).combined(with: .offset(y: 24)).combined(with: .opacity)
        return .asymmetric(
            insertion: insertion.animation(UnBlockOdometer.settle(duration: RhymeAITokens.Motion.settleDuration)),
            removal: removal.animation(UnBlockOdometer.exit(duration: RhymeAITokens.Motion.feedbackDuration))
        )
    }

    /// The card sits just above the UnBlock + mic cluster.
    private var recordingReviewBottomInset: CGFloat {
        (keyboardIsVisible ? keyboardHeight + RhymeAITokens.Spacing.sm : RhymeAITokens.Spacing.md)
            + RhymeAITokens.Touch.comfortable + RhymeAITokens.Spacing.sm
    }

    @ViewBuilder
    private var recordingReviewLayer: some View {
        let service = viewModel.voiceMemoService
        ZStack(alignment: .bottom) {
            if let review = service.pendingReview {
                RecordingReviewColors(palette: appearance.palette).scrim
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture { saveRecordingReview(name: recordingReviewName) }
                    .accessibilityHidden(true)
                    .transition(.opacity.animation(.easeInOut(duration: RhymeAITokens.Motion.stateDuration)))

                RecordingReviewCard(
                    snapshot: review,
                    songTitle: viewModel.recordingSongTitle(for: review.projectId),
                    service: service,
                    onSave: { saveRecordingReview(name: $0) },
                    onDelete: { deleteRecordingReview(name: $0) },
                    name: $recordingReviewName
                )
                .id(review.id)
                .padding(.horizontal, RhymeAITokens.Spacing.sm)
                .padding(.bottom, recordingReviewBottomInset)
                .frame(maxWidth: .infinity, alignment: clusterOnLeadingEdge ? .leading : .trailing)
                .transition(recordingReviewTransition)
            }

            if let toast = recordingReviewToast {
                RecordingReviewToastView(toast: toast) { undoRecordingReviewDelete() }
                    .padding(.horizontal, RhymeAITokens.Spacing.lg)
                    .padding(.bottom, recordingReviewBottomInset)
                    .frame(maxWidth: .infinity)
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 8)))
                    .task(id: toast.id) {
                        AccessibilityNotification.Announcement(toast.message).post()
                        let seconds = toast.duration(voiceOverRunning: EditorSheetsModifier.isVoiceOverRunning)
                        try? await Task.sleep(for: .seconds(seconds))
                        guard !Task.isCancelled, recordingReviewToast?.id == toast.id else { return }
                        withRhymeAnimation(RhymeAITokens.Motion.state, reduceMotion: reduceMotion) {
                            recordingReviewToast = nil
                        }
                        if toast.kind == .deleted { service.forgetDeletedReview() }
                    }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .rhymeAnimation(UnBlockOdometer.settle(), value: recordingReviewToast?.id)
        .onChange(of: service.pendingReview?.id, initial: true) { _, _ in
            recordingReviewName = service.pendingReview?.name ?? ""
        }
    }

    private func saveRecordingReview(name: String) {
        let service = viewModel.voiceMemoService
        guard let review = service.pendingReview, let saved = service.saveReview(name: name) else { return }
        recordingReviewToast = .saved(name: saved, songTitle: viewModel.recordingSongTitle(for: review.projectId))
    }

    private func deleteRecordingReview(name: String) {
        let service = viewModel.voiceMemoService
        guard service.deleteReview(name: name), let deleted = service.deletedReview else { return }
        recordingReviewToast = .deleted(name: deleted.snapshot.name)
    }

    private func undoRecordingReviewDelete() {
        recordingReviewToast = nil
        viewModel.voiceMemoService.undoDeletedReview()
    }

    private var micButton: some View {
        FloatingMicButton(
            service: viewModel.voiceMemoService,
            projectId: viewModel.currentProjectId,
            recordingSongTitle: { viewModel.recordingSongTitle(for: $0) },
            ensureProjectId: { viewModel.ensureProjectForRecording() },
            onRecordingElsewhereTap: {
                guard viewModel.voiceMemoService.isRecording,
                      let projectId = viewModel.voiceMemoService.recordingProjectId,
                      projectId != viewModel.currentProjectId else {
                    recordingElsewhereToastTarget = nil
                    return
                }
                if recordingElsewhereToastTarget?.projectId == projectId {
                    recordingElsewhereToastTarget = nil
                } else {
                    recordingElsewhereToastTarget = RecordingElsewhereToastTarget(
                        projectId: projectId,
                        songTitle: viewModel.recordingSongTitle(for: projectId)
                    )
                }
            }
        )
    }

    /// 'Recording in "<Song>"' with Open (go to that song) and Stop (stop and save
    /// the take). The recording glow stays on the recording song's own editor.
    private func recordingElsewhereToast(target: RecordingElsewhereToastTarget) -> some View {
        HStack(spacing: RhymeAITokens.Spacing.xs) {
            Image(systemName: "record.circle")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(appearance.palette.recording)
                .accessibilityHidden(true)
            Text(FloatingMicButton.recordingElsewhereMessage(songTitle: target.songTitle))
                .font(.subheadline)
                .foregroundStyle(appearance.palette.primaryInk)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 4 : 2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: RhymeAITokens.Spacing.xs)
            toastAction("Open") {
                let matches = RecordingElsewhereToastPolicy.matchesActiveRecording(
                    toastProjectId: target.projectId,
                    isRecording: viewModel.voiceMemoService.isRecording,
                    activeProjectId: viewModel.voiceMemoService.recordingProjectId,
                    currentProjectId: viewModel.currentProjectId
                )
                recordingElsewhereToastTarget = nil
                if matches {
                    _ = viewModel.openRecordingSong()
                }
            }
            .accessibilityIdentifier("recordingElsewhereOpen")
            toastAction("Stop") {
                let matches = RecordingElsewhereToastPolicy.matchesActiveRecording(
                    toastProjectId: target.projectId,
                    isRecording: viewModel.voiceMemoService.isRecording,
                    activeProjectId: viewModel.voiceMemoService.recordingProjectId,
                    currentProjectId: viewModel.currentProjectId
                )
                recordingElsewhereToastTarget = nil
                if matches {
                    viewModel.voiceMemoService.stopRecording()
                }
            }
            .accessibilityHint("Stops and saves the take")
            .accessibilityIdentifier("recordingElsewhereStop")
            Button {
                recordingElsewhereToastTarget = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(appearance.palette.secondaryInk)
                    .frame(width: RhymeAITokens.Touch.minimum, height: RhymeAITokens.Touch.minimum)
            }
            .buttonStyle(.rhymePress)
            .accessibilityLabel("Dismiss")
        }
        .padding(.leading, RhymeAITokens.Spacing.md)
        .padding(.trailing, RhymeAITokens.Spacing.xxs)
        .padding(.vertical, RhymeAITokens.Spacing.xxs)
        .frame(minHeight: RhymeAITokens.Touch.minimum)
        .frame(maxWidth: RhymeAITokens.Layout.assistantReadableWidth)
        .liquidGlassSurface(cornerRadius: RhymeAITokens.Radius.lg)
        .toastShadow()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("recordingElsewhereToast")
        // Calm: leaves on its own after 6s unless VoiceOver needs time to reach its buttons.
        .task(id: target) {
            guard RecordingElsewhereToastPolicy.shouldAutoDismiss(isVoiceOverRunning: EditorSheetsModifier.isVoiceOverRunning) else {
                return
            }
            try? await Task.sleep(nanoseconds: 6_000_000_000)
            guard !Task.isCancelled, recordingElsewhereToastTarget == target else { return }
            recordingElsewhereToastTarget = nil
        }
        .onAppear {
            AccessibilityNotification.Announcement(FloatingMicButton.recordingElsewhereMessage(songTitle: target.songTitle)).post()
        }
    }

    private func toastAction(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(appearance.palette.action)
                .frame(minWidth: RhymeAITokens.Touch.minimum, minHeight: RhymeAITokens.Touch.minimum)
        }
        .buttonStyle(.rhymePress)
    }

    private var unblockButton: some View {
        EditorUnBlockButton(
            service: viewModel.voiceMemoService,
            isRecordingCurrentSong: isRecordingCurrentSong,
            inlineAssistantIsOpen: inlineAssistantIsOpen,
            usesCompactControlChrome: usesCompactControlChrome,
            flexibleWordmark: horizontalSizeClass == .regular && dynamicTypeSize.isAccessibilitySize,
            presentAssistant: presentAssistant
        )
    }

    private var inlineAssistantIsOpen: Bool {
        inlineAssistantVisible && usesSideColumns && !isFocusMode
    }

    /// Regular width with room for a side column beside a usable editor
    /// (`RhymeAITokens.Layout.fitsSideColumn`); narrower regular windows
    /// get the single-column editor and the assistant sheet.
    private var usesSideColumns: Bool {
        horizontalSizeClass == .regular && RhymeAITokens.Layout.fitsSideColumn(windowWidth: windowWidth)
    }

    @ViewBuilder
    private var assistantSheetOverlay: some View {
        GeometryReader { proxy in
            if viewModel.showAssistantSheet {
                // The sheet ignores the safe area, so the panel's top bar
                // includes the status-bar inset and its pinned action clears
                // the keyboard or home indicator.
                AssistantPanelView(
                    bottomInset: keyboardIsVisible ? keyboardHeight : proxy.safeAreaInsets.bottom,
                    topHandle: AnyView(
                        assistantSheetDragHandle(sheetHeight: proxy.size.height)
                            .padding(.top, proxy.safeAreaInsets.top)
                    ),
                    onDismiss: dismissAssistantSheetWithAnimation
                )
                // The proxy reports the safe-area size, but the sheet covers
                // the whole screen: without the insets its content stopped
                // short of the bottom edge by their combined height.
                .frame(
                    width: proxy.size.width,
                    height: proxy.size.height + proxy.safeAreaInsets.top + proxy.safeAreaInsets.bottom,
                    alignment: .top
                )
                .background(appearance.palette.canvas)
                .offset(y: assistantSheetDragOffset)
                .transition(reduceMotion ? .opacity : .move(edge: .bottom))
                .ignoresSafeArea()
            }
        }
    }

    private func assistantSheetDragHandle(sheetHeight: CGFloat) -> some View {
        Rectangle()
            .fill(Color.clear)
            .frame(height: RhymeAITokens.Layout.assistantSheetHandleArea)
            .overlay {
                Capsule()
                    .fill(.secondary.opacity(EditorViewConstants.AssistantSheet.grabberOpacity))
                    .frame(width: RhymeAITokens.Layout.assistantSheetHandleWidth, height: RhymeAITokens.Layout.assistantSheetHandleHeight)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: EditorViewConstants.AssistantSheet.dragMinimumDistance, coordinateSpace: .global)
                    .onChanged { value in
                        assistantSheetDragOffset = min(max(EditorViewConstants.AssistantSheet.restingOffset, value.translation.height), sheetHeight)
                    }
                    .onEnded { value in
                        settleAssistantSheetDrag(
                            translation: value.translation.height,
                            predictedTranslation: value.predictedEndTranslation.height,
                            sheetHeight: sheetHeight
                        )
                    }
            )
            .accessibilityLabel("Dismiss Assistant")
            .accessibilityIdentifier("assistantSheetGrabber")
    }

    private func settleAssistantSheetDrag(
        translation: CGFloat,
        predictedTranslation: CGFloat,
        sheetHeight: CGFloat
    ) {
        let dragDistance = max(EditorViewConstants.AssistantSheet.restingOffset, translation)
        let projectedDistance = max(EditorViewConstants.AssistantSheet.restingOffset, predictedTranslation)
        // Gesture threshold — tuned by feel, not derived from the φ scale.
        let closeThreshold = min(EditorViewConstants.AssistantSheet.closeThresholdMaximum, max(EditorViewConstants.AssistantSheet.closeThresholdMinimum, sheetHeight * EditorViewConstants.AssistantSheet.closeThresholdHeightRatio))

        if dragDistance >= closeThreshold || projectedDistance >= closeThreshold {
            dismissAssistantSheetWithAnimation()
        } else {
            withRhymeAnimation(RhymeAITokens.Motion.settle, reduceMotion: reduceMotion) {
                assistantSheetDragOffset = EditorViewConstants.AssistantSheet.restingOffset
            }
        }
    }

    private var assistantBackSwipeGesture: some Gesture {
        // Gesture thresholds — tuned for back-swipe feel, intentionally off the φ scale.
        DragGesture(minimumDistance: EditorViewConstants.AssistantSheet.backSwipeMinimumDistance, coordinateSpace: .local)
            .onEnded { value in
                guard assistantSheetIsActive else { return }
                guard value.startLocation.x <= EditorViewConstants.AssistantSheet.backSwipeStartX else { return }
                guard value.translation.width > EditorViewConstants.AssistantSheet.backSwipeTranslation else { return }
                guard abs(value.translation.width) > abs(value.translation.height) else { return }

                dismissAssistantSheetWithAnimation()
            }
    }

    private func presentAssistantSheet() {
        dismissKeyboard()
        assistantSheetLifecycleTask?.cancel()

        if keyboardIsVisible {
            assistantSheetLifecycleTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: UInt64(RhymeAITokens.Motion.stateDuration * 1_000_000_000))
                // The window may have widened to the side-column width meanwhile.
                guard !Task.isCancelled, !usesSideColumns else { return }
                showAssistantSheetWithAnimation()
            }
        } else {
            showAssistantSheetWithAnimation()
        }
    }

    private func presentAssistant() {
        if usesSideColumns {
            withRhymeAnimation(inlineAssistantVisible ? RhymeAITokens.Motion.dismiss : RhymeAITokens.Motion.presentation, reduceMotion: reduceMotion) {
                inlineAssistantVisible.toggle()
            }
            AccessibilityNotification.Announcement(inlineAssistantVisible ? "Assistant shown" : "Assistant hidden").post()
        } else {
            presentAssistantSheet()
        }
    }

    /// Song › UnBlock: bring the assistant into view where this width puts it
    /// (side column or bottom panel, leaving Focus), then ask for lines.
    private func showAssistantAndGetSuggestions() {
        if isFocusMode {
            withRhymeAnimation(nil, reduceMotion: reduceMotion) { isFocusMode = false }
        }
        if usesSideColumns {
            if !inlineAssistantVisible { presentAssistant() }
        } else if !viewModel.showAssistantSheet {
            presentAssistantSheet()
        }
        viewModel.getSuggestions()
    }

    private func hideInlineAssistant() {
        withRhymeAnimation(RhymeAITokens.Motion.dismiss, reduceMotion: reduceMotion) {
            inlineAssistantVisible = false
        }
        AccessibilityNotification.Announcement("Assistant hidden").post()
    }

    private func showAssistantSheetWithAnimation() {
        assistantSheetLifecycleTask?.cancel()
        assistantSheetIsDismissing = false
        assistantSheetDragOffset = EditorViewConstants.AssistantSheet.restingOffset
        withRhymeAnimation(RhymeAITokens.Motion.presentation, reduceMotion: reduceMotion) {
            viewModel.showAssistantSheet = true
        }
    }

    private func dismissAssistantSheetWithAnimation() {
        guard viewModel.showAssistantSheet || assistantSheetIsDismissing else { return }
        assistantSheetLifecycleTask?.cancel()
        assistantSheetIsDismissing = true
        withRhymeAnimation(RhymeAITokens.Motion.dismiss, reduceMotion: reduceMotion) {
            viewModel.showAssistantSheet = false
        }
        scheduleAssistantDismissalGateRelease()
    }

    private func holdAssistantDismissalGate() {
        assistantSheetLifecycleTask?.cancel()
        assistantSheetIsDismissing = true
        scheduleAssistantDismissalGateRelease()
    }

    private func scheduleAssistantDismissalGateRelease() {
        if reduceMotion {
            assistantSheetIsDismissing = false
            assistantSheetDragOffset = EditorViewConstants.AssistantSheet.restingOffset
            return
        }

        assistantSheetLifecycleTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(RhymeAITokens.Motion.feedbackDuration * 1_000_000_000))
            guard !Task.isCancelled else { return }
            assistantSheetIsDismissing = false
            assistantSheetDragOffset = EditorViewConstants.AssistantSheet.restingOffset
        }
    }

    // MARK: - Shared Editor Content

    private var rewriteAccessoryBar: some View {
        RewriteAccessoryBar(
            isHidden: assistantSheetIsActive,
            showsChipBar: shouldShowRewriteChipBar,
            height: $rewriteAccessoryHeight
        )
    }

    private var shouldShowRewriteChipBar: Bool {
        RewriteAccessoryBar.showsChipBar(
            viewModel: viewModel,
            isFocusMode: isFocusMode,
            assistantSheetActive: assistantSheetIsActive
        )
    }

    private var editorScrollView: some View {
        EditorWritingColumn(
            isFocusMode: isFocusMode,
            sidePadding: editorSidePadding,
            bottomOverlayHeight: selectionAvoidanceInset,
            floatingActionClearance: activeFloatingActionClearance,
            statsEdge: dominantHand.textEdge(in: layoutDirection),
            lyricsEditorIsFocused: $lyricsEditorIsFocused,
            scrollPosition: $writingScrollPosition,
            focusedNewSongOpen: $focusedNewSongOpen,
            titleFocusedOpen: $titleFocusedOpen
        )
    }

    /// Regular width shares the assistant panel's 34pt section inset.
    private var editorSidePadding: CGFloat {
        horizontalSizeClass == .regular ? RhymeAITokens.Rhythm.section : RhymeAITokens.Spacing.md
    }

    private var selectionAvoidanceInset: CGFloat {
        RewriteAccessoryBar.selectionAvoidanceInset(
            viewModel: viewModel,
            showsChipBar: shouldShowRewriteChipBar,
            accessoryHeight: rewriteAccessoryHeight
        )
    }

    // MARK: - Top Bar

    private var topBar: some View {
        Group {
            if horizontalSizeClass == .regular && dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: RhymeAITokens.Spacing.xxs) {
                    HStack(spacing: RhymeAITokens.Spacing.xxs) {
                        topBarLeading
                        Spacer()
                    }
                    HStack(spacing: RhymeAITokens.Spacing.xxs) {
                        Spacer()
                        topBarTrailing()
                    }
                }
            } else {
                // The Focus words stay on one line; on iPhone a save warning
                // leaves no room for them, so the icon stands in instead. The
                // trailing group is offered all the room the Spacer does not
                // need, so the Focus control is measured against the bar.
                HStack(spacing: RhymeAITokens.Spacing.xxs) {
                    topBarLeading
                    Spacer()
                    topBarTrailing(focusIcon: horizontalSizeClass == .compact && viewModel.saveStatus == .failed)
                        .layoutPriority(1)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, RhymeAITokens.Spacing.xs)
        .padding(.vertical, RhymeAITokens.Spacing.xs)
        .dynamicTypeSize(usesCompactControlChrome ? .large : dynamicTypeSize)
        .frostedBarSurface()
    }

    private var topBarLeading: some View {
        HStack(spacing: RhymeAITokens.Spacing.xxs) {
            Button {
                projectDrawerOpen = true
            } label: {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: EditorViewConstants.ControlChrome.iconSize, weight: .medium))
                    .foregroundStyle(appearance.palette.secondaryInk)
                    .frame(width: RhymeAITokens.Touch.minimum, height: RhymeAITokens.Touch.minimum)
            }
            .accessibilityLabel("Open songs drawer")

            Button {
                dismissKeyboard()
                OneLinerRouter.shared.request(.open)
            } label: {
                Image(systemName: "text.quote")
                    .font(.system(size: EditorViewConstants.ControlChrome.iconSize, weight: .medium))
                    .foregroundStyle(appearance.palette.secondaryInk)
                    .frame(width: RhymeAITokens.Touch.minimum, height: RhymeAITokens.Touch.minimum)
            }
            .accessibilityLabel("One Liners")
            .accessibilityIdentifier("editorOneLinersButton")

            if historyControlsVisible {
                EditorUndoRedoControls(
                    canUndo: viewModel.canUndoLyrics,
                    canRedo: viewModel.canRedoLyrics,
                    onUndo: viewModel.undoLyrics,
                    onRedo: viewModel.redoLyrics
                )
            }

            ZStack(alignment: .leading) {
                // Holds the saving and saved marks' width in every state, so
                // the Focus control's form does not change when one appears.
                ZStack {
                    ProgressView()
                    Image(systemName: "checkmark").font(.caption)
                }
                .hidden()
                if viewModel.saveStatus == .saving {
                    ProgressView()
                        .scaleEffect(EditorViewConstants.TopBar.saveProgressScale)
                        .accessibilityLabel("Saving\u{2026}")
                } else if viewModel.saveStatus == .failed {
                    Button {
                        viewModel.triggerAutoSave()
                    } label: {
                        // The words only fit beside the other toolbar controls
                        // on wide layouts; elsewhere the icon stands alone
                        // rather than wrapping letter by letter.
                        ViewThatFits(in: .horizontal) {
                            Label("Save failed", systemImage: "exclamationmark.triangle.fill")
                                .lineLimit(1)
                            Image(systemName: "exclamationmark.triangle.fill")
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(appearance.palette.error)
                        .frame(minWidth: RhymeAITokens.Touch.minimum, minHeight: RhymeAITokens.Touch.minimum)
                        .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Save failed. Retry saving")
                } else if viewModel.saveStatus == .saved {
                    Image(systemName: "checkmark")
                        .font(.caption)
                        .foregroundStyle(appearance.palette.success.opacity(EditorViewConstants.TopBar.savedStatusOpacity))
                        .accessibilityLabel("Saved")
                }
            }
            .rhymeAnimation(RhymeAITokens.Motion.feedback, value: viewModel.saveStatus)
        }
    }

    private var focusModeIcon: some View {
        Image(systemName: isFocusMode ? "arrow.down.right.and.arrow.up.left" : "viewfinder")
            .font(.system(size: EditorViewConstants.ControlChrome.iconSize, weight: .medium))
            .foregroundStyle(appearance.palette.secondaryInk)
    }

    private func focusLabel(@ViewBuilder _ text: () -> some View) -> some View {
        text()
            .font(.subheadline.weight(.medium))
            .foregroundStyle(appearance.palette.secondaryInk)
            .lineLimit(1)
            .padding(.horizontal, RhymeAITokens.Spacing.xs)
            .fixedSize()
    }

    private func topBarTrailing(focusIcon: Bool = false) -> some View {
        HStack(spacing: RhymeAITokens.Spacing.xxs) {
            Button {
                // Chrome recedes on the state tier. With the inline assistant
                // column showing, Focus resizes the writing column, so it snaps
                // rather than animating the lyrics through a reflow.
                let reflowsLyrics = inlineAssistantVisible && usesSideColumns
                withRhymeAnimation(reflowsLyrics ? nil : RhymeAITokens.Motion.state, reduceMotion: reduceMotion) {
                    isFocusMode.toggle()
                }
            } label: {
                Group {
                    if usesCompactControlChrome || focusIcon {
                        focusModeIcon
                    } else {
                        // The words where "Exit Focus" fits the bar, else the icon,
                        // in both states: the hidden label reserves the wider
                        // title, so with the same neighbouring controls the
                        // choice and the bar do not change when Focus turns on.
                        // The visible one sits against the
                        // trailing icons so the three read as one group.
                        ViewThatFits(in: .horizontal) {
                            focusLabel {
                                ZStack(alignment: .trailing) {
                                    Text("Exit Focus").hidden()
                                    Text(isFocusMode ? "Exit Focus" : "Focus")
                                }
                            }
                            focusModeIcon
                        }
                    }
                }
                .frame(minWidth: RhymeAITokens.Touch.minimum, minHeight: RhymeAITokens.Touch.minimum)
                .contentShape(Rectangle())
            }
            .disabled(viewModel.hasActiveRewrite)
            // The default style, like the drawer and One Liners buttons beside it.
            .accessibilityLabel(isFocusMode ? "Exit Focus" : "Focus")
            .accessibilityValue(isFocusMode ? "On" : "Off")
            .accessibilityHint("Hides analysis and secondary controls while you write")
            .accessibilityIdentifier("focusModeButton")

            HStack(spacing: RhymeAITokens.Spacing.xxs) {
                if !isFocusMode {
                    Menu {
                        Menu("Insert Section", systemImage: "plus") {
                            ForEach(SectionMap.standardLabels, id: \.self) { label in
                                Button(label) { viewModel.insertSection(label) }
                                    .accessibilityIdentifier("sectionMenu\(label.filter(\.isLetter))")
                            }
                        }
                        .disabled(viewModel.hasActiveRewrite)
                        .accessibilityIdentifier("sectionMenuButton")
                        Button("Song Recordings", systemImage: "waveform") {
                            dismissKeyboard()
                            guard let id = viewModel.ensureProjectForRecording() else { return }
                            recordingSong = SongRecordingTarget(id: id, title: viewModel.title.isEmpty ? "Untitled Song" : viewModel.title)
                        }
                        .accessibilityIdentifier("songRecordings")
                        Button("Song Notebook", systemImage: "book.closed") {
                            dismissKeyboard()
                            viewModel.showNotebook = true
                        }
                        if !viewModel.selectedLyrics.isEmpty {
                            Button("Keep Selection", systemImage: "bookmark") {
                                viewModel.keepAlternate(viewModel.selectedLyrics)
                            }
                        }
                        Button("Export", systemImage: "square.and.arrow.up") {
                            dismissKeyboard()
                            viewModel.showExportSheet = true
                        }
                        .disabled(viewModel.lyrics.isEmpty)
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.system(size: EditorViewConstants.ControlChrome.iconSize, weight: .medium))
                            .foregroundStyle(appearance.palette.secondaryInk)
                            .frame(width: RhymeAITokens.Touch.minimum, height: RhymeAITokens.Touch.minimum)
                    }
                    .accessibilityLabel("Song actions")
                    .accessibilityIdentifier("songActionsButton")

                    // Settings
                    Button {
                        dismissKeyboard()
                        viewModel.showSettingsSheet = true
                    } label: {
                        Image(systemName: "gearshape")
                            .font(.system(size: EditorViewConstants.ControlChrome.iconSize, weight: .medium))
                            .foregroundStyle(appearance.palette.secondaryInk)
                            .frame(width: RhymeAITokens.Touch.minimum, height: RhymeAITokens.Touch.minimum)
                    }
                    .accessibilityLabel("Settings")
                    .accessibilityIdentifier("settingsButton")
                }
            }
            .frame(width: RhymeAITokens.Touch.minimum * 2 + RhymeAITokens.Spacing.xxs, height: RhymeAITokens.Touch.minimum)
        }
    }
}
#endif

/// The song whose recordings sheet is open.
struct SongRecordingTarget: Identifiable {
    let id: String
    let title: String
}

// MARK: - Shared editor pieces (iOS editor and Mac workspace)

/// The writing column: title, word/syllable counts and the lyric editor,
/// capped at the reading width and centred.
struct EditorWritingColumn: View {
    @EnvironmentObject private var viewModel: EditorViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.appAppearanceStyle) private var appearance
    let isFocusMode: Bool
    let sidePadding: CGFloat
    let bottomOverlayHeight: CGFloat
    var floatingActionClearance: CGFloat = 0
    /// The counts follow the Dominant hand on iOS; the Mac has no floating chrome.
    var statsEdge: HorizontalAlignment = .leading
    @Binding var lyricsEditorIsFocused: Bool
    @Binding var scrollPosition: ScrollPosition
    /// The New Song open whose title focus has already been granted, so a
    /// re-created editor does not raise the keyboard again.
    @Binding var focusedNewSongOpen: EditorViewModel.EditorOpen?
    /// The song open whose title field holds focus. Keyed by the open token
    /// because SwiftUI does not learn that the lyrics text view took the focus:
    /// a stale value never matches the next open's re-created title field.
    var titleFocusedOpen: FocusState<EditorViewModel.EditorOpen?>.Binding
    /// The Mac sidebar's row selection opened this song: the focus stays in the list,
    /// even when the previous song's lyrics had it.
    var listKeepsFocusOnOpen = false
    @State private var restoringScroll = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: EditorViewConstants.EditorLayout.stackSpacing) {
                // Title Field
                TextField("Song Title\u{2026}", text: $viewModel.title)
                    .font(.system(.largeTitle, design: .serif, weight: .bold))
                    .textFieldStyle(.plain)
                    .padding(.horizontal, sidePadding)
                    .padding(.top, RhymeAITokens.Spacing.md)
                    .padding(.bottom, RhymeAITokens.Spacing.xxs)
                    .accessibilityIdentifier("songTitleEditor")
                    .focused(titleFocusedOpen, equals: viewModel.editorOpen)
                    .onChange(of: viewModel.title) {
                        viewModel.triggerAutoSave()
                    }

                editorStats

                lyricsEditorInput

                Spacer(minLength: RhymeAITokens.Layout.editorBottomRest + floatingActionClearance)
            }
            .frame(maxWidth: RhymeAITokens.Layout.editorMaxWidth)
            .frame(maxWidth: .infinity)
            // A song opening cross-fades the writing column in place: the old
            // page leaves on the dismiss tier, the new one arrives on the state
            // tier, opacity only. Reduce Motion keeps the one-frame swap.
            .id(viewModel.editorOpen)
            .transition(reduceMotion ? .identity : .asymmetric(
                insertion: .opacity.animation(RhymeAITokens.Motion.state),
                removal: .opacity.animation(RhymeAITokens.Motion.dismiss)
            ))
            // Kept on the column: on the scroll view it also animates the content
            // height, which clamps the restored scroll offset back to the top.
            .rhymeAnimation(RhymeAITokens.Motion.state, value: viewModel.editorOpen)
        }
        // New Song: once the drawer or welcome has left, the caret is already
        // in the title, so the first keystroke is the song's name.
        .task(id: viewModel.editorOpen) {
            let open = viewModel.editorOpen
            guard open.isNewSong, focusedNewSongOpen != open else { return }
            try? await Task.sleep(for: .seconds(RhymeAITokens.Motion.feedbackDuration))
            // The field may still be arriving with the welcome-to-editor fade;
            // ask again until the focus system reports it. A cancelled attempt
            // (the layout branch replacing this view) stays retryable.
            for _ in 0..<4 {
                guard !Task.isCancelled, viewModel.editorOpen == open else { return }
                titleFocusedOpen.wrappedValue = open
                try? await Task.sleep(for: .seconds(RhymeAITokens.Motion.feedbackDuration))
                guard !Task.isCancelled, viewModel.editorOpen == open else { return }
                if titleFocusedOpen.wrappedValue == open {
                    focusedNewSongOpen = open
                    return
                }
            }
        }
        .scrollPosition($scrollPosition)
        .onScrollGeometryChange(for: Double.self) { geometry in
            Double(geometry.contentOffset.y + geometry.contentInsets.top)
        } action: { _, y in
            if !restoringScroll { viewModel.updateEditorScroll(y) }
        }
        .task(id: viewModel.positionRestoreID) {
            restoringScroll = true
            let target = viewModel.companion.position.scrollY
            await Task.yield()
            scrollPosition.scrollTo(y: target)
            await Task.yield()
            restoringScroll = false
        }
        .scrollDismissesKeyboard(.immediately)
        #if !os(macOS)
        .clipped()
        #endif
        // The Mac leaves the column unclipped so scrolled lyrics pass under the
        // frosted window toolbar instead of being cut at its edge.
        .accessibilityIdentifier("lyricsScrollView")
        .background(Color.clear)
    }

    private var editorStats: some View {
        // Tabular digits so the totals change in place without the line
        // jittering sideways. Each count rolls on the feedback tier: up as
        // words are added, down as they are removed.
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text("\(viewModel.wordCount)w")
                .font(.caption.weight(.semibold))
                // Totals in secondary ink: the syllable hues mean a word's count, not a total.
                .foregroundStyle(appearance.palette.secondaryInk)
                .contentTransition(.numericText(value: Double(viewModel.wordCount)))
            Text(" · ")
                .font(.caption)
                .foregroundStyle(appearance.palette.secondaryInk)
            Text("\(viewModel.syllableCount)s")
                .font(.caption.weight(.semibold))
                .foregroundStyle(appearance.palette.secondaryInk)
                .contentTransition(.numericText(value: Double(viewModel.syllableCount)))
        }
        .monospacedDigit()
        .rhymeAnimation(RhymeAITokens.Motion.feedback, value: viewModel.wordCount)
        .rhymeAnimation(RhymeAITokens.Motion.feedback, value: viewModel.syllableCount)
        // One static text for VoiceOver and UI tests, as the row was before it was split.
        .accessibilityRepresentation {
            Text(compactEditorStatsText(wordCount: viewModel.wordCount, syllableCount: viewModel.syllableCount))
        }
        .padding(.horizontal, sidePadding)
        .padding(.bottom, RhymeAITokens.Spacing.md)
        .accessibilityIdentifier("editorStats")
        .frame(maxWidth: .infinity, alignment: Alignment(horizontal: statsEdge, vertical: .center))
        .opacity(isFocusMode ? 0 : 1)
        .accessibilityHidden(isFocusMode)
    }

    /// On the Mac an existing song opens with the insertion point in the lyrics,
    /// so the window does not pick the title as its first key view and select it.
    /// A New Song keeps the title focus above; iOS never raises the keyboard here.
    static func lyricsTakeFocusOnOpen(_ open: EditorViewModel.EditorOpen) -> Bool {
        #if os(macOS)
        return !open.isNewSong
        #else
        return false
        #endif
    }

    private var lyricsEditorInput: some View {
        LyricsTextView(
            text: Binding(
                get: { viewModel.lyrics },
                set: { viewModel.onLyricsChanged($0) }
            ),
            selection: viewModel.selectedRange,
            displayText: viewModel.hasActiveRewrite ? viewModel.inlineRewriteText : nil,
            rewriteHighlight: inlineRewriteHighlight,
            insertionHighlight: viewModel.insertedLineRange,
            onCursorChange: { pos in
                if !viewModel.hasActiveRewrite {
                    viewModel.cursorPosition = pos
                }
            },
            onSelectionChange: { range in
                if !viewModel.hasActiveRewrite {
                    viewModel.selectedRange = range
                }
            },
            onEditingChange: { isEditing in
                lyricsEditorIsFocused = isEditing
            },
            bottomOverlayHeight: max(bottomOverlayHeight, floatingActionClearance),
            rhymeHighlightEnabled: overlayActive && !viewModel.hasActiveRewrite && viewModel.isRhymeHighlightEnabled,
            syllableColoringEnabled: overlayActive && !viewModel.hasActiveRewrite && viewModel.isSyllableColoringEnabled,
            isEditable: !viewModel.hasActiveRewrite,
            resumesEditingOnCreate: !listKeepsFocusOnOpen && (lyricsEditorIsFocused || Self.lyricsTakeFocusOnOpen(viewModel.editorOpen))
        )
        .frame(minHeight: EditorViewConstants.EditorLayout.lyricsMinimumHeight)
        .padding(.horizontal, sidePadding)
        .onChange(of: viewModel.lyrics) {
            viewModel.triggerAutoSave()
        }
    }

    private var overlayActive: Bool {
        !isFocusMode && (viewModel.isRhymeHighlightEnabled || viewModel.isSyllableColoringEnabled)
    }

    private var inlineRewriteHighlight: LyricsRewriteHighlight? {
        guard let range = viewModel.inlineRewriteRange else { return nil }
        let isPunchUp = viewModel.rewriteAction == .punchUp
        return LyricsRewriteHighlight(
            range: range,
            // Focus mode hides the loading motion: Punch Up's plasma clears at once.
            isLoading: viewModel.rewriteLoading && !(isPunchUp && isFocusMode),
            isError: viewModel.rewriteError != nil,
            isPunchUp: isPunchUp,
            revealID: viewModel.rewriteRevealCount
        )
    }
}

/// Shared by the editor and its rewrite bar.
private func dismissKeyboard() {
    #if canImport(UIKit)
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    #else
    NSApp.keyWindow?.makeFirstResponder(nil)
    #endif
}

/// The bar under the writing column: "Line added" with Undo, the rewrite
/// review, or the rewrite chips for a selection.
struct RewriteAccessoryBar: View {
    @EnvironmentObject private var viewModel: EditorViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// The assistant sheet covers the editor, so the bar steps aside.
    let isHidden: Bool
    let showsChipBar: Bool
    @Binding var height: CGFloat

    static func showsChipBar(viewModel: EditorViewModel, isFocusMode: Bool, assistantSheetActive: Bool) -> Bool {
        !isFocusMode && (viewModel.selectedRange.length > 0 || UITestFlags.isEnabled(UITestFlags.forceRewriteBar))
            && viewModel.rewriteAction == nil
            && !viewModel.showInspector
            && !assistantSheetActive
    }

    /// Room the lyric view keeps clear at its bottom so a selection is not
    /// hidden behind the bar.
    static func selectionAvoidanceInset(viewModel: EditorViewModel, showsChipBar: Bool, accessoryHeight: CGFloat) -> CGFloat {
        // Rewrite chip bar / active rewrite reserve their own bar height.
        if showsChipBar || viewModel.hasActiveRewrite || viewModel.insertionFeedbackID != nil {
            return accessoryHeight + RhymeAITokens.Spacing.md
        }
        return EditorViewConstants.EditorLayout.noSelectionAvoidanceInset
    }

    /// The three bars share one slot, so a swap (chips to review, review back
    /// to chips) cross-fades in place: the outgoing bar sinks 13pt as the
    /// incoming one rises 13pt, instead of two full-height slabs crossing.
    private var slotTransition: AnyTransition {
        reduceMotion ? .opacity : .opacity.combined(with: .offset(y: RhymeAITokens.Rhythm.related))
    }

    var body: some View {
        Group {
            if !isHidden {
                if viewModel.insertionFeedbackID != nil {
                    HStack(spacing: RhymeAITokens.Spacing.md) {
                        Label("Line added", systemImage: "checkmark")
                            .font(.subheadline)
                            .accessibilityIdentifier("lineAddedFeedback")
                        Spacer(minLength: RhymeAITokens.Spacing.xs)
                        Button(action: viewModel.undoInsertedLine) {
                            Text("Undo")
                                .font(.subheadline.weight(.semibold))
                                .frame(minWidth: RhymeAITokens.Touch.minimum, minHeight: RhymeAITokens.Touch.minimum)
                        }
                        .buttonStyle(.rhymePress)
                        .accessibilityIdentifier("undoInsertedLineButton")
                        if viewModel.voiceMemoService.isRecording,
                           let currentId = viewModel.currentProjectId,
                           viewModel.voiceMemoService.recordingProjectId == currentId {
                            Button {
                                viewModel.voiceMemoService.stopRecording()
                            } label: {
                                Label("Stop", systemImage: "stop.fill")
                                    .font(.subheadline.weight(.semibold))
                                    .frame(minWidth: RhymeAITokens.Touch.minimum, minHeight: RhymeAITokens.Touch.minimum)
                            }
                            .buttonStyle(.rhymePress)
                            .accessibilityLabel("Stop recording")
                        }
                    }
                    .padding(.horizontal, RhymeAITokens.Spacing.md)
                    .frame(maxWidth: RhymeAITokens.Layout.accessoryBarMaxWidth)
                    .accessoryBarSurface(wraps: dynamicTypeSize.isAccessibilitySize)
                    .transition(slotTransition)
                } else if let action = viewModel.rewriteAction {
                    InlineRewriteReviewBar(
                        action: action,
                        loading: viewModel.rewriteLoading,
                        preview: viewModel.rewritePreview,
                        error: viewModel.rewriteError,
                        onApply: { viewModel.applyRewrite() },
                        onCancel: { viewModel.dismissRewrite() },
                        onRetry: { viewModel.retryRewrite() },
                        onSetUpModel: {
                            viewModel.dismissRewrite()
                            dismissKeyboard()
                            // The Mac window maps the destination to its AI & Models tab.
                            viewModel.openSettings(destination: .aiModels)
                        }
                    )
                    .transition(slotTransition)
                } else if showsChipBar {
                    RewriteChipBar(
                        onAction: { viewModel.requestRewrite($0) },
                        onInspect: viewModel.singleWordSelection != nil
                            ? { viewModel.openInspectorForSelection() }
                            : nil
                    )
                    .transition(slotTransition)
                }
            }
        }
        .rhymeAnimation(RhymeAITokens.Motion.state, value: showsChipBar)
        .rhymeAnimation(RhymeAITokens.Motion.state, value: viewModel.hasActiveRewrite)
        .rhymeAnimation(RhymeAITokens.Motion.state, value: viewModel.insertionFeedbackID != nil)
        .background {
            GeometryReader { proxy in
                Color.clear
                    .preference(key: RewriteAccessoryHeightPreferenceKey.self, value: proxy.size.height)
            }
        }
        .onPreferenceChange(RewriteAccessoryHeightPreferenceKey.self) { newHeight in
            height = newHeight
        }
    }
}

/// The size a song sheet opens at on the Mac, where a sheet takes its content's
/// ideal size and otherwise opened tiny or clipped. iOS sizes sheets itself.
enum MacSheetSize {
    case export, notebook, recordings, wordInspector, oneLinerCapture, sendToSong

    var minWidth: CGFloat {
        switch self {
        case .export, .sendToSong: 380
        case .notebook, .recordings: 460
        case .wordInspector, .oneLinerCapture: 440
        }
    }

    var idealWidth: CGFloat {
        switch self {
        case .export, .sendToSong: 440
        case .notebook, .recordings: 560
        case .wordInspector, .oneLinerCapture: 520
        }
    }

    var minHeight: CGFloat {
        switch self {
        case .export, .sendToSong: 320
        case .oneLinerCapture: 360
        case .notebook, .recordings, .wordInspector: 440
        }
    }

    var idealHeight: CGFloat {
        switch self {
        case .export: 420
        case .oneLinerCapture: 460
        case .sendToSong: 480
        case .notebook, .recordings: 620
        case .wordInspector: 600
        }
    }
}

extension View {
    /// The Mac sheet's size; nothing on iOS.
    @ViewBuilder
    func macSheetFrame(_ size: MacSheetSize) -> some View {
        #if os(macOS)
        frame(minWidth: size.minWidth, idealWidth: size.idealWidth, minHeight: size.minHeight, idealHeight: size.idealHeight)
        #else
        self
        #endif
    }
}

/// The editor's alerts, sheets and file export, and the insertion
/// feedback timer, for whichever layout hosts the writing column.
struct EditorSheetsModifier: ViewModifier {
    @EnvironmentObject private var viewModel: EditorViewModel
    #if os(macOS)
    private let isRegularWidth = true
    #else
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    private var isRegularWidth: Bool { horizontalSizeClass == .regular }
    #endif
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var recordingSong: SongRecordingTarget?
    @State private var pendingExport: (format: ExportFormat, doc: ExportDocument)?
    @State private var fileExporterPresented: Bool = false

    func body(content: Content) -> some View {
        content
            .task(id: viewModel.insertionFeedbackID) {
                guard viewModel.insertionFeedbackID != nil else { return }
                try? await Task.sleep(for: .seconds(EditorViewConstants.InsertionHighlight.holdDuration))
                guard !Task.isCancelled else { return }
                // The mark fades on the settle tier like ink drying; Reduce Motion clears it in one frame.
                withRhymeAnimation(RhymeAITokens.Motion.settle, reduceMotion: reduceMotion) {
                    viewModel.clearInsertionHighlight()
                }
                try? await Task.sleep(for: .seconds(Self.isVoiceOverRunning ? 28 : 6))
                guard !Task.isCancelled else { return }
                viewModel.clearInsertionFeedback()
            }
            .alert(item: $viewModel.cloudAISharingRequest) { request in
                Alert(
                    title: Text("Share with \(request.provider.displayName)?"),
                    message: Text("Before continuing, review the sharing details. \(viewModel.cloudAISharingDisclosure) You can revoke permission in Settings."),
                    primaryButton: .default(Text("Allow and Continue")) {
                        viewModel.approveCloudAISharing(request)
                    },
                    secondaryButton: .cancel {
                        viewModel.cancelCloudAISharing()
                    }
                )
            }
            .sheet(
                isPresented: $viewModel.showExportSheet,
                onDismiss: {
                    if pendingExport != nil { fileExporterPresented = true }
                }
            ) {
                ExportSheet(
                    onPick: { format in
                        let project = viewModel.snapshotForExport()
                        do {
                            let data = try LyricsExporter.data(for: project, format: format)
                            pendingExport = (format, ExportDocument(data: data))
                        } catch {
                            viewModel.errorMessage = "Export failed: \(error.localizedDescription)"
                            pendingExport = nil
                        }
                        viewModel.showExportSheet = false
                    },
                    onDismiss: { viewModel.showExportSheet = false }
                )
                .macSheetFrame(.export)
            }
            .sheet(isPresented: $viewModel.showNotebook) {
                SongNotebookView()
                    .macSheetFrame(.notebook)
            }
            .sheet(item: $recordingSong) { song in
                SongRecordingsView(projectId: song.id, projectTitle: song.title)
                    .macSheetFrame(.recordings)
            }
            .fileExporter(
                isPresented: $fileExporterPresented,
                document: pendingExport?.doc,
                contentType: pendingExport?.format.contentType ?? .data,
                defaultFilename: pendingExport.map { suggestedFilename(format: $0.format) }
            ) { result in
                if case .failure(let error) = result {
                    viewModel.errorMessage = "Export failed: \(error.localizedDescription)"
                }
                pendingExport = nil
            }
            .sheet(
                isPresented: Binding(
                    get: { viewModel.showInspector },
                    set: { newValue in if !newValue { viewModel.dismissInspector() } }
                ),
                onDismiss: { viewModel.inspectorDidDismiss() }
            ) {
                if let word = viewModel.inspectorWord {
                    if #available(iOS 16.0, *) {
                        WordInspectorSheetView(
                            word: word,
                            prosody: viewModel.inspectorProsody,
                            matches: viewModel.inspectorMatches,
                            synonyms: viewModel.inspectorSynonyms,
                            synonymsLoading: viewModel.inspectorSynonymsLoading,
                            synonymsError: viewModel.inspectorSynonymsError,
                            synonymsRecovery: viewModel.inspectorSynonymsRecovery,
                            onReplace: { viewModel.applyInspectorReplacement($0) },
                            onRetrySynonyms: { viewModel.retryInspectorSynonyms() },
                            onOpenSettings: { viewModel.openSettingsFromInspector() },
                            onDismiss: { viewModel.dismissInspector() }
                        )
                        // A medium detent pins the sheet to the bottom edge on iPad;
                        // large alone presents it as a centred form sheet there.
                        .presentationDetents(isRegularWidth ? [.large] : [.medium, .large])
                        .presentationDragIndicator(.visible)
                        .macSheetFrame(.wordInspector)
                    } else {
                        WordInspectorSheetView(
                            word: word,
                            prosody: viewModel.inspectorProsody,
                            matches: viewModel.inspectorMatches,
                            synonyms: viewModel.inspectorSynonyms,
                            synonymsLoading: viewModel.inspectorSynonymsLoading,
                            synonymsError: viewModel.inspectorSynonymsError,
                            synonymsRecovery: viewModel.inspectorSynonymsRecovery,
                            onReplace: { viewModel.applyInspectorReplacement($0) },
                            onRetrySynonyms: { viewModel.retryInspectorSynonyms() },
                            onOpenSettings: { viewModel.openSettingsFromInspector() },
                            onDismiss: { viewModel.dismissInspector() }
                        )
                    }
                }
            }
    }

    private func suggestedFilename(format: ExportFormat) -> String {
        let raw = viewModel.title.isEmpty ? "Untitled" : viewModel.title
        let safe = raw.replacingOccurrences(of: "[^A-Za-z0-9_\\- ]", with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        let base = safe.isEmpty ? "Untitled" : safe
        return base
    }

    static var isVoiceOverRunning: Bool {
        #if canImport(UIKit)
        UIAccessibility.isVoiceOverRunning
        #else
        NSWorkspace.shared.isVoiceOverEnabled
        #endif
    }
}

private struct RewriteAccessoryHeightPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = EditorViewConstants.EditorLayout.noAccessoryHeight

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

private struct InlineRewriteReviewBar: View {
    @Environment(\.appAppearanceStyle) private var appearance
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let action: RewriteAction
    let loading: Bool
    let preview: String?
    let error: String?
    var onApply: () -> Void
    var onCancel: () -> Void
    var onRetry: () -> Void
    var onSetUpModel: () -> Void

    /// Only a stacked error bar (an error from XXL up) can grow tall enough to need scrolling;
    /// the side-by-side row keeps its plain layout.
    static func scrollsError(_ error: String?, at size: DynamicTypeSize) -> Bool {
        error != nil && size >= .xxLarge
    }

    var body: some View {
        // An error has to stay readable, so it wraps without a cap; at accessibility sizes,
        // and for an error at the two largest standard sizes, the actions drop below
        // the status instead of squeezing it out.
        let stacked = dynamicTypeSize.isAccessibilitySize || (error != nil && dynamicTypeSize >= .xxLarge)
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: RhymeAITokens.Spacing.xxs))
            : AnyLayout(HStackLayout(spacing: RhymeAITokens.Spacing.xs))

        Group {
            if Self.scrollsError(error, at: dynamicTypeSize) {
                // A message taller than the room below the toolbar scrolls; the actions stay visible.
                ViewThatFits(in: .vertical) {
                    layout { statusRow; actionsRow(stacked: stacked) }
                    VStack(alignment: .leading, spacing: RhymeAITokens.Spacing.xxs) {
                        ScrollView { statusRow }
                        actionsRow(stacked: stacked)
                    }
                }
            } else {
                layout { statusRow; actionsRow(stacked: stacked) }
            }
        }
        .padding(.horizontal, RhymeAITokens.Spacing.sm)
        .padding(.vertical, RhymeAITokens.Spacing.xs)
        .frame(maxWidth: RhymeAITokens.Layout.accessoryBarMaxWidth)
        .accessoryBarSurface(wraps: wrapsSurface)
        .liquidGlassGroup(spacing: RhymeAITokens.Spacing.sm)
        .accessibilityIdentifier("inlineRewriteReviewBar")
    }

    private var statusRow: some View {
        HStack(spacing: RhymeAITokens.Spacing.xs) {
            if loading {
                ProgressView()
                    .scaleEffect(EditorViewConstants.RewriteReview.progressScale)
            } else {
                Image(systemName: error == nil ? "sparkles" : "exclamationmark.triangle")
                    .font(.caption.weight(.semibold))
            }

            Text(statusText)
                .font(.caption.weight(.semibold))
                .lineLimit(error == nil ? EditorViewConstants.RewriteReview.statusLineLimit : nil)
                .minimumScaleFactor(EditorViewConstants.RewriteReview.statusMinimumScale)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(error == nil ? appearance.palette.action : appearance.palette.error)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func actionsRow(stacked: Bool) -> some View {
        Group {
            if stacked {
                // Multi-option rows restack vertically when one row would overflow.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: RhymeAITokens.Spacing.xs) { actionButtons }
                    VStack(alignment: .trailing, spacing: RhymeAITokens.Spacing.xxs) { actionButtons }
                }
            } else {
                HStack(spacing: RhymeAITokens.Spacing.xs) { actionButtons }
            }
        }
        .frame(maxWidth: stacked ? .infinity : nil, alignment: .trailing)
    }

    @ViewBuilder
    private var actionButtons: some View {
        if let error {
            // Without a model, Retry fails the same way; send the writer to model setup.
            let needsModel = AIErrorRecoveryAction(errorMessage: error) == .setUpModel
            Button(action: needsModel ? onSetUpModel : onRetry) {
                Text(needsModel ? "Set up model" : "Retry")
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                    .foregroundStyle(appearance.palette.action)
                    .frame(minWidth: EditorViewConstants.RewriteReview.actionButtonMinWidth, minHeight: RhymeAITokens.Touch.minimum)
                    .fixedSize()
            }
            .buttonStyle(.rhymePress)
        } else if preview != nil {
            Button(action: onApply) {
                Text("Apply")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(appearance.palette.onAction)
                    .frame(minWidth: EditorViewConstants.RewriteReview.actionButtonMinWidth, minHeight: RhymeAITokens.Touch.minimum)
                    .background(appearance.palette.action, in: Capsule())
            }
            .buttonStyle(.rhymePress)
            Button {
                onRetry()
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(appearance.palette.action)
                    .frame(minWidth: RhymeAITokens.Touch.minimum, minHeight: RhymeAITokens.Touch.minimum)
            }
            .buttonStyle(.rhymePress)
            .accessibilityLabel("Regenerate rewrite")
        }

        Button(action: onCancel) {
            Text("Cancel")
                .font(.caption.weight(.semibold))
                .foregroundStyle(appearance.palette.secondaryInk)
                .frame(minWidth: RhymeAITokens.Spacing.xxl, minHeight: RhymeAITokens.Touch.minimum)
                .fixedSize()
        }
        .buttonStyle(.rhymePress)
    }

    /// A pill only suits a single line; taller content gets the card radius
    /// so wrapped text is not crowded by the rounded ends.
    private var wrapsSurface: Bool {
        error != nil || dynamicTypeSize.isAccessibilitySize
    }

    private var statusText: String {
        if let error, !error.isEmpty {
            return error
        }
        if loading {
            return "\(action.label)\u{2026}"
        }
        if preview != nil {
            return "Previewing \(action.label)"
        }
        return action.label
    }
}

struct EditorUnBlockButton: View {
    @Environment(\.appAppearanceStyle) private var appearance
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let service: VoiceMemoService
    let isRecordingCurrentSong: Bool
    let inlineAssistantIsOpen: Bool
    var usesCompactControlChrome = false
    var flexibleWordmark = false
    let presentAssistant: () -> Void

    var body: some View {
        Button {
            presentAssistant()
        } label: {
            HStack(spacing: usesCompactControlChrome ? 0 : RhymeAITokens.Spacing.xs) {
                // The pencil slides toward the colon and shrinks away while a take records.
                Image(systemName: inlineAssistantIsOpen ? "sidebar.right" : "pencil")
                    .font(.system(size: EditorViewConstants.ControlChrome.iconSize, weight: .semibold))
                    .opacity(isRecordingCurrentSong ? 0 : 1)
                    .scaleEffect(isRecordingCurrentSong && !reduceMotion ? UnBlockOdometer.pencilScale : 1)
                    .offset(x: isRecordingCurrentSong && !reduceMotion ? UnBlockOdometer.pencilTravel : 0)
                    .animation(UnBlockOdometer.pencil(recording: isRecordingCurrentSong), value: isRecordingCurrentSong)
                if inlineAssistantIsOpen && !usesCompactControlChrome {
                    OdometerWord(text: "Hide AI", rolledAway: isRecordingCurrentSong, font: .subheadline.weight(.semibold))
                        .fixedSize(horizontal: true, vertical: true)
                } else if !usesCompactControlChrome {
                    UnBlockWordmark(rolledAway: isRecordingCurrentSong)
                        .fixedSize(horizontal: true, vertical: true)
                        .frame(width: flexibleWordmark ? nil : EditorViewConstants.UnBlockChrome.expandedWordmarkWidth)
                        .clipped()
                }
            }
            .foregroundStyle(appearance.palette.primaryInk)
            .padding(.vertical, RhymeAITokens.Spacing.sm)
            .padding(.horizontal, RhymeAITokens.Spacing.md)
            .frame(
                minWidth: usesCompactControlChrome ? RhymeAITokens.Touch.comfortable : EditorViewConstants.UnBlockChrome.expandedButtonWidth,
                minHeight: RhymeAITokens.Touch.comfortable
            )
            // While a take records, the take's clock rolls in where the wordmark was,
            // centred over the full-width rainbow. As an overlay it never resizes the pill.
            .overlay {
                RecordingElapsedTimer(service: service, showing: isRecordingCurrentSong, compact: usesCompactControlChrome)
                    .padding(.horizontal, usesCompactControlChrome ? RhymeAITokens.Spacing.xs : RhymeAITokens.Spacing.md)
            }
            // The sound-reactive rainbow sits above the frost fill and under the
            // hairline, clipped to the pill, while a take records into this song.
            .background {
                RecordingVoiceGlow(
                    service: service,
                    active: isRecordingCurrentSong
                )
                .clipShape(Capsule(style: .circular))
                .frostedChromePill()
            }
            .rhymeAnimation(.easeInOut(duration: RhymeAITokens.Motion.settleDuration), value: isRecordingCurrentSong)
        }
        .buttonStyle(.rhymePress)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(isRecordingCurrentSong ? [.isButton, .updatesFrequently] : .isButton)
        .accessibilityLabel(inlineAssistantIsOpen ? "Hide AI suggestions" : "Open AI suggestions")
        .accessibilityValue(
            RecordingElapsedTimer.accessibilityValue(
                isRecording: isRecordingCurrentSong,
                elapsed: service.recordingElapsed
            )
        )
        .accessibilityIdentifier("unblockButton")
    }
}

/// A word whose letters roll up and out left to right (odometer style) and roll back
/// in the same way. Reduce Motion keeps the fade and drops the roll.
private struct OdometerWord: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var splitLetters = false
    @State private var lettersHidden = false
    let text: String
    let rolledAway: Bool
    let font: Font

    var body: some View {
        Group {
            if splitLetters {
                HStack(spacing: 0) {
                    ForEach(Array(text.enumerated()), id: \.offset) { index, letter in
                        Text(String(letter))
                            .font(font)
                            .opacity(lettersHidden ? 0 : 1)
                            .offset(y: lettersHidden && !reduceMotion ? UnBlockOdometer.letterRise : 0)
                            .animation(
                                (lettersHidden ? UnBlockOdometer.exit(duration: 0.16) : UnBlockOdometer.settle())
                                    .delay(UnBlockOdometer.letterDelay(index: index, recording: lettersHidden)),
                                value: lettersHidden
                            )
                    }
                }
            } else {
                Text(text)
                    .font(font)
            }
        }
        .lineLimit(1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
        .task(id: rolledAway) {
            if rolledAway {
                splitLetters = true
                await Task.yield()
                guard !Task.isCancelled else { return }
                lettersHidden = true
            } else if splitLetters {
                lettersHidden = false
                try? await Task.sleep(for: .milliseconds(480))
                if !Task.isCancelled && !rolledAway { splitLetters = false }
            }
        }
    }
}

private struct UnBlockWordmark: View {
    let rolledAway: Bool

    var body: some View {
        VStack(spacing: EditorViewConstants.Wordmark.verticalSpacing) {
            OdometerWord(text: "UnBlock", rolledAway: rolledAway, font: .body.weight(.semibold))

            ScribbleUnderline(drawn: rolledAway ? 0 : 1)
                .frame(width: EditorViewConstants.Wordmark.underlineWidth, height: EditorViewConstants.Wordmark.underlineHeight)
                .animation(UnBlockOdometer.scribble(recording: rolledAway), value: rolledAway)
        }
    }
}

/// The hand-drawn underline; `drawn` trims it from its end, so it un-writes right to left.
private struct ScribbleUnderline: View {
    @Environment(\.appAppearanceStyle) private var appearance
    var drawn: CGFloat = 1

    var body: some View {
        ScribbleUnderlineShape()
            .trim(from: 0, to: drawn)
            .stroke(
                appearance.palette.primaryInk.opacity(EditorViewConstants.Scribble.strokeOpacity),
                style: StrokeStyle(lineWidth: EditorViewConstants.Scribble.strokeWidth, lineCap: .round, lineJoin: .round)
            )
            .opacity(drawn > 0 ? 1 : 0)
    }
}

private struct ScribbleUnderlineShape: Shape {
    func path(in rect: CGRect) -> Path {
        let size = rect.size
        var path = Path()
        path.move(to: EditorViewConstants.Scribble.point(EditorViewConstants.Scribble.start, in: size))
        path.addLine(to: EditorViewConstants.Scribble.point(EditorViewConstants.Scribble.firstPeak, in: size))
        path.addLine(to: EditorViewConstants.Scribble.point(EditorViewConstants.Scribble.centerDip, in: size))
        path.addLine(to: EditorViewConstants.Scribble.point(EditorViewConstants.Scribble.secondPeak, in: size))
        path.addLine(to: EditorViewConstants.Scribble.point(EditorViewConstants.Scribble.end, in: size))
        return path
    }
}


#if !os(macOS)
#Preview {
    EditorView()
        .environmentObject(EditorViewModel())
        .modelContainer(for: [SongProject.self, TrashedSongProject.self, SyncDeletionRecord.self, SyncRecordingDeletion.self, Recording.self, OneLiner.self, TrashedOneLiner.self], inMemory: true)
}
#endif

extension View {
    /// The floating bars under the writing column: frosted chrome on the Mac,
    /// where lyrics scroll under them; the bordered surface on iOS. Uses a circular
    /// `Capsule` for single-line pills so macOS stroke rendering has no tangent ticks.
    @ViewBuilder
    func accessoryBarSurface(wraps: Bool) -> some View {
        #if os(macOS)
        if wraps {
            frostedChromeSurface(cornerRadius: RhymeAITokens.Radius.xl)
        } else {
            frostedChromePill()
        }
        #else
        if wraps {
            liquidGlassSurface(cornerRadius: RhymeAITokens.Radius.xl)
        } else {
            liquidGlassSurface(shape: Capsule(style: .circular))
        }
        #endif
    }
}
