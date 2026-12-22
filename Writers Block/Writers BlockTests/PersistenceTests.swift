import Foundation
import SwiftData
import Testing
@testable import Writers_Block

struct PersistenceTests {

    @MainActor
    @Test func importProjectPersistsProjectAndSelectsItForEditing() throws {
        let harness = try Self.makeHarness()
        let viewModel = harness.viewModel
        let context = harness.context
        let exported = SongProjectExport(
            from: SongProject(
                id: "source-project-id",
                title: "",
                lyrics: "  imported first line\nimported second line",
                theme: "clear signal",
                updatedAt: Date(timeIntervalSince1970: 100)
            )
        )

        viewModel.importProject(exported)

        let projects = try Self.fetchProjects(context)
        let imported = try #require(projects.first)

        #expect(projects.count == 1)
        #expect(imported.id != exported.id)
        #expect(imported.title == "Imported Song")
        #expect(imported.lyrics == exported.lyrics)
        #expect(imported.theme == exported.theme)
        #expect(viewModel.currentProjectId == imported.id)
        #expect(viewModel.title == imported.title)
        #expect(viewModel.lyrics == imported.lyrics)
        #expect(viewModel.theme == imported.theme)
        #expect(viewModel.cursorPosition == imported.lyrics.count)
        #expect(viewModel.saveStatus == .saved)
        // The editor holds the saved row itself, not just its song id.
        #expect(viewModel.loadedProjectRow == imported.persistentModelID)
    }

    @MainActor
    @Test func aFirstRecordingsNewSongIsTheStoredRowTheEditorHolds() throws {
        let harness = try Self.makeHarness()
        let viewModel = harness.viewModel

        let id = try #require(viewModel.ensureProjectForRecording())

        let created = try #require(try Self.fetchProjects(harness.context).first { $0.id == id })
        #expect(viewModel.loadedProjectRow == created.persistentModelID)
    }

    @MainActor
    @Test func autoSaveCreatesProjectAndPersistsEditorFields() async throws {
        let harness = try Self.makeHarness()
        let viewModel = harness.viewModel
        let context = harness.context

        viewModel.title = "Autosaved Draft"
        viewModel.lyrics = "first line\nsecond line"
        viewModel.theme = "late-night resolve"
        viewModel.triggerAutoSave()

        await viewModel.waitForPendingAutoSaveForTesting()

        let projects = try Self.fetchProjects(context)
        let saved = try #require(projects.first)

        #expect(projects.count == 1)
        #expect(viewModel.currentProjectId == saved.id)
        #expect(viewModel.saveStatus == .saved)
        #expect(saved.title == "Autosaved Draft")
        #expect(saved.lyrics == "first line\nsecond line")
        #expect(saved.theme == "late-night resolve")
    }

    @MainActor
    @Test func changingOnlyThemeUsesTheOneSecondAutoSave() async throws {
        let harness = try Self.makeHarness()
        let project = SongProject(id: "theme-only", title: "Draft", lyrics: "A line", theme: "before")
        harness.context.insert(project)
        try harness.context.save()
        harness.viewModel.loadProject(project)

        let clock = ContinuousClock()
        let changedAt = clock.now
        harness.viewModel.theme = "after"
        #expect(project.theme == "before")

        await harness.viewModel.waitForPendingAutoSaveForTesting()
        #expect(clock.now - changedAt >= .seconds(1))
        #expect(project.theme == "after")
        #expect(harness.viewModel.saveStatus == .saved)
    }

    @MainActor
    @Test func pendingAutoSaveCompletesAfterItsContainerOwnerIsReleased() async throws {
        let viewModel = EditorViewModel()
        do {
            let schema = Schema([SongProject.self, TrashedSongProject.self, SyncDeletionRecord.self, SyncRecordingDeletion.self, Recording.self])
            let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
            let container = try ModelContainer(for: schema, configurations: [configuration])
            viewModel.modelContext = container.mainContext
        }
        viewModel.lyrics = "a line that outlives its container's owner"
        viewModel.triggerAutoSave()

        await viewModel.waitForPendingAutoSaveForTesting()

        #expect(viewModel.saveStatus == .saved)
        #expect(viewModel.currentProjectId != nil)
    }

    @MainActor
    @Test func pendingAutoSaveFlushesOriginalBeforeImportWithoutCrossingIntoImportedProject() async throws {
        let harness = try Self.makeHarness()
        let viewModel = harness.viewModel
        let original = SongProject(
            id: "song-a",
            title: "Original",
            lyrics: "persisted original",
            theme: "first"
        )
        harness.context.insert(original)
        try harness.context.save()
        viewModel.loadProject(original)
        viewModel.lyrics = "unsaved editor change"
        viewModel.triggerAutoSave()

        let importedExport = SongProjectExport(
            from: SongProject(
                id: "source",
                title: "Imported",
                lyrics: "imported lyric",
                theme: "second"
            )
        )
        #expect(viewModel.importProject(importedExport))

        await viewModel.waitForPendingAutoSaveForTesting()

        let projects = try Self.fetchProjects(harness.context)
        let persistedOriginal = try #require(projects.first { $0.id == "song-a" })
        let imported = try #require(projects.first { $0.id == viewModel.currentProjectId })
        #expect(persistedOriginal.lyrics == "unsaved editor change")
        #expect(imported.lyrics == "imported lyric")
        #expect(viewModel.lyrics == "imported lyric")
    }

