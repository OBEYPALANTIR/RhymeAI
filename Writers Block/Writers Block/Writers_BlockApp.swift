import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif
import SwiftData
import CloudKit
import CoreData
import Combine
import os

/// iCloud sync for the library, with the reason when it is off.
enum CloudSyncStatus: Equatable {
    case checking
    case on
    case noAccount
    case restricted
    /// The iCloud store could not be opened, so the library is local only.
    case localOnlyFallback
    case temporarilyUnavailable
}

final class AppPersistenceState: ObservableObject {
    @Published var persistenceDegraded: Bool
    @Published var cloudSyncStatus: CloudSyncStatus

    private let usesCloudBackedStore: Bool
    private let cloudContainerIdentifier = "iCloud.ShaydeTree.Writers-Block"

    init(
        persistenceDegraded: Bool,
        cloudSyncStatus: CloudSyncStatus,
        usesCloudBackedStore: Bool
    ) {
        self.persistenceDegraded = persistenceDegraded
        self.cloudSyncStatus = cloudSyncStatus
        self.usesCloudBackedStore = usesCloudBackedStore
    }

    func refreshCloudSyncStatus() {
        guard usesCloudBackedStore else {
            cloudSyncStatus = .localOnlyFallback
            return
        }

        cloudSyncStatus = FileManager.default.ubiquityIdentityToken == nil ? .noAccount : .checking

        CKContainer(identifier: cloudContainerIdentifier).accountStatus { [weak self] status, error in
            DispatchQueue.main.async {
                guard let self else { return }
                self.cloudSyncStatus = Self.resolvedStatus(accountStatus: status, error: error)
            }
        }
    }

    static func initialCloudSyncStatus(usesCloudBackedStore: Bool) -> CloudSyncStatus {
        guard usesCloudBackedStore else { return .localOnlyFallback }
        return FileManager.default.ubiquityIdentityToken == nil ? .noAccount : .checking
    }

    static func resolvedStatus(accountStatus: CKAccountStatus, error: Error?) -> CloudSyncStatus {
        if error != nil { return .temporarilyUnavailable }
        switch accountStatus {
        case .available: return .on
        case .noAccount: return .noAccount
        case .restricted: return .restricted
        case .couldNotDetermine, .temporarilyUnavailable: return .temporarilyUnavailable
        @unknown default: return .temporarilyUnavailable
        }
    }
}

struct ModelContainerBootstrap {
    let container: ModelContainer?
    let persistenceDegraded: Bool
    let cloudSyncStatus: CloudSyncStatus
    let usesCloudBackedStore: Bool

    /// One container per process: the app's scene and its App Intents (which can
    /// run with no scene) share it, so two never open the CloudKit store at once.
    static let shared = Writers_BlockApp.makeModelContainer()

    // `groupContainer: .none` keeps the store in Application Support: with the App
    // Group entitlement the default (.automatic) would move it into the group container.
    static func cloudKitConfiguration(schema: Schema) -> ModelConfiguration {
        ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: false,
            groupContainer: .none,
            cloudKitDatabase: .private("iCloud.ShaydeTree.Writers-Block")
        )
    }

    static func localConfiguration(schema: Schema) -> ModelConfiguration {
        ModelConfiguration(schema: schema, isStoredInMemoryOnly: false, groupContainer: .none, cloudKitDatabase: .none)
    }
}


#if canImport(UIKit)
final class ModelDownloadAppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        handleEventsForBackgroundURLSession identifier: String,
        completionHandler: @escaping () -> Void
    ) {
        guard identifier == GGUFDownloadManager.backgroundIdentifier else {
            completionHandler()
            return
        }
        GGUFDownloadManager.shared.backgroundCompletionHandler = completionHandler
    }
}
#endif

@main
struct Writers_BlockApp: App {
    #if canImport(UIKit)
    @UIApplicationDelegateAdaptor(ModelDownloadAppDelegate.self) private var downloadDelegate
    #endif
    #if os(macOS)
    @NSApplicationDelegateAdaptor(MacAppDelegate.self) private var macDelegate
    #endif
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(AppAppearanceStyle.storageKey)
    private var appearanceRawValue = AppAppearanceStyle.ink.rawValue
    @StateObject private var viewModel = EditorViewModel(
        backupService: BackupService.shared,
        recordingLibrary: BackupService.shared.library,
        defaults: UITestFlags.editorDefaults()
    )
    @StateObject private var persistenceState: AppPersistenceState
    @StateObject private var ggufDownloadManager = GGUFDownloadManager.shared
    #if os(macOS)
    @StateObject private var workspace = MacWorkspaceModel()
    @AppStorage(MacQuickCaptureView.shownKey) private var showsMenuBarQuickCapture = true
    #endif

