import CryptoKit
import Darwin
import Foundation
import OSLog

nonisolated struct LocalGenerationMetrics: Sendable {
    let timeToFirstTokenMilliseconds: Double
    let totalDurationMilliseconds: Double
    let outputCharacters: Int
    let generatedTokenCount: Int
    let tokensPerSecond: Double
}


struct GGUFCustomModel: Codable, Identifiable, Equatable, Sendable {
    let id: String
    let displayName: String
    let fileName: String
}

nonisolated enum GGUFCustomModelRegistry {
    private static let key = "customGGUFModels"

    static func models(defaults: UserDefaults = .standard) -> [GGUFCustomModel] {
        guard let data = defaults.data(forKey: key),
              let models = try? JSONDecoder().decode([GGUFCustomModel].self, from: data) else {
            return []
        }
        return models
    }

    static func save(
        _ models: [GGUFCustomModel],
        defaults: UserDefaults = .standard
    ) {
        guard let data = try? JSONEncoder().encode(models) else { return }
        defaults.set(data, forKey: key)
    }

    static func register(
        _ model: GGUFCustomModel,
        defaults: UserDefaults = .standard
    ) {
        let updated = (models(defaults: defaults).filter { $0.id != model.id } + [model])
            .sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
        save(updated, defaults: defaults)
    }

    static func contains(
        fileName: String,
        defaults: UserDefaults = .standard
    ) -> Bool {
        models(defaults: defaults).contains { $0.fileName == fileName }
    }
}

nonisolated enum GGUFModelCatalog {
    static var models: [GGUFDownloadOption] { GGUFDownloadCatalog.options }

    static func descriptor(fileName: String) -> GGUFDownloadOption? {
        models.first { $0.fileName == fileName }
    }

    static func modelsDirectory(create: Bool) throws -> URL {
        try GGUFModelStorage.modelsDirectory(create: create)
    }

    static func validateFile(
        at url: URL,
        against model: GGUFDownloadOption,
        defaults: UserDefaults = .standard,
        cancellationCheck: () throws -> Void = {}
    ) throws {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        let fileBytes = (attributes[.size] as? NSNumber)?.int64Value ?? 0
        guard fileBytes == model.expectedBytes else {
            throw AIServiceError.localModelUnavailable(reason: "The downloaded model has an unexpected file size.")
        }

        let digest = try fileSHA256(at: url, cancellationCheck: cancellationCheck)
        guard digest == model.sha256 else {
            throw AIServiceError.localModelUnavailable(reason: "The downloaded model failed its integrity check.")
        }
        // A model installed before verified-artifact markers existed is marked on first load.
        GGUFVerifiedArtifactStore.record(sha256: model.sha256, at: url, defaults: defaults)
    }

    static func fileSHA256(at url: URL, cancellationCheck: () throws -> Void = {}) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        // read(upToCount:) returns autoreleased chunks. Without a pool per chunk they all
        // stay resident until this returns, which jetsams the app on a multi-GB model.
        while try autoreleasepool(invoking: {
            guard let data = try handle.read(upToCount: 1_048_576), !data.isEmpty else { return false }
            try cancellationCheck()
            hasher.update(data: data)
            return true
        }) {}
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    static func validateCustomFile(at url: URL) throws {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        guard let header = try handle.read(upToCount: 24), header.count == 24 else {
            throw AIServiceError.localModelUnavailable(reason: "The selected GGUF model is incomplete.")
        }
        let version = UInt32(header[4])
            | UInt32(header[5]) << 8
            | UInt32(header[6]) << 16
            | UInt32(header[7]) << 24
        guard header.prefix(4) == Data("GGUF".utf8), (2...3).contains(version) else {
            throw AIServiceError.localModelUnavailable(reason: "The selected file is not a GGUF model.")
        }
    }
}

