import Foundation
import Testing
@testable import Writers_Block

/// The iOS Settings hub's one-line status under each row, and when the
/// AI & Models save bar shows.
struct SettingsHubStatusTests {
    @Test
    func aiStatusNamesTheProviderAndModelAndFlagsAnUnsavedKey() {
        #expect(SettingsView.aiStatus(provider: .claude, modelName: "Claude Sonnet", localModelName: "Apple Intelligence", hasUnsavedKeys: false)
            == "Claude · Claude Sonnet")
        #expect(SettingsView.aiStatus(provider: .local, modelName: "Local Model", localModelName: "Apple Intelligence", hasUnsavedKeys: false)
            == "Local · Apple Intelligence")
        #expect(SettingsView.aiStatus(provider: .gemini, modelName: "Gemini Flash", localModelName: "Apple Intelligence", hasUnsavedKeys: true)
            == "Gemini · Gemini Flash · Unsaved key")
    }

    @Test
    func localModelNameIsAppleIntelligenceUnlessAGemmaModelIsChosen() throws {
        let gemma = try #require(GGUFDownloadCatalog.options.first)
        let custom = GGUFCustomModel(id: "mine", displayName: "My Model", fileName: "mine.gguf")

        #expect(SettingsView.localModelName(engine: .appleIntelligence, engineAvailable: true, selectedFileName: gemma.fileName, customModels: [])
            == "Apple Intelligence")
        // Without the engine in the build, Local runs on Apple Intelligence whatever was chosen.
        #expect(SettingsView.localModelName(engine: .gemma, engineAvailable: false, selectedFileName: gemma.fileName, customModels: [])
            == "Apple Intelligence")
        #expect(SettingsView.localModelName(engine: .gemma, engineAvailable: true, selectedFileName: gemma.fileName, customModels: [])
            == gemma.title)
        #expect(SettingsView.localModelName(engine: .gemma, engineAvailable: true, selectedFileName: "mine.gguf", customModels: [custom])
            == "My Model")
        #expect(SettingsView.localModelName(engine: .gemma, engineAvailable: true, selectedFileName: nil, customModels: [custom])
            == "No Gemma model")
    }

    @Test
    func editorStatusCountsTheSwitchesThatAreOn() {
        #expect(SettingsView.editorStatus(toggles: [true, false, true, true, false, false], hand: .right) == "3 active · Right hand")
        #expect(SettingsView.editorStatus(toggles: Array(repeating: false, count: 6), hand: .left) == "0 active · Left hand")
        #expect(SettingsView.editorStatus(toggles: Array(repeating: true, count: 6), hand: .right) == "6 active · Right hand")
    }

    @Test
    func backupStatusPairsICloudWithGoogleDrive() {
        #expect(SettingsView.backupStatus(iCloud: .on, drive: .notConnected) == "iCloud On · Drive not connected")
        #expect(SettingsView.backupStatus(iCloud: .noAccount, drive: .connected(lastBackupAt: Date())) == "iCloud Off · Drive connected")
        #expect(SettingsView.backupStatus(iCloud: .localOnlyFallback, drive: .connected(lastBackupAt: nil)) == "iCloud Off · Drive not backed up yet")
        #expect(SettingsView.backupStatus(iCloud: .temporarilyUnavailable, drive: .backingUp) == "iCloud Paused · Drive backing up…")
        #expect(SettingsView.backupStatus(iCloud: .checking, drive: .pending) == "iCloud Checking… · Drive waiting to back up")
        #expect(SettingsView.backupStatus(iCloud: .on, drive: .failed(reason: "Offline", lastBackupAt: nil)) == "iCloud On · Drive needs attention")
    }

    @Test
    func keySaveBarShowsOnlyWithAnUnsavedKeyAConfirmationOrAnError() {
        #expect(!SettingsView.showsKeySaveBar(hasUnsavedKeys: false, savedConfirmation: false, saveError: nil))
        #expect(SettingsView.showsKeySaveBar(hasUnsavedKeys: true, savedConfirmation: false, saveError: nil))
        #expect(SettingsView.showsKeySaveBar(hasUnsavedKeys: false, savedConfirmation: true, saveError: nil))
        #expect(SettingsView.showsKeySaveBar(hasUnsavedKeys: false, savedConfirmation: false, saveError: "Keychain locked"))
    }

    @MainActor
    @Test
    func openSettingsRoutesDirectlyOnlyWhenAsked() {
        let viewModel = EditorViewModel()
        viewModel.openSettings(destination: .aiModels)
        #expect(viewModel.showSettingsSheet)
        #expect(viewModel.settingsInitialDestination == .aiModels)

        viewModel.openSettings()
        #expect(viewModel.showSettingsSheet)
        #expect(viewModel.settingsInitialDestination == nil)
    }

    @Test
    func closePromptSaveFailureRoutesBackToAiModels() {
        #expect(SettingsView.pathAfterClosePromptSave(saved: false, currentPath: []) == [.aiModels])
        #expect(SettingsView.pathAfterClosePromptSave(saved: false, currentPath: [.editor]) == [.aiModels])
        #expect(SettingsView.pathAfterClosePromptSave(saved: false, currentPath: [.backup]) == [.aiModels])
        #expect(SettingsView.pathAfterClosePromptSave(saved: false, currentPath: [.aiModels]) == [.aiModels])
        #expect(SettingsView.pathAfterClosePromptSave(saved: true, currentPath: []) == [])
    }
}