    private let sharedModelContainer: ModelContainer?

    private var appearance: AppAppearanceStyle {
        AppAppearanceStyle.resolve(appearanceRawValue)
    }

    private var appearanceBinding: Binding<AppAppearanceStyle> {
        Binding(
            get: { appearance },
            set: { newAppearance in
                guard newAppearance != appearance else { return }
                AppearanceCrossfade.perform(
                    dissolves: AppearanceCrossfade.dissolves(from: appearance, to: newAppearance)
                ) { appearanceRawValue = newAppearance.rawValue }
            }
        )
    }

    init() {
        RetiredPreferences.remove()
        #if DEBUG
        CloudKitSchemaInitializer.runIfRequested()
        #endif
        let bootstrap = ModelContainerBootstrap.shared
        if let action = UITestFlags.oneLinerPendingAction() {
            OneLinerRouter.shared.request(action)
        }
        _persistenceState = StateObject(
            wrappedValue: AppPersistenceState(
                persistenceDegraded: bootstrap.persistenceDegraded,
                cloudSyncStatus: bootstrap.cloudSyncStatus,
                usesCloudBackedStore: bootstrap.usesCloudBackedStore
            )
        )
        sharedModelContainer = bootstrap.container
    }

    static let editorWindowID = "editor"

    var body: some Scene {
        WindowGroup(id: Self.editorWindowID) {
            Group {
                if let sharedModelContainer {
                    ContentView()
                        .modelContainer(sharedModelContainer)
                        #if os(macOS)
                        .environmentObject(workspace)
                        #endif
                } else {
                    VStack(spacing: 12) {
                        Image(systemName: "externaldrive.badge.exclamationmark")
                            .font(.largeTitle)
                            .foregroundStyle(appearance.palette.warning)
                        Text("Your library couldn't be opened; changes won't be saved this session.")
                            .font(.headline)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .foregroundStyle(appearance.palette.primaryInk)
                    .background(appearance.palette.canvas)
                }
            }
            #if os(macOS)
            // One window on shared state: an incoming writersblock:// link goes to the
            // open window instead of making the group open another.
            .handlesExternalEvents(preferring: ["*"], allowing: ["*"])
            #endif
            .modifier(appEnvironment)
            .safeAreaInset(edge: .top) {
                persistenceDegradedBanner
            }
            .task {
                #if os(macOS)
                // Quit runs the open song's pending autosave first (MacAppDelegate).
                macDelegate.viewModel = viewModel
                #endif
                UITestFlags.seedCustomGGUFModelIfRequested()
                UITestFlags.seedInstalledGGUFModelIfRequested()
                persistenceState.refreshCloudSyncStatus()
                // Launch only: the week-old rule keeps takes of lines still syncing.
                reconcileOneLinerAudio()
                publishOneLinersSnapshot()
                // A recording activity left by a process that ended has no take behind it.
                #if os(iOS)
                if !OneLinerRouter.shared.isRecording { await OneLinerActivityAttributes.endAll() }
                #endif
            }
            .task {
                // After the first frames, so launch is not competing with it.
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                await RhymeIndex.warmUpInBackground()
            }
            // iCloud delivered changes: new or removed recordings get their files.
            .onReceive(NotificationCenter.default.publisher(for: .NSPersistentStoreRemoteChange).receive(on: RunLoop.main)) { _ in
                Task { await viewModel.reconcileRecordings() }
                publishOneLinersSnapshot()
            }
            // The widgets follow the chosen appearance.
            .onChange(of: appearanceRawValue) { _, _ in publishOneLinersSnapshot() }
            .onChange(of: scenePhase) { _, phase in
                switch phase {
                case .active:
                    viewModel.refreshCloudBackupState()
                    persistenceState.refreshCloudSyncStatus()
                case .inactive:
                    // The app switcher shows the app as inactive, and a swipe-away from there
                    // ends it without a move to the background: save the waiting edit now.
                    viewModel.saveBeforeLeavingForeground()
                case .background:
                    // Saved whether or not Drive backup is set up; the backup below only
                    // runs when it is.
                    viewModel.saveBeforeLeavingForeground()
                    #if os(iOS)
                    // The audio background mode is for a recording voice memo only:
                    // playback stops here as it did before the app could run in the
                    // background. A recording memo carries on (One Liners stop their
                    // own take in their capture view).
                    viewModel.voiceMemoService.stopPlaybackIfActive()
                    OneLinerPlayer.stopAll()
                    #endif
                    // Back up now rather than at the end of a pending countdown.
                    // Ask for run time past the move to the background so the backup
                    // can finish and reconcile the open draft instead of being
                    // suspended part-way. The system may still end it early.
                    let assertion = BackgroundTaskAssertion(name: "Cloud backup")
                    Task {
                        await viewModel.runCloudBackupOnBackgroundIfPossible()
                        assertion.end()
                    }
                default:
                    break
                }
            }
        }
        #if os(macOS)
        .defaultSize(width: 1160, height: 780)
        .commands { MacAppCommands(viewModel: viewModel, workspace: workspace) }
        #endif

        #if os(macOS)
        MenuBarExtra("Catch a One Liner", systemImage: "text.quote", isInserted: $showsMenuBarQuickCapture) {
            MacQuickCaptureView(container: persistenceState.persistenceDegraded ? nil : sharedModelContainer)
                .modifier(appEnvironment)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
                .frame(width: 600)
                .frame(minHeight: 320, idealHeight: 520, maxHeight: 760)
                .modifier(appEnvironment)
        }
        #endif
    }

    /// The objects and appearance every scene's root view reads.
    private var appEnvironment: AppEnvironmentModifier {
        AppEnvironmentModifier(
            viewModel: viewModel,
            persistenceState: persistenceState,
            ggufDownloadManager: ggufDownloadManager,
            appearance: appearance,
            appearanceBinding: appearanceBinding
        )
    }

    private func reconcileOneLinerAudio() {
        guard let sharedModelContainer else { return }
        try? OneLinersStore(context: sharedModelContainer.mainContext).reconcileAudioFiles()
    }

    /// Lines another device added, and the appearance, reach the widgets too.
    private func publishOneLinersSnapshot() {
        // A library that failed to open would show the widgets an empty pool.
        guard let sharedModelContainer, !persistenceState.persistenceDegraded else { return }
        OneLinersStore(context: sharedModelContainer.mainContext).publishSnapshot()
    }

    @ViewBuilder
    private var persistenceDegradedBanner: some View {
        if persistenceState.persistenceDegraded {
            Label(
                "Your library couldn't be opened; changes won't be saved this session.",
                systemImage: "exclamationmark.triangle.fill"
            )
            .font(.caption.weight(.semibold))
            .foregroundStyle(appearance.palette.warning)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .foregroundStyle(appearance.palette.primaryInk)
            .background(appearance.palette.surface)
        }
    }

    fileprivate static func makeModelContainer() -> ModelContainerBootstrap {
        let schema = Schema([
            SongProject.self,
            TrashedSongProject.self,
            SyncDeletionRecord.self,
            SyncRecordingDeletion.self,
            Recording.self,
            OneLiner.self,
            TrashedOneLiner.self,
        ])
        let logger = Logger(subsystem: "ShaydeTree.Writers-Block", category: "storage")

        let isHostedUnitTest = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        if ProcessInfo.processInfo.arguments.contains("--ui-test-in-memory-store") || isHostedUnitTest {
            let inMemory = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
            do {
                return ModelContainerBootstrap(
                    container: try ModelContainer(for: schema, configurations: [inMemory]),
                    persistenceDegraded: false,
                    cloudSyncStatus: .localOnlyFallback,
                    usesCloudBackedStore: false
                )
            } catch {
                logger.error("UI-test in-memory ModelContainer failed: \(error)")
                return ModelContainerBootstrap(
                    container: nil,
                    persistenceDegraded: true,
                    cloudSyncStatus: .localOnlyFallback,
                    usesCloudBackedStore: false
                )
            }
        }

        // CloudKit init can fail at runtime (signed-out iCloud, entitlement change,
        // corrupted store). Falling back keeps the app usable instead of crash-looping;
        // a CloudKit-less container still reads/writes the same local store.
        // The unsigned persistent UI-test bundle cannot initialize CloudKit's
        // asynchronous store setup. Keep its relaunch test local to its own app data.
        if !ProcessInfo.processInfo.arguments.contains("--ui-test-local-store"), hasCloudKitEntitlement {
            let cloudKit = ModelContainerBootstrap.cloudKitConfiguration(schema: schema)
            do {
                return ModelContainerBootstrap(
                    container: try ModelContainer(for: schema, configurations: [cloudKit]),
                    persistenceDegraded: false,
                    cloudSyncStatus: AppPersistenceState.initialCloudSyncStatus(usesCloudBackedStore: true),
                    usesCloudBackedStore: true
                )
            } catch {
                logger.error("CloudKit ModelContainer failed, falling back to local-only: \(error)")
            }
        }

        let localOnly = ModelContainerBootstrap.localConfiguration(schema: schema)
        do {
            return ModelContainerBootstrap(
                container: try ModelContainer(for: schema, configurations: [localOnly]),
                persistenceDegraded: false,
                cloudSyncStatus: AppPersistenceState.initialCloudSyncStatus(usesCloudBackedStore: false),
                usesCloudBackedStore: false
            )
        } catch {
            logger.error("Local ModelContainer failed, falling back to in-memory: \(error)")
        }

        let inMemory = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        do {
            return ModelContainerBootstrap(
                container: try ModelContainer(for: schema, configurations: [inMemory]),
                persistenceDegraded: true,
                cloudSyncStatus: AppPersistenceState.initialCloudSyncStatus(usesCloudBackedStore: false),
                usesCloudBackedStore: false
            )
        } catch {
            logger.error("In-memory ModelContainer failed; showing degraded launch screen: \(error)")
            return ModelContainerBootstrap(
                container: nil,
                persistenceDegraded: true,
                cloudSyncStatus: AppPersistenceState.initialCloudSyncStatus(usesCloudBackedStore: false),
                usesCloudBackedStore: false
            )
        }
    }
}

extension Writers_BlockApp {
    /// A Mac build signed without a provisioning profile (a local run) has no
    /// iCloud entitlement, and CloudKit then traps instead of throwing, so the
    /// library opens local-only. iOS always carries the entitlement.
    fileprivate static var hasCloudKitEntitlement: Bool {
        #if os(macOS)
        guard let task = SecTaskCreateFromSelf(nil) else { return false }
        let services = SecTaskCopyValueForEntitlement(task, "com.apple.developer.icloud-services" as CFString, nil)
        return (services as? [String])?.contains("CloudKit") == true
        #else
        return true
        #endif
    }
}

private struct AppEnvironmentModifier: ViewModifier {
    let viewModel: EditorViewModel
    let persistenceState: AppPersistenceState
    let ggufDownloadManager: GGUFDownloadManager
    let appearance: AppAppearanceStyle
    let appearanceBinding: Binding<AppAppearanceStyle>