nonisolated enum GGUFModelSelection {
    private static let key = "selectedGGUFModelFileName"
    private static let clearedKey = "ggufModelSelectionCleared"
    private static let stateLock = NSRecursiveLock()

    // Filename and revision must be observed/mutated together across UI and runner actors.
    static func withStateLock<T>(_ body: () throws -> T) rethrows -> T {
        stateLock.lock()
        defer { stateLock.unlock() }
        return try body()
    }

    struct Snapshot: Equatable, Sendable {
        let fileName: String?
        let revision: Int
    }

    static func snapshot(defaults: UserDefaults = .standard) -> Snapshot {
        withStateLock {
            Snapshot(fileName: currentFileName(defaults: defaults), revision: SynonymLocalRevision.current(defaults: defaults))
        }
    }

    static func captureForLoading(
        filePath: String,
        defaults: UserDefaults = .standard,
        readFileIdentity: (String) throws -> GGUFModelFileIdentity = GGUFModelFileIdentity.read(at:)
    ) throws -> (file: GGUFModelFileIdentity, selection: Snapshot) {
        let selection = snapshot(defaults: defaults)
        if let selected = selection.fileName, selected != URL(fileURLWithPath: filePath).lastPathComponent {
            throw AIServiceError.localModelUnavailable(reason: "The selected model changed before loading. Try again.")
        }
        let file = try readFileIdentity(filePath)
        guard snapshot(defaults: defaults) == selection else {
            throw AIServiceError.localModelUnavailable(reason: "The selected model changed while loading. Try again.")
        }
        return (file, selection)
    }

    static var currentFileName: String? {
        currentFileName(defaults: .standard)
    }

    static func currentFileName(defaults: UserDefaults) -> String? {
        return withStateLock {
            guard let fileName = defaults.string(forKey: key),
                  GGUFModelCatalog.descriptor(fileName: fileName) != nil
                    || GGUFCustomModelRegistry.contains(fileName: fileName, defaults: defaults) else {
                return nil
            }
            return fileName
        }
    }

    static func save(fileName: String, defaults: UserDefaults = .standard) {
        return withStateLock {
            guard GGUFModelCatalog.descriptor(fileName: fileName) != nil
                    || GGUFCustomModelRegistry.contains(fileName: fileName, defaults: defaults) else { return }
            defaults.set(fileName, forKey: key)
            defaults.removeObject(forKey: clearedKey)
            SynonymLocalRevision.advance(defaults: defaults)
        }
    }

    static func clear(defaults: UserDefaults = .standard) {
        return withStateLock {
            defaults.removeObject(forKey: key)
            SynonymLocalRevision.advance(defaults: defaults)
        }
    }

    /// True between `clearExplicitly` and the next `save`.
    static func isCleared(defaults: UserDefaults = .standard) -> Bool {
        withStateLock { defaults.bool(forKey: clearedKey) }
    }

    /// The user deleted the selected model: nothing is selected, and `preferredFileName`
    /// stops falling back to another installed model until the next explicit choice.
    static func clearExplicitly(defaults: UserDefaults = .standard) {
        withStateLock {
            defaults.removeObject(forKey: key)
            defaults.set(true, forKey: clearedKey)
            SynonymLocalRevision.advance(defaults: defaults)
        }
    }

    /// An explicit choice is honoured as saved; the fallback never picks a catalog model the
    /// device is short on memory for (`GGUFDownloadCatalog.needsMoreMemory`) and is off
    /// after `clearExplicitly` (the selected model was deleted) until the next `save`.
    static func preferredFileName(
        in installedFileNames: [String],
        selectedFileName: String? = currentFileName,
        defaults: UserDefaults = .standard,
        totalRAMBytes: UInt64 = ProcessInfo.processInfo.physicalMemory
    ) -> String? {
        let registered = Set(GGUFCustomModelRegistry.models(defaults: defaults).map(\.fileName))
        let catalog = GGUFModelCatalog.models.map(\.fileName)
        let installed = Set(installedFileNames.filter {
            $0 == URL(fileURLWithPath: $0).lastPathComponent &&
                (catalog.contains($0) || registered.contains($0))
        })
        if let selectedFileName, installed.contains(selectedFileName) { return selectedFileName }
        if isCleared(defaults: defaults) { return nil }
        let fits = GGUFModelCatalog.models
            .filter { !GGUFDownloadCatalog.needsMoreMemory($0, totalRAMBytes: totalRAMBytes) }
            .map(\.fileName)
        if let catalogMatch = fits.first(where: installed.contains) { return catalogMatch }
        return GGUFCustomModelRegistry.models(defaults: defaults)
            .first(where: { installed.contains($0.fileName) })?.fileName
    }

    static func resolvedModelURL(
        defaults: UserDefaults = .standard,
        modelsDirectory: URL? = nil,
        totalRAMBytes: UInt64 = ProcessInfo.processInfo.physicalMemory
    ) -> URL? {
        guard let directory = modelsDirectory
                ?? (try? GGUFModelCatalog.modelsDirectory(create: false)) else { return nil }
        // A catalog file that is partial or a previous version left under the catalog name
        // (the wrong size, or a marker written for exactly that file that records another
        // SHA-256, such as the same-size E2B v2.1) is not offered, as Settings does not offer
        // it: loading it would fail on every request. One stat per catalog file, never a
        // digest, as this runs on the main thread.
        let listed = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        let files = listed.filter { name in
            guard let model = GGUFModelCatalog.descriptor(fileName: name) else { return true }
            guard let identity = try? GGUFModelFileIdentity.read(at: directory.appendingPathComponent(name).path) else {
                return false
            }
            return !GGUFModelStorage.isStaleArtifact(identity, of: model, defaults: defaults)
        }
        guard let preferred = preferredFileName(
            in: files, selectedFileName: currentFileName(defaults: defaults), defaults: defaults,
            totalRAMBytes: totalRAMBytes
        ) else { return nil }
        let current = currentFileName(defaults: defaults)
        // A selected catalog file that is only unusable (the wrong size, or a previous version)
        // stays selected; the fallback is used meanwhile.
        let selectedIsUnusable = current.map { listed.contains($0) && !files.contains($0) } ?? false
        if preferred != current, !selectedIsUnusable { save(fileName: preferred, defaults: defaults) }
        return directory.appendingPathComponent(preferred)

    }
}

/// Cheap change detector. The digest is verified once per changed file/selection,
/// while inode and nanosecond modification/change times guard resident reuse.
nonisolated struct GGUFModelFileIdentity: Equatable, Sendable {
    let path: String
    let device: Int32
    let inode: UInt64
    let size: Int64
    let modifiedSeconds: Int
    let modifiedNanoseconds: Int
    let changedSeconds: Int
    let changedNanoseconds: Int

    static func read(at path: String) throws -> Self {
        var value = stat()
        guard stat(path, &value) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        return Self(path: path, device: value.st_dev, inode: value.st_ino, size: value.st_size,
                    modifiedSeconds: value.st_mtimespec.tv_sec, modifiedNanoseconds: value.st_mtimespec.tv_nsec,
                    changedSeconds: value.st_ctimespec.tv_sec, changedNanoseconds: value.st_ctimespec.tv_nsec)
    }
}

nonisolated struct GGUFResidentIdentity: Equatable, Sendable {
    let file: GGUFModelFileIdentity
    let selection: GGUFModelSelection.Snapshot
    let verifiedSHA256: String

    func matchesCurrentFile(selection: GGUFModelSelection.Snapshot) -> Bool {
        self.selection == selection && (try? GGUFModelFileIdentity.read(at: file.path)) == file
    }
}

// MARK: - Engine wiring
//
// This service is intentionally compilable WITHOUT the llama.cpp framework.
// When the "llama" product is NOT linked, all calls go through GGUFModelStub
// and immediately throw AIServiceError.localModelUnavailable — the app stays
// green and routes fall back to Apple Intelligence.
//
// The real engine ships as a prebuilt llama.xcframework (llama.cpp removed
// source-level SPM support in PR #11996). It is wired via the local package
// "Writers Block/LlamaFramework" (a binaryTarget pinned to release b9949),
// which the app target links as the "llama" product. When that package is
// resolved, the #if canImport(llama) block below compiles in and
// GGUFLlamaService becomes the live implementation automatically.