    @MainActor
    @Test func failedSaveShowsRetryStateAndRetrySavesTheSameEdits() throws {
        final class SaveGate { var shouldFail = true }
        let gate = SaveGate()
        let harness = try Self.makeHarness(saveModelContext: { context in
            if gate.shouldFail { throw CocoaError(.fileWriteUnknown) }
            try context.save()
        })
        let viewModel = harness.viewModel
        // On the welcome screen there is no open draft, so a flush is a no-op.
        viewModel.showWelcome = false
        viewModel.title = "Retry"
        viewModel.lyrics = "line kept in the editor"

        #expect(!viewModel.flushCurrentDraft())
        #expect(viewModel.saveStatus == .failed)
        #expect(viewModel.errorMessage == "Couldn't save this song. Your edits remain open.")
        #expect(viewModel.lyrics == "line kept in the editor")
        #expect(try Self.fetchProjects(harness.context).isEmpty)

        gate.shouldFail = false
        #expect(viewModel.flushCurrentDraft())
        #expect(viewModel.saveStatus == .saved)
        #expect(try Self.fetchProjects(harness.context).map(\.lyrics) == ["line kept in the editor"])
    }

    /// The notebook sheet clears its field when `companionError` stays nil, so a
    /// keep that could not persist must report through that channel.
    @MainActor
    @Test func keepAlternateReportsAFailedSongSaveThroughTheNotebookError() throws {
        let harness = try Self.makeHarness(saveModelContext: { _ in throw CocoaError(.fileWriteUnknown) })
        let viewModel = harness.viewModel
        viewModel.showWelcome = false
        viewModel.lyrics = "line kept in the editor"

        viewModel.keepAlternate("a line for later")

        #expect(viewModel.companion.alternates.isEmpty)
        #expect(viewModel.saveStatus == .failed)
        #expect(viewModel.companionError != nil)
    }

    @MainActor
    @Test func importFailureKeepsEditorAndStoreUnchanged() throws {
        let harness = try Self.makeHarness(saveModelContext: { _ in throw CocoaError(.fileWriteUnknown) })
        let viewModel = harness.viewModel
        let exported = SongProjectExport(
            from: SongProject(id: "source", title: "Import", lyrics: "line", theme: "theme")
        )

        let imported = viewModel.importProject(exported)

        #expect(!imported)
        #expect(try Self.fetchProjects(harness.context).isEmpty)
        #expect(viewModel.currentProjectId == nil)
        #expect(viewModel.saveStatus == .idle)
        #expect(viewModel.errorMessage?.contains("was not imported") == true)
    }

    /// A failed read of the song's active rows must not save a Trash row beside them.
    @MainActor
    @Test func moveToTrashFailsWithoutATwinWhenTheActiveRowsCannotBeRead() throws {
        let harness = try Self.makeHarness()
        let viewModel = harness.viewModel
        let project = SongProject(id: "song-a", title: "A", lyrics: "words")
        harness.context.insert(project)
        try harness.context.save()
        viewModel.willFetchTrashCounterparts = { type in
            if type == SongProject.self { throw CocoaError(.fileReadUnknown) }
        }

        #expect(!viewModel.moveProjectToTrash(project))

        #expect(try Self.fetchProjects(harness.context).map(\.id) == ["song-a"])
        #expect(try harness.context.fetch(FetchDescriptor<TrashedSongProject>()).isEmpty)
        #expect(viewModel.errorMessage == "Couldn't move this song to Trash. Your song was kept.")
    }

    /// A failed read of the song's Trash rows must not save an active row beside them.
    @MainActor
    @Test func restoreFromTrashFailsWithoutATwinWhenTheTrashRowsCannotBeRead() throws {
        let harness = try Self.makeHarness()
        let viewModel = harness.viewModel
        let trashed = TrashedSongProject(project: SongProject(id: "song-a", title: "A", lyrics: "words"))
        harness.context.insert(trashed)
        try harness.context.save()
        viewModel.willFetchTrashCounterparts = { type in
            if type == TrashedSongProject.self { throw CocoaError(.fileReadUnknown) }
        }

        #expect(viewModel.restoreTrashedProject(trashed) == nil)

        #expect(try Self.fetchProjects(harness.context).isEmpty)
        #expect(try harness.context.fetch(FetchDescriptor<TrashedSongProject>()).map(\.id) == ["song-a"])
        #expect(viewModel.errorMessage == "Couldn't restore this song. It remains in Trash.")
    }


    @MainActor
    @Test func connectingGoogleDriveEnablesManualActions() async throws {
        let backupService = FakeCloudBackupService(isConfigured: true, isConnected: false)
        let harness = try Self.makeHarness(backupService: backupService)
        let viewModel = harness.viewModel

        #expect(viewModel.canRunCloudBackup == false)
        #expect(viewModel.backupStatus == .notConnected)

        await viewModel.connectGoogleDrive()

        #expect(backupService.connectCalls == 1)
        #expect(viewModel.canRunCloudBackup == true)
        #expect(viewModel.firstRunRestoreOffer == nil)

        await viewModel.backUpNow()
        await viewModel.restoreBackupNow()

        #expect(backupService.backupCalls == 1)
        #expect(backupService.restoreCalls == 1)
        #expect(viewModel.cloudBackupStatusText == "Restore complete. Projects, trash, and missing recordings were restored.")
        #expect(viewModel.backupStatus == .connected(lastBackupAt: nil))
    }