    func body(content: Content) -> some View {
        content
            .environmentObject(viewModel)
            .environmentObject(persistenceState)
            .environmentObject(ggufDownloadManager)
            .environment(\.appAppearanceStyle, appearance)
            .environment(\.appAppearanceBinding, appearanceBinding)
            .preferredColorScheme(appearance.preferredColorScheme)
            .tint(appearance.palette.action)
            .modifier(UITestDynamicTypeSizeModifier())
    }
}

private struct UITestDynamicTypeSizeModifier: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        if UITestFlags.isEnabled(UITestFlags.accessibilityTextSize) {
            content.environment(\.dynamicTypeSize, .accessibility3)
        } else {
            content
        }
    }
}

@MainActor
private final class BackgroundTaskAssertion {
    #if canImport(UIKit)
    private var identifier = UIBackgroundTaskIdentifier.invalid

    init(name: String) {
        identifier = UIApplication.shared.beginBackgroundTask(withName: name) { [weak self] in
            MainActor.assumeIsolated { self?.end() }
        }
    }

    func end() {
        guard identifier != .invalid else { return }
        UIApplication.shared.endBackgroundTask(identifier)
        identifier = .invalid
    }
    #else
    // A Mac app keeps running in the background; there is nothing to request.
    init(name: String) {}
    func end() {}
    #endif
}