// MARK: - Protocol

/// Minimal interface both the llama.cpp-backed implementation and the
/// compile-time stub must satisfy.
nonisolated protocol LocalGGUFRunner: AnyObject, Sendable {
    /// True after a successful loadModel call.
    var isLoaded: Bool { get }
    /// A previous selection can still occupy memory after the picker changes.
    var hasResidentModel: Bool { get }

    /// Load a GGUF file at the given absolute path.
    func loadModel(filePath: String) async throws

    /// Generate a response for the given prompt. Cancellation-safe.
    func generate(prompt: String) async throws -> String

    func generate(prompt: String, loading filePath: String) async throws -> String

    func generate(
        prompt: String,
        loading filePath: String,
        onChunk: @escaping @Sendable (String) -> Void
    ) async throws -> String

    /// Generates at most `maxTokens` tokens (nil: `GGUFModelService.defaultMaxTokens`).
    func generate(
        prompt: String,
        loading filePath: String,
        maxTokens: Int?,
        onChunk: @escaping @Sendable (String) -> Void
    ) async throws -> String

    /// Tokens the rendered prompt takes in the model at `filePath`; nil when the runner cannot count.
    func tokenCount(for prompt: String, loading filePath: String) async throws -> Int?

    /// True when the resident model decodes greedily, so a retry repeats the same output.
    var usesGreedySampling: Bool { get }

    /// Release native resources. Safe to call when not loaded.
    func unload() async

    /// Runs `body` (the removal or replacement of the model file named `fileName`) on the
    /// runner's own serial path, after releasing that model if it is the resident one, so
    /// no load or generation overlaps the change on disk.
    func withExclusiveAccess(toModelFile fileName: String, _ body: @Sendable () throws -> Void) async throws
}

extension LocalGGUFRunner {
    var hasResidentModel: Bool { isLoaded }

    func withExclusiveAccess(toModelFile fileName: String, _ body: @Sendable () throws -> Void) async throws {
        await unload()
        try body()
    }

    func generate(
        prompt: String,
        loading filePath: String,
        maxTokens: Int?,
        onChunk: @escaping @Sendable (String) -> Void
    ) async throws -> String {
        try await generate(prompt: prompt, loading: filePath, onChunk: onChunk)
    }

    func tokenCount(for prompt: String, loading filePath: String) async throws -> Int? { nil }

    var usesGreedySampling: Bool { false }
}

// MARK: - Factory

/// Returns the best available runner: llama.cpp when the package is resolved,
/// otherwise a stub that throws localModelUnavailable immediately.
nonisolated func makeLocalGGUFRunner() -> LocalGGUFRunner {
#if canImport(llama)
    return GGUFLlamaService()
#else
    return GGUFModelStub()
#endif
}

// MARK: - Stub (always compiled, used when llama.cpp SPM package is absent)

nonisolated final class GGUFModelStub: LocalGGUFRunner, @unchecked Sendable {
    var isLoaded: Bool { false }

    func loadModel(filePath: String) async throws {
        throw AIServiceError.localModelUnavailable(
            reason: "Gemma on-device engine is not compiled in. See GGUFModelService.swift for setup instructions."
        )
    }

    func generate(prompt: String) async throws -> String {
        throw AIServiceError.localModelUnavailable(
            reason: "Gemma on-device engine is not compiled in. See GGUFModelService.swift for setup instructions."
        )
    }

    func generate(prompt: String, loading filePath: String) async throws -> String {
        try await loadModel(filePath: filePath)
        return try await generate(prompt: prompt)
    }

    func generate(
        prompt: String,
        loading filePath: String,
        onChunk: @escaping @Sendable (String) -> Void
    ) async throws -> String {
        try await loadModel(filePath: filePath)
        return try await generate(prompt: prompt)
    }

    func unload() {}
}

// MARK: - Gemma helpers (always compiled — no llama dependency)

nonisolated enum GGUFPromptFormat: Equatable, Sendable {
    case gemmaLegacy
    case gemma4

    static func resolve(architecture: String, chatTemplate: String) -> GGUFPromptFormat? {
        let hasLegacyTurns = chatTemplate.contains("<start_of_turn>") && chatTemplate.contains("<end_of_turn>")
        let hasGemma4Turns = chatTemplate.contains("<|turn>") && chatTemplate.contains("<turn|>")
        switch architecture {
        case "gemma4" where hasGemma4Turns && !hasLegacyTurns:
            return .gemma4
        case "gemma", "gemma2", "gemma3", "gemma3n":
            return hasLegacyTurns && !hasGemma4Turns ? .gemmaLegacy : nil
        default:
            return nil
        }
    }
}

