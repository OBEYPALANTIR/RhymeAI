import Foundation
import Testing
@testable import Writers_Block

@MainActor
struct LocalGenerationBoundaryTests {
    @Test func productionRequestUsesEarlierCursorStanza() {
        let viewModel = EditorViewModel(defaults: UserDefaults(suiteName: UUID().uuidString)!)
        viewModel.saveUseWholeSongContext(false)
        viewModel.rhymeScheme = .abab
        viewModel.rhymeComplexity = .complex
        viewModel.lyrics = "[Verse 1]\nfirst glow\nsecond sky\nthird show\n\n[Chorus]\nlate refrain"
        viewModel.cursorPosition = ("[Verse 1]\nfirst glow\nsecond sky\nthird show" as NSString).length

        let input = viewModel.suggestionInputForTest()
        let prompt = AIService().buildLocalSuggestionPromptForTest(input: input)

        #expect(input.stanzaLines == ["[Verse 1]", "first glow", "second sky", "third show"])
        // The suggestion becomes line 4 of the verse: "B", rhyming with line 2.
        #expect(input.targetRhymeLine == "second sky")
        #expect(input.currentLetter == "B")
        #expect(input.rhymeScheme == "ABAB")
        #expect(input.complexity == .complex)
        #expect(prompt.contains("first glow\nsecond sky\nthird show"))
        #expect(!prompt.contains("late refrain"))
    }

    @Test func productionRequestKeepsEmptyEarlierStanzaEmpty() {
        let viewModel = EditorViewModel(defaults: UserDefaults(suiteName: UUID().uuidString)!)
        viewModel.saveUseWholeSongContext(false)
        viewModel.lyrics = "[Verse 1]\n\n[Chorus]\nlate refrain"
        viewModel.cursorPosition = ("[Verse 1]\n" as NSString).length

        let input = viewModel.suggestionInputForTest()
        let prompt = AIService().buildLocalSuggestionPromptForTest(input: input)

        #expect(!input.stanzaLines.contains("late refrain"))
        #expect(!prompt.contains("late refrain"))
    }

    @Test func productionRequestPreservesNewSoundControls() {
        let viewModel = EditorViewModel(defaults: UserDefaults(suiteName: UUID().uuidString)!)
        viewModel.rhymeScheme = .abab
        viewModel.rhymeComplexity = .simple
        // The suggestion becomes line 2 of the verse, which opens the "B" sound.
        viewModel.lyrics = "[Verse 1]\nfirst glow"
        viewModel.cursorPosition = (viewModel.lyrics as NSString).length

        let input = viewModel.suggestionInputForTest()
        let prompt = AIService().buildLocalSuggestionPromptForTest(input: input)

        #expect(input.targetRhymeLine == nil)
        #expect(input.currentLetter == "B")
        #expect(prompt.contains("Rhyme scheme: \"ABAB\"; next line is \"B\"."))
        #expect(prompt.contains("Start a new rhyme sound for letter \"B\"."))
        #expect(prompt.contains("Complexity: Simple."))
    }

    @Test func localStreamEmitsOnlySixDistinctCompleteLines() async throws {
        let chunks = [
            "Neon settles softly on the avenue\nStreetlights hold the secrets that we knew\n",
            "Midnight turns the windows into blue\nFootsteps stitch the silence running through\n",
            "Distant trains keep pulling memory through\nMorning waits beyond the final view"
        ]
        var lines: [String] = []

        for try await line in AIService().validatedLocalSuggestionStreamForTest(
            chunks: chunks,
            lyrics: "An existing lyric"
        ) {
            lines.append(line)
        }

        #expect(lines.count == 6)
        #expect(Set(lines).count == 6)
    }

    @Test func localStreamShowsThreeSurvivorsAfterFilteringAndAnEmptyRetry() async throws {
        let chunks = [
            "An existing lyric\nFresh line one\nFresh line one\nFresh line two\nFresh line three\n"
        ]
        var lines: [String] = []
        var calls = 0

        for try await line in AIService().validatedLocalSuggestionStreamForTest(
            chunks: chunks,
            lyrics: "An existing lyric",
            retryCalls: { calls = $0 }
        ) {
            lines.append(line)
        }

        #expect(lines == ["Fresh line one", "Fresh line two", "Fresh line three"])
        #expect(calls == 2)
    }

