#if os(macOS)
import AppKit
import SwiftData
import SwiftUI
import Testing
@testable import Writers_Block

@MainActor
struct MacFrostTests {
    @Test(arguments: [false, true], [false, true])
    func solidFallbackAndStrongBorderFollowAccessibilitySettings(reduceTransparency: Bool, increasedContrast: Bool) {
        let expected = reduceTransparency || increasedContrast
        #expect(FrostedBarSurfacePolicy.usesSolidFallback(
            reduceTransparency: reduceTransparency,
            increasedContrast: increasedContrast
        ) == expected)
        #expect(FrostedBarSurfacePolicy.usesStrongBorder(
            reduceTransparency: reduceTransparency,
            increasedContrast: increasedContrast
        ) == expected)
    }

    @Test
    func frostedTintOpacitiesMatchAppearanceContract() {
        #expect(FrostedBarSurfacePolicy.tintOpacity(for: .ink) == 0.40)
        #expect(FrostedBarSurfacePolicy.tintOpacity(for: .paper) == 0.40)
        #expect(FrostedBarSurfacePolicy.tintOpacity(for: .graphite) == 0.35)

        #expect(FrostedBarSurfacePolicy.popoverTintOpacity(for: .ink) == 0.78)
        #expect(FrostedBarSurfacePolicy.popoverTintOpacity(for: .paper) == 0.78)
        #expect(FrostedBarSurfacePolicy.popoverTintOpacity(for: .graphite) == 0.76)
    }

    @Test
    func resizingEvictsTheColdestPathAndKeepsThreeHotPanes() {
        let cache = AppearanceTexturePathCache()
        let hotPanes: [(AppAppearanceStyle, AppearanceTextureLayer, CGRect)] = [
            (.ink, .grain, CGRect(x: 0, y: 0, width: 260, height: 900)),
            (.paper, .paperRules, CGRect(x: 0, y: 0, width: 740, height: 900)),
            (.graphite, .grain, CGRect(x: 0, y: 0, width: 360, height: 900)),
        ]
        func readHotPanes() {
            for (appearance, layer, rect) in hotPanes {
                _ = cache.path(for: appearance, layer: layer, in: rect)
            }
        }
        func readResizeStep(_ step: Int) {
            _ = cache.path(for: .paper, layer: .grain, in: CGRect(x: 0, y: 0, width: 700 + step, height: 900))
        }

        readHotPanes()
        for step in 0..<32 {
            readResizeStep(step)
            let count = cache.generatedPathCount
            readHotPanes()
            #expect(cache.generatedPathCount == count, "Hot panes at resize step \(step)")
        }
        #expect(cache.generatedPathCount == 35)

        // Three hot keys and 21 resize sizes fit. Reading the oldest survivor
        // must promote it so the next miss evicts the next-oldest size instead.
        readResizeStep(11)
        #expect(cache.generatedPathCount == 35)
        readResizeStep(10)
        #expect(cache.generatedPathCount == 36)
        readResizeStep(11)
        #expect(cache.generatedPathCount == 36)
        readResizeStep(12)
        #expect(cache.generatedPathCount == 37)

        cache.reset()
        #expect(cache.generatedPathCount == 0)
        readHotPanes()
        #expect(cache.generatedPathCount == 3)
    }

    @Test
    func texturePathsReuseRoundedOriginsAndSizes() {
        let cache = AppearanceTexturePathCache()
        let first = cache.path(for: .paper, layer: .paperRules,
                               in: CGRect(x: 0.1, y: -0.2, width: 393.1, height: 852.2))
        let jittered = cache.path(for: .paper, layer: .paperRules,
                                  in: CGRect(x: 0.4, y: -0.4, width: 393.4, height: 852.4))
        let portrait = cache.path(for: .paper, layer: .paperRules,
                                  in: CGRect(x: 0, y: 0, width: 393, height: 852))
        #expect(first == jittered && first == portrait)
        #expect(cache.generatedPathCount == 1)

        let landscape = cache.path(for: .paper, layer: .paperRules,
                                   in: CGRect(x: 0, y: 0, width: 852, height: 393))
        let shifted = cache.path(for: .paper, layer: .paperRules,
                                 in: CGRect(x: 1, y: 0, width: 393, height: 852))
        #expect(portrait != landscape && portrait != shifted)
        #expect(cache.generatedPathCount == 3)
    }

    @Test(arguments: AppAppearanceStyle.allCases)
    func secondaryPagesAndRecordingNoticeRender(appearance: AppAppearanceStyle) async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let memosRoot = folder.appendingPathComponent("Memos")
        let projectFolder = memosRoot.appendingPathComponent("song")
        try FileManager.default.createDirectory(at: projectFolder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let defaults = try #require(UserDefaults(suiteName: folder.lastPathComponent))
        defer { defaults.removePersistentDomain(forName: folder.lastPathComponent) }

        let schema = Schema([
            SongProject.self, TrashedSongProject.self, OneLiner.self, TrashedOneLiner.self,
            Recording.self, SyncDeletionRecord.self, SyncRecordingDeletion.self,
        ])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: schema, configurations: [configuration])
        let library = RecordingLibrary(memosRoot: memosRoot, trashRoot: folder.appendingPathComponent("Trash"), defaults: defaults)
        let voiceMemoService = VoiceMemoService(stagingRoot: folder.appendingPathComponent("Staging"))
        let editor = EditorViewModel(
            voiceMemoService: voiceMemoService,
            keychainStore: InMemoryKeychainStore(),
            recordingLibrary: library,
            defaults: defaults
        )
        editor.importRoot = folder.appendingPathComponent("Imports")
        let workspace = MacWorkspaceModel()
        let context = container.mainContext
        context.insert(SongProject(id: "song", title: "Harbour Lights", lyrics: "ropes and tide"))
        for index in 0..<24 {
            context.insert(OneLiner(text: "A light in the harbour \(index)"))
            context.insert(TrashedSongProject(project: SongProject(title: "Low Tide \(index)", lyrics: "And out to sea")))
        }
        try context.save()
        editor.modelContext = context
        await editor.recordingsLaunchTask?.value

        // The recordings list reads real files and rows. Nothing opens an audio device.
        let audioFile = folder.appendingPathComponent("fixture.m4a")
        try AudioFixtures.long(seconds: 1, at: audioFile)
        let audio = try Data(contentsOf: audioFile)
        for index in 0..<24 {
            let take = Recording(projectId: "song", displayName: "Take \(index).m4a", audio: audio, recordedAt: Date())
            try audio.write(to: projectFolder.appendingPathComponent(take.storedName))
            context.insert(take)
        }
        try context.save()
        try #require(editor.recordingItems().count == 24)
        voiceMemoService.notice = "Recording saved"

        func configured(_ view: some View) -> some View {
            view.environment(\.appAppearanceStyle, appearance)
                .environment(\.colorScheme, appearance.preferredColorScheme)
                .environmentObject(editor)
                .environmentObject(workspace)
                .modelContainer(container)
        }

        try render(configured(MacRecordingsView()), page: "Recordings", appearance: appearance)
        try render(configured(OneLinersView()), page: "One Liners", appearance: appearance)
        try render(configured(TrashBinView()), page: "Trash", appearance: appearance)
        try render(configured(VoiceMemoRecordingBar()), page: "Recording notice", appearance: appearance, scrolls: false)
    }

    @Test
    func macFrostedWindowToolbarSyncsTitlebarAppearanceAndBackground() throws {
        func hostView(for appearance: AppAppearanceStyle) -> AnyView {
            AnyView(
                Color.clear
                    .frame(width: 480, height: 320)
                    .macFrostedWindowToolbar()
                    .environment(\.appAppearanceStyle, appearance)
            )
        }

        let controller = NSHostingController(rootView: hostView(for: .ink))
        let window = NSWindow(contentViewController: controller)
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        window.toolbarStyle = .preference
        window.setContentSize(NSSize(width: 480, height: 320))
        window.isReleasedWhenClosed = false
        defer { window.close() }

        for appearance in [AppAppearanceStyle.ink, .paper, .graphite] {
            controller.rootView = hostView(for: appearance)
            settle(controller.view, seconds: 0.25)

            #expect(!window.isVisible)
            #expect(window.titlebarAppearsTransparent)
            let expectedName: NSAppearance.Name = appearance == .graphite ? .darkAqua : .aqua
            #expect(window.appearance?.name == expectedName, "\(appearance) NSAppearance")

            let actual = try #require(window.backgroundColor?.usingColorSpace(.sRGB))
            let expected = try #require(NSColor(appearance.palette.canvas).usingColorSpace(.sRGB))
            #expect(abs(actual.redComponent - expected.redComponent) < 0.01, "\(appearance) background red")
            #expect(abs(actual.greenComponent - expected.greenComponent) < 0.01, "\(appearance) background green")
            #expect(abs(actual.blueComponent - expected.blueComponent) < 0.01, "\(appearance) background blue")
            #expect(abs(actual.alphaComponent - expected.alphaComponent) < 0.01, "\(appearance) background alpha")
        }
    }

    @Test(arguments: AppAppearanceStyle.allCases)
    func workspaceSettingsAndQuickCaptureRenderFrosted(appearance: AppAppearanceStyle) async throws {
        try await renderWorkspaceScenes(appearance: appearance)
    }

    private func renderWorkspaceScenes(appearance: AppAppearanceStyle) async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let memosRoot = folder.appendingPathComponent("Memos")
        let projectFolder = memosRoot.appendingPathComponent("song-0")
        try FileManager.default.createDirectory(at: projectFolder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let defaults = try #require(UserDefaults(suiteName: folder.lastPathComponent))
        defer { defaults.removePersistentDomain(forName: folder.lastPathComponent) }

        let schema = Schema([
            SongProject.self, TrashedSongProject.self, OneLiner.self, TrashedOneLiner.self,
            Recording.self, SyncDeletionRecord.self, SyncRecordingDeletion.self,
        ])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: schema, configurations: [configuration])
        let library = RecordingLibrary(memosRoot: memosRoot, trashRoot: folder.appendingPathComponent("Trash"), defaults: defaults)
        let voiceMemoService = VoiceMemoService(stagingRoot: folder.appendingPathComponent("Staging"))
        let editor = EditorViewModel(
            voiceMemoService: voiceMemoService,
            keychainStore: InMemoryKeychainStore(),
            recordingLibrary: library,
            defaults: defaults
        )
        editor.importRoot = folder.appendingPathComponent("Imports")
        let context = container.mainContext

        let lines = (1...45).map { "Line \($0) chasing harbour lights down the winter pier" }.joined(separator: "\n")
        let mainSong = SongProject(id: "song-0", title: "Harbour Lights", lyrics: lines, theme: "Winter harbour nostalgia")
        context.insert(mainSong)
        for index in 1..<24 {
            let song = SongProject(id: "song-\(index)", title: "Verse Sketch \(index)", lyrics: "Midnight rain on glass \(index)")
            song.updatedAt = Date().addingTimeInterval(TimeInterval(-index * 120))
            context.insert(song)
            context.insert(OneLiner(text: "Midnight rain on frosted glass \(index)"))
            context.insert(TrashedSongProject(project: SongProject(title: "Low Tide \(index)", lyrics: "And out to sea")))
        }
        try context.save()
        editor.modelContext = context
        await editor.recordingsLaunchTask?.value

        let audioFile = folder.appendingPathComponent("fixture.m4a")
        try AudioFixtures.long(seconds: 1, at: audioFile)
        let audio = try Data(contentsOf: audioFile)
        let secondFolder = memosRoot.appendingPathComponent("song-1")
        try FileManager.default.createDirectory(at: secondFolder, withIntermediateDirectories: true)
        for index in 0..<20 {
            let take = Recording(projectId: "song-0", displayName: "Take \(index).m4a", audio: audio, recordedAt: Date())
            try audio.write(to: projectFolder.appendingPathComponent(take.storedName))
            context.insert(take)
        }
        for index in 0..<10 {
            let take = Recording(projectId: "song-1", displayName: "Bridge \(index).m4a", audio: audio, recordedAt: Date().addingTimeInterval(-3600))
            try audio.write(to: secondFolder.appendingPathComponent(take.storedName))
            context.insert(take)
        }
        try context.save()

        editor.loadProject(mainSong)
        editor.selectedRange = NSRange(location: 0, length: 4)
        editor.suggestions = [
            SuggestedLine(text: "We trace the lantern glow across the stone", tier: 0),
            SuggestedLine(text: "Before the morning ferry slips alone", tier: 1),
            SuggestedLine(text: "And leave our heavy footprints in the snow", tier: 2),
        ]

        let persistenceState = AppPersistenceState(persistenceDegraded: false, cloudSyncStatus: .localOnlyFallback, usesCloudBackedStore: false)
        let suffix = appearance.displayName

        func wrap<V: View>(_ root: V) -> some View {
            root
                .environment(\.appAppearanceStyle, appearance)
                .preferredColorScheme(appearance.preferredColorScheme)
                .environmentObject(editor)
                .environmentObject(persistenceState)
                .environmentObject(GGUFDownloadManager.shared)
                .modelContainer(container)
        }

        let workspace = MacWorkspaceModel()
        workspace.windowOpen = true
        workspace.showsAssistant = true
        workspace.detail = .editor

        try renderFullWindow(
            wrap(MacWorkspaceView().environmentObject(workspace)),
            size: CGSize(width: 1160, height: 780),
            scrollOffset: 90,
            name: "Workspace-Editor-\(suffix)"
        )

        for (detail, label) in [
            (MacWorkspaceModel.Detail.recordings, "Workspace-Recordings"),
            (.oneLiners, "Workspace-OneLiners"),
            (.trash, "Workspace-Trash"),
        ] {
            workspace.detail = detail
            try renderFullWindow(
                wrap(MacWorkspaceView().environmentObject(workspace)),
                size: CGSize(width: 1160, height: 780),
                scrollOffset: 90,
                name: "\(label)-\(suffix)"
            )
        }

        let savedTab = UserDefaults.standard.string(forKey: MacSettingsTab.storageKey)
        defer {
            if let savedTab {
                UserDefaults.standard.set(savedTab, forKey: MacSettingsTab.storageKey)
            } else {
                UserDefaults.standard.removeObject(forKey: MacSettingsTab.storageKey)
            }
        }
        MacSettingsTab.select(.editor)
        try renderFullWindow(
            wrap(SettingsView().frame(width: 600, height: 520)),
            size: CGSize(width: 600, height: 520),
            scrollOffset: 90,
            name: "Settings-Editor-\(suffix)",
            usesFullSizeContentView: false,
            toolbarStyle: .preference
        )

        try renderFullWindow(
            wrap(MacQuickCaptureView(container: container)),
            size: CGSize(width: 300, height: 180),
            scrollOffset: 0,
            name: "QuickCapture-\(suffix)",
            appearance: appearance,
            fullSizeWindow: false
        )
    }

    private func renderFullWindow(
        _ content: some View,
        size: CGSize,
        scrollOffset: CGFloat,
        name: String,
        appearance: AppAppearanceStyle? = nil,
        fullSizeWindow: Bool = true,
        usesFullSizeContentView: Bool = true,
        toolbarStyle: NSWindow.ToolbarStyle = .automatic
    ) throws {
        let controller = NSHostingController(
            rootView: content.transaction { $0.disablesAnimations = true }
        )
        let window: NSWindow
        if fullSizeWindow {
            window = NSWindow(contentViewController: controller)
            window.styleMask = usesFullSizeContentView
                ? [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
                : [.titled, .closable, .miniaturizable, .resizable]
            window.toolbarStyle = toolbarStyle
            window.setContentSize(NSSize(width: size.width, height: size.height))
        } else {
            window = NSWindow(
                contentRect: NSRect(origin: .zero, size: size),
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            window.contentViewController = controller
        }
        if let appearance {
            window.appearance = NSAppearance(named: appearance == .graphite ? .darkAqua : .aqua)
        }
        window.isReleasedWhenClosed = false
        defer { window.close() }

        let host = controller.view
        settle(host, seconds: 0.45)
        if scrollOffset > 0 {
            scrollScrollableViews(in: host, y: scrollOffset)
            settle(host, seconds: 0.25)
        }

        let targetView = window.contentView?.superview ?? host
        let bounds = targetView.bounds
        #expect(!window.isVisible)
        #expect(bounds.width > 0 && bounds.height > 0, "\(name) window bounds")
        let bitmap = try #require(targetView.bitmapImageRepForCachingDisplay(in: bounds))
        targetView.cacheDisplay(in: bounds, to: bitmap)
        #expect(bitmap.pixelsWide > 0 && bitmap.pixelsHigh > 0, "\(name) bitmap dimensions")
        let png = try #require(bitmap.representation(using: .png, properties: [:]))
        #expect(!png.isEmpty, "\(name) bitmap data")
        Attachment.record(Array(png), named: "\(name).png")
    }

    private func settle(_ view: NSView, seconds: Double) {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            view.layoutSubtreeIfNeeded()
            RunLoop.current.run(until: Date().addingTimeInterval(0.02))
        }
        view.layoutSubtreeIfNeeded()
        view.displayIfNeeded()
    }

    private func scrollScrollableViews(in root: NSView, y: CGFloat) {
        if let scroll = root as? NSScrollView,
           let document = scroll.documentView,
           !(document is NSOutlineView && scroll.frame.width < 320),
           document.frame.height > scroll.contentSize.height {
            let maxY = max(0, document.frame.height - scroll.contentSize.height)
            let targetY = document.isFlipped ? min(y, maxY) : max(0, maxY - y)
            scroll.contentView.scroll(to: NSPoint(x: 0, y: targetY))
            scroll.reflectScrolledClipView(scroll.contentView)
        }
        for subview in root.subviews {
            scrollScrollableViews(in: subview, y: y)
        }
    }

    private func render(_ content: some View, page: String, appearance: AppAppearanceStyle, scrolls: Bool = true) throws {
        var contentSize = CGSize.zero
        let host = NSHostingView(rootView: content
            .transaction { $0.disablesAnimations = true }
            .fixedSize(horizontal: false, vertical: !scrolls)
            .onGeometryChange(for: CGSize.self, of: \.size) { contentSize = $0 }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top))
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 880, height: 520),
            styleMask: [.titled], backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        host.display()

        #expect(!window.isVisible)
        #expect(host.frame.width > 0 && host.frame.height > 0, "\(page) host frame")
        #expect(contentSize.width > 0 && contentSize.height >= RhymeAITokens.Touch.minimum, "\(page) content frame: \(contentSize)")
        if scrolls {
            #expect(hasScrollableViewport(in: host), "\(page) rows have a non-zero scroll viewport")
        }
        let top = host.isFlipped ? host.bounds.minY : host.bounds.maxY - contentSize.height
        let bounds = CGRect(x: 0, y: top,
                            width: contentSize.width, height: contentSize.height).intersection(host.bounds)
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: bounds))
        host.cacheDisplay(in: bounds, to: bitmap)
        #expect(bitmap.pixelsWide > 0 && bitmap.pixelsHigh > 0, "\(page) bitmap dimensions")
        let png = try #require(bitmap.representation(using: .png, properties: [:]))
        #expect(!png.isEmpty, "\(page) bitmap data")
        Attachment.record(Array(png), named: "\(page) - \(appearance.displayName).png")
    }

    private func hasScrollableViewport(in view: NSView) -> Bool {
        if let scroll = view as? NSScrollView,
           let document = scroll.documentView,
           scroll.contentSize.width > 0,
           scroll.contentSize.height > 0,
           document.frame.height > scroll.contentSize.height {
            return true
        }
        return view.subviews.contains(where: hasScrollableViewport(in:))
    }
}
#endif
