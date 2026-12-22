import AVFoundation
import Foundation
import SwiftData
import Testing
@testable import Writers_Block

/// Apple sync, trash, recording and export fixes, each pinned at the boundary it
/// broke at: the OAuth token endpoint, a Drive run whose token lapses, expiry
/// housekeeping, a recorder that will not start, and Android-written imports.
@MainActor
@Suite(.serialized)
struct SwarmBugFixesTests {

    // MARK: Google refresh tokens

    private func oauthService(stored: OAuthToken?, status: Int, body: String) -> (GoogleDriveOAuthService, InMemoryOAuthTokenStore) {
        TokenEndpointStub.reset(status: status, body: body)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [TokenEndpointStub.self]
        let store = InMemoryOAuthTokenStore(token: stored)
        let service = GoogleDriveOAuthService(
            configuration: GoogleDriveOAuthConfiguration(clientID: "client", redirectScheme: "com.example.test"),
            tokenStore: store,
            session: URLSession(configuration: configuration)
        )
        return (service, store)
    }

    private static let expired = OAuthToken(accessToken: "old-access", refreshToken: "dead-refresh", expiresAt: .distantPast)

    @Test(arguments: [400, 401])
    func aRefusedRefreshGrantIsForgottenAndAsksForSignIn(status: Int) async throws {
        let (service, store) = oauthService(stored: Self.expired, status: status, body: #"{"error":"invalid_grant"}"#)

        await #expect(throws: BackupError.authorizationRequired) { try await service.accessToken(interactive: false) }

        #expect(store.loadToken() == nil, "a dead refresh token is not tried again")
        #expect(!service.hasRefreshToken)
        #expect(TokenEndpointStub.requests() == 1)
    }

    @Test func aServerFailureDuringRefreshKeepsTheRefreshToken() async throws {
        let (service, store) = oauthService(stored: Self.expired, status: 503, body: "")

        await #expect(throws: BackupError.serverError("Google Drive is temporarily unavailable. Try again later.")) {
            try await service.accessToken(interactive: false)
        }

        #expect(store.loadToken()?.refreshToken == "dead-refresh")
    }

    @Test func aNonRevocation400DuringRefreshKeepsTheRefreshToken() async throws {
        let (service, store) = oauthService(stored: Self.expired, status: 400, body: #"{"error":"invalid_request"}"#)

        await #expect(throws: BackupError.network("OAuth token request failed (400).")) {
            try await service.accessToken(interactive: false)
        }

        #expect(store.loadToken()?.refreshToken == "dead-refresh")
    }

    @Test func aNonRevocation401DuringRefreshKeepsTheRefreshToken() async throws {
        let (service, store) = oauthService(stored: Self.expired, status: 401, body: #"{"error":"invalid_client"}"#)

        await #expect(throws: BackupError.authorizationRequired) {
            try await service.accessToken(interactive: false)
        }

        #expect(store.loadToken()?.refreshToken == "dead-refresh")
    }

