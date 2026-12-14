import Foundation
import FoundationModels

enum AIServiceError: LocalizedError {
    case noApiKey(provider: String)
    case localModelUnavailable(reason: String)
    case localGenerationFailed(gemmaDownloadAvailable: Bool)
    case localModelBusy
    case invalidResponse
    case apiError(statusCode: Int, message: String)
    case networkUnavailable
    case requestTimedOut
    case blockedResponse
    case decodingError
    case incompleteResponse(expected: Int, actual: Int)
    case noSafeSingleWordRhyme
    case noMatchingRhymes(rhymeType: String)

    var errorDescription: String? {
        switch self {
        case .noApiKey(let provider):
            return "No API key set. Go to Settings to add your \(provider) API key."
        case .localModelUnavailable(let reason):
            return "On-device model unavailable: \(reason)"
        case .localGenerationFailed(let gemmaDownloadAvailable):
            return gemmaDownloadAvailable
                ? "The on-device model couldn't respond on this device. Download Gemma or choose a cloud provider in Settings."
                : "The on-device model couldn't respond on this device. Choose a cloud provider in Settings."
        case .localModelBusy:
            return "The on-device model is busy. Try again in a moment."
        case .invalidResponse:
            return "Invalid response from server."
        case .apiError(let code, let msg):
            return "API error (\(code)): \(msg)"
        case .networkUnavailable:
            return "Provider request failed — check your connection and try again."
        case .requestTimedOut:
            return "Provider request timed out — try again in a moment."
        case .blockedResponse:
            return "Provider blocked the response for safety. Try adjusting the lyric or prompt."
        case .decodingError:
            return "Failed to parse AI response."
        case .incompleteResponse(let expected, let actual):
            return "The on-device model returned \(actual) of \(expected) valid lines. Try again."
        case .noSafeSingleWordRhyme:
            return "No safe rhyme. Select the line."
        case .noMatchingRhymes(let rhymeType):
            return "The provider returned lines, but none matched the requested \(rhymeType.lowercased()) rhyme. Try another rhyme type."
        }
    }
}

struct AIService {
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    // MARK: - Gemma/GGUF shared runner
    //
    // A single runner is shared process-wide so the model loads once and stays
    // resident. Actor isolation keeps all llama.cpp access on one domain.
    // When the llama.cpp SPM package is not resolved, makeLocalGGUFRunner()
    // returns GGUFModelStub — calls immediately throw localModelUnavailable.
    static let ggufRunner: LocalGGUFRunner = makeLocalGGUFRunner()

    // MARK: -

    struct SingleWordRewriteContext {
        let line: String
        let previousWord: String?
        let nextWord: String?
        let isLineEnding: Bool
    }

    private static let suggestionCount = 6
    /// Local rule (PARITY.md): fewer than `suggestionCount` survivors retries once; fewer than this after that is an error.
    private static let minimumSuggestionCount = 3

    /// Dedupe keys and counts shared by the local path's first and retry pass.
    struct LineStreamState {
        var seen = Set<String>()
        var accepted = 0
        var emitted = 0
    }
    private static let localRewriteAttempts = 2
    /// On-device lyric budgets in UTF-16 units, shared with Android and the eval
    /// `localLyricsContext` (see PARITY.md). Only lyrics up to the cursor are sent:
    /// whole-song mode keeps up to head + tail units, off mode the cursor's stanza
    /// within `localRecentContextChars`.
    static let localRecentContextChars = 1200
    static let localWholeSongHeadChars = 450
    static let localWholeSongTailChars = 1350
    static let localTrimMarker = "[Lyrics trimmed for on-device speed]"
    /// Second-chorus lines quoted in an on-device prompt: at most this many lines and characters.
    static let localChorusLineLimit = 6
    static let localChorusCharLimit = 320
    /// Per-request GGUF output caps (tokens). The prompt is shrunk until it fits
    /// `GGUFModelService.contextLength` minus the request's cap.
    static let suggestionMaxTokens = 384
    static let passageRewriteMaxTokens = 256
    static let singleWordRewriteMaxTokens = 64
    static let synonymMaxTokens = 128
    /// Shrink levels `fitGGUFPrompt` tries; level 0 is the exact trained prompt.
    static let localPromptFitLevels = 5
    /// Next-line intent sentence, byte-identical to Android.
    static let localSuggestionIntent =
        "The writer is stuck on the next line and wants ideas to pick from, not a finished verse."
    private static let fallbackRephraseWords: [String: [String]] = [
        "believe": ["imagine", "trust", "dream"],
        "birds": ["sparrows", "voices", "wings"],
        "calls": ["rings", "echoes", "signals"],
        "enemies": ["rivals", "foes", "strangers"],
        "feel": ["sense", "know", "ache"],
        "free": ["loose", "clear", "unbound"],
        "glow": ["gleam", "shine", "spark"],
        "lies": ["myths", "spin", "masks"],
        "real": ["true", "clear", "solid"],
        "street": ["block", "road", "lane"],
        "tvs": ["screens", "feeds", "channels"],
        "walls": ["barriers", "rooms", "blocks"]
    ]
    private static let fallbackHarderRhymeWords: [String: [String]] = [
        "believe": ["deceive", "relieve", "receive"],
        "birds": ["words", "herds", "thirds"],
        "calls": ["walls", "falls", "halls"],
        "enemies": ["remedies", "memories", "melodies"],
        "feel": ["real", "steel", "wheel"],
        "free": ["see", "be", "flee"],
        "glow": ["show", "flow", "low"],
        "lies": ["eyes", "skies", "disguise"],
        "real": ["feel", "steel", "wheel"],
        "street": ["beat", "heat", "feet"],
        "tvs": ["feeds", "screens", "dreams"],
        "walls": ["calls", "falls", "halls"]
    ]
    private static let fallbackPunchUpWords: [String: [String]] = [
        "believe": ["swallow", "worship", "chase"],
        "birds": ["sirens", "static", "wires"],
        "calls": ["alarms", "signals", "sirens"],
        "enemies": ["traitors", "targets", "rivals"],
        "feel": ["burn", "bleed", "know"],
        "free": ["wild", "untamed", "unbound"],
        "glow": ["flare", "blaze", "spark"],
        "lies": ["poison", "fraud", "venom"],
        "real": ["raw", "true", "solid"],
        "street": ["asphalt", "gutter", "curb"],
        "tvs": ["screens", "static", "feeds"],
        "walls": ["concrete", "barricades", "barriers"]
    ]

    // MARK: - Streaming

    func streamSuggestions(
        provider: AIProvider,
        apiKey: String,
        modelId: String,
        theme: String,
        lyrics: String,
        stanzaLines: [String]? = nil,
        targetRhymeLine: String?,
        rhymeType: RhymeType,
        rhymeScheme: String,
        currentLetter: String,
        currentSection: SongSection = .unknown,
        sectionOrdinal: Int = 1,
        firstChorusLines: [String]? = nil,
        complexity: RhymeComplexity,
        useWholeSongContext: Bool,
        cursorLineIndex: Int? = nil
    ) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                // The prompt and line filter read the rhyme index on the main actor.
                // A request before the launch warm-up finishes waits for the build
                // here, off the main thread, instead of building it on main.
                await Task.detached(priority: .userInitiated) { RhymeIndex.shared.warmUp() }.value
                do {
                    if provider == .local {
                        let buildPrompt = { (fitLevel: Int) in
                            buildLocalPrompt(
                                theme: theme,
                                lyrics: lyrics,
                                stanzaLines: stanzaLines,
                                targetRhymeLine: targetRhymeLine,
                                rhymeType: rhymeType,
                                rhymeScheme: rhymeScheme,
                                currentLetter: currentLetter,
                                currentSection: currentSection,
                                sectionOrdinal: sectionOrdinal,
                                firstChorusLines: firstChorusLines,
                                complexity: complexity,
                                useWholeSongContext: useWholeSongContext,
                                cursorLineIndex: cursorLineIndex,
                                fitLevel: fitLevel
                            )
                        }
                        let makeTokens: () -> AsyncThrowingStream<String, Error>
                        var retryAllowed: () -> Bool = { true }
                        if Self.shouldUseGemma(), let path = Self.firstGGUFPath() {
                            let runner = Self.ggufRunner
                            let prompt = try await Self.fitGGUFPrompt(
                                maxTokens: Self.suggestionMaxTokens, runner: runner, filePath: path, build: buildPrompt
                            )
                            makeTokens = {
                                Self.streamGGUFChunks(prompt: prompt, filePath: path, runner: runner, maxTokens: Self.suggestionMaxTokens)
                            }
                            // Greedy decoding repeats the same output for the same prompt.
                            retryAllowed = { !runner.usesGreedySampling }
                        } else if Self.gemmaChoiceCleared() {
                            throw AIServiceError.localModelUnavailable(reason: Self.noGGUFModelReason)
                        } else if #available(iOS 26.0, macOS 26.0, *) {
                            let prompt = buildPrompt(0)
                            makeTokens = { streamAppleLocalChunks(prompt: prompt) }
                        } else {
                            throw AIServiceError.localModelUnavailable(reason: Self.suggestionsRequireIOS26Reason)
                        }
                        try await emitLocalLines(
                            tokens: makeTokens,
                            into: continuation,
                            lyrics: lyrics,
                            targetRhymeLine: targetRhymeLine,
                            rhymeType: rhymeType,
                            retryAllowed: retryAllowed
                        )
                        continuation.finish()
                        return
                    }

                    guard !apiKey.isEmpty else {
                        throw AIServiceError.noApiKey(provider: provider.displayName)
                    }

                    let prompt = buildPrompt(
                        theme: theme,
                        lyrics: lyrics,
                        targetRhymeLine: targetRhymeLine,
                        rhymeType: rhymeType,
                        rhymeScheme: rhymeScheme,
                        currentLetter: currentLetter,
                        currentSection: currentSection,
                        sectionOrdinal: sectionOrdinal,
                        firstChorusLines: firstChorusLines,
                        complexity: complexity,
                        useWholeSongContext: useWholeSongContext
                    )

                    let tokens = streamCloudTokens(
                        provider: provider,
                        apiKey: apiKey,
                        modelId: modelId,
                        prompt: prompt
                    )