    @MainActor
    @Test func disconnectStopsBackupsAndSaysWhenRevokeFailed() async throws {
        let backupService = FakeCloudBackupService(isConfigured: true, isConnected: true)
        backupService.revokeSucceeds = false
        let harness = try Self.makeHarness(backupService: backupService)
        let viewModel = harness.viewModel
        let clock = ManualBackupClock(viewModel)
        viewModel.scheduleAutomaticBackup()
        #expect(viewModel.backupStatus == .pending)

        await viewModel.disconnectGoogleDrive()
        await clock.advance()

        #expect(backupService.disconnectCalls == 1)
        #expect(backupService.backgroundCalls == 0)
        #expect(viewModel.backupStatus == .notConnected)
        #expect(viewModel.canRunCloudBackup == false)
        #expect(viewModel.cloudBackupLastResultIsError)
        #expect(viewModel.cloudBackupStatusText == "Disconnected on this device, but Google still lists the app; remove it at myaccount.google.com/permissions")
    }

    @MainActor
    @Test func savedChangeStartsOneDebouncedBackupAndFailureShowsTheReason() async throws {
        let backupService = FakeCloudBackupService(isConfigured: true, isConnected: true)
        let harness = try Self.makeHarness(backupService: backupService)
        let viewModel = harness.viewModel
        let clock = ManualBackupClock(viewModel)
        viewModel.showWelcome = false

        viewModel.title = "Debounced"
        viewModel.lyrics = "first"
        #expect(viewModel.flushCurrentDraft())
        viewModel.lyrics = "second"
        #expect(viewModel.flushCurrentDraft())
        #expect(viewModel.backupStatus == .pending)
        #expect(backupService.backgroundCalls == 0)

        await clock.advance { backupService.backgroundCalls == 1 }
        #expect(clock.requestedDelays.prefix(2) == [30, 30])
        #expect(backupService.backgroundCalls == 1, "the second save restarted the countdown; one run")
        #expect(viewModel.backupStatus == .connected(lastBackupAt: nil))

        backupService.failure = "offline"
        viewModel.lyrics = "third"
        #expect(viewModel.flushCurrentDraft())
        await clock.advance { clock.requestedDelays.last == 60 }
        #expect(backupService.backgroundCalls == 2)
        // The retry waits out the backoff (a minute after one failure) and the reason stays shown.
        #expect(clock.requestedDelays.last == 60)
        #expect(viewModel.backupStatus == .failed(reason: "offline", lastBackupAt: nil))
    }

    @MainActor
    @Test func firstRunOfferAppearsAfterConnectingAndRestoresOnlyWhenAccepted() async throws {
        let backupService = FakeCloudBackupService(isConfigured: true, isConnected: false)
        backupService.summary = RemoteBackupSummary(songs: 2, recordings: 1)
        let harness = try Self.makeHarness(backupService: backupService)
        let viewModel = harness.viewModel

        await viewModel.connectGoogleDrive()

        #expect(viewModel.firstRunRestoreOffer?.songs == 2)
        #expect(viewModel.firstRunRestoreOffer?.recordings == 1)
        #expect(backupService.restoreCalls == 0)
        await viewModel.runCloudBackupOnBackgroundIfPossible()
        #expect(backupService.backgroundCalls == 0, "no backup merges the remote while the offer is open")

        await viewModel.acceptFirstRunRestore()
        #expect(viewModel.firstRunRestoreOffer == nil)
        #expect(backupService.restoreCalls == 1)

        await viewModel.checkFirstRunRestoreOffer(afterConnecting: true)
        viewModel.declineFirstRunRestore()
        #expect(viewModel.firstRunRestoreOffer == nil)
        #expect(backupService.restoreCalls == 1)
    }