    // Resilient local rule (PARITY.md): < 6 survivors retries once and merges; 3-5 are shown;
    // < 3 after the retry is the existing error. Mirrors Android `LocalSuggestionRetryTest`.
    private static let target = "I wait beneath the rain"
    private static let rhymes = [
        "The ropes drip water on the train",
        "A gull cries out above the chain",
        "The boats lean out beyond the pane",
        "Your footsteps leave a fading stain",
        "The tide climbs slowly up the drain",
        "The windows face a narrow lane"
    ]
    private static let misses = [
        "The harbor sleeps beneath the stars",
        "Lanterns flicker on the pier",
        "A seagull circles overhead",
        "The fog rolls in across the bay"
    ]

    private func streamed(_ first: [String], retry: [String]? = nil, retryError: Error? = nil) async throws -> (lines: [String], calls: Int) {
        var lines: [String] = []
        var calls = 0
        for try await line in AIService().validatedLocalSuggestionStreamForTest(
            chunks: [first.joined(separator: "\n") + "\n"],
            retryChunks: retry.map { [$0.joined(separator: "\n") + "\n"] },
            retryError: retryError,
            lyrics: "Existing lyric",
            targetRhymeLine: Self.target,
            retryCalls: { calls = $0 }
        ) {
            lines.append(line)
        }
        return (lines, calls)
    }

    @Test func localSixSurvivorsDoNotRetry() async throws {
        let run = try await streamed(Self.rhymes)
        #expect(run.lines == Self.rhymes)
        #expect(run.calls == 1)
    }

    @Test func localFourSurvivorsRetryAndMergeToSixKeepingFirstAttemptFirst() async throws {
        let first = Array(Self.rhymes.prefix(4)) + Self.misses.prefix(2)
        // Retry repeats two first-attempt lines (deduped) and brings two new rhymes.
        let retry = Array(Self.rhymes.prefix(2)) + Self.misses.prefix(2) + Self.rhymes[4...]
        let run = try await streamed(first, retry: retry)
        #expect(run.lines == Self.rhymes)
        #expect(run.calls == 2)
    }

    @Test func localFourSurvivorsWithEmptyRetryAreShown() async throws {
        let first = Array(Self.rhymes.prefix(4)) + Self.misses.prefix(2)
        let run = try await streamed(first, retry: first)
        #expect(run.lines == Array(Self.rhymes.prefix(4)))
        #expect(run.calls == 2)
    }

    @Test func localFourSurvivorsWithFailedRetryAreShown() async throws {
        let first = Array(Self.rhymes.prefix(4)) + Self.misses.prefix(2)
        let run = try await streamed(first, retryError: URLError(.timedOut))
        #expect(run.lines == Array(Self.rhymes.prefix(4)))
        #expect(run.calls == 2)
    }

