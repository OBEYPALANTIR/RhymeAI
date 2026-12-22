#if os(macOS)
import AppKit

@MainActor
final class MacOneLinerQuitGuard {
    static let shared = MacOneLinerQuitGuard()

    enum PendingCapture: Hashable {
        case recording
        case draft
    }

    private struct Capture {
        let pending: () -> PendingCapture?
        let discard: () -> Void
    }

    private var captures: [UUID: Capture] = [:]

    func register(_ id: UUID, pending: @escaping () -> PendingCapture?, discard: @escaping () -> Void) {
        captures[id] = Capture(pending: pending, discard: discard)
    }

    func unregister(_ id: UUID) {
        captures.removeValue(forKey: id)
    }

    func allowQuit(ask: (Set<PendingCapture>) -> Bool) -> Bool {
        let pending = captures.values.compactMap { capture in
            capture.pending().map { (kind: $0, discard: capture.discard) }
        }
        guard !pending.isEmpty else { return true }
        guard ask(Set(pending.map(\.kind))) else { return false }
        for capture in pending { capture.discard() }
        return true
    }
}

/// Holds Quit while the open song's pending autosave cannot be saved, so it is not
/// lost silently: the writer chooses to try again, keep the app open, or quit.
final class MacAppDelegate: NSObject, NSApplicationDelegate {
    weak var viewModel: EditorViewModel?
    /// Quit was allowed: the window's close save stays quiet from here on.
    @MainActor static private(set) var isTerminating = false

    enum FailedSaveChoice {
        case tryAgain
        case keepOpen
        case quitAnyway
    }

    @MainActor
    func applicationDidResignActive(_ notification: Notification) {
        _ = viewModel?.savePendingEdit()
    }

    @MainActor
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let reply = Self.terminateReply(
            viewModel: viewModel,
            oneLinerGuard: .shared,
            askAboutCapture: Self.askAboutCapture,
            ask: Self.askAfterFailedSave
        )
        guard reply == .terminateNow else { return reply }
        Self.isTerminating = true
        // A voice memo recording (or just stopped) is finished and saved to its song
        // before the app goes; Quit waits for that, a few seconds at most.
        let waiting = viewModel?.voiceMemoService.finishRecordingBeforeQuit {
            sender.reply(toApplicationShouldTerminate: true)
        } ?? false
        return waiting ? .terminateLater : .terminateNow
    }

    /// Runs the open song's waiting autosave now; while that fails, or the last save
    /// had failed, asks what to do. Only Try Again writes again.
    @MainActor
    static func terminateReply(
        viewModel: EditorViewModel?,
        oneLinerGuard: MacOneLinerQuitGuard? = nil,
        askAboutCapture: (Set<MacOneLinerQuitGuard.PendingCapture>) -> Bool = { _ in false },
        ask: (String) -> FailedSaveChoice
    ) -> NSApplication.TerminateReply {
        if let viewModel, !saveBeforeQuit(viewModel, ask: ask) { return .terminateCancel }
        let allowQuit = oneLinerGuard?.allowQuit(ask: askAboutCapture) ?? true
        return allowQuit ? .terminateNow : .terminateCancel
    }

    @MainActor
    private static func saveBeforeQuit(_ viewModel: EditorViewModel, ask: (String) -> FailedSaveChoice) -> Bool {
        while !viewModel.savePendingEdit() {
            switch ask(viewModel.errorMessage ?? "Couldn't save this song. Your edits remain open.") {
            case .tryAgain:
                // As the Save Failed button: schedule the autosave, which the loop then runs now.
                viewModel.triggerAutoSave()
            case .keepOpen: return false
            case .quitAnyway: return true
            }
        }
        return true
    }

    @MainActor
    private static func askAboutCapture(_ pending: Set<MacOneLinerQuitGuard.PendingCapture>) -> Bool {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Quit With Unsaved One Liners?"
        alert.informativeText = pending.contains(.recording)
            ? "Quitting stops the recording and discards your unsaved One Liners."
            : "Quitting discards your unsaved One Liners."
        alert.addButton(withTitle: "Don't Quit")
        alert.addButton(withTitle: "Quit Anyway")
        return alert.runModal() == .alertSecondButtonReturn
    }

    @MainActor
    private static func askAfterFailedSave(_ reason: String) -> FailedSaveChoice {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Your Song Couldn't Be Saved"
        alert.informativeText = "\(reason) If you quit now, the changes since the last save are lost."
        alert.addButton(withTitle: "Try Again")
        alert.addButton(withTitle: "Don't Quit")
        alert.addButton(withTitle: "Quit Anyway")
        switch alert.runModal() {
        case .alertFirstButtonReturn: return .tryAgain
        case .alertSecondButtonReturn: return .keepOpen
        default: return .quitAnyway
        }
    }
}
#endif