    @Test func aRenewedTokenReplacesOneDriveRefusedWhileItStillLookedUsable() async throws {
        let usable = OAuthToken(accessToken: "refused-access", refreshToken: "live-refresh", expiresAt: Date().addingTimeInterval(3_000))
        let (service, store) = oauthService(stored: usable, status: 200,
                                            body: #"{"access_token":"renewed-access","expires_in":3600}"#)

        #expect(try await service.accessToken(interactive: false) == "refused-access")
        #expect(try await service.refreshedAccessToken(interactive: false) == "renewed-access")
        #expect(store.loadToken()?.refreshToken == "live-refresh")
        #expect(TokenEndpointStub.requests() == 1)
    }

    // MARK: A Drive run whose access token lapses partway

    private func backupHarness(drive: DriveAppDataClient, oauth: OAuthAccessTokenProvider) async throws -> (BackupService, ModelContext, ModelContainer) {
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("SwarmBackup-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        let container = try ModelContainer(for: BackupHarness.schema, configurations: [BackupHarness.configuration(scratch)])
        let service = BackupService(
            driveClient: drive,
            oauthProvider: oauth,
            secretStore: MemorySecretStore(),
            defaults: UserDefaults(suiteName: scratch.lastPathComponent)!,
            memosRoot: scratch.appendingPathComponent("voice-memos", isDirectory: true),
            trashRoot: scratch.appendingPathComponent("voice-memos-trash", isDirectory: true)
        )
        service.library.context = container.mainContext
        try await service.library.reconcile(context: container.mainContext)
        return (service, container.mainContext, container)
    }

    @Test(arguments: [true, false])
    func aTokenThatLapsesMidRunIsRenewedAndTheRunRetriedOnce(interactive: Bool) async throws {
        let drive = LapsingTokenDrive(inner: FakeDriveClient(), staleToken: "stale", allowedStaleCalls: 1)
        let oauth = RenewingOAuthProvider()
        let (service, context, container) = try await backupHarness(drive: drive, oauth: oauth)
        _ = container
        context.insert(SongProject(id: "song", title: "Song", lyrics: "words"))
        try context.save()

        if interactive {
            try await service.backupNow(modelContext: context)
        } else {
            await service.backupInBackgroundIfPossible(modelContext: context)
        }

        #expect(oauth.renewals == 1)
        #expect(service.backgroundBackupFailureDescription == nil)
        let manifest = try SyncBlob.decodeManifest(try #require(drive.inner.content(named: SyncBlob.driveFileName)))
        #expect(manifest.projects.map(\.id) == ["song"])
    }

    @Test func aTokenRefusedAgainAfterRenewalFailsWithoutLooping() async throws {
        let drive = LapsingTokenDrive(inner: FakeDriveClient(), staleToken: nil, allowedStaleCalls: 0)
        let oauth = RenewingOAuthProvider()
        let (service, context, container) = try await backupHarness(drive: drive, oauth: oauth)
        _ = container

        await #expect(throws: BackupError.authorizationRequired) { try await service.backupNow(modelContext: context) }
        #expect(oauth.renewals == 1)
    }

    // MARK: Tombstones are stored in one batch

    @Test func batchUpsertKeepsTheNewestTimePerIdentityAndCollapsesDuplicates() throws {
        let container = try ModelContainer(for: BackupHarness.schema,
                                           configurations: [ModelConfiguration(schema: BackupHarness.schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)])
        let context = container.mainContext
        context.insert(SyncDeletionRecord(projectId: "a", deletedAt: 500))
        context.insert(SyncDeletionRecord(projectId: "a", deletedAt: 900))
        context.insert(SyncRecordingDeletion(projectId: "a", recordingId: "rec-1", fileName: "take.m4a", deletedAt: 0))
        try context.save()

        try DeletionStore.upsertBatch([
            SyncDeletion(projectId: "a", deletedAt: 700),
            SyncDeletion(projectId: "a", recordingId: "rec-1", fileName: "take.m4a", deletedAt: 300),
            SyncDeletion(projectId: "b", deletedAt: 100),
            SyncDeletion(projectId: "b", deletedAt: 400),
            SyncDeletion(projectId: "c", recordingId: "rec-2", deletedAt: 50),
            SyncDeletion(projectId: "c", recordingId: "rec-2", deletedAt: 20),
        ], in: context)
        try context.save()

        let songs = try context.fetch(FetchDescriptor<SyncDeletionRecord>()).map { "\($0.projectId)@\($0.deletedAt)" }.sorted()
        #expect(songs == ["a@900", "b@400"])
        let recordings = try context.fetch(FetchDescriptor<SyncRecordingDeletion>()).map { "\($0.recordingId)@\($0.deletedAt)" }.sorted()
        #expect(recordings == ["rec-1@300", "rec-2@50"], "a tombstone without a time is superseded")
    }

    @Test func batchUpsertChangesNothingWhenAnyTombstoneIsInvalid() throws {
        let container = try ModelContainer(for: BackupHarness.schema,
                                           configurations: [ModelConfiguration(schema: BackupHarness.schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)])
        let context = container.mainContext

        #expect(throws: (any Error).self) {
            try DeletionStore.upsertBatch([SyncDeletion(projectId: "ok", deletedAt: 10), SyncDeletion(projectId: "bad", deletedAt: 0)], in: context)
        }
        #expect(!context.hasChanges)
        #expect(try context.fetch(FetchDescriptor<SyncDeletionRecord>()).isEmpty)
    }

    // MARK: Trash expiry housekeeping

    private func libraryViewModel(_ name: String, companions: WritingCompanionStore? = nil) throws
        -> (EditorViewModel, RecordingLibrary, ModelContext, ModelContainer) {
        let schema = Schema([SongProject.self, TrashedSongProject.self, SyncDeletionRecord.self, SyncRecordingDeletion.self, Recording.self])
        let container = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)])
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("\(name)-\(UUID().uuidString)", isDirectory: true)
        let library = RecordingLibrary(memosRoot: scratch.appendingPathComponent("voice-memos", isDirectory: true),
                                       trashRoot: scratch.appendingPathComponent("voice-memos-trash", isDirectory: true),
                                       defaults: UserDefaults(suiteName: "\(name)-\(scratch.lastPathComponent)")!)
        return (EditorViewModel(recordingLibrary: library, companionStore: companions ?? WritingCompanionStore(inMemory: true)),
                library, container.mainContext, container)
    }

    private static func expiredTrash(_ id: String) -> TrashedSongProject {
        let now = Date()
        return TrashedSongProject(id: id, title: id, lyrics: "", theme: "", updatedAt: now.addingTimeInterval(-trashRetentionInterval - 120),
                                  deletedAt: now.addingTimeInterval(-trashRetentionInterval - 60), deleteAfter: now.addingTimeInterval(-60))
    }

    @Test func aNotebookThatCannotBeRemovedNeitherKeepsExpiredMemosNorReportsTheExpiryUndone() async throws {
        let notebooks = FileManager.default.temporaryDirectory.appendingPathComponent("Notebooks-\(UUID().uuidString)", isDirectory: true)
        let companions = WritingCompanionStore(directory: notebooks)
        try companions.write(WritingCompanion(), for: "expired")
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: notebooks.path)
            try? FileManager.default.removeItem(at: notebooks)
        }
        // The notebook's folder refuses removals, so removing it throws.
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: notebooks.path)
        let (viewModel, library, context, container) = try libraryViewModel("NotebookFails", companions: companions)
        _ = container
        context.insert(Self.expiredTrash("expired"))
        try context.save()
        // A recording trashed long ago, due with the song.
        let oldTake = library.trashRoot.appendingPathComponent(
            "song/\(Date().addingTimeInterval(-trashRetentionInterval - 3_600).epochMilliseconds)__take.m4a")
        try FileManager.default.createDirectory(at: oldTake.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data([1, 2]).write(to: oldTake)

        // The launch check runs expiry.
        viewModel.modelContext = context
        await viewModel.recordingsLaunchTask?.value

        #expect(try context.fetch(FetchDescriptor<TrashedSongProject>()).isEmpty)
        #expect(try context.fetch(FetchDescriptor<SyncDeletionRecord>()).map(\.projectId) == ["expired"])
        #expect(viewModel.errorMessage?.contains("kept for the next attempt") != true)
        #expect(viewModel.companionError == "Could not remove this song’s local notebook.")
        #expect(viewModel.trashedRecordings().isEmpty)
        let leftInTrash = (try? FileManager.default.contentsOfDirectory(atPath: oldTake.deletingLastPathComponent().path)) ?? []
        #expect(leftInTrash.isEmpty, "the expired recording's file is removed after the commit")
    }

    @Test func housekeepingExpiryWaitsQuietlyWhileTheRecordingsCheckIsIncomplete() async throws {
        let (viewModel, library, context, container) = try libraryViewModel("QuietExpiry")
        _ = container
        viewModel.modelContext = context
        await viewModel.recordingsLaunchTask?.value
        context.insert(Self.expiredTrash("due"))
        try context.save()
        // An unreadable move record: the recordings check no longer holds.
        let record = RecordingFiles.quarantineRoot(for: library.memosRoot).appendingPathComponent("pending-moves.json")
        try FileManager.default.createDirectory(at: record.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("{".utf8).write(to: record)
        viewModel.errorMessage = nil

        viewModel.purgeExpiredTrashedProjects()

        #expect(viewModel.errorMessage == nil, "housekeeping the user never asked for reports nothing")
        #expect(try context.fetch(FetchDescriptor<TrashedSongProject>()).map(\.id) == ["due"])
        // A deletion the user asks for still explains why nothing was deleted.
        let trashed = try #require(context.fetch(FetchDescriptor<TrashedSongProject>()).first)
        #expect(!viewModel.permanentlyDeleteTrashedProject(trashed))
        #expect(viewModel.errorMessage == "Your recordings are being checked, so nothing was deleted. Try again in a moment.")
    }

    @Test func anOverdueTrashedRecordingDoesNotCancelTheTimerForLaterOnes() async throws {
        let (viewModel, library, context, container) = try libraryViewModel("OverdueTimer")
        _ = container
        viewModel.modelContext = context
        await viewModel.recordingsLaunchTask?.value
        #expect(!viewModel.hasScheduledTrashPurge)
        // Adopted after the launch expiry ran: one already overdue, one due in a month.
        let folder = library.trashRoot.appendingPathComponent("song", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data([1]).write(to: folder.appendingPathComponent("\(Date().addingTimeInterval(-trashRetentionInterval - 3_600).epochMilliseconds)__old.m4a"))
        try Data([2]).write(to: folder.appendingPathComponent("\(Date().epochMilliseconds)__new.m4a"))
        #expect(await viewModel.reconcileRecordings())
        let deadlines = viewModel.trashedRecordings().map(\.deleteAfter)
        #expect(deadlines.count == 2 && deadlines.contains { $0 <= Date() } && deadlines.contains { $0 > Date() })

        viewModel.scheduleTrashPurge()

        #expect(viewModel.hasScheduledTrashPurge)
    }

    // MARK: A recording that never starts

    @Test func aRecorderThatCannotStartLeavesNoStagingFolder() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("memo-nostart-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let transitions = VoiceMemoAudioSessionTransitions(activateRecording: {}, activatePlayback: {}, deactivate: {})
        let service = VoiceMemoService(
            sessionTransitions: transitions,
            stagingRoot: root,
            requestRecordingPermission: { true },
            makeRecorder: { _, _ in nil }
        )

        await service.startRecording(projectId: "song")

        #expect(!service.isRecording)
        let takes = (try? FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("song").path)) ?? []
        #expect(takes.isEmpty)
    }

    // MARK: Android-written JSON songs import

    @Test func androidEpochMillisecondUpdatedAtImports() throws {
        let android = #"{"id":"a1","title":"Rain","lyrics":"line","theme":"","updatedAt":1700000000123,"precedenceRepaired":false}"#
        let decoded = try LyricsExporter.decodeJsonExport(Data(android.utf8))
        #expect(decoded.id == "a1" && decoded.title == "Rain")
        #expect(decoded.updatedAt.epochMilliseconds == 1_700_000_000_123)
    }

    @Test(arguments: ["2023-11-14T22:13:20Z", "2023-11-14T22:13:20.000Z", "2023-11-14T23:13:20+01:00"])
    func isoUpdatedAtImportsWithOrWithoutFractionalSeconds(stamp: String) throws {
        let json = #"{"id":"i1","title":"T","lyrics":"","theme":"","updatedAt":"\#(stamp)"}"#
        #expect(try LyricsExporter.decodeJsonExport(Data(json.utf8)).updatedAt == Date(timeIntervalSince1970: 1_700_000_000))
    }

    @Test func anUnreadableUpdatedAtIsRefused() {
        let json = #"{"id":"x","title":"T","lyrics":"","theme":"","updatedAt":"yesterday"}"#
        #expect(throws: DecodingError.self) { try LyricsExporter.decodeJsonExport(Data(json.utf8)) }
    }

    @Test func thisAppsExportStillWritesAnISODateAndReadsBack() throws {
        let project = SongProject(id: "own", title: "Own", lyrics: "x", updatedAt: Date(timeIntervalSince1970: 1_700_000_000))
        let data = try LyricsExporter.data(for: project, format: .json)
        #expect(String(decoding: data, as: UTF8.self).contains(#""updatedAt" : "2023-11-14T22:13:20Z""#))
        #expect(try LyricsExporter.decodeJsonExport(data).updatedAt == project.updatedAt)
    }

    // MARK: Export line breaks and blank titles

    @Test func crlfLyricsExportWithoutStrayCarriageReturns() throws {
        let project = SongProject(id: "crlf", title: "CR", lyrics: "first\r\nsecond\rthird\r\n\r\nfourth")
        let lrc = String(decoding: try LyricsExporter.data(for: project, format: .lrc), as: UTF8.self)
        let txt = String(decoding: try LyricsExporter.data(for: project, format: .txt), as: UTF8.self)

        #expect(!lrc.contains("\r") && !txt.contains("\r"))
        #expect(lrc.hasSuffix("[00:00.00]first\n[00:00.00]second\n[00:00.00]third\n\n[00:00.00]fourth\n"))
        #expect(txt.hasSuffix("first\nsecond\nthird\n\nfourth"))
    }

    @Test func aWhitespaceTitleExportsAsUntitled() throws {
        let project = SongProject(id: "blank", title: "  \t ", lyrics: "line")
        let lrc = String(decoding: try LyricsExporter.data(for: project, format: .lrc), as: UTF8.self)
        let txt = String(decoding: try LyricsExporter.data(for: project, format: .txt), as: UTF8.self)
        #expect(lrc.hasPrefix("[ti:Untitled]\n"))
        #expect(txt.hasPrefix("Untitled\n\n"))
    }

    // MARK: Section headers match Android

    @Test func sectionHeadersMatchAndroid() {
        #expect(SectionMap.headerTitle("[Verse 2]") == "Verse 2")
        #expect(SectionMap.headerTitle("[  Chorus ]") == "Chorus")
        #expect(SectionMap.headerTitle("[ ]") == nil)
        #expect(SectionMap.headerTitle("[]") == nil)
        #expect(SectionMap.headerTitle("Verse 2") == "Verse 2")
        #expect(SectionMap.headerTitle("pre-chorus") == "pre-chorus")
        #expect(SectionMap.headerTitle("Pre Chorus 1") == "Pre Chorus 1")
        #expect(SectionMap.headerTitle("Verse2") == nil)
        #expect(SectionMap.headerTitle("Verse ½") == nil)
        #expect(SectionMap.headerTitle("Verse ٢") == nil)
        #expect(SectionMap.headerTitle("Verse is king") == nil)
        #expect(SectionMap.lyricContent("[ ]\nline") == "[ ]\nline")
    }

    // MARK: Assistant preambles are dropped as on Android

    @Test(arguments: ["Sure, here you go", "Sure here you go", "Here are six lines", "Here are three suggestions:",
                      "Here are my suggestions:", "Here are twelve lines", "Here are the next-line suggestions:",
                      "I can't help with that", "I can’t help with that", "I can't know the exact melody, but:",
                      "I cannot do that", "As an AI, I write", "Return only the lines", "Do not number them",
                      "Do not resolve or conclude the song, do not sum it up, and no grand statements.",
                      "Do not copy any existing lyric line.",
                      "Do not apologize, explain limitations, or restate the rules."])
    func assistantPreamblesAreDropped(line: String) {
        #expect(AIService().cleanSuggestionLine(line) == nil)
    }

    /// Real lyric openers and lines that only start like a preamble stay on both platforms.
    @Test(arguments: ["Surely the night is long", "Here we are again", "Sure! Here they are",
                      "I can't let go of yesterday", "I cannot sleep tonight", "Do not fade away",
                      "Sure as the sun will rise", "Here are scars we carry"])
    func lyricLinesThatOnlyStartLikeAPreambleStay(line: String) {
        #expect(AIService().cleanSuggestionLine(line) == line)
    }

    // MARK: Equal-time sync tie-breaks converge across Unicode normalization

    @Test func equalTimeSyncMergeConvergesOnCanonicalUnicodeTitle() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let decomposed = SyncSongProject(id: "s", title: "Cafe\u{0301}", lyrics: "Zulu", theme: "", updatedAt: now)
        let precomposed = SyncSongProject(id: "s", title: "Café", lyrics: "Alpha", theme: "", updatedAt: now)

        let ab = SyncMerger.mergeProjects(local: [decomposed], remote: [precomposed]).first
        let ba = SyncMerger.mergeProjects(local: [precomposed], remote: [decomposed]).first
        #expect(ab?.lyrics == "Zulu")
        #expect(ba?.lyrics == "Zulu")

        // UTF-16 ordering places supplementary-plane emoji (U+D83C...) below high-BMP U+FF01,
        // opposite Unicode scalar order; both platforms must pick the same winner.
        let emoji = SyncSongProject(id: "u", title: "\u{1F3B5}", lyrics: "Emoji", theme: "", updatedAt: now)
        let highBmp = SyncSongProject(id: "u", title: "\u{FF01}", lyrics: "Fullwidth", theme: "", updatedAt: now)
        #expect(SyncMerger.mergeProjects(local: [emoji], remote: [highBmp]).first?.lyrics == "Fullwidth")
        #expect(SyncMerger.mergeProjects(local: [highBmp], remote: [emoji]).first?.lyrics == "Fullwidth")
    }
}