                    var state = LineStreamState()
                    try await emitLines(
                        from: tokens,
                        into: continuation,
                        filter: RhymeLineFilter(targetLine: targetRhymeLine, rhymeType: rhymeType),
                        rhymeType: rhymeType,
                        state: &state
                    )
                    continuation.finish()
                } catch let error as URLError where error.code == .cancelled {
                    continuation.finish(throwing: CancellationError())
                } catch let error as URLError where error.code == .timedOut {
                    continuation.finish(throwing: AIServiceError.requestTimedOut)
                } catch is URLError {
                    continuation.finish(throwing: AIServiceError.networkUnavailable)
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Local streaming rule: `tokens` is invoked once more for the retry pass, unless
    /// `retryAllowed` (read after the first pass) says the retry would repeat it.
    private func emitLocalLines(
        tokens makeTokens: () -> AsyncThrowingStream<String, Error>,
        into continuation: AsyncThrowingStream<String, Error>.Continuation,
        lyrics: String,
        targetRhymeLine: String?,
        rhymeType: RhymeType,
        retryAllowed: () -> Bool = { true }
    ) async throws {
        let filter = RhymeLineFilter(targetLine: targetRhymeLine, rhymeType: rhymeType)
        let excludedKeys = existingSuggestionKeys(in: lyrics)
        var state = LineStreamState()
        // A malformed first pass keeps the lines it already showed; the retry can still fill the set.
        var firstPassError: Error?
        do {
            try await emitLines(
                from: makeTokens(), into: continuation, filter: filter, rhymeType: rhymeType,
                excludedKeys: excludedKeys, rejectsLocalArtifacts: true, state: &state
            )
        } catch AIServiceError.decodingError {
            firstPassError = AIServiceError.decodingError
        } catch let error as AIServiceError {
            guard case .incompleteResponse = error else { throw error }
            firstPassError = error
        }
        // Retry once: GGUFModelService draws a fresh random seed per generate call.
        if state.emitted < Self.suggestionCount, retryAllowed() {
            do {
                try await emitLines(
                    from: makeTokens(), into: continuation, filter: filter, rhymeType: rhymeType,
                    excludedKeys: excludedKeys, rejectsLocalArtifacts: true, state: &state
                )
            } catch {
                // A failed optional retry keeps the first pass once it already met the minimum.
                if error is CancellationError || Task.isCancelled || state.emitted < Self.minimumSuggestionCount { throw error }
            }
        }
        if let firstPassError, state.emitted < Self.minimumSuggestionCount { throw firstPassError }
        try Self.requireMinimumLocalSuggestions(survivors: state.emitted, accepted: state.accepted, filter: filter, rhymeType: rhymeType)
    }

    private static func requireMinimumLocalSuggestions(survivors: Int, accepted: Int, filter: RhymeLineFilter?, rhymeType: RhymeType) throws {
        guard survivors < minimumSuggestionCount else { return }
        if filter != nil, accepted > 0, survivors == 0 {
            throw AIServiceError.noMatchingRhymes(rhymeType: rhymeType.shortName)
        }
        throw AIServiceError.incompleteResponse(expected: suggestionCount, actual: survivors)
    }

    /// Local (`rejectsLocalArtifacts`) streams keep `state` for the retry pass, also when
    /// they throw, and leave the count rule to `emitLocalLines`; cloud streams fail here
    /// when nothing matched.
    private func emitLines(
        from tokens: AsyncThrowingStream<String, Error>,
        into continuation: AsyncThrowingStream<String, Error>.Continuation,
        filter: RhymeLineFilter? = nil,
        rhymeType: RhymeType? = nil,
        excludedKeys: Set<String> = [],
        rejectsLocalArtifacts: Bool = false,
        state: inout LineStreamState
    ) async throws {
        var buffer = ""
        let rawLimit = filter == nil ? Self.suggestionCount : Self.suggestionCount * 2
        // The raw-line budget is per generation; a retry pass gets a fresh one.
        var passAccepted = 0

        streamLoop: for try await chunk in tokens {
            try Task.checkCancellation()
            buffer += chunk
            // "\r\n" is one Character, so look for the LF scalar; a CR left at the end of a
            // chunk joins the next chunk's LF and is trimmed with the line.
            while passAccepted < rawLimit, let newlineIdx = buffer.unicodeScalars.firstIndex(of: "\n") {
                var rawLine = String(buffer.unicodeScalars[..<newlineIdx])
                if rawLine.unicodeScalars.last == "\r" { rawLine.unicodeScalars.removeLast() }
                buffer = String(buffer.unicodeScalars[buffer.unicodeScalars.index(after: newlineIdx)...])
                if rejectsLocalArtifacts, SynonymSanitizer.containsMarkupOrControl(rawLine) {
                    throw AIServiceError.decodingError
                }
                guard let cleaned = rejectsLocalArtifacts ? validatedLocalSuggestionLine(rawLine) : cleanSuggestionLine(rawLine) else { continue }
                let key = normalizeSuggestionKey(cleaned)
                guard !key.isEmpty,
                      !excludedKeys.contains(key),
                      state.seen.insert(key).inserted else { continue }
                state.accepted += 1
                passAccepted += 1
                if filter?.tier(of: cleaned) != 0, state.emitted < Self.suggestionCount {
                    continuation.yield(cleaned)
                    state.emitted += 1
                }
                if state.emitted >= Self.suggestionCount { break streamLoop }
            }
            if passAccepted >= rawLimit { break }
        }
        try Task.checkCancellation()

        if state.emitted < Self.suggestionCount && passAccepted < rawLimit {
            let remaining = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
            if rejectsLocalArtifacts, SynonymSanitizer.containsMarkupOrControl(remaining) {
                throw AIServiceError.decodingError
            }
            if !remaining.isEmpty, let cleaned = rejectsLocalArtifacts ? validatedLocalSuggestionLine(remaining) : cleanSuggestionLine(remaining) {
                let key = normalizeSuggestionKey(cleaned)
                if !key.isEmpty, !excludedKeys.contains(key), state.seen.insert(key).inserted {
                    state.accepted += 1
                    if filter?.tier(of: cleaned) != 0, state.emitted < Self.suggestionCount {
                        continuation.yield(cleaned)
                        state.emitted += 1
                    }
                }
            }
        }

        if !rejectsLocalArtifacts, filter != nil, state.accepted > 0, state.emitted == 0, let rhymeType {
            throw AIServiceError.noMatchingRhymes(rhymeType: rhymeType.shortName)
        }
    }

    private func streamCloudTokens(
        provider: AIProvider,
        apiKey: String,
        modelId: String,
        prompt: String
    ) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let request = try makeProviderRequest(
                        provider: provider,
                        apiKey: apiKey,
                        modelId: modelId,
                        prompt: prompt,
                        kind: .stream
                    )
                    let payloads = httpPostStream(
                        url: request.url,
                        headers: request.headers,
                        body: request.body
                    )
                    for try await payload in payloads {
                        if let text = try Self.streamText(provider: provider, payload: payload) {
                            continuation.yield(text)
                        }
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private func httpPostStream(
        url: URL,
        headers: [String: String],
        body: Data
    ) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    var request = URLRequest(url: url)
                    request.httpMethod = "POST"
                    request.httpBody = body
                    request.timeoutInterval = 60
                    for (key, value) in headers {
                        request.setValue(value, forHTTPHeaderField: key)
                    }
                    let (bytes, response) = try await session.bytes(for: request)
                    guard let httpResponse = response as? HTTPURLResponse else {
                        throw AIServiceError.invalidResponse
                    }
                    if !(200...299).contains(httpResponse.statusCode) {
                        // Drain the response so the connection cleans up, but do not
                        // surface the body — provider error payloads can echo back
                        // the request URL or the API key into user-visible text.
                        // A drain failure must not mask the mapped status message.
                        do { for try await _ in bytes {} } catch {}
                        throw AIServiceError.apiError(
                            statusCode: httpResponse.statusCode,
                            message: AIService.userFacingStatusMessage(for: httpResponse.statusCode)
                        )
                    }
                    for try await line in bytes.lines {
                        if line.isEmpty || line.hasPrefix(":") { continue }
                        guard line.hasPrefix("data:") else { continue }
                        let payload = String(line.dropFirst(5)).trimmingCharacters(in: .whitespaces)
                        if payload.isEmpty { continue }
                        if payload == "[DONE]" { break }
                        continuation.yield(payload)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// One cloud suggestion line cleaned, or nil when it is not a lyric line.
    /// Shared prompt-echo and assistant-preamble filter aligned with Android `promptEchoPattern`.
    /// Phrases that can begin real lyrics (`Do not`, `Sure `, `Here are`, `I can't`) require
    /// assistant-preamble context so real lyric lines are not stripped.
    private static let promptEchoPattern = #"^(?:task:|theme:|rhyme scheme:|lyrics context:|rules:|return exactly|return only|one suggestion|no numbering|do not (?:number|include|repeat|add|use|output|explain|write|mention|return|resolve|copy|apologize)\b|keep each|you are rhymeai|sure(?:,|\s+here\b)|here are (?:(?:\d+|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|some|a few|my|your)\b|.*:\s*$)|i can(?:not|['’]t) (?:(?:help|do that|assist|fulfill|provide|generate|write|comply|complete)\b|.*:\s*$)|as an ai)"#

    func cleanSuggestionLine(_ line: String) -> String? {
        var cleaned = stripLocalModelArtifacts(line)
        if cleaned.hasPrefix("```json") { cleaned = String(cleaned.dropFirst(7)) }
        if cleaned.hasPrefix("```") { cleaned = String(cleaned.dropFirst(3)) }
        if cleaned.hasSuffix("```") { cleaned = String(cleaned.dropLast(3)) }
        cleaned = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.isEmpty { return nil }
        let markerOnly = #"^(?:_?response>|_?model_response>|assistant_response>|model_response>|<?/?(?:start|end)_?(?:of_?)?turn>?\w*|<[^>]+>|user|model|assistant)\s*$"#
        if cleaned.range(of: markerOnly, options: [.regularExpression, .caseInsensitive]) != nil {
            return nil
        }
        let markerPrefix = #"^(?:_?response>|_?model_response>|assistant_response>|model_response>|assistant:|model:|user:|<?/?(?:start|end)_?(?:of_?)?turn>?\w*)\s*"#
        if let range = cleaned.range(of: markerPrefix, options: [.regularExpression, .caseInsensitive]) {
            cleaned = String(cleaned[range.upperBound...])
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let range = cleaned.range(of: #"^(?:[-*]\s+|\d+[.)]\s*)"#, options: .regularExpression) {
            cleaned = String(cleaned[range.upperBound...])
        }
        if (cleaned.hasPrefix("\"") && cleaned.hasSuffix("\"")) || (cleaned.hasPrefix("'") && cleaned.hasSuffix("'")), cleaned.count > 1 {
            cleaned = String(cleaned.dropFirst().dropLast())
        }
        cleaned = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
        // Prompt echoes and assistant preambles, aligned with Android `promptEchoPattern`.
        if cleaned.range(of: Self.promptEchoPattern, options: [.regularExpression, .caseInsensitive]) != nil {
            return nil
        }
        if containsLocalControlMarker(cleaned) {
            return nil
        }
        if cleaned.isEmpty || cleaned.count > 140 { return nil }
        return cleaned
    }

    private func validatedLocalLyricLine(_ line: String, maxLength: Int) -> String? {
        guard !SynonymSanitizer.containsMarkupOrControl(line),
              line.rangeOfCharacter(from: CharacterSet(charactersIn: "#[]*\u{0060}_{}~|•●‣◦⁃∙·▪▫⁌⁍○")) == nil,
              !line.hasPrefix(">"),
              !normalizeSuggestionKey(line).isEmpty,
              line.range(of: #"^(?:[‒–—]\s+|[A-Za-z][.)]\s+|“.*”$|‘.*’$|«.*»$)"#, options: .regularExpression) == nil,
              line.range(
                of: #"^(?:task|theme|rhyme scheme|lyrics context|rules|complexity|current song section|instruction|action|context|assistant|model|user|rewrite|replacement|answer|output|verse|chorus|bridge):"#,
                options: [.regularExpression, .caseInsensitive]
              ) == nil,
              cleanLocalOutputLine(line, maxLength: maxLength) == line else { return nil }
        return line
    }

    private func validatedLocalSuggestionLine(_ raw: String) -> String? {
        let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let cleaned = validatedLocalLyricLine(line, maxLength: 140),
              !cleaned.isEmpty,
              cleaned.split(whereSeparator: \.isWhitespace).count < 16 else { return nil }
        return cleaned
    }

    private func existingSuggestionKeys(in lyrics: String) -> Set<String> {
        Set(lyrics.components(separatedBy: .newlines)
            .map(normalizeSuggestionKey)
            .filter { !$0.isEmpty })
    }

    private func normalizeSuggestionKey(_ text: String) -> String {
        text.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .joined()
    }

    // MARK: - Prompt Builder

    private static func explicitSectionLabelForSection(
        in lyrics: String,
        section: SongSection,
        ordinal: Int
    ) -> String? {
        let rawLines = lyrics.components(separatedBy: "\n")
        guard let ref = SectionMap(lyrics: lyrics).sections.first(where: {
            $0.type == section && $0.ordinal == ordinal
        }),
        rawLines.indices.contains(ref.lineRange.lowerBound) else {
            return nil
        }
        return SectionMap.headerTitle(
            rawLines[ref.lineRange.lowerBound]
                .trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }

    private static func explicitSectionLabelAtOffset(
        in lyrics: String,
        characterOffset: Int?
    ) -> String? {
        guard let characterOffset else { return nil }
        let safeOffset = min(max(characterOffset, 0), lyrics.count)
        let lineIndex = lyrics.prefix(safeOffset).reduce(into: 0) { count, character in
            if character == "\n" { count += 1 }
        }
        let rawLines = lyrics.components(separatedBy: "\n")
        guard let ref = SectionMap(lyrics: lyrics).sectionAt(lineIndex: lineIndex),
              rawLines.indices.contains(ref.lineRange.lowerBound) else {
            return nil
        }
        return SectionMap.headerTitle(
            rawLines[ref.lineRange.lowerBound]
                .trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }

    private static func sectionLabelDirective(_ label: String?) -> String? {
        guard let label else { return nil }
        let safeLabel = label
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\"", with: "'")
        guard !safeLabel.isEmpty else { return nil }

        let squashed = safeLabel.lowercased()
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: " ", with: "")
        let role: String
        if squashed.contains("prechorus") {
            role = "Build momentum and tension toward the chorus without resolving the hook early."
        } else if squashed.hasPrefix("intro") {
            role = "Establish the song's mood, world, or central image while leaving room for the song to open up."
        } else if squashed.hasPrefix("hook") {
            role = "Center the shortest, most memorable, repeatable phrase in the song."
        } else if squashed.hasPrefix("refrain") {
            role = "Craft a returning line or compact phrase that can recur without becoming a full chorus."
        } else if squashed.hasPrefix("interlude") {
            role = "Use this as a sparse transition; keep any lyric minimal and textural."
        } else if squashed.hasPrefix("outro") {
            role = "Resolve or echo the song's core idea and create a clear sense of closure."
        } else {
            role = "Follow the named section's structural role when shaping the next line."
        }
        return """
        Current section label: "\(safeLabel)". Treat this label as song structure, not lyric content.
        Section-specific direction: \(role)
        """
    }

    func buildPrompt(
        theme: String,
        lyrics: String,
        targetRhymeLine: String?,
        rhymeType: RhymeType,
        rhymeScheme: String,
        currentLetter: String,
        currentSection: SongSection = .unknown,
        sectionOrdinal: Int = 1,
        firstChorusLines: [String]? = nil,
        complexity: RhymeComplexity,
        useWholeSongContext: Bool
    ) -> String {
        // A written theme is sent in both modes; whole-song context only changes the fallback.
        let effectiveTheme = !theme.isEmpty ? theme : (useWholeSongContext
            ? "Whole song context enabled; infer the theme from the full lyrics."
            : "No specific theme provided")

        let permittedChorusLines = useWholeSongContext ? firstChorusLines : nil
        let lyricsContext = useWholeSongContext ? lyrics : (targetRhymeLine ?? "")
        let constraintBlock = Self.rhymeConstraintBlock(
            targetRhymeLine: targetRhymeLine,
            rhymeType: rhymeType,
            currentSection: currentSection,
            firstChorusEndWords: permittedChorusLines.map { Self.endWords(of: $0) },
            complexity: complexity
        )
        // Over-generate 2x when ending words are constrained so the rhyme
        // filter can discard misses and still deliver a full set.
        let requestCount = constraintBlock == nil ? Self.suggestionCount : Self.suggestionCount * 2

        var rhymeInstruction: String
        if let target = targetRhymeLine {
            rhymeInstruction = """
            Crucially, the new line MUST end with a **\(rhymeType.displayName)** to this specific line: "\(target)".
            """
        } else {
            rhymeInstruction = """
            Since this is a new rhyme sound ("\(currentLetter)"), the new line should introduce a new end-rhyme that fits the meter and theme.
            """
        }
        if let constraintBlock {
            rhymeInstruction += "\n" + constraintBlock
        }

        // Verbatim section-instance sentences for parity with Android.
        let sectionInstanceHint = Self.sectionInstanceSentence(
            section: currentSection,
            ordinal: sectionOrdinal,
            firstChorusLines: permittedChorusLines
        )
        let sectionLabelHint = useWholeSongContext ? Self.sectionLabelDirective(
            Self.explicitSectionLabelForSection(
                in: lyrics,
                section: currentSection,
                ordinal: sectionOrdinal
            )
        ) : nil

        let rhymeAdherence = targetRhymeLine != nil
            ? ", and strictly adhere to the requested rhyme type (\(rhymeType.displayName))"
            : ""
        let songContextInstruction = useWholeSongContext
            ? "Analyze the whole song for story arc, recurring images, hook language, speaker perspective, tone, and vocabulary. Make each suggestion feel connected to the entire song while still fitting the immediate target line and rhyme scheme."
            : "Prioritize the immediate writing context, current stanza, target line, rhyme scheme, and provided theme/context."

        var prompt = """
        You are an expert songwriter and lyricist.
        The user is writing a song with the following theme/context: "\(effectiveTheme)".
        Here are the current lyrics:
        \"""
        \(lyricsContext)
        \"""

        The user needs a line that follows the current lyrics.
        The current stanza follows a "\(rhymeScheme)" rhyme scheme, and the next line corresponds to the letter "\(currentLetter)".
        Current song section: \(currentSection.displayName).
        \(currentSection.promptHint)
        """
        if let sectionLabelHint {
            prompt += "\n" + sectionLabelHint
        }
        if let sectionInstanceHint, !sectionInstanceHint.isEmpty {
            prompt += "\n" + sectionInstanceHint
        }
        prompt += """

        \(rhymeInstruction)
        \(songContextInstruction)

        Complexity level: \(complexity.label). \(complexity.promptHint)

        Provide \(requestCount) creative, poetic, and contextually relevant suggestions for the next line.
        Make sure the rhythm and meter match the style of the current lyrics\(rhymeAdherence).

        Respond with exactly \(requestCount) lines, one suggestion per line. No numbering, no bullets, no quotes, no markdown, no code fences, and no commentary — just the bare suggestion lines.
        """
        return prompt
    }

    /// Constraint block shared by the cloud and local prompts. Returns nil
    /// when there is no target line or the dictionary can't offer ending
    /// words — then prompts and counts must stay exactly as before.
    ///
    /// When `firstChorusEndWords` is non-nil the candidates are prepended with
    /// those words (chorus repeat) or have them removed (verse/bridge exclusion).
    /// `complexity` shapes the allowed list (`RhymeConstraint.levelEndWords`):
    /// two-or-more-syllable rhymes first at `.complex`, one-syllable rhymes at `.simple`.
    static func rhymeConstraintBlock(
        targetRhymeLine: String?,
        rhymeType: RhymeType,
        currentSection: SongSection = .unknown,
        firstChorusEndWords: [String]? = nil,
        complexity: RhymeComplexity = .moderate
    ) -> String? {
        rhymeConstraintWords(
            targetRhymeLine: targetRhymeLine,
            rhymeType: rhymeType,
            currentSection: currentSection,
            firstChorusEndWords: firstChorusEndWords,
            complexity: complexity
        ).map(rhymeConstraintText)
    }

    /// The target and allowed end words behind `rhymeConstraintBlock`; nil in the same cases.
    static func rhymeConstraintWords(
        targetRhymeLine: String?,
        rhymeType: RhymeType,
        currentSection: SongSection = .unknown,
        firstChorusEndWords: [String]? = nil,
        complexity: RhymeComplexity = .moderate
    ) -> (target: String, targetWord: String, words: [String])? {
        guard let target = targetRhymeLine,
              !target.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        let targetWord = RhymeConstraint.lineEndWord(target)
        guard !targetWord.isEmpty else { return nil }
        var candidates = RhymeConstraint.candidateEndWords(
            targetWord: targetWord, rhymeType: rhymeType, complexity: complexity
        )
        guard !candidates.isEmpty else { return nil }

        // Chorus 2nd+: first-chorus end words in the requested rhyme relation to the
        // target go first (Android `suggestionRhymeConstraint`, eval
        // `suggestion_rhyme_constraint`), deduplicated, and the merged list is cut
        // back to the limit. Hooks are not filtered through the complexity level and
        // levelEndWords is not reapplied after the merge: chorus consistency wins
        // over the level (which is why the Simple hint only prefers one-syllable
        // endings), and reapplying the Complex partition would demote a one-syllable hook.
        // Verse/Bridge: exclude first-chorus end words to diversify rhyme sounds.
        if let chorusWords = firstChorusEndWords, !chorusWords.isEmpty {
            switch currentSection {
            case .chorus:
                var promoted: [String] = []
                for word in chorusWords where word != targetWord && !promoted.contains(word)
                    && ProsodyAnalyzer.rhymeRelation(candidateWord: word, targetWord: targetWord) == rhymeType {
                    promoted.append(word)
                }
                candidates = Array((promoted + candidates.filter { !promoted.contains($0) })
                    .prefix(RhymeConstraint.candidateLimit))
            case .verse, .bridge:
                // Strip chorus end-words unless doing so would empty the list.
                let filtered = candidates.filter { !chorusWords.contains($0) }
                if !filtered.isEmpty { candidates = filtered }
            case .unknown:
                break
            }
        }

        return (target, targetWord, candidates)
    }

    private static func rhymeConstraintText(_ constraint: (target: String, targetWord: String, words: [String])) -> String {
        """
        The new line must rhyme with: "\(constraint.target)" (it ends with "\(constraint.targetWord)").
        End each line with one of these rhyming words: \(constraint.words.joined(separator: ", ")) (choose the most natural fit).
        """
    }

    /// End-word rule for the on-device Rules list, byte-identical to Android
    /// `localEndWordRule`: a list with fewer than six distinct (case-folded)
    /// words allows repeats. A later chorus can list its hook word several times.
    static func localEndWordRule(allowedWords: [String]?) -> String {
        guard let allowedWords else { return "- End each line on a different word." }
        return Set(allowedWords.map { $0.lowercased() }).count >= suggestionCount
            ? "- End each line on a different word from the allowed list."
            : "- The allowed list has fewer than six words, so end words may repeat, but the six lines must still be six different ideas."
    }

    /// Verbatim section-instance sentence inserted after the section hint.
    /// Matches the Android implementation exactly.
    static func sectionInstanceSentence(
        section: SongSection,
        ordinal: Int,
        firstChorusLines: [String]?
    ) -> String? {
        switch section {
        case .chorus:
            guard ordinal >= 2, let lines = firstChorusLines, !lines.isEmpty else { return nil }
            let joined = lines.joined(separator: "\n")
            return "This is the chorus (instance \(ordinal)). Keep hook language and ending words consistent with the established chorus:\n\(joined)"
        case .verse:
            return "This is Verse \(ordinal)."
        case .bridge:
            return "This is the bridge — introduce a contrasting rhyme sound and cadence; avoid the chorus's ending words."
        case .unknown:
            return nil
        }
    }

    /// Last word of each line, normalized — used to derive end-word sets from
    /// a block of chorus lines for constraint building.
    static func endWords(of lines: [String]) -> [String] {
        lines.compactMap { line -> String? in
            let w = RhymeConstraint.lineEndWord(line)
            return w.isEmpty ? nil : w
        }
    }

    // MARK: - Cloud providers

    private enum ProviderRequestKind {
        case rawJSON
        case stream

        var isStreaming: Bool {
            if case .stream = self { return true }
            return false
        }

        var requestsJSON: Bool {
            if case .rawJSON = self { return true }
            return false
        }
    }

    private struct ProviderHTTPRequest {
        let url: URL
        let headers: [String: String]
        let body: Data
    }

    private func callCloudText(
        provider: AIProvider,
        apiKey: String,
        modelId: String,
        prompt: String,
        kind: ProviderRequestKind
    ) async throws -> String {
        let request = try makeProviderRequest(
            provider: provider,
            apiKey: apiKey,
            modelId: modelId,
            prompt: prompt,
            kind: kind
        )
        let data = try await httpPost(url: request.url, headers: request.headers, body: request.body)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw AIServiceError.decodingError
        }
        return try Self.responseText(provider: provider, from: json)
    }

    private func makeProviderRequest(
        provider: AIProvider,
        apiKey: String,
        modelId: String,
        prompt: String,
        kind: ProviderRequestKind
    ) throws -> ProviderHTTPRequest {
        switch provider {
        case .gemini:
            return try makeGeminiRequest(apiKey: apiKey, modelId: modelId, prompt: prompt, kind: kind)
        case .openai:
            return try makeOpenAIRequest(apiKey: apiKey, modelId: modelId, prompt: prompt, kind: kind)
        case .claude:
            return try makeClaudeRequest(apiKey: apiKey, modelId: modelId, prompt: prompt, kind: kind)
        case .local:
            throw AIServiceError.invalidResponse
        }
    }

    private func makeGeminiRequest(
        apiKey: String,
        modelId: String,
        prompt: String,
        kind: ProviderRequestKind
    ) throws -> ProviderHTTPRequest {
        let url = try Self.geminiURL(
            modelId: modelId,
            method: kind.isStreaming ? "streamGenerateContent" : "generateContent",
            query: kind.isStreaming ? "alt=sse" : nil
        )
        var body: [String: Any] = [
            "contents": [["parts": [["text": prompt]]]]
        ]
        if kind.requestsJSON {
            body["generationConfig"] = ["responseMimeType": "application/json"]
        }
        return ProviderHTTPRequest(
            url: url,
            headers: [
                "Content-Type": "application/json",
                "x-goog-api-key": apiKey
            ],
            body: try JSONSerialization.data(withJSONObject: body)
        )
    }

    private func makeOpenAIRequest(
        apiKey: String,
        modelId: String,
        prompt: String,
        kind: ProviderRequestKind
    ) throws -> ProviderHTTPRequest {
        guard let url = URL(string: "https://api.openai.com/v1/chat/completions") else {
            throw AIServiceError.invalidResponse
        }
        var body: [String: Any] = [
            "model": modelId,
            "messages": [["role": "user", "content": prompt]]
        ]
        if kind.isStreaming {
            body["stream"] = true
            body["temperature"] = 0.8
        } else if kind.requestsJSON {
            body["response_format"] = ["type": "json_object"]
        }
        var headers = [
            "Content-Type": "application/json",
            "Authorization": "Bearer \(apiKey)"
        ]
        if kind.isStreaming {
            headers["Accept"] = "text/event-stream"
        }
        return ProviderHTTPRequest(
            url: url,
            headers: headers,
            body: try JSONSerialization.data(withJSONObject: body)
        )
    }

    private func makeClaudeRequest(
        apiKey: String,
        modelId: String,
        prompt: String,
        kind: ProviderRequestKind
    ) throws -> ProviderHTTPRequest {
        guard let url = URL(string: "https://api.anthropic.com/v1/messages") else {
            throw AIServiceError.invalidResponse
        }
        var body: [String: Any] = [
            "model": modelId,
            "max_tokens": 1024,
            "messages": [["role": "user", "content": prompt]]
        ]
        if kind.isStreaming {
            body["stream"] = true
        }
        var headers = [
            "Content-Type": "application/json",
            "x-api-key": apiKey,
            "anthropic-version": "2023-06-01"
        ]
        if kind.isStreaming {
            headers["Accept"] = "text/event-stream"
        }
        return ProviderHTTPRequest(
            url: url,
            headers: headers,
            body: try JSONSerialization.data(withJSONObject: body)
        )
    }

    private static func responseText(provider: AIProvider, from json: [String: Any]) throws -> String {
        switch provider {
        case .gemini:
            return try geminiText(from: json)
        case .openai:
            return try openAIText(from: json)
        case .claude:
            return try claudeText(from: json)
        case .local:
            throw AIServiceError.invalidResponse
        }
    }

    private static func openAIText(from json: [String: Any]) throws -> String {
        guard let choices = json["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any],
              let content = message["content"] as? String else {
            throw AIServiceError.decodingError
        }
        return content
    }

    private static func claudeText(from json: [String: Any]) throws -> String {
        guard let contentArray = json["content"] as? [[String: Any]],
              let text = contentArray.first?["text"] as? String else {
            throw AIServiceError.decodingError
        }
        return text
    }

    private static func streamText(provider: AIProvider, payload: String) throws -> String? {
        guard let chunk = try? JSONSerialization.jsonObject(with: Data(payload.utf8)) as? [String: Any] else {
            return nil
        }
        switch provider {
        case .gemini:
            guard let candidates = chunk["candidates"] as? [[String: Any]],
                  let content = candidates.first?["content"] as? [String: Any],
                  let parts = content["parts"] as? [[String: Any]],
                  let text = parts.first?["text"] as? String else {
                return nil
            }
            return text
        case .openai:
            guard let choices = chunk["choices"] as? [[String: Any]],
                  let delta = choices.first?["delta"] as? [String: Any],
                  let content = delta["content"] as? String else {
                return nil
            }
            return content
        case .claude:
            // A mid-stream error event ends the reply; its message is not shown, as with HTTP errors.
            if chunk["type"] as? String == "error" {
                let errorType = (chunk["error"] as? [String: Any])?["type"] as? String
                if errorType == "rate_limit_error" {
                    throw AIServiceError.apiError(statusCode: 429, message: userFacingStatusMessage(for: 429))
                }
                throw AIServiceError.apiError(statusCode: 500, message: "Claude could not finish the response. Try again.")
            }
            guard chunk["type"] as? String == "content_block_delta",
                  let delta = chunk["delta"] as? [String: Any],
                  let text = delta["text"] as? String else {
                return nil
            }
            return text
        case .local:
            return nil
        }
    }

    // MARK: - Local

    private func buildLocalPrompt(
        theme: String,
        lyrics: String,
        stanzaLines: [String]?,
        targetRhymeLine: String?,
        rhymeType: RhymeType,
        rhymeScheme: String,
        currentLetter: String,
        currentSection: SongSection = .unknown,
        sectionOrdinal: Int = 1,
        firstChorusLines: [String]? = nil,
        complexity: RhymeComplexity,
        useWholeSongContext: Bool,
        cursorLineIndex: Int? = nil,
        fitLevel: Int = 0
    ) -> String {
        let permittedChorusLines = useWholeSongContext ? firstChorusLines : nil
        let constraint = Self.rhymeConstraintWords(
            targetRhymeLine: targetRhymeLine,
            rhymeType: rhymeType,
            currentSection: currentSection,
            firstChorusEndWords: permittedChorusLines.map { Self.endWords(of: $0) },
            complexity: complexity
        )
        let constraintBlock = constraint.map(Self.rhymeConstraintText)
        let requestCount = Self.suggestionCount

        var rhymeHint: String
        if let targetRhymeLine {
            rhymeHint = "End every suggestion with a \(rhymeType.displayName.lowercased()) for: \"\(targetRhymeLine)\"."
        } else {
            rhymeHint = "Start a new rhyme sound for letter \"\(currentLetter)\"."
        }
        if let constraintBlock {
            rhymeHint += "\n" + constraintBlock
        }

        let sectionInstanceHint = Self.sectionInstanceSentence(
            section: currentSection,
            ordinal: sectionOrdinal,
            firstChorusLines: permittedChorusLines.map {
                Self.localChorusQuote($0, charLimit: Self.localChorusCharLimit >> fitLevel)
            }
        )

        let songContextInstruction = useWholeSongContext
            ? "Use the whole-song context for story arc, recurring images, hook language, speaker perspective, tone, and vocabulary."
            : "Use the immediate stanza, rhyme target, and theme first."
        var trimmedTheme = theme.trimmingCharacters(in: .whitespacesAndNewlines)
        // Fit levels past 0 cut a long theme too; level 0 is the trained prompt as is.
        if fitLevel > 0 { trimmedTheme = String(trimmedTheme.prefix(480 >> fitLevel)) }
        let effectiveTheme = trimmedTheme.isEmpty ? "Infer from the lyrics." : trimmedTheme
        let lyricsContext = Self.localLyricsContext(
            lyrics: lyrics,
            stanzaLines: stanzaLines,
            useWholeSongContext: useWholeSongContext,
            cursorLineIndex: cursorLineIndex,
            fitLevel: fitLevel
        )

        var prompt = """
        You are RhymeAI's on-device songwriting assistant.

        Task: write exactly \(requestCount) next-line options for the song.
        Theme: \(effectiveTheme)
        Rhyme scheme: "\(rhymeScheme)"; next line is "\(currentLetter)".
        Current song section: \(currentSection.displayName).
        \(currentSection.promptHint)
        """
        if let sectionInstanceHint, !sectionInstanceHint.isEmpty {
            prompt += "\n" + sectionInstanceHint
        }
        let endWordRule = Self.localEndWordRule(allowedWords: constraint?.words)
        prompt += """

        \(rhymeHint)
        \(Self.localSuggestionIntent)
        \(songContextInstruction)
        Complexity: \(complexity.label). \(complexity.promptHint)

        Lyrics context:
        \"""
        \(lyricsContext)
        \"""

        Rules:
        - Return exactly \(requestCount) lines.
        - One suggestion per line.
        - Return only candidate lyric lines.
        - Make the six lines six different directions: a different idea, image or angle in each. Do not write the same thought six ways.
        \(endWordRule)
        - Write them as raw material in the writer's own voice: match the length, plainness and capitalisation of the lines around it.
        - Do not resolve or conclude the song, do not sum it up, and no grand statements.
        - Stay inside what the song is already about.
        - Do not copy any existing lyric line.
        - Do not repeat the same suggestion.
        - No numbering, bullets, quotes, markdown, labels, or explanation.
        - Do not apologize, explain limitations, or restate the rules.
        - Keep each suggestion under 16 words.
        """
        return prompt
    }

    /// The lyrics an on-device prompt quotes: only the lines up to the cursor line
    /// (nil means the last line), never the lines after it. Whole-song mode windows
    /// that prefix within head + tail units; off mode sends the cursor's stanza (from
    /// the blank line or section header above it) within `localRecentContextChars`.
    /// Byte-identical to Android `localLyricsContext` and the eval
    /// `local_lyrics_context` (shared/fixtures/local-lyric-window-v1.json).
    /// `fitLevel` halves every budget once per level, for a prompt that must shrink
    /// to fit the model's context; level 0 is the shared rule.
    static func localLyricsContext(
        lyrics: String,
        stanzaLines: [String]? = nil,
        useWholeSongContext: Bool,
        cursorLineIndex: Int?,
        fitLevel: Int = 0
    ) -> String {
        // A caller without the song text (tests) passes only the cursor's stanza.
        let source = lyrics.isEmpty ? (stanzaLines ?? []).joined(separator: "\n") : lyrics
        let lines = source.components(separatedBy: "\n")
        let c = min(max(cursorLineIndex ?? lines.count - 1, 0), lines.count - 1)
        let prefix = Array(lines[0...c])
        if useWholeSongContext {
            return localLyricWindow(
                prefix.joined(separator: "\n"),
                cursorLine: c,
                budget: (localWholeSongHeadChars + localWholeSongTailChars) >> fitLevel,
                headBudget: localWholeSongHeadChars >> fitLevel
            )
        }
        let start = stanzaStart(in: prefix, cursor: c)
        return localLyricWindow(
            prefix[start...c].joined(separator: "\n"),
            cursorLine: c - start,
            budget: localRecentContextChars >> fitLevel,
            headBudget: 0
        )
    }

    /// Rewrite context anchored at the selection's last line, so the lyrics quoted
    /// are those up to and including the selected passage.
    static func localRewriteLyricsContext(
        lyrics: String,
        selectionStart: Int?,
        selection: String,
        useWholeSongContext: Bool,
        fitLevel: Int = 0
    ) -> String {
        // `selectionStart` counts Characters; "\r\n" is one Character, so count UTF-16 newlines.
        // Trailing line endings on a full-line selection do not select the following line.
        func newlines<S: StringProtocol>(_ text: S) -> Int { text.utf16.reduce(0) { $1 == 10 ? $0 + 1 : $0 } }
        var selectionUTF16 = selection.utf16[...]
        while let last = selectionUTF16.last, last == 10 || last == 13 {
            selectionUTF16 = selectionUTF16.dropLast()
        }
        let selectionNewlines = selectionUTF16.reduce(0) { $1 == 10 ? $0 + 1 : $0 }
        let anchorEndLine = selectionStart.map { newlines(lyrics.prefix(max($0, 0))) + selectionNewlines }
        return localLyricsContext(
            lyrics: lyrics,
            useWholeSongContext: useWholeSongContext,
            cursorLineIndex: anchorEndLine,
            fitLevel: fitLevel
        )
    }

    /// Lines up to `cursorLine` (nil means the last line) over `budget` UTF-16 units
    /// keep, in order: the cursor's stanza (from the blank line or section header
    /// above it; if too long, the line before the cursor and the cursor line; if
    /// still too long, the cursor line); the opening lines up to `headBudget`; then
    /// the lines above that window, nearest first, until the budget is spent. A
    /// skipped run holding a lyric becomes one marker line (room for two markers is
    /// reserved), so the result never exceeds `budget`. A cursor line longer than
    /// the budget keeps its end (where the next line goes) after a marker; the cut
    /// never starts on a low surrogate. Lines after the cursor are never included.
    /// Byte-identical to Android `AIService.localLyricWindow` and the eval
    /// `local_lyric_window`.
    static func localLyricWindow(_ lyrics: String, cursorLine: Int?, budget: Int, headBudget: Int) -> String {
        let all = lyrics.components(separatedBy: "\n")
        let c = min(max(cursorLine ?? all.count - 1, 0), all.count - 1)
        let lines = Array(all[0...c])
        let prefixText = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        if prefixText.utf16.count <= budget { return prefixText }
        let lineBudget = max(budget - 2 * (localTrimMarker.utf16.count + 1), 1)
        func cost(_ i: Int) -> Int { lines[i].utf16.count + 1 }
        func cost(_ range: ClosedRange<Int>) -> Int { range.reduce(0) { $0 + cost($1) } }

        var lo = stanzaStart(in: lines, cursor: c)
        if cost(lo...c) > lineBudget { lo = max(c - 1, 0) }
        if cost(lo...c) > lineBudget { lo = c }
        var cut: String?
        var headCount = 0
        if cost(c) > lineBudget {
            let units = Array(lines[c].utf16)
            var start = units.count - (lineBudget - 1)
            if start < units.count, UTF16.isTrailSurrogate(units[start]) { start += 1 }
            cut = String(decoding: units[start...], as: UTF16.self)
        } else {
            var used = cost(lo...c)
            var headUsed = 0
            while headCount < lo, headUsed + cost(headCount) <= headBudget, used + cost(headCount) <= lineBudget {
                headUsed += cost(headCount)
                used += cost(headCount)
                headCount += 1
            }
            while lo - 1 >= headCount, used + cost(lo - 1) <= lineBudget {
                lo -= 1
                used += cost(lo)
            }
        }

        var out = Array(lines[0..<headCount])
        if cut != nil || lines[headCount..<lo].contains(where: { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
            out.append(localTrimMarker)
        }
        out += cut.map { [$0] } ?? Array(lines[lo...c])
        return out.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// First line of the cursor's stanza: the line after the nearest blank line
    /// above the cursor, or the nearest section header at or above it (kept).
    static func stanzaStart(in lines: [String], cursor c: Int) -> Int {
        for i in stride(from: c, through: 0, by: -1) {
            if i < c, lines[i].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return i + 1 }
            if isSectionHeader(lines[i]) { return i }
        }
        return 0
    }

    /// Bracketed (`[Verse 2]`, non-blank inside) or bare (`Chorus`, `Pre-chorus`,
    /// `Verse 2`, `Refrain`) section header: Android `SectionMap.headerTitle` and the
    /// eval's `_is_header_line`.
    static func isSectionHeader(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count > 2, trimmed.hasPrefix("["), trimmed.hasSuffix("]") {
            return !trimmed.dropFirst().dropLast().trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        return trimmed.range(
            of: #"^(verse|chorus|hook|bridge|pre[- ]?chorus|intro|outro|refrain|interlude)(\s+\d+)?$"#,
            options: [.regularExpression, .caseInsensitive]
        ) != nil
    }

    /// The first chorus as a later chorus's on-device prompt quotes it: its first
    /// `localChorusLineLimit` lines, joined and cut to `charLimit` UTF-16 units
    /// (never splitting a surrogate pair), as Android and the eval cut it.
    static func localChorusQuote(_ lines: [String], charLimit: Int) -> [String] {
        let quote = utf16Prefix(lines.prefix(localChorusLineLimit).joined(separator: "\n"), charLimit)
        return quote.isEmpty ? [] : quote.components(separatedBy: "\n")
    }

    /// The first `limit` UTF-16 units of `text`, one fewer when the cut would split a
    /// surrogate pair (Android `takeUtf16CodeUnits`).
    static func utf16Prefix(_ text: String, _ limit: Int) -> String {
        let units = Array(text.utf16)
        var end = min(units.count, max(limit, 0))
        if end > 0, end < units.count, UTF16.isLeadSurrogate(units[end - 1]) { end -= 1 }
        return String(decoding: units[..<end], as: UTF16.self)
    }

    /// The first of `build(level)` for levels 0..<`localPromptFitLevels` whose
    /// rendered tokens leave `maxTokens` of the model's context for output (the last
    /// level when none does). A runner that cannot count tokens gets level 0.
    static func fitGGUFPrompt(
        maxTokens: Int,
        runner: LocalGGUFRunner,
        filePath: String,
        build: (Int) -> String
    ) async throws -> String {
        let limit = Int(GGUFModelService.contextLength) - maxTokens
        var prompt = build(0)
        for level in 0..<localPromptFitLevels {
            if level > 0 { prompt = build(level) }
            guard let count = try await runner.tokenCount(for: prompt, loading: filePath) else { return prompt }
            if count <= limit { return prompt }
        }
        return prompt
    }

    static func localSnapshotDelta(previous: String, current: String) throws -> String {
        guard current.utf8.starts(with: previous.utf8) else { throw AIServiceError.decodingError }
        return String(decoding: current.utf8.dropFirst(previous.utf8.count), as: UTF8.self)
    }

    @available(iOS 26.0, macOS 26.0, *)
    private func streamAppleLocalChunks(prompt: String) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let model = SystemLanguageModel.default
                    guard model.isAvailable else {
                        throw AIServiceError.localModelUnavailable(reason: describe(model.availability))
                    }
                    let session = LanguageModelSession(
                        model: model,
                        instructions: "You are an expert songwriter and lyricist. Return concise lyric line suggestions only."
                    )
                    var previous = ""
                    for try await snapshot in session.streamResponse(to: prompt) {
                        try Task.checkCancellation()
                        continuation.yield(try Self.localSnapshotDelta(previous: previous, current: snapshot.content))
                        previous = snapshot.content
                    }
                    try Task.checkCancellation()
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: Self.mapLocalGenerationError(error))
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    @available(iOS 26.0, macOS 26.0, *)
    private func describe(_ availability: SystemLanguageModel.Availability) -> String {
        switch availability {
        case .available:
            return "ready"
        case .unavailable(.deviceNotEligible):
            return Self.deviceNotEligibleReason
        case .unavailable(.appleIntelligenceNotEnabled):
            return Self.appleIntelligenceNotEnabledReason
        case .unavailable(.modelNotReady):
            return Self.modelNotReadyReason
        @unknown default:
            return "unknown availability state."
        }
    }

    // MARK: - GGUF / Gemma routing helpers

    /// Returns true when calls should be routed through the Gemma GGUF runner.
    /// Conditions: llama.cpp engine is compiled in, engine choice is .gemma,
    /// and at least one GGUF file exists in the models directory.
    static func shouldUseGemma(
        engineChoice: GGUFEngineChoice = GGUFEngineChoice.current,
        ggufPath: String? = firstGGUFPath()
    ) -> Bool {
        guard GGUFModelService.isEngineAvailable else { return false }
        return engineChoice == .gemma && ggufPath != nil
    }

    static func firstGGUFPath() -> String? {
        GGUFModelSelection.resolvedModelURL()?.path
    }

    static func synonymLocalIdentity(provider: AIProvider) -> SynonymLocalIdentity? {
        guard provider == .local else { return nil }
        let resolvedPath = firstGGUFPath()
        return SynonymLocalIdentity(
            engineChoice: GGUFEngineChoice.current,
            selectedFileName: GGUFModelSelection.currentFileName,
            resolvedGGUFPath: resolvedPath,
            revision: SynonymLocalRevision.current()
        )
    }

    static func unloadGGUFRunner() async {
        await ggufRunner.unload()
    }

    /// The Gemma engine is chosen but the user deleted its model and has not picked another:
    /// the assistant stays in the local-model setup state instead of silently moving to
    /// Apple Intelligence.
    static func gemmaChoiceCleared(
        engineChoice: GGUFEngineChoice = GGUFEngineChoice.current,
        cleared: Bool = GGUFModelSelection.isCleared()
    ) -> Bool {
        engineChoice == .gemma && cleared
    }

    static let noGGUFModelReason = "No GGUF model found. Download a Gemma model in Settings."
    static let suggestionsRequireIOS26Reason = "Apple Intelligence local suggestions require iOS 26 or later."
    static let synonymsRequireIOS26Reason = "Apple Intelligence synonyms require iOS 26 or later."
    static let rewritesRequireIOS26Reason = "Apple Intelligence rewrites require iOS 26 or later."
    static let deviceNotEligibleReason = "this device is not eligible for Apple Intelligence local models."
    static let appleIntelligenceNotEnabledReason = "Apple Intelligence is not enabled."
    static let modelNotReadyReason = "the local model is still downloading or not ready yet."
    /// Reasons meaning no on-device model is set up, so Retry cannot succeed.
    /// AIErrorRecoveryAction matches on these; still-downloading is left out on purpose.
    static let noModelReasons = [
        noGGUFModelReason, suggestionsRequireIOS26Reason, synonymsRequireIOS26Reason,
        rewritesRequireIOS26Reason, deviceNotEligibleReason, appleIntelligenceNotEnabledReason,
    ]

    /// Ensure the shared GGUF runner has the correct model loaded, then call
    /// generate(prompt:) and return the raw output.
    private func callGGUF(
        prompt: String,
        route capturedRoute: SynonymGGUFRoute? = nil,
        maxTokens: Int? = nil
    ) async throws -> String {
        let route: SynonymGGUFRoute
        if let capturedRoute {
            route = capturedRoute
        } else if let path = Self.firstGGUFPath() {
            route = SynonymGGUFRoute(filePath: path)
        } else {
            throw AIServiceError.localModelUnavailable(reason: Self.noGGUFModelReason)
        }
        return try await route.generate(prompt: prompt, runner: Self.ggufRunner, maxTokens: maxTokens)
    }

    static func streamGGUFChunks(
        prompt: String,
        filePath: String,
        runner: LocalGGUFRunner,
        maxTokens: Int? = nil
    ) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    _ = try await runner.generate(
                        prompt: prompt,
                        loading: filePath,
                        maxTokens: maxTokens,
                        onChunk: { continuation.yield($0) }
                    )
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private func callGGUFRewrite(
        action: RewriteAction,
        lyrics: String,
        selection: String,
        currentSection: SongSection,
        selectionStart: Int?,
        rejectedCandidates: Set<String>,
        useWholeSongContext: Bool,
        runner: LocalGGUFRunner = AIService.ggufRunner,
        filePath: String? = AIService.firstGGUFPath()
    ) async throws -> String {
        let singleWord = isSingleWordSelection(selection)
        let context = singleWord
            ? singleWordRewriteContext(lyrics: lyrics, selection: selection, selectionStart: selectionStart)
            : nil
        // A word inside a line has no rhyme position to strengthen; fail before inference.
        if singleWord, action == .harderRhyme, let context, !context.isLineEnding {
            throw AIServiceError.noSafeSingleWordRhyme
        }
        guard let filePath else {
            throw AIServiceError.localModelUnavailable(reason: Self.noGGUFModelReason)
        }
        let maxTokens = singleWord ? Self.singleWordRewriteMaxTokens : Self.passageRewriteMaxTokens
        var rejectKeys = rewriteRejectKeys(selection: selection, rejectedCandidates: rejectedCandidates)
        func generate(rejected: Set<String>) async throws -> String {
            let prompt = try await Self.fitGGUFPrompt(maxTokens: maxTokens, runner: runner, filePath: filePath) { level in
                buildGemmaRewritePrompt(
                    action: action,
                    lyrics: lyrics,
                    selection: selection,
                    currentSection: currentSection,
                    selectionStart: selectionStart,
                    rejectedCandidates: rejected,
                    useWholeSongContext: useWholeSongContext,
                    fitLevel: level
                )
            }
            let raw = try await runner.generate(prompt: prompt, loading: filePath, maxTokens: maxTokens, onChunk: { _ in })
            try Task.checkCancellation()
            // Leaked control or markup fails the response; cleaning only strips harmless wrapping.
            guard !SynonymSanitizer.containsMarkupOrControl(raw) else { throw AIServiceError.decodingError }
            if singleWord {
                return cleanLocalRewrite(raw, selection: selection)
            }
            var passage = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if (passage.hasPrefix("\"") && passage.hasSuffix("\"")) ||
                (passage.hasPrefix("'") && passage.hasSuffix("'")),
                passage.count >= 2 {
                passage = String(passage.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
            }
            return passage
                .replacingOccurrences(of: "\r\n", with: "\n")
                .replacingOccurrences(of: "\r", with: "\n")
                .components(separatedBy: "\n")
                .map { $0.trimmingCharacters(in: .whitespaces).isEmpty ? "" : $0 }
                .joined(separator: "\n")
        }

        if !singleWord {
            let passage = try validatedLocalPassage(try await generate(rejected: rejectedCandidates), selection: selection)
            guard !rejectKeys.contains(normalizeSuggestionKey(passage)) else { throw AIServiceError.decodingError }
            return passage
        }

        for _ in 0..<Self.localRewriteAttempts {
            let cleaned = try await generate(rejected: rejectKeys)
            let parsed = (try? validatedLocalWord(cleaned)) ?? ""
            let accepted = acceptLocalSingleWordRewrite(
                candidate: parsed,
                selection: selection,
                action: action,
                context: context,
                rejectedCandidates: rejectKeys
            )
            if !accepted.isEmpty { return accepted }
            let rejectedKey = normalizeSuggestionKey(parsed.isEmpty ? cleaned : parsed)
            if !rejectedKey.isEmpty { rejectKeys.insert(rejectedKey) }
        }
        if action == .harderRhyme { throw AIServiceError.noSafeSingleWordRhyme }
        throw AIServiceError.decodingError
    }

    /// The on-device GGUF rewrite prompt, byte-identical to Android
    /// `buildLocalRewriteUserPrompt` and the eval `build_rewrite_prompt`. Gemma gets
    /// the raw `action.instruction` (Apple's guardrail softening does not apply), and
    /// the lyrics context is anchored at the selection (`localRewriteLyricsContext`).
    private func buildGemmaRewritePrompt(
        action: RewriteAction,
        lyrics: String,
        selection: String,
        currentSection: SongSection = .unknown,
        selectionStart: Int? = nil,
        rejectedCandidates: Set<String> = [],
        useWholeSongContext: Bool = true,
        fitLevel: Int = 0
    ) -> String {
        let singleWord = isSingleWordSelection(selection)
        let selectedLine = selectionStart.flatMap { lyricLine(at: $0, in: lyrics) }
        let lyricsContext = Self.localRewriteLyricsContext(
            lyrics: lyrics,
            selectionStart: selectionStart,
            selection: selection,
            useWholeSongContext: useWholeSongContext,
            fitLevel: fitLevel
        )
        let taskLine = singleWord
            ? "Task: replace the selected word with a different word that fits the song."
            : "Task: rewrite the selected passage from the user's song."
        let instruction = singleWord && action == .harderRhyme
            ? "Replace this line-ending word with a stronger, fresher rhyming word that keeps the rhyme sound of \"\(selection)\" and fits the line's meaning and meter."
            : action.instruction
        let outputRules: String
        if singleWord {
            // The selection's own key goes last; Set has no insertion order to mirror.
            let selectionKey = normalizeSuggestionKey(selection)
            let rejectedKeys = rewriteRejectKeys(selection: selection, rejectedCandidates: rejectedCandidates)
            let orderedKeys = rejectedKeys.subtracting([selectionKey]).sorted()
                + (rejectedKeys.contains(selectionKey) ? [selectionKey] : [])
            let rejectedRule = orderedKeys.isEmpty
                ? ""
                : "- Do not return any of these rejected words: \(orderedKeys.joined(separator: ", "))."
            outputRules = """
            - Return exactly one replacement word.
            - The replacement must be different from the selected word.
            - Do not return "\(selection)".
            \(rejectedRule)
            - No quotes, no markdown, no labels, no commentary.
            """
        } else {
            let lineCount = selection.trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "\r\n", with: "\n")
                .replacingOccurrences(of: "\r", with: "\n")
                .components(separatedBy: "\n").count
            // The editor always rejects the selection itself; only an earlier rewrite adds the
            // rule (Android `rejectedPassages`): up to four, whitespace collapsed, 96 units each.
            let rejectedPassages = rejectedCandidates
                .filter { $0 != selection && !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                .sorted().suffix(4)
                .map { passage -> String in
                    let collapsed = passage.trimmingCharacters(in: .whitespacesAndNewlines)
                        .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
                    return Self.utf16Prefix(collapsed, 96)
                }
            var rules = [
                "- Output the rewritten passage only.",
                "- Return exactly \(lineCount) \(lineCount == 1 ? "line" : "lines").",
                "- Preserve line breaks if the selection has multiple lines."
            ]
            if !rejectedPassages.isEmpty {
                rules.append("- Do not repeat any of these rejected rewrites: \(rejectedPassages.joined(separator: " | ")).")
            }
            rules.append("- No quotes, no markdown, no labels, no commentary.")
            outputRules = rules.joined(separator: "\n")
        }
        let selectedLineBlock = singleWord
            ? selectedLine.map { "Line containing the selected word:\n\"\"\"\n\($0)\n\"\"\"\n" } ?? ""
            : ""
        return """
        You are RhymeAI's on-device songwriting assistant.

        \(taskLine)
        Current song section: \(currentSection.displayName).
        \(currentSection.promptHint)
        Action: \(action.label).
        Instruction: \(instruction)

        Lyrics context:
        \"""
        \(lyricsContext)
        \"""

        \(selectedLineBlock)
        Selected passage to rewrite:
        \"""
        \(selection)
        \"""

        Rules:
        \(outputRules)
        """
    }

    // MARK: - Test access shims

    /// Exposed for unit tests that verify Gemma rewrite prompt construction.
    func buildGemmaRewritePromptForTest(
        action: RewriteAction,
        lyrics: String,
        selection: String,
        currentSection: SongSection,
        selectionStart: Int?,
        rejectedCandidates: Set<String>,
        useWholeSongContext: Bool = true
    ) -> String {
        buildGemmaRewritePrompt(
            action: action,
            lyrics: lyrics,
            selection: selection,
            currentSection: currentSection,
            selectionStart: selectionStart,
            rejectedCandidates: rejectedCandidates,
            useWholeSongContext: useWholeSongContext
        )
    }

    func ggufRewriteForTest(
        action: RewriteAction,
        lyrics: String,
        selection: String,
        selectionStart: Int?,
        rejectedCandidates: Set<String> = [],
        useWholeSongContext: Bool = true,
        runner: LocalGGUFRunner
    ) async throws -> String {
        try await callGGUFRewrite(
            action: action,
            lyrics: lyrics,
            selection: selection,
            currentSection: .verse,
            selectionStart: selectionStart,
            rejectedCandidates: rejectedCandidates,
            useWholeSongContext: useWholeSongContext,
            runner: runner,
            filePath: "/models/test.gguf"
        )
    }

    func buildLocalSuggestionPromptForTest(
        theme: String,
        lyrics: String,
        stanzaLines: [String]? = nil,
        targetRhymeLine: String?,
        rhymeType: RhymeType,
        rhymeScheme: String = "AABB",
        currentLetter: String,
        currentSection: SongSection,
        sectionOrdinal: Int,
        firstChorusLines: [String]?,
        complexity: RhymeComplexity = .moderate,
        useWholeSongContext: Bool,
        cursorLineIndex: Int? = nil
    ) -> String {
        buildLocalPrompt(
            theme: theme,
            lyrics: lyrics,
            stanzaLines: stanzaLines,
            targetRhymeLine: targetRhymeLine,
            rhymeType: rhymeType,
            rhymeScheme: rhymeScheme,
            currentLetter: currentLetter,
            currentSection: currentSection,
            sectionOrdinal: sectionOrdinal,
            firstChorusLines: firstChorusLines,
            complexity: complexity,
            useWholeSongContext: useWholeSongContext,
            cursorLineIndex: cursorLineIndex
        )
    }

    func buildLocalSuggestionPromptForTest(input: AISuggestionInput) -> String {
        buildLocalPrompt(
            theme: input.theme,
            lyrics: input.lyrics,
            stanzaLines: input.stanzaLines,
            targetRhymeLine: input.targetRhymeLine,
            rhymeType: input.rhymeType,
            rhymeScheme: input.rhymeScheme,
            currentLetter: input.currentLetter,
            currentSection: input.currentSection,
            sectionOrdinal: input.sectionOrdinal,
            firstChorusLines: input.firstChorusLines,
            complexity: input.complexity,
            useWholeSongContext: input.useWholeSongContext,
            cursorLineIndex: input.cursorLineIndex
        )
    }

    /// `retryChunks` feeds the retry pass (an empty response when nil); `retryError` makes that pass
    /// throw after its chunks; `retryCalls` reports whether it ran.
    func validatedLocalSuggestionStreamForTest(
        chunks: [String],
        retryChunks: [String]? = nil,
        retryError: Error? = nil,
        lyrics: String,
        targetRhymeLine: String? = nil,
        rhymeType: RhymeType = .perfect,
        retryAllowed: Bool = true,
        retryCalls: ((Int) -> Void)? = nil
    ) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                var attempts = [chunks, retryChunks ?? []]
                var calls = 0
                do {
                    try await emitLocalLines(
                        tokens: {
                            calls += 1
                            let chunks = attempts.removeFirst()
                            let error = calls > 1 ? retryError : nil
                            return AsyncThrowingStream<String, Error> { continuation in
                                for chunk in chunks { continuation.yield(chunk) }
                                continuation.finish(throwing: error)
                            }
                        },
                        into: continuation,
                        lyrics: lyrics,
                        targetRhymeLine: targetRhymeLine,
                        rhymeType: rhymeType,
                        retryAllowed: { retryAllowed }
                    )
                    retryCalls?(calls)
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    // MARK: - Synonyms

    func getSynonyms(
        provider: AIProvider,
        apiKey: String,
        modelId: String,
        word: String,
        lineContext: String,
        excluding existing: [String] = [],
        limit: Int = 8
    ) async throws -> [String] {
        let target = word.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !target.isEmpty else { return [] }
        guard provider == .local || !apiKey.isEmpty else {
            throw AIServiceError.noApiKey(provider: provider.displayName)
        }
        let localIdentity = Self.synonymLocalIdentity(provider: provider)
        let ggufRoute = localIdentity?.ggufRoute
        let usesGGUF = ggufRoute != nil
        let format = Self.synonymPromptFormat(provider: provider, usesGGUF: usesGGUF)

        return try await SynonymGenerationPipeline.collect(
            target: target,
            limit: limit,
            accepting: existing,
            validation: provider == .local ? .knownWords : .syntaxOnly
        ) { exclusions in
            let prompt = Self.synonymPrompt(
                word: target,
                lineContext: lineContext,
                limit: min(max(limit, SynonymGenerationPipeline.minimumUsefulCount), 10),
                format: format,
                excluding: exclusions
            )
            if provider == .local {
                if let ggufRoute {
                    return try await callGGUF(prompt: prompt, route: ggufRoute, maxTokens: Self.synonymMaxTokens)
                }
                if Self.gemmaChoiceCleared() {
                    throw AIServiceError.localModelUnavailable(reason: Self.noGGUFModelReason)
                }
                if #available(iOS 26.0, macOS 26.0, *) {
                    return try await callLocalRaw(
                        prompt: prompt,
                        instructions: "You are an expert lexicographer. Reply ONLY with the requested JSON object."
                    )
                }
                throw AIServiceError.localModelUnavailable(
                    reason: Self.synonymsRequireIOS26Reason
                )
            }
            return try await callCloudText(
                provider: provider,
                apiKey: apiKey,
                modelId: modelId,
                prompt: prompt,
                kind: .rawJSON
            )
        }
    }

    static func synonymPromptFormat(provider: AIProvider, usesGGUF: Bool) -> SynonymPromptFormat {
        provider == .local && usesGGUF ? .newlineList : .jsonObject
    }

    static func synonymPrompt(
        word: String,
        lineContext: String,
        limit: Int,
        format: SynonymPromptFormat,
        excluding exclusions: [String]
    ) -> String {
        let maxContextLength = format == .newlineList ? 180 : 240
        let trimmedContext = lineContext.trimmingCharacters(in: .whitespacesAndNewlines)
        let contextLine = String(trimmedContext.prefix(maxContextLength))
        let contextBlock = contextLine.isEmpty ? "(no surrounding line)" : contextLine
        let exclusionRule = exclusions.isEmpty
            ? ""
            : "- Do not include any already accepted words: \(exclusions.joined(separator: ", "))."

        switch format {
        case .newlineList:
            let contract = SynonymPromptContract.render(
                target: word,
                context: lineContext,
                limit: limit,
                exclusions: exclusions
            )
            return """
            You are RhymeAI's on-device word helper.

            \(contract)

            Rules:
            - Return only replacement words, one per line.
            - No JSON, bullets, numbering, labels, quotes, or commentary.
            - Follow the structured counts, uniqueness, stop, and exclusion contract.
            - Prefer words with similar tone and syllable count.
            """
        case .jsonObject:
            return """
            You are RhymeAI's word inspector. Given a target word and the lyric line it appears in, return synonyms that could replace the target while preserving meaning, register, and roughly the same syllable count.

            Target word: "\(word)"
            Lyric line: "\(contextBlock)"

            Rules:
            - Provide up to \(limit) unique single-word synonyms.
            - No multi-word phrases.
            - No duplicates. Never include the target word itself.
            \(exclusionRule)
            - Stop early instead of repeating when no more valid words remain.
            - Match the tone of the line (slang stays slang, formal stays formal).

            Respond ONLY with a JSON object of the form {"synonyms": ["..."]}. No code fences, no commentary.
            """
        }
    }

    @available(iOS 26.0, macOS 26.0, *)
    private func callLocalRaw(prompt: String, instructions: String) async throws -> String {
        let model = SystemLanguageModel.default
        guard model.isAvailable else {
            throw AIServiceError.localModelUnavailable(reason: describe(model.availability))
        }
        let session = LanguageModelSession(model: model, instructions: instructions)
        return try await session.respond(to: prompt).content
    }

    // MARK: - Rewrite

    func getRewrite(
        provider: AIProvider,
        apiKey: String,
        modelId: String,
        action: RewriteAction,
        fullLyrics: String,
        selection: String,
        currentSection: SongSection = .unknown,
        selectionStart: Int? = nil,
        rejectedCandidates: Set<String> = [],
        useWholeSongContext: Bool = true
    ) async throws -> String {
        guard !selection.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw AIServiceError.invalidResponse
        }

        if provider == .local {
            if Self.gemmaChoiceCleared() {
                throw AIServiceError.localModelUnavailable(reason: Self.noGGUFModelReason)
            }
            // Gemma engine: route through downloaded GGUF model.
            if Self.shouldUseGemma() {
                return try await callGGUFRewrite(
                    action: action,
                    lyrics: fullLyrics,
                    selection: selection,
                    currentSection: currentSection,
                    selectionStart: selectionStart,
                    rejectedCandidates: rejectedCandidates,
                    useWholeSongContext: useWholeSongContext
                )
            }

            // Apple Intelligence fallback.
            if #available(iOS 26.0, macOS 26.0, *) {
                return try await callLocalRewrite(
                    action: action,
                    lyrics: fullLyrics,
                    selection: selection,
                    currentSection: currentSection,
                    selectionStart: selectionStart,
                    rejectedCandidates: rejectedCandidates,
                    useWholeSongContext: useWholeSongContext
                )
            }
            throw AIServiceError.localModelUnavailable(reason: Self.rewritesRequireIOS26Reason)
        }

        guard !apiKey.isEmpty else {
            throw AIServiceError.noApiKey(provider: provider.displayName)
        }

        let prompt = buildRewritePrompt(
            action: action,
            lyrics: useWholeSongContext ? fullLyrics : selection,
            selection: selection,
            currentSection: currentSection,
            useWholeSongContext: useWholeSongContext,
            currentSectionLabel: useWholeSongContext ? Self.explicitSectionLabelAtOffset(in: fullLyrics, characterOffset: selectionStart) : nil
        )
        let raw = try await callCloudText(
            provider: provider,
            apiKey: apiKey,
            modelId: modelId,
            prompt: prompt,
            kind: .rawJSON
        )

        if let extracted = extractRewriteField(raw)?.trimmingCharacters(in: .whitespacesAndNewlines),
           !extracted.isEmpty {
            return extracted
        }
        throw AIServiceError.decodingError
    }

    func buildRewritePrompt(
        action: RewriteAction,
        lyrics: String,
        selection: String,
        currentSection: SongSection = .unknown,
        useWholeSongContext: Bool = true,
        currentSectionLabel: String? = nil
    ) -> String {
        let sectionLabelHint = useWholeSongContext ? Self.sectionLabelDirective(currentSectionLabel) ?? "" : ""
        let lyricsContext = useWholeSongContext
            ? """
              Full lyrics for context:
              \"""
              \(lyrics)
              \"""

              """
            : ""
        return """
        You are an expert songwriter helping the user rewrite a portion of their song.

        \(lyricsContext)

        The user has selected the following passage. Rewrite ONLY this passage:
        \"""
        \(selection)
        \"""

        Current song section: \(currentSection.displayName).
        \(currentSection.promptHint)
        \(sectionLabelHint)

        Action: \(action.label)
        Instruction: \(action.instruction)

        Rules:
        - Output the rewritten passage only.
        - Preserve line breaks where present.
        - Do not include the surrounding lyrics, commentary, labels, or markdown.

        Respond ONLY with a JSON object of the form {"rewrite": "..."}. No code fences.
        """
    }

    private func buildLocalRewritePrompt(
        action: RewriteAction,
        lyrics: String,
        selection: String,
        currentSection: SongSection = .unknown,
        selectionStart: Int? = nil,
        rejectedCandidates: Set<String> = [],
        useWholeSongContext: Bool = true
    ) -> String {
        let sectionLabelHint = useWholeSongContext ? Self.sectionLabelDirective(
            Self.explicitSectionLabelAtOffset(in: lyrics, characterOffset: selectionStart)
        ) ?? "" : ""
        let singleWord = isSingleWordSelection(selection)
        let selectedLine = selectionStart.flatMap { lyricLine(at: $0, in: lyrics) }
        let lyricsContext = useWholeSongContext ? lyrics : (selectedLine ?? selection)
        let rejectedKeys = rewriteRejectKeys(selection: selection, rejectedCandidates: rejectedCandidates)
        let rejectedRule = singleWord && !rejectedKeys.isEmpty
            ? "Do not return any of these rejected words: \(rejectedKeys.sorted().joined(separator: ", "))."
            : ""
        let taskLine = singleWord
            ? "Replace the selected word with a different word that fits the song."
            : "Rewrite the selected passage from this song."
        let outputRules = singleWord
            ? """
            Return exactly one replacement word.
            The replacement must be different from the selected word.
            Do not return "\(selection)".
            \(rejectedRule)
            No quotes, no labels, no commentary.
            """
            : """
            Reply with the rewritten passage only.
            Preserve line breaks if the selection has multiple lines.
            No quotes, no labels, no commentary.
            """
        return """
        \(taskLine)
        Current song section: \(currentSection.displayName).
        \(currentSection.promptHint)
        \(sectionLabelHint)
        Action: \(action.label).
        Instruction: \(Self.localRewriteInstruction(for: action))

        Lyrics so far:
        \(lyricsContext)

        \(selectedLine.map { "Line containing the selected word:\n\($0)\n" } ?? "")
        Selected passage:
        \(selection)

        Rules:
        \(outputRules)
        """
    }

    /// Apple's on-device guardrails reject the cloud punch-up wording
    /// ("visceral", "aggressive", "hit harder") as unsafe content, so the
    /// local prompt uses a softer instruction with the same creative intent.
    /// Cloud providers keep RewriteAction.instruction unchanged.
    private static func localRewriteInstruction(for action: RewriteAction) -> String {
        switch action {
        case .punchUp:
            return "Rewrite this passage with sharper, bolder, more vivid imagery. Preserve meaning and rhyme positions. Avoid clichés. Make every line land with more impact."
        case .rephrase, .harderRhyme:
            return action.instruction
        }
    }

    private static func geminiURL(modelId: String, method: String, query: String? = nil) throws -> URL {
        let base = geminiBaseURLString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        var urlString = "\(base)/models/\(modelId):\(method)"
        if let query, !query.isEmpty {
            urlString += "?\(query)"
        }
        guard let url = URL(string: urlString) else { throw AIServiceError.invalidResponse }
        return url
    }

    private static var geminiBaseURLString: String {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--ui-test-in-memory-store"),
           let override = ProcessInfo.processInfo.environment["RHYMEAI_GEMINI_BASE_URL"],
           !override.isEmpty {
            return override
        }
        #endif
        return "https://generativelanguage.googleapis.com/v1beta"
    }

    @available(iOS 26.0, macOS 26.0, *)
    private func callLocalRewrite(
        action: RewriteAction,
        lyrics: String,
        selection: String,
        currentSection: SongSection,
        selectionStart: Int?,
        rejectedCandidates: Set<String>,
        useWholeSongContext: Bool
    ) async throws -> String {
        let model = SystemLanguageModel.default
        guard model.isAvailable else {
            throw AIServiceError.localModelUnavailable(reason: describe(model.availability))
        }
        let session = LanguageModelSession(
            model: model,
            instructions: "You are an expert songwriter. Rewrite passages only. Output the rewrite only — no quotes, no commentary."
        )

        if !isSingleWordSelection(selection) {
            let prompt = buildLocalRewritePrompt(
                action: action,
                lyrics: lyrics,
                selection: selection,
                currentSection: currentSection,
                selectionStart: selectionStart,
                rejectedCandidates: rejectedCandidates,
                useWholeSongContext: useWholeSongContext
            )
            let content: String
            do {
                content = try await session.respond(to: prompt).content
            } catch {
                throw Self.mapLocalGenerationError(error)
            }
            try Task.checkCancellation()
            return try validatedLocalPassage(content, selection: selection)
        }

        let context = singleWordRewriteContext(lyrics: lyrics, selection: selection, selectionStart: selectionStart)
        var rejectedKeys = rewriteRejectKeys(selection: selection, rejectedCandidates: rejectedCandidates)
        var generationError: Error?
        for _ in 0..<Self.localRewriteAttempts {
            let prompt = buildLocalRewritePrompt(
                action: action,
                lyrics: lyrics,
                selection: selection,
                currentSection: currentSection,
                selectionStart: selectionStart,
                rejectedCandidates: rejectedKeys,
                useWholeSongContext: useWholeSongContext
            )
            let content: String
            do {
                content = try await session.respond(to: prompt).content
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                generationError = error
                continue
            }
            try Task.checkCancellation()
            let parsed = (try? validatedLocalWord(content)) ?? ""
            let accepted = acceptLocalSingleWordRewrite(
                candidate: parsed,
                selection: selection,
                action: action,
                context: context,
                rejectedCandidates: rejectedKeys
            )
            if !accepted.isEmpty {
                return accepted
            }
            let parsedKey = normalizeSuggestionKey(parsed)
            if !parsedKey.isEmpty {
                rejectedKeys.insert(parsedKey)
            }
        }

        try Task.checkCancellation()
        if let generationError {
            throw Self.mapLocalGenerationError(generationError)
        }
        if action == .harderRhyme {
            throw AIServiceError.noSafeSingleWordRhyme
        }
        throw AIServiceError.decodingError
    }

    /// Surfaces on-device generation failures as recognized errors instead of
    /// raw FoundationModels failures: guardrail refusals become the safety
    /// error, and any other framework failure (for example a simulator or
    /// device that reports the model available but cannot run it) becomes an
    /// actionable message.
    static func mapLocalGenerationError(
        _ error: Error,
        gemmaDownloadAvailable: Bool = GGUFModelService.isEngineAvailable
    ) -> Error {
        if error is CancellationError || error is AIServiceError { return error }
        if #available(iOS 26.0, macOS 26.0, *),
           let generationError = error as? LanguageModelSession.GenerationError,
           case .guardrailViolation = generationError {
            return AIServiceError.blockedResponse
        }
        // Every FoundationModels error type bridges to an NSError domain
        // prefixed with the module name, across OS releases.
        if (error as NSError).domain.hasPrefix("FoundationModels.") {
            return localError(
                forFoundationModelsCase: foundationModelsCaseName(error),
                gemmaDownloadAvailable: gemmaDownloadAvailable
            )
        }
        return error
    }

    /// Newer OS releases add FoundationModels error types that older SDKs do
    /// not declare, so cases are identified by name instead of by type.
    static func foundationModelsCaseName(_ error: Error) -> String {
        Mirror(reflecting: error).children.first?.label ?? String(describing: error)
    }

    static func localError(
        forFoundationModelsCase caseName: String,
        gemmaDownloadAvailable: Bool
    ) -> AIServiceError {
        switch caseName {
        case "guardrailViolation":
            return .blockedResponse
        case "rateLimited", "concurrentRequests":
            // Transient: retrying is the right recovery, not changing providers.
            return .localModelBusy
        default:
            return .localGenerationFailed(gemmaDownloadAvailable: gemmaDownloadAvailable)
        }
    }

    func acceptLocalSingleWordRewrite(candidate: String, selection: String, action: RewriteAction) -> String {
        acceptLocalSingleWordRewrite(
            candidate: candidate,
            selection: selection,
            action: action,
            context: nil,
            rejectedCandidates: []
        )
    }

    func acceptLocalSingleWordRewrite(
        candidate: String,
        selection: String,
        action: RewriteAction,
        context: SingleWordRewriteContext?,
        rejectedCandidates: Set<String>
    ) -> String {
        let word = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isSingleWordSelection(word) else { return "" }
        let originalKey = normalizeSuggestionKey(selection)
        let candidateKey = normalizeSuggestionKey(word)
        guard !candidateKey.isEmpty,
              candidateKey != originalKey,
              !rewriteRejectKeys(selection: selection, rejectedCandidates: rejectedCandidates).contains(candidateKey) else {
            return ""
        }

        if action == .harderRhyme {
            let originalSyllables = max(ProsodyAnalyzer.countWord(selection), 1)
            let candidateSyllables = max(ProsodyAnalyzer.countWord(word), 1)
            guard candidateSyllables <= originalSyllables + 1 else { return "" }
            guard harderRhymeFitsContext(selection: selection, candidate: word, context: context) else { return "" }
        }

        return word
    }

    func fallbackLocalSingleWordRewrite(
        selection: String,
        action: RewriteAction,
        context: SingleWordRewriteContext? = nil,
        rejectedCandidates: Set<String> = []
    ) -> String {
        let originalKey = normalizeSuggestionKey(selection)
        guard !originalKey.isEmpty else { return "" }
        let candidates: [String]
        switch action {
        case .rephrase:
            candidates = Self.fallbackRephraseWords[originalKey] ?? []
        case .harderRhyme:
            candidates = Self.fallbackHarderRhymeWords[originalKey] ?? []
        case .punchUp:
            candidates = Self.fallbackPunchUpWords[originalKey] ?? []
        }
        return candidates.first { candidate in
            !acceptLocalSingleWordRewrite(
                candidate: candidate,
                selection: selection,
                action: action,
                context: context,
                rejectedCandidates: rejectedCandidates
            ).isEmpty
        } ?? ""
    }

    func singleWordRewriteContext(
        lyrics: String,
        selection: String,
        selectionStart: Int?
    ) -> SingleWordRewriteContext? {
        guard let selectionStart,
              selectionStart >= 0,
              selectionStart <= lyrics.count,
              let startIndex = lyrics.index(lyrics.startIndex, offsetBy: selectionStart, limitedBy: lyrics.endIndex) else {
            return nil
        }
        // Scalars, not Characters: "\r\n" is one Character that equals neither "\n" nor "\r".
        let scalars = lyrics.unicodeScalars
        let isBreak: (Unicode.Scalar) -> Bool = { $0 == "\n" || $0 == "\r" }
        let lineStart = scalars[..<startIndex].lastIndex(where: isBreak).map { scalars.index(after: $0) } ?? scalars.startIndex
        let lineEnd = scalars[startIndex...].firstIndex(where: isBreak) ?? scalars.endIndex
        let line = String(scalars[lineStart..<lineEnd])
        // UTF-16, the unit of the NSRegularExpression ranges below.
        let relativeStart = lyrics.utf16.distance(from: lineStart, to: startIndex)
        let relativeEnd = relativeStart + selection.utf16.count
        let regex = try? NSRegularExpression(pattern: #"[\p{L}\p{N}'-]+"#)
        let nsLine = line as NSString
        let matches = regex?.matches(in: line, range: NSRange(location: 0, length: nsLine.length)) ?? []
        guard let selectedIndex = matches.firstIndex(where: { match in
            relativeStart <= match.range.upperBound && relativeEnd >= match.range.location
        }) else {
            return nil
        }
        let selectedRange = matches[selectedIndex].range
        let trailing = nsLine.substring(from: selectedRange.upperBound)
        return SingleWordRewriteContext(
            line: line,
            previousWord: selectedIndex > 0 ? nsLine.substring(with: matches[selectedIndex - 1].range) : nil,
            nextWord: selectedIndex + 1 < matches.count ? nsLine.substring(with: matches[selectedIndex + 1].range) : nil,
            isLineEnding: !trailing.contains(where: \.isLetter) && !trailing.contains(where: \.isNumber)
        )
    }

    private func harderRhymeFitsContext(
        selection: String,
        candidate: String,
        context: SingleWordRewriteContext?
    ) -> Bool {
        guard let context else { return true }
        let originalKey = normalizeSuggestionKey(selection)
        let candidateKey = normalizeSuggestionKey(candidate)
        let previousKey = context.previousWord.map(normalizeSuggestionKey) ?? ""
        let nextKey = context.nextWord.map(normalizeSuggestionKey) ?? ""

        guard context.isLineEnding else { return false }
        if originalKey == "make", nextKey == "believe" { return false }
        if previousKey == "phone", ["walls", "falls", "halls"].contains(candidateKey) { return false }
        return harderRhymeSoundsClose(selection: selection, candidate: candidate)
    }

    private func harderRhymeSoundsClose(selection: String, candidate: String) -> Bool {
        let originalKey = normalizeSuggestionKey(selection)
        let candidateKey = normalizeSuggestionKey(candidate)
        let fallbackKeys = Set((Self.fallbackHarderRhymeWords[originalKey] ?? []).map(normalizeSuggestionKey))
        if fallbackKeys.contains(candidateKey) { return true }

        let originalRhymeKeys = Set(ProsodyAnalyzer.rhymeKeys(for: selection, maxDepth: 2))
        let candidateRhymeKeys = Set(ProsodyAnalyzer.rhymeKeys(for: candidate, maxDepth: 2))
        if !originalRhymeKeys.isEmpty, !candidateRhymeKeys.isEmpty {
            return !originalRhymeKeys.intersection(candidateRhymeKeys).isEmpty
        }

        let originalTail = spellingRhymeTail(originalKey)
        let candidateTail = spellingRhymeTail(candidateKey)
        return !originalTail.isEmpty && originalTail == candidateTail
    }

    private func spellingRhymeTail(_ word: String) -> String {
        var normalized = word
        [
            ("ee", "i"),
            ("ea", "i"),
            ("ie", "i"),
            ("igh", "i"),
            ("ai", "a"),
            ("ay", "a")
        ].forEach { from, to in
            normalized = normalized.replacingOccurrences(of: from, with: to)
        }
        return String(normalized.suffix(3))
    }

    private func lyricLine(at selectionStart: Int, in lyrics: String) -> String? {
        guard selectionStart >= 0,
              selectionStart <= lyrics.count,
              let startIndex = lyrics.index(lyrics.startIndex, offsetBy: selectionStart, limitedBy: lyrics.endIndex) else {
            return nil
        }
        let lineStart = lyrics[..<startIndex].lastIndex(of: "\n").map { lyrics.index(after: $0) } ?? lyrics.startIndex
        let lineEnd = lyrics[startIndex...].firstIndex(of: "\n") ?? lyrics.endIndex
        let line = String(lyrics[lineStart..<lineEnd]).trimmingCharacters(in: .whitespacesAndNewlines)
        return line.isEmpty ? nil : line
    }

    private func rewriteRejectKeys(selection: String, rejectedCandidates: Set<String>) -> Set<String> {
        Set(rejectedCandidates.union([selection]).map(normalizeSuggestionKey).filter { !$0.isEmpty })
    }

    private func isKnownLexicalWord(_ word: String) -> Bool {
        LexicalWordValidator.isKnownSpelling(word)
    }

    func cleanLocalRewrite(_ response: String, selection: String? = nil) -> String {
        let stripped = stripLocalModelArtifacts(response)
        let extracted = extractRewriteField(stripped).map(stripLocalModelArtifacts) ?? stripped
        var cleaned = extracted
            .trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if selection.map(isSingleWordSelection) == true {
            cleaned = cleanSingleWordRewrite(cleaned, selection: selection ?? "")
        } else {
            cleaned = cleanRewritePassage(cleaned)
        }
        if let selection, normalizeSuggestionKey(cleaned) == normalizeSuggestionKey(selection) {
            return ""
        }
        return cleaned
    }

    private func extractRewriteField(_ text: String) -> String? {
        var cleaned = stripLocalModelArtifacts(text)
        if cleaned.hasPrefix("```json") { cleaned = String(cleaned.dropFirst(7)) }
        if cleaned.hasPrefix("```") { cleaned = String(cleaned.dropFirst(3)) }
        if cleaned.hasSuffix("```") { cleaned = String(cleaned.dropLast(3)) }
        cleaned = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let data = cleaned.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let value = obj["rewrite"] as? String else {
            return nil
        }
        return value
    }

    private func cleanRewritePassage(_ response: String) -> String {
        let cleaned = stripLocalModelArtifacts(response)
            .components(separatedBy: .newlines)
            .compactMap { cleanLocalOutputLine($0, maxLength: 240) }
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !containsLocalControlMarker(cleaned) else { return "" }
        return cleaned
    }

    private func cleanSingleWordRewrite(_ response: String, selection: String) -> String {
        let originalKey = normalizeSuggestionKey(selection)
        let labelTokens: Set<String> = [
            "a", "an", "as", "be", "i", "instead", "is", "model", "original",
            "replace", "replacement", "rewrite", "selected", "suggest", "the",
            "try", "turn", "use", "user", "with", "word", "would"
        ]
        let normalized = stripLocalModelArtifacts(response)
            .replacingOccurrences(of: "=>", with: "->")
            .replacingOccurrences(of: ":", with: " ")

        for line in normalized.components(separatedBy: .newlines) {
            let pieces = line
                .components(separatedBy: CharacterSet(charactersIn: ",/|"))
                .flatMap { $0.components(separatedBy: "->") }
            for piece in pieces {
                let tokens = piece.split(whereSeparator: \.isWhitespace).map(String.init)
                let candidates = tokens.isEmpty ? [piece] : tokens
                for candidate in candidates {
                    let word = candidate
                        .trimmingCharacters(in: CharacterSet(charactersIn: " \t\"'`.!?;:-*•"))
                    let key = normalizeSuggestionKey(word)
                    if !key.isEmpty,
                       key != originalKey,
                       word.count <= 32,
                       !labelTokens.contains(key) {
                        return word
                    }
                }
            }
        }
        return ""
    }

    private func isSingleWordSelection(_ selection: String) -> Bool {
        selection.trimmingCharacters(in: .whitespacesAndNewlines)
            .range(of: #"^[\p{L}\p{N}'-]+$"#, options: .regularExpression) != nil
    }

    private func cleanLocalOutputLine(_ line: String, maxLength: Int) -> String? {
        var cleaned = stripLocalModelArtifacts(line)
        let markerPrefix = #"^(?:_?response>|_?model_response>|assistant_response>|model_response>|assistant:|model:|user:|<?/?(?:start|end)_?(?:of_?)?turn>?\w*)\s*"#
        if let range = cleaned.range(of: markerPrefix, options: [.regularExpression, .caseInsensitive]) {
            cleaned = String(cleaned[range.upperBound...])
        }
        if let range = cleaned.range(of: #"^(?:[-*+]\s+|\d+[.)\-:]\s*)"#, options: .regularExpression) {
            cleaned = String(cleaned[range.upperBound...])
        }
        cleaned = cleaned
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
            .trimmingCharacters(in: .whitespacesAndNewlines)

        // gemma-4 spells turn markers as plain text; a sampling derailment can
        // glue a mutated or truncated marker (e.g. "<end_turn>", "<end_") to the
        // end of a good line — strip it instead of rejecting the lyric.
        cleaned = cleaned.replacingOccurrences(
            of: #"(?i)(?:\s*<?/?(?:start|end)_?(?:of_?)?turn>?)+\s*$|\s*<[a-z_/]{0,16}$"#,
            with: "",
            options: .regularExpression
        ).trimmingCharacters(in: .whitespacesAndNewlines)

        guard !cleaned.isEmpty else { return nil }
        let markerOnly = #"^(?:_?response>|_?model_response>|assistant_response>|model_response>|<?/?(?:start|end)_?(?:of_?)?turn>?\w*|<[^>]+>|user|model|assistant)\s*$"#
        guard cleaned.range(of: markerOnly, options: [.regularExpression, .caseInsensitive]) == nil else { return nil }
        guard cleaned.range(of: Self.promptEchoPattern, options: [.regularExpression, .caseInsensitive]) == nil else { return nil }
        guard !containsLocalControlMarker(cleaned), cleaned.count <= maxLength else { return nil }
        return cleaned
    }

    private func stripLocalModelArtifacts(_ text: String) -> String {
        var cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let modelPayloadPrefix = #"(?is).*(?:<start_?(?:of_?)?turn>\s*model|start_?(?:of_?)?turn>\s*model|_?model_response>|assistant_response>|model_response>)\s*"#
        if let range = cleaned.range(of: modelPayloadPrefix, options: .regularExpression) {
            cleaned = String(cleaned[range.upperBound...])
        }
        if let range = cleaned.range(of: #"<end_?(?:of_?)?turn>|end_?(?:of_?)?turn>"#, options: [.regularExpression, .caseInsensitive]) {
            cleaned = String(cleaned[..<range.lowerBound])
        }
        cleaned = cleaned.replacingOccurrences(
            of: #"(?i)<?/?(?:start|end)_?(?:of_?)?turn>?\w*|_?response>|_?model_response>|assistant_response>|model_response>"#,
            with: "",
            options: .regularExpression
        )
        let filtered = cleaned
            .components(separatedBy: .newlines)
            .filter { line in
                let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
                return !trimmed.isEmpty &&
                    trimmed != "```" &&
                    trimmed.range(of: #"^```json$"#, options: [.regularExpression, .caseInsensitive]) == nil
            }
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        var unfenced = filtered
        if unfenced.hasPrefix("```json") { unfenced = String(unfenced.dropFirst(7)) }
        if unfenced.hasPrefix("```") { unfenced = String(unfenced.dropFirst(3)) }
        if unfenced.hasSuffix("```") { unfenced = String(unfenced.dropLast(3)) }
        return unfenced.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func containsLocalControlMarker(_ text: String) -> Bool {
        text.range(
            of: #"(?i)<\|turn>|<turn\|>|<?/?(?:start|end)_?(?:of_?)?turn>?\w*|_?response>|_?model_response>|assistant_response>|model_response>"#,
            options: .regularExpression
        ) != nil
    }

    func validatedLocalWord(_ raw: String) throws -> String {
        let word = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !SynonymSanitizer.containsMarkupOrControl(word),
              LexicalWordValidator.isKnownSpelling(word) else { throw AIServiceError.decodingError }
        return word
    }

    func validatedLocalPassage(_ raw: String, selection: String) throws -> String {
        guard !SynonymSanitizer.containsMarkupOrControl(raw) else { throw AIServiceError.decodingError }
        let passage = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let lines = passage.components(separatedBy: "\n")
        let normalizedSelection = selection.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let expected = normalizedSelection.components(separatedBy: "\n").count
        guard lines.count == expected else {
            throw AIServiceError.incompleteResponse(expected: expected, actual: lines.count)
        }
        guard !passage.isEmpty, normalizeSuggestionKey(passage) != normalizeSuggestionKey(selection),
              lines.allSatisfy({ $0.isEmpty || validatedLocalLyricLine($0, maxLength: 240) != nil }),
              !lines.contains(where: { $0.hasPrefix("[") }) else { throw AIServiceError.decodingError }
        return passage
    }


    // MARK: - HTTP

    private func httpPost(url: URL, headers: [String: String], body: Data) async throws -> Data {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = body
        request.timeoutInterval = 60
        for (key, value) in headers {
            request.setValue(value, forHTTPHeaderField: key)
        }
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch let error as URLError where error.code == .timedOut {
            throw AIServiceError.requestTimedOut
        } catch is URLError {
            throw AIServiceError.networkUnavailable
        }
        guard let httpResponse = response as? HTTPURLResponse else {
            throw AIServiceError.invalidResponse
        }
        guard (200...299).contains(httpResponse.statusCode) else {
            throw AIServiceError.apiError(
                statusCode: httpResponse.statusCode,
                message: AIService.userFacingStatusMessage(for: httpResponse.statusCode)
            )
        }
        return data
    }

    static func userFacingStatusMessage(for statusCode: Int) -> String {
        switch statusCode {
        case 401, 403:
            return "Provider rejected the request — check your API key in Settings."
        case 404:
            return "Provider could not find the requested model — pick another in Settings."
        case 429:
            return "Provider rate limit reached — wait a moment and retry."
        case 500...599:
            return "Provider service error — try again shortly."
        default:
            return "Provider request failed (status \(statusCode))."
        }
    }

    static func geminiText(from json: [String: Any]) throws -> String {
        if let promptFeedback = json["promptFeedback"] as? [String: Any],
           promptFeedback["blockReason"] != nil {
            throw AIServiceError.blockedResponse
        }

        guard let candidates = json["candidates"] as? [[String: Any]],
              let candidate = candidates.first else {
            throw AIServiceError.decodingError
        }

        if let finishReason = candidate["finishReason"] as? String,
           ["SAFETY", "RECITATION", "PROHIBITED_CONTENT", "SPII", "OTHER"].contains(finishReason) {
            throw AIServiceError.blockedResponse
        }

        guard let content = candidate["content"] as? [String: Any],
              let parts = content["parts"] as? [[String: Any]],
              let text = parts.first?["text"] as? String else {
            throw AIServiceError.decodingError
        }
        return text
    }

    func buildLocalSuggestionPromptForTest(
        theme: String,
        lyrics: String,
        targetRhymeLine: String?,
        rhymeType: RhymeType,
        currentLetter: String,
        currentSection: SongSection,
        sectionOrdinal: Int,
        firstChorusLines: [String]?,
        useWholeSongContext: Bool
    ) -> String {
        buildLocalPrompt(
            theme: theme,
            lyrics: lyrics,
            stanzaLines: nil,
            targetRhymeLine: targetRhymeLine,
            rhymeType: rhymeType,
            rhymeScheme: "AABB",
            currentLetter: currentLetter,
            currentSection: currentSection,
            sectionOrdinal: sectionOrdinal,
            firstChorusLines: firstChorusLines,
            complexity: .simple,
            useWholeSongContext: useWholeSongContext
        )
    }

    func buildLocalRewritePromptForTest(
        action: RewriteAction,
        lyrics: String,
        selection: String,
        currentSection: SongSection,
        selectionStart: Int?,
        rejectedCandidates: Set<String>,
        useWholeSongContext: Bool
    ) -> String {
        buildLocalRewritePrompt(
            action: action,
            lyrics: lyrics,
            selection: selection,
            currentSection: currentSection,
            selectionStart: selectionStart,
            rejectedCandidates: rejectedCandidates,
            useWholeSongContext: useWholeSongContext
        )
    }

}