    @MainActor
    @Test func firstRunOfferAtLaunchNeedsAnEmptyLibrary() async throws {
        let backupService = FakeCloudBackupService(isConfigured: true, isConnected: true)
        backupService.summary = RemoteBackupSummary(songs: 1, recordings: 0)
        let empty = try Self.makeHarness(backupService: backupService)
        await empty.viewModel.checkFirstRunRestoreOffer(afterConnecting: false)
        #expect(empty.viewModel.firstRunRestoreOffer?.songs == 1)

        let schema = Schema([SongProject.self, TrashedSongProject.self, SyncDeletionRecord.self, SyncRecordingDeletion.self, Recording.self])
        let container = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)])
        container.mainContext.insert(SongProject(title: "Local"))
        try container.mainContext.save()
        let viewModel = EditorViewModel(backupService: backupService)
        viewModel.modelContext = container.mainContext
        await viewModel.checkFirstRunRestoreOffer(afterConnecting: false)
        #expect(viewModel.firstRunRestoreOffer == nil)
    }

    @MainActor
    @Test func anEmptyLibraryPausesAutomaticBackupsUntilARestore() async throws {
        let backupService = FakeCloudBackupService(isConfigured: true, isConnected: false)
        backupService.summary = RemoteBackupSummary(songs: 3, recordings: 2)
        let harness = try Self.makeHarness(backupService: backupService)
        let viewModel = harness.viewModel
        let paused = BackupStatus.failed(reason: "Backup paused: this device has no songs and Drive has 3 songs. Restore to continue.", lastBackupAt: nil)

        // Connecting surfaces the offer and starts no backup.
        await viewModel.connectGoogleDrive()
        #expect(viewModel.firstRunRestoreOffer?.songs == 3)
        #expect(viewModel.backupStatus == paused, "no countdown starts behind the offer")

        // "Not now": every automatic trigger stays paused, and the reason shows.
        viewModel.declineFirstRunRestore()
        await viewModel.runCloudBackupOnBackgroundIfPossible()
        viewModel.scheduleAutomaticBackup()
        await viewModel.runCloudBackupOnBackgroundIfPossible()
        #expect(backupService.backgroundCalls == 0 && backupService.backupCalls == 0)
        #expect(viewModel.backupStatus == paused)

        // "Back up now" asks first and runs only on an explicit confirm.
        await viewModel.backUpNow()
        #expect(viewModel.emptyBackupConfirmation == 3)
        #expect(backupService.backupCalls == 0)
        await viewModel.backUpNow(confirmedEmptyMerge: true)
        #expect(viewModel.emptyBackupConfirmation == nil)
        #expect(backupService.backupCalls == 1)

        // Restoring ends the pause; a library with songs backs up as before.
        await viewModel.restoreBackupNow()
        harness.container.mainContext.insert(SongProject(title: "Restored"))
        try harness.container.mainContext.save()
        await viewModel.runCloudBackupOnBackgroundIfPossible()
        #expect(backupService.backgroundCalls == 1)
        #expect(viewModel.backupStatus == .connected(lastBackupAt: nil))
    }

    /// The real triggers, not only `BackupGate.decide`: the scheduled countdown,
    /// its retry and the background run stay paused; a first song resumes them.
    @MainActor
    @Test func scheduledRetryAndBackgroundRunsStayPausedUntilAFirstSong() async throws {
        let backupService = FakeCloudBackupService(isConfigured: true, isConnected: true)
        backupService.summary = RemoteBackupSummary(songs: 2, recordings: 0)
        let harness = try Self.makeHarness(backupService: backupService)
        let viewModel = harness.viewModel
        let clock = ManualBackupClock(viewModel)
        await viewModel.checkFirstRunRestoreOffer(afterConnecting: false)
        viewModel.declineFirstRunRestore()
        let paused = BackupStatus.failed(reason: "Backup paused: this device has no songs and Drive has 2 songs. Restore to continue.", lastBackupAt: nil)

        viewModel.scheduleAutomaticBackup()
        await clock.advance()
        #expect(clock.requestedDelays == [30] && backupService.backgroundCalls == 0, "the countdown ran and uploaded nothing")
        backupService.failure = "offline"
        viewModel.scheduleAutomaticBackup()
        await clock.advance()
        await viewModel.runCloudBackupOnBackgroundIfPossible()
        #expect(backupService.backgroundCalls == 0)
        #expect(viewModel.backupStatus == paused, "the pause shows over an older failure")
        backupService.failure = nil

        // Writing a first song ends the pause; its countdown backs up.
        viewModel.showWelcome = false
        viewModel.title = "First here"
        viewModel.lyrics = "a line"
        #expect(viewModel.flushCurrentDraft())
        #expect(viewModel.backupStatus == .pending)
        await clock.advance { backupService.backgroundCalls == 1 }
        #expect(backupService.backgroundCalls == 1)
        #expect(viewModel.backupStatus == .connected(lastBackupAt: nil))
    }

    /// While the restore offer waits for an answer, no automatic run uploads, even
    /// with songs here; answering it lets them run again.
    @MainActor
    @Test func anOpenRestoreOfferFencesAutomaticRunsEvenWithSongsHere() async throws {
        let backupService = FakeCloudBackupService(isConfigured: true, isConnected: false)
        backupService.summary = RemoteBackupSummary(songs: 2, recordings: 0)
        let harness = try Self.makeHarness(backupService: backupService)
        let viewModel = harness.viewModel
        let clock = ManualBackupClock(viewModel)
        harness.container.mainContext.insert(SongProject(title: "Already here"))
        try harness.container.mainContext.save()

        await viewModel.connectGoogleDrive()
        #expect(viewModel.firstRunRestoreOffer?.songs == 2)
        #expect(viewModel.backupStatus == .connected(lastBackupAt: nil), "songs here: not paused, only waiting for the answer")
        viewModel.scheduleAutomaticBackup()
        await clock.advance()
        await viewModel.runCloudBackupOnBackgroundIfPossible()
        #expect(backupService.backgroundCalls == 0)

        viewModel.declineFirstRunRestore()
        await viewModel.runCloudBackupOnBackgroundIfPossible()
        #expect(backupService.backgroundCalls == 1)
    }

    @MainActor
    @Test func aTrashOnlyLibraryBacksUpAndAnUnreadableDriveCountUploadsNothing() async throws {
        let backupService = FakeCloudBackupService(isConfigured: true, isConnected: true)
        backupService.summary = RemoteBackupSummary(songs: 2, recordings: 0)
        let trashOnly = try Self.makeHarness(backupService: backupService)
        trashOnly.container.mainContext.insert(TrashedSongProject(project: SongProject(title: "Binned")))
        try trashOnly.container.mainContext.save()
        await trashOnly.viewModel.runCloudBackupOnBackgroundIfPossible()
        #expect(backupService.backgroundCalls == 1, "a library with songs in Trash is not a fresh device")

        let unreadable = FakeCloudBackupService(isConfigured: true, isConnected: true)
        unreadable.summaryError = BackupError.network("offline")
        let empty = try Self.makeHarness(backupService: unreadable)
        await empty.viewModel.runCloudBackupOnBackgroundIfPossible()
        #expect(unreadable.backgroundCalls == 0, "an empty library is not backed up while Drive's count is unknown")
        #expect(empty.viewModel.backupStatus == .failed(reason: "Backup waiting: couldn't check the Google Drive backup. offline", lastBackupAt: nil),
                "the reason shows, with Retry")
        unreadable.summaryError = nil
        await empty.viewModel.runCloudBackupOnBackgroundIfPossible()
        #expect(unreadable.backgroundCalls == 1 && empty.viewModel.backupStatus == .connected(lastBackupAt: nil))
    }

    /// Choosing an earlier backup only asks; Drive is reached once "Recover" is confirmed.
    @MainActor
    @Test func recoveringAnEarlierBackupWaitsForTheConfirmation() async throws {
        let backupService = FakeCloudBackupService(isConfigured: true, isConnected: true)
        let harness = try Self.makeHarness(backupService: backupService)
        let revision = BackupRevision(fileId: "f", id: "r", modifiedAt: nil, bytes: 2048, keptForever: false)
        harness.viewModel.recoveryToConfirm = revision
        #expect(backupService.recovered.isEmpty)
        await harness.viewModel.recoverBackupRevision(revision)
        #expect(backupService.recovered == ["r"] && harness.viewModel.recoveryToConfirm == nil)
    }

    @MainActor
    @Test func recordingChangesAndChangesDuringARunShareTheOneDebounce() async throws {
        let backupService = FakeCloudBackupService(isConfigured: true, isConnected: true)
        let harness = try Self.makeHarness(backupService: backupService)
        let viewModel = harness.viewModel
        let clock = ManualBackupClock(viewModel)
        backupService.duringBackground = { viewModel.voiceMemoService.onFilesChanged?() }

        viewModel.voiceMemoService.onFilesChanged?()
        viewModel.voiceMemoService.onFilesChanged?()
        #expect(viewModel.backupStatus == .pending)

        await clock.advance { backupService.backgroundCalls == 1 }
        #expect(backupService.backgroundCalls == 1, "one run for the two changes")
        #expect(viewModel.backupStatus == .pending, "the change made during the run asked for another")

        await clock.advance { backupService.backgroundCalls == 2 }
        #expect(backupService.backgroundCalls == 2)
        #expect(clock.requestedDelays.count == 3)
    }

    @Test func automaticBackupBackoffDoublesToAnHour() {
        #expect(BackupSchedule.debounce == 30)
        #expect((0...8).map { BackupSchedule.retryDelay(afterFailures: $0) / 60 } == [0, 1, 2, 4, 8, 16, 32, 60, 60])
    }

    @MainActor
    @Test func restoreDoesNotStartWhenOpenDraftCannotBeSaved() async throws {
        let backupService = FakeCloudBackupService(isConfigured: true, isConnected: true)
        let harness = try Self.makeHarness(
            backupService: backupService,
            saveModelContext: { _ in throw CocoaError(.fileWriteUnknown) }
        )
        let project = SongProject(id: "open-song", title: "Local", lyrics: "saved line", theme: "calm")
        harness.context.insert(project)
        try harness.context.save()
        let viewModel = harness.viewModel
        viewModel.loadProject(project)
        viewModel.lyrics = "unsaved lyric"
        viewModel.triggerAutoSave()

        await viewModel.restoreBackupNow()

        #expect(backupService.restoreCalls == 0)
        #expect(viewModel.currentProjectId == project.id)
        #expect(viewModel.lyrics == "unsaved lyric")
        #expect(viewModel.cloudBackupLastResultIsError)
        #expect(viewModel.cloudBackupStatusText.contains("Restore canceled"))
        #expect(try Self.fetchProjects(harness.context).first?.lyrics == "saved line")
    }

    @MainActor
    @Test func manualBackupDoesNotStartWhenOpenDraftCannotBeSaved() async throws {
        let backupService = FakeCloudBackupService(isConfigured: true, isConnected: true)
        let harness = try Self.makeHarness(
            backupService: backupService,
            saveModelContext: { _ in throw CocoaError(.fileWriteUnknown) }
        )
        let project = SongProject(id: "open-song", title: "Local", lyrics: "saved line")
        harness.context.insert(project)
        try harness.context.save()
        let viewModel = harness.viewModel
        viewModel.loadProject(project)
        viewModel.lyrics = "unsaved lyric"

        await viewModel.backUpNow()

        #expect(backupService.backupCalls == 0)
        #expect(viewModel.currentProjectId == project.id)
        #expect(viewModel.lyrics == "unsaved lyric")
        #expect(viewModel.cloudBackupLastResultIsError)
        #expect(viewModel.cloudBackupStatusText.contains("Backup canceled"))
        #expect(try Self.fetchProjects(harness.context).first?.lyrics == "saved line")
    }

    @MainActor
    @Test func cloudBackupBackgroundSyncOnlyRunsWhenConnected() async throws {
        let unconfigured = FakeCloudBackupService(isConfigured: false, isConnected: true)
        var harness = try Self.makeHarness(backupService: unconfigured)
        await harness.viewModel.runCloudBackupOnBackgroundIfPossible()
        #expect(unconfigured.backgroundCalls == 0)

        let disconnected = FakeCloudBackupService(isConfigured: true, isConnected: false)
        harness = try Self.makeHarness(backupService: disconnected)
        await harness.viewModel.runCloudBackupOnBackgroundIfPossible()
        #expect(disconnected.backgroundCalls == 0)

        let ready = FakeCloudBackupService(isConfigured: true, isConnected: true)
        harness = try Self.makeHarness(backupService: ready)
        await harness.viewModel.runCloudBackupOnBackgroundIfPossible()
        #expect(ready.backgroundCalls == 1)
        #expect(harness.viewModel.cloudBackupStatusText == "")
        #expect(harness.viewModel.backupStatus == .connected(lastBackupAt: nil))
    }

    @MainActor
    private static func makeHarness(
        backupService: CloudBackupServicing? = nil,
        saveModelContext: @escaping (ModelContext) throws -> Void = { try $0.save() }
    ) throws -> Harness {
        let schema = Schema([SongProject.self, TrashedSongProject.self, SyncDeletionRecord.self, SyncRecordingDeletion.self, Recording.self])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: schema, configurations: [configuration])
        let viewModel = EditorViewModel(backupService: backupService, saveModelContext: saveModelContext)
        viewModel.modelContext = container.mainContext
        return Harness(viewModel: viewModel, container: container)
    }

    @MainActor
    private static func fetchProjects(_ context: ModelContext) throws -> [SongProject] {
        var descriptor = FetchDescriptor<SongProject>(
            sortBy: [SortDescriptor(\.title)]
        )
        descriptor.includePendingChanges = true
        return try context.fetch(descriptor)
    }

    @MainActor
    private struct Harness {
        let viewModel: EditorViewModel
        let container: ModelContainer

        var context: ModelContext {
            container.mainContext
        }
    }

    /// Stands in for the debounce/backoff timer: delays wait until the test advances.
    @MainActor
    private final class ManualBackupClock {
        private(set) var requestedDelays: [TimeInterval] = []
        private var waiting: [CheckedContinuation<Void, Never>] = []

        init(_ viewModel: EditorViewModel) {
            viewModel.automaticBackupSleep = { [weak self] delay in
                guard let self else { return }
                requestedDelays.append(delay)
                await withCheckedContinuation { self.waiting.append($0) }
            }
        }

        /// Lets a just-scheduled delay start waiting, ends every pending delay, then
        /// lets the woken work run until `done` holds. Bounded by yields, not time.
        func advance(until done: () -> Bool = { false }) async {
            for _ in 0..<10_000 where waiting.isEmpty { await Task.yield() }
            let woken = waiting
            waiting = []
            woken.forEach { $0.resume() }
            for _ in 0..<10_000 where !done() { await Task.yield() }
        }
    }

    @MainActor
    private final class FakeCloudBackupService: CloudBackupServicing {
        var isConfigured: Bool
        var isConnected: Bool
        var revokeSucceeds = true
        var summary: RemoteBackupSummary?
        var summaryError: Error?
        var failure: String?
        private(set) var connectCalls = 0
        private(set) var disconnectCalls = 0
        private(set) var backupCalls = 0
        private(set) var restoreCalls = 0
        private(set) var backgroundCalls = 0

        init(isConfigured: Bool, isConnected: Bool) {
            self.isConfigured = isConfigured
            self.isConnected = isConnected
        }

        var backgroundBackupFailureDescription: String? { failure }

        func connect() async throws {
            connectCalls += 1
            isConnected = true
        }

        func disconnect() async -> Bool {
            disconnectCalls += 1
            isConnected = false
            return revokeSucceeds
        }

        private(set) var recovered: [String] = []

        func recoverRevision(_ revision: BackupRevision, modelContext: ModelContext) async throws {
            recovered.append(revision.id)
        }

        func remoteBackupSummary() async throws -> RemoteBackupSummary? {
            if let summaryError { throw summaryError }
            return summary
        }

        func backupNow(modelContext: ModelContext) async throws {
            backupCalls += 1
        }

        func restoreNow(modelContext: ModelContext) async throws {
            restoreCalls += 1
        }

        var duringBackground: (() -> Void)?

        func backupInBackgroundIfPossible(modelContext: ModelContext) async {
            backgroundCalls += 1
            if backgroundCalls == 1 { duringBackground?() }
        }
    }
}

