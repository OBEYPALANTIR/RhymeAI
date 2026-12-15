import CryptoKit
import Foundation
import SwiftData
import Testing
@testable import Writers_Block

struct BackupCoreTests {
    private let passphrase = SyncRepairContractChecks.passphrase
    private let plaintext = SyncRepairContractChecks.v1
    private let goldenEnvelopeBase64 = SyncRepairContractChecks.golden
    /// A take on Drive for "song-a"; downloading it is the first request after the manifest write.
    static let lateTake: (entry: SyncRecording, audio: Data) = {
        let audio = Data([0x5a, 0x5b, 0x5c])
        return (SyncRecording(projectId: "song-a", fileName: "late.m4a", bytes: 3, sha256: RecordingBackupManifest.sha256Hex(audio)), audio)
    }()

    // MARK: Older encrypted backups stay readable

    @Test func opensAndroidCompatibleRAI1Fixture() async throws {
        let envelope = try #require(Data(base64Encoded: goldenEnvelopeBase64))

        let opened = try SyncBlobCrypto.open(envelope, passphrase: passphrase)

        #expect(opened == plaintext)
    }

    @Test func rai1GoldenVectorMatchesTheFixedKeyDerivation() async throws {
        let envelope = try SyncRepairContractChecks.rawEnvelope(plaintext, magic: "RAI1")

        #expect(envelope.base64EncodedString() == goldenEnvelopeBase64)
    }

    @Test func wrongPassphraseAndTamperFailClosed() async throws {
        let envelope = try #require(Data(base64Encoded: goldenEnvelopeBase64))
        #expect(throws: SyncBlobCryptoError.self) {
            _ = try SyncBlobCrypto.open(envelope, passphrase: "wrong passphrase")
        }

        var tampered = envelope
        tampered[tampered.count - 1] ^= 0xff
        #expect(throws: SyncBlobCryptoError.self) {
            _ = try SyncBlobCrypto.open(tampered, passphrase: passphrase)
        }
    }

    @Test func nonAsciiPassphraseIsRejectedBeforeDerivation() async throws {
        let envelope = try #require(Data(base64Encoded: goldenEnvelopeBase64))
        #expect(throws: SyncBlobCryptoError.nonPortablePassphrase) {
            _ = try SyncBlobCrypto.open(envelope, passphrase: "café")
        }
    }

    // MARK: Google sign-in

    @MainActor
    @Test func recordingPropertiesLeaveOutANameDriveWouldRefuse() {
        let sha = RecordingBackupManifest.sha256Hex(Data([1, 2, 3]))
        // 124 bytes of name alone: with its key it is over Drive's per-property cap.
        // A real UUID id: the test initializer would derive one from the long name.
        var long = SyncRecording(projectId: "song-a", fileName: String(repeating: "歌", count: 40) + ".m4a", bytes: 3, sha256: sha)
        long.id = "6f1c2b3a-4d5e-4f60-8a7b-9c0d1e2f3a4b"

        let properties = BackupService.recordingAppProperties(long)

        #expect(properties["fileName"] == nil)
        #expect(properties["id"] == long.id)
        #expect(properties["projectId"] == "song-a")
        #expect(properties["sha256"] == sha)
        #expect(properties["bytes"] == "3")
        #expect(properties.allSatisfy { ($0.key + $0.value).utf8.count <= 124 })
        let short = SyncRecording(projectId: "song-a", fileName: "late.m4a", bytes: 3, sha256: sha)
        #expect(BackupService.recordingAppProperties(short)["fileName"] == "late.m4a")
        // Deleting the Drive object by tombstone needs its id, so a long valid id is never dropped.
        var longId = short
        longId.id = String(repeating: "a", count: 128)
        #expect(BackupService.recordingAppProperties(longId)["id"] == longId.id)
    }

    @MainActor
    @Test func oauthWithoutClientIdThrowsNotConfigured() async throws {
        let service = GoogleDriveOAuthService(
            configuration: .init(clientID: nil, redirectScheme: nil),
            tokenStore: InMemoryOAuthTokenStore()
        )

        await #expect(throws: BackupError.notConfigured) {
            _ = try await service.accessToken(interactive: false)
        }
    }

    @Test func oauthCallbackRequiresMatchingState() async throws {
        let valid = try #require(URL(string: "com.example:/oauth2redirect/google?code=test-code&state=expected"))
        let mismatched = try #require(URL(string: "com.example:/oauth2redirect/google?code=test-code&state=other"))
        let missing = try #require(URL(string: "com.example:/oauth2redirect/google?code=test-code"))

        #expect(try GoogleDriveOAuthService.authorizationCode(from: valid, expectedState: "expected") == "test-code")
        #expect(throws: BackupError.invalidResponse) {
            _ = try GoogleDriveOAuthService.authorizationCode(from: mismatched, expectedState: "expected")
        }
        #expect(throws: BackupError.invalidResponse) {
            _ = try GoogleDriveOAuthService.authorizationCode(from: missing, expectedState: "expected")
        }
    }

    @MainActor
    @Test(arguments: [200, 503])
    func disconnectRevokesTheRefreshTokenAndAlwaysForgetsIt(_ status: Int) async throws {
        let store = InMemoryOAuthTokenStore(token: OAuthToken(accessToken: "access-1", refreshToken: "refresh-1", expiresAt: .distantFuture))
        let stub: RevokeStub.Type = status == 200 ? RevokeAccepted.self : RevokeUnavailable.self
        stub.log.reset()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [stub]
        let service = GoogleDriveOAuthService(
            configuration: .init(clientID: "client", redirectScheme: "com.example"),
            tokenStore: store,
            session: URLSession(configuration: configuration)
        )

        let revoked = await service.revokeAndForget()

        #expect(revoked == (status == 200))
        #expect(store.loadToken() == nil)
        #expect(!service.hasRefreshToken)
        #expect(stub.log.requests.count == 1)
        let request = try #require(stub.log.requests.first)
        #expect(request.url?.absoluteString == "https://oauth2.googleapis.com/revoke")
        #expect(request.httpMethod == "POST")
        #expect(stub.log.bodies.first == "token=refresh-1")
    }

    @MainActor
    @Test func disconnectClearsBackupStateAndStopsBackups() async throws {
        let oauth = FakeOAuthProvider()
        let harness = try await makeHarness(oauthProvider: oauth)
        try await harness.service.backupNow(modelContext: harness.context)
        #expect(harness.service.lastBackupAt != nil)

        let revoked = await harness.service.disconnect()

        #expect(revoked)
        #expect(oauth.revokeCalls == 1)
        #expect(!harness.service.isConnected)
        #expect(harness.service.lastBackupAt == nil)
        #expect(harness.service.backgroundBackupFailureDescription == nil)
        let uploads = harness.drive.uploadCount
        await harness.service.backupInBackgroundIfPossible(modelContext: harness.context)
        #expect(harness.drive.uploadCount == uploads)
    }

    @MainActor
    @Test func backgroundBackupFailureIsPersistedForRefresh() async throws {
        let oauthProvider = FakeOAuthProvider()
        oauthProvider.accessTokenError = BackupError.network("offline")
        let harness = try await makeHarness(oauthProvider: oauthProvider)

        await harness.service.backupInBackgroundIfPossible(modelContext: harness.context)

        #expect(harness.service.backgroundBackupFailureDescription == "offline")
        let viewModel = EditorViewModel(keychainStore: InMemoryKeychainStore(), backupService: harness.service)
        viewModel.modelContext = harness.context
        #expect(viewModel.backupStatus == .failed(reason: "offline", lastBackupAt: nil))
    }

    // MARK: v4 backup and restore

    private final class ManifestFixtureToken {}

    @Test func oneLinersMatchTheSharedManifest() throws {
        let url = try #require(Bundle(for: ManifestFixtureToken.self)
            .url(forResource: "sync-manifest-v4-one-liners", withExtension: "json"))
        let uploaded = try Data(contentsOf: url)
        let blob = try SyncBlob.decodeManifest(uploaded)
        let project = try #require(blob.projects.first)
        #expect(blob.oneLiners.map(\.text) == ["Café lights", "Say \"stay\"", "Last train"])
        #expect(blob.oneLiners.map(\.audioFileName) == [nil, "take.m4a", nil])
        #expect(blob.oneLiners.map(\.usedInProjectId) == [nil, project.id, nil])
        #expect(blob.oneLiners.map(\.trashedAt) == [nil, nil, 1_792_702_800_456])
        #expect(blob.manifestSha256 == "eb499be02f4ae6d5782c44e35988b733aaef8d33b3e35cb14a6737109c7da4db")
        #expect(try blob.encodedManifest() == uploaded)
    }

    @MainActor
    @Test func backupUploadsRawRecordingsAndAHashedManifestWithoutAPIKeys() async throws {
        let harness = try await makeHarness()
        harness.context.insert(SongProject(id: "project-1", title: "Hook", lyrics: "secret lyric", theme: "dark",
                                           updatedAt: Date(timeIntervalSince1970: 1_700_000_010)))
        try harness.context.save()
        let memoData = Data([0, 1, 2, 3, 4, 5])
        // Bounds taken around the work itself, so runner speed cannot matter (the
        // lower one allows for file dates kept to the second).
        let before = Date().addingTimeInterval(-1)
        try await harness.writeMemo(memoData, projectId: "project-1", fileName: "take 1.m4a")

        try await harness.service.backupNow(modelContext: harness.context)
        let after = Date()

        let manifestData = try #require(harness.drive.content(named: "rhymeai-manifest.json"))
        let manifest = try SyncBlob.decodeManifest(manifestData)
        #expect(manifest.projects.map(\.id) == ["project-1"])
        #expect(manifest.platform == "ios")
        let id = try harness.rowId("take 1.m4a")
        #expect(manifest.recordings.map { [$0.id, $0.projectId, $0.fileName, String($0.bytes), $0.sha256] } == [[id, "project-1", "take 1.m4a", "6", RecordingBackupManifest.sha256Hex(memoData)]])
        let uploadedAt = try #require(manifest.recordings.first).uploadedAt
        #expect(uploadedAt >= before && uploadedAt <= after)
        let text = try #require(String(data: manifestData, encoding: .utf8))
        #expect(!text.contains("apiKey"))
        #expect(text.contains(#""manifestSha256":"\#(manifest.manifestSha256)""#))

        #expect(harness.drive.content(named: "rec_\(id)") == memoData)
        #expect(harness.drive.appProperties(named: "rec_\(id)") == [
            "id": id, "projectId": "project-1", "fileName": "take 1.m4a", "sha256": RecordingBackupManifest.sha256Hex(memoData), "bytes": "6",
        ])
        #expect(try harness.context.fetch(FetchDescriptor<Recording>()).map(\.key) == ["project-1/take 1.m4a"])
        #expect(harness.service.lastBackupAt != nil)
    }

    @MainActor
    @Test func backupSkipsUnchangedRecordingsOnTheNextRun() async throws {
        let harness = try await makeHarness()
        harness.context.insert(SongProject(id: "project-1", title: "Hook"))
        try harness.context.save()
        try await harness.writeMemo(Data([1, 2]), projectId: "project-1", fileName: "take.m4a")

        try await harness.service.backupNow(modelContext: harness.context)
        let name = "rec_\(try harness.rowId("take.m4a"))"
        let recordingUploads = harness.drive.uploads(named: name)
        try await harness.service.backupNow(modelContext: harness.context)

        #expect(recordingUploads == 1)
        #expect(harness.drive.uploads(named: name) == 1)
    }

    @MainActor
    @Test func oversizedRecordingsStayLocalAndAreCounted() async throws {
        let harness = try await makeHarness()
        harness.context.insert(SongProject(id: "project-1", title: "Hook"))
        try harness.context.save()
        try await harness.writeMemo(Data(count: Int(SyncRecording.maxBytes) + 1), projectId: "project-1", fileName: "long.m4a")

        try await harness.service.backupNow(modelContext: harness.context)

        let manifest = try SyncBlob.decodeManifest(try #require(harness.drive.content(named: SyncBlob.driveFileName)))
        #expect(manifest.recordings.isEmpty)
        #expect(harness.drive.content(named: "rec_project-1_long.m4a") == nil)
        #expect(harness.service.lastReport?.oversizedRecordings == 1)
        #expect(try harness.context.fetch(FetchDescriptor<Recording>()).isEmpty)
    }

    @MainActor
    @Test func backupMergesExistingRemoteManifestBeforeUploading() async throws {
        let harness = try await makeHarness()
        harness.context.insert(SongProject(id: "local-project", title: "Local Hook", lyrics: "local lyric", theme: "dark",
                                           updatedAt: Date(timeIntervalSince1970: 1_700_000_040)))
        try harness.context.save()
        let remote = SyncBlob(
            projects: [SyncSongProject(id: "remote-project", title: "Remote Verse", lyrics: "remote lyric", theme: "blue",
                                       updatedAt: Date(timeIntervalSince1970: 1_700_000_041))],
            savedAt: Date(timeIntervalSince1970: 1_700_000_042),
            savedByClientId: "remote-client",
            platform: "android"
        )
        harness.drive.seed(name: SyncBlob.driveFileName, content: try remote.encodedManifest())

        try await harness.service.backupNow(modelContext: harness.context)

        let uploaded = try SyncBlob.decodeManifest(try #require(harness.drive.content(named: SyncBlob.driveFileName)))
        #expect(Set(uploaded.projects.map(\.id)) == Set(["local-project", "remote-project"]))
        // Back up never changes this device: the remote song arrives only on restore.
        #expect(try harness.context.fetch(FetchDescriptor<SongProject>()).map(\.id) == ["local-project"])
    }

    @MainActor
    @Test func hashMismatchedRemoteManifestIsRefusedAndLeftInPlace() async throws {
        let harness = try await makeHarness()
        harness.context.insert(SongProject(id: "local-project", title: "Local"))
        try harness.context.save()
        let remote = SyncBlob(projects: [SyncSongProject(id: "remote", title: "Remote", lyrics: "line", theme: "", updatedAt: Date(timeIntervalSince1970: 1))])
        let tampered = Data(String(decoding: try remote.encodedManifest(), as: UTF8.self)
            .replacingOccurrences(of: #""lyrics":"line""#, with: #""lyrics":"lime""#).utf8)
        harness.drive.seed(name: SyncBlob.driveFileName, content: tampered)

        await #expect(throws: BackupError.damagedManifest) {
            try await harness.service.backupNow(modelContext: harness.context)
        }
        #expect(BackupError.damagedManifest.errorDescription == "Backup file is damaged; it was not merged.")
        #expect(harness.drive.content(named: SyncBlob.driveFileName) == tampered)
        #expect(try harness.context.fetch(FetchDescriptor<SongProject>()).map(\.id) == ["local-project"])
        #expect(harness.service.backgroundBackupFailureDescription == "Backup file is damaged; it was not merged.")
    }

    @MainActor
    @Test func manifestFromANewerVersionIsRefused() async throws {
        let harness = try await makeHarness()
        guard case .object(var fields) = SyncBlob().jsonValue else { Issue.record("not an object"); return }
        fields["version"] = .int(5)
        fields["manifestSha256"] = .string(CanonicalJSON.sha256Hex(.object(fields)))
        harness.drive.seed(name: SyncBlob.driveFileName, content: Data(CanonicalJSON.string(.object(fields)).utf8))

        await #expect(throws: BackupError.newerAppVersion) {
            try await harness.service.backupNow(modelContext: harness.context)
        }
    }

    @MainActor
    @Test func backupReMergesOnceWhenRemoteManifestMetadataChangesBeforeUpload() async throws {
        let harness = try await makeHarness()
        harness.context.insert(SongProject(id: "local-project", title: "Local Hook", lyrics: "local lyric", theme: "dark",
                                           updatedAt: Date(timeIntervalSince1970: 1_700_000_060)))
        try harness.context.save()
        let initial = SyncBlob(projects: [SyncSongProject(id: "initial-remote-project", title: "Initial Remote", lyrics: "a", theme: "",
                                                          updatedAt: Date(timeIntervalSince1970: 1_700_000_061))])
        let late = SyncBlob(projects: [SyncSongProject(id: "late-remote-project", title: "Late Remote", lyrics: "b", theme: "",
                                                       updatedAt: Date(timeIntervalSince1970: 1_700_000_063))])
        harness.drive.seed(name: SyncBlob.driveFileName, content: try initial.encodedManifest())
        harness.drive.concurrentWrites = [try SyncMerger.merge(local: initial, remote: late).encodedManifest()]

        try await harness.service.backupNow(modelContext: harness.context)

        let uploaded = try SyncBlob.decodeManifest(try #require(harness.drive.content(named: SyncBlob.driveFileName)))
        #expect(Set(uploaded.projects.map(\.id)) == Set(["local-project", "initial-remote-project", "late-remote-project"]))
    }

    @MainActor
    @Test func restoreDownloadsMissingRecordingsIntoTheLibrary() async throws {
        let harness = try await makeHarness()
        let remoteMemo = Data([9, 8, 7, 6])
        let entry = SyncRecording(projectId: "project-2", fileName: "demo.m4a", bytes: 4, sha256: RecordingBackupManifest.sha256Hex(remoteMemo))
        let blob = SyncBlob(
            projects: [SyncSongProject(id: "project-2", title: "Restored", lyrics: "Lyrics", theme: "blue", updatedAt: Date(timeIntervalSince1970: 1_700_000_019))],
            recordings: [entry]
        )
        harness.drive.seed(name: SyncBlob.driveFileName, content: try blob.encodedManifest())
        harness.drive.seed(name: entry.driveName, content: remoteMemo)

        try await harness.service.restoreNow(modelContext: harness.context)

        let restoredURL = harness.file(entry.id, "project-2")
        #expect(try Data(contentsOf: restoredURL) == remoteMemo)
        #expect(try harness.context.fetch(FetchDescriptor<SongProject>()).map(\.id) == ["project-2"])
        #expect(try harness.context.fetch(FetchDescriptor<Recording>()).map { [$0.id, $0.key, $0.sha256, $0.origin] } == [[entry.id, "project-2/demo.m4a", entry.sha256, "restored"]])
        #expect(harness.service.lastReport?.damagedRecordings == [])
    }

    @MainActor
    @Test func restoreDiscardsMismatchedAudioAndNeverOverwritesALocalFile() async throws {
        let harness = try await makeHarness()
        let local = Data([1, 1, 1])
        try harness.writeFile(local, projectId: "project-3", fileName: "mine.m4a")
        let remoteMine = Data([2, 2, 2])
        let corrupt = Data([3, 3, 3])
        let mine = SyncRecording(projectId: "project-3", fileName: "mine.m4a", bytes: 3, sha256: RecordingBackupManifest.sha256Hex(remoteMine))
        let broken = SyncRecording(projectId: "project-3", fileName: "broken.m4a", bytes: 3, sha256: RecordingBackupManifest.sha256Hex(Data([4, 4, 4])))
        let blob = SyncBlob(
            projects: [SyncSongProject(id: "project-3", title: "Song", lyrics: "", theme: "", updatedAt: Date(timeIntervalSince1970: 1))],
            recordings: [mine, broken]
        )
        harness.drive.seed(name: SyncBlob.driveFileName, content: try blob.encodedManifest())
        harness.drive.seed(name: mine.driveName, content: remoteMine)
        harness.drive.seed(name: broken.driveName, content: corrupt)

        await #expect(throws: BackupError.damagedRemoteRecordings(["broken.m4a"])) {
            try await harness.service.restoreNow(modelContext: harness.context)
        }

        // The Drive recording is another recording that shares the name: both are
        // kept under their ids, with one display name; the damaged one is not.
        #expect(harness.audios("project-3") == [remoteMine, local])
        #expect(try Data(contentsOf: harness.file(mine.id, "project-3")) == remoteMine)
        #expect(try harness.context.fetch(FetchDescriptor<Recording>()).map(\.displayName) == ["mine.m4a", "mine.m4a"])
        #expect(harness.service.lastReport?.damagedRecordings == ["broken.m4a"])
        #expect(harness.service.lastBackupAt == nil)
    }

    @MainActor
    @Test func twoRecordingsSharingANameAreBothKept() async throws {
        let harness = try await makeHarness()
        harness.context.insert(SongProject(id: "song", title: "Song", updatedAt: Date(timeIntervalSince1970: 1)))
        try harness.context.save()
        let local = Data([1, 2, 3])
        let drive = Data([9, 9])
        try await harness.writeMemo(local, projectId: "song", fileName: "take.m4a")
        let entry = SyncRecording(projectId: "song", fileName: "take.m4a", bytes: 2, sha256: RecordingBackupManifest.sha256Hex(drive))
        harness.drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(recordings: [entry]).encodedManifest())
        harness.drive.seedRecording(entry, content: drive)

        try await harness.service.backupNow(modelContext: harness.context)
        try await harness.service.restoreNow(modelContext: harness.context)

        let manifest = try SyncBlob.decodeManifest(try #require(harness.drive.content(named: SyncBlob.driveFileName)))
        let rows = try harness.context.fetch(FetchDescriptor<Recording>())
        #expect(Set(manifest.recordings.map(\.id)) == Set(rows.map(\.id)) && rows.count == 2 && rows.contains { $0.id == entry.id })
        #expect(manifest.recordings.map(\.fileName) == ["take.m4a", "take.m4a"] && rows.allSatisfy { $0.displayName == "take.m4a" })
        #expect(harness.drive.content(named: entry.driveName) == drive)
        #expect(try Data(contentsOf: harness.file(entry.id, "song")) == drive)
        #expect(harness.audios("song") == [drive, local])
    }

    @MainActor
    @Test func restoreWithoutAnyBackupSaysSo() async throws {
        let harness = try await makeHarness()

        await #expect(throws: BackupError.noRemoteBackup) {
            try await harness.service.restoreNow(modelContext: harness.context)
        }
    }

    @MainActor
    @Test func restorePushesLocalOnlyRecordingsAndMergedManifestBackToDrive() async throws {
        let harness = try await makeHarness()
        harness.context.insert(SongProject(id: "local-project", title: "Local Hook", lyrics: "local lyric", theme: "dark",
                                           updatedAt: Date(timeIntervalSince1970: 1_700_000_070)))
        try harness.context.save()
        let memoData = Data([4, 3, 2, 1])
        try await harness.writeMemo(memoData, projectId: "local-project", fileName: "restore-push.m4a")
        harness.drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(savedAt: Date(timeIntervalSince1970: 1)).encodedManifest())

        try await harness.service.restoreNow(modelContext: harness.context)

        let pushed = try SyncBlob.decodeManifest(try #require(harness.drive.content(named: SyncBlob.driveFileName)))
        #expect(pushed.projects.map(\.id) == ["local-project"])
        let id = try harness.rowId("restore-push.m4a")
        #expect(pushed.recordings.map(\.driveName) == ["rec_\(id)"])
        #expect(harness.drive.content(named: "rec_\(id)") == memoData)
    }

    @MainActor
    @Test func restorePublishesPermanentDeletionBeforeRemovingRemoteContent() async throws {
        let harness = try await makeHarness()
        let remoteMemo = Data([7, 7, 7])
        let entry = SyncRecording(projectId: "gone", fileName: "take.m4a", bytes: 3, sha256: RecordingBackupManifest.sha256Hex(remoteMemo))
        let staleRemote = SyncBlob(
            projects: [SyncSongProject(id: "gone", title: "Stale", lyrics: "stale lyric", theme: "", updatedAt: Date(timeIntervalSince1970: 2_000_000_000))],
            recordings: [entry],
            savedAt: Date(timeIntervalSince1970: 2_000_000_000),
            savedByClientId: "stale-peer"
        )
        harness.context.insert(SyncDeletionRecord(projectId: "gone", deletedAt: 4_000_000_000_000))
        try harness.context.save()
        harness.drive.seed(name: SyncBlob.driveFileName, content: try staleRemote.encodedManifest())
        harness.drive.seedRecording(entry, content: remoteMemo)

        try await harness.service.restoreNow(modelContext: harness.context)

        let manifest = try SyncBlob.decodeManifest(try #require(harness.drive.content(named: SyncBlob.driveFileName)))
        #expect(manifest.projects.isEmpty)
        #expect(manifest.recordings.isEmpty)
        // The song's recording gets its own tombstone by id.
        let tombstones = [SyncDeletion(projectId: "gone", deletedAt: 4_000_000_000_000),
                          SyncDeletion(projectId: "gone", recordingId: entry.id, fileName: "take.m4a", deletedAt: 4_000_000_000_000)]
        #expect(manifest.deletions == tombstones)
        #expect(harness.drive.content(named: entry.driveName) == nil)
        #expect(try harness.context.fetch(FetchDescriptor<SongProject>()).isEmpty)
        #expect(try DeletionStore.all(in: harness.context).count == 2)
    }

    @MainActor
    @Test func backupCanonicalizesTombstonesWithoutAnExistingRemoteManifest() async throws {
        let harness = try await makeHarness()
        harness.context.insert(SongProject(id: "gone", title: "Stale", lyrics: "must stay deleted", updatedAt: Date(timeIntervalSince1970: 100)))
        harness.context.insert(SyncDeletionRecord(projectId: "gone", deletedAt: 200_000))
        try harness.context.save()

        try await harness.service.backupNow(modelContext: harness.context)

        let manifest = try SyncBlob.decodeManifest(try #require(harness.drive.content(named: SyncBlob.driveFileName)))
        #expect(manifest.projects.isEmpty)
        #expect(manifest.trashed.isEmpty)
        #expect(manifest.recordings.isEmpty)
        #expect(manifest.deletions == [SyncDeletion(projectId: "gone", deletedAt: 200_000)])
    }

    @MainActor
    @Test func failedRemoteRecordingCleanupRetriesFromDurableProjectTombstone() async throws {
        let harness = try await makeHarness()
        let entry = SyncRecording(projectId: "gone", fileName: "take.m4a", bytes: 3, sha256: RecordingBackupManifest.sha256Hex(Data([1, 2, 3])))
        let remote = SyncBlob(
            projects: [SyncSongProject(id: "gone", title: "Stale", lyrics: "stale", theme: "", updatedAt: Date(timeIntervalSince1970: 100))],
            recordings: [entry],
            savedAt: Date(timeIntervalSince1970: 100),
            savedByClientId: "stale-peer"
        )
        harness.context.insert(SyncDeletionRecord(projectId: "gone", deletedAt: 4_000_000_000_000))
        try harness.context.save()
        harness.drive.seed(name: SyncBlob.driveFileName, content: try remote.encodedManifest())
        harness.drive.seedRecording(entry, content: Data([1, 2, 3]))
        harness.drive.failNextDelete(named: entry.driveName)

        await #expect(throws: BackupError.self) {
            try await harness.service.restoreNow(modelContext: harness.context)
        }
        #expect(harness.drive.content(named: entry.driveName) != nil)

        // The retry runs after a relaunch, from the persisted proof only (T6.56): new
        // store objects and settings, which still hold the tombstone and the proof.
        let relaunched = try await harness.reopened()
        #expect(relaunched.container !== harness.container && relaunched.defaults !== harness.defaults)
        #expect(try relaunched.context.fetch(FetchDescriptor<SyncDeletionRecord>()).map(\.projectId) == ["gone"])
        #expect(relaunched.defaults.data(forKey: "backup-proven-covered-recordings") != nil, "the proof was persisted before the failed delete")
        try await relaunched.service.restoreNow(modelContext: relaunched.context)

        #expect(harness.drive.content(named: entry.driveName) == nil)
        let manifest = try SyncBlob.decodeManifest(try #require(harness.drive.content(named: SyncBlob.driveFileName)))
        #expect(manifest.deletions == [SyncDeletion(projectId: "gone", deletedAt: 4_000_000_000_000),
                                       SyncDeletion(projectId: "gone", recordingId: entry.id, fileName: "take.m4a", deletedAt: 4_000_000_000_000)])
        #expect(manifest.recordings.isEmpty)
    }

    @MainActor
    @Test func networkWaitCannotOverwriteNewerPersistedWritingAtApply() async throws {
        let harness = try await makeHarness()
        let project = SongProject(id: "draft", title: "Draft", lyrics: "before network wait", updatedAt: Date(timeIntervalSince1970: 100))
        harness.context.insert(project)
        try harness.context.save()
        harness.drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(savedAt: Date(timeIntervalSince1970: 1)).encodedManifest())
        harness.drive.beforeManifestWrite = {
            project.lyrics = "edited while upload waited"
            project.updatedAt = Date(timeIntervalSince1970: 200)
            try harness.context.save()
        }

        try await harness.service.restoreNow(modelContext: harness.context)

        let stored = try #require(harness.context.fetch(FetchDescriptor<SongProject>()).first)
        #expect(stored.lyrics == "edited while upload waited")
        #expect(stored.updatedAt == Date(timeIntervalSince1970: 200))
    }

    @MainActor
    @Test func networkWaitCannotResurrectAConcurrentPermanentDeletion() async throws {
        let harness = try await makeHarness()
        harness.context.insert(SongProject(id: "draft", title: "Draft", lyrics: "delete while upload waits", updatedAt: Date(timeIntervalSince1970: 100)))
        try harness.context.save()
        harness.drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(savedAt: Date(timeIntervalSince1970: 1)).encodedManifest())
        harness.drive.beforeManifestWrite = {
            harness.context.insert(SyncDeletionRecord(projectId: "draft", deletedAt: 200_000))
            try harness.context.save()
        }

        try await harness.service.restoreNow(modelContext: harness.context)

        #expect(try harness.context.fetch(FetchDescriptor<SongProject>()).isEmpty)
        #expect(try harness.context.fetch(FetchDescriptor<SyncDeletionRecord>()).map(\.projectId) == ["draft"])
    }

    // MARK: Recordings stay out of the backup until finished, and must be on Drive

    @MainActor
    @Test func aBackupDuringRecordingWaitsForTheFinishedAudio() async throws {
        let harness = try await makeHarness()
        harness.context.insert(SongProject(id: "song", title: "Song"))
        try harness.context.save()
        // The recorder writes outside the memo folder until it finishes (A22).
        let staged = FileManager.default.temporaryDirectory.appendingPathComponent("in-progress-\(UUID().uuidString)/take.m4a")
        try FileManager.default.createDirectory(at: staged.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data([1, 2]).write(to: staged)
        try await harness.service.library.reconcile(context: harness.context)

        try await harness.service.backupNow(modelContext: harness.context)
        #expect(try SyncBlob.decodeManifest(try #require(harness.drive.content(named: SyncBlob.driveFileName))).recordings.isEmpty)

        let finished = Data([1, 2, 3, 4, 5])
        try finished.write(to: staged)
        harness.service.library.context = harness.context
        _ = try harness.service.library.publishFinished(staged, projectId: "song", preferredName: "take.m4a", origin: .recorded)
        try await harness.service.backupNow(modelContext: harness.context)

        let row = try #require(harness.context.fetch(FetchDescriptor<Recording>()).first)
        #expect(row.audio == finished && row.origin == "recorded")
        #expect(harness.drive.content(named: "rec_\(row.id)") == finished)
        let manifest = try SyncBlob.decodeManifest(try #require(harness.drive.content(named: SyncBlob.driveFileName)))
        #expect(manifest.recordings.map(\.id) == [row.id])
    }

    @MainActor
    @Test func aBackupNeverChangesLocalFilesOrRows() async throws {
        let harness = try await makeHarness()
        try harness.writeFile(Data([3]), projectId: "song", fileName: "unseen.m4a")

        try await harness.service.backupNow(modelContext: harness.context)

        // The library has not picked the file up yet, and a backup does not either.
        #expect(try harness.context.fetch(FetchDescriptor<Recording>()).isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: harness.memosRoot.appendingPathComponent("song").path) == ["unseen.m4a"])
    }

    @MainActor
    @Test func audioListedButMissingOnDriveFailsTheBackupAndIsNamedByRestore() async throws {
        let harness = try await makeHarness()
        let entry = SyncRecording(projectId: "song", fileName: "lost.m4a", bytes: 3, sha256: RecordingBackupManifest.sha256Hex(Data([1, 2, 3])))
        harness.drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(
            projects: [SyncSongProject(id: "song", title: "Song", lyrics: "words", theme: "", updatedAt: Date(timeIntervalSince1970: 1))],
            recordings: [entry]
        ).encodedManifest())

        await #expect(throws: BackupError.missingRemoteRecordings(["lost.m4a"])) {
            try await harness.service.backupNow(modelContext: harness.context)
        }
        await #expect(throws: BackupError.missingRemoteRecordings(["lost.m4a"])) {
            try await harness.service.restoreNow(modelContext: harness.context)
        }
        // The songs still arrive; the run is not recorded as a complete success.
        #expect(try harness.context.fetch(FetchDescriptor<SongProject>()).map(\.id) == ["song"])
        #expect(harness.service.lastBackupAt == nil)
        #expect(harness.service.backgroundBackupFailureDescription == "1 recording in the backup has no audio on Google Drive: lost.m4a")
    }

    @MainActor
    @Test func restoredAudioKeepsItsUploadTimeSoALaterTombstoneStillWins() async throws {
        let harness = try await makeHarness()
        let audio = Data([6, 6, 6])
        let entry = SyncRecording(projectId: "song", fileName: "old.m4a", bytes: 3, sha256: RecordingBackupManifest.sha256Hex(audio), uploadedAt: Date(timeIntervalSince1970: 1_000))
        harness.drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(
            projects: [SyncSongProject(id: "song", title: "Song", lyrics: "", theme: "", updatedAt: Date(timeIntervalSince1970: 9_000))],
            recordings: [entry]
        ).encodedManifest())
        harness.drive.seed(name: entry.driveName, content: audio, appProperties: ["sha256": entry.sha256, "bytes": "3"])

        try await harness.service.restoreNow(modelContext: harness.context)
        let row = try #require(harness.context.fetch(FetchDescriptor<Recording>()).first)
        #expect(row.uploadedAt == Date(timeIntervalSince1970: 1_000))

        harness.context.insert(SyncRecordingDeletion(projectId: "song", recordingId: entry.id, fileName: "old.m4a", deletedAt: 5_000_000))
        try harness.context.save()
        try await harness.service.backupNow(modelContext: harness.context)

        let manifest = try SyncBlob.decodeManifest(try #require(harness.drive.content(named: SyncBlob.driveFileName)))
        #expect(manifest.recordings.isEmpty)
        #expect(manifest.projects.map(\.id) == ["song"])
    }

    @MainActor
    @Test func importedAudioKeepsItsTimeThroughExportSoAnOlderTombstoneElsewhereStillWins() async throws {
        let deviceA = try await makeHarness()
        let audio = Data([4, 5])
        let take = SyncRecording(projectId: "S", fileName: "take.m4a", bytes: 2, sha256: RecordingBackupManifest.sha256Hex(audio), uploadedAt: Date(timeIntervalSince1970: 1_000))
        let zip = try BackupArchive.zip([
            ("manifest.json", try SyncBlob(projects: [SyncSongProject(id: "S", title: "S", lyrics: "", theme: "", updatedAt: Date(timeIntervalSince1970: 9_000))], recordings: [take]).encodedManifest()),
            ("recordings/S/take.m4a", audio),
        ])
        try await deviceA.service.importArchive(zip, modelContext: deviceA.context)
        let row = try #require(deviceA.context.fetch(FetchDescriptor<Recording>()).first)
        #expect(row.uploadedAt == Date(timeIntervalSince1970: 1_000) && row.origin == "imported")

        let exported = try deviceA.service.exportArchive(modelContext: deviceA.context, now: Date())
        let exportedManifest = try SyncBlob.decodeManifest(try #require(BackupArchive.unzip(exported.data)["manifest.json"]))
        #expect(exportedManifest.recordings.map(\.uploadedAt) == [Date(timeIntervalSince1970: 1_000)])

        let deviceB = try await makeHarness()
        deviceB.context.insert(SyncDeletionRecord(projectId: "S", deletedAt: 5_000_000))
        try deviceB.context.save()
        try await deviceB.service.importArchive(exported.data, modelContext: deviceB.context)

        #expect(try deviceB.context.fetch(FetchDescriptor<SongProject>()).map(\.id) == ["S"])
        #expect(deviceB.audios("S").isEmpty)
    }

    @MainActor
    @Test func aTrashOnlyTakeGetsItsOwnTombstoneSoARevivalCannotBringItBack() async throws {
        let harness = try await makeHarness()
        harness.context.insert(SongProject(id: "S", title: "S", updatedAt: Date(timeIntervalSince1970: 500)))
        try harness.context.save()
        // A take from 1000 s, then moved to the recordings Trash.
        let library = harness.service.library
        library.context = harness.context
        let staged = FileManager.default.temporaryDirectory.appendingPathComponent("take-\(UUID().uuidString).m4a")
        try Data([1, 1]).write(to: staged)
        let live = try library.publishFinished(staged, projectId: "S", preferredName: "take.m4a", origin: .recorded)
        let row = try #require(harness.context.fetch(FetchDescriptor<Recording>()).first)
        row.uploadedAt = Date(timeIntervalSince1970: 1_000)
        try harness.context.save()
        let trashed = try library.trashRecording(at: live, trashedAt: Date(timeIntervalSince1970: 1_500)).url
        let takeId = row.id
        harness.drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(deletions: [SyncDeletion(projectId: "S", deletedAt: 5_000_000)]).encodedManifest())

        try await harness.service.restoreNow(modelContext: harness.context)
        #expect(!FileManager.default.fileExists(atPath: trashed.path))
        #expect(try harness.context.fetch(FetchDescriptor<SongProject>()).isEmpty)
        let protection = SyncDeletion(projectId: "S", recordingId: takeId, fileName: "take.m4a", deletedAt: 5_000_000)
        #expect(try DeletionStore.all(in: harness.context).contains(protection))

        // The song comes back newer; a device that was offline still holds the take.
        harness.context.insert(SongProject(id: "S", title: "S", lyrics: "revived", updatedAt: Date(timeIntervalSince1970: 9_000)))
        try harness.context.save()
        let offline = SyncRecording(id: takeId, projectId: "S", fileName: "take.m4a", bytes: 2, sha256: RecordingBackupManifest.sha256Hex(Data([1, 1])), uploadedAt: Date(timeIntervalSince1970: 1_000))
        harness.drive.concurrentWrites = [try SyncBlob(projects: [SyncSongProject(id: "S", title: "S", lyrics: "old", theme: "", updatedAt: Date(timeIntervalSince1970: 500))], recordings: [offline]).encodedManifest()]
        harness.drive.seedRecording(offline, content: Data([1, 1]))
        try await harness.service.backupNow(modelContext: harness.context)

        let manifest = try SyncBlob.decodeManifest(try #require(harness.drive.content(named: SyncBlob.driveFileName)))
        #expect(manifest.projects.map(\.lyrics) == ["revived"])
        #expect(manifest.recordings.isEmpty)
        #expect(manifest.deletions == [protection])
    }

    @MainActor
    @Test func aTombstoneWrittenWhileAudioUploadsJoinsBeforeTheManifestIsCommitted() async throws {
        let harness = try await makeHarness()
        harness.context.insert(SongProject(id: "S", title: "S", updatedAt: Date(timeIntervalSince1970: 100)))
        try harness.context.save()
        try await harness.writeMemo(Data([1, 2]), projectId: "S", fileName: "take.m4a")
        harness.drive.duringRecordingUpload = {
            harness.drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(deletions: [SyncDeletion(projectId: "S", deletedAt: Date().epochMilliseconds + 60_000)]).encodedManifest())
        }

        try await harness.service.backupNow(modelContext: harness.context)

        let manifest = try SyncBlob.decodeManifest(try #require(harness.drive.content(named: SyncBlob.driveFileName)))
        #expect(manifest.projects.isEmpty)
        #expect(manifest.recordings.isEmpty)
        #expect(manifest.deletions.contains { $0.isSongTombstone && $0.projectId == "S" })
        #expect(manifest.deletions.contains { $0.recordingId == (try? harness.rowId("take.m4a")) })
    }

    @MainActor
    @Test func missingDriveAudioFailsRestoreEvenWhenALocalFileHasItsName() async throws {
        let harness = try await makeHarness()
        try await harness.writeMemo(Data([7]), projectId: "song", fileName: "take.m4a")
        let entry = SyncRecording(projectId: "song", fileName: "take.m4a", bytes: 1, sha256: RecordingBackupManifest.sha256Hex(Data([8])))
        harness.drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(
            projects: [SyncSongProject(id: "song", title: "Song", lyrics: "", theme: "", updatedAt: Date(timeIntervalSince1970: 1))],
            recordings: [entry]
        ).encodedManifest())

        await #expect(throws: BackupError.missingRemoteRecordings(["take.m4a"])) {
            try await harness.service.restoreNow(modelContext: harness.context)
        }
        #expect(harness.service.lastBackupAt == nil)
        #expect(harness.service.backgroundBackupFailureDescription != nil)
    }

    @MainActor
    @Test func fractionalSecondsDecideAgainstATombstone() async throws {
        let take = SyncRecording(projectId: "song", fileName: "take.m4a", bytes: 1, sha256: RecordingBackupManifest.sha256Hex(Data([1])),
                                 uploadedAt: Date(millisecondsSince1970: 1_000_400))
        let roundTripped = try SyncBlob.decodeManifest(try SyncBlob(recordings: [take]).encodedManifest()).recordings
        #expect(roundTripped.map(\.uploadedAt.epochMilliseconds) == [1_000_400])
        let after = try SyncMerger.merge(local: SyncBlob(recordings: roundTripped), remote: SyncBlob(deletions: [SyncDeletion(projectId: "song", recordingId: take.id, fileName: "take.m4a", deletedAt: 1_000_401)]))
        let before = try SyncMerger.merge(local: SyncBlob(recordings: roundTripped), remote: SyncBlob(deletions: [SyncDeletion(projectId: "song", recordingId: take.id, fileName: "take.m4a", deletedAt: 1_000_399)]))
        #expect(after.recordings.isEmpty)
        #expect(before.recordings.map(\.id) == [take.id])
    }

    @MainActor
    @Test func aDeletionMadeHereDuringARestoreWinsWhenItIsNewer() async throws {
        let harness = try await makeHarness()
        let audio = Data([5])
        let entry = SyncRecording(projectId: "song", fileName: "take.m4a", bytes: 1, sha256: RecordingBackupManifest.sha256Hex(audio), uploadedAt: Date(timeIntervalSince1970: 1_000))
        let later = SyncRecording(projectId: "song", fileName: "later.m4a", bytes: 1, sha256: RecordingBackupManifest.sha256Hex(audio), uploadedAt: Date(timeIntervalSince1970: 1_000))
        harness.drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(
            projects: [SyncSongProject(id: "song", title: "Song", lyrics: "", theme: "", updatedAt: Date(timeIntervalSince1970: 2_000))],
            recordings: [entry, later]
        ).encodedManifest())
        harness.drive.seedRecording(entry, content: audio)
        harness.drive.seedRecording(later, content: audio)
        // While the first download is in flight, the writer deletes both here: one
        // tombstone newer than the backup's copy, one older.
        harness.drive.afterManifestWrite = {
            harness.context.insert(SyncRecordingDeletion(projectId: "song", recordingId: entry.id, fileName: "take.m4a", deletedAt: 1_500_000))
            harness.context.insert(SyncRecordingDeletion(projectId: "song", recordingId: later.id, fileName: "later.m4a", deletedAt: 500_000))
            try harness.context.save()
        }

        try await harness.service.restoreNow(modelContext: harness.context)

        #expect(!FileManager.default.fileExists(atPath: harness.file(entry.id, "song").path))
        #expect(FileManager.default.fileExists(atPath: harness.file(later.id, "song").path))
    }

    @MainActor
    @Test func everyOldRecordingGoesUpRawEvenWhenATombstoneKeepsItOutOfTheManifest() async throws {
        let harness = try await makeHarness()
        harness.secrets.setString(passphrase, for: "drive-sync-passphrase")
        let oldAudio = Data([3, 3])
        try harness.seedLegacyBackup(audio: oldAudio)
        harness.context.insert(SyncDeletionRecord(projectId: "old-song", deletedAt: 4_000_000_000_000))
        try harness.context.save()

        try await harness.service.backupNow(modelContext: harness.context)

        let manifest = try SyncBlob.decodeManifest(try #require(harness.drive.content(named: SyncBlob.driveFileName)))
        #expect(manifest.recordings.isEmpty && manifest.projects.isEmpty)
        let raw = try #require(manifest.deletions.first { $0.recordingId != nil }?.recordingId)
        #expect(harness.drive.content(named: "rec_\(raw)") == oldAudio)
        #expect(harness.service.lastReport?.migratedLegacyBackup == true)
        #expect(harness.drive.content(named: "rhymeai-projects.json") == nil)
    }

    @MainActor
    @Test func aNameNotChangedHereTakesTheManifestsName() async throws {
        let harness = try await makeHarness()
        harness.context.insert(SongProject(id: "song", title: "Song", updatedAt: Date(timeIntervalSince1970: 1)))
        try harness.context.save()
        try await harness.writeMemo(Data([4, 4]), projectId: "song", fileName: "renamed here.m4a")
        let id = try harness.rowId("renamed here.m4a")
        let elsewhere = SyncRecording(id: id, projectId: "song", fileName: "renamed elsewhere.m4a", bytes: 2,
                                      sha256: RecordingBackupManifest.sha256Hex(Data([4, 4])), uploadedAt: Date(timeIntervalSince1970: 1_000))
        harness.drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(recordings: [elsewhere]).encodedManifest())
        harness.drive.seedRecording(elsewhere, content: Data([4, 4]))

        try await harness.service.backupNow(modelContext: harness.context)

        let manifest = try SyncBlob.decodeManifest(try #require(harness.drive.content(named: SyncBlob.driveFileName)))
        // Not renamed on this device: Drive's name stands, and this device takes it
        // as metadata; its file keeps its id.
        #expect(manifest.recordings.map(\.fileName) == ["renamed elsewhere.m4a"])
        #expect(manifest.recordings.map(\.uploadedAt) == [Date(timeIntervalSince1970: 1_000)], "the backed-up copy keeps its time")
        #expect(try harness.rowId("renamed elsewhere.m4a") == id)
        #expect(FileManager.default.fileExists(atPath: harness.file(id, "song").path))
    }

    // MARK: Lost updates between devices

    @MainActor
    @Test func everyWriteSeenAcrossRetriesSurvives() async throws {
        let harness = try await makeHarness()
        harness.context.insert(SongProject(id: "L", title: "L", updatedAt: Date(timeIntervalSince1970: 10)))
        try harness.context.save()
        func song(_ id: String) -> SyncSongProject { SyncSongProject(id: id, title: id, lyrics: "", theme: "", updatedAt: Date(timeIntervalSince1970: 20)) }
        harness.drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(projects: [song("R")]).encodedManifest())
        harness.drive.concurrentWrites = [try SyncBlob(projects: [song("T")]).encodedManifest(), try SyncBlob(projects: [song("U")]).encodedManifest()]

        try await harness.service.backupNow(modelContext: harness.context)

        let manifest = try SyncBlob.decodeManifest(try #require(harness.drive.content(named: SyncBlob.driveFileName)))
        #expect(manifest.projects.map(\.id) == ["L", "R", "T", "U"])
    }

    @MainActor
    @Test func aSongEditedAfterAConcurrentTombstoneSurvivesButItsOlderAudioDoesNot() async throws {
        let harness = try await makeHarness()
        harness.context.insert(SongProject(id: "S", title: "S", lyrics: "edited", updatedAt: Date(timeIntervalSince1970: 9_000)))
        try harness.context.save()
        let audio = Data([1, 2, 3])
        let take = SyncRecording(projectId: "S", fileName: "take.m4a", bytes: 3, sha256: RecordingBackupManifest.sha256Hex(audio), uploadedAt: Date(timeIntervalSince1970: 1_000))
        harness.drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(
            projects: [SyncSongProject(id: "S", title: "S", lyrics: "old", theme: "", updatedAt: Date(timeIntervalSince1970: 500))],
            recordings: [take]
        ).encodedManifest())
        harness.drive.seed(name: take.driveName, content: audio, appProperties: ["sha256": take.sha256, "bytes": "3"])
        harness.drive.concurrentWrites = [try SyncBlob(deletions: [SyncDeletion(projectId: "S", deletedAt: 5_000_000)]).encodedManifest()]

        try await harness.service.backupNow(modelContext: harness.context)

        let manifest = try SyncBlob.decodeManifest(try #require(harness.drive.content(named: SyncBlob.driveFileName)))
        #expect(manifest.projects.map(\.lyrics) == ["edited"])
        #expect(manifest.recordings.isEmpty)
        // The outlived song tombstone goes; the take keeps its own tombstone by id.
        #expect(manifest.deletions == [SyncDeletion(projectId: "S", recordingId: take.id, fileName: "take.m4a", deletedAt: 5_000_000)])
    }

    @MainActor
    @Test func importRevivesANewerSongOverALocalDeletionButNotItsOlderAudio() async throws {
        let harness = try await makeHarness()
        harness.context.insert(SyncDeletionRecord(projectId: "S", deletedAt: 5_000_000))
        try harness.context.save()
        let audio = Data([4, 5])
        let take = SyncRecording(projectId: "S", fileName: "take.m4a", bytes: 2, sha256: RecordingBackupManifest.sha256Hex(audio), uploadedAt: Date(timeIntervalSince1970: 1_000))
        let manifest = try SyncBlob(
            projects: [SyncSongProject(id: "S", title: "S", lyrics: "newer", theme: "", updatedAt: Date(timeIntervalSince1970: 9_000))],
            recordings: [take]
        ).encodedManifest()
        let zip = try BackupArchive.zip([("manifest.json", manifest), ("recordings/S/take.m4a", audio)])

        try await harness.service.importArchive(zip, modelContext: harness.context)

        #expect(try harness.context.fetch(FetchDescriptor<SongProject>()).map(\.lyrics) == ["newer"])
        #expect(harness.audios("S").isEmpty)
        #expect(try harness.context.fetch(FetchDescriptor<Recording>()).isEmpty)
    }


    @MainActor
    @Test func aManifestWrittenByAnotherDeviceMeanwhileIsMergedAndRewritten() async throws {
        let harness = try await makeHarness()
        harness.context.insert(SongProject(id: "mine", title: "Mine", updatedAt: Date(timeIntervalSince1970: 10)))
        try harness.context.save()
        let before = SyncBlob(projects: [SyncSongProject(id: "remote", title: "Remote", lyrics: "", theme: "", updatedAt: Date(timeIntervalSince1970: 5))])
        harness.drive.seed(name: SyncBlob.driveFileName, content: try before.encodedManifest())
        // The intervening write knows nothing of the earlier remote song.
        let theirs = SyncBlob(projects: [SyncSongProject(id: "theirs", title: "Theirs", lyrics: "", theme: "", updatedAt: Date(timeIntervalSince1970: 20))])
        harness.drive.concurrentWrites = [try theirs.encodedManifest()]

        try await harness.service.backupNow(modelContext: harness.context)

        let manifest = try SyncBlob.decodeManifest(try #require(harness.drive.content(named: SyncBlob.driveFileName)))
        #expect(Set(manifest.projects.map(\.id)) == Set(["remote", "mine", "theirs"]))
        #expect(harness.drive.uploads(named: SyncBlob.driveFileName) == 2)
    }

    @MainActor
    @Test func writesThatNeverReadBackGiveUpAfterThreeAttempts() async throws {
        let harness = try await makeHarness()
        harness.drive.concurrentWrites = try (1...12).map { index in
            try SyncBlob(projects: [SyncSongProject(id: "other-\(index)", title: "", lyrics: "", theme: "", updatedAt: Date(timeIntervalSince1970: Double(index)))]).encodedManifest()
        }

        await #expect(throws: BackupError.backupConflict) {
            try await harness.service.backupNow(modelContext: harness.context)
        }
        // One write, whose read-back finds another device's manifest; then each of the
        // three looks before the next write finds yet another, and the run gives up (T6.59).
        #expect(harness.drive.uploads(named: SyncBlob.driveFileName) == 1)
        #expect(harness.drive.concurrentWrites.count == 12 - 1 - 3)
        #expect(BackupError.backupConflict.errorDescription == "Backup conflict, will retry.")
    }

    @MainActor
    @Test func aDeletionArrivingDuringTheSecondUploadIsSeenBeforeTheManifestIsWritten() async throws {
        let harness = try await makeHarness()
        harness.context.insert(SongProject(id: "S", title: "S", updatedAt: Date(timeIntervalSince1970: 100)))
        try harness.context.save()
        try await harness.writeMemo(Data([1]), projectId: "S", fileName: "one.m4a")
        try await harness.writeMemo(Data([2]), projectId: "S", fileName: "two.m4a")
        harness.drive.duringRecordingUploadNumber[2] = {
            harness.drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(deletions: [SyncDeletion(projectId: "S", deletedAt: Date().epochMilliseconds + 60_000)]).encodedManifest())
        }

        try await harness.service.backupNow(modelContext: harness.context)

        let manifest = try SyncBlob.decodeManifest(try #require(harness.drive.content(named: SyncBlob.driveFileName)))
        #expect(manifest.projects.isEmpty && manifest.recordings.isEmpty)
        #expect(Set(manifest.deletions.compactMap(\.recordingId)) == [try harness.rowId("one.m4a"), try harness.rowId("two.m4a")])
    }

    @MainActor
    @Test func restoreResolvesTheCounterexampleOnceAtCommit() async throws {
        // Song 40 outlives tombstone 20; the take is 30 here and 10 on Drive, and
        // Drive's copy wins, so the tombstone removes it.
        let harness = try await makeHarness()
        harness.context.insert(SongProject(id: "S", title: "S", updatedAt: Date(timeIntervalSince1970: 40)))
        try harness.context.save()
        let audio = Data([3, 3])
        let local = SyncRecording(id: "R", projectId: "S", fileName: "take.m4a", bytes: 2, sha256: RecordingBackupManifest.sha256Hex(audio), uploadedAt: Date(timeIntervalSince1970: 30))
        try harness.service.library.commitRestored(audio, entry: local, origin: .restored, context: harness.context)
        var remote = local
        remote.uploadedAt = Date(timeIntervalSince1970: 10)
        harness.drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(recordings: [remote], deletions: [SyncDeletion(projectId: "S", deletedAt: 20_000)]).encodedManifest())
        harness.drive.seedRecording(remote, content: audio)

        try await harness.service.restoreNow(modelContext: harness.context)

        #expect(try harness.context.fetch(FetchDescriptor<Recording>()).isEmpty)
        #expect(try harness.context.fetch(FetchDescriptor<SyncRecordingDeletion>()).contains { $0.recordingId == "R" && $0.deletedAt == 20_000 })
        #expect(try harness.context.fetch(FetchDescriptor<SongProject>()).map(\.id) == ["S"])
        let manifest = try SyncBlob.decodeManifest(try #require(harness.drive.content(named: SyncBlob.driveFileName)))
        #expect(manifest.recordings.isEmpty && manifest.projects.map(\.id) == ["S"])
        #expect(manifest.deletions.contains { $0.recordingId == "R" })
    }

    @MainActor
    @Test func importKeepsALocalRecordingWithTheSameNameAndAddsTheArchivedOneById() async throws {
        let source = try await makeHarness()
        source.context.insert(SongProject(id: "song", title: "Song"))
        try source.context.save()
        try await source.writeMemo(Data([0xA]), projectId: "song", fileName: "take.m4a")
        let archive = try source.service.exportArchive(modelContext: source.context, now: Date())
        let archivedId = try source.rowId("take.m4a")

        let target = try await makeHarness()
        try await target.writeMemo(Data([0xB]), projectId: "song", fileName: "take.m4a")
        let localId = try target.rowId("take.m4a")
        try await target.service.importArchive(archive.data, modelContext: target.context)

        // Both are kept by id under one display name; nothing is renamed (A36).
        let rows = Dictionary(uniqueKeysWithValues: try target.context.fetch(FetchDescriptor<Recording>()).map { ($0.id, $0) })
        #expect(rows[archivedId]?.displayName == "take.m4a" && rows[archivedId]?.audio == Data([0xA]))
        #expect(rows[localId]?.displayName == "take.m4a" && rows[localId]?.audio == Data([0xB]))
        #expect(try Data(contentsOf: target.file(archivedId, "song")) == Data([0xA]))
        #expect(try Data(contentsOf: target.file(localId, "song")) == Data([0xB]))
    }

    @MainActor
    @Test func exportNumbersRepeatedNamesByPrecedenceAndImportKeepsTheNames() async throws {
        let source = try await makeHarness()
        source.context.insert(SongProject(id: "song", title: "Song", updatedAt: Date(timeIntervalSince1970: 1)))
        try source.context.save()
        func entry(_ id: String, _ seconds: TimeInterval, _ byte: UInt8) -> (SyncRecording, Data) {
            let audio = Data([byte])
            return (SyncRecording(id: id, projectId: "song", fileName: "take.m4a", bytes: 1, sha256: RecordingBackupManifest.sha256Hex(audio), uploadedAt: Date(timeIntervalSince1970: seconds)), audio)
        }
        // Inserted later-first: the earlier recording still gets the plain name.
        for (recording, audio) in [entry("late", 30, 3), entry("early", 10, 1), entry("middle", 20, 2)] {
            try source.service.library.commitRestored(audio, entry: recording, origin: .restored, context: source.context)
        }
        let archive = try source.service.exportArchive(modelContext: source.context, now: Date())
        let files = try BackupArchive.unzip(archive.data)
        #expect(files["recordings/song/take.m4a"] == Data([1]))
        #expect(files["recordings/song/take 2.m4a"] == Data([2]))
        #expect(files["recordings/song/take 3.m4a"] == Data([3]))
        // The numbering is the export's alone: the manifest keeps the names.
        #expect(try SyncBlob.decodeManifest(try #require(files["manifest.json"])).recordings.allSatisfy { $0.fileName == "take.m4a" })

        let target = try await makeHarness()
        try await target.service.importArchive(archive.data, modelContext: target.context)
        let rows = Dictionary(uniqueKeysWithValues: try target.context.fetch(FetchDescriptor<Recording>()).map { ($0.id, $0) })
        #expect(rows.mapValues(\.audio) == ["early": Data([1]), "middle": Data([2]), "late": Data([3])])
        #expect(rows.values.allSatisfy { $0.displayName == "take.m4a" })
        #expect(target.service.lastReport?.damagedRecordings.isEmpty == true)
    }

    @MainActor
    @Test func anIdTombstoneWithoutAFileNameNeverDeletesTheSong() async throws {
        let harness = try await makeHarness()
        harness.context.insert(SongProject(id: "song", title: "Song", updatedAt: Date(timeIntervalSince1970: 1)))
        try harness.context.save()
        try await harness.writeMemo(Data([1]), projectId: "song", fileName: "keep.m4a")
        let blob = SyncBlob(projects: [SyncSongProject(id: "song", title: "Song", lyrics: "", theme: "", updatedAt: Date(timeIntervalSince1970: 1))],
                            deletions: [SyncDeletion(projectId: "song", recordingId: "some-other-take", fileName: nil, deletedAt: 4_000_000_000_000)])
        try await harness.service.importArchive(try blob.encodedManifest(), modelContext: harness.context)

        #expect(try harness.context.fetch(FetchDescriptor<SongProject>()).map(\.id) == ["song"])
        #expect(try harness.context.fetch(FetchDescriptor<Recording>()).map(\.displayName) == ["keep.m4a"])
        #expect(try harness.context.fetch(FetchDescriptor<SyncRecordingDeletion>()).map(\.recordingId) == ["some-other-take"])
    }

    @MainActor
    @Test func aTombstoneWithoutATimeIsRefusedBeforeAnythingIsSaved() async throws {
        let harness = try await makeHarness()
        let manifest = try SyncBlob(deletions: [SyncDeletion(projectId: "song", deletedAt: 1)]).encodedManifest()
        let zeroed = try #require(String(data: manifest, encoding: .utf8)).replacingOccurrences(of: "\"deletedAt\":1", with: "\"deletedAt\":0")
        // The hash no longer matches either way; a bare manifest without one is checked too.
        var fields = try #require(try JSONSerialization.jsonObject(with: Data(zeroed.utf8)) as? [String: Any])
        fields.removeValue(forKey: "manifestSha256")
        await #expect(throws: (any Error).self) {
            try await harness.service.importArchive(try JSONSerialization.data(withJSONObject: fields), modelContext: harness.context)
        }
        #expect(throws: (any Error).self) { try DeletionStore.upsert(SyncDeletion(projectId: "song", deletedAt: 0), in: harness.context) }
        #expect(try harness.context.fetch(FetchDescriptor<SyncDeletionRecord>()).isEmpty)
    }

    @MainActor
    @Test func twoOfflineRenamesSettleOnTheLastOneWritten() async throws {
        let drive = FakeDriveClient()
        let deviceA = try await makeHarness(oauthProvider: FakeOAuthProvider(), drive: drive)
        let deviceB = try await makeHarness(oauthProvider: FakeOAuthProvider(), drive: drive)
        let audio = Data([5, 5])
        let take = SyncRecording(id: "b", projectId: "song", fileName: "take.m4a", bytes: 2, sha256: RecordingBackupManifest.sha256Hex(audio), uploadedAt: Date(timeIntervalSince1970: 20))
        for harness in [deviceA, deviceB] {
            harness.context.insert(SongProject(id: "song", title: "Song", updatedAt: Date(timeIntervalSince1970: 1)))
            try harness.context.save()
            try harness.service.library.commitRestored(audio, entry: take, origin: .restored, context: harness.context)
            try await harness.service.library.reconcile(context: harness.context)
            try await harness.service.backupNow(modelContext: harness.context)
        }
        // A renames to foo, B (offline) to bar.
        try deviceA.service.library.renameRecording(at: deviceA.file("b", "song"), to: "foo.m4a")
        try deviceB.service.library.renameRecording(at: deviceB.file("b", "song"), to: "bar.m4a")

        var names: [String] = []
        for harness in [deviceA, deviceB, deviceA, deviceB] {
            try await harness.service.backupNow(modelContext: harness.context)
            let manifest = try SyncBlob.decodeManifest(try #require(drive.content(named: SyncBlob.driveFileName)))
            names.append(try #require(manifest.recordings.first).fileName)
        }
        #expect(names == ["foo.m4a", "bar.m4a", "bar.m4a", "bar.m4a"])
        func driveClaim() throws -> String {
            let data = try #require(drive.content(named: SyncBlob.driveFileName))
            return try #require(SyncBlob.decodeManifest(data).recordings.first).fileName
        }
        // Another backup from A before it reconciles: still bar.
        try await deviceA.service.backupNow(modelContext: deviceA.context)
        #expect(try driveClaim() == "bar.m4a")
        // A took bar as metadata; its file never moved.
        let row = try #require(deviceA.context.fetch(FetchDescriptor<Recording>()).first)
        #expect(row.displayName == "bar.m4a" && !row.displayNameChanged)
        #expect(FileManager.default.fileExists(atPath: deviceA.file("b", "song").path))
        // Cleared settings mean "take the manifest's", not "renamed here".
        deviceA.service.forgetLocalSyncState()
        try await deviceA.service.backupNow(modelContext: deviceA.context)
        #expect(try driveClaim() == "bar.m4a")
        // Restore keeps it, on the device and on Drive.
        try await deviceA.service.restoreNow(modelContext: deviceA.context)
        #expect(row.displayName == "bar.m4a")
        #expect(try driveClaim() == "bar.m4a")
    }

    @MainActor
    @Test func aSongWithoutATimeIsStampedOnTheRowOnce() async throws {
        let harness = try await makeHarness()
        harness.context.insert(SongProject(id: "song", title: "Song", updatedAt: Date(timeIntervalSince1970: 0)))
        try harness.context.save()
        try await harness.service.backupNow(modelContext: harness.context)
        let song = try #require(harness.context.fetch(FetchDescriptor<SongProject>()).first)
        let stamped = song.updatedAt
        #expect(stamped.epochMilliseconds > 0)
        // Settings lost: the row keeps its time, and so does the manifest.
        harness.service.forgetLocalSyncState()
        try await harness.service.backupNow(modelContext: harness.context)
        #expect(song.updatedAt == stamped)
        let manifest = try SyncBlob.decodeManifest(try #require(harness.drive.content(named: SyncBlob.driveFileName)))
        #expect(manifest.projects.first?.updatedAt == stamped)
    }

    @MainActor
    @Test func restoreAppliesNothingWhenTheRecordingsCannotBeCheckedAfterTheNetworkWait() async throws {
        let harness = try await makeHarness()
        harness.drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(
            projects: [SyncSongProject(id: "remote", title: "Remote", lyrics: "", theme: "", updatedAt: Date(timeIntervalSince1970: 5))]
        ).encodedManifest())
        let record = RecordingFiles.quarantineRoot(for: harness.memosRoot).appendingPathComponent("pending-moves.json")
        // During the restore's network work the move record becomes unreadable.
        harness.drive.beforeManifestWrite = {
            try FileManager.default.createDirectory(at: record.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("{".utf8).write(to: record)
        }
        await #expect(throws: (any Error).self) { try await harness.service.restoreNow(modelContext: harness.context) }
        #expect(try harness.context.fetch(FetchDescriptor<SongProject>()).isEmpty)
    }

    @MainActor
    @Test func anArchiveWithOneRecordingIdTwiceIsRefusedWhole() async throws {
        let harness = try await makeHarness()
        let sha = RecordingBackupManifest.sha256Hex(Data([1]))
        let first = SyncRecording(id: "dup", projectId: "song", fileName: "old.m4a", bytes: 1, sha256: sha, uploadedAt: Date(timeIntervalSince1970: 1))
        var second = first
        second.fileName = "new.m4a"
        let manifest = try SyncBlob(projects: [SyncSongProject(id: "song", title: "Song", lyrics: "", theme: "", updatedAt: Date(timeIntervalSince1970: 1))],
                                    recordings: [first, second]).encodedManifest()
        let archive = try BackupArchive.zip([("manifest.json", manifest), ("recordings/song/old.m4a", Data([1])), ("recordings/song/new.m4a", Data([1]))])
        await #expect(throws: BackupError.damagedManifest) { try await harness.service.importArchive(archive, modelContext: harness.context) }
        #expect(try harness.context.fetch(FetchDescriptor<SongProject>()).isEmpty)
        #expect(try harness.context.fetch(FetchDescriptor<Recording>()).isEmpty)
    }

    @MainActor
    @Test func aRecordingDeletedElsewhereLeavesTheListForQuarantine() async throws {
        let harness = try await makeHarness()
        harness.context.insert(SongProject(id: "S", title: "S", updatedAt: Date(timeIntervalSince1970: 100)))
        try harness.context.save()
        try await harness.writeMemo(Data([4, 4]), projectId: "S", fileName: "take.m4a")
        let id = try harness.rowId("take.m4a")
        harness.drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(
            projects: [SyncSongProject(id: "S", title: "S", lyrics: "", theme: "", updatedAt: Date(timeIntervalSince1970: 100))],
            deletions: [SyncDeletion(projectId: "S", recordingId: id, fileName: "take.m4a", deletedAt: Date().epochMilliseconds + 60_000)]
        ).encodedManifest())

        try await harness.service.restoreNow(modelContext: harness.context)

        #expect(try harness.context.fetch(FetchDescriptor<Recording>()).isEmpty)
        #expect(((try? FileManager.default.contentsOfDirectory(atPath: harness.memosRoot.appendingPathComponent("S").path)) ?? []).isEmpty)
        let quarantine = RecordingFiles.quarantineRoot(for: harness.memosRoot).appendingPathComponent("S")
        let kept = try FileManager.default.contentsOfDirectory(at: quarantine, includingPropertiesForKeys: nil)
        #expect(kept.count == 1 && (try? Data(contentsOf: kept[0])) == Data([4, 4]))
    }

    @MainActor
    @Test func anOversizedRecordingCountsAsBackedUpOnlyWhenDriveHoldsItsBytes() async throws {
        let harness = try await makeHarness()
        let audio = Data(count: Int(SyncRecording.maxBytes) + 1)
        try await harness.writeMemo(audio, projectId: "song", fileName: "long.m4a")

        try await harness.service.backupNow(modelContext: harness.context)
        #expect(harness.service.lastReport?.oversizedRecordings == 1)

        harness.drive.seed(name: "rec_elsewhere", content: Data(), appProperties: ["sha256": RecordingBackupManifest.sha256Hex(audio), "bytes": String(audio.count)])
        try await harness.service.backupNow(modelContext: harness.context)
        #expect(harness.service.lastReport?.oversizedRecordings == 0)
    }

    @MainActor
    @Test func anOldRecordingWhoseAudioCannotBeOpenedStillTakesPartInResolution() async throws {
        // Song 40 here, old backup: song tombstone 20 and recording R at 10 whose
        // encrypted audio is missing; R is 30 here. The old copy wins the gather
        // and the tombstone removes R.
        let harness = try await makeHarness()
        harness.secrets.setString(passphrase, for: "drive-sync-passphrase")
        harness.context.insert(SongProject(id: "T", title: "T", updatedAt: Date(timeIntervalSince1970: 40)))
        try harness.context.save()
        let audio = Data([7, 7, 7])
        let sha = RecordingBackupManifest.sha256Hex(audio)
        let id = RecordingBackupManifest.legacyRecordingId(projectId: "T", fileName: "take.m4a", sha256: sha)
        try harness.service.library.commitRestored(audio, entry: SyncRecording(id: id, projectId: "T", fileName: "take.m4a", bytes: 3, sha256: sha, uploadedAt: Date(timeIntervalSince1970: 30)), origin: .restored, context: harness.context)
        let entry = SyncRecordingManifestEntry(projectId: "T", fileName: "take.m4a", driveName: RecordingBackupManifest.legacyDriveName(projectId: "T", fileName: "take.m4a"),
                                               sizeBytes: 3, modifiedAt: Date(timeIntervalSince1970: 10), sha256: sha)
        let legacy = LegacySyncBlob(recordings: [entry], deletions: [SyncDeletion(projectId: "T", deletedAt: 20_000)], savedAt: Date(timeIntervalSince1970: 50), savedByClientId: "old")
        harness.drive.seed(name: LegacySyncBlob.driveFileName, content: try SyncRepairContractChecks.rawEnvelope(SyncJSON.encoder.encode(legacy), magic: "RAI3"))

        try await harness.service.backupNow(modelContext: harness.context)

        let manifest = try SyncBlob.decodeManifest(try #require(harness.drive.content(named: SyncBlob.driveFileName)))
        #expect(manifest.projects.map(\.id) == ["T"])
        #expect(manifest.recordings.isEmpty)
        #expect(manifest.deletions.contains { $0.recordingId == id })
        #expect(harness.service.lastReport?.migratedLegacyBackup != true)
    }

    @MainActor
    @Test func anOversizedTrashRecordingCountsUntilDriveHoldsItsBytes() async throws {
        let harness = try await makeHarness()
        let audio = Data(count: Int(SyncRecording.maxBytes) + 1)
        let trash = harness.service.library.trashRoot.appendingPathComponent("song/1000__long.m4a")
        try FileManager.default.createDirectory(at: trash.deletingLastPathComponent(), withIntermediateDirectories: true)
        try audio.write(to: trash)

        try await harness.service.backupNow(modelContext: harness.context)
        #expect(harness.service.lastReport?.oversizedRecordings == 1)

        harness.drive.seed(name: "rec_elsewhere", content: Data(), appProperties: ["sha256": RecordingBackupManifest.sha256Hex(audio), "bytes": String(audio.count)])
        try await harness.service.backupNow(modelContext: harness.context)
        #expect(harness.service.lastReport?.oversizedRecordings == 0)
    }

    @MainActor
    @Test func entriesWithoutATimeGetOneOnceAndRepeatedBackupsKeepTheirNames() async throws {
        let harness = try await makeHarness()
        let audio = Data([6, 6])
        let zero = SyncRecording(id: "z", projectId: "song", fileName: "take.m4a", bytes: 2, sha256: RecordingBackupManifest.sha256Hex(audio), uploadedAt: Date(timeIntervalSince1970: 0))
        let older = SyncRecording(id: "o", projectId: "song", fileName: "take.m4a", bytes: 2, sha256: RecordingBackupManifest.sha256Hex(audio), uploadedAt: Date(timeIntervalSince1970: 5))
        // One more without a time and no deletion: it stays, repaired, through every backup (T6.66).
        let alive = SyncRecording(id: "k", projectId: "song", fileName: "take.m4a", bytes: 2, sha256: RecordingBackupManifest.sha256Hex(audio), uploadedAt: Date(timeIntervalSince1970: 0))
        harness.drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(
            projects: [SyncSongProject(id: "song", title: "Song", lyrics: "", theme: "", updatedAt: Date(timeIntervalSince1970: 0))],
            recordings: [zero, older, alive],
            // A38: a recorded tombstone beats a time that was missing, however late the repair.
            deletions: [SyncDeletion(projectId: "song", recordingId: "z", fileName: "take.m4a", deletedAt: 1_000)]
        ).encodedManifest())
        harness.drive.seedRecording(zero, content: audio)
        harness.drive.seedRecording(older, content: audio)
        harness.drive.seedRecording(alive, content: audio)

        var manifests: [SyncBlob] = []
        for _ in 0..<3 {
            try await harness.service.backupNow(modelContext: harness.context)
            manifests.append(try SyncBlob.decodeManifest(try #require(harness.drive.content(named: SyncBlob.driveFileName))))
        }
        let first = try #require(manifests.first)
        #expect(first.projects.first.map { $0.updatedAt.epochMilliseconds > 0 && $0.precedenceRepaired } == true)
        #expect(Set(first.recordings.map(\.id)) == ["o", "k"])
        #expect(first.recordings.first { $0.id == "o" }?.precedenceRepaired == false)
        let repaired = try #require(first.recordings.first { $0.id == "k" })
        #expect(repaired.precedenceRepaired && repaired.uploadedAt.epochMilliseconds > 0)

        #expect(first.deletions.contains { $0.recordingId == "z" })
        for manifest in manifests.dropFirst() {
            #expect(manifest.recordings == first.recordings)
            #expect(manifest.projects == first.projects)
        }
    }

    @MainActor
    @Test func restoredRecordingsAreWrittenToTheirIdsWithTheManifestsNames() async throws {
        let harness = try await makeHarness()
        harness.context.insert(SongProject(id: "song", title: "Song", updatedAt: Date(timeIntervalSince1970: 1)))
        try harness.context.save()
        let first = Data([1, 1]), second = Data([2, 2])
        let a = SyncRecording(id: UUID().uuidString.lowercased(), projectId: "song", fileName: "take.m4a", bytes: 2, sha256: RecordingBackupManifest.sha256Hex(first), uploadedAt: Date(timeIntervalSince1970: 10))
        let b = SyncRecording(id: UUID().uuidString.lowercased(), projectId: "song", fileName: "take.m4a", bytes: 2, sha256: RecordingBackupManifest.sha256Hex(second), uploadedAt: Date(timeIntervalSince1970: 20))
        let manifest = SyncBlob(projects: [SyncSongProject(id: "song", title: "Song", lyrics: "", theme: "", updatedAt: Date(timeIntervalSince1970: 1))], recordings: [a, b])
        harness.drive.seed(name: SyncBlob.driveFileName, content: try manifest.encodedManifest())
        harness.drive.seedRecording(a, content: first)
        harness.drive.seedRecording(b, content: second)

        try await harness.service.restoreNow(modelContext: harness.context)

        #expect(try Data(contentsOf: harness.file(a.id, "song")) == first)
        #expect(try Data(contentsOf: harness.file(b.id, "song")) == second)
        #expect(try harness.context.fetch(FetchDescriptor<Recording>()).allSatisfy { $0.displayName == "take.m4a" })
        // A backup writes them back as they were.
        try await harness.service.backupNow(modelContext: harness.context)
        let written = try SyncBlob.decodeManifest(try #require(harness.drive.content(named: SyncBlob.driveFileName)))
        #expect(written.recordings.sorted { $0.id < $1.id } == manifest.recordings.sorted { $0.id < $1.id })
    }

    @MainActor
    @Test func alternatingBackupsFromTwoDevicesConvergeOnNames() async throws {
        let drive = FakeDriveClient()
        let deviceA = try await makeHarness(oauthProvider: FakeOAuthProvider(), drive: drive)
        let deviceB = try await makeHarness(oauthProvider: FakeOAuthProvider(), drive: drive)
        func entry(_ id: String, _ name: String, _ seconds: TimeInterval, _ byte: UInt8) -> (SyncRecording, Data) {
            let audio = Data([byte, byte])
            return (SyncRecording(id: id, projectId: "song", fileName: name, bytes: 2, sha256: RecordingBackupManifest.sha256Hex(audio), uploadedAt: Date(timeIntervalSince1970: seconds)), audio)
        }
        for harness in [deviceA, deviceB] {
            harness.context.insert(SongProject(id: "song", title: "Song", updatedAt: Date(timeIntervalSince1970: 1)))
            try harness.context.save()
        }
        // A, after a restore: a = take, b = take 2. B, offline: b = take, c = take 2.
        for (recording, audio) in [entry("a", "take.m4a", 10, 1), entry("b", "take 2.m4a", 20, 2)] {
            try deviceA.service.library.commitRestored(audio, entry: recording, origin: .restored, context: deviceA.context)
        }
        for (recording, audio) in [entry("b", "take.m4a", 20, 2), entry("c", "take.m4a", 30, 3)] {
            try deviceB.service.library.commitRestored(audio, entry: recording, origin: .restored, context: deviceB.context)
        }
        try await deviceA.service.library.reconcile(context: deviceA.context)
        try await deviceB.service.library.reconcile(context: deviceB.context)

        var names: [[String: String]] = []
        for harness in [deviceA, deviceB, deviceA, deviceB] {
            try await harness.service.backupNow(modelContext: harness.context)
            let manifest = try SyncBlob.decodeManifest(try #require(drive.content(named: SyncBlob.driveFileName)))
            names.append(Dictionary(uniqueKeysWithValues: manifest.recordings.map { ($0.id, $0.fileName) }))
        }
        // B never renamed b, so Drive's name for it stands; c is new from B.
        #expect(names[1] == ["a": "take.m4a", "b": "take 2.m4a", "c": "take.m4a"])
        #expect(names[2] == names[1] && names[3] == names[1])
    }

    @MainActor
    @Test func cleanupKeepsAudioAnotherDeviceUploadedBeforeItsManifest() async throws {
        let harness = try await makeHarness()
        let old = Data([1]), new = Data([2])
        let covered = SyncRecording(id: UUID().uuidString.lowercased(), projectId: "S", fileName: "old.m4a", bytes: 1, sha256: RecordingBackupManifest.sha256Hex(old), uploadedAt: Date(timeIntervalSince1970: 1_000))
        let pending = SyncRecording(id: UUID().uuidString.lowercased(), projectId: "S", fileName: "new.m4a", bytes: 1, sha256: RecordingBackupManifest.sha256Hex(new), uploadedAt: Date(timeIntervalSince1970: 9_000))
        // The song was deleted at 5 000 s; its older take is listed and covered.
        harness.drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(recordings: [covered], deletions: [SyncDeletion(projectId: "S", deletedAt: 5_000_000)]).encodedManifest())
        harness.drive.seedRecording(covered, content: old)
        // Another device uploaded a newer take and has not written its manifest yet.
        harness.drive.seedRecording(pending, content: new)

        try await harness.service.backupNow(modelContext: harness.context)

        #expect(harness.drive.content(named: covered.driveName) == nil)
        #expect(harness.drive.content(named: pending.driveName) == new, "audio with no gathered time is never judged")

        // The other device finishes: its manifest lists the take, and a restore brings it here.
        let current = try SyncBlob.decodeManifest(try #require(harness.drive.content(named: SyncBlob.driveFileName)))
        let finished = try SyncMerger.merge(local: current, remote: SyncBlob(projects: [SyncSongProject(id: "S", title: "S", lyrics: "", theme: "", updatedAt: Date(timeIntervalSince1970: 9_000))], recordings: [pending]))
        harness.drive.seed(name: SyncBlob.driveFileName, content: try finished.encodedManifest())
        try await harness.service.restoreNow(modelContext: harness.context)
        #expect(try Data(contentsOf: harness.file(pending.id, "S")) == new)
    }

    @MainActor
    @Test func cleanupDeletesOnlyTheObjectWhoseContentTheDeletionCovers() async throws {
        let harness = try await makeHarness()
        let audio = Data([1, 1])
        let entry = SyncRecording(id: UUID().uuidString.lowercased(), projectId: "S", fileName: "take.m4a", bytes: 2,
                                  sha256: RecordingBackupManifest.sha256Hex(audio), uploadedAt: Date(timeIntervalSince1970: 1_000))
        harness.drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(recordings: [entry], deletions: [SyncDeletion(projectId: "S", deletedAt: 5_000_000)]).encodedManifest())
        harness.drive.seedRecording(entry, content: audio)
        // Another object under the same id with other bytes (A40: never this recording).
        var other = entry
        other.sha256 = RecordingBackupManifest.sha256Hex(Data([9, 9, 9]))
        other.bytes = 3
        harness.drive.seedDuplicateRecording(other, content: Data([9, 9, 9]), id: "~other")

        try await harness.service.backupNow(modelContext: harness.context)

        #expect(harness.drive.objects(named: entry.driveName) == 1)
        #expect(harness.drive.content(named: entry.driveName) == nil, "the covered object is gone")
        #expect(harness.service.lastReport?.conflictingDriveObjects == [entry.driveName])
    }

    @MainActor
    @Test func anUploadNeverChangesAnExistingObject() async throws {
        let harness = try await makeHarness()
        harness.context.insert(SongProject(id: "song", title: "Song", updatedAt: Date(timeIntervalSince1970: 1)))
        try harness.context.save()
        try await harness.writeMemo(Data([4, 4]), projectId: "song", fileName: "take.m4a")
        let id = try harness.rowId("take.m4a")
        // Drive already holds other bytes under this id's name.
        harness.drive.seed(name: RecordingBackupManifest.driveName(recordingId: id), content: Data([8]),
                           appProperties: ["id": id, "projectId": "song", "fileName": "take.m4a", "sha256": RecordingBackupManifest.sha256Hex(Data([8])), "bytes": "1"])

        try await harness.service.backupNow(modelContext: harness.context)

        // Not uploaded beside it either: reported, as on Android.
        #expect(harness.drive.contents(named: RecordingBackupManifest.driveName(recordingId: id)) == [Data([8])])
        #expect(harness.service.lastReport?.notUploadedConflicts == ["take.m4a"])
    }

    @MainActor
    @Test func fixtureDisplayNamesRoundTripThroughARealArchive() async throws {
        final class Token {}
        let url = try #require(Bundle(for: Token.self).url(forResource: "archive-names-v1", withExtension: "json"))
        let root = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let cases = try #require(root["cases"] as? [[String: Any]])
        let source = try await makeHarness()
        var expected: [String: (path: String, name: String, audio: Data)] = [:]
        for (index, item) in cases.enumerated() {
            let id = try #require(item["id"] as? String), projectId = try #require(item["projectId"] as? String)
            let name = try #require(item["displayName"] as? String)
            let audio = Data([UInt8(index + 1), 7])
            if try source.context.fetch(FetchDescriptor<SongProject>()).first(where: { $0.id == projectId }) == nil {
                source.context.insert(SongProject(id: projectId, title: projectId, updatedAt: Date(timeIntervalSince1970: 1)))
            }
            let entry = SyncRecording(id: id, projectId: projectId, fileName: name, bytes: 2, sha256: RecordingBackupManifest.sha256Hex(audio),
                                      uploadedAt: Date(millisecondsSince1970: try #require((item["precedenceTime"] as? NSNumber)?.int64Value)))
            try source.service.library.commitRestored(audio, entry: entry, origin: .restored, context: source.context)
            expected[id] = (try #require(item["archivePath"] as? String), name, audio)
        }
        try source.context.save()
        let archive = try source.service.exportArchive(modelContext: source.context, now: Date())
        let files = try BackupArchive.unzip(archive.data)
        for (_, value) in expected { #expect(files[value.path] == value.audio, "\(value.path)") }

        let target = try await makeHarness()
        try await target.service.importArchive(archive.data, modelContext: target.context)
        let rows = Dictionary(uniqueKeysWithValues: try target.context.fetch(FetchDescriptor<Recording>()).map { ($0.id, $0) })
        for (id, value) in expected { #expect(rows[id]?.displayName == value.name && rows[id]?.audio == value.audio) }
        #expect(target.service.lastReport?.damagedRecordings.isEmpty == true)
    }

    @MainActor
    @Test func backupAndExportWriteNothingToTheRecordingFolders() async throws {
        let harness = try await makeHarness()
        harness.context.insert(SongProject(id: "song", title: "Song", updatedAt: Date(timeIntervalSince1970: 1)))
        try harness.context.save()
        try await harness.writeMemo(Data([1]), projectId: "song", fileName: "kept.m4a")
        try await harness.writeMemo(Data([2]), projectId: "song", fileName: "binned.m4a")
        _ = try harness.service.library.trashRecording(at: harness.file(try harness.rowId("binned.m4a"), "song"), trashedAt: Date())
        // A file not taken in yet and a staged leftover.
        try harness.writeFile(Data([3]), projectId: "song", fileName: "new.m4a")
        let staging = RecordingFiles.stagingRoot(for: harness.memosRoot)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        try Data([5]).write(to: staging.appendingPathComponent("left.partial"))
        func snapshot() throws -> [String: String] {
            let scratch = harness.memosRoot.deletingLastPathComponent()
            var state: [String: String] = [:]
            let walker = try #require(FileManager.default.enumerator(at: scratch, includingPropertiesForKeys: nil))
            // The store's own files change on every save; only recording files count.
            for case let url as URL in walker where !url.lastPathComponent.hasPrefix("library.store") && !url.path.contains("library_SUPPORT") {
                let facts = try RecordingFiles.facts(url)
                let isFile = (try url.resourceValues(forKeys: [.isRegularFileKey])).isRegularFile == true
                state[url.path] = "\(facts.size)/\(facts.modified.timeIntervalSince1970)/\(facts.inode)/" + (isFile ? try RecordingFiles.sha256(of: url) : "dir")
            }
            return state
        }
        let before = try snapshot()
        try await harness.service.backupNow(modelContext: harness.context)
        _ = try harness.service.exportArchive(modelContext: harness.context, now: Date())
        #expect(try snapshot() == before)
    }

    @MainActor
    @Test func aRecordingHeldHereWithOtherAudioThanTheBackupIsReportedAndBothAreKept() async throws {
        let harness = try await makeHarness()
        harness.context.insert(SongProject(id: "song", title: "Song", updatedAt: Date(timeIntervalSince1970: 1)))
        let mine = Data([1, 1]), theirs = Data([2, 2])
        let id = UUID().uuidString.lowercased()
        let local = SyncRecording(id: id, projectId: "song", fileName: "take.m4a", bytes: 2, sha256: RecordingBackupManifest.sha256Hex(mine), uploadedAt: Date(timeIntervalSince1970: 10))
        try harness.service.library.commitRestored(mine, entry: local, origin: .restored, context: harness.context)
        var remote = local
        remote.sha256 = RecordingBackupManifest.sha256Hex(theirs)
        harness.drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(
            projects: [SyncSongProject(id: "song", title: "Song", lyrics: "", theme: "", updatedAt: Date(timeIntervalSince1970: 1))], recordings: [remote]
        ).encodedManifest())
        harness.drive.seedRecording(remote, content: theirs)

        try await harness.service.backupNow(modelContext: harness.context)
        #expect(harness.service.lastReport?.localDigestConflicts == ["take.m4a"])
        try await harness.service.restoreNow(modelContext: harness.context)
        #expect(harness.service.lastReport?.localDigestConflicts == ["take.m4a"])

        #expect(try Data(contentsOf: harness.file(id, "song")) == mine)
        #expect(harness.drive.contents(named: remote.driveName) == [theirs])
    }

    @MainActor
    @Test func cleanupKeepsAnUnlistedUploadOfATombstonedId() async throws {
        let harness = try await makeHarness()
        let audio = Data([3])
        let id = UUID().uuidString.lowercased()
        let upload = SyncRecording(id: id, projectId: "S", fileName: "take.m4a", bytes: 1, sha256: RecordingBackupManifest.sha256Hex(audio), uploadedAt: Date(timeIntervalSince1970: 9_000))
        // Drive has a tombstone for this very id, and an upload of it whose manifest
        // another device has not written yet: its time is unknown here.
        harness.drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(
            deletions: [SyncDeletion(projectId: "S", recordingId: id, fileName: "take.m4a", deletedAt: 5_000_000)]
        ).encodedManifest())
        harness.drive.seedRecording(upload, content: audio)

        try await harness.service.backupNow(modelContext: harness.context)
        try await harness.service.backupNow(modelContext: harness.context)

        #expect(harness.drive.content(named: upload.driveName) == audio)
    }

    @MainActor
    @Test func exportNamesTheRecordingsItLeavesOut() async throws {
        let harness = try await makeHarness()
        harness.context.insert(SongProject(id: "song", title: "Song", updatedAt: Date(timeIntervalSince1970: 1)))
        try harness.context.save()
        try await harness.writeMemo(Data([1]), projectId: "song", fileName: "kept.m4a")
        // A file whose id's name holds other bytes: neither is taken in.
        let id = RecordingBackupManifest.legacyRecordingId(projectId: "song", fileName: "blocked.m4a", sha256: RecordingBackupManifest.sha256Hex(Data([2])))
        try harness.writeFile(Data([2]), projectId: "song", fileName: "blocked.m4a")
        try harness.writeFile(Data([9]), projectId: "song", fileName: "\(id).m4a")
        try await harness.service.library.reconcile(context: harness.context)

        let archive = try harness.service.exportArchive(modelContext: harness.context, now: Date())
        #expect(try BackupArchive.unzip(archive.data).keys.filter { $0.hasPrefix("recordings/") } == ["recordings/song/kept.m4a"])
        #expect(Set(harness.service.lastReport?.leftOutRecordings ?? []) == ["blocked.m4a (not in the library yet)", "\(id).m4a (not in the library yet)"])
    }

    @MainActor
    @Test func exportNamesEveryKindOfRecordingItDoesNotHold() async throws {
        let harness = try await makeHarness()
        harness.context.insert(SongProject(id: "song", title: "Song", updatedAt: Date(timeIntervalSince1970: 1)))
        try harness.context.save()
        try await harness.writeMemo(Data([1]), projectId: "song", fileName: "kept.m4a")
        try await harness.writeMemo(Data([2]), projectId: "song", fileName: "binned.m4a")
        _ = try harness.service.library.trashRecording(at: harness.file(try harness.rowId("binned.m4a"), "song"), trashedAt: Date())
        try await harness.writeMemo(Data(repeating: 5, count: Int(SyncRecording.maxBytes) + 1), projectId: "song", fileName: "long.m4a")
        let quarantine = RecordingFiles.quarantineRoot(for: harness.memosRoot).appendingPathComponent("song", isDirectory: true)
        try FileManager.default.createDirectory(at: quarantine, withIntermediateDirectories: true)
        try Data([7]).write(to: quarantine.appendingPathComponent("gone.m4a"))

        _ = try harness.service.exportArchive(modelContext: harness.context, now: Date())

        let report = try #require(harness.service.lastReport)
        #expect(Set(report.leftOutRecordings) == ["binned.m4a (recordings Trash)", "long.m4a (over 16 MB)"])
        #expect(report.quarantinedNotExported == 1)
    }

    @MainActor
    @Test func aRecordingWithoutATimeOnDriveIsRepairedNotRefused() async throws {
        let harness = try await makeHarness()
        let audio = Data([2, 2])
        let entry = SyncRecording(id: UUID().uuidString.lowercased(), projectId: "song", fileName: "take.m4a", bytes: 2, sha256: RecordingBackupManifest.sha256Hex(audio),
                                  uploadedAt: Date(timeIntervalSince1970: 5))
        var fields = try #require(try JSONSerialization.jsonObject(with: try SyncBlob(
            projects: [SyncSongProject(id: "song", title: "Song", lyrics: "", theme: "", updatedAt: Date(timeIntervalSince1970: 1))], recordings: [entry]
        ).encodedManifest()) as? [String: Any])
        fields.removeValue(forKey: "manifestSha256")
        var recordings = try #require(fields["recordings"] as? [[String: Any]])
        recordings[0].removeValue(forKey: "uploadedAt")
        fields["recordings"] = recordings
        fields["manifestSha256"] = CanonicalJSON.sha256Hex(try JSONValue(any: fields))
        harness.drive.seed(name: SyncBlob.driveFileName, content: try JSONSerialization.data(withJSONObject: fields))
        harness.drive.seedRecording(entry, content: audio)

        try await harness.service.restoreNow(modelContext: harness.context)

        let row = try #require(harness.context.fetch(FetchDescriptor<Recording>()).first)
        #expect(row.precedenceRepaired && row.precedenceTime.epochMilliseconds > 0)
        let written = try #require(harness.drive.content(named: SyncBlob.driveFileName))
        #expect(try SyncBlob.decodeManifest(written).recordings.first?.precedenceRepaired == true)
    }

    @MainActor
    @Test func duplicateRawObjectsGiveTheVerifiedCopyAndAreAllCleanedUp() async throws {
        for damagedFirst in [true, false] {
            let harness = try await makeHarness()
            let audio = Data([6, 6])
            let entry = SyncRecording(id: UUID().uuidString.lowercased(), projectId: "song", fileName: "take.m4a", bytes: 2, sha256: RecordingBackupManifest.sha256Hex(audio), uploadedAt: Date(timeIntervalSince1970: 100))
            harness.drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(
                projects: [SyncSongProject(id: "song", title: "Song", lyrics: "", theme: "", updatedAt: Date(timeIntervalSince1970: 1))],
                recordings: [entry]
            ).encodedManifest())
            // Two objects under one name, both claiming the hash; one holds other bytes.
            harness.drive.seedRecording(entry, content: damagedFirst ? audio : Data([9, 9]))
            harness.drive.seedDuplicateRecording(entry, content: damagedFirst ? Data([9, 9]) : audio, id: damagedFirst ? "!first" : "~last")
            #expect(harness.drive.objects(named: entry.driveName) == 2)

            try await harness.service.restoreNow(modelContext: harness.context)
            #expect(try harness.context.fetch(FetchDescriptor<Recording>()).map(\.audio) == [audio])
            #expect(harness.service.lastReport?.damagedRecordings.isEmpty == true)

            // Deleted later: every object under its name goes.
            harness.context.insert(SyncRecordingDeletion(projectId: "song", recordingId: entry.id, fileName: "take.m4a", deletedAt: 4_000_000_000_000))
            try harness.context.save()
            try await harness.service.backupNow(modelContext: harness.context)
            #expect(harness.drive.objects(named: entry.driveName) == 0)
        }
    }

    @MainActor
    @Test func twoReplicasRepairingOneSongSettleOnTheEarlierTimeAndTheDeletionBetweenWins() async throws {
        let drive = FakeDriveClient()
        let deviceA = try await makeHarness(oauthProvider: FakeOAuthProvider(), drive: drive)
        let deviceB = try await makeHarness(oauthProvider: FakeOAuthProvider(), drive: drive)
        // The same zero-time song from iCloud, first seen at tA = 1 000 s and tB = 3 000 s.
        for (harness, seconds) in [(deviceA, 1_000.0), (deviceB, 3_000.0)] {
            let song = SongProject(id: "song", title: "Song", updatedAt: Date(timeIntervalSince1970: seconds))
            song.precedenceRepaired = true
            harness.context.insert(song)
            try harness.context.save()
        }
        for harness in [deviceB, deviceA, deviceB] { try await harness.service.backupNow(modelContext: harness.context) }
        let manifest = try SyncBlob.decodeManifest(try #require(drive.content(named: SyncBlob.driveFileName)))
        #expect(manifest.projects.map(\.updatedAt) == [Date(timeIntervalSince1970: 1_000)] && manifest.projects.first?.precedenceRepaired == true)
        try await deviceB.service.restoreNow(modelContext: deviceB.context)
        #expect(try deviceB.context.fetch(FetchDescriptor<SongProject>()).map(\.updatedAt) == [Date(timeIntervalSince1970: 1_000)])

        // A deletion at 2 000 s, between the two: it wins on both.
        drive.seed(name: SyncBlob.driveFileName, content: try SyncMerger.merge(local: manifest, remote: SyncBlob(deletions: [SyncDeletion(projectId: "song", deletedAt: 2_000_000)])).encodedManifest())
        for harness in [deviceA, deviceB] {
            try await harness.service.restoreNow(modelContext: harness.context)
            #expect(try harness.context.fetch(FetchDescriptor<SongProject>()).isEmpty)
        }
        #expect(try SyncBlob.decodeManifest(try #require(drive.content(named: SyncBlob.driveFileName))).projects.isEmpty)
        // A41: removed against a repaired time, so each device kept a copy first.
        for harness in [deviceA, deviceB] { #expect(try SongRecoveryStore.all(memosRoot: harness.memosRoot).map(\.id) == ["song"]) }

        // A genuine edit beats a repair and clears the mark.
        let edited = SyncSongProject(id: "edited", title: "E", lyrics: "new", theme: "", updatedAt: Date(timeIntervalSince1970: 500))
        let repaired = SyncSongProject(id: "edited", title: "E", lyrics: "", theme: "", updatedAt: Date(timeIntervalSince1970: 400), precedenceRepaired: true)
        let merged = try SyncMerger.merge(local: SyncBlob(projects: [repaired]), remote: SyncBlob(projects: [edited]))
        #expect(merged.projects == [edited])
    }

    /// T6.73: both replicas start with no time at all; each repairs it on its own
    /// rows when first seen, and the earlier repair is the one both settle on.
    @MainActor
    @Test func twoReplicasWithNoTimeRepairItThemselvesAndSettleOnTheEarlierOne() async throws {
        let drive = FakeDriveClient()
        let deviceA = try await makeHarness(oauthProvider: FakeOAuthProvider(), drive: drive)
        let deviceB = try await makeHarness(oauthProvider: FakeOAuthProvider(), drive: drive)
        for harness in [deviceA, deviceB] {
            harness.context.insert(SongProject(id: "song", title: "Song", updatedAt: Date(timeIntervalSince1970: 0)))
            try harness.context.save()
        }
        try await deviceA.service.backupNow(modelContext: deviceA.context)
        try await Task.sleep(for: .milliseconds(20))
        try await deviceB.service.backupNow(modelContext: deviceB.context)

        let timeA = try #require(deviceA.context.fetch(FetchDescriptor<SongProject>()).first)
        let timeB = try #require(deviceB.context.fetch(FetchDescriptor<SongProject>()).first)
        #expect(timeA.precedenceRepaired && timeB.precedenceRepaired)
        #expect(timeA.updatedAt.epochMilliseconds > 0 && timeA.updatedAt < timeB.updatedAt, "each repaired and saved on its own rows")
        let manifest = try SyncBlob.decodeManifest(try #require(drive.content(named: SyncBlob.driveFileName)))
        #expect(manifest.projects.map(\.updatedAt) == [timeA.updatedAt] && manifest.projects.first?.precedenceRepaired == true)
        try await deviceB.service.restoreNow(modelContext: deviceB.context)
        #expect(try deviceB.context.fetch(FetchDescriptor<SongProject>()).map(\.updatedAt) == [timeA.updatedAt])
    }

    /// A reinstalled device (empty library, new client id) running the automatic
    /// backup against the same Drive keeps every song and recording there.
    @MainActor
    @Test(arguments: [false, true])
    func anAutomaticBackupFromAFreshDeviceKeepsEverySongAndRecordingOnDrive(freshDeviceHasASong: Bool) async throws {
        let drive = FakeDriveClient()
        let deviceA = try await makeHarness(oauthProvider: FakeOAuthProvider(), drive: drive)
        for song in ["song-1", "song-2"] {
            deviceA.context.insert(SongProject(id: song, title: song, lyrics: "lyrics of \(song)"))
            try deviceA.context.save()
            try await deviceA.writeMemo(Data("audio of \(song)".utf8), projectId: song, fileName: "take.m4a")
        }
        try await deviceA.service.backupNow(modelContext: deviceA.context)
        let backedUp = try SyncBlob.decodeManifest(try #require(drive.content(named: SyncBlob.driveFileName)))
        #expect(backedUp.projects.count == 2 && backedUp.recordings.count == 2)

        let deviceB = try await makeHarness(oauthProvider: FakeOAuthProvider(), drive: drive)
        if freshDeviceHasASong {
            deviceB.context.insert(SongProject(id: "song-b", title: "New on B"))
            try deviceB.context.save()
        }
        await deviceB.service.backupInBackgroundIfPossible(modelContext: deviceB.context)
        #expect(deviceB.service.backgroundBackupFailureDescription == nil)

        let after = try SyncBlob.decodeManifest(try #require(drive.content(named: SyncBlob.driveFileName)))
        #expect(Set(after.projects.map(\.id)) == Set(["song-1", "song-2"] + (freshDeviceHasASong ? ["song-b"] : [])))
        #expect(Set(after.recordings.map(\.id)) == Set(backedUp.recordings.map(\.id)))
        for recording in backedUp.recordings {
            #expect(drive.objects(named: recording.driveName) == 1, "raw audio of \(recording.fileName) stays on Drive")
        }
        // A backup only reads this device: nothing came down to B.
        #expect(try deviceB.context.fetch(FetchDescriptor<SongProject>()).map(\.id) == (freshDeviceHasASong ? ["song-b"] : []))
        #expect(try deviceB.context.fetchCount(FetchDescriptor<Recording>()) == 0)
    }

    /// Fixed vectors from Java's `UUID.nameUUIDFromBytes`, as Android derives recovered
    /// ids: a revision recovered on either platform gives the same ids.
    @Test func recoveredIdsAreTheOnesAndroidDerives() {
        #expect(BackupService.recoveredId(fileId: "f1", revisionId: "r1", "song-1") == "3ec9dc72-4f40-37c0-a588-f62dc27d13de")
        #expect(BackupService.recoveredId(fileId: "f1", revisionId: "r1", "take-1") == "257d2f2c-c451-3918-9337-c9393c8691db")
    }

    /// An earlier backup with songs and takes, then a current manifest written over it.
    @MainActor
    private static func seedRevisions(_ drive: FakeDriveClient, earlier: SyncBlob, current: SyncBlob, audio: [String: Data]) async throws -> DriveAppDataFile {
        let manifest = try await drive.uploadNewFile(named: SyncBlob.driveFileName, mimeType: SyncBlob.driveMimeType, content: try earlier.encodedManifest(), appProperties: nil, accessToken: "")
        _ = try await drive.updateFile(id: manifest.id, mimeType: SyncBlob.driveMimeType, content: try current.encodedManifest(), appProperties: nil, accessToken: "")
        for entry in earlier.recordings + current.recordings { if let bytes = audio[entry.id] { drive.seedRecording(entry, content: bytes) } }
        return manifest
    }

    private static func take(_ id: String, of projectId: String, _ audio: Data) -> SyncRecording {
        SyncRecording(id: id, projectId: projectId, fileName: "\(id).m4a", bytes: Int64(audio.count), sha256: RecordingBackupManifest.sha256Hex(audio),
                      uploadedAt: Date(timeIntervalSince1970: 1_700_000_000))
    }

    private static func song(_ id: String, _ lyrics: String? = nil) -> SyncSongProject {
        SyncSongProject(id: id, title: id, lyrics: lyrics ?? "\(id) words", theme: "", updatedAt: Date(timeIntervalSince1970: 1_700_000_000))
    }

    /// A wiped device's backup (confirmed by hand, so past the gate) and then a
    /// writer that drops every song, as the Android incident left Drive: the songs
    /// survive in the manifest's kept Drive revisions and come back from there as
    /// new songs. Listing changes nothing; recovery's one change on Drive is the pin.
    @MainActor
    @Test(arguments: [false, true])
    func anEarlierBackupRevisionBringsSongsAndRecordingsBack(aRecordingIsGoneFromDrive: Bool) async throws {
        let drive = FakeDriveClient()
        let deviceA = try await makeHarness(oauthProvider: FakeOAuthProvider(), drive: drive)
        for song in ["song-1", "song-2"] {
            deviceA.context.insert(SongProject(id: song, title: song, lyrics: "lyrics of \(song)"))
            try deviceA.context.save()
            try await deviceA.writeMemo(Data("audio of \(song)".utf8), projectId: song, fileName: "take.m4a")
        }
        try await deviceA.service.backupNow(modelContext: deviceA.context)
        let recordings = try SyncBlob.decodeManifest(try #require(drive.content(named: SyncBlob.driveFileName))).recordings

        let deviceB = try await makeHarness(oauthProvider: FakeOAuthProvider(), drive: drive)
        try await deviceB.service.backupNow(modelContext: deviceB.context)
        let manifest = try #require(try await drive.findFile(named: SyncBlob.driveFileName, accessToken: ""))
        _ = try await drive.updateFile(id: manifest.id, mimeType: SyncBlob.driveMimeType, content: try SyncBlob().encodedManifest(), appProperties: nil, accessToken: "")
        if aRecordingIsGoneFromDrive { drive.remove(named: try #require(recordings.first { $0.projectId == "song-2" }).driveName) }

        let driveBefore = (drive.content(named: SyncBlob.driveFileName), drive.uploadCount, drive.deleteCount)
        let revisions = try await deviceB.service.probeRevisions()
        #expect(revisions.count == 3 && revisions.allSatisfy { $0.fileId == manifest.id && !$0.keptForever && ($0.bytes ?? 0) > 0 })
        #expect(revisions.map(\.modifiedAt) == revisions.map(\.modifiedAt).sorted { ($0 ?? .distantPast) > ($1 ?? .distantPast) }, "newest first")
        #expect(drive.pinCount == 0, "listing changes nothing")
        try await deviceB.service.recoverRevision(try #require(revisions.last), modelContext: deviceB.context)
        #expect(drive.content(named: SyncBlob.driveFileName) == driveBefore.0)
        #expect(drive.uploadCount == driveBefore.1 && drive.deleteCount == driveBefore.2 && drive.pinCount == 1, "the one change on Drive is the pin")
        #expect(try await deviceB.service.probeRevisions().last?.keptForever == true)

        let songs = try deviceB.context.fetch(FetchDescriptor<SongProject>())
        #expect(songs.count == 2 && Set(songs.map(\.id)).isDisjoint(with: ["song-1", "song-2"]), "new songs, new ids")
        #expect(Set(songs.map(\.lyrics)) == ["lyrics of song-1", "lyrics of song-2"])
        let restored = try deviceB.context.fetch(FetchDescriptor<Recording>())
        #expect(restored.count == (aRecordingIsGoneFromDrive ? 1 : 2) && Set(restored.map(\.id)).isDisjoint(with: recordings.map(\.id)))
        #expect(Set(restored.map(\.projectId)).isSubset(of: Set(songs.map(\.id))))
        let report = try #require(deviceB.service.lastReport)
        #expect(report.recoveredSongs == 2 && report.recoveredRecordings == restored.count && report.songsAlreadyHere == 0)
        #expect(report.missingRecordings == (aRecordingIsGoneFromDrive ? ["take.m4a"] : []))
        #expect(deviceB.service.backgroundBackupFailureDescription == nil, "a missing recording is reported, not a failure")

        // The next backup uploads them as new entries; the earlier raw audio stays.
        try await deviceB.service.backupNow(modelContext: deviceB.context)
        let current = try SyncBlob.decodeManifest(try #require(drive.content(named: SyncBlob.driveFileName)))
        #expect(Set(current.projects.map(\.id)) == Set(songs.map(\.id)) && Set(current.recordings.map(\.id)) == Set(restored.map(\.id)))
        for recording in recordings where !(aRecordingIsGoneFromDrive && recording.projectId == "song-2") {
            #expect(drive.objects(named: recording.driveName) == 1)
        }
    }

    /// A song the current backup deleted after the revision's time (tombstone at
    /// 200 against the entry at 100) still comes back, under a new id that no
    /// tombstone names, with its take; the next backup and a restore keep it.
    @MainActor
    @Test func aRecoveredSongComesBackEvenWhenTheCurrentBackupDeletedItLater() async throws {
        let drive = FakeDriveClient()
        let audio = Data("old take".utf8)
        let take = SyncRecording(id: "take-s", projectId: "s", fileName: "take.m4a", bytes: Int64(audio.count),
                                 sha256: RecordingBackupManifest.sha256Hex(audio), uploadedAt: Date(millisecondsSince1970: 100))
        let earlier = SyncBlob(projects: [SyncSongProject(id: "s", title: "S", lyrics: "old words", theme: "", updatedAt: Date(millisecondsSince1970: 100))],
                               recordings: [take], savedByClientId: "a")
        _ = try await Self.seedRevisions(drive, earlier: earlier, current: SyncBlob(deletions: [SyncDeletion(projectId: "s", deletedAt: 200)], savedByClientId: "a"),
                                         audio: [take.id: audio])

        let device = try await makeHarness(oauthProvider: FakeOAuthProvider(), drive: drive)
        let writes = (drive.uploadCount, drive.deleteCount)
        try await device.service.recoverRevision(try #require(try await device.service.probeRevisions().last), modelContext: device.context)
        #expect(drive.uploadCount == writes.0 && drive.deleteCount == writes.1 && drive.pinCount == 1)
        #expect(device.service.lastReport?.recoveredSongs == 1 && device.service.lastReport?.recoveredRecordings == 1)

        let song = try #require(try device.context.fetch(FetchDescriptor<SongProject>()).first)
        #expect(song.id != "s" && song.title == "S" && song.lyrics == "old words")
        let row = try #require(try device.context.fetch(FetchDescriptor<Recording>()).first)
        #expect(row.id != take.id && row.projectId == song.id && row.sha256 == take.sha256)

        try await device.service.backupNow(modelContext: device.context)
        let current = try SyncBlob.decodeManifest(try #require(drive.content(named: SyncBlob.driveFileName)))
        #expect(current.projects.map(\.id) == [song.id] && current.deletions.contains { $0.projectId == "s" })
        #expect(drive.objects(named: take.driveName) == 1, "the earlier backup's audio stays on Drive")
        try await device.service.restoreNow(modelContext: device.context)
        #expect(try device.context.fetch(FetchDescriptor<SongProject>()).map(\.id) == [song.id])
        #expect(try device.context.fetch(FetchDescriptor<Recording>()).map(\.id) == [row.id])
    }

    /// Two devices, by id only. B's newer edit of a song and a song on A are held,
    /// and a song in the backup's Trash is reported as such; only the lost song
    /// comes back. Later backups and restores on both devices leave B's edit and the
    /// Trash entry as they were.
    @MainActor
    @Test func recoveryNeverTouchesASongHeldHereOrInTheCurrentBackup() async throws {
        let drive = FakeDriveClient()
        let old = Date(timeIntervalSince1970: 1_700_000_000)
        let now = Date()
        let later = SyncBlob(
            projects: [SyncSongProject(id: "edited", title: "edited", lyrics: "edited v2 on B", theme: "", updatedAt: old.addingTimeInterval(500))],
            trashed: [SyncTrashedSongProject(id: "trashed", title: "trashed", lyrics: "trashed v1", theme: "", updatedAt: old, deletedAt: now, deleteAfter: now.addingTimeInterval(trashRetentionInterval))],
            deletions: [SyncDeletion(projectId: "lost", deletedAt: old.addingTimeInterval(100).epochMilliseconds)],
            savedByClientId: "b"
        )
        _ = try await Self.seedRevisions(drive, earlier: SyncBlob(projects: ["edited", "trashed", "lost", "on-a"].map { Self.song($0) }, savedByClientId: "a"),
                                         current: later, audio: [:])
        let deviceB = try await makeHarness(oauthProvider: FakeOAuthProvider(), drive: drive)
        try await deviceB.service.restoreNow(modelContext: deviceB.context)
        let deviceA = try await makeHarness(oauthProvider: FakeOAuthProvider(), drive: drive)
        deviceA.context.insert(SongProject(id: "on-a", title: "on-a", lyrics: "on-a, edited here", updatedAt: old.addingTimeInterval(50)))
        try deviceA.context.save()

        let writes = (drive.uploadCount, drive.deleteCount)
        try await deviceA.service.recoverRevision(try #require(try await deviceA.service.probeRevisions().last), modelContext: deviceA.context)
        #expect(drive.uploadCount == writes.0 && drive.deleteCount == writes.1)
        let report = try #require(deviceA.service.lastReport)
        #expect(report.recoveredSongs == 1 && report.songsAlreadyHere == 2 && report.songsInBackupTrash == 1)
        let onA = try deviceA.context.fetch(FetchDescriptor<SongProject>())
        #expect(onA.count == 2 && onA.first { $0.id == "on-a" }?.lyrics == "on-a, edited here", "nothing here is overwritten")
        let recovered = try #require(onA.first { $0.lyrics == "lost words" })
        #expect(!["edited", "trashed", "lost", "on-a"].contains(recovered.id))

        for device in [deviceA, deviceB, deviceA, deviceB] {
            try await device.service.backupNow(modelContext: device.context)
            try await device.service.restoreNow(modelContext: device.context)
        }
        let final = try SyncBlob.decodeManifest(try #require(drive.content(named: SyncBlob.driveFileName)))
        #expect(final.projects.first { $0.id == "edited" }?.lyrics == "edited v2 on B")
        #expect(final.trashed.map(\.id) == ["trashed"] && !final.projects.contains { $0.id == "trashed" })
        #expect(final.projects.contains { $0.id == recovered.id } && !final.projects.contains { $0.id == "lost" })
        for device in [deviceA, deviceB] {
            let songs = try device.context.fetch(FetchDescriptor<SongProject>())
            #expect(songs.first { $0.id == "edited" }?.lyrics == "edited v2 on B")
            #expect(songs.contains { $0.id == recovered.id } && !songs.contains { $0.id == "trashed" })
            #expect(try device.context.fetch(FetchDescriptor<TrashedSongProject>()).map(\.id) == ["trashed"])
        }
    }

    /// Identity only: a song under another id with the same words and another take
    /// is not the revision's song, so the revision's comes back as its own copy.
    /// Recovering the same revision again adds nothing.
    @MainActor
    @Test func aSongWithTheSameWordsUnderAnotherIdIsImportedOnce() async throws {
        let drive = FakeDriveClient()
        let (oldAudio, newAudio) = (Data("old melody".utf8), Data("new melody".utf8))
        let oldTake = Self.take("old-take", of: "s", oldAudio), newTake = Self.take("new-take", of: "t", newAudio)
        _ = try await Self.seedRevisions(drive, earlier: SyncBlob(projects: [Self.song("s", "same words")], recordings: [oldTake], savedByClientId: "a"),
                                         current: SyncBlob(projects: [SyncSongProject(id: "t", title: "s", lyrics: "same words", theme: "", updatedAt: Date())], recordings: [newTake], savedByClientId: "a"),
                                         audio: [oldTake.id: oldAudio, newTake.id: newAudio])
        let device = try await makeHarness(oauthProvider: FakeOAuthProvider(), drive: drive)
        let revision = try #require(try await device.service.probeRevisions().last)
        try await device.service.recoverRevision(revision, modelContext: device.context)
        #expect(device.service.lastReport?.recoveredSongs == 1 && device.service.lastReport?.songsAlreadyHere == 0)
        #expect(try device.context.fetch(FetchDescriptor<Recording>()).map(\.sha256) == [oldTake.sha256])

        try await device.service.recoverRevision(revision, modelContext: device.context)
        #expect(device.service.lastReport?.recoveredSongs == 0 && device.service.lastReport?.songsAlreadyHere == 1)
        #expect(try device.context.fetchCount(FetchDescriptor<SongProject>()) == 1 && device.context.fetchCount(FetchDescriptor<Recording>()) == 1)
    }

    /// A take that was unavailable comes back on a retry, onto the one song row the
    /// first run made; an edit made since to the recovered song stands.
    @MainActor
    @Test func aRetryAttachesTheMissingTakeToTheSameSongAndKeepsItsEdit() async throws {
        let drive = FakeDriveClient()
        let audios = ["t1": Data("first".utf8), "t2": Data("second".utf8)]
        let takes = ["t1", "t2"].map { Self.take($0, of: "s", audios[$0]!) }
        _ = try await Self.seedRevisions(drive, earlier: SyncBlob(projects: [Self.song("s")], recordings: takes, savedByClientId: "a"),
                                         current: SyncBlob(savedByClientId: "a"), audio: ["t1": audios["t1"]!])
        let device = try await makeHarness(oauthProvider: FakeOAuthProvider(), drive: drive)
        let revision = try #require(try await device.service.probeRevisions().last)
        try await device.service.recoverRevision(revision, modelContext: device.context)
        #expect(device.service.lastReport?.missingRecordings == ["t2.m4a"] && device.service.lastReport?.recoveredRecordings == 1)
        let song = try #require(try device.context.fetch(FetchDescriptor<SongProject>()).first)
        song.lyrics = "edited after recovery"
        try device.context.save()

        drive.seedRecording(takes[1], content: audios["t2"]!)
        try await device.service.recoverRevision(revision, modelContext: device.context)
        let songs = try device.context.fetch(FetchDescriptor<SongProject>())
        #expect(songs.count == 1 && songs.first?.id == song.id && songs.first?.lyrics == "edited after recovery")
        #expect(Set(try device.context.fetch(FetchDescriptor<Recording>()).map(\.sha256)) == Set(takes.map(\.sha256)))
        let report = try #require(device.service.lastReport)
        #expect(report.recoveredSongs == 0 && report.songsAlreadyHere == 1 && report.recoveredRecordings == 1 && report.missingRecordings.isEmpty)
    }

    /// A recovered song or take deleted since, here or in the current backup (by
    /// another device), is not brought back by recovering again.
    @MainActor
    @Test func recoveringAgainNeverBringsBackWhatWasDeletedSince() async throws {
        let drive = FakeDriveClient()
        let audios = ["t1": Data("first".utf8), "t2": Data("second".utf8)]
        let takes = ["t1", "t2"].map { Self.take($0, of: "s", audios[$0]!) }
        let manifest = try await Self.seedRevisions(drive, earlier: SyncBlob(projects: [Self.song("s")], recordings: takes, savedByClientId: "a"),
                                                    current: SyncBlob(savedByClientId: "a"), audio: ["t1": audios["t1"]!])
        let deviceA = try await makeHarness(oauthProvider: FakeOAuthProvider(), drive: drive)
        let revision = try #require(try await deviceA.service.probeRevisions().last)
        try await deviceA.service.recoverRevision(revision, modelContext: deviceA.context)
        let song = try #require(try deviceA.context.fetch(FetchDescriptor<SongProject>()).first)
        #expect(song.id == BackupService.recoveredId(fileId: revision.fileId, revisionId: revision.id, "s"))

        // The take that never came is deleted here; its audio then reappears on Drive.
        deviceA.context.insert(SyncRecordingDeletion(projectId: song.id, recordingId: BackupService.recoveredId(fileId: revision.fileId, revisionId: revision.id, "t2"), fileName: "t2.m4a",
                                                     deletedAt: Date().epochMilliseconds))
        try deviceA.context.save()
        drive.seedRecording(takes[1], content: audios["t2"]!)
        try await deviceA.service.recoverRevision(revision, modelContext: deviceA.context)
        #expect(deviceA.service.lastReport?.recordingsDeletedSince == 1 && deviceA.service.lastReport?.recoveredRecordings == 0)
        #expect(try deviceA.context.fetchCount(FetchDescriptor<Recording>()) == 1)

        // The song itself deleted forever here.
        deviceA.context.delete(song)
        deviceA.context.insert(SyncDeletionRecord(projectId: song.id, deletedAt: Date().epochMilliseconds))
        try deviceA.context.save()
        try await deviceA.service.recoverRevision(revision, modelContext: deviceA.context)
        #expect(deviceA.service.lastReport?.songsDeletedSince == 1 && deviceA.service.lastReport?.recoveredSongs == 0)
        #expect(try deviceA.context.fetchCount(FetchDescriptor<SongProject>()) == 0)

        // A tombstone without a time holds it too, as it holds an ordinary restore.
        for record in try deviceA.context.fetch(FetchDescriptor<SyncDeletionRecord>()) where record.projectId == song.id { record.deletedAt = 0 }
        try deviceA.context.save()
        try await deviceA.service.recoverRevision(revision, modelContext: deviceA.context)
        #expect(deviceA.service.lastReport?.songsHeldWithoutDate == 1 && deviceA.service.lastReport?.songsDeletedSince == 0)
        #expect(deviceA.service.lastReport?.recoveredSongs == 0)
        #expect(try deviceA.context.fetchCount(FetchDescriptor<SongProject>()) == 0)

        // Another device's deletion of it, in the current backup, holds on a fresh device too.
        _ = try await drive.updateFile(id: manifest.id, mimeType: SyncBlob.driveMimeType,
                                       content: try SyncBlob(deletions: [SyncDeletion(projectId: song.id, deletedAt: Date().epochMilliseconds)], savedByClientId: "a").encodedManifest(),
                                       appProperties: nil, accessToken: "")
        let deviceC = try await makeHarness(oauthProvider: FakeOAuthProvider(), drive: drive)
        try await deviceC.service.recoverRevision(revision, modelContext: deviceC.context)
        #expect(deviceC.service.lastReport?.songsDeletedSince == 1)
        #expect(try deviceC.context.fetchCount(FetchDescriptor<SongProject>()) == 0 && deviceC.context.fetchCount(FetchDescriptor<Recording>()) == 0)
    }

    /// A recovers with a take unavailable and backs up; B restores, deletes the
    /// recovered song forever and backs up. A's retry, with the take back on Drive,
    /// attaches nothing (the song's own deletion decides, though its row is still
    /// on A) and reports it deleted; A's next backup keeps the deletion.
    @MainActor
    @Test func aRetryAttachesNoTakeToASongAnotherDeviceDeleted() async throws {
        let drive = FakeDriveClient()
        let audios = ["t1": Data("first".utf8), "t2": Data("second".utf8)]
        let takes = ["t1", "t2"].map { Self.take($0, of: "s", audios[$0]!) }
        _ = try await Self.seedRevisions(drive, earlier: SyncBlob(projects: [Self.song("s")], recordings: takes, savedByClientId: "a"),
                                         current: SyncBlob(savedByClientId: "a"), audio: ["t1": audios["t1"]!])
        let deviceA = try await makeHarness(oauthProvider: FakeOAuthProvider(), drive: drive)
        let revision = try #require(try await deviceA.service.probeRevisions().last)
        try await deviceA.service.recoverRevision(revision, modelContext: deviceA.context)
        let recovered = try #require(try deviceA.context.fetch(FetchDescriptor<SongProject>()).first).id
        try await deviceA.service.backupNow(modelContext: deviceA.context)

        let deviceB = try await makeHarness(oauthProvider: FakeOAuthProvider(), drive: drive)
        try await deviceB.service.restoreNow(modelContext: deviceB.context)
        let copy = try #require(try deviceB.context.fetch(FetchDescriptor<SongProject>()).first { $0.id == recovered })
        deviceB.context.delete(copy)
        deviceB.context.insert(SyncDeletionRecord(projectId: recovered, deletedAt: Date().epochMilliseconds + 1000))
        try deviceB.context.save()
        try await deviceB.service.backupNow(modelContext: deviceB.context)
        #expect(try SyncBlob.decodeManifest(try #require(drive.content(named: SyncBlob.driveFileName))).deletions.contains { $0.projectId == recovered })

        drive.seedRecording(takes[1], content: audios["t2"]!)
        try await deviceA.service.recoverRevision(revision, modelContext: deviceA.context)
        #expect(deviceA.service.lastReport?.songsDeletedSince == 1 && deviceA.service.lastReport?.recoveredRecordings == 0)
        #expect(try deviceA.context.fetchCount(FetchDescriptor<Recording>()) == 1, "no take attached to a deleted song")

        try await deviceA.service.backupNow(modelContext: deviceA.context)
        let after = try SyncBlob.decodeManifest(try #require(drive.content(named: SyncBlob.driveFileName)))
        #expect(!after.projects.contains { $0.id == recovered } && after.deletions.contains { $0.projectId == recovered })
    }

    /// A tombstone held only by an older duplicate manifest (two writers raced)
    /// still holds the recovered song: it is not recreated and is counted deleted.
    @MainActor
    @Test func aTombstoneInAnOlderDuplicateManifestHoldsTheRecoveredSong() async throws {
        let drive = FakeDriveClient()
        let audio = Data("the take".utf8)
        let take = Self.take("t", of: "s", audio)
        let manifest = try await Self.seedRevisions(drive, earlier: SyncBlob(projects: [Self.song("s")], recordings: [take], savedByClientId: "a"),
                                                    current: SyncBlob(savedByClientId: "a"), audio: [take.id: audio])
        let device = try await makeHarness(oauthProvider: FakeOAuthProvider(), drive: drive)
        let revision = try #require(try await device.service.probeRevisions().last)
        #expect(revision.fileId == manifest.id)
        let recovered = BackupService.recoveredId(fileId: manifest.id, revisionId: revision.id, "s")
        drive.seedDuplicateManifest(try SyncBlob(deletions: [SyncDeletion(projectId: recovered, deletedAt: Date().epochMilliseconds)], savedByClientId: "b").encodedManifest())

        try await device.service.recoverRevision(revision, modelContext: device.context)
        #expect(device.service.lastReport?.songsDeletedSince == 1 && device.service.lastReport?.recoveredSongs == 0)
        #expect(try device.context.fetchCount(FetchDescriptor<SongProject>()) == 0 && device.context.fetchCount(FetchDescriptor<Recording>()) == 0)
        #expect(drive.deleteCount == 0, "the duplicate is left for the next backup to fold in")
    }

    /// The original song was deleted on purpose (its tombstone wins in the current
    /// file) while a kept older duplicate still holds a stale copy of it: the copy is
    /// not "already here", so recovery brings the song back under a new id.
    @MainActor
    @Test func aDeletedOriginalWithAStaleCopyInAKeptDuplicateIsStillRecovered() async throws {
        let drive = FakeDriveClient()
        let original = SyncSongProject(id: "s", title: "S", lyrics: "old words", theme: "", updatedAt: Date(millisecondsSince1970: 100))
        _ = try await Self.seedRevisions(drive, earlier: SyncBlob(projects: [original], savedByClientId: "a"),
                                         current: SyncBlob(deletions: [SyncDeletion(projectId: "s", deletedAt: 200)], savedByClientId: "a"), audio: [:])
        drive.seedDuplicateManifest(try SyncBlob(projects: [original], savedByClientId: "b").encodedManifest())

        let device = try await makeHarness(oauthProvider: FakeOAuthProvider(), drive: drive)
        try await device.service.recoverRevision(try #require(try await device.service.probeRevisions().last), modelContext: device.context)
        #expect(device.service.lastReport?.recoveredSongs == 1 && device.service.lastReport?.songsAlreadyHere == 0)
        let song = try #require(try device.context.fetch(FetchDescriptor<SongProject>()).first)
        #expect(song.id != "s" && song.lyrics == "old words")
    }

    /// An interrupted recovery's song, edited since, has a tombstone in a kept
    /// duplicate. One the edit defeated does not stop the retry attaching the missing
    /// take; one that wins still keeps the song from getting it.
    @MainActor
    @Test(arguments: [false, true])
    func aRecoveredSongTombstoneInAKeptDuplicateCountsOnlyWhenItWins(tombstoneWins: Bool) async throws {
        let drive = FakeDriveClient()
        let audios = ["t1": Data("first".utf8), "t2": Data("second".utf8)]
        let takes = ["t1", "t2"].map { Self.take($0, of: "s", audios[$0]!) }
        _ = try await Self.seedRevisions(drive, earlier: SyncBlob(projects: [Self.song("s")], recordings: takes, savedByClientId: "a"),
                                         current: SyncBlob(savedByClientId: "a"), audio: ["t1": audios["t1"]!])
        let device = try await makeHarness(oauthProvider: FakeOAuthProvider(), drive: drive)
        let revision = try #require(try await device.service.probeRevisions().last)
        try await device.service.recoverRevision(revision, modelContext: device.context)
        let song = try #require(try device.context.fetch(FetchDescriptor<SongProject>()).first)
        let tombstoneAt = Date().epochMilliseconds
        song.lyrics = "edited after recovery"
        song.updatedAt = Date(millisecondsSince1970: tombstoneAt + 1000)
        try device.context.save()
        try await device.service.backupNow(modelContext: device.context)
        drive.seedDuplicateManifest(try SyncBlob(deletions: [SyncDeletion(projectId: song.id, deletedAt: tombstoneWins ? tombstoneAt + 5000 : tombstoneAt)],
                                                 savedByClientId: "b").encodedManifest())

        drive.seedRecording(takes[1], content: audios["t2"]!)
        try await device.service.recoverRevision(revision, modelContext: device.context)
        let report = try #require(device.service.lastReport)
        #expect(report.songsDeletedSince == (tombstoneWins ? 1 : 0) && report.recoveredRecordings == (tombstoneWins ? 0 : 1))
        #expect(try device.context.fetchCount(FetchDescriptor<Recording>()) == (tombstoneWins ? 1 : 2))
    }

    /// A pinned revision stays listed and recoverable after another file becomes the
    /// newest, though both files return the same raw revision id: each row is its file
    /// and revision, and each downloads its own file's content.
    @MainActor
    @Test func aPinnedRevisionStaysListedWhenAnotherFileWithTheSameRevisionIdIsNewest() async throws {
        let drive = FakeDriveClient()
        let manifest = try await Self.seedRevisions(drive, earlier: SyncBlob(projects: [Self.song("a", "from the first file")], savedByClientId: "a"),
                                                    current: SyncBlob(savedByClientId: "a"), audio: [:])
        let pinned = try #require(try await drive.listRevisions(fileId: manifest.id, accessToken: "").first)
        try await drive.keepRevisionForever(fileId: manifest.id, revisionId: pinned.id, accessToken: "")
        let newest = drive.seedDuplicateManifest(try SyncBlob(savedByClientId: "b").encodedManifest(), modifiedTime: "zzz-newest")
        drive.addRevision(fileId: newest.id, id: pinned.id, content: try SyncBlob(projects: [Self.song("b", "from the second file")], savedByClientId: "b").encodedManifest())

        let device = try await makeHarness(oauthProvider: FakeOAuthProvider(), drive: drive)
        let revisions = try await device.service.probeRevisions()
        #expect(revisions.count == 3 && revisions.first?.fileId == newest.id && Set(revisions.map(\.key)).count == 3)
        let sameId = revisions.filter { $0.id == pinned.id }
        #expect(Set(sameId.map(\.fileId)) == [manifest.id, newest.id])
        let kept = try #require(sameId.first { $0.fileId == manifest.id })
        #expect(kept.keptForever)

        for revision in sameId { try await device.service.recoverRevision(revision, modelContext: device.context) }
        #expect(Set(try device.context.fetch(FetchDescriptor<SongProject>()).map(\.lyrics)) == ["from the first file", "from the second file"])
    }

    /// A take declaring an absurd size is never estimated or downloaded: it is
    /// reported, the space check cannot overflow, and the rest still comes back.
    @MainActor
    @Test func aTakeDeclaringAnAbsurdSizeIsReportedWithoutTrapping() async throws {
        let drive = FakeDriveClient()
        let audio = Data("the take".utf8)
        let take = Self.take("t", of: "s", audio)
        let huge = SyncRecording(id: "huge", projectId: "u", fileName: "huge.m4a", bytes: 4_611_686_018_427_387_904,
                                 sha256: String(repeating: "a", count: 64), uploadedAt: Date(timeIntervalSince1970: 1_700_000_000))
        _ = try await Self.seedRevisions(drive, earlier: SyncBlob(projects: [Self.song("s"), Self.song("u")], recordings: [take, huge], savedByClientId: "a"),
                                         current: SyncBlob(savedByClientId: "a"), audio: [take.id: audio])
        drive.seed(name: huge.driveName, content: Data("x".utf8), appProperties: ["id": huge.id, "projectId": "u", "fileName": huge.fileName, "sha256": huge.sha256, "bytes": String(huge.bytes)])
        let device = try await makeHarness(oauthProvider: FakeOAuthProvider(), drive: drive)
        device.service.freeSpace = { 1024 * 1024 * 1024 }
        try await device.service.recoverRevision(try #require(try await device.service.probeRevisions().last), modelContext: device.context)
        let report = try #require(device.service.lastReport)
        #expect(report.recoveredSongs == 2 && report.recoveredRecordings == 1 && report.missingRecordings == ["huge.m4a"])
        #expect(!drive.downloadAttempts.contains(try #require(try await drive.findFile(named: huge.driveName, accessToken: "")).id))
    }

    /// A revision listing a song id or a recording id twice is damaged, as Android
    /// refuses it: nothing is imported. A recording listed under two songs is the same
    /// recording id twice, in either order. A valid revision still recovers.
    @MainActor
    @Test(arguments: ["song twice", "recording under two songs", "recording under two songs, reversed"])
    func aRevisionListingAnIdTwiceIsRefusedWhole(_ kind: String) async throws {
        let drive = FakeDriveClient()
        let audio = Data("shared take".utf8)
        let (underA, underB) = (Self.take("r", of: "a", audio), Self.take("r", of: "b", audio))
        let damaged: SyncBlob = switch kind {
        case "song twice": SyncBlob(projects: [Self.song("a"), Self.song("a", "other words")], recordings: [underA], savedByClientId: "x")
        case "recording under two songs": SyncBlob(projects: [Self.song("a"), Self.song("b")], recordings: [underA, underB], savedByClientId: "x")
        default: SyncBlob(projects: [Self.song("a"), Self.song("b")], recordings: [underB, underA], savedByClientId: "x")
        }
        let manifest = try await Self.seedRevisions(drive, earlier: damaged, current: SyncBlob(projects: [Self.song("a"), Self.song("b")], recordings: [underA], savedByClientId: "x"),
                                                    audio: ["r": audio])
        _ = try await drive.updateFile(id: manifest.id, mimeType: SyncBlob.driveMimeType, content: try SyncBlob(savedByClientId: "x").encodedManifest(), appProperties: nil, accessToken: "")
        let device = try await makeHarness(oauthProvider: FakeOAuthProvider(), drive: drive)
        let revisions = try await device.service.probeRevisions()
        #expect(revisions.count == 3)

        await #expect(throws: BackupError.damagedRevision) { try await device.service.recoverRevision(revisions[2], modelContext: device.context) }
        #expect(try device.context.fetchCount(FetchDescriptor<SongProject>()) == 0 && device.context.fetchCount(FetchDescriptor<Recording>()) == 0)
        #expect(device.service.backgroundBackupFailureDescription == "This earlier backup is damaged and cannot be recovered.")

        // The valid version after it still recovers.
        try await device.service.recoverRevision(revisions[1], modelContext: device.context)
        #expect(device.service.lastReport?.recoveredSongs == 2 && device.service.lastReport?.recoveredRecordings == 1)
    }

    /// Only a gone object, another declared size, or other bytes passes over to the
    /// next object under a take's name. A quota error on the second take, after the
    /// first downloaded, stops the run with nothing in the library (also after a
    /// relaunch) and no download left behind; so does cancellation, which is neither
    /// a failure nor "missing"; so does too little free space, before any download.
    @MainActor
    @Test func recoveryStopsOnQuotaCancellationAndLowSpaceBeforeWritingAndSkipsOnlyGoneObjects() async throws {
        let drive = FakeDriveClient()
        let audios = ["t1": Data("first take".utf8), "t2": Data("second take".utf8)]
        let takes = ["t1", "t2"].map { Self.take($0, of: "s", audios[$0]!) }
        _ = try await Self.seedRevisions(drive, earlier: SyncBlob(projects: [Self.song("s")], recordings: takes, savedByClientId: "a"),
                                         current: SyncBlob(savedByClientId: "a"), audio: audios)
        let first = try #require(try await drive.findFile(named: takes[0].driveName, accessToken: ""))
        let second = try #require(try await drive.findFile(named: takes[1].driveName, accessToken: ""))
        drive.seedDuplicateRecording(takes[1], content: audios["t2"]!, id: "~good-copy")
        let device = try await makeHarness(oauthProvider: FakeOAuthProvider(), drive: drive)
        let downloads = device.memosRoot.deletingLastPathComponent().appendingPathComponent("recovery-downloads", isDirectory: true)
        device.service.recoveryDownloadsRoot = downloads
        let revision = try #require(try await device.service.probeRevisions().last)
        func nothingWritten(_ harness: BackupHarness) throws -> Bool {
            try harness.context.fetchCount(FetchDescriptor<SongProject>()) == 0 && harness.context.fetchCount(FetchDescriptor<Recording>()) == 0
        }

        drive.downloadFailures[second.id] = .quotaExceeded
        await #expect(throws: BackupError.quotaExceeded) { try await device.service.recoverRevision(revision, modelContext: device.context) }
        #expect(drive.downloadAttempts.contains(first.id) && !drive.downloadAttempts.contains("~good-copy"), "a quota error is not passed over")
        #expect(try nothingWritten(device))
        #expect(try nothingWritten(try await device.reopened()))
        #expect(!FileManager.default.fileExists(atPath: downloads.path), "no download is left behind")
        #expect(device.service.lastReport == nil && device.service.backgroundBackupFailureDescription != nil)

        let task = Task { @MainActor in try await device.service.recoverRevision(revision, modelContext: device.context) }
        drive.beforeDownload = { task.cancel() }
        await #expect(throws: CancellationError.self) { try await task.value }
        drive.beforeDownload = nil
        #expect(try nothingWritten(device) && device.service.lastReport == nil, "no missing-audio report")

        device.service.freeSpace = { 1024 }
        let attempts = drive.downloadAttempts.count
        await #expect(throws: BackupError.insufficientStorage(needed: 2 * Int64(audios.values.map(\.count).reduce(0, +)) + 11 + 128 * 1024 * 1024)) {
            try await device.service.recoverRevision(revision, modelContext: device.context)
        }
        #expect(drive.downloadAttempts.count == attempts + 1, "only the current manifest was read")
        #expect(try nothingWritten(device))
        device.service.freeSpace = { nil }

        drive.downloadFailures[second.id] = .remoteFileMissing
        try await device.service.recoverRevision(revision, modelContext: device.context)
        #expect(drive.downloadAttempts.suffix(2) == [second.id, "~good-copy"], "a gone object is passed over for the next")
        #expect(device.service.lastReport?.recoveredRecordings == 2 && device.service.backgroundBackupFailureDescription == nil)
    }

    @MainActor
    @Test func keptRevisionsStayListedAndThePinStopsAtDrivesLimit() async throws {
        let harness = try await makeHarness()
        try await harness.service.backupNow(modelContext: harness.context)
        let manifest = try #require(try await harness.drive.findFile(named: SyncBlob.driveFileName, accessToken: ""))
        _ = try await harness.drive.updateFile(id: manifest.id, mimeType: SyncBlob.driveMimeType, content: Data("damaged".utf8), appProperties: nil, accessToken: "")
        _ = try await harness.drive.updateFile(id: manifest.id, mimeType: SyncBlob.driveMimeType, content: try SyncBlob().encodedManifest(), appProperties: nil, accessToken: "")

        let listed = try await harness.service.probeRevisions()
        await #expect(throws: BackupError.damagedManifest) { try await harness.service.recoverRevision(listed[1], modelContext: harness.context) }
        try await harness.service.recoverRevision(listed[2], modelContext: harness.context)
        try await harness.service.recoverRevision(listed[2], modelContext: harness.context)
        #expect(harness.drive.pinCount == 2, "a kept revision is not pinned again")

        for _ in 0..<(BackupService.keptRevisionLimit + BackupService.revisionListLimit) {
            _ = try await harness.drive.updateFile(id: manifest.id, mimeType: SyncBlob.driveMimeType, content: try SyncBlob().encodedManifest(), appProperties: nil, accessToken: "")
        }
        // Two kept above and the oldest of the rest make Drive's 200; the newest 50 stay unkept.
        for revision in try await harness.drive.listRevisions(fileId: manifest.id, accessToken: "").dropFirst(2).prefix(BackupService.keptRevisionLimit - 2) {
            try await harness.drive.keepRevisionForever(fileId: manifest.id, revisionId: revision.id, accessToken: "")
        }
        let shown = try await harness.service.probeRevisions()
        #expect(shown.count == BackupService.revisionListLimit + BackupService.keptRevisionLimit, "every kept one is listed, so one can always be chosen")
        let unkept = try #require(shown.first { !$0.keptForever })
        await #expect(throws: BackupError.tooManyKeptRevisions) { try await harness.service.recoverRevision(unkept, modelContext: harness.context) }
        try await harness.service.recoverRevision(try #require(shown.first { $0.keptForever }), modelContext: harness.context)
    }

    @Test func backupGateWaitsForARestoreOnlyWhenThisDeviceIsEmptyAndDriveIsNot() {
        #expect(BackupGate.decide(localSongCount: 0, remoteSongCount: 2, interactive: false, userConfirmed: false) == .pausedForRestore(remoteSongs: 2))
        #expect(BackupGate.decide(localSongCount: 0, remoteSongCount: 2, interactive: false, userConfirmed: true) == .pausedForRestore(remoteSongs: 2),
                "a confirmation never lets an automatic run through")
        #expect(BackupGate.decide(localSongCount: 0, remoteSongCount: 2, interactive: true, userConfirmed: false) == .confirmEmptyMerge(remoteSongs: 2))
        #expect(BackupGate.decide(localSongCount: 0, remoteSongCount: 2, interactive: true, userConfirmed: true) == .proceed)
        #expect(BackupGate.decide(localSongCount: 3, remoteSongCount: 2, interactive: false, userConfirmed: false, restoreOfferPending: true) == .awaitingRestoreDecision,
                "an open restore offer fences automatic runs even with songs here")
        for interactive in [false, true] {
            #expect(BackupGate.decide(localSongCount: 0, remoteSongCount: 0, interactive: interactive, userConfirmed: false) == .proceed)
            #expect(BackupGate.decide(localSongCount: 1, remoteSongCount: 5, interactive: interactive, userConfirmed: false) == .proceed)
        }
    }

    @MainActor
    @Test func aTrashedSongWithoutATimeKeepsItsRetentionThroughImportRestoreAndPurge() async throws {
        let zero = Date(timeIntervalSince1970: 0)
        let trashed = SyncTrashedSongProject(id: "old", title: "Old", lyrics: "", theme: "", updatedAt: zero, deletedAt: zero, deleteAfter: zero.addingTimeInterval(trashRetentionInterval))
        let blob = SyncBlob(trashed: [trashed])
        func check(_ harness: BackupHarness) async throws {
            let row = try #require(harness.context.fetch(FetchDescriptor<TrashedSongProject>()).first)
            #expect(row.deletedAt.epochMilliseconds > 0 && row.trashedAtRepaired && row.precedenceRepaired)
            #expect(row.deleteAfter == row.deletedAt.addingTimeInterval(trashRetentionInterval))
            let viewModel = EditorViewModel(recordingLibrary: harness.service.library)
            viewModel.modelContext = harness.context
            await viewModel.recordingsLaunchTask?.value
            viewModel.purgeExpiredTrashedProjects()
            #expect(try harness.context.fetch(FetchDescriptor<TrashedSongProject>()).map(\.id) == ["old"])
            #expect(try harness.context.fetch(FetchDescriptor<SyncDeletionRecord>()).isEmpty)
        }

        let imported = try await makeHarness()
        try await imported.service.importArchive(try blob.encodedManifest(), modelContext: imported.context)
        try await check(imported)

        let restored = try await makeHarness()
        restored.drive.seed(name: SyncBlob.driveFileName, content: try blob.encodedManifest())
        try await restored.service.restoreNow(modelContext: restored.context)
        try await check(restored)
    }

    @MainActor
    @Test func aRepairedTimeKeepsItsMarkThroughDriveAndArchiveRoundTrips() async throws {
        let source = try await makeHarness()
        source.context.insert(SongProject(id: "song", title: "Song", updatedAt: Date(timeIntervalSince1970: 1)))
        let audio = Data([3, 3])
        let entry = SyncRecording(id: UUID().uuidString.lowercased(), projectId: "song", fileName: "take.m4a", bytes: 2,
                                  sha256: RecordingBackupManifest.sha256Hex(audio), uploadedAt: Date(timeIntervalSince1970: 70), precedenceRepaired: true)
        try source.service.library.commitRestored(audio, entry: entry, origin: .restored, context: source.context)
        try source.context.save()
        try await source.service.backupNow(modelContext: source.context)
        let manifest = try SyncBlob.decodeManifest(try #require(source.drive.content(named: SyncBlob.driveFileName)))
        #expect(manifest.recordings.map(\.precedenceRepaired) == [true])

        // Drive: another device restores it.
        let other = try await makeHarness(oauthProvider: FakeOAuthProvider(), drive: source.drive)
        try await other.service.restoreNow(modelContext: other.context)
        let restored = try #require(other.context.fetch(FetchDescriptor<Recording>()).first)
        #expect(restored.precedenceRepaired && restored.uploadedAt == Date(timeIntervalSince1970: 70))

        // Archive: export, then import elsewhere.
        let archive = try source.service.exportArchive(modelContext: source.context, now: Date())
        #expect(try SyncBlob.decodeManifest(try #require(BackupArchive.unzip(archive.data)["manifest.json"])).recordings.map(\.precedenceRepaired) == [true])
        let target = try await makeHarness()
        try await target.service.importArchive(archive.data, modelContext: target.context)
        let imported = try #require(target.context.fetch(FetchDescriptor<Recording>()).first)
        #expect(imported.precedenceRepaired && imported.uploadedAt == Date(timeIntervalSince1970: 70))
    }

    @MainActor
    @Test func aRecordedTimeFromDriveReplacesARepairedOneOnTheRowBeforeTombstonesAreCompared() async throws {
        let harness = try await makeHarness()
        harness.context.insert(SongProject(id: "song", title: "Song", updatedAt: Date(timeIntervalSince1970: 1)))
        let audio = Data([4, 4])
        let id = UUID().uuidString.lowercased()
        let repaired = SyncRecording(id: id, projectId: "song", fileName: "take.m4a", bytes: 2, sha256: RecordingBackupManifest.sha256Hex(audio),
                                     uploadedAt: Date(timeIntervalSince1970: 9_000), precedenceRepaired: true)
        try harness.service.library.commitRestored(audio, entry: repaired, origin: .restored, context: harness.context)
        // In the recordings Trash here, so it is judged by its own time.
        let live = try #require(harness.service.library.liveRecordings(in: harness.context).first).url
        _ = try harness.service.library.trashRecording(at: live, trashedAt: Date())
        // Drive knows its recorded time (1 000 s) and a deletion of it at 5 000 s.
        var recorded = repaired
        recorded.uploadedAt = Date(timeIntervalSince1970: 1_000)
        recorded.precedenceRepaired = false
        harness.drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(
            projects: [SyncSongProject(id: "song", title: "Song", lyrics: "", theme: "", updatedAt: Date(timeIntervalSince1970: 1))],
            recordings: [recorded], deletions: [SyncDeletion(projectId: "song", recordingId: id, fileName: "take.m4a", deletedAt: 5_000_000)]
        ).encodedManifest())

        try await harness.service.restoreNow(modelContext: harness.context)

        #expect(try harness.context.fetch(FetchDescriptor<Recording>()).isEmpty, "the deletion wins against the recorded time")
        let manifest = try SyncBlob.decodeManifest(try #require(harness.drive.content(named: SyncBlob.driveFileName)))
        #expect(manifest.recordings.isEmpty)
        try await harness.service.backupNow(modelContext: harness.context)
        #expect(try SyncBlob.decodeManifest(try #require(harness.drive.content(named: SyncBlob.driveFileName))).recordings.isEmpty)
    }

    @MainActor
    @Test func namesFollowDriveWhateverTimeWinsAndARenameBeforeTrashIsPublished() async throws {
        let harness = try await makeHarness()
        harness.context.insert(SongProject(id: "song", title: "Song", updatedAt: Date(timeIntervalSince1970: 1)))
        let audio = Data([5, 5])
        let id = UUID().uuidString.lowercased()
        // Here: the smaller repaired time, so this copy wins on time; Drive has another name.
        let local = SyncRecording(id: id, projectId: "song", fileName: "here.m4a", bytes: 2, sha256: RecordingBackupManifest.sha256Hex(audio),
                                  uploadedAt: Date(timeIntervalSince1970: 50), precedenceRepaired: true)
        try harness.service.library.commitRestored(audio, entry: local, origin: .restored, context: harness.context)
        var remote = local
        remote.fileName = "drive.m4a"
        remote.uploadedAt = Date(timeIntervalSince1970: 100)
        harness.drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(recordings: [remote]).encodedManifest())
        harness.drive.seedRecording(remote, content: audio)

        for _ in 0..<2 {
            try await harness.service.backupNow(modelContext: harness.context)
            let data = try #require(harness.drive.content(named: SyncBlob.driveFileName))
            let written = try #require(SyncBlob.decodeManifest(data).recordings.first)
            #expect(written.fileName == "drive.m4a" && written.uploadedAt == Date(timeIntervalSince1970: 50))
        }
        let row = try #require(harness.context.fetch(FetchDescriptor<Recording>()).first)
        #expect(row.displayName == "drive.m4a")

        // Renamed, then trashed before any backup: the rename still goes up.
        let file = harness.file(id, "song")
        try harness.service.library.renameRecording(at: file, to: "final.m4a")
        _ = try harness.service.library.trashRecording(at: file, trashedAt: Date())
        try await harness.service.backupNow(modelContext: harness.context)
        let data = try #require(harness.drive.content(named: SyncBlob.driveFileName))
        let written = try #require(SyncBlob.decodeManifest(data).recordings.first)
        #expect(written.fileName == "final.m4a")
        #expect(row.displayName == "final.m4a" && !row.displayNameChanged)
    }

    @MainActor
    @Test func duplicateManifestsAreMergedAndKept() async throws {
        let harness = try await makeHarness()
        harness.drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(projects: [SyncSongProject(id: "a", title: "A", lyrics: "", theme: "", updatedAt: Date(timeIntervalSince1970: 1))]).encodedManifest())
        harness.drive.seedDuplicateManifest(try SyncBlob(projects: [SyncSongProject(id: "b", title: "B", lyrics: "", theme: "", updatedAt: Date(timeIntervalSince1970: 2))]).encodedManifest())
        #expect(harness.drive.manifestCount == 2)

        try await harness.service.backupNow(modelContext: harness.context)

        #expect(harness.drive.manifestCount == 2 && harness.drive.deleteCount == 0, "both kept, nothing deleted")
        let manifest = try SyncBlob.decodeManifest(try #require(harness.drive.content(named: SyncBlob.driveFileName)))
        #expect(manifest.projects.map(\.id) == ["a", "b"])
    }

    /// Another device writes to a kept duplicate after this run's read-back (Drive has
    /// no conditional delete, so deleting it would lose that write): it is kept and its
    /// words are gathered on the next run.
    @MainActor
    @Test func aDuplicateWrittenByAnotherDeviceAfterOurReadBackIsKeptAndItsWordsGathered() async throws {
        let harness = try await makeHarness()
        let drive = harness.drive
        drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(projects: [Self.song("a")], savedByClientId: "x").encodedManifest())
        let sibling = drive.seedDuplicateManifest(try SyncBlob(projects: [Self.song("b")], savedByClientId: "y").encodedManifest())
        let late = try SyncBlob(projects: [Self.song("b"), Self.song("late", "written after the read-back")], savedByClientId: "y").encodedManifest()
        var written = false
        drive.beforeDownload = {
            guard !written, drive.uploads(named: SyncBlob.driveFileName) == 1 else { return }
            written = true
            drive.rewriteExtra(id: sibling.id, content: late, modifiedTime: "zzz-another-device")
        }

        try await harness.service.backupNow(modelContext: harness.context)
        #expect(written && drive.manifestCount == 2 && drive.deleteCount == 0, "the sibling another device wrote is kept")

        drive.beforeDownload = nil
        try await harness.service.backupNow(modelContext: harness.context)
        let newest = try SyncBlob.decodeManifest(try #require(drive.contents(named: SyncBlob.driveFileName).first))
        #expect(newest.projects.map(\.id) == ["a", "b", "late"] && newest.projects.first { $0.id == "late" }?.lyrics == "written after the read-back")
    }

    /// Two files hold one recording under different names; the newer file (renamed
    /// there) is listed first, the older last. The newer name is written.
    @MainActor
    @Test func aNewerRecordingRenameSurvivesAnOlderDuplicateListedLast() async throws {
        let harness = try await makeHarness()
        let audio = Data("take".utf8)
        var take = Self.take("t", of: "s", audio)
        take.fileName = "renamed.m4a"
        harness.drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(projects: [Self.song("s")], recordings: [take], savedByClientId: "x").encodedManifest())
        take.fileName = "original.m4a"
        harness.drive.seedDuplicateManifest(try SyncBlob(projects: [Self.song("s")], recordings: [take], savedByClientId: "y").encodedManifest())
        harness.drive.seedRecording(take, content: audio)

        try await harness.service.backupNow(modelContext: harness.context)
        let written = try SyncBlob.decodeManifest(try #require(harness.drive.content(named: SyncBlob.driveFileName)))
        #expect(written.recordings.map(\.fileName) == ["renamed.m4a"])
    }

    /// The older file, listed first, is renamed by another device between this run's
    /// listing and its download, so the copy read is the newest: the next look ranks
    /// it so, its name is the one written, and it is the file written.
    @MainActor
    @Test func aRenameWrittenBetweenListingAndDownloadIsTheNameWritten() async throws {
        let harness = try await makeHarness()
        let drive = harness.drive
        let audio = Data("take".utf8)
        var take = Self.take("t", of: "s", audio)
        take.fileName = "original.m4a"
        drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(projects: [Self.song("s")], recordings: [take], savedByClientId: "x").encodedManifest())
        let older = drive.seedDuplicateManifest(try SyncBlob(projects: [Self.song("s")], recordings: [take], savedByClientId: "y").encodedManifest())
        take.fileName = "renamed.m4a"
        let renamed = try SyncBlob(projects: [Self.song("s")], recordings: [take], savedByClientId: "y").encodedManifest()
        drive.seedRecording(take, content: audio)
        var wrote = false
        drive.beforeDownload = {
            guard !wrote, drive.downloadAttempts.last == older.id else { return }
            wrote = true
            drive.rewriteExtra(id: older.id, content: renamed, modifiedTime: "zzz-renamed")
        }

        try await harness.service.backupNow(modelContext: harness.context)
        // The fake stamps an updated file "update-"; contents(named:) lists the kept duplicate first.
        let listed = try await drive.listFiles(prefix: SyncBlob.driveFileName, accessToken: "t")
        let writtenFile = try #require(listed.first { $0.id == older.id })
        let written = try SyncBlob.decodeManifest(try #require(drive.contents(named: SyncBlob.driveFileName).first))
        #expect(wrote && writtenFile.modifiedTime?.hasPrefix("update-") == true)
        #expect(written.recordings.map(\.fileName) == ["renamed.m4a"])
    }

    /// A take one file records at 300 and a newer file lists with no time, beside a
    /// tombstone at 200: sync repairs the missing time, so the recorded one stands and
    /// the take is kept. The first-run summary counts it the same way.
    @MainActor
    @Test func theSummaryRepairsAMissingTakeTimeAsSyncDoes() async throws {
        let harness = try await makeHarness()
        let audio = Data("take".utf8)
        var take = Self.take("t", of: "s", audio)
        take.uploadedAt = Date(millisecondsSince1970: 300)
        harness.drive.seedDuplicateManifest(try SyncBlob(projects: [Self.song("s")], recordings: [take], savedByClientId: "y").encodedManifest())
        take.uploadedAt = Date(millisecondsSince1970: 0)
        harness.drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(
            projects: [Self.song("s")], recordings: [take],
            deletions: [SyncDeletion(projectId: "s", recordingId: "t", fileName: take.fileName, deletedAt: 200)], savedByClientId: "x").encodedManifest())
        harness.drive.seedRecording(take, content: audio)

        let summary = try #require(try await harness.service.remoteBackupSummary())
        try await harness.service.backupNow(modelContext: harness.context)
        let written = try SyncBlob.decodeManifest(try #require(harness.drive.content(named: SyncBlob.driveFileName)))
        #expect(written.recordings.map(\.id) == ["t"], "sync keeps the take")
        #expect(summary.recordings == written.recordings.count)
    }

    /// One file holds a song in Trash (repaired deletion at 200), the other holds it
    /// active; neither has an edit time, and the clock moves from 100 to 300 between the
    /// two files. The song gets one repaired time (100) in both, as sync gives it, so the
    /// active copy wins and the summary counts it.
    @MainActor
    @Test func aSongMissingATimeInTwoFilesGetsOneRepairedTimeInTheSummary() async throws {
        let harness = try await makeHarness()
        let missing = Date(millisecondsSince1970: 0)
        let trashedAt = Date(millisecondsSince1970: 200)
        harness.drive.seedDuplicateManifest(try SyncBlob(trashed: [SyncTrashedSongProject(
            id: "s", title: "S", lyrics: "", theme: "", updatedAt: missing, deletedAt: trashedAt,
            deleteAfter: trashedAt.addingTimeInterval(trashRetentionInterval), trashedAtRepaired: true)], savedByClientId: "y").encodedManifest())
        harness.drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(
            projects: [SyncSongProject(id: "s", title: "S", lyrics: "", theme: "", updatedAt: missing)], savedByClientId: "x").encodedManifest())
        var clock: [Int64] = [100, 300]
        harness.service.now = { Date(millisecondsSince1970: clock.count > 1 ? clock.removeFirst() : clock[0]) }

        let summary = try #require(try await harness.service.remoteBackupSummary())
        #expect(summary.songs == 1)
    }

    /// Another device rewrites a kept duplicate X -> Y -> X while this run looks, and its
    /// modifiedTime does not move: the file holds X, so X's name is the one written.
    @MainActor
    @Test func aFileRewrittenBackToItsEarlierContentIsTheContentWritten() async throws {
        let harness = try await makeHarness()
        let drive = harness.drive
        let audio = Data("take".utf8)
        var take = Self.take("t", of: "s", audio)
        drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(projects: [Self.song("s")], savedByClientId: "x").encodedManifest())
        take.fileName = "x.m4a"
        let x = try SyncBlob(projects: [Self.song("s")], recordings: [take], savedByClientId: "y").encodedManifest()
        take.fileName = "y.m4a"
        let y = try SyncBlob(projects: [Self.song("s")], recordings: [take], savedByClientId: "y").encodedManifest()
        let file = drive.seedDuplicateManifest(x)
        drive.seedRecording(take, content: audio)
        var reads = 0
        drive.beforeDownload = {
            guard drive.downloadAttempts.last == file.id else { return }
            reads += 1
            if reads == 2 { drive.rewriteExtra(id: file.id, content: y, modifiedTime: "dup") }
            if reads == 3 { drive.rewriteExtra(id: file.id, content: x, modifiedTime: "dup") }
        }

        try await harness.service.backupNow(modelContext: harness.context)
        let written = try SyncBlob.decodeManifest(try #require(drive.content(named: SyncBlob.driveFileName)))
        #expect(reads >= 3 && written.recordings.map(\.fileName) == ["x.m4a"])
    }

    /// Files C, B, A (oldest to newest) record a take at 100, 300 and 100, C and A with the
    /// same manifest. Between two looks A is rewritten to hold only a tombstone for the take
    /// at 200. That manifest now lives only in C, below B, so B's 300 wins and the tombstone
    /// loses: the take is written and its audio stays on Drive.
    @MainActor
    @Test func contentAFileNoLongerHoldsRanksByTheFilesThatStillHoldIt() async throws {
        let harness = try await makeHarness()
        let drive = harness.drive
        let audio = Data("take".utf8)
        var take = Self.take("t", of: "s", audio)
        take.uploadedAt = Date(millisecondsSince1970: 100)
        let x = try SyncBlob(projects: [Self.song("s")], recordings: [take], savedByClientId: "y").encodedManifest()
        take.uploadedAt = Date(millisecondsSince1970: 300)
        drive.seedDuplicateManifest(x, modifiedTime: "c-1")
        drive.seedDuplicateManifest(try SyncBlob(projects: [Self.song("s")], recordings: [take], savedByClientId: "z").encodedManifest(), modifiedTime: "c-2")
        let a = drive.seedDuplicateManifest(x, modifiedTime: "c-3")
        drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(projects: [Self.song("s")], savedByClientId: "x").encodedManifest())
        drive.seedRecording(take, content: audio)
        let tombstone = try SyncBlob(deletions: [SyncDeletion(projectId: "s", recordingId: "t", fileName: take.fileName, deletedAt: 200)], savedByClientId: "y").encodedManifest()
        var reads = 0
        drive.beforeDownload = {
            guard drive.downloadAttempts.last == a.id else { return }
            reads += 1
            if reads == 2 { drive.rewriteExtra(id: a.id, content: tombstone, modifiedTime: "c-4") }
        }

        try await harness.service.backupNow(modelContext: harness.context)
        let written = try SyncBlob.decodeManifest(try #require(drive.content(named: SyncBlob.driveFileName)))
        #expect(reads >= 2 && written.recordings.map(\.id) == ["t"])
        #expect(drive.content(named: take.driveName) != nil, "the take's audio is not deleted")
    }

    /// A recovered take's tombstone (200) is in one kept file; two others record the take
    /// at 300, and one of them is rewritten to 100 between recovery's listing and its
    /// download. That file is now the newest, so the tombstone stands and the take is not
    /// reattached; read in the listed order, the 300 copy would discard the tombstone.
    @MainActor
    @Test func recoveryReadsAgainWhenAFileIsRewrittenBetweenListingAndDownload() async throws {
        let drive = FakeDriveClient()
        let audios = ["t1": Data("first".utf8), "t2": Data("second".utf8)]
        let takes = ["t1", "t2"].map { Self.take($0, of: "s", audios[$0]!) }
        let manifest = try await Self.seedRevisions(drive, earlier: SyncBlob(projects: [Self.song("s")], recordings: takes, savedByClientId: "a"),
                                                    current: SyncBlob(savedByClientId: "a"), audio: ["t1": audios["t1"]!])
        let device = try await makeHarness(oauthProvider: FakeOAuthProvider(), drive: drive)
        let revision = try #require(try await device.service.probeRevisions().last)
        try await device.service.recoverRevision(revision, modelContext: device.context)
        let song = BackupService.recoveredId(fileId: manifest.id, revisionId: revision.id, "s")
        var take = takes[1]
        take.id = BackupService.recoveredId(fileId: manifest.id, revisionId: revision.id, "t2")
        take.projectId = song
        func blob(at time: Int64) throws -> Data {
            take.uploadedAt = Date(millisecondsSince1970: time)
            return try SyncBlob(projects: [Self.song(song)], recordings: [take], savedByClientId: "b").encodedManifest()
        }
        let rewritten = drive.seedDuplicateManifest(try blob(at: 300), modifiedTime: "m0")
        drive.seedDuplicateManifest(try blob(at: 300), modifiedTime: "m1")
        drive.seedDuplicateManifest(try SyncBlob(deletions: [SyncDeletion(projectId: song, recordingId: take.id, fileName: take.fileName, deletedAt: 200)],
                                                 savedByClientId: "c").encodedManifest())
        let older = try blob(at: 100)
        var wrote = false
        drive.beforeDownload = {
            guard !wrote, drive.downloadAttempts.last == rewritten.id else { return }
            wrote = true
            drive.rewriteExtra(id: rewritten.id, content: older, modifiedTime: "zzz-rewritten")
        }

        drive.seedRecording(takes[1], content: audios["t2"]!)
        try await device.service.recoverRevision(revision, modelContext: device.context)
        let report = try #require(device.service.lastReport)
        #expect(wrote && report.recordingsDeletedSince == 1 && report.recoveredRecordings == 0)
    }

    /// The tombstone at 200 a take's ordering tests share, and a manifest listing the take at a time.
    private static func takeTombstone(_ take: SyncRecording, by client: String = "v") throws -> Data {
        try SyncBlob(deletions: [SyncDeletion(projectId: take.projectId, recordingId: take.id, fileName: take.fileName, deletedAt: 200)], savedByClientId: client).encodedManifest()
    }

    private static func listing(_ take: SyncRecording, at time: Int64, by client: String) throws -> Data {
        var take = take
        take.uploadedAt = Date(millisecondsSince1970: time)
        return try SyncBlob(projects: [Self.song(take.projectId)], recordings: [take], savedByClientId: client).encodedManifest()
    }

    /// Late take (the Apple twin of Android's): a kept duplicate still carries song p's
    /// deletion at 200; the main file holds p edited at 300, so p is active. A take of p
    /// recorded at 100 (a real time) then arrives late. The stale song tombstone still covers it.
    private static let lateSong = SyncSongProject(id: "p", title: "p", lyrics: "edited words", theme: "", updatedAt: Date(millisecondsSince1970: 300))

    @MainActor
    private static func seedLateTakeDrive(_ harness: BackupHarness) throws {
        harness.drive.seedDuplicateManifest(try SyncBlob(deletions: [SyncDeletion(projectId: "p", deletedAt: 200)], savedByClientId: "stale").encodedManifest())
        harness.drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(projects: [lateSong], savedByClientId: "current").encodedManifest())
        harness.context.insert(SongProject(id: "p", title: "p", lyrics: "edited words", updatedAt: lateSong.updatedAt))
        try harness.context.save()
    }

    private static func takeTombstoneTimes(_ written: SyncBlob, _ id: String) -> [Int64] {
        written.deletions.filter { $0.recordingId == id }.map(\.deletedAt)
    }

    @MainActor
    @Test func aLateTakeInAnotherDevicesManifestIsDroppedTombstonedAndItsDriveAudioDeletedByTheNextBackup() async throws {
        let harness = try await makeHarness()
        let drive = harness.drive
        try Self.seedLateTakeDrive(harness)
        try await harness.service.backupNow(modelContext: harness.context)
        // Precondition: the edit beat the deletion and the song tombstone is not rewritten.
        let first = try SyncBlob.decodeManifest(try #require(drive.content(named: SyncBlob.driveFileName)))
        #expect(first.projects.map(\.lyrics) == ["edited words"])
        #expect(!first.deletions.contains { $0.projectId == "p" })

        // A third device writes its manifest with the take (real time 100) and uploads the take's audio.
        let audio = Data("late take".utf8)
        var take = Self.take("late", of: "p", audio)
        take.uploadedAt = Date(millisecondsSince1970: 100)
        drive.seedDuplicateManifest(try SyncBlob(projects: [Self.lateSong], recordings: [take], savedByClientId: "third").encodedManifest(), modifiedTime: "c-third")
        drive.seedRecording(take, content: audio)
        #expect(drive.manifestCount == 3 && drive.objects(named: take.driveName) == 1)

        try await harness.service.backupNow(modelContext: harness.context)

        // The kept duplicate's song tombstone (200) beats the take (100): not listed, a per-take
        // tombstone at 200 is written, and that backup deletes the take's only Drive audio.
        let written = try SyncBlob.decodeManifest(try #require(drive.content(named: SyncBlob.driveFileName)))
        #expect(written.projects.map(\.lyrics) == ["edited words"])
        #expect(!written.recordings.contains { $0.id == take.id })
        #expect(Self.takeTombstoneTimes(written, take.id) == [200])
        #expect(!written.deletions.contains { $0.projectId == "p" && $0.recordingId == nil })
        #expect(drive.objects(named: take.driveName) == 0)

        // A fresh device restoring gets the song without the take.
        let fresh = try await makeHarness(oauthProvider: FakeOAuthProvider(), drive: drive)
        try await fresh.service.restoreNow(modelContext: fresh.context)
        #expect(try fresh.context.fetch(FetchDescriptor<SongProject>()).map(\.lyrics) == ["edited words"])
        #expect(try fresh.context.fetch(FetchDescriptor<Recording>()).isEmpty)
        #expect(fresh.audios("p").isEmpty)
    }

    @MainActor
    @Test func aLateLocalTakeIsNotUploadedIsTombstonedKeptOnBackupAndQuarantinedOnRestore() async throws {
        let harness = try await makeHarness()
        let drive = harness.drive
        try Self.seedLateTakeDrive(harness)
        // Recorded here at 100 (a real time) and never uploaded.
        let audio = Data("local take".utf8)
        try await harness.writeMemo(audio, projectId: "p", fileName: "take.m4a")
        let row = try #require(try harness.context.fetch(FetchDescriptor<Recording>()).first)
        row.recordedAt = Date(millisecondsSince1970: 100)
        row.uploadedAt = nil
        try harness.context.save()
        let id = row.id
        #expect(row.precedenceTime.epochMilliseconds == 100 && !row.precedenceRepaired)

        try await harness.service.backupNow(modelContext: harness.context)

        // Back up: not listed, a per-take tombstone at 200, never uploaded; this device's file and row stay.
        let written = try SyncBlob.decodeManifest(try #require(drive.content(named: SyncBlob.driveFileName)))
        #expect(written.projects.map(\.lyrics) == ["edited words"])
        #expect(!written.recordings.contains { $0.id == id })
        #expect(Self.takeTombstoneTimes(written, id) == [200])
        #expect(drive.uploads(named: RecordingBackupManifest.driveName(recordingId: id)) == 0)
        #expect(harness.audios("p") == [audio])
        #expect(try harness.context.fetch(FetchDescriptor<Recording>()).map(\.id) == [id])

        try await harness.service.restoreNow(modelContext: harness.context)

        // Restore: the row goes and the bytes move to quarantine (kept on the device, not in Drive).
        #expect(harness.audios("p").isEmpty)
        #expect(try harness.context.fetch(FetchDescriptor<Recording>()).isEmpty)
        #expect(quarantined(harness) == [audio])
        #expect(try harness.context.fetch(FetchDescriptor<SongProject>()).map(\.lyrics) == ["edited words"])
        #expect(drive.uploads(named: RecordingBackupManifest.driveName(recordingId: id)) == 0)
        #expect(drive.objects(named: RecordingBackupManifest.driveName(recordingId: id)) == 0)
    }

    /// Files F1, F2 (oldest first) record a take at 100 and 300, so the first look writes
    /// it at 300. Before the next look F2 is rewritten to a tombstone for it at 200 and F1
    /// to an empty library, F2 now listed first. Neither earlier content is held any more;
    /// the 300 copy, read from the newer file, still stands: the take and its audio stay.
    @MainActor
    @Test func contentNoFileHoldsKeepsTheOrderOfTheFilesItWasReadFrom() async throws {
        let harness = try await makeHarness()
        let drive = harness.drive
        let audio = Data("take".utf8)
        let take = Self.take("t", of: "s", audio)
        let f1 = drive.seedDuplicateManifest(try Self.listing(take, at: 100, by: "y"), modifiedTime: "c-1")
        let f2 = drive.seedDuplicateManifest(try Self.listing(take, at: 300, by: "z"), modifiedTime: "c-2")
        drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(projects: [Self.song("s")], savedByClientId: "x").encodedManifest())
        drive.seedRecording(take, content: audio)
        let main = try #require(try await drive.findFile(named: SyncBlob.driveFileName, accessToken: ""))
        let empty = try SyncBlob(projects: [Self.song("s")], savedByClientId: "y").encodedManifest()
        let tombstone = try Self.takeTombstone(take)
        var wrote = false
        drive.beforeDownload = {
            // The newest file's first read ends the first look; both others change after it.
            guard !wrote, drive.downloadAttempts.last == main.id else { return }
            wrote = true
            drive.rewriteExtra(id: f2.id, content: tombstone, modifiedTime: "c-3")
            drive.rewriteExtra(id: f1.id, content: empty, modifiedTime: "c-4")
        }

        try await harness.service.backupNow(modelContext: harness.context)
        let written = try SyncBlob.decodeManifest(try #require(drive.content(named: SyncBlob.driveFileName)))
        #expect(wrote && written.recordings.map(\.uploadedAt.epochMilliseconds) == [300])
        #expect(drive.content(named: take.driveName) == audio, "the take's audio is not deleted")
    }

    /// Files (oldest first) hold an empty library, the take at 300, the take at 100 and a
    /// tombstone for it at 200. In the second look the empty file is rewritten, between the
    /// listing and its download, to a byte-identical copy of the 300 manifest and becomes
    /// the newest of those files (the main file, which the run writes, stays newest): that
    /// content now ranks there, so the take and its audio stay.
    @MainActor
    @Test func knownContentRewrittenIntoANewerFileRanksThere() async throws {
        let harness = try await makeHarness()
        let drive = harness.drive
        let audio = Data("take".utf8)
        let take = Self.take("t", of: "s", audio)
        let at300 = try Self.listing(take, at: 300, by: "y")
        let first = drive.seedDuplicateManifest(try SyncBlob(projects: [Self.song("s")], savedByClientId: "w").encodedManifest(), modifiedTime: "c-0")
        drive.seedDuplicateManifest(at300, modifiedTime: "c-1")
        drive.seedDuplicateManifest(try Self.listing(take, at: 100, by: "z"), modifiedTime: "c-2")
        drive.seedDuplicateManifest(try Self.takeTombstone(take), modifiedTime: "c-3")
        drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(projects: [Self.song("s")], savedByClientId: "x").encodedManifest())
        drive.seedRecording(take, content: audio)
        var reads = 0
        drive.beforeDownload = {
            guard drive.downloadAttempts.last == first.id else { return }
            reads += 1
            if reads == 2 { drive.rewriteExtra(id: first.id, content: at300, modifiedTime: "d-newest") }
        }

        try await harness.service.backupNow(modelContext: harness.context)
        let written = try SyncBlob.decodeManifest(try #require(drive.content(named: SyncBlob.driveFileName)))
        #expect(reads >= 2 && written.recordings.map(\.uploadedAt.epochMilliseconds) == [300])
        #expect(drive.content(named: take.driveName) == audio, "the take's audio is not deleted")
    }

    /// No file changes during the run: an older kept file lists a take at 300, the newest at
    /// 100, and this device holds a tombstone for it at 200. The older file is never
    /// rewritten and still lists the take, so its audio is not deleted. Control: when every
    /// file lists it at 100, the tombstone wins and the audio is deleted.
    @MainActor
    @Test(arguments: [Int64(300), 100])
    func aKeptFileStillListingATakeKeepsItsAudio(olderFileTime: Int64) async throws {
        let harness = try await makeHarness()
        let drive = harness.drive
        let audio = Data("take".utf8)
        let take = Self.take("t", of: "s", audio)
        drive.seedDuplicateManifest(try Self.listing(take, at: olderFileTime, by: "y"), modifiedTime: "c-1")
        drive.seed(name: SyncBlob.driveFileName, content: try Self.listing(take, at: 100, by: "x"))
        drive.seedRecording(take, content: audio)
        harness.context.insert(SyncRecordingDeletion(projectId: "s", recordingId: "t", fileName: take.fileName, deletedAt: 200))

        try await harness.service.backupNow(modelContext: harness.context)
        let written = try SyncBlob.decodeManifest(try #require(drive.content(named: SyncBlob.driveFileName)))
        if olderFileTime == 300 {
            #expect(drive.content(named: take.driveName) == audio, "a kept file still lists the take: its audio is not deleted")
        } else {
            #expect(written.recordings.isEmpty && drive.content(named: take.driveName) == nil, "control: the tombstone wins and the audio is deleted")
        }
    }

    /// A kept file F holds X (the take at 100) and is rewritten to Y (at 300); a later look
    /// reads X, byte-identical, written to another kept file G after F's Y, while no other
    /// file lists the take; then every file holds only the tombstone at 200. The run saw the
    /// take at 300, so its audio stays. The manifest still drops it: gather takes the later
    /// input between two recorded times, and G's X is the later write here.
    @MainActor
    @Test func contentReadAgainInAnotherFileDoesNotOutrankALaterWrite() async throws {
        let harness = try await makeHarness()
        let drive = harness.drive
        let audio = Data("take".utf8)
        let take = Self.take("t", of: "s", audio)
        let x = try Self.listing(take, at: 100, by: "y")
        let y = try Self.listing(take, at: 300, by: "y")
        let tombstone = try Self.takeTombstone(take)
        let g = drive.seedDuplicateManifest(try SyncBlob(projects: [Self.song("s")], savedByClientId: "w").encodedManifest(), modifiedTime: "c-0")
        let f = drive.seedDuplicateManifest(x, modifiedTime: "c-1")
        let h = drive.seedDuplicateManifest(tombstone, modifiedTime: "d-0")
        drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(projects: [Self.song("s")], savedByClientId: "x").encodedManifest())
        drive.seedRecording(take, content: audio)
        var reads: [String: Int] = [:]
        drive.beforeDownload = {
            guard let id = drive.downloadAttempts.last, [f.id, h.id].contains(id) else { return }
            reads[id, default: 0] += 1
            switch (id, reads[id]!) {
            case (f.id, 2): // second look: X becomes Y here, and X is written to G
                drive.rewriteExtra(id: f.id, content: y, modifiedTime: "c-2")
                drive.rewriteExtra(id: g.id, content: x, modifiedTime: "c-3")
            case (f.id, 3): // third look: F drops the take before G's X is read
                drive.rewriteExtra(id: f.id, content: tombstone, modifiedTime: "c-4")
            case (h.id, 3): // after G's X is read: G holds only the tombstone too
                drive.rewriteExtra(id: g.id, content: tombstone, modifiedTime: "c-5")
            default: break
            }
        }

        try await harness.service.backupNow(modelContext: harness.context)
        let written = try SyncBlob.decodeManifest(try #require(drive.content(named: SyncBlob.driveFileName)))
        #expect(reads[h.id, default: 0] >= 3)
        withKnownIssue("SyncMerger.gather takes the later input between two recorded times, not the newer time (shared spec follow-up)") {
            #expect(written.recordings.map(\.uploadedAt.epochMilliseconds) == [300])
        }
        #expect(drive.content(named: take.driveName) == audio, "the take's audio is not deleted")
    }

    /// File A holds X (the take at 100). The next look first sees two new files, in order B
    /// with Y (at 300) and C with a byte-identical copy of X. Then all three are rewritten to
    /// hold only the tombstone at 200. Y was the later write, so the take and its audio stay.
    @MainActor
    @Test func aNewFileHoldingKnownContentDoesNotOutrankALaterWrite() async throws {
        let harness = try await makeHarness()
        let drive = harness.drive
        let audio = Data("take".utf8)
        let take = Self.take("t", of: "s", audio)
        let x = try Self.listing(take, at: 100, by: "y")
        let y = try Self.listing(take, at: 300, by: "z")
        let tombstone = try Self.takeTombstone(take)
        let a = drive.seedDuplicateManifest(x, modifiedTime: "c-0")
        drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(projects: [Self.song("s")], savedByClientId: "x").encodedManifest())
        drive.seedRecording(take, content: audio)
        var reads = 0
        var added: [DriveAppDataFile] = []
        drive.beforeDownload = {
            guard drive.downloadAttempts.last == a.id else { return }
            reads += 1
            if reads == 1 {
                added = [drive.seedDuplicateManifest(y, modifiedTime: "c-1"), drive.seedDuplicateManifest(x, modifiedTime: "c-2")]
            }
            if reads == 3 {
                for (index, file) in ([a] + added).enumerated() { drive.rewriteExtra(id: file.id, content: tombstone, modifiedTime: "c-\(3 + index)") }
            }
        }

        try await harness.service.backupNow(modelContext: harness.context)
        let written = try SyncBlob.decodeManifest(try #require(drive.content(named: SyncBlob.driveFileName)))
        #expect(reads >= 3 && written.recordings.map(\.uploadedAt.epochMilliseconds) == [300])
        #expect(drive.content(named: take.driveName) == audio, "the take's audio is not deleted")
    }

    /// Words a kept file holds only in a look that is then superseded (the file changes
    /// before the next look), and different words only in a conflicting read-back, both
    /// reach the manifest finally written and verified (A14).
    @MainActor
    @Test func wordsSeenOnlyInASupersededLookOrAConflictingReadBackAreWritten() async throws {
        let harness = try await makeHarness()
        let drive = harness.drive
        drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(projects: [Self.song("s")], savedByClientId: "x").encodedManifest())
        let sibling = drive.seedDuplicateManifest(try SyncBlob(projects: [Self.song("s"), Self.song("t1", "seen in one look")], savedByClientId: "y").encodedManifest(),
                                                  modifiedTime: "c-0")
        drive.concurrentWrites = [try SyncBlob(projects: [Self.song("s"), Self.song("t2", "seen in a read-back")], savedByClientId: "z").encodedManifest()]
        let without = try SyncBlob(projects: [Self.song("s")], savedByClientId: "y").encodedManifest()
        var reads = 0
        drive.beforeDownload = {
            guard drive.downloadAttempts.last == sibling.id else { return }
            reads += 1
            if reads == 2 { drive.rewriteExtra(id: sibling.id, content: without, modifiedTime: "c-1") }
        }

        try await harness.service.backupNow(modelContext: harness.context)
        let written = try SyncBlob.decodeManifest(try #require(drive.content(named: SyncBlob.driveFileName)))
        let lyrics = Dictionary(written.projects.map { ($0.id, $0.lyrics) }) { first, _ in first }
        #expect(reads >= 2 && drive.concurrentWrites.isEmpty)
        #expect(lyrics["t1"] == "seen in one look" && lyrics["t2"] == "seen in a read-back")
    }

    /// A cleanup that failed left proof that the take (at 100) is covered by a tombstone at
    /// 200. The next run sees a kept file still listing it at 300: that vetoes the delete
    /// and clears the proof, so a relaunch that sees only the tombstone keeps the audio.
    @MainActor
    @Test func aVetoClearsOlderProofSoALaterRunKeepsTheAudio() async throws {
        let harness = try await makeHarness()
        let drive = harness.drive
        let audio = Data("take".utf8)
        let take = Self.take("t", of: "s", audio)
        let tombstone = try Self.takeTombstone(take)
        harness.context.insert(SyncRecordingDeletion(projectId: "s", recordingId: "t", fileName: take.fileName, deletedAt: 200))
        try harness.context.save()
        drive.seed(name: SyncBlob.driveFileName, content: try Self.listing(take, at: 100, by: "x"))
        drive.seedRecording(take, content: audio)
        drive.failNextDelete(named: take.driveName)
        await #expect(throws: BackupError.self) { try await harness.service.backupNow(modelContext: harness.context) }
        #expect(harness.defaults.data(forKey: "backup-proven-covered-recordings") != nil, "the proof was persisted before the failed delete")

        let older = drive.seedDuplicateManifest(try Self.listing(take, at: 300, by: "y"), modifiedTime: "c-1")
        let newer = drive.seedDuplicateManifest(try Self.listing(take, at: 100, by: "z"), modifiedTime: "zzz-newer")
        try await harness.service.backupNow(modelContext: harness.context)
        #expect(drive.content(named: take.driveName) == audio, "a kept file lists the take at 300: the delete is vetoed")

        drive.rewriteExtra(id: older.id, content: tombstone, modifiedTime: "zzz-1")
        drive.rewriteExtra(id: newer.id, content: tombstone, modifiedTime: "zzz-2")
        let relaunched = try await harness.reopened()
        try await relaunched.service.backupNow(modelContext: relaunched.context)
        #expect(drive.content(named: take.driveName) == audio, "the veto cleared the older proof: nothing authorizes the delete")
    }

    /// The main file lists the take at 100 and this device holds its tombstone at 200, so
    /// the run writes it deleted. While the written file is read back, an older kept file
    /// is rewritten to list the take at 300: the look after the write sees it, so the
    /// audio stays. Two recorded times are not reported as a repaired time.
    @MainActor
    @Test func aListingWrittenDuringTheReadBackKeepsTheAudio() async throws {
        let harness = try await makeHarness()
        let drive = harness.drive
        let audio = Data("take".utf8)
        let take = Self.take("t", of: "s", audio)
        harness.context.insert(SyncRecordingDeletion(projectId: "s", recordingId: "t", fileName: take.fileName, deletedAt: 200))
        try harness.context.save()
        let seeded = try Self.listing(take, at: 100, by: "x")
        drive.seed(name: SyncBlob.driveFileName, content: seeded)
        let older = drive.seedDuplicateManifest(try SyncBlob(projects: [Self.song("s")], savedByClientId: "y").encodedManifest(), modifiedTime: "c-1")
        drive.seedRecording(take, content: audio)
        let main = try #require(try await drive.findFile(named: SyncBlob.driveFileName, accessToken: ""))
        let later = try Self.listing(take, at: 300, by: "y")
        var wrote = false
        drive.beforeDownload = {
            // The main file holds the written manifest only once the run has written it.
            guard !wrote, drive.downloadAttempts.last == main.id, drive.content(named: SyncBlob.driveFileName) != seeded else { return }
            wrote = true
            drive.rewriteExtra(id: older.id, content: later, modifiedTime: "c-2")
        }

        try await harness.service.backupNow(modelContext: harness.context)
        #expect(wrote)
        #expect(drive.content(named: take.driveName) == audio, "a listing seen after the write keeps the audio")
        #expect(harness.service.lastReport?.deferredRepairedCleanup.contains(take.fileName) == false,
                "a veto between two recorded times is not reported as a repaired time")
    }

    /// A kept file holds a tombstone for the take at 200 and the main file lists it at 100.
    /// While the run reads Drive, the take is restored here at 300: the candidate sees that
    /// copy before it takes Drive's time onto the row, so the audio stays.
    @MainActor
    @Test func aRecordingRestoredHereDuringTheReadKeepsItsAudio() async throws {
        let harness = try await makeHarness()
        let drive = harness.drive
        let audio = Data("take".utf8)
        let take = Self.take("t", of: "s", audio)
        harness.context.insert(SongProject(id: "s", title: "s", updatedAt: Date(timeIntervalSince1970: 1)))
        try harness.context.save()
        drive.seedDuplicateManifest(try Self.takeTombstone(take), modifiedTime: "c-1")
        drive.seed(name: SyncBlob.driveFileName, content: try Self.listing(take, at: 100, by: "x"))
        drive.seedRecording(take, content: audio)
        let main = try #require(try await drive.findFile(named: SyncBlob.driveFileName, accessToken: ""))
        var restored = false
        drive.duringDownload = { id in
            guard !restored, id == main.id else { return }
            restored = true
            var here = take
            here.uploadedAt = Date(millisecondsSince1970: 300)
            _ = try harness.service.library.commitRestored(audio, entry: here, origin: .restored, context: harness.context)
        }

        try await harness.service.backupNow(modelContext: harness.context)
        #expect(restored)
        #expect(try harness.context.fetch(FetchDescriptor<Recording>()).contains { $0.id == take.id }, "the take is held here")
        #expect(drive.content(named: take.driveName) == audio, "the copy restored here at 300 keeps the audio")
    }

    /// A failed delete left proof at 100 for take b. The next run sees b at 300 in an older
    /// kept file (the main file still lists it at 100, so it is not written) and fails to
    /// delete take a, which sorts first: b's proof is still cleared, so a relaunch that sees
    /// neither listing keeps b's audio.
    @MainActor
    @Test func aVetoBehindAFailedDeleteStillClearsTheProof() async throws {
        let harness = try await makeHarness()
        let drive = harness.drive
        let (audioA, audioB) = (Data("take a".utf8), Data("take b".utf8))
        let (a, b) = (Self.take("a", of: "s", audioA), Self.take("b", of: "s", audioB))
        for take in [a, b] { harness.context.insert(SyncRecordingDeletion(projectId: "s", recordingId: take.id, fileName: take.fileName, deletedAt: 200)) }
        try harness.context.save()
        drive.seed(name: SyncBlob.driveFileName, content: try Self.listing(b, at: 100, by: "x"))
        drive.seedRecording(b, content: audioB)
        drive.failNextDelete(named: b.driveName)
        await #expect(throws: BackupError.self) { try await harness.service.backupNow(modelContext: harness.context) }
        #expect(harness.defaults.data(forKey: "backup-proven-covered-recordings") != nil, "b's proof was persisted before the failed delete")

        let empty = try SyncBlob(projects: [Self.song("s")], savedByClientId: "y").encodedManifest()
        let keptB = drive.seedDuplicateManifest(try Self.listing(b, at: 300, by: "y"), modifiedTime: "c-1")
        let keptA = drive.seedDuplicateManifest(try Self.listing(a, at: 100, by: "z"), modifiedTime: "c-2")
        drive.seed(name: SyncBlob.driveFileName, content: try Self.listing(b, at: 100, by: "x"))
        drive.seedRecording(a, content: audioA)
        drive.failNextDelete(named: a.driveName)
        await #expect(throws: BackupError.self) { try await harness.service.backupNow(modelContext: harness.context) }
        #expect(drive.content(named: b.driveName) == audioB, "b is listed at 300: its delete is vetoed")

        drive.rewriteExtra(id: keptB.id, content: empty, modifiedTime: "d-1")
        drive.rewriteExtra(id: keptA.id, content: empty, modifiedTime: "d-2")
        drive.seed(name: SyncBlob.driveFileName, content: empty)
        let relaunched = try await harness.reopened()
        try await relaunched.service.backupNow(modelContext: relaunched.context)
        #expect(drive.content(named: b.driveName) == audioB, "the veto cleared b's proof before a's delete failed")
    }

    /// A failed delete left proof at 100 for the take. In the next run an older kept file is
    /// rewritten to list it at 300 while the written manifest is read back, and the look after
    /// the write reads that file, then fails on the main file. The run still completes and the
    /// 300 entry it read clears the proof, so a relaunch that sees no listing keeps the audio.
    @MainActor
    @Test func aFailedLookAfterTheWriteStillClearsTheProof() async throws {
        let harness = try await makeHarness()
        let drive = harness.drive
        let audio = Data("take".utf8)
        let take = Self.take("t", of: "s", audio)
        harness.context.insert(SyncRecordingDeletion(projectId: "s", recordingId: "t", fileName: take.fileName, deletedAt: 200))
        try harness.context.save()
        drive.seed(name: SyncBlob.driveFileName, content: try Self.listing(take, at: 100, by: "x"))
        drive.seedRecording(take, content: audio)
        drive.failNextDelete(named: take.driveName)
        await #expect(throws: BackupError.self) { try await harness.service.backupNow(modelContext: harness.context) }

        let empty = try SyncBlob(projects: [Self.song("s")], savedByClientId: "y").encodedManifest()
        let kept = drive.seedDuplicateManifest(empty, modifiedTime: "c-1")
        let main = try #require(try await drive.findFile(named: SyncBlob.driveFileName, accessToken: ""))
        let writes = drive.uploads(named: SyncBlob.driveFileName)
        let later = try Self.listing(take, at: 300, by: "y")
        var stage = 0
        drive.beforeDownload = {
            guard let id = drive.downloadAttempts.last else { return }
            if stage == 0, id == main.id, drive.uploads(named: SyncBlob.driveFileName) > writes {
                stage = 1  // the read-back of the written manifest
                drive.rewriteExtra(id: kept.id, content: later, modifiedTime: "c-2")
            } else if stage == 1, id == kept.id {
                stage = 2  // the look after the write: the kept file is read, the main file fails
                drive.downloadFailures[main.id] = .invalidResponse
            }
        }
        try await harness.service.backupNow(modelContext: harness.context)
        #expect(stage == 2)
        #expect(drive.content(named: take.driveName) == audio)

        drive.beforeDownload = nil
        drive.rewriteExtra(id: kept.id, content: empty, modifiedTime: "c-3")
        let relaunched = try await harness.reopened()
        try await relaunched.service.backupNow(modelContext: relaunched.context)
        #expect(drive.content(named: take.driveName) == audio, "the 300 entry read before the failure cleared the proof")
    }

    /// A failed delete left proof at 100 for take X. The next run reads X at 300 in an older
    /// kept file, but another take Y with the same id at 100, read last, is the winner it
    /// gathers: X's object is reported as a conflict and kept, and the 300 entry still clears
    /// its proof, so a relaunch that sees neither listing keeps X's audio.
    @MainActor
    @Test func aConflictingWinnerStillClearsContradictedProof() async throws {
        let harness = try await makeHarness()
        let drive = harness.drive
        let (audioX, audioY) = (Data("take x".utf8), Data("take y".utf8))
        let (x, y) = (Self.take("t", of: "s", audioX), Self.take("t", of: "s", audioY))
        harness.context.insert(SyncRecordingDeletion(projectId: "s", recordingId: "t", fileName: x.fileName, deletedAt: 200))
        try harness.context.save()
        drive.seed(name: SyncBlob.driveFileName, content: try Self.listing(x, at: 100, by: "x"))
        drive.seedRecording(x, content: audioX)
        drive.failNextDelete(named: x.driveName)
        await #expect(throws: BackupError.self) { try await harness.service.backupNow(modelContext: harness.context) }

        let empty = try SyncBlob(projects: [Self.song("s")], savedByClientId: "y").encodedManifest()
        let keptX = drive.seedDuplicateManifest(try Self.listing(x, at: 300, by: "y"), modifiedTime: "c-1")
        // Sorts after the main file, so it is the last input and its Y wins the gather.
        let keptY = drive.seedDuplicateManifest(try Self.listing(y, at: 100, by: "z"), modifiedTime: "zzz-1")
        try await harness.service.backupNow(modelContext: harness.context)
        #expect(harness.service.lastReport?.conflictingDriveObjects == [x.driveName], "X differs from the gathered winner")
        #expect(drive.content(named: x.driveName) == audioX)

        drive.rewriteExtra(id: keptX.id, content: empty, modifiedTime: "c-2")
        drive.rewriteExtra(id: keptY.id, content: empty, modifiedTime: "zzz-2")
        let relaunched = try await harness.reopened()
        try await relaunched.service.backupNow(modelContext: relaunched.context)
        #expect(drive.content(named: x.driveName) == audioX, "the 300 entry cleared X's proof though X conflicted")
    }

    /// A failed delete left proof at 100 for the take. The next run reads it with no time
    /// (repaired) in a kept file, and another kept file changes while the written manifest is
    /// read back, so nothing is deleted: the repaired proof still replaces the one at 100,
    /// so a relaunch that no longer sees the listing keeps the audio.
    @MainActor
    @Test func aRepairedListingWithDeletingOffReplacesOlderProof() async throws {
        let harness = try await makeHarness()
        let drive = harness.drive
        let audio = Data("take".utf8)
        let take = Self.take("t", of: "s", audio)
        harness.context.insert(SyncRecordingDeletion(projectId: "s", recordingId: "t", fileName: take.fileName, deletedAt: 200))
        try harness.context.save()
        drive.seed(name: SyncBlob.driveFileName, content: try Self.listing(take, at: 100, by: "x"))
        drive.seedRecording(take, content: audio)
        drive.failNextDelete(named: take.driveName)
        await #expect(throws: BackupError.self) { try await harness.service.backupNow(modelContext: harness.context) }

        let empty = try SyncBlob(projects: [Self.song("s")], savedByClientId: "y").encodedManifest()
        let repaired = drive.seedDuplicateManifest(try Self.listing(take, at: 0, by: "y"), modifiedTime: "c-1")
        let other = drive.seedDuplicateManifest(empty, modifiedTime: "c-2")
        let main = try #require(try await drive.findFile(named: SyncBlob.driveFileName, accessToken: ""))
        let writes = drive.uploads(named: SyncBlob.driveFileName)
        var changed = false
        drive.beforeDownload = {
            // The read-back of the written manifest: the look after the write differs.
            guard !changed, drive.downloadAttempts.last == main.id, drive.uploads(named: SyncBlob.driveFileName) > writes else { return }
            changed = true
            drive.rewriteExtra(id: other.id, content: empty, modifiedTime: "c-3")
        }
        try await harness.service.backupNow(modelContext: harness.context)
        #expect(changed)
        #expect(drive.content(named: take.driveName) == audio)

        drive.beforeDownload = nil
        drive.rewriteExtra(id: repaired.id, content: empty, modifiedTime: "c-4")
        let relaunched = try await harness.reopened()
        try await relaunched.service.backupNow(modelContext: relaunched.context)
        #expect(drive.content(named: take.driveName) == audio, "the repaired proof replaced the one at 100")
    }

    /// As in the failed look above, but the look after the write is stopped: after it reads the
    /// kept file listing the take at 300, the main file's download is cancelled. The run throws
    /// the cancellation, and the 300 entry still clears the proof, so a relaunch keeps the audio.
    @MainActor
    @Test func aCancelledLookAfterTheWriteStillClearsTheProof() async throws {
        let harness = try await makeHarness()
        let drive = harness.drive
        let audio = Data("take".utf8)
        let take = Self.take("t", of: "s", audio)
        harness.context.insert(SyncRecordingDeletion(projectId: "s", recordingId: "t", fileName: take.fileName, deletedAt: 200))
        try harness.context.save()
        drive.seed(name: SyncBlob.driveFileName, content: try Self.listing(take, at: 100, by: "x"))
        drive.seedRecording(take, content: audio)
        drive.failNextDelete(named: take.driveName)
        await #expect(throws: BackupError.self) { try await harness.service.backupNow(modelContext: harness.context) }

        let empty = try SyncBlob(projects: [Self.song("s")], savedByClientId: "y").encodedManifest()
        let kept = drive.seedDuplicateManifest(empty, modifiedTime: "c-1")
        let main = try #require(try await drive.findFile(named: SyncBlob.driveFileName, accessToken: ""))
        let writes = drive.uploads(named: SyncBlob.driveFileName)
        let later = try Self.listing(take, at: 300, by: "y")
        var stage = 0
        var task: Task<Void, Error>?
        drive.duringDownload = { id in
            if stage == 0, id == main.id, drive.uploads(named: SyncBlob.driveFileName) > writes {
                stage = 1  // the read-back of the written manifest
                drive.rewriteExtra(id: kept.id, content: later, modifiedTime: "c-2")
            } else if stage == 1, id == kept.id {
                stage = 2  // the look after the write reads the kept file, then is stopped
                task?.cancel()
            } else if stage == 2, id == main.id {
                stage = 3  // a cancelled Drive request surfaces as CancellationError
                throw CancellationError()
            }
        }
        task = Task { @MainActor in try await harness.service.backupNow(modelContext: harness.context) }
        await #expect(throws: CancellationError.self) { try await task!.value }
        #expect(stage == 3)
        #expect(drive.content(named: take.driveName) == audio)

        drive.duringDownload = nil
        drive.rewriteExtra(id: kept.id, content: empty, modifiedTime: "c-3")
        let relaunched = try await harness.reopened()
        try await relaunched.service.backupNow(modelContext: relaunched.context)
        #expect(drive.content(named: take.driveName) == audio, "the 300 entry read before the stop cleared the proof")
    }

    /// The proof invariant: a failed delete left proof at 100 for take X. The next run reads
    /// evidence against it in a kept file (X at 300, X with no time, or X at 100 under another
    /// song the tombstone does not name) and ends one of several
    /// ways: completing with another take of the same id as the gathered winner, a failed or a
    /// stopped look after the write, or a failed first look before any write. However it ends,
    /// a relaunch that sees no listing keeps X's audio.
    @MainActor
    @Test(arguments: ["at 300", "repaired", "at 100 under another song"], ["conflicting winner", "failed look after the write", "stopped look after the write", "failed look before the write"])
    func evidenceAgainstProofOutlivesEveryExit(evidence: String, exit: String) async throws {
        let harness = try await makeHarness()
        let drive = harness.drive
        let (audio, audioY) = (Data("take x".utf8), Data("take y".utf8))
        let take = Self.take("t", of: "s", audio)
        harness.context.insert(SyncRecordingDeletion(projectId: "s", recordingId: "t", fileName: take.fileName, deletedAt: 200))
        try harness.context.save()
        drive.seed(name: SyncBlob.driveFileName, content: try Self.listing(take, at: 100, by: "x"))
        drive.seedRecording(take, content: audio)
        drive.failNextDelete(named: take.driveName)
        await #expect(throws: BackupError.self) { try await harness.service.backupNow(modelContext: harness.context) }

        let empty = try SyncBlob(projects: [Self.song("s")], savedByClientId: "y").encodedManifest()
        let against = evidence == "at 100 under another song"
            ? try Self.listing(Self.take("t", of: "s2", audio), at: 100, by: "y")
            : try Self.listing(take, at: evidence == "at 300" ? 300 : 0, by: "y")
        let main = try #require(try await drive.findFile(named: SyncBlob.driveFileName, accessToken: ""))
        let writes = drive.uploads(named: SyncBlob.driveFileName)
        var kept: [DriveAppDataFile] = []
        var stage = 0
        var task: Task<Void, Error>?
        switch exit {
        case "conflicting winner":
            kept.append(drive.seedDuplicateManifest(against, modifiedTime: "c-1"))
            // Read after the main file, so its take Y (same id, other audio) is gathered.
            kept.append(drive.seedDuplicateManifest(try Self.listing(Self.take("t", of: "s", audioY), at: 100, by: "z"), modifiedTime: "zzz-1"))
        case "failed look before the write":
            kept.append(drive.seedDuplicateManifest(against, modifiedTime: "c-1"))
            drive.downloadFailures[main.id] = .invalidResponse  // read after the kept file
        default:
            kept.append(drive.seedDuplicateManifest(empty, modifiedTime: "c-1"))
            drive.duringDownload = { id in
                if stage == 0, id == main.id, drive.uploads(named: SyncBlob.driveFileName) > writes {
                    stage = 1  // the read-back of the written manifest
                    drive.rewriteExtra(id: kept[0].id, content: against, modifiedTime: "c-2")
                } else if stage == 1, id == kept[0].id {
                    stage = 2  // the look after the write reads the kept file, then the main file fails
                    if exit == "failed look after the write" {
                        drive.downloadFailures[main.id] = .invalidResponse
                    } else {
                        task?.cancel()
                    }
                } else if stage == 2, id == main.id, exit == "stopped look after the write" {
                    stage = 3
                    throw CancellationError()
                }
            }
        }
        task = Task { @MainActor in try await harness.service.backupNow(modelContext: harness.context) }
        switch exit {
        case "conflicting winner":
            try await task!.value
            #expect(harness.service.lastReport?.conflictingDriveObjects == [take.driveName])
        case "failed look before the write":
            await #expect(throws: BackupError.self) { try await task!.value }
            #expect(drive.uploads(named: SyncBlob.driveFileName) == writes, "nothing was written")
        case "failed look after the write":
            try await task!.value
            #expect(stage == 2)
        default:
            await #expect(throws: CancellationError.self) { try await task!.value }
            #expect(stage == 3)
        }
        #expect(drive.content(named: take.driveName) == audio)

        drive.duringDownload = nil
        for (index, file) in kept.enumerated() { drive.rewriteExtra(id: file.id, content: empty, modifiedTime: "e-\(index)") }
        drive.seed(name: SyncBlob.driveFileName, content: empty)
        let relaunched = try await harness.reopened()
        try await relaunched.service.backupNow(modelContext: relaunched.context)
        #expect(drive.content(named: take.driveName) == audio, "the evidence read in the run cleared or replaced the proof")
    }

    /// The first-run probe counts the backup resolved across every manifest file:
    /// an empty first file does not hide another's songs, and a stale one does not
    /// report songs another file deleted.
    @MainActor
    @Test(arguments: ["empty", "stale"])
    func theFirstRunSummaryCountsTheResolvedBackupAcrossEveryFile(_ first: String) async throws {
        let harness = try await makeHarness()
        let deletedLater = Date(timeIntervalSince1970: 1_700_000_100).epochMilliseconds
        if first == "empty" {
            harness.drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(savedByClientId: "x").encodedManifest())
            harness.drive.seedDuplicateManifest(try SyncBlob(projects: [Self.song("x"), Self.song("y")], savedByClientId: "y").encodedManifest())
        } else {
            harness.drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(projects: [Self.song("x"), Self.song("y")], savedByClientId: "x").encodedManifest())
            harness.drive.seedDuplicateManifest(try SyncBlob(projects: [Self.song("z")], deletions: ["x", "y"].map { SyncDeletion(projectId: $0, deletedAt: deletedLater) },
                                                             savedByClientId: "y").encodedManifest())
        }
        let summary = try #require(try await harness.service.remoteBackupSummary())
        #expect(summary.songs == (first == "empty" ? 2 : 1))
    }

    /// Migration checks the file it wrote and verified, by id, though a kept
    /// duplicate is listed first.
    @MainActor
    @Test func migrationCompletesWhenAKeptDuplicateIsListedFirst() async throws {
        let harness = try await makeHarness()
        harness.secrets.setString(passphrase, for: "drive-sync-passphrase")
        try harness.seedLegacyBackup(audio: Data([3, 3]))
        harness.drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(savedByClientId: "x").encodedManifest())
        harness.drive.seedDuplicateManifest(try SyncBlob(savedByClientId: "y").encodedManifest())

        try await harness.service.backupNow(modelContext: harness.context)

        #expect(harness.service.lastReport?.migratedLegacyBackup == true)
        #expect(harness.drive.content(named: LegacySyncBlob.driveFileName) == nil && harness.drive.manifestCount == 2)
    }

    @MainActor
    @Test func driveListingFollowsEveryPage() async throws {
        PagingURLProtocol.reset()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [PagingURLProtocol.self]
        let client = RealDriveAppDataClient(session: URLSession(configuration: configuration))

        let files = try await client.listFiles(prefix: "rec_", accessToken: "token")

        #expect(files.map(\.name) == ["rec_a_1.m4a", "rec_b_2.m4a"])
        #expect(PagingURLProtocol.pageTokens == [nil, "page-2"])
    }

    @MainActor
    @Test func aFileThatAppearsWhileARestoreDownloadsIsKept() async throws {
        let harness = try await makeHarness()
        let remote = Data([4, 4, 4])
        let entry = SyncRecording(projectId: "song", fileName: "take.m4a", bytes: 3, sha256: RecordingBackupManifest.sha256Hex(remote))
        harness.drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(
            projects: [SyncSongProject(id: "song", title: "Song", lyrics: "", theme: "", updatedAt: Date(timeIntervalSince1970: 1))],
            recordings: [entry]
        ).encodedManifest())
        harness.drive.seed(name: entry.driveName, content: remote)
        let local = Data([7, 7])
        // Planned as missing; the writer records a take with that name before the download lands.
        harness.drive.afterManifestWrite = { try harness.writeFile(local, projectId: "song", fileName: "take.m4a") }
        // A file left staged by an interrupted restore is cleared when the next restore starts.
        let staging = RecordingFiles.stagingRoot(for: harness.memosRoot)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        try Data([9]).write(to: staging.appendingPathComponent("left-over.partial"))

        try await harness.service.restoreNow(modelContext: harness.context)

        // Both are kept, each under its own id.
        #expect(try Data(contentsOf: harness.file(entry.id, "song")) == remote)
        #expect(harness.audios("song") == [remote, local])
        let left = (try? FileManager.default.contentsOfDirectory(atPath: staging.path)) ?? []
        #expect(left.isEmpty, "\(left)")
    }

    /// T6.78: a file that appears at the restored recording's own id path while it
    /// downloads is never replaced; the restore fails and the audio stays on Drive.
    @MainActor
    @Test func aFileAtTheRestoredRecordingsOwnPathIsNeverReplaced() async throws {
        let harness = try await makeHarness()
        let remote = Data([4, 4, 4])
        let entry = SyncRecording(id: UUID().uuidString.lowercased(), projectId: "song", fileName: "take.m4a", bytes: 3, sha256: RecordingBackupManifest.sha256Hex(remote), uploadedAt: Date(timeIntervalSince1970: 1_700_000_000))
        harness.drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(
            projects: [SyncSongProject(id: "song", title: "Song", lyrics: "", theme: "", updatedAt: Date(timeIntervalSince1970: 1))],
            recordings: [entry]
        ).encodedManifest())
        harness.drive.seedRecording(entry, content: remote)
        let squatter = harness.file(entry.id, "song")
        harness.drive.afterManifestWrite = {
            try FileManager.default.createDirectory(at: squatter.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data([7, 7]).write(to: squatter)
        }

        // The commit refuses to replace it: the restore fails, saying so, and nothing is lost.
        await #expect(throws: (any Error).self) { try await harness.service.restoreNow(modelContext: harness.context) }

        #expect(try Data(contentsOf: squatter) == Data([7, 7]))
        #expect(harness.drive.content(named: entry.driveName) == remote, "the backup's audio stays on Drive")
        #expect(try harness.context.fetch(FetchDescriptor<Recording>()).allSatisfy { $0.id != entry.id || $0.sha256 == entry.sha256 })
        #expect(harness.service.backgroundBackupFailureDescription != nil)
    }

    @Test func pinnedTrustCoversTheDriveHostsWithNoWayAround() async throws {
        let ats = try #require(Bundle.main.object(forInfoDictionaryKey: "NSAppTransportSecurity") as? [String: Any])
        #expect(ats["NSAllowsArbitraryLoads"] == nil && ats["NSExceptionDomains"] == nil)
        let pinned = try #require(ats["NSPinnedDomains"] as? [String: [String: Any]])
        for host in ["www.googleapis.com", "oauth2.googleapis.com"] {
            let entry = try #require(pinned[host], "\(host) is not pinned")
            #expect(entry["NSIncludesSubdomains"] as? Bool == false)
            let identities = try #require(entry["NSPinnedCAIdentities"] as? [[String: String]])
            // GTS Root R4 serves the hosts today; the other Google roots and GlobalSign are the backups.
            #expect(identities.compactMap { $0["SPKI-SHA256-BASE64"] }.contains("mEflZT5enoR1FuXLgYYGqnVEoZvmf9c2bVBpiOjYQ0c="))
            #expect(identities.count >= 2)
        }
    }

    // MARK: Migration from the encrypted backup

    @MainActor
    @Test func anUnreadableOldRecordingKeepsTheOldBackupAndIsCounted() async throws {
        let harness = try await makeHarness()
        harness.secrets.setString(passphrase, for: "drive-sync-passphrase")
        try harness.seedLegacyBackup(audio: Data([1, 2, 3]))
        harness.drive.seed(name: "rec_old-song_take.m4a.enc", content: Data("not an envelope".utf8))

        try await harness.service.backupNow(modelContext: harness.context)

        #expect(harness.drive.content(named: "rhymeai-projects.json") != nil)
        #expect(harness.drive.content(named: "rec_old-song_take.m4a.enc") != nil)
        #expect(harness.secrets.string(for: "drive-sync-passphrase") == passphrase)
        #expect(harness.service.hasLegacyBackupToMigrate)
        #expect(harness.service.lastReport?.unmovedLegacyRecordings == 1)
        #expect(harness.service.lastReport?.migratedLegacyBackup == false)
        // The songs are already safe in v4.
        let manifest = try SyncBlob.decodeManifest(try #require(harness.drive.content(named: SyncBlob.driveFileName)))
        #expect(manifest.projects.map(\.id) == ["old-song"])
    }

    @Test(arguments: [(false, false, LegacyMigrationDecision.none), (false, true, .none), (true, true, .migrate), (true, false, .askForPassphrase)])
    func migrationDecisionTable(_ legacyExists: Bool, _ hasPassphrase: Bool, _ expected: LegacyMigrationDecision) {
        #expect(LegacyMigrationDecision.decide(legacyBackupExists: legacyExists, hasPassphrase: hasPassphrase) == expected)
    }

    @MainActor
    @Test func storedPassphraseMigratesTheOldBackupVerifiesV4ThenRemovesTheOldFiles() async throws {
        let harness = try await makeHarness()
        harness.secrets.setString(passphrase, for: "drive-sync-passphrase")
        harness.context.insert(SongProject(id: "local", title: "Local"))
        try harness.context.save()
        let oldAudio = Data([8, 6, 7, 5])
        try harness.seedLegacyBackup(audio: oldAudio)

        try await harness.service.backupNow(modelContext: harness.context)

        #expect(harness.drive.content(named: "rhymeai-projects.json") == nil)
        #expect(harness.drive.content(named: "rec_old-song_take.m4a.enc") == nil)
        #expect(harness.secrets.string(for: "drive-sync-passphrase") == nil)
        #expect(harness.service.lastReport?.migratedLegacyBackup == true)
        #expect(!harness.service.hasLegacyBackupToMigrate)
        let manifest = try SyncBlob.decodeManifest(try #require(harness.drive.content(named: SyncBlob.driveFileName)))
        #expect(Set(manifest.projects.map(\.id)) == Set(["local", "old-song"]))
        #expect(manifest.recordings.map(\.fileName) == ["take.m4a"])
        #expect(harness.drive.content(named: try #require(manifest.recordings.first).driveName) == oldAudio)
        // The migration is a backup: the old songs reach this device on Restore.
        #expect(try harness.context.fetch(FetchDescriptor<SongProject>()).map(\.id) == ["local"])
        #expect(harness.audios("old-song").isEmpty)
        try await harness.service.restoreNow(modelContext: harness.context)
        #expect(Set(try harness.context.fetch(FetchDescriptor<SongProject>()).map(\.id)) == Set(["local", "old-song"]))
        #expect(harness.audios("old-song") == [oldAudio])
    }

    @MainActor
    @Test func withoutAPassphraseTheOldFilesStayAndMigrationIsOffered() async throws {
        let harness = try await makeHarness()
        harness.context.insert(SongProject(id: "local", title: "Local"))
        try harness.context.save()
        try harness.seedLegacyBackup(audio: Data([1]))

        try await harness.service.backupNow(modelContext: harness.context)

        #expect(harness.drive.content(named: "rhymeai-projects.json") != nil)
        #expect(harness.drive.content(named: "rec_old-song_take.m4a.enc") != nil)
        #expect(harness.service.hasLegacyBackupToMigrate)
        let manifest = try SyncBlob.decodeManifest(try #require(harness.drive.content(named: SyncBlob.driveFileName)))
        #expect(manifest.projects.map(\.id) == ["local"])
        let viewModel = EditorViewModel(keychainStore: InMemoryKeychainStore(), backupService: harness.service)
        viewModel.modelContext = harness.context
        #expect(viewModel.legacyBackupNeedsPassphrase)
    }

    @MainActor
    @Test func enteredPassphraseMigratesAndAWrongOneKeepsEverything() async throws {
        let harness = try await makeHarness()
        try harness.seedLegacyBackup(audio: Data([4, 2]))
        try await harness.service.backupNow(modelContext: harness.context)
        #expect(harness.service.hasLegacyBackupToMigrate)

        await #expect(throws: BackupError.wrongLegacyPassphrase) {
            try await harness.service.migrateLegacyBackup(passphrase: "not the passphrase", modelContext: harness.context)
        }
        #expect(harness.drive.content(named: "rhymeai-projects.json") != nil)
        #expect(harness.service.hasLegacyBackupToMigrate)

        try await harness.service.migrateLegacyBackup(passphrase: "  \(passphrase)\n", modelContext: harness.context)

        #expect(harness.drive.content(named: "rhymeai-projects.json") == nil)
        #expect(harness.drive.content(named: "rec_old-song_take.m4a.enc") == nil)
        #expect(!harness.service.hasLegacyBackupToMigrate)
        #expect(harness.secrets.string(for: "drive-sync-passphrase") == nil)
        #expect(try SyncBlob.decodeManifest(try #require(harness.drive.content(named: SyncBlob.driveFileName))).projects.map(\.id) == ["old-song"])
    }

    @MainActor
    @Test func noOldBackupForgetsAStoredPassphrase() async throws {
        let harness = try await makeHarness()
        harness.secrets.setString(passphrase, for: "drive-sync-passphrase")

        try await harness.service.backupNow(modelContext: harness.context)

        #expect(harness.secrets.string(for: "drive-sync-passphrase") == nil)
    }

    // MARK: Export and import

    @MainActor
    @Test func exportThenImportYieldsTheSameManifest() async throws {
        let source = try await makeHarness()
        source.context.insert(SongProject(id: "song-1", title: "Café \"Noir\"", lyrics: "one\ntwo", theme: "late", updatedAt: Date(timeIntervalSince1970: 1_700_000_000)))
        source.context.insert(TrashedSongProject(id: "song-2", title: "Old", lyrics: "gone", theme: "", updatedAt: Date(timeIntervalSince1970: 1_700_000_001), deletedAt: Date(timeIntervalSince1970: 1_700_000_002)))
        source.context.insert(SyncDeletionRecord(projectId: "song-3", deletedAt: 1_700_000_003_000))
        try source.context.save()
        let take = Data([0xde, 0xad, 0xbe, 0xef])
        try await source.writeMemo(take, projectId: "song-1", fileName: "take 1.m4a")

        let archive = try source.service.exportArchive(modelContext: source.context, now: Date(timeIntervalSince1970: 1_761_134_400))

        #expect(archive.fileName == "WritersBlock-backup-2025-10-22.zip")
        let files = try BackupArchive.unzip(archive.data)
        #expect(Set(files.keys) == Set(["manifest.json", "songs/Café Noir.txt", "songs/song-1.json", "recordings/song-1/take 1.m4a"]))
        #expect(files["recordings/song-1/take 1.m4a"] == take)
        let exported = try SyncBlob.decodeManifest(try #require(files["manifest.json"]))

        let target = try await makeHarness()
        try await target.service.importArchive(archive.data, modelContext: target.context)

        let reexported = try SyncBlob.decodeManifest(try #require(BackupArchive.unzip(
            try target.service.exportArchive(modelContext: target.context, now: Date()).data
        )["manifest.json"]))
        #expect(reexported.projects == exported.projects)
        #expect(reexported.trashed == exported.trashed)
        #expect(reexported.recordings == exported.recordings)
        #expect(reexported.deletions == exported.deletions)
        #expect(target.audios("song-1") == [take])
        #expect(try target.context.fetch(FetchDescriptor<Recording>()).map(\.displayName) == ["take 1.m4a"])
    }

    @MainActor
    @Test(arguments: [false, true], [false, true])
    func importKeepsBothVersionsWhenTheIncomingLyricsWouldReplaceSavedWords(useZip: Bool, localIsNewer: Bool) async throws {
        let source = try await makeHarness()
        let target = try await makeHarness()
        let older = Date(timeIntervalSince1970: 1_700_000_000)
        let newer = older.addingTimeInterval(60)
        source.context.insert(SongProject(id: "song-a", title: "Remote", lyrics: "incoming words", theme: "loud",
                                          updatedAt: localIsNewer ? older : newer))
        target.context.insert(SongProject(id: "song-a", title: "Local", lyrics: "saved words", theme: "calm",
                                          updatedAt: localIsNewer ? newer : older))
        try source.context.save()
        try target.context.save()
        let zip = try source.service.exportArchive(modelContext: source.context, now: newer).data
        let data = useZip ? zip : try #require(BackupArchive.unzip(zip)["manifest.json"])

        try await target.service.importArchive(data, modelContext: target.context)
        try await target.service.importArchive(data, modelContext: target.context)

        let songs = try target.context.fetch(FetchDescriptor<SongProject>())
        #expect(songs.first { $0.id == "song-a" }?.lyrics == (localIsNewer ? "saved words" : "incoming words"))
        let copies = songs.filter { $0.id != "song-a" }
        #expect(copies.map(\.lyrics) == (localIsNewer ? [] : ["saved words"]))
        #expect(copies.map(\.title) == (localIsNewer ? [] : ["Local (before restore)"]))
    }

    @MainActor
    @Test(arguments: [false, true], [false, true])
    func importKeepsDisplacedLocalLyricsAcrossTrashTransitions(localInTrash: Bool, winnerInTrash: Bool) async throws {
        let harness = try await makeHarness()
        let older = Date(timeIntervalSince1970: 1_700_000_000)
        let newer = older.addingTimeInterval(60)
        if localInTrash {
            harness.context.insert(TrashedSongProject(id: "song-a", title: "Local Trash", lyrics: "saved words", theme: "calm",
                                                     updatedAt: older, deletedAt: older))
        } else {
            harness.context.insert(SongProject(id: "song-a", title: "Local", lyrics: "saved words", theme: "calm", updatedAt: older))
        }
        try harness.context.save()
        let winner = winnerInTrash
            ? SyncBlob(trashed: [SyncTrashedSongProject(id: "song-a", title: "Remote", lyrics: "incoming words", theme: "",
                                                      updatedAt: newer, deletedAt: newer, deleteAfter: newer.addingTimeInterval(trashRetentionInterval))])
            : SyncBlob(projects: [SyncSongProject(id: "song-a", title: "Remote", lyrics: "incoming words", theme: "", updatedAt: newer)])

        try await harness.service.importArchive(winner.encodedManifest(), modelContext: harness.context)

        let active = try harness.context.fetch(FetchDescriptor<SongProject>())
        let trashed = try harness.context.fetch(FetchDescriptor<TrashedSongProject>())
        #expect(active.filter { $0.id == "song-a" }.map(\.lyrics) == (winnerInTrash ? [] : ["incoming words"]))
        #expect(trashed.filter { $0.id == "song-a" }.map(\.lyrics) == (winnerInTrash ? ["incoming words"] : []))
        #expect(active.filter { $0.id != "song-a" }.map(\.lyrics) == ["saved words"])
    }

    @MainActor
    @Test func importRefusesADamagedManifestAndMergesABareOne() async throws {
        let harness = try await makeHarness()
        harness.context.insert(SongProject(id: "local", title: "Local"))
        try harness.context.save()
        let incoming = SyncBlob(projects: [SyncSongProject(id: "incoming", title: "Incoming", lyrics: "x", theme: "", updatedAt: Date(timeIntervalSince1970: 5))])
        let manifest = try incoming.encodedManifest()
        var damaged = manifest
        damaged[damaged.count / 2] ^= 0x01

        await #expect(throws: BackupError.damagedManifest) {
            try await harness.service.importArchive(damaged, modelContext: harness.context)
        }
        #expect(try harness.context.fetch(FetchDescriptor<SongProject>()).map(\.id) == ["local"])

        try await harness.service.importArchive(manifest, modelContext: harness.context)
        #expect(Set(try harness.context.fetch(FetchDescriptor<SongProject>()).map(\.id)) == Set(["local", "incoming"]))
    }

    // MARK: Two song rows here with one id give a clear error, not a crash

    /// Two rows with one id, which SwiftData does not refuse (uniqueness is the app's).
    @MainActor
    private static func seedSameIdPair(_ harness: BackupHarness, trashed: Bool) throws {
        let first = Date(timeIntervalSince1970: 1_700_000_000), second = Date(timeIntervalSince1970: 1_700_000_100)
        if trashed {
            harness.context.insert(TrashedSongProject(id: "pair", title: "First", lyrics: "one", theme: "", updatedAt: first, deletedAt: first))
            harness.context.insert(TrashedSongProject(id: "pair", title: "Second", lyrics: "two", theme: "", updatedAt: second, deletedAt: second))
        } else {
            harness.context.insert(SongProject(id: "pair", title: "First", lyrics: "one", updatedAt: first))
            harness.context.insert(SongProject(id: "pair", title: "Second", lyrics: "two", updatedAt: second))
        }
        try harness.context.save()
        let count = try trashed ? harness.context.fetchCount(FetchDescriptor<TrashedSongProject>(predicate: #Predicate { $0.id == "pair" }))
                                : harness.context.fetchCount(FetchDescriptor<SongProject>(predicate: #Predicate { $0.id == "pair" }))
        #expect(count == 2)
    }

    private static func incomingArchive() throws -> Data {
        try SyncBlob(projects: [
            SyncSongProject(id: "incoming", title: "Incoming", lyrics: "x", theme: "", updatedAt: Date(timeIntervalSince1970: 1_700_000_050))
        ]).encodedManifest()
    }

    @MainActor
    @Test func importRefusesTwoActiveSongsSharingAnId() async throws {
        let harness = try await makeHarness()
        try Self.seedSameIdPair(harness, trashed: false)

        await #expect(throws: BackupError.sameIdSongs("pair")) {
            try await harness.service.importArchive(try Self.incomingArchive(), modelContext: harness.context)
        }
        #expect(try harness.context.fetch(FetchDescriptor<SongProject>()).map(\.id) == ["pair", "pair"])
        #expect(try harness.context.fetchCount(FetchDescriptor<SyncDeletionRecord>()) == 0)
        #expect(try harness.context.fetchCount(FetchDescriptor<SyncRecordingDeletion>()) == 0)
    }

    @MainActor
    @Test func importRefusesTwoTrashedSongsSharingAnId() async throws {
        let harness = try await makeHarness()
        try Self.seedSameIdPair(harness, trashed: true)

        await #expect(throws: BackupError.sameIdSongs("pair")) {
            try await harness.service.importArchive(try Self.incomingArchive(), modelContext: harness.context)
        }
        #expect(try harness.context.fetch(FetchDescriptor<TrashedSongProject>()).map(\.id) == ["pair", "pair"])
        #expect(try harness.context.fetchCount(FetchDescriptor<SyncDeletionRecord>()) == 0)
        #expect(try harness.context.fetchCount(FetchDescriptor<SyncRecordingDeletion>()) == 0)
    }

    /// The active row wins the original id. Only distinct lyrics in the Trash row need a copy.
    @MainActor
    @Test(arguments: [false, true])
    func importStillMergesAnActiveAndATrashedSongSharingAnId(sameLyrics: Bool) async throws {
        let harness = try await makeHarness()
        harness.context.insert(SongProject(id: "same", title: "Active", lyrics: "active words", updatedAt: Date(timeIntervalSince1970: 1_700_002_000)))
        harness.context.insert(TrashedSongProject(id: "same", title: "Trashed", lyrics: sameLyrics ? "active words" : "trashed words", theme: "",
                                                  updatedAt: Date(timeIntervalSince1970: 1_700_000_000), deletedAt: Date(timeIntervalSince1970: 1_700_001_000)))
        try harness.context.save()

        try await harness.service.importArchive(try Self.incomingArchive(), modelContext: harness.context)

        // The active row was edited after the Trash row was deleted, so it wins.
        let active = try harness.context.fetch(FetchDescriptor<SongProject>())
        #expect(active.first { $0.id == "same" }?.lyrics == "active words")
        #expect(active.first { $0.id == "incoming" }?.lyrics == "x")
        #expect(active.filter { $0.id != "same" && $0.id != "incoming" }.map(\.lyrics) == (sameLyrics ? [] : ["trashed words"]))
        #expect(try harness.context.fetch(FetchDescriptor<TrashedSongProject>()).isEmpty)
    }

    @MainActor
    @Test func restoreWithSameIdSongsReturnsTheErrorAndRecordsIt() async throws {
        let harness = try await makeHarness()
        try Self.seedSameIdPair(harness, trashed: false)
        harness.drive.seed(name: SyncBlob.driveFileName, content: try Self.incomingArchive())

        await #expect(throws: BackupError.sameIdSongs("pair")) { try await harness.service.restoreNow(modelContext: harness.context) }
        #expect(harness.service.backgroundBackupFailureDescription == "Two songs on this device share the ID pair. The merge into this device's song library was stopped.")
    }

    @MainActor
    @Test func aRetainedOlderTombstoneDoesNotExemptALegacySongFromVerification() async throws {
        let harness = try await makeHarness()
        harness.secrets.setString(passphrase, for: "drive-sync-passphrase")
        let oldAudio = Data([1, 2])
        try harness.seedLegacyBackup(audio: oldAudio)
        // A tombstone older than the legacy song: kept for audio protection, song survives.
        harness.drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(deletions: [SyncDeletion(projectId: "old-song", deletedAt: 1_600_000_000_000)]).encodedManifest())

        try await harness.service.backupNow(modelContext: harness.context)

        let manifest = try SyncBlob.decodeManifest(try #require(harness.drive.content(named: SyncBlob.driveFileName)))
        #expect(manifest.projects.map(\.id) == ["old-song"])
        #expect(harness.service.lastReport?.migratedLegacyBackup == true)
    }

    @MainActor
    @Test func importRefusesUnsafeOrForeignZipEntries() async throws {
        let harness = try await makeHarness()
        let manifest = try SyncBlob().encodedManifest()
        for path in ["../escape.txt", "/etc/passwd", "C:/evil.txt", "songs/../../x.txt", "notes/extra.txt", "songs\\x.txt"] {
            let zip = try BackupArchive.zip([("manifest.json", manifest), (path, Data("x".utf8))])
            await #expect(throws: BackupError.unsafeArchive, "\(path)") {
                try await harness.service.importArchive(zip, modelContext: harness.context)
            }
        }
        #expect(BackupArchive.isSafePath("recordings/song/take 1.m4a"))
        #expect(!BackupArchive.isSafePath("recordings/./take.m4a"))
    }

    @Test func zipReaderChecksEveryEntryAndEverySizeBeforeInflating() async throws {
        let allow: (String) -> Bool = { $0 == "manifest.json" || $0.hasPrefix("songs/") }
        // A directory outside the allowed roots is refused even though it holds nothing.
        #expect(throws: BackupArchiveError.unsafePath) {
            try BackupArchive.unzip(try BackupArchive.zip([("manifest.json", Data("{}".utf8)), ("elsewhere/", Data())]), allow: allow)
        }
        #expect(throws: BackupArchiveError.unsafePath) {
            try BackupArchive.unzip(try BackupArchive.zip([("../", Data())]))
        }
        // Declared sizes over the limits are refused before any inflation.
        var oversized = try BackupArchive.zip([("songs/a.txt", Data("x".utf8))])
        let central = oversized.count - 22 - 46 - "songs/a.txt".utf8.count
        let huge = UInt32(BackupArchive.maxEntryBytes + 1).littleEndian
        withUnsafeBytes(of: huge) { oversized.replaceSubrange((central + 24)..<(central + 28), with: $0) }
        #expect(throws: BackupArchiveError.tooLarge) { try BackupArchive.unzip(oversized) }
    }

    @MainActor
    @Test func zipWriterRejectsPayloadBeyondImportBudget() throws {
        let budget = BackupArchive.Budget(entryBytes: 8 * 1024, totalBytes: 24 * 1024)
        let member = Data(repeating: 0x51, count: budget.entryBytes)
        let exact = [("songs/a.txt", member), ("songs/b.txt", member), ("songs/c.txt", member)]
        let clock = ContinuousClock()
        let entryStart = clock.now
        #expect(throws: BackupArchiveError.tooLarge) {
            _ = try BackupArchive.zip([("songs/a.txt", member + Data([1]))], budget: budget)
        }
        print("ZIP budget measurement: 8193-byte entry check \(entryStart.duration(to: clock.now))")
        let totalStart = clock.now
        #expect(throws: BackupArchiveError.tooLarge) {
            _ = try BackupArchive.zip(exact + [("songs/d.txt", Data([1]))], budget: budget)
        }
        print("ZIP budget measurement: 24577-byte sum check \(totalStart.duration(to: clock.now))")
        let archive = try BackupArchive.zip(exact, budget: budget)
        #expect(archive.count > budget.totalBytes)
        #expect(try BackupArchive.unzip(archive, budget: budget) == Dictionary(uniqueKeysWithValues: exact))
    }

    @MainActor
    @Test func exportBudgetRejectsBeforeLoadingRecordingAudio() async throws {
        let harness = try await makeHarness()
        let project = SongProject(id: "archive-budget", title: "Budget", lyrics: "first line")
        harness.context.insert(project)
        let smallAudio = Data([1])
        let hash = RecordingBackupManifest.sha256Hex(smallAudio)
        for index in 0..<80 {
            let recording = Recording(projectId: project.id, displayName: "take-\(index).m4a",
                                      audio: smallAudio, recordedAt: Date(), sha256: hash)
            recording.bytes = 14 * 1024 * 1024
            harness.context.insert(recording)
        }
        try harness.context.save()

        var audioReads = 0
        let clock = ContinuousClock()
        let start = clock.now
        #expect(throws: BackupError.exportTooLarge) {
            _ = try harness.service.exportArchive(modelContext: harness.context, budget: .production) { _ in
                audioReads += 1
                return smallAudio // Keep the failing-before fixture small even if it reads every payload.
            }
        }
        print("ZIP budget measurement: 80 × 14 MiB metadata check \(start.duration(to: clock.now)), audio reads \(audioReads)")
        #expect(audioReads == 0)
    }

    @Test func zipReaderTakesStoredAndDeflatedEntries() async throws {
        let stored = try BackupArchive.zip([("a.txt", Data("hello".utf8)), ("dir/b.bin", Data([0, 1, 2]))])
        #expect(try BackupArchive.unzip(stored) == ["a.txt": Data("hello".utf8), "dir/b.bin": Data([0, 1, 2])])
        #expect(BackupArchive.crc32(Data("123456789".utf8)) == 0xCBF4_3926)
        // "hello" deflated by zlib (raw), stored in a one-entry archive written by hand.
        let deflated = Data([0xcb, 0x48, 0xcd, 0xc9, 0xc9, 0x07, 0x00])
        var zip = Data()
        func le16(_ v: Int) { zip.append(contentsOf: [UInt8(v & 0xff), UInt8(v >> 8 & 0xff)]) }
        func le32(_ v: Int) { le16(v & 0xffff); le16(v >> 16 & 0xffff) }
        let crc = Int(BackupArchive.crc32(Data("hello".utf8)))
        le32(0x0403_4b50); le16(20); le16(0); le16(8); le16(0); le16(0); le32(crc); le32(deflated.count); le32(5); le16(1); le16(0)
        zip.append(Data("h".utf8)); zip.append(deflated)
        let central = zip.count
        le32(0x0201_4b50); le16(20); le16(20); le16(0); le16(8); le16(0); le16(0); le32(crc); le32(deflated.count); le32(5); le16(1); le16(0); le16(0); le16(0); le16(0); le32(0); le32(0)
        zip.append(Data("h".utf8))
        let size = zip.count - central
        le32(0x0605_4b50); le16(0); le16(0); le16(1); le16(1); le32(size); le32(central); le16(0)
        #expect(try BackupArchive.unzip(zip) == ["h": Data("hello".utf8)])
        // An entry that inflates past its declared size is refused, not inflated further.
        var lying = zip
        for offset in [22, central + 24] { lying[offset] = 4 }
        #expect(throws: BackupArchiveError.unreadable) { try BackupArchive.unzip(lying) }
        #expect(throws: BackupArchiveError.unreadable) { try BackupArchive.unzip(Data("not a zip".utf8)) }
    }

    @MainActor
    @Test func restoreKeepsPendingEditorDraftWhenRemoteSongWinsMerge() async throws {
        let harness = try await makeHarness()
        let project = SongProject(id: "open-song", title: "Local", lyrics: "saved line", theme: "calm")
        harness.context.insert(project)
        try harness.context.save()
        let viewModel = EditorViewModel(keychainStore: InMemoryKeychainStore(), backupService: harness.service)
        viewModel.modelContext = harness.context
        viewModel.loadProject(project)
        viewModel.lyrics = "pending local line"
        viewModel.triggerAutoSave()

        let remote = SyncBlob(projects: [
            SyncSongProject(id: project.id, title: "Remote", lyrics: "remote line", theme: "loud",
                            updatedAt: Date().addingTimeInterval(3_600))
        ])
        harness.drive.seed(name: SyncBlob.driveFileName,
                           content: try remote.encodedManifest())
        viewModel.refreshCloudBackupState()

        await viewModel.restoreBackupNow()
        #expect(!viewModel.cloudBackupLastResultIsError, "\(viewModel.cloudBackupStatusText)")

        let projects = try harness.context.fetch(FetchDescriptor<SongProject>())
        #expect(projects.first(where: { $0.id == project.id })?.lyrics == "remote line")
        #expect(viewModel.lyrics == "pending local line")
        #expect(viewModel.currentProjectId != project.id)
        #expect(projects.first(where: { $0.id == viewModel.currentProjectId })?.lyrics == "pending local line")
    }

    @MainActor
    @Test func restoreRefreshesUneditedOpenSongFromMergedStore() async throws {
        let harness = try await makeHarness()
        let project = SongProject(id: "open-song", title: "Local", lyrics: "saved line", theme: "calm")
        harness.context.insert(project)
        try harness.context.save()
        let viewModel = EditorViewModel(keychainStore: InMemoryKeychainStore(), backupService: harness.service)
        viewModel.modelContext = harness.context
        viewModel.loadProject(project)
        let remote = SyncBlob(projects: [
            SyncSongProject(id: project.id, title: "Remote", lyrics: "remote line", theme: "loud",
                            updatedAt: Date().addingTimeInterval(3_600))
        ])
        harness.drive.seed(name: SyncBlob.driveFileName,
                           content: try remote.encodedManifest())
        viewModel.refreshCloudBackupState()

        await viewModel.restoreBackupNow()
        #expect(!viewModel.cloudBackupLastResultIsError, "\(viewModel.cloudBackupStatusText)")

        #expect(viewModel.currentProjectId == project.id)
        #expect(viewModel.title == "Remote")
        #expect(viewModel.lyrics == "remote line")
        #expect(viewModel.theme == "loud")
    }

    @MainActor
    @Test func restoreKeepsTheDisplacedSavedLyricsInTheSameCommit() async throws {
        let harness = try await makeHarness()
        let savedAt = Date(timeIntervalSince1970: 1_700_000_000)
        let local = SongProject(id: "song-a", title: "Local", lyrics: "saved line", theme: "calm", updatedAt: savedAt)
        harness.context.insert(local)
        try harness.context.save()
        let remote = SyncBlob(projects: [
            SyncSongProject(id: local.id, title: "Remote", lyrics: "remote line", theme: "loud",
                            updatedAt: savedAt.addingTimeInterval(60))
        ])
        harness.drive.seed(name: SyncBlob.driveFileName, content: try remote.encodedManifest())

        try await harness.service.restoreNow(modelContext: harness.context)

        let reopened = try await harness.reopened()
        let songs = try reopened.context.fetch(FetchDescriptor<SongProject>())
        #expect(songs.first { $0.id == local.id }?.lyrics == "remote line")
        let copies = songs.filter { $0.id != local.id }
        #expect(copies.map(\.lyrics) == ["saved line"])
        #expect(copies.map(\.theme) == ["calm"])
        let firstManifest = try SyncBlob.decodeManifest(try #require(harness.drive.content(named: SyncBlob.driveFileName)))
        #expect(firstManifest.projects.map(\.lyrics) == ["remote line"])

        try await reopened.service.restoreNow(modelContext: reopened.context)
        #expect(try reopened.context.fetch(FetchDescriptor<SongProject>()).filter { $0.id != local.id }.map(\.id) == copies.map(\.id))
    }

    @MainActor
    @Test(arguments: [false, true])
    func aTimedDeletionKeepsDisplacedWordsBesideAnExactRepairedRecovery(editedSongInTrash: Bool) async throws {
        let harness = try await makeHarness()
        let earlier = Date(timeIntervalSince1970: 1_700_000_000)
        let project = SongProject(id: "same", title: "Active", lyrics: editedSongInTrash ? "repaired words" : "real words",
                                  theme: "", updatedAt: earlier)
        let trash = TrashedSongProject(id: "same", title: "Trash", lyrics: editedSongInTrash ? "real words" : "repaired words",
                                       theme: "", updatedAt: earlier, deletedAt: earlier.addingTimeInterval(60))
        project.precedenceRepaired = editedSongInTrash
        trash.trashedAtRepaired = !editedSongInTrash
        harness.context.insert(project)
        harness.context.insert(trash)
        try harness.context.save()
        let time = earlier.addingTimeInterval(120).epochMilliseconds
        let manifest = try SyncBlob(deletions: [SyncDeletion(projectId: "same", deletedAt: time)]).encodedManifest()
        var committed: BackupApplyOutcome?

        try await harness.service.importArchive(manifest, modelContext: harness.context) { committed = $0 }

        let songs = try harness.context.fetch(FetchDescriptor<SongProject>())
        let copy = try #require(songs.first)
        #expect(songs.count == 1 && copy.id != "same" && copy.lyrics == "real words")
        #expect(try harness.context.fetch(FetchDescriptor<TrashedSongProject>()).isEmpty)
        #expect(try DeletionStore.all(in: harness.context).contains(SyncDeletion(projectId: "same", deletedAt: time)))
        let kept = try SongRecoveryStore.all(memosRoot: harness.memosRoot)
        #expect(kept.count == 1 && (kept.first?.project?.lyrics ?? kept.first?.trashed?.lyrics) == "repaired words")
        #expect(committed?.copies.count == 2)
        #expect(committed?.copies.contains { $0.destination == .repairedSongRecovery } == true)
        #expect(committed?.copies.contains { $0.destination == .song(copy.id) } == true)
    }

    @MainActor
    @Test func anUndatedDeletionHoldLeavesLocalWordsInPlaceWithoutMakingACopy() async throws {
        let harness = try await makeHarness()
        let savedAt = Date(timeIntervalSince1970: 1_700_000_000)
        harness.context.insert(SongProject(id: "song-a", title: "Local", lyrics: "saved words", theme: "", updatedAt: savedAt))
        harness.context.insert(SyncDeletionRecord(projectId: "song-a", deletedAt: 0))
        try harness.context.save()
        let remote = SyncSongProject(id: "song-a", title: "Remote", lyrics: "newer words", theme: "", updatedAt: savedAt.addingTimeInterval(60))
        let manifest = try SyncBlob(projects: [remote]).encodedManifest()
        var committed: BackupApplyOutcome?

        try await harness.service.importArchive(manifest, modelContext: harness.context) { committed = $0 }

        #expect(try harness.context.fetch(FetchDescriptor<SongProject>()).map(\.lyrics) == ["saved words"])
        #expect(committed?.copies.isEmpty == true)
        #expect(try DeletionStore.undated(in: harness.context).map(\.projectId) == ["song-a"])
    }

    /// A tombstone learned earlier stays stored after the song is revived. Words
    /// written later on a slower clock are kept when that deletion arrives again.
    @MainActor
    @Test func aReimportedDeletionKeepsWordsWrittenAfterARevival() async throws {
        let harness = try await makeHarness()
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        let deletion = try SyncBlob(deletions: [SyncDeletion(projectId: "song-a", deletedAt: base.addingTimeInterval(300).epochMilliseconds)])
            .encodedManifest()
        try await harness.service.importArchive(deletion, modelContext: harness.context)
        let revived = SyncSongProject(id: "song-a", title: "Revived", lyrics: "revived words", theme: "", updatedAt: base.addingTimeInterval(400))
        try await harness.service.importArchive(try SyncBlob(projects: [revived]).encodedManifest(), modelContext: harness.context)
        let song = try #require(harness.context.fetch(FetchDescriptor<SongProject>()).first { $0.id == "song-a" })
        #expect(try DeletionStore.all(in: harness.context).contains { $0.isSongTombstone && $0.projectId == "song-a" })
        song.lyrics = "words written after the revival"
        song.updatedAt = base.addingTimeInterval(250)
        song.precedenceRepaired = false
        try harness.context.save()

        try await harness.service.importArchive(deletion, modelContext: harness.context)

        let songs = try harness.context.fetch(FetchDescriptor<SongProject>())
        #expect(!songs.contains { $0.id == "song-a" })
        #expect(songs.map(\.lyrics) == ["words written after the revival"])
    }

    @MainActor
    @Test(arguments: [false, true])
    func restoreOrImportReportsTheSavedCopyBeforeALaterRecordingFailure(useDrive: Bool) async throws {
        let harness = try await makeHarness()
        let savedAt = Date(timeIntervalSince1970: 1_700_000_000)
        let local = SongProject(id: "song-a", title: "Local", lyrics: "saved words", theme: "calm", updatedAt: savedAt)
        harness.context.insert(local)
        try harness.context.save()
        let remote = SyncSongProject(id: local.id, title: "Remote", lyrics: "incoming words", theme: "", updatedAt: savedAt.addingTimeInterval(60))
        let blob = SyncBlob(projects: [remote], recordings: [Self.lateTake.entry])
        let manifest = try blob.encodedManifest()
        let pending = BackupPendingDraft(sourceRowID: local.persistentModelID, title: local.title, lyrics: local.lyrics,
                                         theme: local.theme, copyID: "reserved-draft")
        var committed: BackupApplyOutcome?
        if useDrive {
            harness.drive.seed(name: SyncBlob.driveFileName, content: manifest)
            harness.drive.seed(name: Self.lateTake.entry.driveName, content: Self.lateTake.audio)
            harness.drive.afterManifestWrite = {
                #expect(committed?.copies.map(\.destination) == [.song("reserved-draft")])
                throw BackupError.network("Synthetic failure after apply")
            }
            await #expect(throws: BackupError.network("Synthetic failure after apply")) {
                try await harness.service.restoreNow(modelContext: harness.context, pendingDraft: pending) { committed = $0 }
            }
        } else {
            let archive = try BackupArchive.zip([
                ("manifest.json", manifest),
                ("recordings/song-a/late.m4a", Self.lateTake.audio)
            ])
            let staging = RecordingFiles.canonicalPath(RecordingFiles.stagingRoot(for: harness.memosRoot))
            let memos = RecordingFiles.canonicalPath(harness.memosRoot)
            let hook = RecordingFiles.BoundaryHooks.install { point, source, destination in
                guard point == .beforeCheck, let destination,
                      RecordingFiles.canonicalPath(source.deletingLastPathComponent()) == staging,
                      RecordingFiles.canonicalPath(destination).hasPrefix(memos + "/") else { return }
                throw BackupError.network("Synthetic failure after apply")
            }
            defer { RecordingFiles.BoundaryHooks.remove(hook) }
            await #expect(throws: BackupError.network("Synthetic failure after apply")) {
                try await harness.service.importArchive(archive, modelContext: harness.context, pendingDraft: pending) { committed = $0 }
            }
        }
        let copy = try #require(committed?.copies.first)
        #expect(committed?.copies.count == 1)
        #expect(copy.sourceRowID == local.persistentModelID && copy.source.project?.title == "Local")
        #expect(copy.source.project?.lyrics == "saved words" && copy.source.project?.theme == "calm")
        #expect(copy.destination == .song("reserved-draft"))
        let reopened = try await harness.reopened()
        let songs = try reopened.context.fetch(FetchDescriptor<SongProject>())
        #expect(songs.first { $0.id == "song-a" }?.lyrics == "incoming words")
        #expect(songs.first { $0.id == "reserved-draft" }?.lyrics == "saved words")
        #expect(songs.first { $0.id == "reserved-draft" }?.title == "Local")
    }

    @MainActor
    @Test func aFailedLocalApplySaveRollsBackTheCopyAndTheMergeWithoutReportingCommit() async throws {
        let harness = try await makeHarness()
        let savedAt = Date(timeIntervalSince1970: 1_700_000_000)
        harness.context.insert(SongProject(id: "song-a", title: "Local", lyrics: "saved words", theme: "", updatedAt: savedAt))
        try harness.context.save()
        let remote = SyncSongProject(id: "song-a", title: "Remote", lyrics: "newer words", theme: "", updatedAt: savedAt.addingTimeInterval(60))
        let manifest = try SyncBlob(projects: [remote]).encodedManifest()
        harness.service.saveAppliedChanges = { context in
            #expect(try context.fetch(FetchDescriptor<SongProject>()).count == 2)
            throw CocoaError(.fileWriteOutOfSpace)
        }
        var committed = false

        await #expect(throws: CocoaError.self) {
            try await harness.service.importArchive(manifest, modelContext: harness.context) { _ in committed = true }
        }

        #expect(!committed)
        #expect(try harness.context.fetch(FetchDescriptor<SongProject>()).map(\.lyrics) == ["saved words"])
        let reopened = try await harness.reopened()
        #expect(try reopened.context.fetch(FetchDescriptor<SongProject>()).map(\.lyrics) == ["saved words"])
    }

    @MainActor
    @Test(arguments: [false, true])
    func recoveredDraftHonoursOnlyCommittedTakeCascades(saveSucceeds: Bool) async throws {
        let fixture = RestorePendingDraftTests()
        let (harness, journal, _, take, audio) = try await fixture.singleTakeRecovery()
        let id = URL(fileURLWithPath: take.fileName).deletingPathExtension().lastPathComponent
        let entry = SyncRecording(id: id, projectId: "original", fileName: take.displayName,
                                  bytes: take.bytes, sha256: take.sha256, uploadedAt: Date())
        let time = Date().addingTimeInterval(3_600).epochMilliseconds
        func cascade(at time: Int64) throws -> Data {
            try SyncBlob(recordings: [entry], deletions: [SyncDeletion(projectId: "original", deletedAt: time)]).encodedManifest()
        }
        try await harness.service.importArchive(try cascade(at: time - 1), modelContext: harness.context)
        let manifest = try cascade(at: time)
        if saveSucceeds {
            try await harness.service.importArchive(manifest, modelContext: harness.context)
            // Advance the song tombstone so only the sidecar can identify the committed cascade.
            let newer = try SyncBlob(deletions: [SyncDeletion(projectId: "original", deletedAt: time + 1)]).encodedManifest()
            try await harness.service.importArchive(newer, modelContext: harness.context)
        } else {
            harness.service.saveAppliedChanges = { _ in throw CocoaError(.fileWriteOutOfSpace) }
            await #expect(throws: CocoaError(.fileWriteOutOfSpace)) {
                try await harness.service.importArchive(manifest, modelContext: harness.context)
            }
        }

        let replay = try await harness.reopened()
        let deletion = SyncDeletion(projectId: "original", recordingId: id, fileName: take.displayName, deletedAt: time)
        let takeOnly = try SyncBlob(deletions: [deletion]).encodedManifest()
        try await replay.service.importArchive(takeOnly, modelContext: replay.context)
        let stored = try DeletionStore.all(in: replay.context)
        #expect(stored.contains(deletion))
        #expect(!stored.contains { $0.isSongTombstone && $0.deletedAt == time })
        #expect(try RecordingFiles.draftSourceCascadeTimes(for: replay.memosRoot)[deletion.identity]?.contains(time - 1) == true)

        let recovered = try await fixture.reopenEditor(replay, recovery: journal)
        let draft = try #require(recovered.context.fetch(FetchDescriptor<SongProject>()).first { $0.lyrics == "pending local words" })
        #expect(draft.id == "reserved")
        let rows = try recovered.context.fetch(FetchDescriptor<Recording>()).filter { $0.projectId == draft.id }
        #expect(rows.map(\.audio) == (saveSucceeds ? [audio] : []))
        #expect(recovered.audios(draft.id) == (saveSucceeds ? [audio] : []))
    }

    @MainActor
    @Test func restoreClearsSavingStateWhenAwaitedEditIsReverted() async throws {
        let harness = try await makeHarness()
        let project = SongProject(id: "open-song", title: "Local", lyrics: "saved line", theme: "calm")
        harness.context.insert(project)
        try harness.context.save()
        let viewModel = EditorViewModel(keychainStore: InMemoryKeychainStore(), backupService: harness.service)
        viewModel.modelContext = harness.context
        viewModel.loadProject(project)
        let remote = SyncBlob(projects: [
            SyncSongProject(id: project.id, title: "Local", lyrics: "saved line", theme: "calm",
                            updatedAt: Date().addingTimeInterval(3_600))
        ])
        harness.drive.seed(name: SyncBlob.driveFileName,
                           content: try remote.encodedManifest())
        harness.drive.beforeManifestWrite = {
            viewModel.lyrics = "temporary edit"
            viewModel.triggerAutoSave()
            viewModel.lyrics = "saved line"
            viewModel.triggerAutoSave()
        }
        viewModel.refreshCloudBackupState()

        await viewModel.restoreBackupNow()

        let stored = try #require(harness.context.fetch(FetchDescriptor<SongProject>()).first)
        #expect(!viewModel.cloudBackupLastResultIsError, "\(viewModel.cloudBackupStatusText)")
        #expect(viewModel.saveStatus == .saved)
        #expect(viewModel.currentProjectId == project.id)
        #expect(viewModel.lyrics == "saved line")
        #expect(stored.id == project.id && stored.lyrics == "saved line")
    }

    @MainActor
    @Test func restoreClearsSavingStateWhenPendingEditMatchesMergedSong() async throws {
        let harness = try await makeHarness()
        let project = SongProject(id: "open-song", title: "Local", lyrics: "saved line", theme: "calm")
        harness.context.insert(project)
        try harness.context.save()
        let viewModel = EditorViewModel(keychainStore: InMemoryKeychainStore(), backupService: harness.service)
        viewModel.modelContext = harness.context
        viewModel.loadProject(project)
        viewModel.lyrics = "pending local line"
        let remote = SyncBlob(projects: [
            SyncSongProject(id: project.id, title: "Local", lyrics: "pending local line", theme: "calm",
                            updatedAt: Date().addingTimeInterval(3_600))
        ])
        harness.drive.seed(name: SyncBlob.driveFileName,
                           content: try remote.encodedManifest())
        harness.drive.beforeManifestWrite = {
            viewModel.lyrics = "temporary edit"
            viewModel.triggerAutoSave()
            viewModel.lyrics = "pending local line"
            viewModel.triggerAutoSave()
        }
        viewModel.refreshCloudBackupState()

        await viewModel.restoreBackupNow()

        let stored = try #require(harness.context.fetch(FetchDescriptor<SongProject>()).first)
        #expect(!viewModel.cloudBackupLastResultIsError, "\(viewModel.cloudBackupStatusText)")
        #expect(viewModel.saveStatus == .saved)
        #expect(viewModel.currentProjectId == project.id)
        #expect(viewModel.lyrics == "pending local line")
        #expect(stored.id == project.id && stored.lyrics == "pending local line")
    }

    @MainActor
    @Test func restorePreservesEditMadeDuringAwaitWhenRemoteDeletesOpenSong() async throws {
        let harness = try await makeHarness()
        let project = SongProject(id: "open-song", title: "Local", lyrics: "saved line", theme: "calm")
        harness.context.insert(project)
        try harness.context.save()
        let viewModel = EditorViewModel(keychainStore: InMemoryKeychainStore(), backupService: harness.service)
        viewModel.modelContext = harness.context
        viewModel.loadProject(project)
        let remote = SyncBlob(deletions: [
            SyncDeletion(projectId: project.id, deletedAt: Int64(Date().timeIntervalSince1970 * 1_000) + 3_600_000)
        ])
        harness.drive.seed(name: SyncBlob.driveFileName,
                           content: try remote.encodedManifest())
        harness.drive.beforeManifestWrite = {
            viewModel.lyrics = "typed while restore awaited"
            viewModel.triggerAutoSave()
        }
        viewModel.refreshCloudBackupState()

        await viewModel.restoreBackupNow()
        #expect(!viewModel.cloudBackupLastResultIsError, "\(viewModel.cloudBackupStatusText)")

        let projects = try harness.context.fetch(FetchDescriptor<SongProject>())
        #expect(projects.first(where: { $0.id == project.id }) == nil)
        #expect(viewModel.lyrics == "typed while restore awaited")
        #expect(viewModel.currentProjectId != project.id)
        #expect(projects.first(where: { $0.id == viewModel.currentProjectId })?.lyrics == "typed while restore awaited")
    }


    @MainActor
    @Test func restoreClearsUneditedOpenSongWhenRemoteTombstoneWins() async throws {
        let harness = try await makeHarness()
        let project = SongProject(id: "open-song", title: "Local", lyrics: "saved line", theme: "calm")
        harness.context.insert(project)
        try harness.context.save()
        let viewModel = EditorViewModel(keychainStore: InMemoryKeychainStore(), backupService: harness.service)
        viewModel.modelContext = harness.context
        viewModel.loadProject(project)
        let remote = SyncBlob(deletions: [
            SyncDeletion(projectId: project.id, deletedAt: Int64(Date().timeIntervalSince1970 * 1_000) + 3_600_000)
        ])
        harness.drive.seed(name: SyncBlob.driveFileName,
                           content: try remote.encodedManifest())
        viewModel.refreshCloudBackupState()

        await viewModel.restoreBackupNow()

        #expect(!viewModel.cloudBackupLastResultIsError, "\(viewModel.cloudBackupStatusText)")
        let songs = try harness.context.fetch(FetchDescriptor<SongProject>())
        #expect(songs.count == 1 && songs.first?.id != project.id && songs.first?.lyrics == "saved line")
        #expect(viewModel.currentProjectId == nil)
        #expect(viewModel.lyrics.isEmpty)
        #expect(viewModel.showWelcome)
    }

    @MainActor
    @Test func restorePreservesOutgoingAWhenSwitchingToUnchangedBDuringAwait() async throws {
        let harness = try await makeHarness()
        let first = SongProject(id: "song-a", title: "A", lyrics: "saved A")
        let second = SongProject(id: "song-b", title: "B", lyrics: "saved B")
        harness.context.insert(first)
        harness.context.insert(second)
        try harness.context.save()
        let viewModel = EditorViewModel(keychainStore: InMemoryKeychainStore(), backupService: harness.service)
        viewModel.modelContext = harness.context
        viewModel.loadProject(first)
        viewModel.lyrics = "pending A"
        let remote = SyncBlob(projects: [
            SyncSongProject(id: first.id, title: "Remote A", lyrics: "remote A", theme: "",
                            updatedAt: Date().addingTimeInterval(3_600))
        ])
        harness.drive.seed(name: SyncBlob.driveFileName,
                           content: try remote.encodedManifest())
        harness.drive.beforeManifestWrite = { viewModel.loadProject(second) }
        viewModel.refreshCloudBackupState()

        await viewModel.restoreBackupNow()

        let projects = try harness.context.fetch(FetchDescriptor<SongProject>())
        #expect(!viewModel.cloudBackupLastResultIsError, "\(viewModel.cloudBackupStatusText)")
        #expect(projects.first(where: { $0.id == first.id })?.lyrics == "remote A")
        #expect(projects.first(where: { $0.id == second.id })?.lyrics == "saved B")
        #expect(viewModel.currentProjectId == second.id)
        #expect(viewModel.lyrics == "saved B")
        #expect(projects.contains { $0.id != first.id && $0.id != second.id && $0.lyrics == "pending A" })
    }

    @MainActor
    @Test func restorePreservesEditOnAThenNavigationToBDuringAwait() async throws {
        let harness = try await makeHarness()
        let first = SongProject(id: "song-a", title: "A", lyrics: "saved A")
        let second = SongProject(id: "song-b", title: "B", lyrics: "saved B")
        let localAudio = Data([0x31, 0x32, 0x33, 0x34])
        let recordingURL = try RecordingFiles.localURL(
            projectId: first.id, fileName: "late-take.m4a", memosRoot: harness.memosRoot
        )
        try FileManager.default.createDirectory(at: recordingURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try localAudio.write(to: recordingURL)
        harness.context.insert(first)
        harness.context.insert(second)
        try harness.context.save()
        // As the app wires it: the editor and the backup share one library.
        let viewModel = EditorViewModel(keychainStore: InMemoryKeychainStore(), backupService: harness.service, recordingLibrary: harness.service.library)
        viewModel.modelContext = harness.context
        await viewModel.recordingsLaunchTask?.value
        viewModel.loadProject(first)
        let remote = SyncBlob(projects: [
            SyncSongProject(id: first.id, title: "Remote A", lyrics: "remote A", theme: "",
                            updatedAt: Date().addingTimeInterval(3_600))
        ])
        harness.drive.seed(name: SyncBlob.driveFileName,
                           content: try remote.encodedManifest())
        harness.drive.beforeManifestWrite = {
            viewModel.lyrics = "late edit on A"
            viewModel.triggerAutoSave()
            viewModel.loadProject(second)
        }
        viewModel.refreshCloudBackupState()

        await viewModel.restoreBackupNow()

        let projects = try harness.context.fetch(FetchDescriptor<SongProject>())
        #expect(!viewModel.cloudBackupLastResultIsError, "\(viewModel.cloudBackupStatusText)")
        #expect(projects.first(where: { $0.id == first.id })?.lyrics == "remote A")
        #expect(projects.first(where: { $0.id == second.id })?.lyrics == "saved B")
        #expect(viewModel.currentProjectId == second.id && viewModel.lyrics == "saved B")
        let recovered = try #require(projects.first { $0.id != first.id && $0.id != second.id && $0.lyrics == "late edit on A" })
        #expect(harness.audios(recovered.id) == [localAudio])
        // The copy is taken in with the name it had.
        #expect(await viewModel.reconcileRecordings())
        let recoveredNames = try harness.context.fetch(FetchDescriptor<Recording>()).filter { $0.projectId == recovered.id }.map(\.displayName)
        #expect(recoveredNames == ["late-take.m4a"])
    }

    @MainActor
    @Test func restoreKeepsEditedBAfterRecoveringOutgoingA() async throws {
        let harness = try await makeHarness()
        let first = SongProject(id: "song-a", title: "A", lyrics: "saved A")
        let second = SongProject(id: "song-b", title: "B", lyrics: "saved B")
        harness.context.insert(first)
        harness.context.insert(second)
        try harness.context.save()
        let viewModel = EditorViewModel(keychainStore: InMemoryKeychainStore(), backupService: harness.service)
        viewModel.modelContext = harness.context
        viewModel.loadProject(first)
        viewModel.lyrics = "pending A"
        let remote = SyncBlob(projects: [
            SyncSongProject(id: first.id, title: "Remote A", lyrics: "remote A", theme: "",
                            updatedAt: Date().addingTimeInterval(3_600))
        ])
        harness.drive.seed(name: SyncBlob.driveFileName,
                           content: try remote.encodedManifest())
        harness.drive.beforeManifestWrite = {
            viewModel.loadProject(second)
            viewModel.lyrics = "pending B"
            viewModel.triggerAutoSave()
        }
        viewModel.refreshCloudBackupState()

        await viewModel.restoreBackupNow()

        let projects = try harness.context.fetch(FetchDescriptor<SongProject>())
        #expect(!viewModel.cloudBackupLastResultIsError, "\(viewModel.cloudBackupStatusText)")
        #expect(projects.first(where: { $0.id == first.id })?.lyrics == "remote A")
        #expect(projects.first(where: { $0.id == second.id })?.lyrics == "pending B")
        #expect(viewModel.currentProjectId == second.id)
        #expect(viewModel.lyrics == "pending B")
        #expect(projects.contains { $0.id != first.id && $0.id != second.id && $0.lyrics == "pending A" })
    }

    @MainActor
    @Test(arguments: ["update", "tombstone", "outgoingA", "failedRecoverySave"])
    func restoreKeepsDestinationRecordingsWithDestinationDraft(_ mode: String) async throws {
        let harness = try await makeHarness()
        let first = SongProject(id: "song-a", title: "A", lyrics: "saved A")
        let second = SongProject(id: "song-b", title: "B", lyrics: "saved B")
        let firstAudio = Data([0xa1, 0xa2, 0xa3])
        let secondAudio = Data([0xb1, 0xb2, 0xb3])
        for (project, bytes) in [(first, firstAudio), (second, secondAudio)] {
            let url = try RecordingFiles.localURL(
                projectId: project.id, fileName: "take.m4a", memosRoot: harness.memosRoot
            )
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try bytes.write(to: url)
            harness.context.insert(project)
        }
        try harness.context.save()
        var rejectedRecovery = false
        let viewModel = EditorViewModel(
            keychainStore: InMemoryKeychainStore(), backupService: harness.service,
            saveModelContext: { context in
                if mode == "failedRecoverySave" && !rejectedRecovery,
                   try context.fetch(FetchDescriptor<SongProject>()).contains(where: {
                       $0.id != first.id && $0.id != second.id && $0.lyrics == "pending B"
                   }) {
                    rejectedRecovery = true
                    throw CocoaError(.fileWriteUnknown)
                }
                try context.save()
            }
        )
        viewModel.modelContext = harness.context
        viewModel.loadProject(first)
        if mode == "outgoingA" { viewModel.lyrics = "pending A" }

        let remote: SyncBlob
        if mode == "update" {
            remote = SyncBlob(projects: [
                SyncSongProject(id: second.id, title: "Remote B", lyrics: "remote B", theme: "",
                                updatedAt: Date().addingTimeInterval(3_600))
            ])
        } else {
            remote = SyncBlob(deletions: [
                SyncDeletion(projectId: second.id,
                             deletedAt: Int64(Date().timeIntervalSince1970 * 1_000) + 3_600_000)
            ])
        }
        harness.drive.seed(name: SyncBlob.driveFileName,
                           content: try remote.encodedManifest())
        harness.drive.beforeManifestWrite = {
            viewModel.loadProject(second)
            viewModel.lyrics = "pending B"
            viewModel.triggerAutoSave()
        }
        viewModel.refreshCloudBackupState()

        await viewModel.restoreBackupNow()

        if mode == "failedRecoverySave" {
            #expect(rejectedRecovery)
            #expect(viewModel.cloudBackupLastResultIsError)
            #expect(viewModel.currentProjectId == nil)
            #expect(viewModel.lyrics == "pending B")
            viewModel.triggerAutoSave()
            await viewModel.waitForPendingAutoSaveForTesting()
        } else {
            #expect(!viewModel.cloudBackupLastResultIsError, "\(viewModel.cloudBackupStatusText)")
        }

        let projects = try harness.context.fetch(FetchDescriptor<SongProject>())
        let recoveredB = try #require(projects.first {
            $0.id != first.id && $0.id != second.id && $0.lyrics == "pending B"
        })
        #expect(viewModel.currentProjectId == recoveredB.id)
        #expect(viewModel.saveStatus == .saved)
        #expect(harness.audios(recoveredB.id) == [secondAudio])
        if mode == "update" {
            #expect(projects.first(where: { $0.id == second.id })?.lyrics == "remote B")
        } else {
            #expect(projects.first(where: { $0.id == second.id }) == nil)
            #expect(try harness.context.fetch(FetchDescriptor<SyncDeletionRecord>()).contains { $0.projectId == second.id })
            #expect(harness.audios(second.id).isEmpty)
        }
        if mode == "outgoingA" {
            let recoveredA = try #require(projects.first {
                $0.id != first.id && $0.id != second.id && $0.id != recoveredB.id && $0.lyrics == "pending A"
            })
            #expect(harness.audios(recoveredA.id) == [firstAudio])
        } else {
            #expect(harness.audios(first.id) == [firstAudio])
        }
    }

    @MainActor
    @Test func restoreDoesNotAutosaveOverAppliedRemoteRowDuringRecordingAwait() async throws {
        let harness = try await makeHarness()
        let project = SongProject(id: "song-a", title: "A", lyrics: "saved A")
        harness.context.insert(project)
        try harness.context.save()
        let viewModel = EditorViewModel(keychainStore: InMemoryKeychainStore(), backupService: harness.service)
        viewModel.modelContext = harness.context
        viewModel.loadProject(project)
        let remote = SyncBlob(
            projects: [SyncSongProject(id: project.id, title: "Remote A", lyrics: "remote A", theme: "",
                                       updatedAt: Date().addingTimeInterval(3_600))],
            recordings: [Self.lateTake.entry],
            deletions: [SyncDeletion(projectId: "cleanup", deletedAt: Int64(Date().timeIntervalSince1970 * 1_000) + 3_600_000)]
        )
        harness.drive.seed(name: SyncBlob.driveFileName,
                           content: try remote.encodedManifest())
        harness.drive.seed(name: Self.lateTake.entry.driveName, content: Self.lateTake.audio)
        harness.drive.afterManifestWrite = {
            viewModel.lyrics = "late local A"
            viewModel.triggerAutoSave()
            await viewModel.waitForPendingAutoSaveForTesting()
        }
        viewModel.refreshCloudBackupState()

        await viewModel.restoreBackupNow()

        let projects = try harness.context.fetch(FetchDescriptor<SongProject>())
        #expect(!viewModel.cloudBackupLastResultIsError, "\(viewModel.cloudBackupStatusText)")
        #expect(projects.first(where: { $0.id == project.id })?.lyrics == "remote A")
        #expect(viewModel.lyrics == "late local A")
        #expect(viewModel.currentProjectId != project.id)
        #expect(projects.first(where: { $0.id == viewModel.currentProjectId })?.lyrics == "late local A")
    }

    @MainActor
    @Test func restoreFailureAfterApplyKeepsRemoteAndLateLocalDraft() async throws {
        let harness = try await makeHarness()
        let project = SongProject(id: "song-a", title: "A", lyrics: "saved A")
        harness.context.insert(project)
        try harness.context.save()
        let viewModel = EditorViewModel(keychainStore: InMemoryKeychainStore(), backupService: harness.service)
        viewModel.modelContext = harness.context
        viewModel.loadProject(project)
        let remote = SyncBlob(
            projects: [SyncSongProject(id: project.id, title: "Remote A", lyrics: "remote A", theme: "",
                                       updatedAt: Date().addingTimeInterval(3_600))],
            recordings: [Self.lateTake.entry],
            deletions: [SyncDeletion(projectId: "cleanup", deletedAt: Int64(Date().timeIntervalSince1970 * 1_000) + 3_600_000)]
        )
        harness.drive.seed(name: SyncBlob.driveFileName,
                           content: try remote.encodedManifest())
        harness.drive.seed(name: Self.lateTake.entry.driveName, content: Self.lateTake.audio)
        harness.drive.afterManifestWrite = {
            viewModel.lyrics = "late local A"
            viewModel.triggerAutoSave()
            await viewModel.waitForPendingAutoSaveForTesting()
            throw BackupError.network("Synthetic failure after apply")
        }
        viewModel.refreshCloudBackupState()

        await viewModel.restoreBackupNow()

        let projects = try harness.context.fetch(FetchDescriptor<SongProject>())
        #expect(viewModel.cloudBackupLastResultIsError)
        #expect(projects.first(where: { $0.id == project.id })?.lyrics == "remote A")
        #expect(viewModel.lyrics == "late local A")
        #expect(viewModel.currentProjectId != project.id)
        #expect(projects.first(where: { $0.id == viewModel.currentProjectId })?.lyrics == "late local A")
    }

    @MainActor
    @Test(arguments: ["restoreRemote", "restoreTombstone"])
    func failedRecoverySaveKeepsRemoteIdentityAndAllowsOrdinaryRetry(_ mode: String) async throws {
        let harness = try await makeHarness()
        let project = SongProject(id: "song-a", title: "A", lyrics: "saved A")
        let localAudio = Data([0x11, 0x22, 0x33, 0x44])
        let recordingURL = try RecordingFiles.localURL(
            projectId: project.id, fileName: "original-take.m4a", memosRoot: harness.memosRoot
        )
        try FileManager.default.createDirectory(at: recordingURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try localAudio.write(to: recordingURL)
        harness.context.insert(project)
        try harness.context.save()
        var saveAttempts = 0
        var failedRecoverySave = false
        let viewModel = EditorViewModel(
            keychainStore: InMemoryKeychainStore(),
            backupService: harness.service,
            saveModelContext: { context in
                saveAttempts += 1
                if saveAttempts == 2 {
                    failedRecoverySave = true
                    throw CocoaError(.fileWriteUnknown)
                }
                try context.save()
            }
        )
        viewModel.modelContext = harness.context
        viewModel.loadProject(project)
        saveAttempts = 0
        // A draft typed after the initial flush still needs the editor's own
        // save. The service can only commit the earlier stored words.
        harness.drive.beforeManifestWrite = {
            viewModel.lyrics = "pending local A"
            viewModel.triggerAutoSave()
        }
        let remote: SyncBlob
        if mode == "restoreTombstone" {
            remote = SyncBlob(deletions: [
                SyncDeletion(projectId: project.id, deletedAt: Int64(Date().timeIntervalSince1970 * 1_000) + 3_600_000)
            ])
        } else {
            remote = SyncBlob(projects: [
                SyncSongProject(id: project.id, title: "Remote A", lyrics: "remote A", theme: "",
                                updatedAt: Date().addingTimeInterval(3_600))
            ])
        }
        harness.drive.seed(name: SyncBlob.driveFileName,
                           content: try remote.encodedManifest())
        viewModel.refreshCloudBackupState()

        await viewModel.restoreBackupNow()

        #expect(failedRecoverySave && saveAttempts == 2)
        #expect(viewModel.cloudBackupLastResultIsError)
        #expect(viewModel.currentProjectId == nil)
        #expect(!viewModel.showWelcome)
        #expect(viewModel.saveStatus == .idle)
        #expect(viewModel.lyrics == "pending local A")
        var projects = try harness.context.fetch(FetchDescriptor<SongProject>())
        if mode == "restoreTombstone" {
            #expect(projects.first(where: { $0.id == project.id }) == nil)
            #expect(try harness.context.fetch(FetchDescriptor<SyncDeletionRecord>()).contains { $0.projectId == project.id })
        } else {
            #expect(projects.first(where: { $0.id == project.id })?.lyrics == "remote A")
        }
        #expect(!projects.contains { $0.id != project.id && $0.lyrics == "pending local A" })

        viewModel.triggerAutoSave()
        await viewModel.waitForPendingAutoSaveForTesting()

        projects = try harness.context.fetch(FetchDescriptor<SongProject>())
        #expect(viewModel.saveStatus == .saved)
        #expect(viewModel.currentProjectId != nil && viewModel.currentProjectId != project.id)
        #expect(projects.first(where: { $0.id == viewModel.currentProjectId })?.lyrics == "pending local A")
        #expect(harness.audios(try #require(viewModel.currentProjectId)) == [localAudio])
        if mode == "restoreTombstone" {
            #expect(projects.first(where: { $0.id == project.id }) == nil)
            #expect(try harness.context.fetch(FetchDescriptor<SyncDeletionRecord>()).contains { $0.projectId == project.id })
            #expect(harness.audios(project.id).isEmpty)
        } else {
            #expect(projects.first(where: { $0.id == project.id })?.lyrics == "remote A")
        }
    }

    @MainActor
    @Test func manualBackupFlushesPendingEditAndLeavesTheLibraryAlone() async throws {
        let harness = try await makeHarness()
        let project = SongProject(id: "song-a", title: "A", lyrics: "saved A")
        harness.context.insert(project)
        try harness.context.save()
        let viewModel = EditorViewModel(keychainStore: InMemoryKeychainStore(), backupService: harness.service)
        viewModel.modelContext = harness.context
        viewModel.loadProject(project)
        viewModel.lyrics = "pending local A"
        let remote = SyncBlob(projects: [
            SyncSongProject(id: project.id, title: "Remote A", lyrics: "remote A", theme: "",
                            updatedAt: Date().addingTimeInterval(3_600))
        ])
        harness.drive.seed(name: SyncBlob.driveFileName,
                           content: try remote.encodedManifest())
        viewModel.refreshCloudBackupState()

        await viewModel.backUpNow()

        let projects = try harness.context.fetch(FetchDescriptor<SongProject>())
        #expect(!viewModel.cloudBackupLastResultIsError, "\(viewModel.cloudBackupStatusText)")
        #expect(projects.map(\.lyrics) == ["pending local A"])
        #expect(viewModel.lyrics == "pending local A")
        #expect(viewModel.currentProjectId == project.id)
        // The newer Drive copy stays in the backup; it reaches this device only on restore.
        let manifest = try SyncBlob.decodeManifest(try #require(harness.drive.content(named: SyncBlob.driveFileName)))
        #expect(manifest.projects.map(\.lyrics) == ["remote A"])
    }

    @MainActor
    @Test func manualBackupPreservesOutgoingAWhenSwitchingToBDuringAwait() async throws {
        let harness = try await makeHarness()
        let first = SongProject(id: "song-a", title: "A", lyrics: "saved A")
        let second = SongProject(id: "song-b", title: "B", lyrics: "saved B")
        harness.context.insert(first)
        harness.context.insert(second)
        try harness.context.save()
        let viewModel = EditorViewModel(keychainStore: InMemoryKeychainStore(), backupService: harness.service)
        viewModel.modelContext = harness.context
        viewModel.loadProject(first)
        viewModel.lyrics = "pending A"
        let remote = SyncBlob(projects: [
            SyncSongProject(id: first.id, title: "Remote A", lyrics: "remote A", theme: "",
                            updatedAt: Date().addingTimeInterval(3_600))
        ])
        harness.drive.seed(name: SyncBlob.driveFileName,
                           content: try remote.encodedManifest())
        harness.drive.beforeManifestWrite = { viewModel.loadProject(second) }
        viewModel.refreshCloudBackupState()

        await viewModel.backUpNow()

        let projects = try harness.context.fetch(FetchDescriptor<SongProject>())
        #expect(!viewModel.cloudBackupLastResultIsError, "\(viewModel.cloudBackupStatusText)")
        #expect(projects.first(where: { $0.id == first.id })?.lyrics == "pending A")
        #expect(projects.first(where: { $0.id == second.id })?.lyrics == "saved B")
        #expect(viewModel.currentProjectId == second.id)
        #expect(projects.count == 2)
    }

    @MainActor
    @Test func backgroundBackupFlushesPendingOpenDraftBeforeMerge() async throws {
        let harness = try await makeHarness()
        let project = SongProject(id: "song-a", title: "A", lyrics: "saved A")
        harness.context.insert(project)
        try harness.context.save()
        let viewModel = EditorViewModel(keychainStore: InMemoryKeychainStore(), backupService: harness.service)
        viewModel.modelContext = harness.context
        viewModel.loadProject(project)
        viewModel.lyrics = "pending local A"
        let remote = SyncBlob(projects: [
            SyncSongProject(id: project.id, title: "Remote A", lyrics: "remote A", theme: "",
                            updatedAt: Date().addingTimeInterval(3_600))
        ])
        harness.drive.seed(name: SyncBlob.driveFileName,
                           content: try remote.encodedManifest())
        viewModel.refreshCloudBackupState()

        await viewModel.runCloudBackupOnBackgroundIfPossible()

        let projects = try harness.context.fetch(FetchDescriptor<SongProject>())
        #expect(!viewModel.cloudBackupLastResultIsError, "\(viewModel.cloudBackupStatusText)")
        #expect(projects.map(\.lyrics) == ["pending local A"])
        #expect(viewModel.currentProjectId == project.id)
        #expect(harness.service.lastBackupAt != nil)
    }

    @MainActor
    @Test func failedRestoreLeavesOpenBufferAndPendingEditSavedLocally() async throws {
        let harness = try await makeHarness()
        let project = SongProject(id: "open-song", title: "Local", lyrics: "saved line", theme: "calm")
        harness.context.insert(project)
        try harness.context.save()
        let viewModel = EditorViewModel(keychainStore: InMemoryKeychainStore(), backupService: harness.service)
        viewModel.modelContext = harness.context
        viewModel.loadProject(project)
        viewModel.lyrics = "pending line before failed restore"
        viewModel.triggerAutoSave()
        viewModel.refreshCloudBackupState()

        await viewModel.restoreBackupNow()

        let projects = try harness.context.fetch(FetchDescriptor<SongProject>())
        #expect(viewModel.cloudBackupLastResultIsError)
        #expect(viewModel.currentProjectId == project.id)
        #expect(viewModel.lyrics == "pending line before failed restore")
        #expect(projects.first(where: { $0.id == project.id })?.lyrics == "pending line before failed restore")
    }

    @MainActor
    @Test func editorImportWithSameIdSongsKeepsRecordingPrecedenceAndPublishesItUnchanged() async throws {
        let harness = try await makeHarness()
        let viewModel = EditorViewModel(keychainStore: InMemoryKeychainStore(), backupService: harness.service)
        let sleep = HeldBackupSleep(viewModel)
        viewModel.modelContext = harness.context
        let open = SongProject(id: "open-song", title: "Open", lyrics: "open words", updatedAt: Date(timeIntervalSince1970: 1_700_000_000))
        harness.context.insert(open)
        try Self.seedSameIdPair(harness, trashed: false)
        // The same take, same id and audio: here with a repaired time, in the archive with its recorded one,
        // which `resolve` would put on the row (A37).
        let audio = Data([5, 5])
        let repaired = SyncRecording(id: UUID().uuidString.lowercased(), projectId: "open-song", fileName: "take.m4a", bytes: 2,
                                     sha256: RecordingBackupManifest.sha256Hex(audio), uploadedAt: Date(timeIntervalSince1970: 9_000), precedenceRepaired: true)
        try harness.service.library.commitRestored(audio, entry: repaired, origin: .restored, context: harness.context)
        try harness.context.save()
        var recorded = repaired
        recorded.uploadedAt = Date(timeIntervalSince1970: 1_000)
        recorded.precedenceRepaired = false
        let archive = try SyncBlob(projects: [SyncSongProject(id: "open-song", title: "Open", lyrics: "open words", theme: "", updatedAt: Date(timeIntervalSince1970: 1_700_000_000))],
                                   recordings: [recorded]).encodedManifest()
        viewModel.loadProject(open)
        viewModel.refreshCloudBackupState()

        await viewModel.importBackupFile(archive)

        #expect(viewModel.cloudBackupLastResultIsError)
        #expect(viewModel.cloudBackupStatusText == "Import failed: Two songs on this device share the ID pair. The merge into this device's song library was stopped. Your open edits remain in the local library.")
        // Pending in the editor's context, and durable in a fresh one.
        let held = try #require(try harness.context.fetch(FetchDescriptor<Recording>()).first { $0.id == repaired.id })
        #expect(held.uploadedAt == Date(timeIntervalSince1970: 9_000) && held.precedenceRepaired)
        let stored = try #require(try ModelContext(harness.container).fetch(FetchDescriptor<Recording>()).first { $0.id == repaired.id })
        #expect(stored.uploadedAt == Date(timeIntervalSince1970: 9_000) && stored.precedenceRepaired)

        // The backup the import scheduled: a plain backup, which never applies.
        let holding = await sleep.waitUntilHolding()
        #expect(holding)
        await sleep.release { harness.drive.content(named: SyncBlob.driveFileName) != nil && !viewModel.cloudBackupIsWorking }
        let manifest = try SyncBlob.decodeManifest(try #require(harness.drive.content(named: SyncBlob.driveFileName)))
        let entry = try #require(manifest.recordings.first { $0.id == repaired.id })
        #expect(entry.uploadedAt == Date(timeIntervalSince1970: 9_000) && entry.precedenceRepaired)
        #expect(manifest.projects.filter { $0.id == "pair" }.count == 1)
        #expect(!viewModel.cloudBackupLastResultIsError)
        #expect(viewModel.cloudBackupStatusText == "")
    }

    @MainActor
    @Test func editorRestoreWithSameIdSongsReportsTheError() async throws {
        let harness = try await makeHarness()
        let viewModel = EditorViewModel(keychainStore: InMemoryKeychainStore(), backupService: harness.service)
        let sleep = HeldBackupSleep(viewModel)
        viewModel.modelContext = harness.context
        let open = SongProject(id: "open-song", title: "Open", lyrics: "open words", updatedAt: Date(timeIntervalSince1970: 1_700_000_000))
        harness.context.insert(open)
        try Self.seedSameIdPair(harness, trashed: false)
        harness.drive.seed(name: SyncBlob.driveFileName, content: try Self.incomingArchive())
        viewModel.loadProject(open)
        viewModel.refreshCloudBackupState()

        await viewModel.restoreBackupNow()

        let description = "Two songs on this device share the ID pair. The merge into this device's song library was stopped."
        #expect(viewModel.cloudBackupLastResultIsError)
        #expect(viewModel.cloudBackupStatusText == "Restore failed: \(description) Your open edits remain in the local library.")
        #expect(harness.service.backgroundBackupFailureDescription == description)

        // The backup `finishAutomaticBackupRun` scheduled after the failure: a plain backup, which never applies.
        let holding = await sleep.waitUntilHolding()
        #expect(holding)
        await sleep.release { harness.service.backgroundBackupFailureDescription == nil && !viewModel.cloudBackupIsWorking }
        #expect(harness.service.backgroundBackupFailureDescription == nil)
        #expect(!viewModel.cloudBackupLastResultIsError)
        #expect(viewModel.cloudBackupStatusText == "")
    }

    /// A failure reason that already ends in a full stop keeps one; a reason without one gains one.
    @MainActor
    @Test(arguments: [
        ("same-id", "Restore failed: Two songs on this device share the ID pair. The merge into this device's song library was stopped. Your open edits remain in the local library."),
        ("missing-audio", "Restore failed: 1 recording in the backup has no audio on Google Drive: lost.m4a. Your open edits remain in the local library."),
    ])
    func editorRestoreFailureStatusEndsTheReasonWithOneFullStop(seed: String, expected: String) async throws {
        let harness = try await makeHarness()
        let viewModel = EditorViewModel(keychainStore: InMemoryKeychainStore(), backupService: harness.service)
        viewModel.modelContext = harness.context
        let open = SongProject(id: "open-song", title: "Open", lyrics: "open words", updatedAt: Date(timeIntervalSince1970: 1_700_000_000))
        harness.context.insert(open)
        if seed == "same-id" {
            try Self.seedSameIdPair(harness, trashed: false)
            harness.drive.seed(name: SyncBlob.driveFileName, content: try Self.incomingArchive())
        } else {
            let entry = SyncRecording(projectId: "song", fileName: "lost.m4a", bytes: 3, sha256: RecordingBackupManifest.sha256Hex(Data([1, 2, 3])))
            harness.drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(
                projects: [SyncSongProject(id: "song", title: "Song", lyrics: "words", theme: "", updatedAt: Date(timeIntervalSince1970: 1))],
                recordings: [entry]
            ).encodedManifest())
        }
        viewModel.loadProject(open)
        viewModel.refreshCloudBackupState()

        await viewModel.restoreBackupNow()

        #expect(viewModel.cloudBackupLastResultIsError)
        #expect(viewModel.cloudBackupStatusText == expected)

        // Cancel the backup scheduled after the failure, still in its delay, so none runs after the test.
        await viewModel.disconnectGoogleDrive()
        #expect(viewModel.cloudBackupStatusText == "Disconnected from Google Drive.")
    }

    @Test @MainActor func oneLinersRoundTripDriveAndZip() async throws {
        let source = try await makeHarness()
        let root = source.memosRoot.deletingLastPathComponent().appendingPathComponent("one-liners")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let audio = Data("voice".utf8)
        try audio.write(to: root.appendingPathComponent("take.m4a"))
        let line = OneLiner(text: "Light tonight", audioFileName: "take.m4a", audioDuration: 1.2346, usedInProjectId: "song")
        source.context.insert(line)
        source.context.insert(TrashedOneLiner(oneLiner: OneLiner(text: "saved")))
        try source.context.save()
        let zip = try source.service.exportArchive(modelContext: source.context).data
        let files = try BackupArchive.unzip(zip)
        #expect(files["one-liners/take.m4a"] == audio)
        let manifest = try SyncBlob.decodeManifest(#require(files["manifest.json"]))
        let row = try #require(manifest.oneLiners.first { $0.id == line.id })
        #expect(row.audioDurationMs == 1235)
        #expect(row.usedInProjectId == "song")
        #expect(row.audioSha256 == RecordingBackupManifest.sha256Hex(audio))
        try await source.service.backupNow(modelContext: source.context)
        #expect(source.drive.contents(named: "ol_" + line.id) == [audio])
        let target = try await makeHarness(oauthProvider: FakeOAuthProvider(), drive: source.drive)
        try await target.service.restoreNow(modelContext: target.context)
        let restored = try #require(try target.context.fetch(FetchDescriptor<OneLiner>()).first)
        #expect(restored.syllableCount == line.syllableCount && restored.syllableCount > 0)
        #expect(try target.context.fetch(FetchDescriptor<TrashedOneLiner>()).count == 1)
        let url = target.memosRoot.deletingLastPathComponent().appendingPathComponent("one-liners/take.m4a")
        #expect(try Data(contentsOf: url) == audio)
        try FileManager.default.removeItem(at: url)
        restored.text = "newer local edit"
        try target.context.save()
        try await target.service.importArchive(zip, modelContext: target.context)
        #expect(try Data(contentsOf: url) == audio)
        #expect(restored.text == "newer local edit")
    }

    @Test @MainActor func earlierArchivesRespectRestoresAndPermanentDeletion() async throws {
        let device = try await makeHarness()
        let store = OneLinersStore(context: device.context, snapshotURL: nil, defaults: device.defaults)
        let line = try store.add(text: "Somewhere tonight")
        let active = try device.service.exportArchive(modelContext: device.context).data
        let trash = try store.trash(line, now: Date().addingTimeInterval(-60))
        let old = try device.service.exportArchive(modelContext: device.context).data
        let restored = try store.restore(trash)
        try store.updateText(restored, to: "A new light")
        try await device.service.importArchive(old, modelContext: device.context)
        #expect(try store.all().map(\.text) == ["A new light"])
        try store.permanentlyDelete(store.trash(restored))
        try await device.service.importArchive(active, modelContext: device.context)
        try await device.service.importArchive(old, modelContext: device.context)
        #expect(try store.all().isEmpty)
        #expect(try device.context.fetch(FetchDescriptor<TrashedOneLiner>()).isEmpty)
    }

    @Test @MainActor func corruptOneLinerAudioNeverBecomesPlayableOrMarksRestoreSuccessful() async throws {
        let device = try await makeHarness()
        let bytes = Data([1, 2])
        let line = SyncOneLiner(id: "line", text: "Hello", createdAt: 123, audioDurationMs: 52,
                                audioFileName: "voice.m4a", audioBytes: 2, audioSha256: RecordingBackupManifest.sha256Hex(bytes))
        let manifest = try SyncBlob(oneLiners: [line]).encodedManifest()
        device.drive.seed(name: SyncBlob.driveFileName, content: manifest)
        await #expect(throws: BackupError.missingRemoteRecordings(["voice.m4a"])) {
            try await device.service.backupNow(modelContext: device.context)
        }
        #expect(device.service.lastBackupAt == nil)
        device.drive.seed(name: "ol_line", content: Data([3, 4]))
        await #expect(throws: BackupError.damagedRemoteRecordings(["voice.m4a"])) {
            try await device.service.restoreNow(modelContext: device.context)
        }
        #expect(device.service.lastBackupAt == nil)
        let url = device.memosRoot.deletingLastPathComponent().appendingPathComponent("one-liners/voice.m4a")
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }

    @Test @MainActor func oversizedOneLinerLeavesTheWordsAndOtherBackupsAvailable() async throws {
        let device = try await makeHarness()
        let folder = device.memosRoot.deletingLastPathComponent().appendingPathComponent("one-liners")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent("long.m4a")
        try Data(repeating: 1, count: Int(SyncRecording.maxBytes) + 1).write(to: file)
        device.context.insert(OneLiner(text: "Still here", audioFileName: "long.m4a"))
        try device.context.save()
        try await device.service.backupNow(modelContext: device.context)
        #expect(device.service.lastReport?.leftOutRecordings == ["long.m4a"])
        let archive = try device.service.exportArchive(modelContext: device.context)
        let files = try BackupArchive.unzip(archive.data)
        let manifest = try SyncBlob.decodeManifest(#require(files["manifest.json"]))
        let row = try #require(manifest.oneLiners.first)
        #expect(row.text == "Still here")
        #expect(row.audioBytes == nil && row.audioSha256 == nil)
        #expect(files["one-liners/long.m4a"] == nil)
        #expect(device.service.lastReport?.leftOutRecordings == ["long.m4a"])
        try await device.service.restoreNow(modelContext: device.context)
        #expect(try RecordingFiles.facts(file).size == SyncRecording.maxBytes + 1)
    }

    @Test func newestDriveLineWinsOnlyWhenTheDeviceHasNoCopy() {
        func blob(_ text: String) -> SyncBlob {
            SyncBlob(oneLiners: [SyncOneLiner(id: "line", text: text, createdAt: 1, audioDurationMs: 0)])
        }
        let remote = [blob("earlier"), blob("newer")]
        #expect(SyncOneLiner.merge([SyncBlob()] + remote).first?.text == "newer")
        #expect(SyncOneLiner.merge([blob("local edit")] + remote).first?.text == "local edit")
    }

    @Test func oneLinerPathsAreBasenamesOnly() {
        for name in ["../bad", "a/b", "a\\b", "a..b", "pending"] {
            let row = SyncOneLiner(id: "id", text: "", createdAt: 0, audioDurationMs: 0, audioFileName: name)
            #expect(throws: (any Error).self) { try row.validate() }
        }
    }

    @MainActor
    func makeHarness() async throws -> BackupHarness {
        try await makeHarness(oauthProvider: FakeOAuthProvider())
    }

    @MainActor
    private func makeHarness(oauthProvider: OAuthAccessTokenProvider, drive shared: FakeDriveClient? = nil) async throws -> BackupHarness {
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("BackupCoreTests-\(UUID().uuidString)", isDirectory: true)
        // On disk, so a relaunch can open the same store afresh (`reopened()`).
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        let container = try ModelContainer(for: BackupHarness.schema, configurations: [BackupHarness.configuration(scratch)])
        let memosRoot = scratch.appendingPathComponent("voice-memos", isDirectory: true)
        let drive = shared ?? FakeDriveClient()
        let secrets = FakeBackupSecretStore()
        let defaults = UserDefaults(suiteName: scratch.lastPathComponent)!
        let service = BackupService(
            driveClient: drive,
            oauthProvider: oauthProvider,
            secretStore: secrets,
            defaults: defaults,
            memosRoot: memosRoot,
            trashRoot: scratch.appendingPathComponent("voice-memos-trash", isDirectory: true)
        )
        service.library.context = container.mainContext
        // Changes need a successful check of the recordings (A33).
        try await service.library.reconcile(context: container.mainContext)
        return BackupHarness(container: container, drive: drive, secrets: secrets, service: service, memosRoot: memosRoot, defaults: defaults)
    }
}

@MainActor
struct BackupHarness {
    let container: ModelContainer
    let drive: FakeDriveClient
    fileprivate let secrets: FakeBackupSecretStore
    let service: BackupService
    let memosRoot: URL
    let defaults: UserDefaults

    var context: ModelContext { container.mainContext }

    static let schema = Schema([OneLiner.self, TrashedOneLiner.self, SongProject.self, TrashedSongProject.self, SyncDeletionRecord.self, SyncRecordingDeletion.self, Recording.self])
    static func configuration(_ scratch: URL) -> ModelConfiguration {
        ModelConfiguration(schema: schema, url: scratch.appendingPathComponent("library.store"), cloudKitDatabase: .none)
    }

    /// As after a relaunch: a new container on the same store file, new settings
    /// over the same suite, a new service and library; only what was persisted (and
    /// Drive, and the keychain) carries over.
    func reopened() async throws -> BackupHarness {
        let scratch = memosRoot.deletingLastPathComponent()
        let container = try ModelContainer(for: Self.schema, configurations: [Self.configuration(scratch)])
        let defaults = UserDefaults(suiteName: scratch.lastPathComponent)!
        let service = BackupService(
            driveClient: drive, oauthProvider: FakeOAuthProvider(), secretStore: secrets, defaults: defaults, memosRoot: memosRoot,
            trashRoot: scratch.appendingPathComponent("voice-memos-trash", isDirectory: true)
        )
        service.library.context = container.mainContext
        try await service.library.reconcile(context: container.mainContext)
        return BackupHarness(container: container, drive: drive, secrets: secrets, service: service, memosRoot: memosRoot, defaults: defaults)
    }

    /// A finished memo, as the recorder or an import leaves it; the app's
    /// recordings library picks it up straight away.
    func writeMemo(_ data: Data, projectId: String, fileName: String) async throws {
        try writeFile(data, projectId: projectId, fileName: fileName)
        try await service.library.reconcile(context: context)
    }

    func rowId(_ displayName: String) throws -> String {
        try #require(try context.fetch(FetchDescriptor<Recording>()).first { $0.displayName == displayName && $0.trashedAt == nil }?.id)
    }

    /// A recording's file: `<id>.m4a` in its song's folder (A36).
    func file(_ id: String, _ projectId: String) -> URL {
        memosRoot.appendingPathComponent("\(projectId)/\(id).m4a")
    }

    /// The audio of every file in a song's folder.
    func audios(_ projectId: String) -> Set<Data> {
        let folder = memosRoot.appendingPathComponent(projectId, isDirectory: true)
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return Set(names.compactMap { try? Data(contentsOf: folder.appendingPathComponent($0)) })
    }

    func writeFile(_ data: Data, projectId: String, fileName: String) throws {
        let url = try RecordingFiles.localURL(projectId: projectId, fileName: fileName, memosRoot: memosRoot)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url)
    }

    /// A v3 manifest under RAI3 and one RAI1 recording, as the passphrase builds wrote them.
    func seedLegacyBackup(audio: Data) throws {
        let entry = SyncRecordingManifestEntry(
            projectId: "old-song", fileName: "take.m4a",
            driveName: RecordingBackupManifest.legacyDriveName(projectId: "old-song", fileName: "take.m4a"),
            sizeBytes: Int64(audio.count), modifiedAt: Date(timeIntervalSince1970: 1_700_000_000),
            sha256: RecordingBackupManifest.sha256Hex(audio)
        )
        let legacy = LegacySyncBlob(
            projects: [SyncSongProject(id: "old-song", title: "Old Song", lyrics: "from the old backup", theme: "", updatedAt: Date(timeIntervalSince1970: 1_700_000_000))],
            recordings: [entry],
            savedAt: Date(timeIntervalSince1970: 1_700_000_000),
            savedByClientId: "old-device"
        )
        drive.seed(name: LegacySyncBlob.driveFileName, content: try SyncRepairContractChecks.rawEnvelope(SyncJSON.encoder.encode(legacy), magic: "RAI3"))
        drive.seed(name: entry.driveName, content: try SyncRepairContractChecks.rawEnvelope(audio, magic: "RAI1"))
    }
}

/// Holds the editor's automatic-backup delay until the test releases it.
@MainActor
private final class HeldBackupSleep {
    private var waiting: [CheckedContinuation<Void, Never>] = []

    init(_ viewModel: EditorViewModel) {
        viewModel.automaticBackupSleep = { [weak self] _ in
            guard let self else { return }
            await withCheckedContinuation { self.waiting.append($0) }
        }
    }

    /// True once a scheduled backup waits on its delay (bounded at about 10 s).
    func waitUntilHolding() async -> Bool {
        for _ in 0..<1_000 where waiting.isEmpty { try? await Task.sleep(for: .milliseconds(10)) }
        return !waiting.isEmpty
    }

    /// Ends every held delay, then waits (bounded at about 10 s) until `done` holds.
    func release(until done: () -> Bool) async {
        let woken = waiting
        waiting = []
        woken.forEach { $0.resume() }
        for _ in 0..<1_000 where !done() { try? await Task.sleep(for: .milliseconds(10)) }
    }
}

private final class FakeOAuthProvider: OAuthAccessTokenProvider {
    var isConfigured = true
    var hasRefreshToken = true
    var accessTokenError: Error?
    private(set) var revokeCalls = 0

    func accessToken(interactive: Bool) async throws -> String {
        if let accessTokenError { throw accessTokenError }
        return "fake-token"
    }

    func revokeAndForget() async -> Bool {
        revokeCalls += 1
        hasRefreshToken = false
        return true
    }
}

private final class FakeBackupSecretStore: BackupSecretStore {
    private var values: [String: String] = [:]

    func string(for key: String) -> String? {
        values[key]
    }

    func setString(_ value: String, for key: String) {
        values[key] = value
    }

    func deleteString(for key: String) {
        values.removeValue(forKey: key)
    }
}

/// What a stubbed endpoint received. Each stub subclass has its own, so the
/// parameterized revoke cases can run in parallel without sharing state.
private final class StubLog: @unchecked Sendable {
    private let lock = NSLock()
    private var entries: [(request: URLRequest, body: String)] = []

    func record(_ request: URLRequest, body: String) { lock.withLock { entries.append((request, body)) } }
    func reset() { lock.withLock { entries = [] } }
    var requests: [URLRequest] { lock.withLock { entries.map(\.request) } }
    var bodies: [String] { lock.withLock { entries.map(\.body) } }
}

/// Answers every request offline with the subclass's status code.
private class RevokeStub: URLProtocol, @unchecked Sendable {
    nonisolated class var status: Int { 200 }
    nonisolated class var log: StubLog { fatalError("use a subclass") }

    nonisolated override class func canInit(with request: URLRequest) -> Bool { true }
    nonisolated override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    nonisolated override func startLoading() {
        var body = request.httpBody
        if body == nil, let stream = request.httpBodyStream {
            stream.open()
            var data = Data()
            var buffer = [UInt8](repeating: 0, count: 1024)
            while stream.hasBytesAvailable {
                let read = stream.read(&buffer, maxLength: buffer.count)
                if read <= 0 { break }
                data.append(buffer, count: read)
            }
            stream.close()
            body = data
        }
        let stub = type(of: self)
        stub.log.record(request, body: String(decoding: body ?? Data(), as: UTF8.self))
        let response = HTTPURLResponse(url: request.url!, statusCode: stub.status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data())
        client?.urlProtocolDidFinishLoading(self)
    }

    nonisolated override func stopLoading() {}
}

private final class RevokeAccepted: RevokeStub, @unchecked Sendable {
    nonisolated static let shared = StubLog()
    nonisolated override class var status: Int { 200 }
    nonisolated override class var log: StubLog { shared }
}

private final class RevokeUnavailable: RevokeStub, @unchecked Sendable {
    nonisolated static let shared = StubLog()
    nonisolated override class var status: Int { 503 }
    nonisolated override class var log: StubLog { shared }
}

private final class PagingURLProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var pageTokens: [String?] = []

    static func reset() { pageTokens = [] }

    nonisolated override class func canInit(with request: URLRequest) -> Bool { true }
    nonisolated override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    nonisolated override func startLoading() {
        let token = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "pageToken" }?.value
        Self.pageTokens.append(token)
        let body = token == nil
            ? #"{"nextPageToken":"page-2","files":[{"id":"1","name":"rec_a_1.m4a"}]}"#
            : #"{"files":[{"id":"2","name":"rec_b_2.m4a"}]}"#
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    nonisolated override func stopLoading() {}
}

final class FakeDriveClient: DriveAppDataClient {
    private struct StoredFile {
        var file: DriveAppDataFile
        var content: Data
    }

    private var filesByName: [String: StoredFile] = [:]
    private var findCountsByName: [String: Int] = [:]
    private var replacementsByFindCount: [String: [Int: Data]] = [:]
    private var deleteFailuresByName: [String: Int] = [:]
    private var uploadsByName: [String: Int] = [:]
    private var manifestWritten = false
    var beforeManifestWrite: (@MainActor () throws -> Void)?
    /// Runs once, when the first recording is uploaded: another device writing meanwhile.
    var duringRecordingUpload: (@MainActor () throws -> Void)?
    /// Runs once, when the recording upload with that number (from 1) starts.
    var duringRecordingUploadNumber: [Int: @MainActor () throws -> Void] = [:]
    private var recordingUploads = 0
    /// Kept revisions per file id, oldest first, as Drive keeps them for every upload and update.
    private var revisionsById: [String: [(revision: DriveFileRevision, content: Data)]] = [:]
    private var revisionClock = 0

    private func recordRevision(fileId: String, content: Data, id: String? = nil) {
        revisionClock += 1
        let time = ISO8601DateFormatter().string(from: Date(timeIntervalSince1970: 1_800_000_000 + Double(revisionClock) * 60))
        revisionsById[fileId, default: []].append((DriveFileRevision(id: id ?? "rev-\(revisionClock)", modifiedTime: time, size: String(content.count), keepForever: false), content))
    }

    /// A newer kept revision of a file under a chosen id (Drive's ids are unique only within a file).
    func addRevision(fileId: String, id: String, content: Data) {
        recordRevision(fileId: fileId, content: content, id: id)
    }

    /// Every object under a name gone, as when raw audio was lost from Drive.
    func remove(named name: String) {
        filesByName.removeValue(forKey: name)
        extraFiles.removeAll { $0.file.name == name }
    }

    func revisionCount(ofFileNamed name: String) -> Int {
        filesByName[name].map { revisionsById[$0.file.id]?.count ?? 0 } ?? 0
    }

    private(set) var deleteCount = 0
    private(set) var pinCount = 0
    /// One-shot download failures by Drive file id.
    var downloadFailures: [String: BackupError] = [:]
    /// Runs before each download (a test cancels the run from here).
    var beforeDownload: (() -> Void)?
    /// Runs on the main actor before each download, given the file id (a local change mid-read).
    var duringDownload: (@MainActor (String) throws -> Void)?
    private(set) var downloadAttempts: [String] = []

    func listRevisions(fileId: String, accessToken: String) async throws -> [DriveFileRevision] {
        (revisionsById[fileId] ?? []).map(\.revision)
    }

    func keepRevisionForever(fileId: String, revisionId: String, accessToken: String) async throws {
        guard let index = revisionsById[fileId]?.firstIndex(where: { $0.revision.id == revisionId }) else { throw BackupError.revisionUnavailable }
        revisionsById[fileId]?[index].revision.keepForever = true
        pinCount += 1
    }

    /// As Drive: a binary revision's content is served only once it is kept forever.
    func downloadRevision(fileId: String, revisionId: String, accessToken: String) async throws -> Data {
        guard let kept = revisionsById[fileId]?.first(where: { $0.revision.id == revisionId }), kept.revision.keepForever == true else {
            throw BackupError.revisionUnavailable
        }
        return kept.content
    }
    /// Runs at the first download after the manifest upload: an await after the merge is applied.
    var afterManifestWrite: (@MainActor () async throws -> Void)?

    var uploadCount: Int { uploadsByName.values.reduce(0, +) }
    /// Manifests another device writes between this device's write and its read-back.
    var concurrentWrites: [Data] = []
    private var extraFiles: [StoredFile] = []

    /// A second file with the manifest's name, as two devices creating it at once leave.
    /// "dup" sorts before every other time this fake gives, so by default it is the older file.
    @discardableResult
    func seedDuplicateManifest(_ content: Data, modifiedTime: String = "dup") -> DriveAppDataFile {
        let file = DriveAppDataFile(id: UUID().uuidString, name: SyncBlob.driveFileName, modifiedTime: modifiedTime, version: "1")
        extraFiles.append(StoredFile(file: file, content: content))
        return file
    }

    /// Another device writing to an extra file (a kept duplicate) directly.
    func rewriteExtra(id: String, content: Data, modifiedTime: String) {
        guard let index = extraFiles.firstIndex(where: { $0.file.id == id }) else { return }
        extraFiles[index].file.modifiedTime = modifiedTime
        extraFiles[index].content = content
        recordRevision(fileId: id, content: content)
    }

    var manifestCount: Int { (filesByName[SyncBlob.driveFileName] == nil ? 0 : 1) + extraFiles.count }

    /// A second raw object under a recording's name (two uploads at once), with the given id.
    func seedDuplicateRecording(_ entry: SyncRecording, content: Data, id: String) {
        let properties = ["id": entry.id, "projectId": entry.projectId, "fileName": entry.fileName, "sha256": entry.sha256, "bytes": String(entry.bytes)]
        extraFiles.append(StoredFile(file: DriveAppDataFile(id: id, name: entry.driveName, modifiedTime: "dup", version: "1", appProperties: properties), content: content))
    }

    /// Another object under an existing name (two uploads at once), with its own content.
    func seedAnother(name: String, content: Data) {
        extraFiles.append(StoredFile(file: DriveAppDataFile(id: "~another-\(UUID().uuidString)", name: name, modifiedTime: "dup", version: "1"), content: content))
    }

    func objects(named name: String) -> Int { (filesByName[name] == nil ? 0 : 1) + extraFiles.filter { $0.file.name == name }.count }

    /// Every object's content under a name, the older first.
    func contents(named name: String) -> [Data] { extraFiles.filter { $0.file.name == name }.map(\.content) + (filesByName[name].map { [$0.content] } ?? []) }

    func uploads(named name: String) -> Int { uploadsByName[name] ?? 0 }

    func seed(name: String, content: Data, appProperties: [String: String]? = nil) {
        let file = DriveAppDataFile(id: UUID().uuidString, name: name, modifiedTime: "seed-\(UUID().uuidString)", version: UUID().uuidString, appProperties: appProperties)
        filesByName[name] = StoredFile(file: file, content: content)
    }

    /// Raw recording audio as a v4 writer leaves it, with its properties.
    func seedRecording(_ entry: SyncRecording, content: Data) {
        seed(name: entry.driveName, content: content, appProperties: [
            "id": entry.id, "projectId": entry.projectId, "fileName": entry.fileName, "sha256": entry.sha256, "bytes": String(entry.bytes),
        ])
    }

    func content(named name: String) -> Data? {
        filesByName[name]?.content
    }

    func appProperties(named name: String) -> [String: String]? {
        filesByName[name]?.file.appProperties
    }

    func replace(name: String, onFind findCount: Int, content: Data) {
        replacementsByFindCount[name, default: [:]][findCount] = content
    }

    func failNextDelete(named name: String) {
        deleteFailuresByName[name, default: 0] += 1
    }

    func findFile(named name: String, accessToken: String) async throws -> DriveAppDataFile? {
        let findCount = (findCountsByName[name] ?? 0) + 1
        findCountsByName[name] = findCount
        if let replacement = replacementsByFindCount[name]?[findCount] {
            seed(name: name, content: replacement)
        }
        return filesByName[name]?.file
    }

    func listFiles(prefix: String, accessToken: String) async throws -> [DriveAppDataFile] {
        (filesByName.values.map(\.file) + extraFiles.map(\.file)).filter { $0.name.hasPrefix(prefix) }
    }

    func downloadFile(id: String, accessToken: String) async throws -> Data {
        downloadAttempts.append(id)
        beforeDownload?()
        if let hook = duringDownload { try await MainActor.run { try hook(id) } }
        if let failure = downloadFailures.removeValue(forKey: id) { throw failure }
        if let extra = extraFiles.first(where: { $0.file.id == id }) { return extra.content }
        guard let (name, stored) = filesByName.first(where: { $0.value.file.id == id }).map({ ($0.key, $0.value) }) else {
            throw BackupError.remoteFileMissing
        }
        if manifestWritten, name != SyncBlob.driveFileName, let hook = afterManifestWrite {
            afterManifestWrite = nil
            try await hook()
        }
        if name == SyncBlob.driveFileName, manifestWritten, let concurrent = concurrentWrites.first {
            // Another device wrote right after this one: its manifest is what reads back.
            concurrentWrites.removeFirst()
            filesByName[name] = StoredFile(file: DriveAppDataFile(id: stored.file.id, name: name, modifiedTime: "concurrent", version: UUID().uuidString), content: concurrent)
            return concurrent
        }
        return stored.content
    }

    func uploadNewFile(named name: String, mimeType: String, content: Data, appProperties: [String: String]?, accessToken: String) async throws -> DriveAppDataFile {
        try await runManifestWriteHookIfNeeded(name: name)
        if name.hasPrefix("rec_"), let hook = duringRecordingUpload {
            duringRecordingUpload = nil
            try await MainActor.run { try hook() }
        }
        if name.hasPrefix("rec_") {
            recordingUploads += 1
            if let hook = duringRecordingUploadNumber.removeValue(forKey: recordingUploads) {
                try await MainActor.run { try hook() }
            }
        }
        let file = DriveAppDataFile(id: UUID().uuidString, name: name, modifiedTime: "upload-\(UUID().uuidString)", version: UUID().uuidString, appProperties: appProperties)
        // As on Drive, a new file beside any other with the same name.
        if name.hasPrefix("rec_"), let existing = filesByName[name] { extraFiles.append(existing) }
        filesByName[name] = StoredFile(file: file, content: content)
        recordRevision(fileId: file.id, content: content)
        uploadsByName[name, default: 0] += 1
        return file
    }

    func updateFile(id: String, mimeType: String, content: Data, appProperties: [String: String]?, accessToken: String) async throws -> DriveAppDataFile {
        // A kept duplicate can be the newest, so the one written: updated in place, as Drive does.
        if let extra = extraFiles.first(where: { $0.file.id == id })?.file {
            try await runManifestWriteHookIfNeeded(name: extra.name)
            rewriteExtra(id: id, content: content, modifiedTime: "update-\(UUID().uuidString)")
            uploadsByName[extra.name, default: 0] += 1
            return extraFiles.first { $0.file.id == id }?.file ?? extra
        }
        guard let name = filesByName.first(where: { $0.value.file.id == id })?.key else { throw BackupError.invalidResponse }
        try await runManifestWriteHookIfNeeded(name: name)
        let existing = filesByName[name]?.file
        let file = DriveAppDataFile(
            id: existing?.id ?? id,
            name: existing?.name ?? name,
            modifiedTime: "update-\(UUID().uuidString)",
            version: UUID().uuidString,
            appProperties: appProperties ?? existing?.appProperties
        )
        filesByName[name] = StoredFile(file: file, content: content)
        recordRevision(fileId: file.id, content: content)
        uploadsByName[name, default: 0] += 1
        return file
    }

    func deleteFile(id: String, accessToken: String) async throws {
        deleteCount += 1
        if let index = extraFiles.firstIndex(where: { $0.file.id == id }) {
            extraFiles.remove(at: index)
            return
        }
        guard let name = filesByName.first(where: { $0.value.file.id == id })?.key else { return }
        if let failures = deleteFailuresByName[name], failures > 0 {
            deleteFailuresByName[name] = failures - 1
            throw BackupError.network("Synthetic recording cleanup failure")
        }
        filesByName.removeValue(forKey: name)
    }

    private func runManifestWriteHookIfNeeded(name: String) async throws {
        guard name == SyncBlob.driveFileName else { return }
        manifestWritten = true
        guard let hook = beforeManifestWrite else { return }
        beforeManifestWrite = nil
        try await MainActor.run { try hook() }
    }
}

/// Round 13 audit regressions on the Drive side.
extension BackupCoreTests {
    /// Every file's bytes under the quarantine folder.
    @MainActor
    private func quarantined(_ harness: BackupHarness) -> [Data] {
        let root = RecordingFiles.quarantineRoot(for: harness.memosRoot)
        guard let walker = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey]) else { return [] }
        return walker.compactMap { $0 as? URL }
            .filter { (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true }
            .compactMap { try? Data(contentsOf: $0) }
    }

    /// BLOCKER 3 (T1.34): migration removes only the old objects it verified; another
    /// object under the same name with other audio is kept and counted.
    @MainActor
    @Test func migrationKeepsAnOldObjectItDidNotVerifyUnderTheSameName() async throws {
        let harness = try await makeHarness()
        harness.secrets.setString(passphrase, for: "drive-sync-passphrase")
        let oldAudio = Data([8, 6, 7, 5])
        try harness.seedLegacyBackup(audio: oldAudio)
        let name = RecordingBackupManifest.legacyDriveName(projectId: "old-song", fileName: "take.m4a")
        let other = try SyncRepairContractChecks.rawEnvelope(Data([1, 2, 3]), magic: "RAI1")
        harness.drive.seedAnother(name: name, content: other)

        try await harness.service.backupNow(modelContext: harness.context)

        #expect(harness.service.lastReport?.migratedLegacyBackup == true)
        #expect(harness.drive.contents(named: name) == [other])
        #expect(harness.service.lastReport?.retainedLegacyObjects == 1)
    }

    /// BLOCKER 4 (T1.35, A41): a recording that loses to a tombstone only by a
    /// repaired time leaves the manifest, but its raw object stays on Drive, reported.
    @MainActor
    @Test func aRepairedRecordingLosingToATombstoneKeepsItsDriveObject() async throws {
        let harness = try await makeHarness()
        let audio = Data([5, 5])
        let entry = SyncRecording(id: UUID().uuidString.lowercased(), projectId: "S", fileName: "take.m4a", bytes: 2,
                                  sha256: RecordingBackupManifest.sha256Hex(audio), uploadedAt: Date(timeIntervalSince1970: 9_000), precedenceRepaired: true)
        harness.drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(
            recordings: [entry], deletions: [SyncDeletion(projectId: "S", recordingId: entry.id, fileName: "take.m4a", deletedAt: 5_000_000)]
        ).encodedManifest())
        harness.drive.seedRecording(entry, content: audio)

        try await harness.service.backupNow(modelContext: harness.context)
        try await harness.service.backupNow(modelContext: harness.context)

        #expect(try SyncBlob.decodeManifest(try #require(harness.drive.content(named: SyncBlob.driveFileName))).recordings.isEmpty)
        #expect(harness.drive.content(named: entry.driveName) == audio)
        #expect(harness.service.lastReport?.deferredRepairedCleanup == ["take.m4a"])
    }

    /// BLOCKER 8 (T1.44): a restore whose tombstone removes a recording held here
    /// only in its row keeps that audio in quarantine.
    @MainActor
    @Test func aRestoreTombstoneKeepsTheAudioOfARowOnNoDisk() async throws {
        let harness = try await makeHarness()
        harness.context.insert(SongProject(id: "song", title: "Song", updatedAt: Date(timeIntervalSince1970: 1)))
        let row = Recording(projectId: "song", displayName: "take.m4a", audio: Data([6, 6, 6]), recordedAt: Date(timeIntervalSince1970: 1_000))
        harness.context.insert(row)
        try harness.context.save()
        harness.drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(
            projects: [SyncSongProject(id: "song", title: "Song", lyrics: "", theme: "", updatedAt: Date(timeIntervalSince1970: 1))],
            deletions: [SyncDeletion(projectId: "song", recordingId: row.id, fileName: "take.m4a", deletedAt: 5_000_000)]
        ).encodedManifest())

        try await harness.service.restoreNow(modelContext: harness.context)

        #expect(try harness.context.fetch(FetchDescriptor<Recording>()).isEmpty)
        #expect(quarantined(harness).contains(Data([6, 6, 6])))
    }

    /// BLOCKER 9 (T2.42): a live recording whose song is not on this device is
    /// judged by its own time; an older tombstone does not remove it.
    @MainActor
    @Test func aRecordingWithoutItsSongIsJudgedByItsOwnTime() async throws {
        let harness = try await makeHarness()
        try await harness.writeMemo(Data([4, 2]), projectId: "orphan", fileName: "take.m4a")
        let id = try harness.rowId("take.m4a")
        harness.drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(
            deletions: [SyncDeletion(projectId: "orphan", recordingId: id, fileName: "take.m4a", deletedAt: 1_000_000)]
        ).encodedManifest())

        try await harness.service.restoreNow(modelContext: harness.context)

        #expect(try harness.context.fetch(FetchDescriptor<Recording>()).map(\.id) == [id])
        #expect(try Data(contentsOf: harness.file(id, "orphan")) == Data([4, 2]))
    }
}

/// Songs only Drive holds, with a repaired time, that a tombstone here removes (A41).
extension BackupCoreTests {
    @MainActor
    private func recoveredSongs(_ harness: BackupHarness) throws -> [SongRecoveryStore.Song] {
        try SongRecoveryStore.all(memosRoot: harness.memosRoot)
    }

    @MainActor
    @Test func aRemoteOnlyRepairedSongRemovedByATombstoneHereIsKeptBeforeTheManifestIsWritten() async throws {
        let harness = try await makeHarness()
        harness.context.insert(SyncDeletionRecord(projectId: "remote", deletedAt: 5_000_000))
        try harness.context.save()
        harness.drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(projects: [
            SyncSongProject(id: "remote", title: "Remote", lyrics: "only on Drive", theme: "", updatedAt: Date(timeIntervalSince1970: 9_000), precedenceRepaired: true),
        ]).encodedManifest())

        try await harness.service.backupNow(modelContext: harness.context)

        let manifest = try SyncBlob.decodeManifest(try #require(harness.drive.content(named: SyncBlob.driveFileName)))
        #expect(manifest.projects.isEmpty)
        #expect(try recoveredSongs(harness).map { $0.project?.lyrics } == ["only on Drive"])
        #expect(harness.service.lastReport?.recoveredRepairedSongs == ["Remote"])
        // A second run keeps the one copy.
        try await harness.service.backupNow(modelContext: harness.context)
        #expect(try recoveredSongs(harness).count == 1)
    }

    @MainActor
    @Test func aRemoteOnlyRepairedTrashSongRemovedByATombstoneHereIsKept() async throws {
        let harness = try await makeHarness()
        harness.context.insert(SyncDeletionRecord(projectId: "binned", deletedAt: 5_000_000))
        try harness.context.save()
        let trashedAt = Date(timeIntervalSince1970: 9_500)
        harness.drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(trashed: [
            SyncTrashedSongProject(id: "binned", title: "Binned", lyrics: "trash on Drive", theme: "", updatedAt: Date(timeIntervalSince1970: 9_000),
                                   deletedAt: trashedAt, deleteAfter: trashedAt.addingTimeInterval(trashRetentionInterval),
                                   precedenceRepaired: true, trashedAtRepaired: true),
        ]).encodedManifest())

        try await harness.service.backupNow(modelContext: harness.context)

        let manifest = try SyncBlob.decodeManifest(try #require(harness.drive.content(named: SyncBlob.driveFileName)))
        #expect(manifest.trashed.isEmpty)
        #expect(try recoveredSongs(harness).map { $0.trashed?.lyrics } == ["trash on Drive"])
        #expect(harness.service.lastReport?.recoveredRepairedSongs == ["Binned"])
    }
}

/// Round 14: repaired songs are kept at the one apply boundary every path shares.
extension BackupCoreTests {
    /// BLOCKER 2: Import removing a repaired song (active, or in Trash) here keeps
    /// it first, with its repair marks.
    @MainActor
    @Test(arguments: [false, true])
    func importKeepsARepairedSongItRemoves(inTrash: Bool) async throws {
        let harness = try await makeHarness()
        if inTrash {
            let trash = TrashedSongProject(id: "s", title: "Binned", lyrics: "only here", theme: "", updatedAt: Date(timeIntervalSince1970: 9_000),
                                           deletedAt: Date(timeIntervalSince1970: 9_500), deleteAfter: Date(timeIntervalSince1970: 9_500).addingTimeInterval(trashRetentionInterval))
            trash.precedenceRepaired = true
            trash.trashedAtRepaired = true
            harness.context.insert(trash)
        } else {
            let song = SongProject(id: "s", title: "Repaired", lyrics: "only here", theme: "", updatedAt: Date(timeIntervalSince1970: 9_000))
            song.precedenceRepaired = true
            harness.context.insert(song)
        }
        try harness.context.save()
        let manifest = try SyncBlob(deletions: [SyncDeletion(projectId: "s", deletedAt: 5_000_000)]).encodedManifest()

        try await harness.service.importArchive(manifest, modelContext: harness.context)

        #expect(try harness.context.fetch(FetchDescriptor<SongProject>()).isEmpty)
        #expect(try harness.context.fetch(FetchDescriptor<TrashedSongProject>()).isEmpty)
        let kept = try #require(try SongRecoveryStore.all(memosRoot: harness.memosRoot).first)
        #expect((kept.project?.lyrics ?? kept.trashed?.lyrics) == "only here")
        #expect(kept.project?.precedenceRepaired ?? (kept.trashed?.precedenceRepaired == true && kept.trashed?.trashedAtRepaired == true))
        #expect(harness.service.lastReport?.recoveredRepairedSongs == [inTrash ? "Binned" : "Repaired"])
    }

    /// BLOCKER 2: when the copy cannot be kept, the import stops and removes nothing.
    @MainActor
    @Test func anImportWhoseRecoveryCopyFailsRemovesNothing() async throws {
        let harness = try await makeHarness()
        let song = SongProject(id: "s", title: "Repaired", lyrics: "only here", theme: "", updatedAt: Date(timeIntervalSince1970: 9_000))
        song.precedenceRepaired = true
        harness.context.insert(song)
        try harness.context.save()
        // The recovery folder cannot be made: a file stands at its path.
        let root = SongRecoveryStore.root(for: harness.memosRoot)
        try FileManager.default.createDirectory(at: root.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data([0]).write(to: root)
        let manifest = try SyncBlob(deletions: [SyncDeletion(projectId: "s", deletedAt: 5_000_000)]).encodedManifest()

        await #expect(throws: (any Error).self) { try await harness.service.importArchive(manifest, modelContext: harness.context) }

        #expect(try harness.context.fetch(FetchDescriptor<SongProject>()).map(\.lyrics) == ["only here"])
        #expect(try harness.context.fetch(FetchDescriptor<SyncDeletionRecord>()).isEmpty)
    }

    /// SHOULD 7: the recovery copy keeps both repair marks, read back as decoded values.
    @MainActor
    @Test func aRecoveryCopyKeepsItsRepairMarks() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("SongRecovery-\(UUID().uuidString)/voice-memos", isDirectory: true)
        let trashed = SyncTrashedSongProject(id: "t", title: "T", lyrics: "words", theme: "", updatedAt: Date(timeIntervalSince1970: 300.25),
                                             deletedAt: Date(timeIntervalSince1970: 400), deleteAfter: Date(timeIntervalSince1970: 400).addingTimeInterval(trashRetentionInterval),
                                             precedenceRepaired: true, trashedAtRepaired: true)
        let active = SyncSongProject(id: "a", title: "A", lyrics: "w", theme: "", updatedAt: Date(timeIntervalSince1970: 300), precedenceRepaired: true)
        try SongRecoveryStore.keep(.init(trashed: trashed), memosRoot: root)
        try SongRecoveryStore.keep(.init(project: active), memosRoot: root)

        let kept = try SongRecoveryStore.all(memosRoot: root)
        let keptTrash = try #require(kept.first { $0.id == "t" }?.trashed)
        #expect(keptTrash.precedenceRepaired && keptTrash.trashedAtRepaired && keptTrash.updatedAt.epochMilliseconds == 300_250)
        #expect(kept.first { $0.id == "a" }?.project?.precedenceRepaired == true)
    }
}

/// Round 14: repaired times through migration and export, and damaged records.
extension BackupCoreTests {
    /// T2.37, T2.38: songs in the old backup without a time are repaired; one a
    /// tombstone here covers loses (A41) but is kept in the recovery folder, and the
    /// old backup counts as preserved and is removed.
    @MainActor
    @Test func olderBackupSongsWithoutATimeAreRepairedAndALosingOneIsKept() async throws {
        let harness = try await makeHarness()
        harness.secrets.setString(passphrase, for: "drive-sync-passphrase")
        harness.context.insert(SyncDeletionRecord(projectId: "gone", deletedAt: 5_000_000))
        harness.context.insert(SyncDeletionRecord(projectId: "binned", deletedAt: 5_000_000))
        try harness.context.save()
        let legacy = LegacySyncBlob(
            projects: [SyncSongProject(id: "kept", title: "Kept", lyrics: "a", theme: "", updatedAt: Date(timeIntervalSince1970: 0)),
                       SyncSongProject(id: "gone", title: "Gone", lyrics: "only in the old backup", theme: "", updatedAt: Date(timeIntervalSince1970: 0))],
            // A Trash entry with no deletion time but a recorded edit time: its deletion
            // time is the repair the tombstone beats (A38), not its edit time.
            trashed: [SyncTrashedSongProject(id: "binned", title: "Binned", lyrics: "old trash", theme: "", updatedAt: Date(timeIntervalSince1970: 9_000),
                                             deletedAt: Date(timeIntervalSince1970: 0), deleteAfter: Date(timeIntervalSince1970: 0))],
            recordings: [], savedAt: Date(timeIntervalSince1970: 1_700_000_000), savedByClientId: "old-device"
        )
        harness.drive.seed(name: LegacySyncBlob.driveFileName, content: try SyncRepairContractChecks.rawEnvelope(SyncJSON.encoder.encode(legacy), magic: "RAI3"))

        try await harness.service.backupNow(modelContext: harness.context)

        let manifest = try SyncBlob.decodeManifest(try #require(harness.drive.content(named: SyncBlob.driveFileName)))
        #expect(manifest.projects.map(\.id) == ["kept"])
        #expect(manifest.projects.first.map { $0.precedenceRepaired && $0.updatedAt.epochMilliseconds > 0 } == true)
        #expect(harness.service.lastReport?.migratedLegacyBackup == true)
        #expect(harness.drive.content(named: LegacySyncBlob.driveFileName) == nil)
        let kept = try SongRecoveryStore.all(memosRoot: harness.memosRoot)
        #expect(Set(kept.map { $0.project?.lyrics ?? $0.trashed?.lyrics ?? "" }) == ["only in the old backup", "old trash"])
        #expect(kept.first { $0.id == "binned" }?.trashed.map { $0.trashedAtRepaired && !$0.precedenceRepaired } == true)
        #expect(manifest.trashed.isEmpty)
    }

    /// T2.40: export fixes a missing time on the row itself (kept) before writing.
    @MainActor
    @Test func exportFixesAMissingSongTimeOnTheRowFirst() async throws {
        let harness = try await makeHarness()
        let song = SongProject(id: "s", title: "S", updatedAt: Date(timeIntervalSince1970: 0))
        harness.context.insert(song)
        try harness.context.save()

        let archive = try harness.service.exportArchive(modelContext: harness.context, now: Date())

        let manifest = try SyncBlob.decodeManifest(try #require(BackupArchive.unzip(archive.data)["manifest.json"]))
        #expect(song.precedenceRepaired && song.updatedAt.epochMilliseconds > 0)
        #expect(manifest.projects.map(\.updatedAt) == [song.updatedAt] && manifest.projects.first?.precedenceRepaired == true)
        #expect(!harness.context.hasChanges)
    }

    /// T3.34, T3.35: a damaged first-seen record is set aside and reported; songs
    /// here and from Drive without a time still get one, as repairs.
    @MainActor
    @Test func aDamagedBackupTimeRecordIsSetAsideAndTimesAreStillRepaired() async throws {
        let harness = try await makeHarness()
        harness.defaults.set("garbage", forKey: "backup-first-seen-times")
        harness.context.insert(SongProject(id: "local", title: "L", updatedAt: Date(timeIntervalSince1970: 0)))
        try harness.context.save()
        // A manifest whose song has no time at all.
        var fields: [String: Any] = ["version": 4, "savedAt": "2026-01-02T03:04:05.006Z", "savedByClientId": "other", "platform": "android",
                                     "projects": [["id": "remote", "title": "R", "lyrics": "", "theme": ""]],
                                     "trashed": [], "recordings": [], "deletions": []]
        fields["manifestSha256"] = CanonicalJSON.sha256Hex(try JSONValue(any: fields))
        harness.drive.seed(name: SyncBlob.driveFileName, content: try JSONSerialization.data(withJSONObject: fields))

        try await harness.service.backupNow(modelContext: harness.context)

        #expect(harness.service.repairStateDamaged)
        #expect(harness.defaults.string(forKey: "backup-first-seen-times.damaged") == "garbage")
        let manifest = try SyncBlob.decodeManifest(try #require(harness.drive.content(named: SyncBlob.driveFileName)))
        #expect(Set(manifest.projects.map(\.id)) == ["local", "remote"])
        #expect(manifest.projects.allSatisfy { $0.precedenceRepaired && $0.updatedAt.epochMilliseconds > 0 })
    }

    /// T3.41: cleanup proof an earlier build kept by Drive id cannot show content:
    /// the object it names is kept and counted while it is there.
    @MainActor
    @Test func olderCleanupProofKeepsItsObjectAndIsCounted() async throws {
        let harness = try await makeHarness()
        let audio = Data([1, 2])
        let entry = SyncRecording(id: UUID().uuidString.lowercased(), projectId: "S", fileName: "t.m4a", bytes: 2,
                                  sha256: RecordingBackupManifest.sha256Hex(audio), uploadedAt: Date(timeIntervalSince1970: 1_000))
        harness.drive.seedRecording(entry, content: audio)
        let fileId = try #require(try await harness.drive.listFiles(prefix: entry.driveName, accessToken: "t").first?.id)
        harness.defaults.set([fileId: "v1"], forKey: "backup-proven-covered-objects")
        harness.drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(deletions: [SyncDeletion(projectId: "S", deletedAt: 5_000_000)]).encodedManifest())

        try await harness.service.backupNow(modelContext: harness.context)

        #expect(harness.drive.content(named: entry.driveName) == audio)
        #expect(harness.service.lastReport?.unresolvedCleanup == 1)
    }

    /// T3.42: a cleanup record that cannot be read runs no cleanup; it is kept and reported.
    @MainActor
    @Test func anUnreadableCleanupRecordRunsNoCleanup() async throws {
        let harness = try await makeHarness()
        let audio = Data([3, 3])
        let entry = SyncRecording(id: UUID().uuidString.lowercased(), projectId: "S", fileName: "t.m4a", bytes: 2,
                                  sha256: RecordingBackupManifest.sha256Hex(audio), uploadedAt: Date(timeIntervalSince1970: 1_000))
        harness.drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(recordings: [entry], deletions: [SyncDeletion(projectId: "S", deletedAt: 5_000_000)]).encodedManifest())
        harness.drive.seedRecording(entry, content: audio)
        harness.defaults.set(Data("garbage".utf8), forKey: "backup-proven-covered-recordings")

        try await harness.service.backupNow(modelContext: harness.context)

        #expect(harness.drive.content(named: entry.driveName) == audio)
        #expect(harness.service.lastReport?.cleanupDeferred == true)
        #expect(harness.defaults.data(forKey: "backup-proven-covered-recordings") == Data("garbage".utf8))
    }
}

extension BackupCoreTests {
    /// A song held here and a different version of it on Drive (its Trash copy, with
    /// other words), both with repaired times, removed by a tombstone: each version is
    /// kept by its content, not skipped because the id is held here.
    @MainActor
    @Test func everyVersionOfARemovedRepairedSongIsKeptByContent() async throws {
        let harness = try await makeHarness()
        let local = SongProject(id: "s", title: "Here", lyrics: "local words", theme: "", updatedAt: Date(timeIntervalSince1970: 9_000))
        local.precedenceRepaired = true
        harness.context.insert(local)
        harness.context.insert(SyncDeletionRecord(projectId: "s", deletedAt: 5_000_000))
        try harness.context.save()
        let trashedAt = Date(timeIntervalSince1970: 9_600)
        harness.drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(trashed: [
            SyncTrashedSongProject(id: "s", title: "There", lyrics: "drive words", theme: "", updatedAt: Date(timeIntervalSince1970: 9_500),
                                   deletedAt: trashedAt, deleteAfter: trashedAt.addingTimeInterval(trashRetentionInterval),
                                   precedenceRepaired: true, trashedAtRepaired: true),
        ]).encodedManifest())

        try await harness.service.backupNow(modelContext: harness.context)

        let manifest = try SyncBlob.decodeManifest(try #require(harness.drive.content(named: SyncBlob.driveFileName)))
        #expect(manifest.projects.isEmpty && manifest.trashed.isEmpty)
        let kept = try SongRecoveryStore.all(memosRoot: harness.memosRoot)
        #expect(Set(kept.map { $0.project?.lyrics ?? $0.trashed?.lyrics ?? "" }) == ["local words", "drive words"])
        #expect(Set(harness.service.lastReport?.recoveredRepairedSongs ?? []) == ["Here", "There"])
    }
}


/// Round 15: Import's inputs are normalized once, for resolution and recovery alike.
extension BackupCoreTests {
    /// A manifest whose songs carry no time at all, so no repair mark either.
    @MainActor
    private func timelessManifest(active: Bool) throws -> Data {
        let song: [String: Any] = ["id": "s", "title": "Imported", "lyrics": "only in the archive", "theme": ""]
        var fields: [String: Any] = ["version": 4, "savedAt": "2026-01-02T03:04:05.006Z", "savedByClientId": "other", "platform": "android",
                                     "projects": active ? [song] : [], "trashed": active ? [] : [song], "recordings": [],
                                     "deletions": [["projectId": "s", "deletedAt": 5_000_000]]]
        fields["manifestSha256"] = CanonicalJSON.sha256Hex(try JSONValue(any: fields))
        return try JSONSerialization.data(withJSONObject: fields)
    }

    /// SHOULD 2: a song only in the imported archive, with no time (so no repair mark
    /// until it is normalized), that the archive's own tombstone removes, is kept.
    @MainActor
    @Test(arguments: [true, false])
    func importKeepsATimelessSongOnlyInTheArchive(active: Bool) async throws {
        let harness = try await makeHarness()

        try await harness.service.importArchive(try timelessManifest(active: active), modelContext: harness.context)

        #expect(try harness.context.fetch(FetchDescriptor<SongProject>()).isEmpty)
        let kept = try #require(try SongRecoveryStore.all(memosRoot: harness.memosRoot).first)
        #expect((kept.project?.lyrics ?? kept.trashed?.lyrics) == "only in the archive")
        #expect(kept.project?.precedenceRepaired ?? kept.trashed?.precedenceRepaired == true)
    }

    /// SHOULD 2: when that copy cannot be written, the import stops: no tombstone is stored.
    @MainActor
    @Test func anImportStopsWhenAnArchiveOnlySongCannotBeKept() async throws {
        let harness = try await makeHarness()
        let root = SongRecoveryStore.root(for: harness.memosRoot)
        try FileManager.default.createDirectory(at: root.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data([0]).write(to: root)

        await #expect(throws: (any Error).self) { try await harness.service.importArchive(try timelessManifest(active: true), modelContext: harness.context) }

        #expect(try harness.context.fetch(FetchDescriptor<SyncDeletionRecord>()).isEmpty)
    }
}

extension BackupCoreTests {
    /// SHOULD 3: a tombstone without a time is local state only. A Restore with one in
    /// the store runs; the manifest it writes, and an export, never carry it; what it
    /// names is not brought back from Drive; other tombstones apply.
    @MainActor
    @Test func anUndatedTombstoneStaysLocalThroughRestoreAndExport() async throws {
        let harness = try await makeHarness()
        harness.context.insert(SongProject(id: "song", title: "Song", updatedAt: Date(timeIntervalSince1970: 1)))
        let heldId = UUID().uuidString.lowercased()
        harness.context.insert(SyncRecordingDeletion(projectId: "song", recordingId: heldId, fileName: "held.m4a", deletedAt: 0))
        try harness.context.save()
        let audio = Data([6, 6])
        let held = SyncRecording(id: heldId, projectId: "song", fileName: "held.m4a", bytes: 2, sha256: RecordingBackupManifest.sha256Hex(audio),
                                 uploadedAt: Date(timeIntervalSince1970: 1_000))
        harness.drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(
            projects: [SyncSongProject(id: "song", title: "Song", lyrics: "", theme: "", updatedAt: Date(timeIntervalSince1970: 1))],
            recordings: [held], deletions: [SyncDeletion(projectId: "gone", deletedAt: 5_000_000)]
        ).encodedManifest())
        harness.drive.seedRecording(held, content: audio)

        try await harness.service.restoreNow(modelContext: harness.context)

        let manifest = try SyncBlob.decodeManifest(try #require(harness.drive.content(named: SyncBlob.driveFileName)))
        #expect(!manifest.deletions.contains { $0.recordingId == heldId })
        #expect(manifest.deletions.map(\.projectId) == ["gone"])
        #expect(!FileManager.default.fileExists(atPath: harness.file(heldId, "song").path), "what it names is not brought back")
        #expect(try harness.context.fetch(FetchDescriptor<SyncRecordingDeletion>()).map(\.deletedAt) == [0])
        let archive = try harness.service.exportArchive(modelContext: harness.context, now: Date())
        let exported = try SyncBlob.decodeManifest(try #require(BackupArchive.unzip(archive.data)["manifest.json"]))
        #expect(!exported.deletions.contains { $0.recordingId == heldId })
    }
}


extension BackupCoreTests {
    /// SHOULD 3: a tombstone without a time that arrives while a restore downloads
    /// the recording it names keeps that recording from being restored.
    @MainActor
    @Test func anUndatedTombstoneArrivingDuringTheDownloadKeepsTheRecordingOut() async throws {
        let harness = try await makeHarness()
        harness.context.insert(SongProject(id: "song", title: "Song", updatedAt: Date(timeIntervalSince1970: 1)))
        try harness.context.save()
        let audio = Data([8, 2])
        let entry = SyncRecording(id: UUID().uuidString.lowercased(), projectId: "song", fileName: "late.m4a", bytes: 2,
                                  sha256: RecordingBackupManifest.sha256Hex(audio), uploadedAt: Date(timeIntervalSince1970: 1_000))
        harness.drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(
            projects: [SyncSongProject(id: "song", title: "Song", lyrics: "", theme: "", updatedAt: Date(timeIntervalSince1970: 1))],
            recordings: [entry]
        ).encodedManifest())
        harness.drive.seedRecording(entry, content: audio)
        let context = harness.context
        harness.drive.afterManifestWrite = {
            context.insert(SyncRecordingDeletion(projectId: "song", recordingId: entry.id, fileName: "late.m4a", deletedAt: 0))
            try context.save()
        }

        try await harness.service.restoreNow(modelContext: harness.context)

        #expect(try harness.context.fetch(FetchDescriptor<Recording>()).isEmpty)
        #expect(!FileManager.default.fileExists(atPath: harness.file(entry.id, "song").path))
    }
}

extension BackupCoreTests {
    /// Round 18: a held recording does not take the name Drive gives it, on Back up
    /// or on Restore.
    @MainActor
    @Test func aHeldRecordingKeepsItsNameAgainstDrive() async throws {
        let harness = try await makeHarness()
        harness.context.insert(SongProject(id: "song", title: "Song", updatedAt: Date(timeIntervalSince1970: 1)))
        try harness.context.save()
        try await harness.writeMemo(Data([3, 9]), projectId: "song", fileName: "take.m4a")
        let id = try harness.rowId("take.m4a")
        harness.context.insert(SyncRecordingDeletion(projectId: "song", recordingId: id, fileName: "take.m4a", deletedAt: 0))
        try harness.context.save()
        let row = try #require(try harness.context.fetch(FetchDescriptor<Recording>()).first)
        var renamed = row.syncEntry
        renamed.fileName = "Drive name.m4a"
        harness.drive.seed(name: SyncBlob.driveFileName, content: try SyncBlob(
            projects: [SyncSongProject(id: "song", title: "Song", lyrics: "", theme: "", updatedAt: Date(timeIntervalSince1970: 1))],
            recordings: [renamed]
        ).encodedManifest())
        harness.drive.seedRecording(renamed, content: Data([3, 9]))

        try await harness.service.backupNow(modelContext: harness.context)
        #expect(row.displayName == "take.m4a")
        try await harness.service.restoreNow(modelContext: harness.context)
        #expect(row.displayName == "take.m4a")
    }
}