nonisolated enum GGUFModelService {
    struct GenerationTrace {
        let seed: UInt32
        let tokenizerArchitecture: String
        let tokenizerEnvelope: String
        let tokenizerChatTemplateSHA256: String
        let terminationReason: String
        let userPromptSHA256: String
        let renderedPromptSHA256: String
        let promptTokenCount: Int
        let modelLoadSeconds: Double
        /// Prompt tokens kept in the KV cache from the previous request.
        let cachedPrefixTokenCount: Int
    }

    private final class TraceStore: @unchecked Sendable {
        private let lock = NSLock()
        private var tokenizerArchitecture = ""
        private var tokenizerEnvelope = ""
        private var tokenizerChatTemplateSHA256 = ""
        private var seed: UInt32?
        private var terminationReason = "notRun"
        private var userPromptSHA256 = ""
        private var renderedPromptSHA256 = ""
        private var promptTokenCount = 0
        private var modelLoadSeconds = 0.0
        private var cachedPrefixTokenCount = 0

        func setTokenizer(architecture: String, envelope: String, chatTemplate: String) {
            lock.lock()
            tokenizerArchitecture = architecture
            tokenizerEnvelope = envelope
            tokenizerChatTemplateSHA256 = SHA256.hash(data: Data(chatTemplate.utf8))
                .map { String(format: "%02x", $0) }
                .joined()
            lock.unlock()
        }

        func begin(seed: UInt32, userPrompt: String, renderedPrompt: String, tokens: Int, cachedPrefixTokens: Int, modelLoadSeconds: Double) {
            lock.lock()
            self.seed = seed
            self.userPromptSHA256 = SHA256.hash(data: Data(userPrompt.utf8)).map { String(format: "%02x", $0) }.joined()
            self.renderedPromptSHA256 = SHA256.hash(data: Data(renderedPrompt.utf8)).map { String(format: "%02x", $0) }.joined()
            self.promptTokenCount = tokens
            self.cachedPrefixTokenCount = cachedPrefixTokens
            self.modelLoadSeconds = modelLoadSeconds
            terminationReason = "running"
            lock.unlock()
        }

        func finish(reason: String) {
            lock.lock()
            terminationReason = reason
            lock.unlock()
        }

        func value() -> GenerationTrace? {
            lock.lock()
            defer { lock.unlock() }
            guard let seed,
                  !tokenizerArchitecture.isEmpty,
                  !tokenizerEnvelope.isEmpty,
                  !tokenizerChatTemplateSHA256.isEmpty else { return nil }
            return GenerationTrace(
                seed: seed,
                tokenizerArchitecture: tokenizerArchitecture,
                tokenizerEnvelope: tokenizerEnvelope,
                tokenizerChatTemplateSHA256: tokenizerChatTemplateSHA256,
                terminationReason: terminationReason,
                userPromptSHA256: userPromptSHA256,
                renderedPromptSHA256: renderedPromptSHA256,
                promptTokenCount: promptTokenCount,
                modelLoadSeconds: modelLoadSeconds,
                cachedPrefixTokenCount: cachedPrefixTokenCount
            )
        }
    }

    private static let traceStore = TraceStore()
    static let engineVersion = "b9949"
    static let contextLength: UInt32 = 2_048
    static let generationTimeoutSeconds: Double = 120
    static let maxResponseBytes = 4_096
    /// Output cap when a request names none; a request's cap never exceeds the context left.
    static let defaultMaxTokens = 512
    /// Sampler shared with Android LocalModelService and the frozen eval gate.
    static let samplerTopK: Int32 = 40
    static let samplerTopP: Float = 0.95
    static let samplerMinP: Float = 0.05
    static let samplerTemperature: Float = 0.7
    // Bind the selected decoding policy to verified weights, including registered imports.
    static func usesV7Sampling(verifiedSHA256: String?) -> Bool {
#if os(macOS)
        return verifiedSHA256 == GGUFDownloadCatalog.mac12BV7SHA256
#else
        return false
#endif
    }

    static let addSpecialTokens = true
    static let parseSpecialTokens = true
    static let cachePolicy = "reuse_kv_common_prefix_keep_model_resident"

    /// Prompt tokens the KV cache can keep from the previous prompt: their common
    /// prefix, less at least one token so the new request decodes logits.
    static func reusablePrefixLength(previous: [Int32], current: [Int32]) -> Int {
        let common = zip(previous, current).prefix { $0 == $1 }.count
        return min(common, max(current.count - 1, 0))
    }

    static var lastGenerationTrace: GenerationTrace? { traceStore.value() }

    static func recordTokenizerMetadata(
        architecture: String,
        format: GGUFPromptFormat,
        chatTemplate: String
    ) {
        traceStore.setTokenizer(
            architecture: architecture,
            envelope: format == .gemma4 ? "gemma4" : "gemmaLegacy",
            chatTemplate: chatTemplate
        )
    }

    static func recordGenerationStarted(seed: UInt32, userPrompt: String, renderedPrompt: String, tokens: Int, cachedPrefixTokens: Int, modelLoadSeconds: Double) {
        traceStore.begin(seed: seed, userPrompt: userPrompt, renderedPrompt: renderedPrompt, tokens: tokens, cachedPrefixTokens: cachedPrefixTokens, modelLoadSeconds: modelLoadSeconds)
    }

    static func recordGenerationFinished(reason: String) {
        traceStore.finish(reason: reason)
    }

    /// True only when the llama.cpp engine is linked into this target.
    static var isEngineAvailable: Bool {
#if canImport(llama)
        true
#else
        false
#endif
    }

    static func gemmaPrompt(_ userPrompt: String, format: GGUFPromptFormat) -> String {
        let userMarker: String
        let modelMarker: String
        switch format {
        case .gemmaLegacy:
            userMarker = "<start_of_turn>user\n"
            modelMarker = "\n<end_of_turn>\n<start_of_turn>model"
        case .gemma4:
            userMarker = "<|turn>user\n"
            modelMarker = "<turn|>\n<|turn>model"
        }
        var content = userPrompt

        while content.hasPrefix(userMarker) {
            let normalized = content.hasSuffix("\(modelMarker)\n")
                ? String(content.dropLast())
                : content
            guard normalized.hasSuffix(modelMarker) else { break }
            content = String(normalized.dropFirst(userMarker.count).dropLast(modelMarker.count))
        }

        return "\(userMarker)\(content)\(modelMarker)" + (format == .gemma4 ? "\n" : "")
    }

    /// Strip tagged Gemma turn markers and bare `>` lines from raw model output.
    /// Mirrors Android's markerOnlyPattern filter.
    static func stripMarkers(_ raw: String) -> String {
        raw.components(separatedBy: .newlines)
            .filter { line in
                let t = line.trimmingCharacters(in: .whitespacesAndNewlines)
                if t.isEmpty { return false }
                // Drop bare `>` and tagged turn delimiters.
                let markerRE = #"^(?:>|<?/?(?:start|end)_?(?:of_?)?turn>?|<\/?[a-z_]+>)$"#
                if t.range(of: markerRE, options: [.regularExpression, .caseInsensitive]) != nil { return false }
                return true
            }
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Holds back streamed text that could still become a turn marker spelled as plain
/// text, so no part of a marker reaches the caller, and reports when one completes:
/// generation stops there (`stopSequence`). Text that turns out not to be a marker is
/// released as soon as it can no longer match.
nonisolated struct LocalStopSequenceBuffer {
    static let stopSequences = ["<turn|>", "<end_of_turn>", "<|turn>user", "<start_of_turn>user"]

    private var held = ""
    private(set) var stopped = false

    /// Text safe to emit after appending `text`; empty once stopped.
    mutating func append(_ text: String) -> String {
        guard !stopped else { return "" }
        held += text
        if let match = Self.stopSequences.compactMap({ held.range(of: $0) }).min(by: { $0.lowerBound < $1.lowerBound }) {
            stopped = true
            let emitted = String(held[..<match.lowerBound])
            held = ""
            return emitted
        }
        // Keep the longest tail that is still the start of a stop sequence.
        var keep = held.endIndex
        for start in held.indices where Self.stopSequences.contains(where: { $0.hasPrefix(held[start...]) }) {
            keep = start
            break
        }
        let emitted = String(held[..<keep])
        held = String(held[keep...])
        return emitted
    }

    /// The held tail, once generation ended without completing a stop sequence.
    mutating func flush() -> String {
        defer { held = "" }
        return stopped ? "" : held
    }
}

// MARK: - Live implementation (compiled only when llama.cpp is resolved)

#if canImport(llama)
import llama

/// On-device Gemma runner backed by llama.cpp (prebuilt xcframework, b9949).
///
/// Thread-safety: all llama calls are serialized through this actor. The
/// `isLoaded` flag is a lock-protected snapshot so AIService can read it
/// synchronously from any thread.
actor GGUFLlamaService: LocalGGUFRunner {

    /// Process-wide backend init, executed once on first model load.
    private static let backendReady: Void = llama_backend_init()

    private var model: OpaquePointer?
    private var context: OpaquePointer?
    private var loadedPath: String?
    private var promptFormat: GGUFPromptFormat?
    /// The prompt whose tokens the KV cache holds from position 0; empty when unknown.
    private var lastPromptTokens: [llama_token] = []
    private(set) var lastGenerationMetrics: LocalGenerationMetrics?
    private static let performanceLogger = Logger(subsystem: "com.rhymeai.app", category: "LocalGeneration")
    private var transactionIsActive = false
    private var transactionWaiters: [CheckedContinuation<Void, Never>] = []

    private final class LockedBool: @unchecked Sendable {
        private let lock = NSLock()
        private var value = false
        func get() -> Bool { lock.lock(); defer { lock.unlock() }; return value }
        func set(_ newValue: Bool) { lock.lock(); value = newValue; lock.unlock() }
    }
    private final class ResidentStore: @unchecked Sendable {
        private let lock = NSLock()
        private var identity: GGUFResidentIdentity?
        func get() -> GGUFResidentIdentity? { lock.lock(); defer { lock.unlock() }; return identity }
        func set(_ value: GGUFResidentIdentity?) { lock.lock(); identity = value; lock.unlock() }
    }
    private nonisolated let residentStore = ResidentStore()

    nonisolated var isLoaded: Bool {
        residentStore.get()?.matchesCurrentFile(selection: GGUFModelSelection.snapshot()) == true
    }
    nonisolated var hasResidentModel: Bool { residentStore.get() != nil }
    nonisolated var residentIdentity: GGUFResidentIdentity? { residentStore.get() }
    nonisolated var usesGreedySampling: Bool {
        GGUFModelService.usesV7Sampling(verifiedSHA256: residentStore.get()?.verifiedSHA256)
    }


    func loadModel(filePath: String) async throws {
        await acquireTransaction()
        defer { releaseTransaction() }
        let cancelled = LockedBool()
        try await withTaskCancellationHandler {
            try Task.checkCancellation()
            try await loadModelTracked(filePath: filePath, cancelled: cancelled)
        } onCancel: {
            cancelled.set(true)
        }
    }

    private func loadModelTracked(filePath: String, cancelled: LockedBool) async throws {
        let captured: (file: GGUFModelFileIdentity, selection: GGUFModelSelection.Snapshot)
        do { captured = try GGUFModelSelection.captureForLoading(filePath: filePath) }
        catch { releaseNative(); throw error }
        let identity = captured.file
        let selection = captured.selection
        if model != nil, let resident = residentStore.get(),
           resident.file == identity, resident.selection == selection { return }
        await LocalInferenceStatus.shared.beginLoading()
        do {
            try Task.checkCancellation()
            try loadModelNative(filePath: filePath, identity: identity, selection: selection, cancelled: cancelled)
        } catch {
            await LocalInferenceStatus.shared.endLoading()
            throw error
        }
        await LocalInferenceStatus.shared.endLoading()
    }

    private func loadModelNative(filePath: String, identity: GGUFModelFileIdentity, selection: GGUFModelSelection.Snapshot, cancelled: LockedBool) throws {
        releaseNative()
        _ = Self.backendReady

        let fileURL = URL(fileURLWithPath: filePath)
        let verifiedSHA256: String
        if let descriptor = GGUFModelCatalog.descriptor(fileName: fileURL.lastPathComponent) {
            try GGUFModelCatalog.validateFile(
                at: fileURL,
                against: descriptor,
                cancellationCheck: { try Task.checkCancellation() }
            )
            verifiedSHA256 = descriptor.sha256
        } else if GGUFCustomModelRegistry.contains(fileName: fileURL.lastPathComponent) {
            try GGUFModelCatalog.validateCustomFile(at: fileURL)
            verifiedSHA256 = try GGUFModelCatalog.fileSHA256(at: fileURL, cancellationCheck: { try Task.checkCancellation() })
        } else {
            throw AIServiceError.localModelUnavailable(reason: "This GGUF model is not registered with RhymeAI.")
        }

        try Task.checkCancellation()
        var modelParams = llama_model_default_params()
        modelParams.progress_callback_user_data = Unmanaged.passUnretained(cancelled).toOpaque()
        modelParams.progress_callback = { _, data in
            guard let data else { return false }
            return !Unmanaged<LockedBool>.fromOpaque(data).takeUnretainedValue().get()
        }
#if targetEnvironment(simulator)
        // The simulator Metal device corrupts Gemma4 output; its CPU backend is verified.
        modelParams.n_gpu_layers = 0
#endif
        guard let loadedModel = llama_model_load_from_file(filePath, modelParams) else {
            try Task.checkCancellation()
            throw AIServiceError.localModelUnavailable(
                reason: "Failed to load GGUF model at \(filePath). File may be corrupt or incompatible."
            )
        }

        if cancelled.get() {
            llama_model_free(loadedModel)
            throw CancellationError()
        }
        let architectureLength = llama_model_meta_val_str(loadedModel, "general.architecture", nil, 0)
        guard architectureLength > 0,
              let template = llama_model_chat_template(loadedModel, nil) else {
            llama_model_free(loadedModel)
            throw AIServiceError.localModelUnavailable(reason: "The selected GGUF does not declare a supported chat format.")
        }
        var architecture = [CChar](repeating: 0, count: Int(architectureLength) + 1)
        llama_model_meta_val_str(loadedModel, "general.architecture", &architecture, architecture.count)
        let architectureName = String(cString: architecture)
        let chatTemplate = String(cString: template)
        guard let format = GGUFPromptFormat.resolve(
            architecture: architectureName,
            chatTemplate: chatTemplate
        ) else {
            llama_model_free(loadedModel)
            throw AIServiceError.localModelUnavailable(reason: "The selected GGUF chat format is not supported. Choose a Gemma model with its original chat template.")
        }

        var ctxParams = llama_context_default_params()
        ctxParams.n_ctx = GGUFModelService.contextLength
        ctxParams.n_batch = GGUFModelService.contextLength
        let threads = Int32(max(1, ProcessInfo.processInfo.processorCount / 2))
        ctxParams.n_threads = threads
        ctxParams.n_threads_batch = threads
        // A sliding-window cache drops old positions, which would make a reused prompt
        // prefix incomplete; the full-size one keeps every position within n_ctx.
        ctxParams.swa_full = true

        guard let ctx = llama_init_from_model(loadedModel, ctxParams) else {
            llama_model_free(loadedModel)
            throw AIServiceError.localModelUnavailable(reason: "Failed to create llama context.")
        }

        do {
            guard try GGUFModelFileIdentity.read(at: filePath) == identity,
                  GGUFModelSelection.snapshot() == selection else {
                throw AIServiceError.localModelUnavailable(reason: "The selected model changed while loading. Try again.")
            }
            try Task.checkCancellation()
        } catch {
            llama_free(ctx)
            llama_model_free(loadedModel)
            throw error
        }
        self.model = loadedModel
        self.context = ctx
        self.loadedPath = filePath
        self.promptFormat = format
        GGUFModelService.recordTokenizerMetadata(
            architecture: architectureName,
            format: format,
            chatTemplate: chatTemplate
        )
        residentStore.set(GGUFResidentIdentity(file: identity, selection: selection, verifiedSHA256: verifiedSHA256))
    }

    func generate(prompt: String) async throws -> String {
        await acquireTransaction()
        defer { releaseTransaction() }
        let cancelled = LockedBool()
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            if let loadedPath { try await loadModelTracked(filePath: loadedPath, cancelled: cancelled) }
            return try await generateText(prompt: prompt, maxTokens: nil, onChunk: nil, cancelled: cancelled, modelLoadSeconds: 0)
        } onCancel: {
            cancelled.set(true)
        }
    }

    func tokenCount(for prompt: String, loading filePath: String) async throws -> Int? {
        await acquireTransaction()
        defer { releaseTransaction() }
        let cancelled = LockedBool()
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            try await loadModelTracked(filePath: filePath, cancelled: cancelled)
            guard let model, let promptFormat else { return nil }
            return try tokenize(GGUFModelService.gemmaPrompt(prompt, format: promptFormat), vocab: llama_model_get_vocab(model)).count
        } onCancel: {
            cancelled.set(true)
        }
    }

    private func tokenize(_ text: String, vocab: OpaquePointer?) throws -> [llama_token] {
        let utf8Length = Int32(text.utf8.count)
        var tokens = [llama_token](repeating: 0, count: Int(utf8Length) + 64)
        // parse_special: the Gemma turn markers must map to their special tokens.
        let nTokens = text.withCString { cStr in
            llama_tokenize(vocab, cStr, utf8Length, &tokens, Int32(tokens.count), GGUFModelService.addSpecialTokens, GGUFModelService.parseSpecialTokens)
        }
        guard nTokens > 0 else {
            throw AIServiceError.localModelUnavailable(reason: "Tokenization produced no tokens.")
        }
        tokens.removeSubrange(Int(nTokens)...)
        return tokens
    }

    /// Keeps the cached prefix `tokens` shares with the previous prompt and drops the
    /// rest of the KV cache (that prompt's tail and its generated tokens). Returns how
    /// many tokens were kept; 0 after a full clear.
    private func prepareMemory(for tokens: [llama_token], ctx: OpaquePointer, model: OpaquePointer) -> Int {
        let memory = llama_get_memory(ctx)
        var keep = GGUFModelService.reusablePrefixLength(previous: lastPromptTokens, current: tokens)
        if keep > 0 {
            let removed = llama_memory_seq_rm(memory, 0, Int32(keep), -1)
            // Every kept position must still be cached; llama_batch_get_one continues at pos_max + 1.
            let window = max(1, llama_model_n_swa(model))
            if !removed
                || llama_memory_seq_pos_max(memory, 0) != Int32(keep - 1)
                || llama_memory_seq_pos_min(memory, 0) > max(0, Int32(keep) - window) {
                keep = 0
            }
        }
        if keep == 0 { llama_memory_clear(memory, true) }
        lastPromptTokens = []
        return keep
    }

    private func generateText(
        prompt: String,
        maxTokens: Int?,
        onChunk: (@Sendable (String) -> Void)?,
        cancelled: LockedBool,
        modelLoadSeconds: Double
    ) async throws -> String {
        guard let ctx = context, let model = model, let promptFormat else {
            throw AIServiceError.localModelUnavailable(
                reason: "No GGUF model loaded. Download a Gemma model in Settings."
            )
        }
        llama_set_abort_callback(ctx, { data in
            guard let data else { return true }
            return Unmanaged<LockedBool>.fromOpaque(data).takeUnretainedValue().get()
        }, Unmanaged.passUnretained(cancelled).toOpaque())
        defer { llama_set_abort_callback(ctx, nil, nil) }
        let vocab = llama_model_get_vocab(model)

        let startedAtNs = DispatchTime.now().uptimeNanoseconds
        let fullPrompt = GGUFModelService.gemmaPrompt(prompt, format: promptFormat)
        let tokens = try tokenize(fullPrompt, vocab: vocab)
        let nTokens = Int32(tokens.count)
        guard nTokens < Int32(GGUFModelService.contextLength) else {
            throw AIServiceError.localModelUnavailable(
                reason: "Prompt is too long for the local model. Shorten the lyric context."
            )
        }
        // Each request is a fresh single-turn conversation; the shared prompt prefix
        // (instructions, earlier lyrics) is reused from the KV cache instead of re-decoded.
        let keptPrefix = prepareMemory(for: tokens, ctx: ctx, model: model)
        let maxGeneratedTokens = min(
            maxTokens ?? GGUFModelService.defaultMaxTokens,
            Int(GGUFModelService.contextLength) - Int(nTokens)
        )

        // One sampler chain per request — the dist sampler carries RNG state.
        let seed = UInt32.random(in: 0..<UInt32.max)
        GGUFModelService.recordGenerationStarted(seed: seed, userPrompt: prompt, renderedPrompt: fullPrompt, tokens: Int(nTokens), cachedPrefixTokens: keptPrefix, modelLoadSeconds: modelLoadSeconds)
        var terminationReason = "error"
        defer {
            GGUFModelService.recordGenerationFinished(
                reason: Task.isCancelled ? "cancelled" : terminationReason
            )
        }
        let usesV7Sampling = GGUFModelService.usesV7Sampling(verifiedSHA256: residentStore.get()?.verifiedSHA256)
        let sampler = try makeSampler(seed: seed, usesV7Sampling: usesV7Sampling)
        defer { llama_sampler_free(sampler) }
        if usesV7Sampling {
            // Repetition lookback includes prompt tokens, as in the selected evaluation.
            for token in tokens { llama_sampler_accept(sampler, token) }
        }

        var generatedTokenCount = 0
        var firstTokenAtNs: UInt64?
        var resultBytes: [UInt8] = []
        var output = ""
        defer {
            let finishedAtNs = DispatchTime.now().uptimeNanoseconds
            if let firstTokenAtNs {
                let metrics = LocalGenerationMetrics(
                    timeToFirstTokenMilliseconds: Double(firstTokenAtNs - startedAtNs) / 1_000_000,
                    totalDurationMilliseconds: Double(finishedAtNs - startedAtNs) / 1_000_000,
                    outputCharacters: output.count,
                    generatedTokenCount: generatedTokenCount,
                    tokensPerSecond: Double(generatedTokenCount) / max(Double(finishedAtNs - firstTokenAtNs) / 1_000_000_000, 0.001)
                )
                lastGenerationMetrics = metrics
                Self.performanceLogger.info("generation ttft_ms=\(metrics.timeToFirstTokenMilliseconds) total_ms=\(metrics.totalDurationMilliseconds) tokens=\(metrics.generatedTokenCount) tok_per_s=\(metrics.tokensPerSecond) cached_prefix=\(keptPrefix)")
            }
        }
        var stopBuffer = LocalStopSequenceBuffer()
        func emit(_ text: String) {
            guard !text.isEmpty else { return }
            output += text
            onChunk?(text)
        }
        var chunkBytes: [UInt8] = []
        // Only the uncached tail of the prompt is decoded; llama_batch_get_one continues
        // at the cache's pos_max + 1, which prepareMemory checked is the kept prefix.
        var pending = Array(tokens[keptPrefix...])
        var nPast = nTokens
        let deadline = Date().addingTimeInterval(GGUFModelService.generationTimeoutSeconds)

        generationLoop: while nPast < Int32(GGUFModelService.contextLength),
              resultBytes.count < GGUFModelService.maxResponseBytes {
            guard generatedTokenCount < maxGeneratedTokens else {
                terminationReason = "maxTokens"
                break
            }
            try Task.checkCancellation()
            guard Date() < deadline else {
                terminationReason = "deadline"
                throw AIServiceError.localModelUnavailable(
                    reason: "Local model took too long to respond. Try a smaller model or shorten the lyric context."
                )
            }

            let decodesPrompt = generatedTokenCount == 0
            let status = pending.withUnsafeMutableBufferPointer { buffer in
                llama_decode(ctx, llama_batch_get_one(buffer.baseAddress, Int32(buffer.count)))
            }
            try Task.checkCancellation()
            guard status == 0 else {
                throw AIServiceError.localModelUnavailable(reason: "Failed to evaluate tokens.")
            }
            // The cache now holds this whole prompt; the next request may reuse its prefix.
            if decodesPrompt { lastPromptTokens = tokens }

            let nextToken = llama_sampler_sample(sampler, ctx, -1)
            if llama_vocab_is_eog(vocab, nextToken) {
                terminationReason = "eog"
                break
            }

            generatedTokenCount += 1
            if firstTokenAtNs == nil { firstTokenAtNs = DispatchTime.now().uptimeNanoseconds }
            var piece = [CChar](repeating: 0, count: 128)
            var pieceLength = llama_token_to_piece(vocab, nextToken, &piece, Int32(piece.count), 0, false)
            if pieceLength < 0 {
                piece = [CChar](repeating: 0, count: Int(-pieceLength))
                pieceLength = llama_token_to_piece(vocab, nextToken, &piece, Int32(piece.count), 0, false)
            }
            if pieceLength > 0 {
                let bytes = piece.prefix(Int(pieceLength)).map { UInt8(bitPattern: $0) }
                guard resultBytes.count + bytes.count <= GGUFModelService.maxResponseBytes else {
                    terminationReason = "maximumResponseLength"
                    break generationLoop
                }
                resultBytes.append(contentsOf: bytes)
                chunkBytes.append(contentsOf: bytes)
                if let chunk = String(bytes: chunkBytes, encoding: .utf8) {
                    chunkBytes.removeAll(keepingCapacity: true)
                    emit(stopBuffer.append(chunk))
                    if stopBuffer.stopped {
                        terminationReason = "stopSequence"
                        break generationLoop
                    }
                }
            }

            pending = [nextToken]
            nPast += 1
            await Task.yield()
        }

        if terminationReason == "error" {
            terminationReason = resultBytes.count >= GGUFModelService.maxResponseBytes
                ? "maximumResponseLength"
                : "contextExhausted"
        }
        emit(stopBuffer.flush())

        try Task.checkCancellation()
        // Reject trailing invalid UTF-8 bytes on a normal end-of-generation stop;
        // a capped or cut-off response keeps the valid text it already produced.
        guard !(terminationReason == "eog" && !chunkBytes.isEmpty),
              terminationReason == "eog" || !output.isEmpty else {
            throw AIServiceError.decodingError
        }
        return output
    }

    func generate(prompt: String, loading filePath: String) async throws -> String {
        try await generate(prompt: prompt, loading: filePath, maxTokens: nil, onChunk: { _ in })
    }

    func generate(
        prompt: String,
        loading filePath: String,
        onChunk: @escaping @Sendable (String) -> Void
    ) async throws -> String {
        try await generate(prompt: prompt, loading: filePath, maxTokens: nil, onChunk: onChunk)
    }

    func generate(
        prompt: String,
        loading filePath: String,
        maxTokens: Int?,
        onChunk: @escaping @Sendable (String) -> Void
    ) async throws -> String {
        await acquireTransaction()
        defer { releaseTransaction() }
        let cancelled = LockedBool()
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            let loadStarted = Date()
            try await loadModelTracked(filePath: filePath, cancelled: cancelled)
            let modelLoadSeconds = Date().timeIntervalSince(loadStarted)
            try Task.checkCancellation()
            return try await generateText(prompt: prompt, maxTokens: maxTokens, onChunk: onChunk, cancelled: cancelled, modelLoadSeconds: modelLoadSeconds)
        } onCancel: {
            cancelled.set(true)
        }
    }

    func unload() async {
        await acquireTransaction()
        defer { releaseTransaction() }
        releaseNative()
    }

    func withExclusiveAccess(toModelFile fileName: String, _ body: @Sendable () throws -> Void) async throws {
        await acquireTransaction()
        defer { releaseTransaction() }
        if loadedPath.map({ URL(fileURLWithPath: $0).lastPathComponent }) == fileName { releaseNative() }
        try body()
    }

    private func releaseNative() {
        if let ctx = context { llama_free(ctx) }
        if let m = model { llama_model_free(m) }
        context = nil
        model = nil
        loadedPath = nil
        promptFormat = nil
        lastPromptTokens = []
        residentStore.set(nil)
    }

    private func acquireTransaction() async {
        if !transactionIsActive {
            transactionIsActive = true
            return
        }
        await withCheckedContinuation { continuation in
            transactionWaiters.append(continuation)
        }
    }

    private func releaseTransaction() {
        if transactionWaiters.isEmpty {
            transactionIsActive = false
        } else {
            transactionWaiters.removeFirst().resume()
        }
    }

    private func makeSampler(seed: UInt32, usesV7Sampling: Bool) throws -> UnsafeMutablePointer<llama_sampler> {
        guard let chain = llama_sampler_chain_init(llama_sampler_chain_default_params()) else {
            throw AIServiceError.localModelUnavailable(reason: "Failed to create llama sampler.")
        }
        if usesV7Sampling {
            llama_sampler_chain_add(chain, llama_sampler_init_penalties(64, 1.1, 0, 0))
            llama_sampler_chain_add(chain, llama_sampler_init_greedy())
            return chain
        }
        llama_sampler_chain_add(chain, llama_sampler_init_top_k(GGUFModelService.samplerTopK))
        llama_sampler_chain_add(chain, llama_sampler_init_top_p(GGUFModelService.samplerTopP, 1))
        llama_sampler_chain_add(chain, llama_sampler_init_min_p(GGUFModelService.samplerMinP, 1))
        llama_sampler_chain_add(chain, llama_sampler_init_temp(GGUFModelService.samplerTemperature))
        llama_sampler_chain_add(chain, llama_sampler_init_dist(seed))
        return chain
    }
}