// MARK: - Doubles

private final class TokenEndpointStub: URLProtocol, @unchecked Sendable {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var status = 200
    nonisolated(unsafe) private static var body = Data()
    nonisolated(unsafe) private static var count = 0

    nonisolated static func reset(status: Int, body: String) {
        lock.withLock {
            self.status = status
            self.body = Data(body.utf8)
            count = 0
        }
    }

    nonisolated static func requests() -> Int { lock.withLock { count } }

    nonisolated override class func canInit(with request: URLRequest) -> Bool { true }
    nonisolated override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    nonisolated override func startLoading() {
        let (status, body) = Self.lock.withLock { () -> (Int, Data) in
            Self.count += 1
            return (Self.status, Self.body)
        }
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1",
                                       headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }

    nonisolated override func stopLoading() {}
}

/// Hands out "stale" until asked to renew, then "fresh".
private final class RenewingOAuthProvider: OAuthAccessTokenProvider {
    var isConfigured = true
    var hasRefreshToken = true
    private(set) var renewals = 0
    private var current = "stale"

    func accessToken(interactive: Bool) async throws -> String { current }

    func refreshedAccessToken(interactive: Bool) async throws -> String {
        renewals += 1
        current = "fresh"
        return current
    }

    func revokeAndForget() async -> Bool { true }
}