/// Closing the Mac window and quitting run a pending autosave now; with none pending
/// nothing is written, so a change that reached the library meanwhile is never overwritten.
@MainActor
struct PendingEditSaveTests {
    private static func library(
        companionStore: WritingCompanionStore? = nil,
        saveModelContext: @escaping (ModelContext) throws -> Void = { try $0.save() }
    ) throws -> (EditorViewModel, ModelContainer) {
        let schema = Schema([SongProject.self, TrashedSongProject.self, SyncDeletionRecord.self, SyncRecordingDeletion.self, Recording.self])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: schema, configurations: [configuration])
        let viewModel = EditorViewModel(companionStore: companionStore, saveModelContext: saveModelContext)
        viewModel.modelContext = container.mainContext
        return (viewModel, container)
    }

    private static func openSong(
        title: String = "Harbour Lights",
        companionStore: WritingCompanionStore? = nil,
        saveModelContext: @escaping (ModelContext) throws -> Void = { try $0.save() }
    ) throws -> (EditorViewModel, SongProject, ModelContainer) {
        let (viewModel, container) = try library(companionStore: companionStore, saveModelContext: saveModelContext)
        let song = SongProject(id: "s", title: title, lyrics: "ropes", theme: "", updatedAt: Date(timeIntervalSince1970: 1_000))
        container.mainContext.insert(song)
        try container.mainContext.save()
        viewModel.loadProject(song)
        return (viewModel, song, container)
    }

    private static func songs(_ container: ModelContainer) throws -> [SongProject] {
        try container.mainContext.fetch(FetchDescriptor<SongProject>())
    }

    @Test func aNewerStoredSongIsNotOverwrittenOnceTheAutosaveHasRun() async throws {
        let (viewModel, song, container) = try Self.openSong()
        viewModel.lyrics = "ropes and tide"
        viewModel.triggerAutoSave()
        await viewModel.waitForPendingAutoSaveForTesting()
        #expect(song.lyrics == "ropes and tide")
        let synced = Date(timeIntervalSince1970: 5_000_000_000)
        song.lyrics = "ropes, tide and a synced line"
        song.updatedAt = synced
        try container.mainContext.save()

        #expect(viewModel.savePendingEdit())

        #expect(song.lyrics == "ropes, tide and a synced line")
        #expect(song.updatedAt == synced)
    }

    @Test func leavingTheForegroundSavesTheWaitingEditWithoutDriveBackup() throws {
        let (viewModel, song, _) = try Self.openSong()
        #expect(!viewModel.cloudBackupConfigured)
        viewModel.onLyricsChanged("ropes and the last line before the app switcher")
        viewModel.triggerAutoSave()
        #expect(song.lyrics == "ropes")

        viewModel.saveBeforeLeavingForeground()

        #expect(song.lyrics == "ropes and the last line before the app switcher")
        #expect(viewModel.saveStatus != .failed)
    }

    @Test func aPendingTitleEditPreservesNewerStoredLyrics() throws {
        let (viewModel, song, container) = try Self.openSong()
        viewModel.title = "Harbour at Dusk"
        viewModel.triggerAutoSave()

        // Model a sync update already visible on the exact row the editor opened.
        song.lyrics = "ropes and a synced line"
        song.updatedAt = Date(timeIntervalSince1970: 2_000)
        try container.mainContext.save()
        #expect(viewModel.lyrics == "ropes")

        #expect(viewModel.savePendingEdit())

        #expect(song.title == "Harbour at Dusk")
        try #require(song.lyrics == "ropes and a synced line")

        // A later flush still sees the same stale lyrics in the editor.
        let savedAt = song.updatedAt
        #expect(viewModel.flushCurrentDraft())
        #expect(song.lyrics == "ropes and a synced line")
        #expect(song.updatedAt == savedAt)
    }

    @Test func aPendingLyricEditStillWinsOverNewerStoredLyrics() throws {
        let (viewModel, song, container) = try Self.openSong()
        viewModel.onLyricsChanged("ropes and the writer's line")
        viewModel.triggerAutoSave()

        song.lyrics = "ropes and a synced line"
        let syncedAt = Date(timeIntervalSince1970: 2_000)
        song.updatedAt = syncedAt
        try container.mainContext.save()

        #expect(viewModel.savePendingEdit())

        #expect(song.lyrics == "ropes and the writer's line")
        #expect(song.updatedAt > syncedAt)
    }

    @Test func typingTheLiteralUntitledTitlePersistsIt() throws {
        let (viewModel, _, container) = try Self.openSong(title: "")
        #expect(viewModel.title.isEmpty)
        viewModel.title = "Untitled Song"
        viewModel.triggerAutoSave()

        #expect(viewModel.savePendingEdit())

        let reader = ModelContext(container)
        let stored = try #require(try reader.fetch(FetchDescriptor<SongProject>()).first)
        try #require(stored.title == "Untitled Song")
        let reopened = try #require(try Self.songs(container).first)
        viewModel.loadProject(reopened)
        #expect(viewModel.title == "Untitled Song")
    }

    @Test func restoringANotebookVersionReplacesAllStoredFields() throws {
        let store = WritingCompanionStore(inMemory: true)
        let (viewModel, song, container) = try Self.openSong(companionStore: store)
        let version = DraftVersion(title: "Earlier", lyrics: "ropes", theme: "")
        viewModel.companion.versions = [version]

        song.lyrics = "ropes and a synced line"
        song.theme = "synced theme"
        song.updatedAt = Date(timeIntervalSince1970: 2_000)
        try container.mainContext.save()

        viewModel.restoreVersion(version)

        let checkpoint = try #require(viewModel.companion.versions.first)
        #expect(checkpoint.title == "Harbour Lights")
        #expect(checkpoint.lyrics == "ropes")
        #expect(checkpoint.theme.isEmpty)

        let reader = ModelContext(container)
        let stored = try #require(try reader.fetch(FetchDescriptor<SongProject>()).first)
        #expect(stored.title == version.title)
        #expect(stored.lyrics == version.lyrics)
        #expect(stored.theme == version.theme)

        let reopened = try #require(try Self.songs(container).first)
        viewModel.loadProject(reopened)
        #expect(viewModel.title == version.title)
        #expect(viewModel.lyrics == version.lyrics)
        #expect(viewModel.theme == version.theme)
    }

    @Test(arguments: [false, true])
    func failedVersionRestoreRetriesUnlessTheWriterEdits(editBeforeRetry: Bool) async throws {
        let version = DraftVersion(title: "Earlier", lyrics: "ropes", theme: "")
        var failRestore = true
        let (viewModel, song, container) = try Self.openSong(companionStore: WritingCompanionStore(inMemory: true)) { context in
            // Let the outgoing checkpoint save, then fail the selected version's write once.
            if failRestore, context.changedModelsArray.contains(where: { ($0 as? SongProject)?.title == version.title }) {
                failRestore = false
                throw CocoaError(.fileWriteUnknown)
            }
            try context.save()
        }
        func storedSong() throws -> SongProject {
            let reader = ModelContext(container)
            return try #require(try reader.fetch(FetchDescriptor<SongProject>()).first)
        }
        song.lyrics = "synced lyrics"
        song.theme = "synced theme"
        try container.mainContext.save()

        viewModel.restoreVersion(version)
        try #require(viewModel.saveStatus == .failed)
        try #require(try storedSong().title == "Harbour Lights")
        try #require(try storedSong().lyrics == "synced lyrics")

        if editBeforeRetry { viewModel.title = "Writer's title" }
        viewModel.triggerAutoSave()
        await viewModel.waitForPendingAutoSaveForTesting()
        try #require(viewModel.saveStatus == .saved)
        let retried = try storedSong()
        #expect(retried.title == (editBeforeRetry ? "Writer's title" : version.title))
        #expect(retried.lyrics == (editBeforeRetry ? "synced lyrics" : version.lyrics))
        #expect(retried.theme == (editBeforeRetry ? "synced theme" : version.theme))

        song.lyrics = "newer synced lyrics"
        try container.mainContext.save()
        viewModel.theme = "Writer's theme"
        await viewModel.waitForPendingAutoSaveForTesting()
        let edited = try storedSong()
        #expect(edited.theme == "Writer's theme")
        #expect(edited.lyrics == "newer synced lyrics")
    }

    @Test func aPendingEditIsWrittenNow() throws {
        let (viewModel, song, container) = try Self.openSong()
        _ = container
        viewModel.lyrics = "ropes and tide"
        viewModel.triggerAutoSave()

        #expect(viewModel.savePendingEdit())

        #expect(song.lyrics == "ropes and tide")
    }

    @Test func aNewSongGivenOnlyATitleIsCreated() throws {
        let (viewModel, container) = try Self.library()
        viewModel.newProject()
        viewModel.title = "Paper Moon"
        viewModel.triggerAutoSave()

        #expect(viewModel.savePendingEdit())

        #expect(try Self.songs(container).map(\.title) == ["Paper Moon"])
    }

    @Test func wordsTypedAfterTrashingTheOpenSongAreSaved() throws {
        let (viewModel, _, container) = try Self.openSong()
        #expect(viewModel.moveProjectToTrash(try #require(Self.songs(container).first)))
        viewModel.lyrics = "a fresh start"
        viewModel.triggerAutoSave()

        #expect(viewModel.savePendingEdit())

        #expect(try Self.songs(container).map(\.lyrics) == ["a fresh start"])
    }

    @Test func aSaveThatCannotWriteReturnsFalse() throws {
        let (viewModel, _, container) = try Self.openSong()
        _ = container
        viewModel.modelContext = nil
        viewModel.lyrics = "ropes and tide"
        viewModel.triggerAutoSave()

        #expect(!viewModel.savePendingEdit())
        #expect(!viewModel.savePendingEdit(), "a failed save is still reported")
    }

    @Test func theLoadedRowIsKnownUntilANewSong() throws {
        let (viewModel, song, container) = try Self.openSong()
        _ = container
        #expect(viewModel.loadedProjectRow == song.persistentModelID)

        viewModel.newProject()

        #expect(viewModel.loadedProjectRow == nil)
    }

    @Test func anAutosaveScheduledForTheSongBeforeIsNotWrittenIntoTheOpenOne() throws {
        let (viewModel, _, container) = try Self.openSong()
        let other = SongProject(id: "b", title: "Paper Moon", lyrics: "old line", theme: "night")
        container.mainContext.insert(other)
        try container.mainContext.save()
        // Loading sets the theme while the first song is still current, which schedules an autosave for it.
        viewModel.loadProject(other)
        other.lyrics = "a synced line"
        try container.mainContext.save()

        #expect(viewModel.savePendingEdit())

        #expect(other.lyrics == "a synced line")
    }

    @Test func aFailedSaveWithNothingWaitingIsReportedNotWritten() throws {
        let (viewModel, song, container) = try Self.openSong()
        viewModel.modelContext = nil
        #expect(!viewModel.flushCurrentDraft())
        viewModel.modelContext = container.mainContext
        song.lyrics = "ropes and a synced line"
        try container.mainContext.save()

        #expect(!viewModel.savePendingEdit())

        #expect(song.lyrics == "ropes and a synced line")
    }
}