#endif // canImport(llama)

// MARK: - Engine choice

nonisolated enum SynonymLocalRevision {
    private static let key = "synonymLocalRevision"

    static func current(defaults: UserDefaults = .standard) -> Int {
        GGUFModelSelection.withStateLock { defaults.integer(forKey: key) }
    }

    static func advance(defaults: UserDefaults = .standard) {
        GGUFModelSelection.withStateLock {
            defaults.set(current(defaults: defaults) &+ 1, forKey: key)
        }
    }
}

/// Persisted engine selection for the local provider.
/// Stored in UserDefaults under key "ggufEngineChoice".
enum GGUFEngineChoice: String, CaseIterable {
    case appleIntelligence = "apple"
    case gemma = "gemma"

    var displayName: String {
        switch self {
        case .appleIntelligence: return "Apple Intelligence"
        case .gemma: return "Gemma (downloaded)"
        }
    }

    static var current: GGUFEngineChoice { current(defaults: .standard) }

    static func current(defaults: UserDefaults) -> GGUFEngineChoice {
        let raw = defaults.string(forKey: "ggufEngineChoice") ?? ""
        return GGUFEngineChoice(rawValue: raw) ?? .appleIntelligence
    }

    func save(defaults: UserDefaults = .standard) {
        defaults.set(rawValue, forKey: "ggufEngineChoice")
        SynonymLocalRevision.advance(defaults: defaults)
    }
}