    @Test func localTwoSurvivorsWithFailedRetrySurfaceTheRetryError() async {
        let two = Array(Self.rhymes.prefix(2)) + Self.misses
        do {
            _ = try await streamed(two, retryError: URLError(.timedOut))
            Issue.record("Expected the retry's error")
        } catch let error as URLError {
            #expect(error.code == .timedOut)
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }

    private static let overproducedMisses = [
        "Quiet lanterns drift across the bay",
        "Old ropes curl beside the door",
        "The sailors laugh into the night",
        "A bell rings out along the shore",
        "Gray clouds roll over every roof",
        "The nets hang heavy on the pier",
        "My coat still smells of salt and smoke",
        "The lighthouse blinks its steady eye",
        "We count the boats along the dock",
        "The gulls fight over scraps of bread"
    ]

    @Test func localRetryGetsItsOwnRawLineBudget() async throws {
        // The first pass spends the whole 12-line budget on two rhymes and ten misses.
        let first = Array(Self.rhymes.prefix(2)) + Self.overproducedMisses
        let run = try await streamed(first, retry: Array(Self.rhymes[2...]))
        #expect(run.lines == Self.rhymes)
        #expect(run.calls == 2)
    }

    @Test func localTwoSurvivorsAfterRetryStillFail() async {
        let two = Array(Self.rhymes.prefix(2)) + Self.misses
        do {
            _ = try await streamed(two, retry: two)
            Issue.record("Expected incomplete-response error")
        } catch AIServiceError.incompleteResponse(let expected, let actual) {
            #expect(expected == 6)
            #expect(actual == 2)
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
        do {
            _ = try await streamed(Self.misses, retry: Self.misses)
            Issue.record("Expected no-matching-rhymes error")
        } catch AIServiceError.noMatchingRhymes {
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }

    @Test func localStreamRejectsMarkersBeforeCleanup() async {
        for fragment in ["<|turn>model", "<end_", "<script"] {
            do {
                for try await _ in AIService().validatedLocalSuggestionStreamForTest(
                    chunks: ["Clean first line\n\(fragment)\nAnother line\n"],
                    lyrics: ""
                ) {}
                Issue.record("Expected marker rejection for \(fragment)")
            } catch AIServiceError.decodingError {
            } catch {
                Issue.record("Unexpected error: \(error)")
            }
        }
    }

    @Test func localStreamRejectsExplanationsAndOverlongWordCounts() async {
        let invalid = [
            "Sure, here are your lyrics",
            "Complexity: Simple. Keep the language clear",
            "one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen",
            "[Verse 2]",
            "assistant: A borrowed line",
            "# Verse 2",
            "Moon **shines** above",
            "Moon _shines_ above"
        ]
        for candidate in invalid {
            var displayed: [String] = []
            do {
                for try await line in AIService().validatedLocalSuggestionStreamForTest(
                    chunks: [candidate + "\n"], lyrics: ""
                ) { displayed.append(line) }
                Issue.record("Expected invalid local output to fail")
            } catch {}
            #expect(displayed.isEmpty, "Invalid line reached display: \(candidate)")
        }
    }

    @Test func localSynonymsRejectTruncatedMarkersBeforeCleanup() {
        for fragment in ["<|turn>model", "<end_", "<script"] {
            let accepted = SynonymSanitizer.extract(
                "shine\n\(fragment)",
                excluding: "glow",
                limit: 3,
                validation: .knownWords
            )
            #expect(accepted.isEmpty)
        }
    }

    @Test func lexicalGateRejectsLossyPronunciationSpellings() {
        #expect(!LexicalWordValidator.isKnownSpelling("g-l-e-a-m"))
        #expect(!LexicalWordValidator.isKnownSpelling("a-skew"))
        #expect(LexicalWordValidator.isKnownSpelling("gleam"))
        #expect(LexicalWordValidator.isKnownSpelling("askew"))

        let accepted = SynonymSanitizer.extract(
            "g-l-e-a-m\na-skew\nshine",
            excluding: "glow",
            additionallyExcluding: ["gleam"],
            limit: 3,
            validation: .knownWords
        )
        #expect(accepted == ["shine"])
    }

    @Test func localStreamCapsExcessCountAndRejectsSplitMarkers() async throws {
        var lines: [String] = []
        for try await line in AIService().validatedLocalSuggestionStreamForTest(
            chunks: ["First new line\nSecond new line\nThird new line\nFourth new line\nFifth new line\nSixth new line\nSeventh new line"],
            lyrics: ""
        ) { lines.append(line) }
        #expect(lines.count == 6)
        #expect(!lines.contains("Seventh new line"))

        do {
            for try await _ in AIService().validatedLocalSuggestionStreamForTest(chunks: ["First new line\n<", "script>unsafe\n"], lyrics: "") {}
            Issue.record("Expected malformed response rejection")
        } catch is AIServiceError {} catch { Issue.record("Unexpected error: \(error)") }
    }

    @Test func localRewriteRejectsMalformedCountsMarkersAndFabricatedWords() throws {
        let service = AIService()
        #expect(try service.validatedLocalPassage("New first line\n\nNew last line", selection: "Old first line\n\nOld last line") == "New first line\n\nNew last line")
        #expect(try service.validatedLocalWord("gleam") == "gleam")
        for raw in ["gleam and shine", "zqxvplight", "<end_", "word: gleam"] {
            #expect(throws: AIServiceError.self) { try service.validatedLocalWord(raw) }
        }
        for raw in ["One line", "One\nTwo\nThree", "<script>first\nsecond", "Here are your lines\nsecond", "Old first\nOld last", "Instruction: use clearer language\nSecond line", "Action: Rephrase\nSecond line", "Current song section: Verse.\nSecond line"] {
            #expect(throws: AIServiceError.self) {
                try service.validatedLocalPassage(raw, selection: "Old first\nOld last")
            }
        }
    }

    /// Only lyrics up to the cursor are sent; off mode sends the cursor's stanza within
    /// 1,200 UTF-16 units, whole-song mode the opening lines plus the stanza within 1,800.
    @Test func localPromptSendsOnlyLyricsUpToTheCursor() {
        let service = AIService()
        let lyrics = ["OPENING LINE", "", "FIRST CONTEXT DETAIL", String(repeating: "midnight ", count: 350),
                      "LAST CONTEXT DETAIL", "", "LATER LINE AFTER CURSOR"].joined(separator: "\n")
        for wholeSong in [false, true] {
            let prompt = service.buildLocalSuggestionPromptForTest(
                theme: "quiet harbor", lyrics: lyrics, targetRhymeLine: nil, rhymeType: .perfect,
                rhymeScheme: "ABAB", currentLetter: "B", currentSection: .verse, sectionOrdinal: 1,
                firstChorusLines: nil, complexity: .complex, useWholeSongContext: wholeSong, cursorLineIndex: 4
            )
            #expect(prompt.contains("Rhyme scheme: \"ABAB\""))
            #expect(prompt.contains("Complexity: Complex"))
            #expect(prompt.contains("Theme: quiet harbor"))
            #expect(prompt.contains("[Lyrics trimmed for on-device speed]\nLAST CONTEXT DETAIL\n\"\"\""))
            #expect(!prompt.contains("LATER LINE AFTER CURSOR"))
            #expect(!prompt.contains("midnight midnight"))
            #expect(prompt.contains("OPENING LINE") == wholeSong)
            #expect(prompt.contains("FIRST CONTEXT DETAIL") == wholeSong)
        }
    }

    // MARK: - GGUF stop sequences, partial output, retry

    @Test func stopBufferNeverLeaksASplitMarker() {
        var buffer = LocalStopSequenceBuffer()
        #expect(buffer.append("Moon on the water\n<tu") == "Moon on the water\n")
        #expect(buffer.append("rn|>more") == "")
        #expect(buffer.stopped)
        #expect(buffer.append("ignored") == "")
        #expect(buffer.flush() == "")

        var legacy = LocalStopSequenceBuffer()
        var emitted = ""
        for piece in ["Line one\n<", "end_of", "_turn>", "after"] { emitted += legacy.append(piece) }
        #expect(emitted == "Line one\n")
        #expect(legacy.stopped)

        var userTurn = LocalStopSequenceBuffer()
        #expect(userTurn.append("done\n<|turn>") == "done\n")
        #expect(userTurn.append("user\nnext") == "")
        #expect(userTurn.stopped)

        // Text that only starts like a marker is released once it cannot match, or at the end.
        var plain = LocalStopSequenceBuffer()
        #expect(plain.append("a <") == "a ")
        #expect(plain.append("bold> line") == "<bold> line")
        #expect(plain.append("<turn") == "")
        #expect(!plain.stopped)
        #expect(plain.flush() == "<turn")
    }

    /// A first pass cut short by a stray marker keeps its lines and the retry fills the set.
    @Test func malformedFirstPassKeepsItsLinesAndTheRetryFillsTheSet() async throws {
        let first = Array(Self.rhymes.prefix(4)).joined(separator: "\n") + "\n<|turn>model\n"
        var lines: [String] = []
        var calls = 0
        for try await line in AIService().validatedLocalSuggestionStreamForTest(
            chunks: [first], retryChunks: [Self.rhymes[4...].joined(separator: "\n") + "\n"],
            lyrics: "Existing lyric", targetRhymeLine: Self.target, retryCalls: { calls = $0 }
        ) { lines.append(line) }
        #expect(lines == Self.rhymes)
        #expect(calls == 2)
    }

    /// Greedy decoding (the macOS 12B V7 model) would repeat itself, so it gets no retry:
    /// three or more valid lines are shown, fewer surface the first pass's error.
    @Test func greedySamplingSkipsTheIdenticalRetry() async throws {
        var lines: [String] = []
        var calls = 0
        let first = Array(Self.rhymes.prefix(4)) + ["<|turn>model"]
        for try await line in AIService().validatedLocalSuggestionStreamForTest(
            chunks: [first.joined(separator: "\n") + "\n"], retryChunks: [Self.rhymes.joined(separator: "\n")],
            lyrics: "Existing lyric", targetRhymeLine: Self.target, retryAllowed: false, retryCalls: { calls = $0 }
        ) { lines.append(line) }
        #expect(lines == Array(Self.rhymes.prefix(4)))
        #expect(calls == 1)

        do {
            for try await _ in AIService().validatedLocalSuggestionStreamForTest(
                chunks: [(Array(Self.rhymes.prefix(2)) + ["<|turn>model"]).joined(separator: "\n") + "\n"],
                lyrics: "Existing lyric", targetRhymeLine: Self.target, retryAllowed: false
            ) {}
            Issue.record("Expected the first pass's error")
        } catch AIServiceError.decodingError {
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }

    @Test func kvPrefixReuseAlwaysDecodesAtLeastOneToken() {
        #expect(GGUFModelService.reusablePrefixLength(previous: [], current: [1, 2, 3]) == 0)
        #expect(GGUFModelService.reusablePrefixLength(previous: [1, 2, 9, 9, 9], current: [1, 2, 3, 4]) == 2)
        #expect(GGUFModelService.reusablePrefixLength(previous: [1, 2, 3], current: [1, 2, 3]) == 2)
        #expect(GGUFModelService.reusablePrefixLength(previous: [1, 2, 3, 4], current: [1, 2]) == 1)
        #expect(GGUFModelService.reusablePrefixLength(previous: [5], current: [1, 2]) == 0)
        #expect(GGUFModelService.cachePolicy == "reuse_kv_common_prefix_keep_model_resident")
    }

    @Test func samplerMatchesAndroidAndTheEvalGate() {
        #expect(GGUFModelService.samplerTemperature == 0.7)
        #expect(GGUFModelService.samplerTopK == 40)
        #expect(GGUFModelService.samplerTopP == 0.95)
        #expect(GGUFModelService.samplerMinP == 0.05)
        #expect(AIService.suggestionMaxTokens == 384)
        #expect(AIService.passageRewriteMaxTokens == 256)
        #expect(AIService.singleWordRewriteMaxTokens == 64)
        #expect(AIService.synonymMaxTokens == 128)
    }

    // MARK: - GGUF rewrites

    private static let rewriteLyrics = "[Verse]\nThe city lights glow\nWe walk where rivers flow\n\n[Chorus]\nLATER PRIVATE LINE"

    /// Byte-for-byte the Android `buildLocalRewriteUserPrompt` / eval `build_rewrite_prompt` shape.
    @Test func ggufSingleWordRewritePromptMatchesTheTrainedContract() throws {
        let start = (Self.rewriteLyrics as NSString).range(of: "glow").location
        let prompt = AIService().buildGemmaRewritePromptForTest(
            action: .harderRhyme, lyrics: Self.rewriteLyrics, selection: "glow", currentSection: .verse,
            selectionStart: start, rejectedCandidates: ["shine", "fade", "shine", "glow"], useWholeSongContext: false
        )
        let expected = """
        You are RhymeAI's on-device songwriting assistant.

        Task: replace the selected word with a different word that fits the song.
        Current song section: Verse.
        \(SongSection.verse.promptHint)
        Action: Harder Rhyme.
        Instruction: Replace this line-ending word with a stronger, fresher rhyming word that keeps the rhyme sound of "glow" and fits the line's meaning and meter.

        Lyrics context:
        \"""
        [Verse]
        The city lights glow
        \"""

        Line containing the selected word:
        \"""
        The city lights glow
        \"""

        Selected passage to rewrite:
        \"""
        glow
        \"""

        Rules:
        - Return exactly one replacement word.
        - The replacement must be different from the selected word.
        - Do not return "glow".
        - Do not return any of these rejected words: shine, fade, glow.
        - No quotes, no markdown, no labels, no commentary.
        """
        #expect(prompt == expected)

        let passage = AIService().buildGemmaRewritePromptForTest(
            action: .punchUp, lyrics: Self.rewriteLyrics, selection: "The city lights glow\nWe walk where rivers flow",
            currentSection: .verse, selectionStart: start - 16,
            rejectedCandidates: ["The city lights glow\nWe walk where rivers flow", "Old  try\none"], useWholeSongContext: true
        )
        #expect(passage.contains("\nInstruction: \(RewriteAction.punchUp.instruction)\n"))
        #expect(!passage.contains("Line containing the selected word"))
        #expect(passage.contains("\"\"\"\n\n\nSelected passage to rewrite:\n"))
        #expect(passage.contains("- Return exactly 2 lines.\n"))
        #expect(passage.contains("- Do not repeat any of these rejected rewrites: Old try one.\n"))
        #expect(!passage.contains("LATER PRIVATE LINE"))
    }

    @Test func ggufSingleWordRewriteAcceptsPunctuatedWordAndRetriesOnce() async throws {
        let start = (Self.rewriteLyrics as NSString).range(of: "lights").location
        let accepted = ScriptedGGUFRunner(responses: ["Glow."])
        #expect(try await AIService().ggufRewriteForTest(
            action: .rephrase, lyrics: Self.rewriteLyrics, selection: "lights", selectionStart: start, runner: accepted
        ) == "Glow")
        #expect(await accepted.maxTokens == [64])

        let retried = ScriptedGGUFRunner(responses: ["zqxvplight", "lamps"])
        #expect(try await AIService().ggufRewriteForTest(
            action: .rephrase, lyrics: Self.rewriteLyrics, selection: "lights", selectionStart: start, runner: retried
        ) == "lamps")
        let prompts = await retried.prompts
        #expect(prompts.count == 2)
        #expect(prompts.last?.contains("- Do not return any of these rejected words: lights, zqxvplight.") == true)