/// Ink and Paper dissolve into each other as one composited frame on the
/// 260ms state tier, like laying a fresh sheet over the page, instead of each
/// surface, UIKit text view and system control recolouring on its own clock.
/// A switch to or from Graphite applies at once: a cross-fade between light
/// and dark passes through a mid-grey where ink and page meet (about 1.2:1).
/// Reduce Motion, and the Mac, always apply at once. Android follows the same rule.
enum AppearanceCrossfade {
    static func dissolves(from old: AppAppearanceStyle, to new: AppAppearanceStyle) -> Bool {
        old.preferredColorScheme == new.preferredColorScheme
    }

    @MainActor
    static func perform(dissolves: Bool, _ change: @escaping () -> Void) {
        #if os(iOS)
        // The key window of the scene in front, not whichever scene's window
        // happens to be key when several are connected on iPad.
        guard dissolves,
              !UIAccessibility.isReduceMotionEnabled,
              let window = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene })
                .first(where: { $0.activationState == .foregroundActive })?
                .keyWindow
        else { return change() }
        UIView.transition(
            with: window,
            duration: RhymeAITokens.Motion.stateDuration,
            // Rapid taps start from what is on screen and converge on the last choice.
            options: [.transitionCrossDissolve, .allowUserInteraction, .beginFromCurrentState, .curveEaseInOut],
            animations: change
        )
        #else
        change()
        #endif
    }
}