/// Drive that accepts the stale token for its first calls, then refuses it (401)
/// as Drive does when a token lapses mid-run. A nil stale token refuses every call.
private final class LapsingTokenDrive: DriveAppDataClient {
    let inner: FakeDriveClient
    private let staleToken: String?
    private var staleCallsLeft: Int

    init(inner: FakeDriveClient, staleToken: String?, allowedStaleCalls: Int) {
        self.inner = inner
        self.staleToken = staleToken
        self.staleCallsLeft = allowedStaleCalls
    }

    private func check(_ token: String) throws {
        guard let staleToken else { throw BackupError.authorizationRequired }
        guard token == staleToken else { return }
        guard staleCallsLeft > 0 else { throw BackupError.authorizationRequired }
        staleCallsLeft -= 1
    }

    func findFile(named name: String, accessToken: String) async throws -> DriveAppDataFile? {
        try check(accessToken); return try await inner.findFile(named: name, accessToken: accessToken)
    }
    func listFiles(prefix: String, accessToken: String) async throws -> [DriveAppDataFile] {
        try check(accessToken); return try await inner.listFiles(prefix: prefix, accessToken: accessToken)
    }
    func downloadFile(id: String, accessToken: String) async throws -> Data {
        try check(accessToken); return try await inner.downloadFile(id: id, accessToken: accessToken)
    }
    func uploadNewFile(named name: String, mimeType: String, content: Data, appProperties: [String: String]?, accessToken: String) async throws -> DriveAppDataFile {
        try check(accessToken)
        return try await inner.uploadNewFile(named: name, mimeType: mimeType, content: content, appProperties: appProperties, accessToken: accessToken)
    }
    func updateFile(id: String, mimeType: String, content: Data, appProperties: [String: String]?, accessToken: String) async throws -> DriveAppDataFile {
        try check(accessToken)
        return try await inner.updateFile(id: id, mimeType: mimeType, content: content, appProperties: appProperties, accessToken: accessToken)
    }
    func deleteFile(id: String, accessToken: String) async throws {
        try check(accessToken); try await inner.deleteFile(id: id, accessToken: accessToken)
    }
    func listRevisions(fileId: String, accessToken: String) async throws -> [DriveFileRevision] {
        try check(accessToken); return try await inner.listRevisions(fileId: fileId, accessToken: accessToken)
    }
    func keepRevisionForever(fileId: String, revisionId: String, accessToken: String) async throws {
        try check(accessToken); try await inner.keepRevisionForever(fileId: fileId, revisionId: revisionId, accessToken: accessToken)
    }
    func downloadRevision(fileId: String, revisionId: String, accessToken: String) async throws -> Data {
        try check(accessToken); return try await inner.downloadRevision(fileId: fileId, revisionId: revisionId, accessToken: accessToken)
    }
}

private final class MemorySecretStore: BackupSecretStore {
    private var values: [String: String] = [:]
    func string(for key: String) -> String? { values[key] }
    func setString(_ value: String, for key: String) { values[key] = value }
    func deleteString(for key: String) { values[key] = nil }
}