        let exhausted = ScriptedGGUFRunner(responses: ["lights", "zqxvplight", "never asked"])
        await #expect(throws: AIServiceError.self) {
            try await AIService().ggufRewriteForTest(
                action: .rephrase, lyrics: Self.rewriteLyrics, selection: "lights", selectionStart: start, runner: exhausted
            )
        }
        #expect(await exhausted.prompts.count == 2)
    }

    @Test func ggufHarderRhymeOnAnInternalWordFailsBeforeInference() async {
        let runner = ScriptedGGUFRunner(responses: ["sights"])
        do {
            _ = try await AIService().ggufRewriteForTest(
                action: .harderRhyme, lyrics: Self.rewriteLyrics, selection: "lights",
                selectionStart: (Self.rewriteLyrics as NSString).range(of: "lights").location, runner: runner
            )
            Issue.record("Expected noSafeSingleWordRhyme")
        } catch AIServiceError.noSafeSingleWordRhyme {
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
        #expect(await runner.prompts.isEmpty)
    }

    @Test func ggufPassageRewriteRejectsARepeatedCandidateAndMarkup() async throws {
        let selection = "The city lights glow"
        let start = (Self.rewriteLyrics as NSString).range(of: selection).location
        for response in ["The old rewrite here", "Bright <|turn> lights"] {
            let runner = ScriptedGGUFRunner(responses: [response])
            await #expect(throws: AIServiceError.self) {
                try await AIService().ggufRewriteForTest(
                    action: .rephrase, lyrics: Self.rewriteLyrics, selection: selection, selectionStart: start,
                    rejectedCandidates: [selection, "The old rewrite here"], runner: runner
                )
            }
        }
        let fresh = ScriptedGGUFRunner(responses: ["\"The neon lamps burn\""])
        #expect(try await AIService().ggufRewriteForTest(
            action: .rephrase, lyrics: Self.rewriteLyrics, selection: selection, selectionStart: start,
            rejectedCandidates: [selection], runner: fresh
        ) == "The neon lamps burn")
        #expect(await fresh.maxTokens == [256])

        // Multi-stanza selections retain internal blank lines through GGUF rewrite cleaning.
        let stanzaLyrics = "[Verse]\nFirst stanza line\n\nSecond stanza line\n[Chorus]\nLater line"
        let stanzaSelection = "First stanza line\n\nSecond stanza line"
        let stanzaStart = (stanzaLyrics as NSString).range(of: stanzaSelection).location
        let multiStanza = ScriptedGGUFRunner(responses: ["Opening verse line\n\nNext stanza line"])
        #expect(try await AIService().ggufRewriteForTest(
            action: .rephrase, lyrics: stanzaLyrics, selection: stanzaSelection, selectionStart: stanzaStart,
            rejectedCandidates: [stanzaSelection], runner: multiStanza
        ) == "Opening verse line\n\nNext stanza line")

        // CRLF line endings normalize to a single LF break rather than inserting a blank line.
        let twoLineSelection = "First stanza line\nSecond stanza line"
        let crlfOutput = ScriptedGGUFRunner(responses: ["Opening verse line\r\nNext stanza line"])
        #expect(try await AIService().ggufRewriteForTest(
            action: .rephrase, lyrics: twoLineSelection, selection: twoLineSelection, selectionStart: 0,
            rejectedCandidates: [twoLineSelection], runner: crlfOutput
        ) == "Opening verse line\nNext stanza line")
        let crlfSelection = "First stanza line\r\nSecond stanza line"
        let lfOutput = ScriptedGGUFRunner(responses: ["Opening verse line\nNext stanza line"])
        #expect(try await AIService().ggufRewriteForTest(
            action: .rephrase, lyrics: crlfSelection, selection: crlfSelection, selectionStart: 0,
            rejectedCandidates: [crlfSelection], runner: lfOutput
        ) == "Opening verse line\nNext stanza line")
    }

    @Test func cumulativeLocalSnapshotsPreserveCombiningScalars() throws {
        let previous = "cafe"
        let next = "cafe\u{301}"
        #expect(previous + (try AIService.localSnapshotDelta(previous: previous, current: next)) == next)
        #expect(try AIService.localSnapshotDelta(previous: "🌒", current: "🌒\nDawn") == "\nDawn")
        #expect(throws: AIServiceError.self) {
            try AIService.localSnapshotDelta(previous: "old", current: "new")
        }
    }


    @Test func localListBulletsNeverReachSuggestionsOrRewritePreview() async {
        for bullet in ["•", "●", "‣", "◦", "⁃", "∙", "·", "▪", "▫", "⁌", "⁍", "○", "‒", "–", "—", "-", "*", "+", "1.", "2)", "3:", "a)"] {
            let line = "\(bullet) Moonlight settles on the shore"
            var displayed: [String] = []
            do {
                for try await candidate in AIService().validatedLocalSuggestionStreamForTest(chunks: [line + "\n"], lyrics: "") {
                    displayed.append(candidate)
                }
            } catch {}
            #expect(displayed.isEmpty)
            #expect(throws: AIServiceError.self) {
                try AIService().validatedLocalPassage(line, selection: "The moon above")
            }
        }
    }

    @Test func localMarkdownAndQuoteWrappersNeverReachPreview() async throws {
        let service = AIService()
        for line in ["~~Moonlight~~ settles on the shore", "~~~text", "| Moonlight | settles |", "---", "===", "~~~", "“Moonlight settles on the shore”", "‘Moonlight settles on the shore’", "«Moonlight settles on the shore»"] {
            var displayed: [String] = []
            do {
                for try await candidate in service.validatedLocalSuggestionStreamForTest(chunks: [line + "\n"], lyrics: "") {
                    displayed.append(candidate)
                }
            } catch {}
            #expect(displayed.isEmpty)
            #expect(throws: AIServiceError.self) {
                try service.validatedLocalPassage(line, selection: "The moon above")
            }
        }
        for line in ["2 + 2 makes four", "Moonlight—settles on the shore", "I’m waiting by the shore"] {
            #expect(try service.validatedLocalPassage(line, selection: "The moon above") == line)
        }
    }

}

/// Returns scripted responses in order and records each prompt and output cap.
private actor ScriptedGGUFRunner: LocalGGUFRunner {
    nonisolated var isLoaded: Bool { true }
    private var responses: [String]
    private(set) var prompts: [String] = []
    private(set) var maxTokens: [Int?] = []

    init(responses: [String]) { self.responses = responses }

    func loadModel(filePath: String) {}
    func generate(prompt: String) -> String { responses.isEmpty ? "" : responses.removeFirst() }
    func generate(prompt: String, loading filePath: String) -> String { generate(prompt: prompt) }
    func generate(prompt: String, loading filePath: String, onChunk: @escaping @Sendable (String) -> Void) -> String {
        generate(prompt: prompt)
    }
    func generate(
        prompt: String, loading filePath: String, maxTokens: Int?, onChunk: @escaping @Sendable (String) -> Void
    ) -> String {
        prompts.append(prompt)
        self.maxTokens.append(maxTokens)
        return generate(prompt: prompt)
    }
    func unload() {}
}
