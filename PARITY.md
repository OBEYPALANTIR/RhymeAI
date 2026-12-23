# Parity Matrix

This tracks behavior across Android, iOS, iPadOS and macOS. The current
matrix includes [Android #277](https://github.com/OBEYPALANTIR/RhymeAI/pull/277)
and [Apple #276](https://github.com/OBEYPALANTIR/RhymeAI/pull/276). Dated
verification notes describe the builds tested at the time.

## Editor and library

- All four platforms persist editor font size across launches, from 12 to 32 sp on Android and 12 to 32 pt on Apple. Apple scales mobile lyrics with Dynamic Type.
- The library-wide Recordings view groups takes by song on all four platforms. Android, iOS and iPadOS accept multiple audio files in one import.
- iOS and iPadOS accept file drops in the editor and library. iPad hardware keyboard commands cover new songs, One Liners, Focus, Song Notebook, suggestions, Word Inspector and text zoom.
- Android Song Notebook accepts a typed alternate in “Keep a line for later” even without a selection. Word Inspector offers “Settings” to recover from missing AI setup.
- Empty song Trash reads “No songs in Trash.” Android now draws the insertion highlight with a 45% border around its 12% fill.
- Both Android and iOS/iPadOS launch directly into the full-screen sticky-note Song Library as the start screen (replacing the legacy Welcome screen, while keeping the in-editor drawer and macOS's native sidebar list). The library shows a responsive sticky-note grid with `#tag` filter chips, six note colours (Butter, Sage, Sky, Apricot, Lilac, Rose; a song without one gets a deterministic colour from its id), hold-to-trash with Undo, multi-select Tag/Edit/Delete, header Settings access on the start screen, and a feather fan-out for New Song, Import Song, Template and One Liners. Both platforms read and write a song's `tags` (array of strings) and `noteColor` (hex string) in the v4 backup manifest only when set, so a song without them is byte-identical to before (`shared/fixtures/sync-manifest-v4.json`). Changing only tags or a colour keeps the song's `updatedAt` on both platforms so it never outranks words edited on another device; a rename is an edit and bumps it. Both platforms normalize tags the same way (lowercase, Unicode letters/digits/hyphens, `-` for spaces, max 32 characters, deduplicated). macOS keeps its native sidebar list.
- First-run tutorial: a first launch with an empty library opens five pages (Welcome to Writers Block, Start a song, Catch a line before it goes, Stuck? UnBlock it, Keep your songs safe) with the same words, order and buttons on Android, iPhone, iPad and Mac. Only "Start a song" is worded for the platform: the feather on Android, iPhone and iPad, New Song in the sidebar on Mac. "Skip" is on every page, and "I’ve used Writers Block before" on the first closes the tutorial and opens Backup settings. It is shown once. A library that already holds a song or a One Liner, Trash included, marks it seen, and it stays out of the way of a link, a recording or the restore offer; that offer waits until the tutorial closes. On iPhone, iPad and Mac, songs that arrive from iCloud while the first page is up close it too. Settings has "Show Tutorial" everywhere, and Mac also has it in the Help menu. Android and iPhone/iPad cover the screen; Mac uses a 560×640 sheet. The pictures give way to the words at large text sizes and in short windows. Seen is stored per device (Android `first_run_tutorial_seen`, Apple `firstRunTutorialSeen`) and is not backed up to Drive.
- From an open song, "Go to Song Library" returns to the start screen on both mobile platforms: Android in the editor's song menu, iOS and iPadOS in the songs drawer's options menu. Android's system Back also returns there.

## Provider and key handling

- Android: API keys are read on demand through `MainViewModel.apiKey(provider)`. Debug builds may fall back to `BuildConfig.GEMINI_TEST_KEY` for Gemini only when the secure store is blank.
- iOS: API keys are read on demand through `EditorViewModel.apiKey(for:)`. Debug builds may fall back to `GEMINI_TEST_KEY` for Gemini only when the Keychain is blank; UI tests can seed the existing in-memory keychain seam from the same environment variable.
- Parity status: Aligned for debug-only Gemini test-key fallback. Release builds keep the fallback empty or compiled out.
- Provider/model list parity: Android and iOS both list the same Gemini, OpenAI, Claude, and local model IDs in provider-picker order. OpenAI/Claude happy paths are scriptable through `scripts/provider-live-smoke.sh` when BYO keys are supplied.

## Gemini live checks

- Gemini live suggestion and rewrite flow: Verified on Android with `GeminiSdkLiveGateTest`; verified on iOS with `Writers Block Gemini Live` user scheme and `Writers_BlockTests.geminiSuggestionRewriteAndStreamingPathsWorkWithDebugKey`.
- Gemini rewrite actions: `REPHRASE` / `rephrase`, `HARDER_RHYME` / `harderRhyme`, and `PUNCH_UP` / `punchUp` are live-verified on both platforms.
- Gemini streaming: Verified on Android and iOS through the same live tests.
- Gemini service-level stream cancellation: Live-verified on Android and iOS by cancelling the Gemini suggestion stream after the first emitted suggestion.
- Gemini Android UI cancel behavior: Instrumented UI-verified that the assistant button changes from `Suggest Next Line` to `Stop`, cancels the in-flight suggestion request, and returns to `Suggest Next Line`.
- Gemini iOS UI cancel behavior: Simulator UI-verified that the assistant button changes from `Suggest Next Line` to `Stop`, cancels the in-flight suggestion request, and returns to `Suggest Next Line`.
- Gemini invalid-key failure: Verified on Android and iOS; failures use user-facing messages and do not echo the invalid key.
- Gemini timeout/offline and blocked-response failures: Unit-verified on Android and iOS; Android emulator offline and iOS simulator unreachable-endpoint UI smokes verify timeout/offline failures use the shared connection retry message and return to `Suggest Next Line`; blocked/safety responses use the shared blocked-response message.
- Gemini suggestion response parsing: Aligned for line responses, JSON arrays, JSON object array wrappers, numbering/bullets, duplicate suggestions, prompt echo, provider markers, and overlong lines.
- Gemini prompt shaping: Unit-verified on both platforms for immediate vs whole-song context, target-rhyme vs new-rhyme instructions, section hints, complexity, six-line output contract, and every rewrite action instruction.
- Rewrite action UI walkthrough: Android instrumented and iOS simulator UI-verified that `Rephrase`, `Harder Rhyme`, and `Punch Up` each open the inline rewrite review controls and that `Cancel` returns to the rewrite chip bar.
- Gemini empty suggestion stream: Android and iOS both surface `AI did not return suggestions. Try again.` instead of leaving a blank result.
- Gemini no-key and provider status failures: Unit-verified on both platforms for suggestions, streaming, rewrite, synonyms, rejected-key, missing-model, rate-limit, and service-error user messages before provider bodies can leak into UI text.
- Claude SSE stream errors: Both platforms detect mid-stream Claude `"type": "error"` events arriving before the suggestion cap (`6` lines) before filtering `content_block_delta` payloads, and throw a sanitized provider error instead of silently treating a partial response as a completed suggestion run (Android `AIServiceParsingTest`, `SuggestionCompletionInstrumentedTest`; Apple `CloudPrivacyFlowTests`).
- Rewrite boundary line endings: Both platforms trim leading and trailing `\r`/`\n` (and whitespace-only boundary lines) from the captured rewrite selection range so outer line breaks stay in the lyrics on Apply, count passage lines from the whitespace-trimmed inner passage consistently across Android, Apple, and `finetune/eval/prompts.py`, and preserve CRLF separators inside rewritten passages (Android `AIServiceParsingTest`, `RecordingEditorInstrumentedTest`; Apple `CloudPrivacyFlowTests`; eval `test_request_envelope.py`).

## Export checks

- TXT export: Android and iOS unit-verified for untitled fallback (including whitespace-only titles), optional theme header, CRLF/CR line-ending normalization, and lyric text preservation.
- LRC export: Android and iOS unit-verified for shared metadata headers, CRLF/CR line-ending normalization, blank-line handling, leading lyric indentation preservation, and trailing horizontal whitespace trimming.
- JSON export: Android and iOS unit-verified for project field round trip and cross-platform import. Android writes every field, default values included (the single-song JSON and each `songs/<id>.json` in the export zip), so an `updatedAt` equal to its default is never dropped (`jsonExportWritesDefaultValuedFieldsSoUpdatedAtIsNeverDropped`). Platform timestamp encodings still write their native format (`Long` epoch-ms on Android, ISO-8601 `Date` on iOS), and both platforms decode either ISO-8601 strings or epoch-millisecond numbers on import.
- All four platforms reject empty PDF output before sharing or saving it.
- PDF export: iOS unit-verified to produce PDF bytes from a long lyric sheet. Android instrumented-verified that a long lyric sheet produces readable PDF bytes, paginates through `PdfRenderer`, and renders visible ink on the first page. Both normalize CRLF/CR line endings, fall back whitespace-only titles to `Untitled`, and advance the layout cursor by every wrapped theme row, so lyrics start below a long theme (iOS by the theme's measured height; Android per row with page breaks, instrumented `pdfExportStartsLyricsBelowAWrappedTheme`).

## Trash and persistence checks

- Android sync merge: Unit-verified that active project changes merge by `updatedAt`, trash entries merge by `deletedAt`, newer trash removes stale active copies, and newer restored active projects are not deleted by stale trash entries.
- Recording deletions through Drive sync: both platforms write an id tombstone (`recordingId`, with the display name as `fileName` for display) when a trashed recording is permanently deleted or expires from Trash (iOS `EditorViewModel.upsertPermanentDeletion`, Android `ProjectRepository.recordRecordingDeletion` via `VoiceMemoService.recordingDeletionRecorder`), written before the file is removed. Android also skips restoring a remote recording that sits in its local Trash (`RecordingSyncPlanner.planRestores(locallyTrashed)`). A recording whose winning id tombstone arrives through Restore or Import moves to quarantine on both platforms (Android `voice-memos-quarantine/`, iOS `recording-quarantine/`; A28) instead of being erased automatically. Backup settings offer Restore to the original song on Android or a chosen song on Apple, plus Delete Forever on both.
- iOS trash lifecycle and CloudKit readiness: In-memory SwiftData unit-verified that moving the current project to trash clears editor state, creates a 30-day trash entry, collapses duplicate trash rows with the same ID, restore collapses duplicate active/trash rows with the same ID, and purge removes only expired trash. `scripts/ios-cloudkit-readiness.sh` verifies the private CloudKit container, entitlements, remote-notification background mode, build output, and trash conflict tests before live sync.
- One Liners: iOS keeps `OneLiner` and `TrashedOneLiner` in SwiftData (synced through CloudKit with the songs); Android keeps them as JSON in the same DataStore as the songs (`one_liners_json`, `trashed_one_liners_json`, `OneLinersStore`), with the same cached prosody (syllable count, end-word rhyme keys, stress pattern) recomputed on every text save. On both, the local audio lives under `one-liners/` (iOS `.m4a`, Android 16 kHz mono `.wav`), Trash keeps a line 30 days and purges with the song Trash, orphaned audio is never deleted automatically (only the Trash purge and Delete Forever remove takes), a failed save keeps the sheet, the words and the take, and a second capture request while a sheet is open says "Finish this one liner first" without replacing it. Send to song inserts at the cursor when the song is open in the editor, otherwise appends a last line; Android stores the appended song and the used marker in one DataStore write. Outside the app: iOS has Type/Record One Liner App Intents, Record and Type controls, a small and medium widget fed by an App Group JSON snapshot, a recording Live Activity, and `writersblock://one-liners/record|type|open` links; Android has the same links (handled by `MainActivity`), a "Record a line" Quick Settings tile, and a small and medium Glance widget fed by a JSON snapshot in the app's files dir. Android has no Live Activity equivalent. On Android the open capture and its save live in the ViewModel, so an activity recreation keeps its words, its take and a save in progress; only Close, or the take row's Discard take (shown with the take's length once a new capture stops recording, never during a save), discards the take, and Discard take keeps the words and brings Record back. The Glance widget re-reads the snapshot on every refresh inside its composition, because `updateAll` only recomposes a session that is still running. A take left in `pending/` by a killed process is not offered again and is removed after a day. Each recorder (song memo or one liner) claims the microphone as its own instance, so no two record together. Opening any capture (Record, Type or Edit) stops a playing take or voice memo on both platforms (Android and iOS `openCapture`), since Type's mic can start a take too. Android transcribes live with `SpeechRecognizer` fed from the take's own audio (Android 13+, on-device recognizer first); below Android 13 or without a recognizer it records the take and the writer types the words. Unit-verified on Android: `OneLinersStoreTest` (add/search, prosody cache, trash/restore/purge, Delete Forever rollback, failed save keeps the take, send to song, reconcile, widget snapshot) and `OneLinerActionTest` (link parsing). Not yet device-verified on Android: live transcription, the widget, the tile, and the `OneLinersFlowUiTest` instrumented flow.
- One Liners presentation: both platforms present One Liners sliding up from the bottom with a visible drag tab and no back button (swipe down to dismiss). iOS/iPadOS uses a large bottom sheet; Android keeps its full-screen slide-up presentation with a draggable grab tab (`Close One Liners` for TalkBack, drag down or tap to close; system Back still closes). macOS keeps One Liners in the window's detail pane.
- One Liners send from search: opening Send to song releases the search field on iOS (`OneLinersView` `searchFocused`), so the keyboard stays down after the line is sent instead of the picker handing focus back (UI-verified in `OneLinersUITests.testSendingASearchedLineReleasesTheSearchField`).
- Recording start: iOS opens the microphone off the main thread for One Liners (`OneLinerRecorder.startCapture`: engine, file, recognizer, engine start; the recognizer is created off main too) and voice memos (`VoiceMemoService.startRecorder`), after the audio session is activated on its serial queue as before. The take rules are unchanged: a take opens (`beginTake`) once the session is held, and a stop or discard while the capture is being built undoes it and removes its file. A main-queue latency probe on the iPhone simulator measured the first start blocking main for 347ms (One Liners) and 108ms (memo) before, 31ms and 4ms after.
- Voice memo recording in the background: iOS lists `audio` in `UIBackgroundModes`, so a memo carries on with the app in the background or the phone locked (iOS shows its microphone indicator). Only a recording memo keeps the audio session there: memo and one-liner playback stop when the app goes to the background, and One Liners still end their take on background or interruption with their notice. A take is saved to the song it started in (`VoiceMemoTake.projectId`), whichever song is open when it stops. On mobile the recording state (pause glyph on the mic and sound-reactive rainbow on UnBlock) appears only on the recording song's unobstructed editor; leaving for Focus, the assistant, a rewrite bar, modals/sheets, the start screen, One Liners, or another song hides it, and on another song the mic stays an idle, disabled circle ("Record voice memo", state/value naming the recording song) while UnBlock stays expanded and undo/redo stay available (`FloatingMicButton.recordingState` / `EditorView.isRecordingCurrentSong`; Android `VoiceMemoSession.isRecordingHere`). On iOS, a normal backgrounded take shows in a Live Activity (`VoiceMemoRecordingActivity` in `Writers Block Widgets`) on the Lock Screen, in Notification Center and in the Dynamic Island with the song title (updating on rename), a system timer that stands still while paused, a Stop intent (`StopVoiceMemoIntent`) that stops and saves without opening the app, and a tap link (`writersblock://voice-memo/open`) that closes sheets, the drawer, Focus and editor overlays and opens the recording song; stale activities are ended at launch (`VoiceMemoActivityAttributes.endAll()`). The in-app `VoiceMemoRecordingBar` on iOS appears only when an interruption pauses a take ("Recording paused" with Resume and Stop; at accessibility sizes Resume and Stop move to a row below and the song title may take two lines) or once an interruption ends one ("Recording stopped by an interruption. The take so far is kept."). On the Mac the recording bar follows the take across pages, alongside the editor controls on the song page. An interruption (a call, Siri, another app) pauses the take and its clock; an end with "should resume" records on into the same file, and an end without it, or a resume that fails, ends the take, keeps it, and shows the interruption notice. Lost media services end the take the same way. Quitting stops the take so its file is finished (the Mac holds Quit up to 3 s for the take to be saved; on iOS a take not yet saved is recovered at the next launch). Unit-verified in `VoiceMemoInterruptionTests` and `VoiceMemoLiveActivityTests`; background recording, Lock Screen Live Activity rendering, and a real call are not device-verified yet. Android keeps a memo recording in the background with a microphone foreground service (`VoiceMemoRecordingService`, with its ongoing notification, Stop, and tap-to-return-to-recording-song; see "Voice memo in the background" below).
- Voice memo playback: while a memo plays or is paused its row shows elapsed / total time (m:ss) over a progress bar; Pause keeps the player and its position and Play resumes from there (iOS `VoiceMemoService.togglePlayback` / `playbackPosition(at:)`, `VoiceMemoPlaybackProgress`, unit-verified in `VoiceMemoServiceTests.pauseThenPlayResumesWhereItStopped`). The songs drawer and the song's recordings share one play button that follows the service, so a memo that finishes resets its row in both.
- Voice memo in the background (Android): a song memo keeps recording when the writer leaves the editor, switches songs or leaves the app. Android runs a microphone foreground service (`VoiceMemoRecordingService`, type `microphone`, started from the foreground when the take starts and stopped when it ends) that shows an ongoing "Recording voice memo · <song>" notification (updating live if the recording song is renamed) with a chronometer, a Stop action that finishes and saves the take, and a tap (`ACTION_OPEN_EDITOR`) that dismisses open overlays/dialogs and opens the recording song's editor; `VoiceMemoService` still owns the `MediaRecorder`. Without the Android 13+ notification permission (asked once per launch at the first memo) the take still records. The take always saves to the song it started in (its staging folder, `VoiceMemoService.projectIdOfTake`). The recording song’s unobstructed editor shows the `VoiceBeam` pill. A persistent `VoiceMemoRecordingBar` offers Open Song and Stop on the start screen, songs drawer, templates and Settings. One Liners has its own capture controls and hides the bar. Teardown (`ViewModel.onCleared`, e.g. Back finishing the activity on Android 11 and older, or the task swiped away) stops and saves the take, never discards it; a save that fails waits in the song's recordings for Retry. One Liners still stop their own take on `ON_STOP`. Unit-verified: `VoiceMemoSessionTest`; before the off-editor bar, emulator-verified on `emulator-5554`: `RecordingFailureUiTest` (including Focus, rewrite selection, disabled mic semantics on another song, notification rename, return from One Liners and Welcome, and notification Stop saving nonempty audio).
- Post-recording review (Apple only): when a take stopped in the iOS/iPadOS editor is published, a review card offers rename, play and scrub, Save (renames the recording, default `Take N`) and Delete (moves it to the recordings Trash through the same `trashMemo` path as the lists, with an Undo toast that restores it via `restoreTrashedMemo` semantics and reopens the card). The odometer UnBlock timer (`MM:SS`) and the vector mic-to-pause morph are Apple only too. Android keeps its `m:ss` timer and pause crossfade and saves takes under their finish-time name with no review step. Unit-verified in `RecordingReviewTests` (`VoiceMemoService.saveReview` / `deleteReview` / `undoDeletedReview`); the Mac workspace shows no card (`offersReview` off).
- Voice memo trash guard: Both platforms refuse moving a song to Trash while it owns an active voice memo take, surfacing `"Stop the recording before moving this song to Trash."` without stopping or losing the take; moving another song or trashing after Stop still succeeds (Android `RecordingEditorInstrumentedTest`; Apple `VoiceMemoLiveActivityTests`).
- Import/autosave persistence: Android instrumented-verified that imported projects and debounced autosaves persist projects, current project ID, and editor state through DataStore and restore through a fresh ViewModel. iOS in-memory SwiftData unit-verified that imported projects and debounced autosaves persist the expected project fields and select the imported/saved project for editing.

- Song Notebook selection: opening the notebook keeps the editor's selection, so "Keep selected lyrics" is enabled for it on both platforms. iOS publishes selection changes only while the lyrics view is first responder (`LyricsTextView` `textViewDidChangeSelection`), so focus leaving for the notebook does not clear it. Android keeps the rewrite range when focus leaves the lyrics field only for the Song Notebook or One Liners (`modalKeepsRewriteSelection`); any other collapse of the selection, including a tap at one of its ends in the focused field, still clears it, and a blank selection gets no range (instrumented `openingTheNotebookKeepsTheSelectionForKeepSelectedLyrics`, `movingTheCursorOntoTheSelectionEndInTheFocusedFieldClearsIt`, `blankSelectionGetsNoRangeWhenTheNotebookTakesFocus`, `reopenedSongKeepsItsRestoredSelectionWhenFocusLeaves`).

## Prosody checks

- Android and iOS unit-verified shared dictionary stress counting, IPA stress markers, fallback syllable counts, punctuation/digit normalization, internal apostrophe retention, CMU rhyme keys, multi-pronunciation rhyme keys, stopword filtering, and short unknown-word rhyme suppression. Typographic (U+2019) and modifier-letter (U+02BC) apostrophes read as the straight apostrophe wherever words are split or looked up, so "we’re" is the one dictionary word "we're": Android `LyricTokenizer.APOSTROPHES` / `ProsodyAnalyzer.normalizeWord` (unit `curlyApostrophesReadAsStraightOnes`) and the eval's `scoring.WORD_PATTERN` / `normalize_word` (`test_curly_apostrophes_normalize_like_the_apps`). Single-word rewrite validation (`isKnownSingleWord`) is unchanged: it still requires the exact dictionary spelling.
- Near and Slant next-line end-word lists: Android and iOS unit-verified (`NearSlantCandidateListTest(s)`) against the bundled dictionary and frequency list for chair, would, night, home, river, and alone. Both build them with the same tail classifier (`ProsodyAnalyzer.tailRelation`): Near is the same stressed vowel with a same-family consonant swap, one added or dropped consonant, an extra unstressed syllable, or shifted stress; Slant is consonance (identical coda, different vowel) or assonance (same vowel and syllable shape, unrelated consonants); a vowel before R counts as its own vowel. Each word takes its closest relation over every target x candidate pronunciation (Perfect > Near > Slant), the same rule `rhymeRelation` uses, so every listed word verifies as its list's relation (unit-verified for 14 multi-pronunciation anchors such as abuse, read, live, close, lead). Lists rank content words before function words, never include the anchor or its inflections, and return fewer words rather than padding. Returned suggestion lines go through the same filter on both platforms (`RhymeLineFilter`): the streaming path admits only the requested relation (tier 2 perfect, 1 near, 3 slant) in arrival order, never pads with misses, and reports "none matched the requested … rhyme" when every returned line misses; a chorus-hook ending only changes the badge. Unit-verified on Android in `SuggestionRhymeFilterTest` (filter) and `RhymeConstraintTest` (tiers), and on iOS in `RhymeConstraintTests` and `LocalGenerationBoundaryTests`.
- Rhyme index build: iOS builds the index off the main thread once, a second after launch (`RhymeIndex.warmUpInBackground`); a suggestion request made before that finishes waits for it off main (`AIService.streamSuggestions`) instead of building it on the main actor. The build strips stress digits without a regex and dedupes a word's keys in arrays rather than per-word sets: on the iPhone simulator (Debug) a cold build took about 4.9s of CPU before and 1.4s after, with identical perfect, near, slant and multi sets for 20 sample words (`RhymeLookupColdStartTests.freshIndexKeepsKnownPerfectRhymes` pins music, silver, orange and chair). Words of equal frequency rank inside the 60-word perfect cut still follow dictionary hash order, which varies between launches.
- Curly (U+2019) and modifier-letter (U+02BC) apostrophes inside a word are the straight apostrophe on both platforms: the word tokenizers (Android `LyricTokenizer`, iOS `LyricRegex`) keep them in the word and `ProsodyAnalyzer.normalizeWord` folds them before the dictionary lookup, so `we’re` and `we're` count the same syllables, and a selected curly contraction opens the Word Inspector (Android's single-word check uses `LyricTokenizer.APOSTROPHES`, iOS `singleWordSelection` accepts the same three). The shared fixtures contain no curly apostrophes. iOS unit-verified in `Writers_BlockTests.prosodyAnalyzerTreatsCurlyApostrophesAsStraightOnes` and `singleWordSelectionAcceptsCurlyApostrophes`, and covered on Android by `ProsodyAnalyzerTest.curlyApostrophesReadAsStraightOnes`.

## Local model checks

- A finished model download installs the model but only takes over the provider and model selection when the user has not asked for another provider or model since it started, counted as soon as the choice is made rather than when its validation lands (Android `modelChoiceRevision` / `useDownloadedGemma(choiceRevisionAtStart)`, instrumented `GemmaDownloadSelectionInstrumentedTest`). Tapping "Use" on an installed download always selects it. Known difference at this head: iOS `GGUFDownloadManager` still selects a completed download unconditionally; the parallel iOS fix (bug-hunt finding #5) removes it.
- Android Gemma GGUF download helpers are unit-verified for missing, incomplete, non-GGUF, valid GGUF, resumable partial download, HTTP failure, no-storage messaging, and progress formatting.
- Android local provider/model handling is unit-verified: the Local picker exposes only `local-model`, and suggestions, streaming, rewrites, and synonyms surface the shared no-model-loaded message without requiring an API key. A live `LocalModelInstrumentedTest` gate is wired through `scripts/android-local-model-smoke.sh` and passed on `emulator-5554` with an ignored TinyLlama Q2 GGUF fixture.
- Rewrite without a model: the rewrite review bar offers "Set up model" in place of Retry when no model is set up, and Cancel stays. iOS: when the error is one of `AIService.noModelReasons` (no GGUF model chosen, Apple Intelligence not enabled, the device not eligible, or iOS older than 26), matched by `AIErrorRecoveryAction`; it opens Settings, and a model still downloading keeps Retry (unit `AIErrorRecoveryActionTests`). Android: when `rewriteNeedsModelSetup` (the provider is Local and no model is chosen); it opens the same AI setup as the Assistant's no-model action (`WritingCompanionUiTest.rewriteWithoutLocalModelOffersSetupInsteadOfRetry`).
- iOS local provider/model switching is unit-verified: the Local picker exposes only `local-model`, selecting Local moves the current model to the on-device model, and Local does not require an API key.
- Resilient local suggestions: on both apps the on-device path (Android `validatedLocalSuggestionStream`; iOS `emitLocalLines`) no longer requires exactly six lines. After sanitize and the strict `RhymeLineFilter` (never padded with non-rhyming lines), fewer than six survivors retries the generation once (each local generate call draws a fresh seed: Android `LocalModelService` explicit distinct positive seed per pass, iOS `GGUFModelService` random seed) and merges the retry's survivors, deduped by the suggestion key, after the first attempt's survivors up to six. Three to five survivors are shown as the suggestions with no error; fewer than three after the retry raises the existing incomplete / no-matching-rhymes error, and more than six are capped at six. Each generation gets its own raw-line budget (twelve accepted candidates when constrained); only dedupe keys and the shown count carry into the retry. A retry that throws (timeout, generation error, leaked markup) is treated like an empty retry when the first attempt already has three survivors; with fewer, its error surfaces. Cancellation always propagates. Unit-verified on both platforms for 6 survive (no retry), 4 survive + retry merges to 6, 4 survive + empty retry shows 4, 4 survive + failed retry shows 4, 2 survive + failed retry surfaces its error, and 2 survive after retry fails (`LocalSuggestionRetryTest`, `LocalGenerationBoundaryTests`). A first attempt cut short by leaked markup keeps the lines it already showed and the retry fills the set; with fewer than three after the retry, the first attempt's error surfaces. iOS skips the retry when the resident model decodes greedily (the macOS 12B V7, `LocalGGUFRunner.usesGreedySampling`), since it would repeat the same output, and shows three to five lines from the one attempt (`malformedFirstPassKeepsItsLinesAndTheRetryFillsTheSet`, `greedySamplingSkipsTheIdenticalRetry`).
- Resuming a paused catalog download credits the bytes already received (Android from the partial file in `GemmaDownloads`, iOS from `NSURLSessionResumeBytesReceived` in the saved resume blob, read by `GGUFModelStorage.receivedBytes(inResumeData:)` from the keyed archive URLSession writes or a plain property list), so only the remainder plus the reserve must be free. iOS unit-verified in `GGUFDownloadCatalogTests.resumeSpaceCheckCreditsTheBytesAlreadyDownloaded` and `receivedBytesAreReadFromKeyedArchiveAndPlainPlistResumeData`.
- A finished catalog download selects itself only while the user has not chosen another model or engine since it began: both platforms keep an in-process choice revision (Android `modelChoiceRevision`, iOS `GGUFDownloadManager.modelChoiceRevision`) that every explicit model, custom-model or engine choice bumps, snapshot it when the download starts, and select on completion only if the snapshot still matches; otherwise the file is installed and the status reads `<title> downloaded.` (or `verified.`) and the user taps Use. Known difference: a completion with no live snapshot (Android's explicit Use of an already-complete file) selects on Android, while on iOS a download the system finishes for a manager that did not start it (restored after a relaunch) installs without selecting. iOS unit-verified through the manager in `GGUFDownloadCompletionTests`.
- Deleting a downloaded catalog model in Settings: iOS shows a destructive "Delete" button (error colour, 44pt target) in the bottom-trailing corner of every catalog row card that has a file on disk under its name, whether the verified install or a stale same-name version that fails the size or marker check (the v1 E2B the owner's iPad kept), so a stale file is removable without downloading first. The button is disabled, not hidden, while that entry downloads or verifies and while a local model is loading or generating; tapping it asks "Delete <title>?" with "Frees <size on disk> on this device. You can download it again later." (size formatted like the catalog, `ByteCountFormatter` file style). Confirming removes the file, `<file>.download` staging, every `<file>.*.resume` blob, legacy segment parts and the `verifiedGGUFArtifacts` marker (`GGUFModelStorage.removeArtifacts`), then the row reads Download, the status line reads "<title> deleted." and a failure is shown on the download error line ("Could not delete <title>: …"; a selected model that could not be removed stays selected). Deleting the selected model (shown or persisted) clears `selectedGGUFModelFileName` through `GGUFModelSelection.clearExplicitly`, which also switches the installed-model fallback off until the next explicit choice (so neither the manager's refresh nor `resolvedModelURL` takes up another installed model), bumps the choice revision (a download in flight installs without selecting); while the Gemma engine stays chosen with that cleared selection, the assistant readiness reads "Choose a model" and local suggestions, rewrites and synonyms raise the existing "No GGUF model found. Download a Gemma model in Settings." instead of moving to Apple Intelligence (`AIService.gemmaChoiceCleared`). Every delete runs the file removal on the runner's serial transaction (`LocalGGUFRunner.withExclusiveAccess(toModelFile:)`), which first releases the model if it is the resident one, so a load or generation in flight finishes before the file goes; a finished download publishes its validated file through the same gate (`GGUFDownloadManager.installDownloadGated` / `publishDownload`), so a completion the system delivers after a relaunch cannot interleave with a delete, a completion or error callback delivered for an entry deleted since its last download began is discarded rather than republishing the model or its resume data (`deletedGGUFModelFileNames` in the defaults, so this holds across a relaunch; the next download of that entry beginning lifts it), and `GGUFDownloadManager.deletingModelFileName` holds starts, choices and imports until the delete is done. Only the downloader's own names are removed (`GGUFModelStorage.isDownloadArtifactName`: `<file>.download`, `<file>.resume`, `<file>.<16 hex>.resume`, `<id>.segment-<n>.part|.resume`; never a directory, and a directory under the model's own name is neither offered for deletion nor removed). The On-Device Engine picker stays visible while Gemma is chosen with nothing installed, so Apple Intelligence can still be picked after the last model is deleted. iOS unit-verified in `GGUFDownloadCompletionTests` (`deleteRemovesArtifactsAndMarkerAndClearsTheSelectionWithoutFallback`, `staleSameNameFileIsDeletableAndKeepsAnotherSelection`, `deleteFailureIsReportedAndKeepsTheModel`, `deletingAStaleFileThatIsThePersistedSelectionClearsIt`, `deleteLeavesSimilarlyNamedFilesAlone`, `artifactNamesFollowTheDownloaderGrammar`, `directoryUnderTheModelNameIsNeitherDeletableNorRemoved`, `completionDeliveredAfterADeleteIsDiscarded`), `GGUFDownloadIntegrityTests.gatedInstallPublishesThroughTheRunner` and `GGUFClearedChoiceRoutingTests` and in the UI test `testDeletingAnInstalledModelAsksFirstThenOffersDownloadAgain` (`--ui-test-seed-installed-gguf-model` installs a sparse catalog-size E2B with its marker).
- Stale catalog file at load time (iOS): `GGUFModelSelection.resolvedModelURL` skips a catalog file that `GGUFModelStorage.isStaleArtifact` rejects from metadata alone (the wrong size, or a marker written for exactly that file that records another SHA-256, such as the same-size E2B v2.1), the rule the download's reclaim (`removeStaleArtifacts`) already used. The assistant therefore never reports Ready for a file Settings lists as not installed and every load would reject; another installed model is used meanwhile and the writer's choice stays persisted, as for a truncated file. An unmarked file of the catalog size is still tried, since only its hash can tell. Android leaves such a file out of its saved models at launch (`restoreSavedLocalModels`). iOS unit-verified in `GGUFDownloadCatalogTests.resolverSkipsAPreviousVersionLeftUnderTheCatalogName`.
- Memory gate for E4B: both platforms treat E4B as needing at least 10 GiB of total RAM (Android `RAM_THRESHOLD_E4B_BYTES` / `gemmaModelNeedsMoreMemory`, iOS `GGUFDownloadCatalog.ramThresholdE4BBytes` / `needsMoreMemory` on `ProcessInfo.processInfo.physicalMemory`) and show the same warning, "May be slow on this device — needs more memory", when the user downloads or chooses it on a smaller device; downloading stays allowed. On devices below 10 GiB, both platforms leave a completed E4B download installed but unselected (`LocalModelChoiceTest` and `GGUFDownloadCompletionTests`).
- Android also offers confirmed deletion of imported custom GGUF files. Apple’s Unload Model releases a resident GGUF model from memory and keeps the file installed. The 12B catalog option remains Mac-only.
- Deleting an installed catalog model from Settings (Android `MainViewModel.deleteDownloadedGemma` / `deleteInstalledGemma`): every row whose catalog file exists on disk, including a stale version that fails the size or SHA-256 check, shows a destructive Delete action that is disabled (not hidden) while that entry downloads, the local model is loading, or a local suggestion, rewrite or synonym request is in flight. A confirmation ("Delete <model>?" / "Frees <size on disk> on this device. You can download it again later.") precedes removal of the installed file, the partial download and its resume state; the saved-model entry and the verified-artifact marker go with them, and the row offers Download again. Every delete queues on the loader's `LocalModelOperationGate` mutex and runs non-cancellably, and while it runs (`gemmaDeletingModel`) that entry's download, use and select are refused and the local-model actions are disabled; a download whose integrity check ran across a delete of the same entry does not publish its selection, and saved-list and selection writes share one lock (a registration writes its selection only while it is still the selection), so an older queued write cannot restore a deleted entry or its selection; a failed download attempt refreshes the rows from disk. Deleting the selected model unloads it first, bumps the choice revision so a download finishing later does not re-select on its own, persists an explicit none that the next launch honours (no fallback to the first remaining model), and only then clears the selection, without choosing another model, so a failed step leaves a retry able to do both again; the assistant stays in its choose-a-local-model state. Bookkeeping follows the disk even after a partial failure, and a failed delete or persistence write reports inline on the download error row. Android unit-verified (`GemmaDownloadsTest`) and instrumented (`GemmaDeleteInstrumentedTest`, `SettingsModelDeleteUiTest`, `ModelDeleteUiTest`).

## Next-line suggestion prompt

- Whole Song Context defaults on: an unset preference reads as on and an explicitly saved off is kept (iOS `editor.useWholeSongContext` in UserDefaults, Android `editor_use_whole_song_context` in DataStore via `ProjectRepository.DEFAULT_USE_WHOLE_SONG_CONTEXT`). Because cloud sharing follows this setting, a first cloud suggestion now asks for whole-song consent. Unit-verified on both platforms (`SuggestionPromptGuidanceTests` / `EditorTogglePersistenceTest`).
- Complexity wording is byte-identical (`RhymeComplexity.promptHint`, `finetune/eval/prompts.py` `RHYME_COMPLEXITIES`) and reaches both the on-device and cloud prompts. Simple and Complex carry numeric, checkable targets; only Complex asks for wordplay: Simple "Each line must be 4 to 7 plain, everyday words. Prefer one-syllable end words. No wordplay."; Moderate (default) "Use a balanced vocabulary and natural, conversational phrasing. Keep the rhymes clear rather than clever."; Complex "Each line must be 8 to 12 words. End each line on a word of two or more syllables, or put an internal rhyme inside the line. Use vivid, specific, less common words and double meanings."
- The allowed end-word list is level-aware (`RhymeConstraint.candidateEndWords(..., complexity)` via `levelEndWords` on both apps, `scoring.candidate_end_words(..., complexity=)` via `level_end_words` in the eval): the relation's frequency-ranked candidates are, at Complex, stably partitioned so words of two or more syllables come first; at Simple, reduced to one-syllable words unless fewer than six exist, when the remaining words follow in their original order; at Moderate (the default for every caller that does not pass a level) left exactly as before. Syllables come from each platform's `ProsodyAnalyzer.analyzeWord` / `syllable_count_word` with the same dictionary. The level reaches the list on every suggestion path: Android `suggestionRhymeConstraint(..., complexity)` from `streamSuggestions` and the cloud prompt's own rebuild without whole-song context; iOS `rhymeConstraintBlock`/`rhymeConstraintWords(..., complexity:)` from `buildPrompt` and `buildLocalPrompt`; the eval's `run_eval.prepare_case`. The shared fixture `shared/fixtures/complexity-end-words-v1.json` (11 anchors x 3 relations x 3 levels, produced by `finetune/eval/complexity_end_words_fixture.py`) pins Android and the eval word for word; Apple checks Perfect on its bundled dictionary and tests Near and Slant at every level against the fixture in `RhymeConstraintTests.nearAndSlantMatchSharedLevels`. The eval's `scoring.find_rhymes` / `rhyme_relation` port the apps' exclusive perfect/near/slant pools and `rhymeRelation` (every pronunciation pair, songwriter order), so `ordered_candidates` draws Near and Slant from the relation's own pool and `rhyme_tier` returns 3 for slant, as the apps do. Simple only prefers one-syllable endings because its list falls back to longer words (anchors such as "arrival" and "river" have no one-syllable rhyme; "love" and "world" have four and five, under the six distinct endings the on-device rule asks for) and because chorus hook words are never filtered by the level. Chorus repeat (2nd+): Android and the eval put first-chorus end words that stand in the requested rhyme relation to the target first, verifying the relation directly (`ProsodyAnalyzer.rhymeRelation` on Android, `scoring.rhyme_relation` in the eval) rather than by membership in the 12-word list, then cut the merged list back to 12, so a hook the Complex or Simple ordering pushed past the cut is still promoted; iOS `rhymeConstraintWords` does the same (deduplicated, `ProsodyAnalyzer.rhymeRelation`, cut to `RhymeConstraint.candidateLimit`), so a non-rhyming or repeated hook is never listed (`chorusHooksArePromotedOnlyForTheirOwnRelation`). Neither reapplies the level after the merge, so hooks stay in front at every level.
- On-device prompt guidance is byte-identical: after the rhyme hint and constraint block comes "The writer is stuck on the next line and wants ideas to pick from, not a finished verse.", and the Rules list (after "Return only candidate lyric lines.") adds six-different-directions, "End each line on a different word from the allowed list." when the list has at least six distinct words (case-folded, so a later chorus that lists its hook word several times counts it once), "The allowed list has fewer than six words, so end words may repeat, but the six lines must still be six different ideas." when it has one to five, and "End each line on a different word." when no list is sent (`localEndWordRule`; unit-verified for 3- and 6-word lists and for repeated chorus end words), the raw-material/own-voice rule, the do-not-resolve rule and the stay-inside-the-song rule. The six-line count, format rules and parsers are unchanged. Cloud prompts are prose without a Rules list and ask for 12 candidates, so they only pick up the complexity wording. `finetune/eval/prompts.py` mirrors the Android builder.
- Context & Theme is independent of Whole Song Context: the field stays editable in both modes, and a non-empty theme is sent in every suggestion prompt (on-device "Theme: …", cloud "theme/context: …"), together with the full lyric when Whole Song Context is on. Only an empty theme falls back to "Infer from the lyrics." (on-device) or, in the cloud prompt, "Whole song context enabled; infer the theme from the full lyrics." / "No specific theme provided". The coupling came from `7fc6552` ("Keep context box fixed"), which disabled the field and replaced the theme whenever Whole Song Context was on; it was not a consent rule. Cloud consent is unchanged: the scope follows Whole Song Context only, and both scopes' disclosures already list the theme. Unit-verified on both (`themeIsSentWithWholeSongContext`). Because the field stays editable while a request runs, any theme change cancels in-flight AI work (suggestions, rewrite, synonyms, a pending consent prompt) and clears the shown suggestions and error, so results for the previous theme never land: Android `onThemeChanged` → `cancelEditorAIWork` (instrumented `changedContextRejectsLateResultsAndCancelsActiveWork`), iOS `theme.didSet` → `cancelEditorAIWork` (unit `themeEditDropsInFlightSuggestionsWithWholeSongContextOn`).
- On-device lyric window (`AIService.localLyricsContext` and `localLyricWindow` on both apps, Python `local_lyrics_context` / `local_lyric_window`): only lines up to the cursor line are used, never the lines after it. The cursor line is `NextLinePlacement.cursorLineIndex` (no cursor means the last line). With Whole Song Context on, those lines are windowed within 1,800 UTF-16 units (450 of them for the song's opening); with it off, only the cursor's stanza (from the line after the nearest blank line above the cursor, or from the nearest section header at or above it, which is kept) is windowed within 1,200 with no opening. Text within the budget after whitespace trimming is sent as is. Longer text keeps, in order: (1) the cursor's stanza, or if that is over the budget the line above the cursor and the cursor line, or else the cursor line alone; (2) the opening lines up to the opening allowance; (3) the lines above the kept stanza, nearest first, while they fit. Room for two marker lines is reserved, so the result never exceeds the budget; a skipped run that contains a lyric becomes one "[Lyrics trimmed for on-device speed]" line, and the result is whitespace-trimmed. A cursor line longer than the budget keeps its end (where the next line is inserted) after a marker, cut on UTF-16 units and never starting on a low surrogate. Section headers are bracketed lines with non-blank content or the bare labels verse, chorus, hook, bridge, pre-chorus, intro, outro, refrain and interlude with an optional number. Byte-identical output is proven by the shared fixture `shared/fixtures/local-lyric-window-v1.json` (a 300-line song with the cursor at the start, a middle lyric line, a middle blank line, the end and no cursor; a single 4,000-character line; a 3-line stanza whose middle line is 4,000 characters with the cursor on each line; and a line of 2,000 non-BMP emoji): Android, iOS (bundled byte-identical copy `Writers Block/Writers BlockTests/local-lyric-window-v1.json`) and the eval check all 22 cases, both apps sweep every cursor line of every fixture song against the budgets, and both check that the built prompt carries the window for the cursor.
- On-device suggestion prompt wording is byte-identical: the rhyme hint is `End every suggestion with a <perfect|near|slant> rhyme for: "<target line>".`, Whole Song Context on adds "Use the whole-song context for story arc, recurring images, hook language, speaker perspective, tone, and vocabulary.", and the cloud-only section-label directive ("Current section label: …") is not in the on-device prompt. A second chorus quotes the first chorus's first six lines cut to 320 UTF-16 units and promotes its hooks only when Whole Song Context is on (Android `chorusContext`, iOS `localChorusQuote`, Python `_chorus_context`; unit-verified in `localPromptMatchesTrainedWording` and `localPromptsExcludeUnsharedLyricsAndChorusHintsWhenContextIsOff`). With Whole Song Context on, Apple now passes first-chorus lines for verses and bridges too. Both apps exclude those chorus end words from the allowed endings in these sections.
- On-device rewrite prompt (iOS `buildGemmaRewritePrompt`, Android `buildLocalRewriteUserPrompt`, eval `build_rewrite_prompt`): "You are RhymeAI's on-device songwriting assistant.", a Task line, the section name and hint, Action and Instruction (the raw action instruction; a single-word Harder Rhyme asks for a stronger line-ending rhyme that keeps the selected word's sound), the lyrics context anchored at the selection's last line (`localRewriteLyricsContext`, same window and Whole Song Context rule as suggestions), the line containing the selected word for single words only, the selection, and the Rules (one replacement word, not the selection, the rejected words; or the passage's exact line count and, after an earlier rejected rewrite, up to four rejected rewrites, whitespace collapsed and cut to 96 units). Both apps deduplicate rejected words in insertion order (Apple `rewriteRejectKeys`). A single-word Harder Rhyme on a word inside a line fails before inference ("No safe rhyme. Select the line."); single-word output has quotes, labels and trailing punctuation stripped before the dictionary check ("Glow." is accepted) and is retried once with the rejected word added; a passage equal to the selection or an earlier rejected rewrite is refused. Output with control characters or markup is still refused. Unit-verified on iOS (`ggufSingleWordRewritePromptMatchesTheTrainedContract`, `ggufSingleWordRewriteAcceptsPunctuatedWordAndRetriesOnce`, `ggufHarderRhymeOnAnInternalWordFailsBeforeInference`, `ggufPassageRewriteRejectsARepeatedCandidateAndMarkup`). The Apple Intelligence rewrite path keeps its own prompt.
- On-device GGUF runtime: sampling is temperature 0.7, top-k 40, top-p 0.95, min-p 0.05 with a fresh seed per request on both apps (iOS `GGUFModelService.makeSampler`; the macOS 12B V7 model keeps greedy decoding with a 1.1 repeat penalty). Each request caps its output (suggestions 384 tokens, passage rewrites 256, single-word rewrites 64, synonyms 128), never past the context left, and stops on a turn marker spelled as text (`<turn|>`, `<end_of_turn>`, `<|turn>user`, `<start_of_turn>user`) without streaming any part of it (iOS `LocalStopSequenceBuffer`, Android `GenerationBoundary`). A response ended by the cap, a marker, the response-size limit or the context keeps the text it produced. iOS keeps the model's KV cache between requests and decodes only the prompt tokens after the prefix shared with the previous prompt (`cachePolicy` `reuse_kv_common_prefix_keep_model_resident`; full-size SWA cache, falling back to a clear when the cache cannot keep the prefix); Android reuses the common prefix in llama.cpp's completion with `swa_full = true` enabled in JNI (on-device Android memory delta awaits device measurement). When a prompt plus its output cap does not fit the 2,048-token context, both apps shrink optional context using the loaded model's tokenizer until it fits (iOS `fitGGUFPrompt` halves lyric, chorus, and Character-sliced theme budgets without re-centering the selected line; Android steps lyric budget down and then drops the chorus quote / trims the theme); the first level is the exact shared prompt on both.

- A running suggestion request survives the first autosave of a new song: the save only gives the draft its ID, so Android's context check treats a request captured with no project ID as current once that ID exists (`isCurrentAIContext`, instrumented `firstAutosaveOfANewSongKeepsTheRunningRequest`); iOS accommodates the first save through request IDs. Opening another song still invalidates through the revision counters.

## Rhyme context checks

- Android and iOS unit-verified that section headers do not consume rhyme-scheme positions, latest previous lyric lines with the same scheme letter become the rhyme target, current section detection reaches prompt shaping, and empty lyrics use the first active scheme letter. Android pure seam additionally verifies cursor clamping and empty-scheme fallback to `A`.
- Rhyme-scheme display row accounting and windowing are aligned across Apple (`RhymeSchemeRows.swift`) and Android (`RhymeSchemeDisplay.kt`): section headers and non-current blank/whitespace rows show no letter and consume no scheme position; the current blank/whitespace row shows `currentLetter` without consuming one (and renders "Next line goes here" when blank on both platforms); lyric rows advance and wrap through the scheme. Both platforms scope the preview to the active section around the current line and window it to one scheme cycle ending at the new line, widening by at most one earlier row when needed to keep the Target Line rhyme anchor visible (e.g. a single-occurrence letter in `ABCB` or `A`), filling remaining slots in the cycle with following lines near the stanza start, showing the section header only when the window starts at the section's first lyric, and showing only the header row when the cursor is on a header. Unit-verified on Apple (`RhymeSchemeRowsTests`, `NextLineRhymeContextTests`, iOS and macOS) and Android (`RhymeSchemeDisplayTest`, `NextLineRhymeContextTest`).
- `RhymeConstraint.lineEndWord` takes the last lexical word on both platforms (Android `wordPattern`, iOS `LyricRegex.word`), so an unspaced dash or hyphen (`day—night`, `day-night`) still ends on `night` instead of a word the dictionary cannot know. A trailing match that is only apostrophes (a closing straight or curly quote) is skipped on both platforms and in the eval's `line_end_word`, so `carry me home '` and `‘take me home,’` end on `home`. Unit-verified in Android `RhymeConstraintTest.lineEndWordStripsPunctuationQuotesAndDashes`, iOS `RhymeConstraintTests.lineEndWordStripsPunctuationAndQuotes` and the eval's `test_line_end_word_skips_a_closing_quote_like_the_apps`.

## Cloud backup parity checks

Android and the Apple app implement v4 Drive backup, restore, and archive
import and export. Native cross-platform Drive exchange remains unverified.
- One Liners use optional v4 arrays `oneLiners` and `trashedOneLiners`. Only
  trashed entries carry `trashedAt`. Both writers omit empty arrays, preserving
  `shared/fixtures/sync-manifest-v4.json`. Audio travels as `ol_<id>` on Drive
  and `one-liners/<fileName>` in ZIP archives. Restore checks byte count and
  SHA-256. Oversized takes (over 16 MiB) stay local and are reported while the
  words remain available for backup.
- `shared/fixtures/sync-manifest-v4-one-liners.json` pins the canonical UTF-8
  upload, including integer millisecond times, a text-only line, a take linked
  by `usedInProjectId` and a trashed line. Android `BackupManifestTest` checks
  the Apple bundle copy byte for byte. It and Apple `BackupCoreTests` decode
  the rows and require the same `manifestSha256` and exact bytes on re-encode.
- Android Backup lists songs kept aside for recovery. Writers can share a draft,
  restore it as a new song or dismiss it. The recordings needing attention
  section reports oversized recordings and offers “Keep separately” for files
  left under old names. Both platforms expose quarantined recordings here.

- Backup format (v4): Drive `appDataFolder` holds the plain manifest
  `rhymeai-manifest.json` and one raw file `rec_<recordingId>` per recording,
  uploaded with `appProperties` `id`, `projectId`, `fileName`, `sha256` and
  `bytes` (both platforms omit a `fileName` whose key plus value exceeds Drive's
  124-byte limit, which would fail the upload, and Android omits any other
  over-limit property too; the manifest stays authoritative). Manifest keys: `version` (4),
  `savedAt` (ISO-8601 UTC with milliseconds, `2026-10-22T21:00:05.123Z`),
  `savedByClientId`, `platform`, `projects`, `trashed` (project fields plus
  `trashedAt`), `recordings` (`id`, `projectId`, `fileName`, `bytes`, `sha256`,
  `uploadedAt`), `deletions`, optional One Liners arrays and `manifestSha256`. A recording's `fileName` is
  its display name (A36). A37 adds optional booleans, written only when true:
  `precedenceRepaired` on a song, a Trash entry's song or a recording (its
  `updatedAt` or `uploadedAt` is a first-seen repair) and `trashedAtRepaired` on
  a Trash entry; a manifest without repairs is byte-identical to one written
  before the flags existed. Every precedence time
  (`updatedAt`, `trashedAt`, `uploadedAt`, `deletedAt`) is an integer of epoch
  milliseconds; nothing is floored (A23). A song tombstone is `{projectId,
  fileName: null, deletedAt}`; a recording tombstone adds `recordingId` beside
  `fileName` (kept for display); a pre-v4 name-only recording tombstone has no
  `recordingId` and applies by project and file name. No passphrase, no
  client-side encryption; API keys never enter the manifest.
- Canonical form and hash: `manifestSha256` is the SHA-256 of the object
  without that key, serialised with keys sorted by Unicode code point, arrays
  in stored order, no whitespace, UTF-8, integers only, and escapes limited to
  `\"`, `\\`, `\n`, `\r`, `\t` and lowercase `\u00xx` for other control
  characters (non-ASCII is not escaped). The uploaded file may be pretty-printed.
  Readers refuse a hash mismatch ("Backup file is damaged; it was not merged.")
  and any `version` above 4, and never overwrite such a file. Pinned by
  `shared/fixtures/sync-manifest-v4.json` (`scripts/generate-sync-manifest-v4-fixture.py`,
  stdlib only, `--check`; its sample uses non-zero milliseconds in every
  precedence time); iOS reads the copy at
  `Writers Block/Writers BlockTests/sync-manifest-v4.json`, and Android
  `BackupManifestTest` fails if the copy is missing or differs.
- Recording identity (A21): every recording has a stable lowercase UUID, given
  when it is recorded, imported from audio, restored, imported from an archive
  or first seen. A pre-v4 entry's id is the name-based UUID (version 3, MD5) of
  `rhymeai-legacy-recording:<projectId>/<fileName>/<sha256>`, so every device
  derives the same one. Merge, tombstones, presence checks, restores and
  imports key on the id: a rename changes only the display name; a live and a
  Trash recording with the same name are two recordings with two records; two
  recordings may share a display name and nothing is renamed or replaced;
  byte-identical audio imported again after a deletion is a new recording with a
  new id and time, and the old id's tombstone still applies only to the old id.
- Stored precedence time (A20): each device keeps a record per recording id in
  DataStore beside the songs (`displayName`, `uploadedAt`, `sha256`, `bytes`,
  origin recorded/restored/imported/migrated, and where its bytes are now, live
  or in Trash). It is written when a take is recorded or imported from audio
  (that moment), restored or imported from an archive (the entry's own
  `uploadedAt`), and kept through renames, Trash and restore from Trash. A file
  with no record at its path, or whose bytes no longer match the record there,
  is a recording seen for the first time: it gets the derived pre-v4 id and is
  stamped once with its file time. Random ids are given only to new recordings
  and audio imports. Files sharing one pre-v4 identity (project, name and hash,
  such as a live copy and a Trash copy) are one recording with that one id on
  every device (A26). Each snapshot chooses one canonical copy among all copies
  present, recorded or new: a live copy, else the most recently trashed, then by
  path, so the choice does not depend on arrival order; it moves the record (id
  and time) to that copy, and the other copies move to `voice-memos-quarantine/`,
  which is never listed, adopted, backed up or deleted. An adopted file's time is
  the earliest file time among its copies seen for the first time (origin
  `adopted`); once stamped, a recording's time never follows a file time again,
  and a recorded, restored or imported recording keeps its stored time. Adoption is all or
  nothing: folders are listed and every entry's attributes read with calls that
  throw, so an unreadable file, an unlistable folder or a folder whose entries
  cannot be examined fails it, and Delete Forever, Trash expiry, Restore and
  Import that depend on it fail with nothing changed. Only confirmed absence counts
  as absence: reconciling an interrupted move, or dropping a record whose file is
  gone, throws on a file that cannot be examined and commits nothing, and records
  of songs outside a scan are kept unexamined. A backup (and an export) moves no
  file (A17). Its local writes are metadata (and the recovery store's kept songs): record stamping, finishing or
  undoing an interrupted move (reconciliation), the A32/A37 precedence repairs,
  and, after a verified manifest write, each held recording's display name as
  written (clearing a rename that was written). A duplicate copy stays where it
  is until launch, Restore or Import quarantines it, and a file still awaiting
  its A36 name is left out and counted ("N recordings still have their old file
  names and were left out…"; Export counts those in songs and in the Trash Bin:
  "N recordings with an old file name left out", and always adds that Trash Bin
  recordings, takes waiting to be saved and recordings set aside are never
  exported). It writes nothing to the file system: a claim left by an
  interrupted move stays, with its intent pending, until launch, Restore or
  Import reconciles it, and an empty file is never adopted as a recording. Rows
  without a path (from the first record store) are kept by identity until the
  scan that migrates their file, so a backup or export first loses nothing. It
  never touches restore staging.
  File times are otherwise never used as precedence.
- Local visibility (A28): after Restore or Import commits, a recording whose
  winning tombstone is now known here moves to quarantine and loses its record.
  The committed tombstones are the durable intent: if the move is interrupted or
  fails, it is retried at the next launch, Restore or Import, and until then the
  recordings and Trash lists hide every recording a known tombstone removes. The
  lists refresh when the tombstones change, playback refuses such a recording, and
  one that is playing stops. If the tombstones or records cannot be read, the
  lists show nothing and playback is refused (fails closed, A31). If the launch
  check (repair, migration, quarantine) fails, both the song's recordings and the
  Trash recordings show "could not be read" instead of an empty list, and opening
  either retries the check; when it succeeds both lists come back.
- Name-only tombstones (pre-v4): migration turns each into an id tombstone for
  the older recording it names and drops it. One that names no older entry
  removes only a recording whose id is the pre-v4 id of that name and the
  recording's own bytes, never a v4 recording that reuses the name.
- Song deletion and expiry first give every live and Trash file of the song a
  record (first-seen stamping), then commit the song's and each recording's
  tombstones in one write, a record whose file still awaits its A36 name
  included. A file left under its old name without a record of its bytes cannot
  be tombstoned, so the deletion stops (nothing changes) until migration can
  identify it.
- Empty recordings: a recording of zero bytes is refused everywhere (recording,
  audio import, manifest validation, archive import, Drive restore), and an empty
  file is never adopted as a recording.
- One id, one digest (A40), also between devices: a recording held here whose
  bytes differ from Drive's entry for its id is reported (as "not uploaded
  because Google Drive holds different audio") by Back up and Restore alike;
  Drive's entry and raw object stay, this device's audio stays, and neither is
  uploaded or downloaded over the other. Startup reconciles and adopts before its purge.
- Unfinished recordings (A22): the recorder writes into a staging folder; the
  take is moved into the song's folder, with its record, only when the recorder
  finishes it (`MediaRecorder.stop()` succeeds). A take whose stop fails is left
  unpublished and the user is told it was not saved. Snapshots never read
  staging, so a backup during recording never sees the take.
- Waiting takes (A27/A31): before recording starts, a `.take` marker with the
  take's id is written beside its staging file (if that fails, recording does not
  start); the finish and its time are recorded in it when the recorder stops, and
  a save or Retry uses that time as `uploadedAt`, never the retry time. The id in
  the marker is never replaced: a marker that cannot be read or is invalid makes
  the save fail and leaves the take waiting. A failed finish-marker write is a
  recoverable error (the take stays in staging), and a failure after the file has
  moved keeps the committed record intent. A take whose save fails stays in
  staging, survives process death and later recordings, and the song's
  recordings sheet shows "1 recording waiting to be saved" with Retry. A take
  whose finish was never recorded shows as "1 recording could not be saved";
  Retry saves it only if the recorder finalized it: its MPEG-4 index is intact,
  every sample its tables list lies inside the media data, and the extractor
  reads every sample to the end of the stream. Bytes that fail that are marked
  failed: Retry skips them, and the sheet keeps listing them ("1 recording did
  not finish") with Set aside, which moves their bytes to quarantine (kept,
  never deleted). A file that cannot be read right now stays waiting. A take
  whose marker cannot be read is never given an invented id: Retry says "A
  recording's save details can't be read, so it can't be saved yet. Its audio
  stays on this device." The `.waiting` marker of the build before take markers
  ("<id>\n<finish time>\n") is converted to a finished `.take` marker at launch.
  An import in staging carries a `<file>.import` ownership marker; one that no
  running import owns is set aside in quarantine at launch, and a staging file
  with no marker of any kind is kept and reported. A failed stop is recorded as failed. Retry finishes any interrupted
  save first and counts a take whose id is already published as saved.
- Metadata before publication (A24): restore, import, rename, move to Trash and
  restore from Trash write the record's intent (id, name, time, hash, size, new
  and old location) before the file moves, under one lock that snapshots also
  take. If the record cannot be written the operation fails and nothing moves;
  the UI says so (a finished take waits in staging, see A27). Every transition, deletion and moving snapshot (launch,
  Restore, Import) first finishes or undoes an interrupted move from its intent,
  so an interrupted move never yields a new id; a read-only snapshot (Back up,
  export) leaves an intent whose target is still an empty claim pending.
  A display name is metadata, validated as any non-empty text without NUL of at
  most 1024 UTF-8 bytes (separators, long names and names without an extension
  are allowed, A39) before its record is written; only file names, which are
  `<id>.<ext>`, are paths.
- Oversized recordings (A29): this device never lists a recording too large for
  it to move unless Drive's manifest already lists it, and then it only keeps
  that existing entry. Keeping an entry is not verifying it: the recording counts
  as backed up only when its raw Drive object is present with matching `sha256`
  and `bytes`; otherwise it is reported in the skipped count. Oversized
  recordings Drive lists that this device does not hold, live or in Trash, are
  counted once each, a Trash-held one Drive lists without its intact raw object
  counts as unpreserved, and tombstoned ones are deletions, not skips.
- Stable precedence (A32): before any merge compares or names anything, every
  song, trashed song and recording whose precedence time is missing (zero) gets
  the time this device first saw it, by identity, persisted locally
  (`first_seen_precedence_json`) and then written into the manifest; it never
  changes afterwards. Such a time is a repair (A37/A38): a tombstone, always a
  real time, beats it whatever the numbers, so an item whose time was unknown
  never outlives a deletion.
- Repair flags per time (A38): a song and a recording carry `precedenceRepaired`
  for their own time; a Trash entry carries two, `precedenceRepaired` for its
  song's `updatedAt` and `trashedAtRepaired` for its `trashedAt` (Android keeps
  them on `TrashedSongProject.project` and `TrashedSongProject.deletedAtRepaired`).
  Each comparison uses the flag of the time it compares (active versus Trash:
  the song's `updatedAt` against the Trash entry's `trashedAt`, each with its own
  flag). A tombstone is a real time: against an active song it compares with
  the song's `updatedAt`, against a Trash entry with its `trashedAt` only, and
  against a recording with its `uploadedAt`, each with its flag, so a repaired
  time always loses to a tombstone and a real one loses only to a newer
  tombstone (Android `SyncMerger.deletes`). When two Trash copies of one song
  merge, the Trash time and the song inside are settled independently, each by
  its own flag. Keys are written only when true. In a correctly hashed manifest an
  absent `updatedAt`, `trashedAt` or `uploadedAt` reads as unknown (0) and is
  repaired; a value of the wrong type is refused. A tombstone's `deletedAt`
  stays required and positive (A33).
- Repairs converge (A37): a time established that way is a repair and is marked
  (`precedenceRepaired`, `trashedAtRepaired`; Android keeps the flag on
  `SongProject`, `TrashedSongProject`, the manifest entry and the recording
  record). For one identity, a real time (an edit) beats any repair and clears
  the flag; of two repairs the smaller wins everywhere (manifest, local state and
  the first-seen map), so two replicas that repaired one time-less song at tA <
  tB both settle on tA and a tombstone between them wins. A Trash deadline is
  always recomputed from the repaired `trashedAt`, and Trash expiry repairs
  before it chooses anything (and again inside its deciding write), so a
  time-less Trash entry gets 30 days from first sight instead of expiring at once.
  A repair stays a repair through Restore, Import and export (the flag is
  published with the record). A real time from any input replaces a recording's
  local repair before anything is compared, so lists, playback and quarantine
  compare what the merge compares. Android applies this in
  `SyncMerger.supersedes` (songs, Trash, recordings and the active/Trash choice,
  where a tie keeps the Trash entry) and in `ProjectRepository.normalizePrecedence`.
- Valid tombstones first (A33): tombstones are validated where they are read
  (Android `ProjectRepository`'s deletion store runs `SyncDeletion.validate` on
  every entry; iOS validates at its store too), so a malformed one makes the
  deletion state unreadable. No adoption, reconciliation, move, quarantine or
  pending song-folder deletion happens unless that state is readable and valid,
  and the recordings lists show nothing and playback is refused otherwise.
- Recording files (A36): on disk every recording is `<recordingId>.<ext>`
  (lowercase UUID; `m4a` for the app's takes, the audio's own extension for
  imports) in the live, Trash, staging and quarantine folders, and
  `rec_<recordingId>` on Drive. The name the user sees is the record's
  `displayName`, carried as `fileName` in the manifest. A rename writes the record
  only and moves nothing, so it never stops playback. Two recordings may share a
  display name; nothing collides, nothing is allocated and no suffix is
  generated. Export is the only place a display name becomes a file name. The
  only moves are staging to live, live to and from Trash, live or Trash to
  quarantine, and the migration. Each follows the verified-transition procedure
  below (a journal or record intent with id, digest, length and claim token
  first; the target claimed with an exclusive create, because a rename would
  replace it and hard links are refused in app storage), so a file that appears
  at the target is never replaced; recovery removes only a file holding exactly
  its own claim. Journals of earlier builds (`<target>.migrate` beside a staging
  take: source, target, SHA-256, length; beside a quarantine copy: source,
  target, id, SHA-256, length) are read in full: the saved id must be the id the
  target is named by, and a journal that cannot be read in full or settled keeps
  every file in its folder where it is (reported) until it can.
  The name a backup writes for a recording it holds (live or in Trash) is its own
  when it was renamed here since its last write or Drive does not list it yet,
  otherwise the name in Drive's own entry (never one chosen by a precedence tie);
  a rename stays pending until its own name is the one written. Restore payloads
  are staged as `<id>.<ext>` too.
- Migration (A36), at every launch until done (idempotent): a file in the live
  or Trash folder not named by an id gets one, from its record at that path when
  the bytes match, else the A21 derived id, and is moved to `<id>.<ext>` in the
  same folder with its old name (a pre-A36 Trash name `<deletedAt>__<name>`
  gives the name and the Trash time) as its display name. Each move is journaled
  as a move intent, so a crash resumes from it. A file whose id name is taken by
  other bytes is left where it is and reported ("N older recording file(s) could
  not be renamed…"), and its record is kept unchanged so its identity, time and
  tombstone protection survive until the move can happen; migration deletes
  nothing. Rows written before A36 (`fileName`, claims, rename intents) are read
  as display names, and an old rename intent that never reached the file is
  undone to its old name. Waiting takes in staging move to `<id>.<ext>` with
  their markers in this order: journal, verify, move (no-replace), new marker,
  old marker removed, journal removed; a later launch finishes a journaled move
  whose target holds the journaled bytes (writing the marker from the old one)
  or redoes one whose source still does. Retry finds, inspects and marks a
  take under the recording lock, so migration cannot move it in between, and a
  take moved before its save is saved where it is now. Pre-A36 quarantine
  copies `<movedAt>__<name>` move to `<movedAt>/<id>.<ext>` through the same
  kind of journal (a kill after the claim is finished at the next launch). iOS
  performs the same migration.
- Path form (Android): records store paths relative to the canonical files
  folder, and every recording `File` (listings, records, playback, staging) is
  built on the canonical files folder (`RecordingFiles.fileAt`), because Android
  hands the app `/data/user/0/<package>`, a symlink to `/data/data/<package>`.
- Local folders (Android, under the app's files directory): `voice-memos/`
  (live), `voice-memos-trash/` (Trash time in the record), `voice-memos-staging/`
  (takes being recorded or waiting), `voice-memos-quarantine/<projectId>/<movedAt>/<id>.<ext>`
  (duplicates and deleted recordings, never deleted; a folder per move so two
  kept copies never collide).
- Take marker (Android): `<take>.take` beside the staging file, UTF-8 text with
  three lines: the recording id (lowercase UUID), the state (`recording`,
  `finished` or `failed`) and the finish time in epoch milliseconds (0 until
  finished). It is written once before recording starts and rewritten when the
  recorder stops.
- Take copy (Android): "The recording didn't finish, so it wasn't saved. Try
  recording again." (failed stop); "Couldn't save the recording. Free up storage,
  then tap Retry." (save failed, with Retry); in the recordings sheet "N
  recording(s) waiting to be saved" and "N recording(s) could not be saved" with
  Retry, and "N recording(s) did not finish" with Set aside.
- Precedence on every path (A32): Android also fixes missing times for each
  duplicate manifest before they are compared, for a conflicting read-back, for
  the restore offer's probe, and for this device's own state inside the
  transactional apply; an established time is stored in the local record, so an
  imported recording, its listing, playback and an export all use it. A v4 entry
  without `uploadedAt` reads as unknown (0) and gets its first-seen time; a
  malformed value is refused.
- Tombstone values (A33): a device always writes a positive deletion time. A
  tombstone read without one (absent, or 0) has an unknown time: it is never
  given the current time; it suspends only its own identity, on this device only
  (erratum to A33): it removes nothing (not even a repaired time), the recording
  it names is hidden and refused for playback with its bytes kept, the tombstone
  stays in this device's deletion state, and a later tombstone of the same
  identity with a valid time replaces it. It is never written anywhere shared:
  the Drive manifest and an export carry only tombstones with a valid time. Every other tombstone still applies. A negative time
  or a wrong type is malformed and makes the whole input unreadable. Duplicates of
  one identity count their newest deletion everywhere (Android collapses them at
  the store and in `SyncMerger.Tombstones`). A song tombstone has neither a
  recording id nor a file name; an id tombstone without a file name is a recording
  tombstone and never deletes a song.
- Intents and deletions (Android): undoing an interrupted move happens only when
  the bytes at the source still have the record's hash; other bytes there are
  adopted on their own and nothing is moved. Delete Forever of a recording writes
  its tombstone after adoption and deletes the bytes only if, under the recording
  lock, they are still that recording (`RecordingTransitions.deleteVerified`).
  After a song's deletion commits, its folders are cleaned under the recording
  lock (`RecordingTransitions.cleanUpDeletedSong`): every file is adopted and
  hashed, only recordings a winning tombstone removes are deleted, and any other
  bytes (a take finished after the deletion, a dropped-in file) are kept, so the
  song stays pending until they are dealt with. The decision is read under the
  repository lock and the cleanup runs outside it (lock order: recording lock,
  then repository).
  iOS stores digests in every move record (quarantine, Trash detach) and verifies
  them at replay.
- Takes of any size (Android) go through one journal: the `.take` marker (finish
  and time) and the publish intent are written before the move, Retry finishes an
  interrupted move, and a take counts as saved only when its file is in place with
  the recorded bytes.
- Ownership (Android): every move that relies on owning a file hashes it under the
  lock; size, modification time and the record row are never proof, so a
  same-length rewrite keeps its old time but not its old identity.
- Verified transitions (Android): every byte move (publish, Trash, restore from
  Trash, migration, quarantine, staging, parking and historical recovery) follows
  one procedure: a journal (`voice-memos-journal/<token>.move`: kind, id, source,
  destination, SHA-256, length, claim token) or the record's pending intent is
  written; playback of the id is stopped; an exclusive claim file
  ("rhymeai-claim\n<token>\n") is created at the destination and checked by
  content and file key; the source's digest and length are verified
  immediately before the rename; then the journal is cleared. Recovery removes
  only a file holding exactly its own claim, never an empty or unknown file.
  Expiry and Delete Forever of a recording are one locked operation: the record
  must still be in Trash with no pending intent and, for expiry, past its
  deadline at that moment; then the tombstone, the stop, the verify and the
  unlink happen under the same lock, so a restore cannot slip in between.
  Parked files from builds before A36 (`voice-memos-parking/<song>/<id>.<ext>`)
  return to their song at launch. Unreadable Trash file names, moves that
  cannot be finished and files left in place are reported after launch; the
  Trash Bin lists each unreadable Trash file by name and size (kept, never
  removed).
- New Song (Android): once the current draft is saved, the editor opens the new
  song at once; the stored selection is written afterwards, and only if nothing
  was typed meanwhile. A navigation asked for while a draft is being saved runs
  once that save is done (the latest one wins), saving the editor first again.
- A manifest or archive listing one recording id twice is refused before anything
  is applied. Restore and Import reconcile again right before their transactional
  apply and stop if that fails.
  iOS keeps an oversized journal (source and a completed flag) and finishes an
  interrupted move at retry.
- Import: both platforms find archive audio by recording id and verify it before
  writing it as `<id>.<ext>` with its display name; each recording that is
  damaged, missing from the archive or too large is counted once.
- Playback (A28): Android starts playback under the recording lock with a
  verified id (adopting a file seen for the first time), and every transition
  that moves bytes calls `RecordingTransitions.beforeBytesMove` under the same
  lock first, so playback stops before a Trash, restore, migration or quarantine
  move and no play can start in between; a rename moves nothing and playback
  continues. iOS stops playback through its `willMove` hook.
- Playback controls (known difference): on Android a playing recording's row
  shows elapsed / total under its name with a 2dp progress line, and Pause
  remembers the position so Play on the same recording resumes there
  (`VoiceMemoService.pausePlayback`, `resumePositionMs`; the row keeps the
  position while paused; closing the sheet, playing another recording, a byte
  move or the end of the take starts it over). iOS Pause still stops, and Play
  starts again from the beginning, with no progress shown.
- iOS specifics (round 6): recording tombstones by id live in the CloudKit
  record type `SyncRecordingDeletion` (`SyncDeletionRecord` keeps song and
  legacy name tombstones, without a recording id); iOS drops `claimedName` and
  adds `displayName` on its CloudKit `Recording` type (A36); `pending-moves.json` also records
  Trash-detach intents (id, source, destination) before the deciding save; and
  `oversized-recordings.json` records an oversized take's id, name and finish
  time before its move. The manifest's only additions are the optional A37
  repair flags; the shared fixture is unchanged and its `fileName` values read as
  display names.
- Merge rules: per project id the newest `updatedAt` wins; per recording id
  Drive's entry wins; per tombstone identity the newest `deletedAt` wins; a real
  time beats a repair and of two repairs the smaller wins (A37).
  Tombstones apply by timestamp (A38): a song tombstone removes an active song
  when its `deletedAt` is newer than the song's real `updatedAt`, and a Trash
  entry when newer than the entry's real `trashedAt` (the entry's own
  `updatedAt` never overrides a tombstone; never the larger of the two); a
  recording tombstone, or its song's, removes a recording when newer than its
  real `uploadedAt`. A tombstone is itself a real time, so it beats any repaired
  (first-seen) time whatever the numbers (A41). A song or recording with a real
  time newer than its tombstone survives and the tombstone is dropped. A song
  (active or in Trash) on this device that loses only because its time was a
  repair is not erased, from whichever input it came (this device, Drive, an
  archive): Back up, Restore and Import keep its content (with both repair flags
  and its Trash time) and recording ids in a local recovery store
  (`recovered_songs_json`) before the manifest or the local lists that held it are
  written, and read it back (a mismatch stops the run). Back up skips only a
  version this device still lists with the same content; any other version of
  the same id is kept, and report "1 song with an unknown date was
  removed by a deletion; a copy is kept on this device." The store is readable
  through `ProjectRepository.recoveredSongs` in Backup settings. It has no size
  bound and is excluded from archive exports. A song that loses with a real time is a genuine deletion.
  Recordings: on Restore and Import every recording a winning tombstone removes
  is moved to quarantine (kept), whatever its time; a local song deletion
  deletes a recording with a real time and quarantines one whose time was a
  repair. In Drive, a raw object is removed only for a real-time loser; a
  repaired loser's raw object stays (unlisted) and is reported ("1 deleted
  recording with an unknown date was kept in your Google Drive."). When a song tombstone removes a recording, that
  recording gets its own tombstone at the same time, and deleting a song
  (Delete Forever or Trash expiry) writes tombstones for every recording this
  device holds for it in the same write, so reviving the song cannot bring the
  deleted audio back (on this device, in later backups, or from an offline
  device holding the same recording). Exception: a recording that was never in
  any backup and never on the deleting device (for example one recorded on an
  offline device and not yet uploaded) has no id anyone could tombstone; if the
  song is revived before that device backs up, the recording is treated as new.
  Every merge (backup write, retry, pre-write refresh, restore, apply, import,
  migration) first gathers all inputs' songs, trash, recording entries (live,
  Trash and oversized ones too) and tombstones, then applies the timestamp rule
  once; recordings this device cannot upload (Trash, too large, older ones that
  could not move) shape tombstones but are listed only if Drive already lists
  them. A raw file counts as present only when its `appProperties` hash and size
  both match. One id has one digest and one length forever (A40): this device
  uploads its own bytes for an id only when Drive holds no object under it; an
  object with another digest, another length, or no metadata is never written
  over or replaced, and the recording is reported ("N recordings were not
  uploaded because Google Drive holds different audio for them."). Several raw objects under one `rec_<id>` name
  (after a race) are all candidates: a download tries the one whose
  `appProperties` match first, then the others, and uses the first whose bytes
  match the manifest's size and digest, whatever order Drive lists them in.
  Android never writes over a raw `rec_` object: any object already under the
  id, whether its digest or its size differs, is refused and reported, and
  both stay. After a verified manifest write, a raw object is deleted only
  when a winning tombstone covers its id and its `appProperties` digest and
  size match an entry gathered in that same run; it is deleted by Drive file
  id, never by name.
- Back up versus restore: Back up now and the automatic backup merge this device
  into Drive and change no songs or recordings here (reconciliation and the
  first-seen stamping above, and the songs kept aside in the recovery store, are
  their only local writes). Restore merges both ways, uploads local-only
  items, then downloads recordings this device does not hold (live or in Trash).
  Restore and import apply in one repository transaction that resolves the
  incoming inputs with the current songs, Trash, tombstones and recording records,
  so an edit saved while they run is kept and a song deleted meanwhile stays
  deleted only if its tombstone is newer than the incoming version (A25). A
  download whose SHA-256 or size does not match the manifest is discarded and
  counted; recordings over 16 MiB are skipped with a visible count. An
  interrupted restore leaves only complete recordings; its recovery (run only at
  the start of Restore and Import) deletes the staging folder, which holds only
  verified downloads. A staging folder from the encrypted-sync build may hold
  that build's binary restore journal (magic `0x5248594D`, version 1, entries of
  index, project id, file name and had-original) with copies of the originals
  it replaced (`backup-<n>.tmp`), with or without `restore-complete`. At launch
  each original that differs from what its file holds now is first moved,
  journaled and verified, into its song as "<name> (original).<ext>" (or
  "(original 2)", …; never replacing a file), where migration adopts it; only
  then does the folder go. A journal that cannot be read keeps the folder
  untouched and the launch reports "An interrupted restore from an older
  version could not be finished. Its files were kept." Android hard
  links are not used because SELinux forbids them in app storage.
- Lost updates between devices: just before writing, the manifest list is read
  again; if another device wrote since the backup read it, the backup merges that
  manifest first. Every write is then downloaded again and its hash compared with
  the one just written; a mismatch re-merges and retries, up to three times,
  then reports "Backup conflict, will retry" and backs off. Each retry gathers
  the fresh manifest with everything earlier attempts saw, including a
  conflicting read-back. Drive v3 exposes no file ETag, so no `If-Match` is sent.
  Duplicate manifests are merged and the newest is written. Both platforms keep
  the others and gather them on every run: another device may write one after
  this run listed it, and Drive has no conditional delete, so deleting it could
  lose that write. An older app version that still deletes them can lose such a
  write until every device runs a version that keeps them.
- Automatic backup: one 30 s debounce after any change to songs, trash,
  tombstones or recordings (recorded, saved, imported, renamed, deleted, trashed
  or restored, including recordings added by Import; a newly recorded memo starts
  the countdown on both platforms, A10) while connected, plus the
  background trigger when leaving the app (at most every 15 minutes unless a
  backup is pending); runs never overlap and a change during a run queues one
  more; after failures it retries at 1, 2, 4, 8 … minutes capped at one hour and
  resets on success (`BackupSchedulerTest`).
- Status model, same cases on both: `notConnected`, `connected(lastBackupAt?)`,
  `pending`, `backingUp`, `failed(reason, lastBackupAt?)` (Android also
  `paused(remoteSongCount)`; see Restore first for the iOS difference); Settings shows
  "Last backed up 2 min ago · Google Drive" or the failure reason with Retry.
- First-run restore: after Drive connects, or at launch when connected with an
  empty library, a manifest with at least one song offers "Restore your songs?"
  with Restore (merge) and Not now. Never automatic.
- Restore first and Recover an earlier backup, shared on both platforms:
  no automatic backup uploads while the restore offer waits for an answer, nor
  while the device has no songs (active or in Trash) and the manifest lists any
  (`BackupGate`); a library or Drive count that cannot be read never uploads. Not
  now leaves Drive untouched and keeps backup paused; Back up now in that state
  asks before merging Drive's songs with nothing. "Recover an earlier backup"
  lists the Drive revisions of every kept manifest file newest first, the 50
  newest plus every kept-forever one (marked Kept), by time and size without
  downloading them.
  Choosing one only asks for confirmation; on Recover that revision alone is
  marked `keepForever` (Drive serves an earlier blob revision only then; at most
  200 per file, a full set refuses with "Recover one of the versions marked
  Kept." and nothing is unpinned), downloaded and imported, and Drive sees no
  other write. A revision that lists the same recording id twice (including one
  recording under two songs) is refused whole as damaged. Before any take
  downloads, free space is checked (iOS: about twice the takes' total plus the
  largest take and 128 MiB; Android: the takes' total plus 128 MiB). The import
  skips a song whose id or recovered id is held here or in any current manifest
  (active or Trash, once the manifests are resolved, so a copy in a
  kept duplicate that a tombstone removes does not count) and adds every other song with its takes under recovered ids,
  UUID v3 of `writersblock-recovery/<file id>/<revision id>/<old id>` pinned by
  the shared vector `writersblock-recovery/f1/r1/song-1` →
  `3ec9dc72-4f40-37c0-a588-f62dc27d13de`, so a stopped recovery is finished by
  the next one of the same revision without duplicates. A tombstone with a known
  time naming a recovered song or take, here or in the backup (once
  resolved, so one a later edit defeated does not count), keeps it deleted;
  a recovered song's own tombstone decides first, so a deleted recovered song gets
  no takes even when an earlier run's copy is still on the device. A tombstone of
  unknown date also keeps a recovered item from being placed and is reported
  separately from confirmed deletions. Only a same-name raw object that is gone
  (404), too large or holds other bytes falls through to the next; any other
  failure or cancellation stops the run before anything is written. The next
  ordinary backup uploads what was added.
  Differences: Android saves the new songs first in one write, then publishes the
  takes from its own `.recording-recovery-` stage by staged-restore moves; iOS
  downloads every take to a temporary folder, attaches them through library
  staging, and saves the songs last in one save. Android shows the pause as
  `BackupStatus.Paused` ("Backup paused: this phone has no songs and Drive has N.
  Restore to continue."); iOS shows it as a failed status with Retry ("this
  device"). iOS also refuses a revision that lists a song id twice. Android notes
  that a deleted recovered song's copy already on the device stays local (the
  newer deletion keeps it out of the backup unless it is edited on the device
  afterwards), and that an unknown-date tombstone never wins the ordinary merge,
  so a copy an earlier partial recovery already placed can still be backed up
  beside it.
- Disconnect revokes the grant at `https://oauth2.googleapis.com/revoke`
  (Android with the current access token, then drops Play Services' cached
  token; iOS with the refresh token if available, otherwise the access token)
  and always clears local state. If revoke fails, the copy reads "Disconnected on this
  device, but Google still lists the app; remove it at
  myaccount.google.com/permissions." Backups stop while disconnected.
- Migration from the encrypted backup (`rhymeai-projects.json`, RAI3/RAI2/RAI1
  manifests, RAI1 recordings; PBKDF2-HMAC-SHA256 210,000 iterations, AES-256-GCM,
  header as AAD), read only, and never applied to this device: with a stored
  passphrase each backup decrypts it, uploads its recordings raw (in memory) and
  merges its songs into the Drive manifest. Android keeps the old files for
  older devices. On Android a deleted old recording needs no raw copy
  (its encrypted original stays). Every old
  recording entry, with its original time, is gathered with all observed
  tombstones before resolving, so a song revived past its tombstone keeps the
  old takes that tombstone covered deleted. The migration counts as done, and
  the passphrase is forgotten, only when the written manifest verifies, every
  old song not removed by a tombstone (an active one compared by its
  `updatedAt`, a Trash entry by its `trashedAt`, A38) is in it with the same
  content or a newer edit, and the required raw recordings match their hash and
  size. Android checks recordings that were not deleted, remembers the migrated
  version (file id and Drive version, falling back to modification time), and
  offers migration again for a newer version. Apple checks every old recording,
  including deleted ones, then removes the old manifest and the verified
  encrypted recording objects. Android's status reads
  "Your older encrypted backup was moved to the new format. Its files stay in
  your Google Drive." Older recordings keep their derived ids and original times;
  one that cannot move never stands in for another recording. Anything too
  large, unreadable or missing keeps the old backup, the
  passphrase and the "Migrate older encrypted backup…" row, and is reported ("2
  older recordings could not be moved; the older backup was kept."). Without a
  passphrase the old files stay untouched and the row asks for it. Android
  keeps it in memory and Apple can save it for an incomplete migration.
  If Drive needs consent first, Android resumes migration after it with the
  phrase kept in memory only (`BackupAction.Migrate`). No old file: forget any stored passphrase. The shared RAI vectors
  stay as decrypt tests (`SyncBlobCryptoTest`, `BackupServiceTest`).
  Passphrases are normalized as before (trim space/tab/CR/LF, at least 8
  printable ASCII characters).
- Export all songs / Import from file: one zip `WritersBlock-backup-<date>.zip`
  with `manifest.json` (v4), `songs/<title or id>.txt`, `songs/<id>.json` and
  `recordings/<projectId>/<archive name>` by the one A39 allocator: within a song,
  recordings are visited by precedence time, then id (byte-wise); each takes its
  display name with "/", "\\" and leading dots turned into "_", or when that is
  taken "<stem> 2<ext>", "<stem> 3<ext>", … (first free counter); "taken"
  compares names NFC-normalized, then with Unicode default lowercasing (Kotlin
  `lowercase(Locale.ROOT)`, Swift `lowercased()`, Python `str.lower()`; not full
  case folding, so "İ", "ı" and "i" stay distinct); nothing is reserved ahead of its turn; the
  extension is the text after the last dot only when it is 1–16 UTF-8 bytes and
  leaves a stem (otherwise the whole name is the stem); the stem is cut so stem +
  suffix + extension fits 240 UTF-8 bytes, never below one code point. Pinned by
  `shared/fixtures/archive-names-v1.json` (`scripts/generate-archive-names-fixture.py`,
  stdlib, `--check`); iOS keeps a byte-identical copy at
  `Writers Block/Writers BlockTests/archive-names-v1.json`, and Android
  `BackupArchiveTest` fails if the copy is missing or differs.
  Import finds each recording's audio by id through the manifest and this same
  allocation, never by name alone, and the names never feed back,
  through the system save sheet; import
  takes that zip or a bare v4 `manifest.json`, rejects any archive with a `..`,
  absolute, drive-letter or backslash path or an entry outside those three
  places, and merges, adding only missing recordings that match their hash
  (`BackupArchiveTest`).
- Certificate pinning: Android pins `www.googleapis.com` and
  `oauth2.googleapis.com` fail-closed (no expiration) to GTS Root R4 with GTS
  R1-R3 and the GlobalSign cross-sign anchor as backups (verified 2026-10-22);
  `CertPinningInstrumentedTest` also shows the set refuses a chain outside it
  with a pin-verification failure, while the same chain validates against the
  system CAs without pins.
  Play Services fetches the Drive token outside the app. iOS pins the same Drive
  hosts with ATS `NSPinnedDomains` plus an in-app SPKI check on the session.
- Apple only: iCloud status shows a reason (no iCloud
  account with Open Settings, restricted, local-only fallback, temporarily
  unavailable, on), and recordings sync through CloudKit as a SwiftData
  `Recording` model with external audio storage (`displayName`,
  `displayNameChanged`, `precedenceRepaired`), from which the Drive recordings
  list is built; a recording removed on another device moves to the recordings
  Trash under its id. Recording id tombstones use the separate
  `SyncRecordingDeletion` record type so older builds never see them. Existing
  Drive users stay connected after updating. The iOS recorder stages each take in
  a folder named by its id with a finished marker, checks the container with
  AVAssetReader before saving, and shows "N recordings waiting to be saved" with
  Retry. Recordings over 16 MiB stay local, are listed in
  `oversized-recordings.json` and counted in Settings. iOS Trash files named
  `<ms>__name` are migrated to their ids at launch. Android has no CloudKit
  equivalent; its songs and recordings are also in Android Auto Backup.
- Not yet verified: a live Drive round trip on either platform and a
  cross-platform restore.
- Drive HTTP error mapping: 401 mid-sync token renewal with one retry (forgetting stale cached tokens before retrying, and skipping retry once a restore has committed locally) plus re-auth fallback, 403/429 retry-later, 5xx server-error, and generic fallback buckets are aligned; neither platform echoes raw response bodies into user-facing text.
- Sign-in failures: Android surfaces the Play Services status (developer
  error, cancelled, closed without granting access, network, or "code N") in
  the Backup status; iOS shows
  "Could not connect Google Drive: …" with the web sign-in error's description
  (known difference).
- Trash retention: 30 days on both platforms
  (`TrashedSongProject.kt` / `TrashedSongProject.swift`).
- Prompt templates: section labels, rhyme-constraint blocks, rewrite action
  instructions, the on-device suggestion and rewrite prompts, and the Gemma
  chat template are byte-identical across platforms (iOS softens punch-up
  wording only on the Apple Intelligence local path due to on-device
  guardrails).
- Syllable coloring: identical two-toggle semantics — syllables on with rhyme
  highlight off tints whole words semibold; with rhyme highlight on, syllable
  color moves to the underline.

## Rhyme match highlight

- The Target Line's last word and each suggestion card's last word are drawn in the violet rhyme family colour (`#6D28D9` Ink/Paper, `#C4B5FD` Graphite; Android `rhymeMatchColor` = `rhymePalette(isDark)[4]`, iOS `analysisRhymeHexValues[4]`), semibold and underlined, on both platforms, gated by the rhyme highlight setting. Known difference: the iOS underline is at 60% alpha, the Android underline is the full colour (Compose `SpanStyle` has no separate underline colour). Android unit-verified in `RhymeMatchTextTest`.

## Rewrite highlight

- Pending-rewrite and loading highlight: both platforms tint the selected lyric with the appearance's selection colour and a 1px strong-outline border (6pt/6dp rounded rect per line) while a rewrite is pending or under review, and swap to the error colour on failure. While a rewrite request (Harder Rhyme, Pump Up, etc.) is actively in flight, both platforms animate a **Gradient Floor** loading glow inside each selected line's box (`#0073FF` floor → `#FF0055` mid → `#FF7700` crest, two counter-drifting/morphing blurred lobes over a 3.0 s loop; Android AGSL `RuntimeShader` on API 33+ with Canvas radial-gradient fallback on API 26–32 behind the text; iOS CoreGraphics behind the text on `CADisplayLink`; macOS CoreGraphics translucent overlay on a 60 Hz timer), freezing on a calm static frame (`progress = 0.22`) with no ticking clock under Reduce Motion / animations disabled. Unit-verified on iOS/macOS (`RewriteGradientFloorTests`) and Android (`RewriteLoadingHighlightTest`).

## Suggestion loading motion

- Placeholders while suggestions stream: both platforms open one ghost slot when a request starts; each arriving line takes the ghost's slot with a 260ms cross-fade in place on the standard curve, the ghost fading out as the card fades in with no travel, and the next ghost opens below it while the request is still writing, so one ghost shows at a time, and the ghost still waiting leaves on the 160ms dismiss tier on the exit curve when the stream ends or is stopped, the whole section too when no line came (`SuggestionPlaceholderMotion` / `SuggestionInkLineMotion` `placeholderCount` and `slotCount`, unit-verified in `SuggestionPlaceholderMotionTest` and `SuggestionInkLineMotionTests`). Ghosts are held to the card's size by hidden text in the card's own fonts and the card's action layout, so they follow Dynamic Type and the Android font scale; the scribble is centred over the hidden line without sizing it, so a one-line card lands without moving the list. On both, each ghost scribbles two lines in the appearance's placeholder ink: the 34pt/dp wave, 10pt/dp tall, 1.6pt/dp round stroke, the last wave cut at the line's end, the second line 60% of the first's width, drawn tip first with the first line over 63% of a 1.3s write and the second after it, a 350ms hold, then a wipe and again, each ghost on its own clock (`lineProgress` and the wave points, unit-verified on both). When a request ends by itself with at least one line and no error (not on Stop, and not on a cancel from an edit or settings change mid-stream; Android counts these in `MainViewModel.suggestionRunsCompleted`), the Stop spinner bursts into fourteen dots of the on-surface ink over 480ms on an ease-out cubic, reaching 44pt/dp, with a collapsing 6pt/dp blot (`InkBurstMotion` on both, unit-verified in `InkBurstMotionTest` and `InkBurstMotionTests`). Both show a "Writing…" caption beside the heading; Android reads it as a polite live region, iOS announces "Writing suggestions". The primary button's label cross-fades on the 260ms state tier on both when it changes (Suggest Next Line and Stop; Android also Set up model). Reopening the panel or rotating mid-request shows the slots as they are instead of replaying their arrival. iOS Reduce Motion and an Android system animator scale of 0 both hold one scribble frame, the first line drawn and the second 60% along, skip the burst, and snap slot changes. Debug builds can hold and replay this state with no key, request or model through a scripted stream (iOS launch arguments `--ui-test-in-memory-store --ui-test-scripted-suggestions`, driven by `SuggestionLoadingUITests`; Android intent extra `com.rhymeai.app.SCRIPTED_SUGGESTIONS`, documented on `ScriptedSuggestionStream`). Android was checked frame by frame on an emulator at both animator scales; the iOS visual check is pending.
- Editing lyrics, inserting a suggestion, changing the rhyme options or changing the selection cancels an in-flight suggestion on both platforms. Extending a selection without moving its start also cancels it (Apple `CloudPrivacyFlowTests.growingASelectionFromTheSameStartCancelsTheRequest`). Android clears listed lines while Apple retains them as it does for Stop.

## Editor and library motion ("More life" board)

Six small touches from the owner's "More life" board, on the DESIGN.md ladder (160 dismiss, 260 state, 420 settle; springs as named) with no new colour, shadow, glass or stagger. iOS is landed; Android implements the same board in parallel, so each line names the behaviour both must match. Every iOS animation goes through `rhymeAnimation` / `withRhymeAnimation` and degrades to the instant state under Reduce Motion; Android follows the system animator scale.

- Song open: the writing column (title, count line, lyrics) is keyed by an open token that `newProject` and `loadProject` refresh (iOS `EditorViewModel.editorOpen`); the outgoing page leaves on 160 dismiss and the incoming one arrives on 260 state, opacity only, no travel. An unsaved song's first autosave keeps its token, so it does not re-fade. Cursor and scroll restore run as before, and a focused lyrics editor keeps its focus across the open. Reduce Motion: one-frame swap. iOS `EditorOpenTokenTests` pins the token rule (a distinct token per open, including the same song reopened and New Song twice; none on the first autosave); the cross-fade itself, its durations and the scroll restore are checked by eye and by `testLongDraftRestoresVisibleScrollAndCaretWhenSwitchingSongs`, not by a unit test.
- New Song: after `newProject` the title field takes focus once the drawer or Song Library has left (160ms), so the caret is in the title and the keyboard rises; opening a saved song keeps its restored cursor. No motion token. iOS UI-verified in `Writers_BlockUITests.testNewSongFocusesTheTitleFieldAndOpeningASongDoesNot`.
- Restore from Trash: the restored rows fade out on 160 dismiss while the rows below close the gap on the standard spring (iOS `Motion.presentation`, Android `standardSpring()`), and the drawer's toast confirms it: "Restored “title”" with an Open action for one song, "3 songs restored" with none for several, a checkmark in the success colour at the save indicator's 80%, text in primary ink; the toast enters on 260 state and leaves after 4s on 160 as the drawer's other toasts do. Reduce Motion: rows and toast appear and disappear in one frame. iOS `restoreTrashedProject` returns the restored song for Open (`TrashLifecycleTests`); UI-verified in `testMovingSongToTrashShowsFullPageTrashBinAndActions`.
- Use line: the insertion highlight (primary 12% fill, 45% border, 6pt radius) holds 2.0s on both platforms, then fades to 0 on the settle tier (iOS spring response 0.42, damping 0.80 on the overlay's alpha; Android `settleSpring()` on the highlight alpha) instead of clearing in one frame. The ghost, scribble, ink burst, violet rhyme match, rewrite highlight, toast and Undo are unchanged. Reduce Motion: one-frame clear. iOS `InsertionHighlightFadeTests` pins the 2.0s hold constant, that only a cleared insertion mark fades, that the clear takes the transaction's own animation and none when animations are disabled, and, through the overlay's injectable fade driver, that the mark stays drawn until the fade completes, is removed after it, and that a replacement survives the old fade's completion; the editor's hold task, its transaction wiring and the on-screen opacity curve are not unit-tested.
- Backup status: the Settings row's text and glyph cross-fade in place on 260 state; while it reads "Last backed up just now" (under 60s) the checkmark is the success colour at 80%, and at the next 30s refresh after the minute the glyph returns to secondary ink; the arrows rotate while a backup runs (iOS 18 `symbolEffect(.rotate)`, off under Reduce Motion). Android's progress indicator leaves on 160; iOS has none in that row. Copy, refresh cadence, error colour and row height are unchanged. Reduce Motion: one-frame swap, the colour still applies. iOS `BackupStatusGlyphTests` pins the glyph colour per status, the 80% opacity and the 60s boundary, each on Ink, Paper and Graphite; the cross-fade is checked by eye.
- Empty states: the drawer, recordings and Trash glyphs draw in the appearance's secondary ink at 100% (no system grey), with a title and one caption line naming the next action: "No saved songs yet." / "Create New Song starts a blank page."; "No recordings yet." / "Tap the mic in the editor to record a voice memo."; Trash keeps "Deleted songs stay here for 30 days.". When a list empties under the writer the state fades in on 260 state, opacity only; a tab switch stays instant. Search empty states keep their copy. Reduce Motion: appears in one frame.

## Assistant spacing

- Both Assistant panels and their suggestion and ghost cards are spaced on the same 8/13/21/34/55 rhythm ladder (Android `DesignTokens.Rhythm` in `AssistantPanel`, `SuggestionCard` and `SuggestionPlaceholderCard`; iOS applies the same five steps through `RhymeAITokens.Rhythm` in `AssistantPanelView`, `SuggestionCardView` and `SuggestionPlaceholderCardView`) with the same meaning per step: 8 within a control, 13 heading to its caption or control and between the scribble lines, 21 card padding and between cards, 34 between panel sections and at the panel's side edges, 55 primary (Android: 55dp above the primary button; iOS: a 55pt minimum button height with 8pt bar padding). DESIGN.md (Layout, Assistant panel rhythm) has the full mapping and the values that stay off the ladder.

## Regular-width layout

- iOS: on a regular width (iPad) the inline assistant column and the songs drawer both take 38.2% of the window with a 380pt floor (`RhymeAITokens.Layout.sideColumnWidth(for:)`; 380pt portrait, 456–462pt landscape on the 11-inch), the drawer as a leading side panel over a scrim, and the Trash screen keeps a centred 740pt column. Regular-width windows narrower than 760pt (Split View 1/2, small Stage Manager or windowed-app windows) drop the inline assistant column and open the assistant as the full-screen bottom panel, as on a compact width. The Word Inspector opens as a centred form sheet on a regular width and keeps its medium/large detents on a compact width.
- Android: the songs drawer fills windows below 720dp. At 720dp and above it is a leading side panel that takes 38.2% of the window with a 360dp floor, a dismissible scrim, and a trailing hairline in Graphite. Create New Song and One Liners scroll with the songs. Import and Trash stay above the navigation inset. Below 760dp, Trash fills the window and the Assistant opens from the bottom with content capped at 584dp. At 760dp and above, Trash centres its content at a maximum width of 740dp and the Assistant sits beside the editor at 38.2% of the window width, with a 380dp minimum.

## Small motion touches

- Six settles from the "More life" board, built on Android (`feat/android-more-life`) with iOS implementing the same board in parallel; durations and copy are the parity contract, the mechanics differ by platform. Song open: the writing column fades, the old song out over 160ms on the exit curve and the new one in over 260ms on the standard curve, opacity only, cursor and scroll restored first. Known difference: Android runs the two in sequence (`MainViewModel.openingSong` holds every open, New Song, template and import for the dismiss tier at the system animator scale while the column fades out and the editor drops keystrokes, then `openRevision`, bumped by those four but not by a first autosave, starts the fade-in; an open that fails brings the column back), while iOS keys the column by an open token with an opacity transition, so its two fades overlap. New Song focuses the title only for the open it produced (`newSongOpenRevision`), so Welcome → Continue after a New Song does not raise the keyboard. Welcome ↔ editor: Android fades on the 140ms page tier (`RhymeNavGraph`), iOS on the 260ms state tier (pre-existing difference, unchanged). New Song: both put the caret in the title and raise the system keyboard once the blank page is up (Android `MainViewModel.newSongRevision` → `FocusRequester`; opening an existing song keeps its restored cursor). Restore from Trash: the row fades out on the dismiss tier and the rows below close on the standard spring (Android `animateItem`); the confirmation copy is "Restored “<title>”" with an Open action for one song and "N songs restored" with none, shown for 4 s in the drawer's existing snackbar (Android, Material shape) or toast (iOS); Android also animates the Trash's recordings rows the same way. Use line: the insertion highlight holds 2.0 s on both (Android was 1.8 s), then fades on the settle spring (Android `settleSpring`, damping 0.80, low stiffness; iOS response 0.42, damping 0.80); Android fades its 12% ink fill, which is all its insertion mark draws, while iOS fades fill and border. Backup status: text and glyph cross-fade in place, in over 260ms and out over 160ms, the progress indicator leaving on 160ms; while the line reads "just now" a checkmark in the success colour at 80% precedes the text, which stays in ink (Android had no glyph before and shows the check only in that state). Empty states: glyph in secondary ink at 100%, title, and the shared captions "Create New Song starts a blank page." / "Tap the mic in the editor to record a voice memo." / "Deleted songs stay here for 30 days."; a list that empties under the writer fades its empty state in over 260ms. Known difference: Android keeps its titles ("No saved songs yet.", "No recordings yet.", "No songs in the Trash Bin.") where iOS uses the system "No Songs in Trash". Reduced motion: Android gates every one of these on `LocalAnimationsEnabled` (one-frame swap, rows and states in one frame, colour and captions unchanged); iOS goes through `rhymeAnimation` (nil under Reduce Motion). Android verified in `SongOpenSettleUiTest`, `TrashRestoreMotionUiTest` and `BackupSectionUiTest` (each with an animations-off variant); iOS verification pending its PR.

## Dominant hand setting

- Settings → Editor → "Dominant hand: Left / Right", persisted (default Right). The control lists Left then Right and keeps that physical order in right-to-left layouts (Android `LayoutDirection.Ltr`, iOS `.leftToRight` on that control only); stored values stay "left" / "right". Right keeps the floating chrome on the trailing edge; Left mirrors it to the physical left edge in every locale, including right-to-left layouts: the round button (mic, Type) outermost and the wide pill (UnBlock, Record) inside, for the editor's mic + UnBlock and One Liners' Type + Record, with the editor cluster's paddings (Android 21dp side, 34dp above the safe area, 8dp gap; iOS 20pt side and bottom, 12pt gap). Recording preserves the widths of both controls. The One Liners cluster takes the editor cluster's shape. iPad follows the same rule; toolbar, drawer, welcome cards, rewrite bar and assistant sheet do not move. Text that belongs to the chrome follows the hand to the same physical edge: the editor's word and syllable counts (Android `chromeTextAlign`, iOS `DominantHand.textEdge(in:)`), and iOS's One Liners footer caption; the Mac keeps its counts leading. Known layout difference: that caption ("Swipe right to send to a song, left to trash. Used lines stay.") sits at the top under the search field on Android, so it stays leading there, and under Record and Type on iOS, where it follows the hand. Lyrics clear the cluster through the existing bottom rest space (Android `editorTrailingScrollSpace`, iOS the writing column's `editorBottomRest + floatingActionClearance` spacer) and the caret follow, which keeps the line being written above the cluster; the cluster spans the bottom band on either hand, so the clearance is the same height for both and does not move with the hand. Mid-song, lyrics still scroll beneath the floating cluster (no opaque band), as before. Android: landed on main (`ProjectRepository.dominantHandFlow`; `chromeEdge` / `chromeEdgePadding` place it physically), unit-verified round trip and unknown-value fallback in `ProjectRepositoryTest`, bounds-verified for both hands on both screens plus Settings switching in `DominantHandUiTest` (which also checks the counts' edge per hand, Left reading before Right in Settings, and a left-handed song's last line resting above the cluster). iOS: `DominantHand` with `@AppStorage` and `usesLeadingEdge(in:)` (hand XOR right-to-left), unit-verified in `DominantHandTests` (round trip, default, fallback, Left-then-Right order, side and text-edge resolution in both layout directions) and `DominantHandUITests` (both hands and the counts' side, right-to-left launches, Settings switching with Left before Right in both layout directions, left-handed recording controls stay on screen, a left-handed song's last line resting above the cluster); checked by eye on the iOS 26.5 simulator in Ink. On Mac the editor controls stay at the trailing edge of the bottom inset, with no Dominant hand setting.

## Mac

The native Mac app (branch `feat/macos-native`) shares the iOS views, view model and services; DESIGN.md (Mac) has its layout decisions. Status states: **exercised** (driven in the running Mac app), **exercised by running** (run for real on the Mac, in the app or its unit-test host, without real clicks or keystrokes), **built, not exercised** (compiles and has unit tests or renders, but nobody has driven it with real clicks or keystrokes), **never run** (no Mac run of any kind), **omitted** (with the reason). As of this writing nothing on the Mac has been driven by real clicks or keystrokes; the only Mac evidence is launch arguments (`Support/UITestFlags.swift`), links sent with `open -g`, the macOS unit-test scheme "Writers Block macOS Tests", and window renders.

- Window, sidebar, editor, Assistant inspector, toolbar, menu bar commands: built, not exercised. Rendered from launch arguments in all three appearances, with a seeded song, the Assistant open and the empty state; command enablement is unit-tested (`MacCommandState`, including Suggest waiting for a ready local model, rewrites refusing a spaces-only selection, Cancel Generation only while a rewrite is still loading, and Song › Insert Section). Cancel Generation keeps a finished rewrite preview, File › Save that cannot save sets the Couldn't Save reason, and the quit decision after a failed save (Try Again, Don't Quit, Quit Anyway) are unit-tested against a real library (`MacWorkspaceLibraryTests`); the alerts themselves have not been seen. Song › Stop Recording, the toolbar's Save Failed retry and the denied-microphone alert are built, not exercised, and have no unit test. Window close and quit (`applicationShouldTerminate`) fire the open song's waiting autosave now through the autosave's own code, skipping one scheduled while another song was open, and write nothing when none is waiting, so a newer stored copy is not overwritten then; a last save that had failed is reported (the quit alert or the window-close alert), and only Try Again writes again (unit-tested in `PendingEditSaveTests`, shared with iOS); the window-close alert and a real ⌘Q are not exercised. Moving to the background, switching songs, New Song, templates and import save as on iOS main, which still writes the editor's words over a newer synced copy.
- Lyric editor (`NSTextView`) with rhyme and syllable colours, right-click rewrites and Word Inspector: built, not exercised. Colours rendered; the right-click item rules are unit-tested (`LyricsContextMenuItem`, including a click just after the selection counting as outside it). Edit › Undo's routing to the lyric history is unit-tested against a real view model, on the text view built by `makeNSView`'s own factory (`LyricsUndoRoutingTests`).
- Settings window (General, AI & Models, Backup, Editor): built, not exercised. Each tab rendered; General shows the Appearance card at full width and the menu bar checkbox in its own card, and AI & Models shows the E2B, E4B and 12B rows with their Download chips. Keys saving on Return, focus loss, tab change and window close is code-read only, as are the save error shown on every tab and the alert when the window closes with a key unsaved. Saving writes only keys the writer changed (code-read only).
- One Liners (list, right-click menu, Delete, Type sheet, Record and Type buttons on the title row) and the menu bar "Catch a One Liner": built, not exercised. Rendered empty and with the Type sheet.
- Trash, templates, song import and drag-and-drop routing: built, not exercised. Drop routing is unit-tested (`MacDropRoute`), including several song files dropped at once. Sidebar rows are identified by the stored row, not the song id: the view model records which row the editor was loaded from, the sidebar highlights that row (none when the search hides it), and clicking or right-click Open on any other row, including another copy under the same id, opens it; a refused open can be retried. Delete acts only on a selected row the search shows (`MacSongSidebarTests`), and the row's Open acts only once that song is the open one (`MacOpenSongTests`). The row's right-click menu has no Export; File › Export exports the open song. Several song files dropped at once report how many imported and which failed (`MacWorkspaceLibraryTests`). Move to Trash on a song stored as two copies under one id deletes both and keeps only the moved copy in Trash, as on iOS main.
- TXT and PDF export: built, not exercised in the app. The PDF renderer's AppKit path passes the shared `LyricsExporterTests` on macOS; the save panel has not been opened. A PDF that renders empty is now refused rather than saved (code-read only; the failure cannot be forced in a test).
- Voice memo recording, One Liner recording and on-device speech transcription: never run with a microphone. No microphone or speech permission has been requested on the Mac. One Liner recording now writes mono or stereo AAC at 44.1 or 48 kHz from any input (`OneLinerTakeWriter`); its conversion is unit-tested with synthetic 18-channel 96 kHz and mono 48 kHz buffers (`OneLinerTakeWriterTests`). An input of more than two channels is summed to mono and limited to full scale, so a microphone on any one input keeps its level (unit-tested with the tone on input 5 of 18 only); several loud inputs at once are hard-limited, not wrapped. The converter's buffered tail is written when a take stops; a tail that fails to write (including a failed buffer allocation) keeps the take recorded so far and shows a warning that its end may be cut off, which the background and interruption notices do not replace (code-read only). Voice memos use `AVAudioRecorder` with fixed mono 44.1 kHz AAC settings, which encodes from whatever the hardware gives, so they did not need the same change (code-read only).
- Local inference (GGUF) with the 12B v7: exercised by running, in the macOS unit-test host through `AIService` (not in the editor). With the model file copied into the test container, the app's install check verified it, all 49 layers loaded on Metal, and six suggestions came back, each ending on the allowed rhyme list, at about 35 tokens per second, with no network socket open.
- Local model download, and the Mac-only 12B download option: never run. Apple Foundation Models has only been seen reporting "Loading model" in a render. A catalog model file whose size is not the catalog's (a truncated copy) is never the model Suggest runs on; a full-size model is used meanwhile and the writer's choice stays persisted (`GGUFDownloadCompletionTests`, shared with iOS; one size check, no digest).
- Google Drive backup sign-in, backup and restore: never run (the test build has no OAuth client ID configured).
- Cloud providers (Gemini, OpenAI, Claude): never run on the Mac.
- `writersblock://one-liners/...` links: `open` and `type` exercised by running, sent with `open -g` both while the app was running and to launch it. Each time the app kept exactly one main window and reached the link's action (One Liners shown; for `type`, the New one liner sheet over it). `record` has not been sent.
- iCloud sync of songs and recordings: never run on the Mac.
- macOS embeds `OneLinersWidget` for the Desktop and Notification Center alongside the menu bar capture action.
- Omitted: One Liner and Voice Memo Live Activities and their Stop intents (ActivityKit is iOS only), the iOS Control Center control, haptics (no Mac counterpart), audio-session interruption handling (`AVAudioSession` is iOS only), the editor's floating UnBlock and mic (the toolbar's Assistant and Recordings buttons and the Song menu replace them), One Liners' floating Record and Type (title-row buttons replace them), and so the Dominant hand setting, which only places those floating clusters.

## Cross-platform UI/UX consistency (2026-12-08)

- Aligned lyric selection contrast on Android and macOS (`#E9E1CF` on Paper, `#EDEDE7` on Ink, `#41413D` on Graphite; iOS uses UIKit's `caret`-derived selection tint while pending rewrites draw `selectionTint` at 45%), darkened light emerald to `#056D4E` on Syllable Guide and Rhyme Families swatches while keeping `#047857` success status green, and hardened Graphite card/outline tiers (`AppAppearance.swift`, `Color.kt`, `Theme.kt`, `DESIGN.md`).
- Aligned Assistant, Beat Grid, and suggestion chrome across Android, iOS, and macOS: monochrome neutral tier/syllable badges (`Hook` capitalization, tier-before-count ordering), wrapped rewrite-review bar actions, unified panel section headers, `"N syl · M.m beats"` Beat Grid labels on both iOS and Android, matching `"Rhyme Families"` / `"Syllable Guide"` toggles across Settings and macOS menus/toolbar, and shared 12-color Rhyme Families copy (`SuggestionCard.kt`, `SuggestionCardView.swift`, `BeatGridPreview.kt`, `BeatGridPreviewView.swift`, `AssistantPanelHelpView.swift`, `MacAppCommands.swift`, `MacWorkspaceView.swift`).
- Aligned Settings safety and accessibility: pinned unsaved-key reminder, confirmation on Close/Back with unsaved keys, separate switch and help buttons, `AI & Models` / `Backup` disclosure semantics (`Role.Button`), preserved typed drafts across local-model install (`AISettingsDraft`), and live `.preferredColorScheme` updates inside presented iOS `SettingsView` sheets (`SettingsDialog.kt`, `SettingsView.swift`).
- Aligned Trash, Templates, One Liners, and active-recording routing: `Restore` primary fill vs `Delete Forever` secondary error button on `surface` (`>= 4.5:1` contrast, vertical stacking at Android `fontScale >= 1.5f`), `"Song Templates"` template-sheet headings across iOS (`TemplatesView.swift`), Android (`TemplatesDialog.kt` with `heading()` semantics, `strings.xml`), and UI tests (`Writers_BlockUITests`, `TemplatesSheetUiTest`, `PageTransitionUiTest`), `"Used lines stay."` in One Liners swipe hint with `"Send to Song"` and `"Word Inspector"` title casing, and bounded active-song snackbar/toast dismissal (`TrashBinView.swift`, `ProjectsDialog.kt`, `FloatingMicButton.swift`, `EditorView.swift`, `EditorScreen.kt`, `OneLinersScreen.kt`, `WordInspectorSheet.kt`).
- Verification:
  - Android (`./gradlew :app:assembleDebug :app:compileDebugAndroidTestKotlin :app:testDebugUnitTest :app:lintDebug` after final Kotlin edit): passed (`871` JVM unit tests: `863` passed, `8` skipped, `0` failures; `:app:lintDebug` passed with `0` errors; `app-debug.apk` built). Targeted instrumentation on `Pixel_10_Pro_XL_Android_17_API_37_2` (`emulator-5554`): `PageTransitionUiTest` passed `3/3`; `TemplatesSheetUiTest.closeCompletesBeforeRemovalAndSheetCanReopen` passed while `selectingWaitsForHideAndCloseDoesNotReplacePendingSelection` failed identically on untouched `origin/main` (`a6cd9219`) with `expected:<1> but was:<0>` (`selections=0 dismissals=0 shown=true`); remaining `connectedDebugAndroidTest` suites were compiled, not executed.
  - iOS (`Writers BlockTests` + `build-for-testing` on simulator `7C7D0C3A-63BF-4EB2-8F61-417057EC3187` after final edit): `** TEST SUCCEEDED **` and `** TEST BUILD SUCCEEDED **` (`1096` Swift Testing cases in `77` suites passed with `1` pre-existing known issue in `BackupCoreTests.contentReadAgainInAnotherFileDoesNotOutrankALaterWrite()`; `29` XCTests executed, `9` skipped, `0` failures). `Writers BlockUITests` built, not executed.
  - macOS (`Writers Block macOS Tests`): targeted post-edit `AppAppearanceTests`, `UIConsistencyTests`, and `MacCommandStateTests` passed `28/28` (`** TEST SUCCEEDED **`); the prior full run (`1090` Swift Testing cases in `82` suites; `29` XCTests with `4` skipped) passed all non-pre-existing cases except `8` pre-existing `MacDetailSizeTests.everyPageKeepsAReadingWidthAtTheWindowsMinimum()` failures and `1` pre-existing known issue (`BackupCoreTests`), with `MacDropImportTests` passing `11/11` in `0.491s` standalone after one contention timeout.
  - Virtual-device visual QA (`iPhone Duo` iOS 27.1 and `Pixel_10_Pro_XL_Android_17_API_37_2` Android 17.0, run prior to the Beat Grid label, macOS menu-title, and Android `"Song Templates"` follow-ups): inspected Welcome, populated Editor (`Ink`, `Paper`, `Graphite`), Settings (`General`, `AI & Models`, `Editor`, guides, live Ink-to-Graphite switch), Assistant, Songs Drawer, Trash (selected & empty), and One Liners.
  - Remaining out-of-scope limits: `APPLE-25` iPadOS windowed-mode inset requires hardware verification.

## Settings Hub and drill-down (2026-12-09)

- Replaced the `General | Editor` top segmented tabs and permanently pinned bottom Save bar on Android and iOS with a root Settings Hub (`Appearance` inline above a grouped card with three live-status rows: `AI & Models`, `Editor & Analysis`, and `Backup`) that drills down into dedicated pages (`SettingsDialog.kt` / `SettingsHub.kt` on Android, `SettingsView.swift` / `SettingsSections.swift` on iOS). macOS (`MacSettingsView.swift`) preserves its 4-tab Settings window (`General`, `AI & Models`, `Backup`, `Editor`).
- Hub subtitles stay aligned across platforms: `AI & Models` reports the active provider and model (`Local · <model>` or `<Provider> · <Model>`, appending `· Unsaved changes` on Android / `· Unsaved key` on iOS while edits wait), `Editor & Analysis` reports `"<N> active · <Left/Right> hand"` (toggles + dominant hand), and `Backup` reports live sync/backup state (`backupStatusLine` on Android; `iCloud <status> · Drive <status>` on iOS). Android wraps hub row subtitles up to 3 lines when `fontScale >= 1.5f` to match iOS accessibility Dynamic Type sizing.
- Contextual save behavior: Appearance, Editor & Analysis toggles, Dominant hand, and Provider/Model on both mobile platforms apply immediately; `Backup` opens directly expanded on its mobile sub-page without a nested disclosure. iOS shows `Save Key` and `Discard` only on `AI & Models` when a key is unsaved, saved feedback shows, or a Keychain error occurs, retaining typed drafts across Back navigation (`Done` and swipe-dismiss stay guarded, and a failed `Save` from the close prompt outside `AI & Models` routes back to `AI & Models` so the Keychain error stays visible). Android retains only API key drafts across Back navigation and offers `Save Key` and `Discard` on `AI & Models`. System Back directly after `"Set up model"` closes Settings, while returning to the Hub clears that deep-link flag so subsequent System Back from `AI & Models` returns to the Hub.
- Deep-link parity: Android's Assistant and rewrite `"Set up model"` / `"Manage model"` actions (`openAiSetup`) and iOS's Assistant `"Local model setup"` / `"Open Settings"`, rewrite `"Set up model"`, and Word Inspector `"Settings"` actions (`EditorViewModel.openSettings(destination: .aiModels)` / `SettingsView(initialDestination: .aiModels)`, also selecting the Mac `ai` tab) open straight to `AI & Models`.
- Verification:
  - Android (`./gradlew :app:assembleDebug :app:compileDebugAndroidTestKotlin :app:testDebugUnitTest :app:lintDebug` in `android/`): passed post-fix (`BUILD SUCCESSFUL in 34s`, `881` unit tests: `873` passed, `8` skipped, `0` failures/errors; `:app:lintDebug` `0` errors).
  - Android targeted instrumentation on `Pixel_10_Pro_XL_Android_17_API_37_2` (`emulator-5554`): post-fix re-run `18/18` passed (`ModelNavigationUiTest` `2/2`, `PageTransitionUiTest` `4/4`, `WritingCompanionUiTest` `12/12`), alongside earlier runs on unchanged Settings suites (`AppearanceUiTest` `2/2`, `DominantHandUiTest` `4/4`, `SettingsModelDeleteUiTest` `2/2`, `SettingsModelMotionUiTest` `3/3`, `ModelDeleteUiTest` `1/1`, `NewFeatureUiTest#editorSettingsSwitchesExposeAccessibleNames` `1/1`, and `SongAnalysisInteractionUiTest` `3/4`, totaling `34/35` across the 10 Settings-related classes). The single failure (`SongAnalysisInteractionUiTest.beatGridCommunicatesFitDurationAndNamedTempoControls`) reproduces a pre-existing `origin/main` `BeatGridPreview` `clearAndSetSemantics` mismatch (`Overflow · 4.7s` text hidden under parent `FlowRow` description) unrelated to Settings.
  - iOS (`xcodebuild test-without-building -scheme "Writers Block" -destination 'id=F5F8A1C5-095C-4F6D-9262-37A301F224C7' -parallel-testing-enabled NO -only-testing:"Writers BlockTests"`): post-fix `** TEST EXECUTE SUCCEEDED **` (`1105` tests in `78` suites passed with `1` pre-existing known issue at `BackupCoreTests.swift:2753`, including `7` `SettingsHubStatusTests` and `SynonymTests.inspectorSettingsRecoveryPresentsAfterInspectorDismissal`). Targeted UI tests on `iPhone 18 Pro`: post-fix re-run `2/2` passed (`testSettingsHubDrillsDownAndShowsKeySaveBarOnlyWhileAKeyWaits` and `testModelSetupReturnsToAssistantInEveryAppearance`, `** TEST EXECUTE SUCCEEDED **`), alongside earlier targeted runs (`18` passed, `1` skipped `testModelDownloadSurvivesSettingsBackgroundAndRelaunch`, `0` failures across `AppAppearanceUITests`, `BackupUITests`, `DominantHandUITests`, and 6 Settings/Model `Writers_BlockUITests` methods).
  - macOS (`xcodebuild build -scheme "Writers Block macOS Tests" -destination 'platform=macOS'`): passed post-fix (`** BUILD SUCCEEDED **`).
  - Virtual-device visual QA (`Pixel_10_Pro_XL_Android_17_API_37_2` and `iPhone 18 Pro` via `device_open` / `agent-device` / `device_screenshot`): inspected Settings Hub (`Ink`, `Paper`, `Graphite`), `AI & Models` (Local & Gemini with the save controls present in that build, Back retaining unsaved status on Hub), `Editor & Analysis` (live toggle count update `3 active` -> `4 active`), and `Backup` (directly expanded).
  - Remaining out-of-scope limits: iPad UI suite (`AccessibilityAuditUITests`), macOS UI execution, remaining non-Settings Android/iOS UI suites, and physical-device runs were not executed in this pass.

## Editor settings live examples (2026-12-09)

- **Shared per-tool contract (`Android`, `iOS`, and `macOS`):**
  - `Editor & Analysis` (macOS: Settings `Editor` tab, omitting mobile-only `Dominant hand` and leaving `MacSettingsView.swift` untouched) renders a unified single-state bordered live example card (`SettingsExampleBox`) directly underneath every tool/control using real platform rendering (`rememberAnalysisText` / `syllableUnderlines` / `LyricsHighlighting`, `rhymeMatchAnnotated` / `RhymeMatchText`, `ProsodyPreview` / `AssistantProsodyPreviewView`, and `BeatGridLineRow` / `BeatGridPreviewView`).
  - Every card shares one anatomy (no stacked `On`/`Off` split, divider, or redundant visual `On`/`Off` state pill): an `"Example"` header row (with the `"Underlined with Rhyme Families"` status note on `Syllable Guide` when both `Syllable Guide` and `Rhyme Families` are on), one inset live preview stage reflecting only the active state, and a footer caption below (spoken state remains in the accessibility value). Both platforms place each toggle's `(?)` help button beside its title and render the `Dominant hand`, `Lyrics`, and `Assistant` section headers large and bold (Android `22sp` Bold, iOS `.title3.bold()` in primary ink).
  - Uniform typography and section rhythm: Android uses `EditorSection` (`16/22sp` SemiBold headings, `16/22sp` Medium full-contrast `onSurface` setting labels, `24dp` section gaps with hairline dividers, `16/24sp` sample lines, `13/18sp` supporting copy, `12sp` pills, and a full-width left-aligned `Syllable & Rhyme Guide` row; `BeatGridPreview` `"N syl · M beats"` label also moved from `11sp` to `12sp` in both the example and the live Assistant panel); iOS uses `editorGroup` (`.footnote` SemiBold `SettingsSectionTitle` across Settings sections, `.body` Medium labels, `.callout` sample lines, `.footnote` supporting copy, and `.caption` pills) with full Dynamic Type scaling. Note: in the Beat Grid example stage, Android displays `"Fits · 2.7s"` plus `"4 syl · 4.0 beats"`, while iOS displays `"4 syl · 4.0 beats"` with bar fit indicated by color.
  - Switch-toggle motion (`DESIGN.md` tiers: `160ms` feedback/exit, `260ms` enter, existing state/presentation springs, zero motion on initial page open, instant snap under reduced motion): pill morph and checkmark reveal, Dominant hand spring glide across the mini-editor stage with the mic crossing beneath `UnBlock` to stay on the outer edge, in-place ink dissolves and left-to-right syllable underline draw-in/retract, vertical scope shift for `Whole Song Context`, anchored-line expand/collapse for `Stress + IPA` and `Beat Grid`, and in-place end-word highlight for `Highlight Suggestion Rhymes`.
- **Verified evidence (PR #260 merged at `47aeb422`):**
  - Android (`android/`): `:app:assembleDebug :app:testDebugUnitTest :app:lintDebug` passed (`BUILD SUCCESSFUL`, `888` unit tests: `880` passed, `8` skipped, `0` failed, including `SettingsEditorExamplesTest` `7/7`; `0` lint errors).
  - Android instrumented tests on `Pixel_10_Pro_XL_Android_17_API_37_2` (`emulator-5554`): initial `:app:connectedDebugAndroidTest` passed for `DominantHandUiTest`, `SongAnalysisInteractionUiTest#settingsSeparateLyricToolsFromAssistantToolsAndLabelTapTogglesTheGuide`, and `NewFeatureUiTest`; post-fix re-run after extending the syllable-underline reveal `clipRect` passed (`BUILD SUCCESSFUL`, `DominantHandUiTest` + `SongAnalysisInteractionUiTest#settingsSeparateLyricToolsFromAssistantToolsAndLabelTapTogglesTheGuide`).
  - Apple: `Writers Block macOS Tests` (`platform=macOS`, `SettingsEditorExamplesTests`) passed `6/6` (`** TEST SUCCEEDED **`); iOS `Writers Block` on `iPhone 18 Pro` (`F5F8A1C5-095C-4F6D-9262-37A301F224C7`, `-parallel-testing-enabled NO`) passed `SettingsEditorExamplesTests`, `DominantHandUITests` (`9/9`), and `Writers_BlockUITests/testSettingsHubDrillsDownAndShowsKeySaveBarOnlyWhileAKeyWaits` (`1/1`, `** TEST SUCCEEDED **`).
  - Live virtual-device visual QA (`Pixel_10_Pro_XL_Android_17_API_37_2` and `iPhone 18 Pro` via T3 Code `device_open` / `agent-device` / `device_screenshot`): inspected `Graphite` and `Ink` appearances on Android (catching and fixing an underline vertical clip bug in `LyricsSampleText` so colored underlines render unclipped) and `Graphite` on iOS across all seven unified examples (`Dominant hand` Left/Right, `Syllable Guide` Off/On/Underlined, `Rhyme Families` Off/On, `Whole Song Context`, `Stress + IPA`, `Highlight Suggestion Rhymes`, and `Beat Grid`).
  - Android testing pre-release: published `android-testing-2026-12-09-unified-editor-examples` targeting `47aeb422` (`assembleBenchmark` + `assembleDebug` with `-PincludeGeminiTestKey=false`, both APKs verified with `apksigner verify` and uploaded with `SHA256SUMS.txt`).
  - Remaining out-of-scope limits: iPad `AccessibilityAuditUITests` / large-font (`>= 1.5x`) visual captures, full non-Settings Android/iOS UI suites, macOS UI execution, and physical-device runs were not executed in this pass.

## One Liners instant capture and Keyboard/Mic setting (2026-12-09)

- **Behavior parity (iOS & Android):**
  - Opening One Liners from any generic entry point (Song Library feather, Songs drawer, Editor toolbar / Android overflow menu, widget body / bare `writersblock://one-liners` or `/open` link, and Mac sidebar / empty state / quick capture) immediately opens the Quick Capture sheet in the writer's chosen instant mode.
  - Default mode is **Keyboard** (`OneLinerInstantAction.keyboard` / `KEYBOARD`), opening Type capture with the text field focused and the keyboard up immediately. Switching to **Mic** (`mic` / `MIC`) opens Record capture listening right away (preserving busy-memo and denied-permission fallbacks).
  - Explicit `Type` and `Record` controls (widget buttons, floating One Liners actions, shortcuts/tiles) continue to open their requested mode regardless of the setting. An already-open capture keeps its words/take when another open request arrives, and saving or closing capture leaves the writer on the One Liners list underneath.
  - **Settings UI:** `Settings → Editor & Analysis` adds a `One Liners` group directly below `Dominant hand` (`oneLinerInstantActionPicker`, `Keyboard | Mic`) with a unified live `OneLinerInstantActionExampleBox` (`oneLinerInstantActionExample`) showing the keyboard caret prompt or listening dot + waveform, persisted immediately (`UserDefaults` key `oneLinerInstantAction` on Apple; DataStore key `one_liner_instant_action` on Android; unknown/missing values fall back to `Keyboard`).
- **Verified evidence:**
  - Android (`android/`): `:app:testDebugUnitTest :app:lintDebug :app:assembleDebug :app:compileDebugAndroidTestKotlin` passed (884 unit tests passed, 0 failed, 8 skipped; 0 lint errors). `:app:connectedDebugAndroidTest` on `Pixel_10_Pro_XL_Android_17_API_37_2` (`emulator-5554`) passed 10/10 (`OneLinersFlowUiTest` 6/6 including IME visibility on Welcome/Drawer/Editor open and Mic setting persistence + recording, and `DominantHandUiTest` 4/4). Live emulator screenshots verified the instant capture sheet and both Keyboard and Mic Settings example boxes.
  - iOS (`Writers Block/`): `xcodebuild test` on `iPhone 18 Pro` (`F5F8A1C5-095C-4F6D-9262-37A301F224C7`, `-parallel-testing-enabled NO`) passed `Writers BlockTests` (1,116 tests in 80 suites, 1 pre-existing known issue), `OneLinersUITests` (12/12 including default Keyboard focus from Welcome/Drawer/Editor/Open and Mic setting persistence + recording across relaunch), and `DominantHandUITests` (9/9).
  - macOS: `Writers Block macOS Tests` built and passed the 11 tests in `OneLinerInstantActionTests` + `SettingsEditorExamplesTests`; Mac quick capture end-to-end UI execution and physical-device runs were not executed in this pass.

## Mac parity pass (2026-12-10)

- **UI, Settings, and surface parity:**
  - **Library-wide Recordings (`MacRecordingsView.swift`):** Added a `Recordings` sidebar entry and detail page grouped by song (newest first) with search, playback, rename, Move to Trash with Undo, Delete key, Open Song, and Show Song Recordings.
  - **Settings (`MacSettingsView.swift`, `SettingsView.swift`, `SettingsSections.swift`):** Backup tab opens directly expanded (`alwaysExpanded: true`, icon `externaldrive.badge.icloud`), Editor tab renamed to `Editor & Analysis` (`textformat`), tab routing centralized in `MacSettingsTab` (mapping `.aiModels`, `.editor`, and `.backup`), API key save confirmation shown alongside errors, `AppWritingBackground` + `.preferredColorScheme` applied, full-width `On-Device Engine` card, and destructive Delete + confirmation wired for imported custom GGUF models (`GGUFDownloadManager.deleteCustom`).
  - **Recording bar & empty state (`VoiceMemoRecordingBar.swift`, `MacWorkspaceView.swift`):** Recording bar stays visible on every Mac page while a take runs, adding an `Open Song` button off the recording song's page; empty state offers `Continue “<title>”` when a recent song exists.
  - **Trash, Assistant, One Liners, sheets, and surfaces:** Mac Trash now uses the shared safe action hierarchy (`Restore` primary fill, `Delete Forever` secondary outlined error button with readable disabled ink); Assistant scopes `"Try again"` and error scroll to `suggestionsFailed`; Export, Song Notebook, Song Recordings, Word Inspector, One Liner capture, and Send to Song set explicit macOS sheet frames (`MacSheetSize`); One Liners rows select on single click, edit on double-click or right-click `Edit…`; Mac detail pages share `AppWritingBackground` so Paper is ruled cohesively across the window; sidebar empty states wrap cleanly (`EmptyStateView` `.lineLimit(nil)`); toolbar and sidebar controls expose `macToolbar*` / `macSidebar*` accessibility identifiers.
- **Engine, commands, lifecycle, and harness parity:**
  - **Lyric editor (`LyricsTextView+macOS.swift`, `MacPlatformShims.swift`, `MacAppCommands.swift`):** Active rewrite and insertion highlights redraw immediately on appearance switches; persisted editor zoom (`MacEditorFontScale`, 12–32pt, `View › Bigger Text / Smaller Text / Actual Size`, `⌘+`/`⌘-`/`⌘0`); IME marked text is guarded so uncommitted compositions do not enter edit history or trigger premature autosave; right-click Word Inspector matches `EditorViewModel.singleWord` for `'`, `’` (U+2019), `ʼ` (U+02BC), combining accents, and non-BMP letters; added `Song › Keep Selection`, `File › Record One Liner` (`⇧⌘R`), `View › Focus` (`⇧⌘F`), `Song › Song Notebook` (`⇧⌘B`), and `⌘1`–`⌘4` page jumps.
  - **Layout, focus, and Quit guard (`MacWorkspaceView.swift`, `MacSongSidebar.swift`, `MacAppDelegate.swift`, `OneLinerCaptureView.swift`):** Fixed the 440pt minimum detail reading width (previously squeezed to 296pt with sidebar open); stabilized sidebar keyboard focus on `Trash -> Editor` transitions via `sidebarFocusToken`; Mac Quit checks for active or unsaved One Liner captures before terminating.
  - **Verification harness (`scripts/verify.sh`):** Added an opt-in macOS stage (`RUN_MACOS=1`, matching `macos.yml` ad-hoc signing and `backupd` skips) while preserving the existing Android/iOS default and `SKIP_ANDROID=1 SKIP_IOS=1` exit-2 contract. Note: earlier Mac notes (lines 768–778) predated field-level merge saves, four-format export (TXT/LRC/JSON/PDF), and SHA-256 catalog verification, all of which are active on `main`.
- **Verified evidence (`feat/mac-parity-20261210`):**
  - macOS unit tests (`Writers Block macOS Tests`, CI ad-hoc signing flags): targeted integrated run passed `227` tests in `20` suites (`0` failures, `** TEST EXECUTE SUCCEEDED **`), including `MacUIParityTests` (15), `LyricsTextViewMacTests` (7), `MacResignActiveSaveTests`, `MacDetailSizeTests` (all 10 sidebar/assistant/detail cases including `.recordings` keeping 440pt), `SidebarSelectionFocusTests` (5/5), `VoiceMemoInterruptionTests`, `UIConsistencyTests`, `SettingsEditorExamplesTests`, `SettingsHubStatusTests`, and `Writers_BlockTests`. On this local checkout (`/Volumes/Untitled`), `SyncManifestV4Tests.archiveNamesFixtureCopyMatchesTheSharedOne` blocks on a removable-volume TCC prompt and the 5 CoreAudio `AVAudioPlayer.play()` tests time out against the host's audio HAL proxy; all non-audio tests before them passed (`29` XCTests passed, `4` skipped, `0` failures).
  - iOS shared unit suites (`iPhone 18 Pro`, `F5F8A1C5-095C-4F6D-9262-37A301F224C7`, `-parallel-testing-enabled NO`): `217/217` non-playback tests passed across `AppAppearanceTests`, `GGUFDownloadIntegrityTests`, `OneLinerInstantActionTests`, `SettingsEditorExamplesTests`, `SettingsHubStatusTests`, `UIConsistencyTests`, `VoiceMemoInterruptionTests`, `VoiceMemoLiveActivityTests`, and `Writers_BlockTests` (the same 4 CoreAudio playback tests in `TrashLifecycleTests` timed out on host audio HAL).
  - Live macOS app visual inspection (isolated `--ui-test-in-memory-store` renders in `.agents/scratch/mac-visual/`): verified `Paper` editor + Assistant + sidebar (cohesive Paper rules, wrapped sidebar empty state, unclipped `Templates` row), `Graphite` Settings `Backup` (expanded directly, themed chrome), `Paper` Settings `Editor & Analysis` (tab name/icon, live One Liners + Lyrics examples), `Ink` Settings `AI & Models` (full-width `On-Device Engine` card), and `Ink` empty state.
  - Remaining out-of-scope limits: interactive Mac click-through XCUITest target, signed CloudKit / Google Drive OAuth on macOS, live microphone/CoreAudio playback on macOS, and macOS 15.0 hardware launch remain unverified here.

## Mac frosted surfaces and rendering optimization (2026-12-10)

- **Shared frost policy, fill, chrome, and titlebar sync (`LiquidGlassSupport.swift`):** Extended `FrostedBarSurfacePolicy` (`usesStrongBorder`, `tintOpacity` `0.40` Ink/Paper and `0.35` Graphite, `popoverTintOpacity` `0.78` Ink/Paper and `0.76` Graphite) and added `FrostedFill` (`.ultraThinMaterial` sampling within-window content under an appearance veil so desktop wallpaper never leaks into content panes), `ignoresSafeArea` plus the macOS palette hairline divider on `FrostedBarSurfaceModifier`, `FrostedChromeSurfaceModifier` (`frostedChromePill` using `Capsule(style: .circular)` to avoid macOS continuous-capsule tangent stroke ticks, and `frostedChromeSurface`), and `MacFrostedWindowToolbarModifier` + `TransparentTitlebar` (diff-guarding `window.titlebarAppearsTransparent`, `NSWindow.appearance`, and `window.backgroundColor = NSColor(appearance.palette.canvas)` across `Ink`, `Paper`, and `Graphite`). Every frosted surface falls back to opaque `palette.canvas` / `palette.surfaceHigh` with `outlineStrong` borders when Reduce Transparency or Increase Contrast is active.
- **Mac workspace, secondary pages, and floating chrome (`MacWorkspaceView.swift`, `MacSongSidebar.swift`, `MacSettingsView.swift`, `MacQuickCapture.swift`, `AssistantPanelView.swift`, `EditorView.swift`, `RewriteChipBar.swift`, `MacRecordingsView.swift`, `OneLinersView.swift`, `TrashBinView.swift`, `VoiceMemoRecordingBar.swift`):** Applied `.macFrostedWindowToolbar()` to the main workspace and Settings window (moving `AppWritingBackground` onto `MacEmptyState` and `MacEditorDetail` to eliminate double-pass overdraw on secondary pages), `.frostedBarSurface(edge: .bottom, tint: surfaceHigh)` to sidebar `+ New Song`, `.frostedBarSurface` + `.clipped()` to pinned `One Liners`, `Recordings` (switching song headers from transparent sticky `Section` headers to in-flow unselectable rows so scrolled takes do not collide), `Trash` tabs/action bar, `Assistant` (clipping scrolling cards below its header), and active `VoiceMemoRecordingBar` rows (`recordingRow` and `noticeRow`), `.ultraThinMaterial` + `popoverTintOpacity` to `MacQuickCaptureView`, and `.accessoryBarSurface` (`frostedChromePill` / `frostedChromeSurface`) with `Capsule(style: .circular)` chips to `RewriteChipBar`, `RewriteAccessoryBar`, and `"Line added"` while removing `.clipped()` on macOS `EditorWritingColumn` so lyrics scroll beneath the window toolbar.
- **Texture path cache (`AppAppearance.swift`):** Updated `AppearanceTexturePathCache` to a lock-protected 24-entry LRU with whole-point `rounded()` geometry keys so pane resizing and sub-pixel layout jitter avoid evicting hot panes.
- **Verified evidence (`feat/mac-frost-20261210`):**
  - Targeted macOS suites (`MacFrostTests`, `AppAppearanceTests`, `EditorLayoutClearanceTests`, `MacUIParityTests`, `OneLinerRouterSuites/MacDetailSizeTests`, `/tmp/wb-mac-frost-qa.xcresult`): `39` tests in `6` suites passed (`** TEST SUCCEEDED **`, `0` failures), including LRU eviction/rounding, `TransparentTitlebar` appearance/background sync across `Ink`/`Paper`/`Graphite`, and `30` exported screenshots inspected across `Ink`, `Paper`, and `Graphite` (confirming circular `RewriteChipBar` pills without tangent ticks, matching Settings titlebar seams, and overlap-free `Recordings` scroll).
  - Non-activating live WindowServer compositing capture (`open -g -n` on ad-hoc Debug build): macOS Stage Manager placed unactivated background windows in strip thumbnails where `workspace.png` visually confirmed warm `Paper` sidebar tinting alongside the toolbar and ruled editor while leaving existing running `Writers Block.app` untouched.
  - Full macOS unit run (`xcodebuild test-without-building -scheme "Writers Block macOS Tests"`, `/tmp/wb-mac-full.xcresult`): `** TEST EXECUTE SUCCEEDED **` (`1,131` Swift Testing cases in `88` suites passed with `1` pre-existing known issue at `BackupCoreTests.swift:2753`; `29` XCTests executed with `4` skipped and `0` failures). Explicitly `-skip-testing` skipped `8` tests matching local host limits: the two `backupd` checks skipped by `scripts/verify.sh` (`GGUFDownloadIntegrityTests/modelDirectoryIsExcludedFromBackup()`, `GGUFDownloadIntegrityTests/installedDownloadIsExcludedFromBackup()`), `SyncManifestV4Tests/archiveNamesFixtureCopyMatchesTheSharedOne()` (removable-volume TCC prompt from `/Volumes/Untitled`), and the five CoreAudio `AVAudioPlayer.play()` host HAL proxy timeouts (`TrashLifecycleTests/playbackStopsBeforeItsFileMoves()`, `TrashLifecycleTests/aReconcileMoveStopsPlaybackThroughTheHook()`, `TrashLifecycleTests/playbackOfAHeldRecordingOverTheCapStops()`, `TrashLifecycleTests/playbackOfAMigratedRecordingOverTheCapStopsForAHoldByName()`, and `PendingTakeTests/pauseThenPlayResumesWhereItStopped()`).
  - iOS Simulator build and tests (`iPhone 18 Pro`, `F5F8A1C5-095C-4F6D-9262-37A301F224C7`, `-parallel-testing-enabled NO`): `18/18` passed across `AppAppearanceTests` (`12`) and `EditorLayoutClearanceTests` (`6`, `** TEST SUCCEEDED **`).
  - Out-of-scope limits: `AccessibilityAuditUITests`, remaining non-targeted iOS UI suites, Android checks, OS-level live Reduce Transparency / Increase Contrast environment toggles (covered via `FrostedBarSurfacePolicy` and `OutlineBorderPolicy` policy tests; SwiftUI environment keys are read-only), and interactive macOS click-through UI tests were not run here.

## Circular recording mic and Punch Up rainbow plasma (2026-12-11)

- **Editor recording controls.** Android, iOS and macOS keep a plain 56dp/56pt circle. The mic crossfades to a pause glyph that stops and saves the take when tapped. Its accessible label is “Stop recording” with a static “Recording” value so screen-reader focus on record start never speaks into the live take; the UnBlock pill exposes “Recording” and the live `m:ss` elapsed time (`"Recording, m:ss"` with `.updatesFrequently` on Apple; `contentDescription` `"Open AI suggestions, m:ss"` with static `"Recording"` `stateDescription` on Android). UnBlock retains its width and action. Its contents dissolve over 420ms into the full-width recording rainbow with a clean, centered tabular `m:ss` elapsed timer (`monospacedDigit` / `tnum`) and return on stop, snapping with motion disabled. Apple shares `FloatingMicButton` and `EditorUnBlockButton` across the mobile and Mac editors. The Mac also keeps its recording bar and menu actions.
- **Recording rainbow.** Both Apple (`VoiceGlowKit` via `RecordingVoiceGlow.swift`) and Android (`VoiceBeamOverlay` via `VoiceBeamEffect.kt`) use the exact Libraries.dev Studio tuned `Pill` preset (`type: .pill` / `VoiceBeamType.PILL`, `attack: 0.12`, `release: 0.45`, `scale: 1`, `reach: 1.2`, `spread: 1.5`, `flow: 120`, `bend: 8`, `cornerRadius` = half pill height `28pt`/`28dp`) so sound reacts across the full pill width instead of a single center hump, drifting organically and stopping under Reduce Motion. Both follow the recorder level without transcription. Android API 26–32 Canvas rendering still needs device verification.
- **Punch Up rainbow plasma:** Both Apple (`PunchUpPlasmaMotion.swift`, `LyricsTextAttributes.swift`, `LyricsTextView.swift`, `LyricsTextView+macOS.swift`, `EditorViewModel.swift`, `EditorView.swift`) and Android (`RewriteLoadingHighlight.kt`, `EditorScreen.kt`) render a foreground rainbow plasma animation (`#00D4FF` / `#2979FF` / `#9D4EDD` / `#FF006E` / `#FF7700` / `#FFD166`) specifically for Punch Up (`RewriteAction.punchUp` / `RewriteAction.PUNCH_UP`) while keeping Gradient Floor for Rephrase and Harder Rhyme. Timing is aligned across platforms: `0.38 s` ease-out consume over the word, `2.4 s` churning plasma loop while loading, and `0.48 s` plasma-emerge reveal (within the 500 ms utilitarian cap) when the model returns a word (with Retry re-entering consume, Error/Cancel/Apply/Focus clearing immediately, and Reduce Motion holding a static 44% tint with instant reveal).
- **Verified evidence (`feat/mic-circle-punchup-plasma`):**
  - Android (`android/`): `./gradlew :app:compileDebugKotlin :app:testDebugUnitTest :app:lintDebug` passed (`905` tests passed, `8` skipped, `0` failures, `0` lint errors, including `PunchUpPlasmaMathTest` and `VoiceBeamEffectTest`), plus API 37.2 emulator instrumented suite (`OK (4 tests)`) and visual inspection of the circular recording timer and Punch Up consume AGSL frames. Unverified on Android device: API 26–32 Canvas plasma fallback, Paper/Graphite device renders, `10:00+` timer width, and audible-input VoiceBeam motion.
  - iOS (`Writers Block/`): `xcodebuild test` on canonical iPhone simulator (`F5F8A1C5-095C-4F6D-9262-37A301F224C7`, `-parallel-testing-enabled NO`) passed `Writers BlockTests` (`1,152` tests in `82` suites, `1` pre-existing known issue, including `31` new tests in `FloatingMicCircleTests` and `PunchUpPlasmaTests`) and `DominantHandUITests` (`9/9`).
  - macOS (`Writers Block/`): `xcodebuild build` and `Writers Block macOS Tests` passed (`41` tests in `4` suites: `PunchUpPlasmaTests`, `FloatingMicCircleTests`, `RewriteGradientFloorTests`, `LyricsTextViewMacTests`). Unverified visually on device/simulator: live Punch Up plasma animation frames on iOS/macOS (covered by unit math + offscreen CoreGraphics pixel tests).
- **Verified evidence (`feat/studio-waveform-timer`):**
  - Android (`android/`): `./gradlew :app:compileDebugKotlin :app:testDebugUnitTest :app:lintDebug` passed (`908` tests passed, `8` skipped, `0` failures, `0` lint errors, including `VoiceBeamEffectTest` covering Studio preset parity, full-width lobe spread, drift, and reduced motion), plus `RecordingFailureUiTest` (`4/4` passed on `Pixel_10_Pro_XL_Android_17_API_37_2` verifying visible `0:03` timer) and emulator visual verification in light mode (`android/app/build/reports/recording-timer.png`). Unverified on Android device: dark-mode visual render, API 26–32 Canvas fallback, and physical microphone input.
  - iOS (`Writers Block/`): `xcodebuild test` on canonical iPhone simulator (`F5F8A1C5-095C-4F6D-9262-37A301F224C7`, `-parallel-testing-enabled NO`) passed `RecordingVoiceGlowTests` and `FloatingMicCircleTests` (`14` tests in `2` suites passed) and `DominantHandUITests` recording pill layout tests (`2/2` passed, verifying `"Recording"` on the mic and `"Recording, 0:03"` on UnBlock), plus simulator visual verification in Paper, Ink, Graphite, and compact 56pt accessibility size.
  - macOS (`Writers Block/`): `xcodebuild test` on `Writers Block macOS Tests` passed `RecordingVoiceGlowTests` and `FloatingMicCircleTests` (`14` tests in `2` suites passed).

## Open parity checks

- Android #277 still needs emulator or device instrumentation for the new flows, including tablet layout, recording controls, recovery, imports and AI settings.
- Exercise live Drive backup and restore in both directions between Android and Apple, including active and trashed One Liners and verified audio. The shared manifest tests cover serialization only.
- Verify the installed, signed macOS widget reads the App Group snapshot on the Desktop and in Notification Center. Check iPad hardware keyboard shortcuts and drag-and-drop with real files on device.

- Local model live/inference path: Android has current emulator evidence for GGUF load and nonblank generation through `scripts/android-local-model-smoke.sh`; iOS local provider has a simulator/device smoke gate that passes when Apple Foundation Models either return text or surface an on-device availability reason.
- CloudKit live sync matrix: Static readiness is scriptable, but create/edit/concurrent edit/offline/delete/trash propagation still needs the live iCloud-signed-in two-simulator/device matrix in `docs/CLOUDKIT_SYNC_CHECKLIST.md`.
- Release walkthrough: iOS has a Release-configuration UI gate for create/save/export surface/graceful no-key AI/rewrite/relaunch persistence through `scripts/ios-release-walkthrough.sh`, a visual walkthrough screenshot gate for the Song Library, populated editor, export, assistant, and no-key AI/rewrite error states through `scripts/ios-release-visual-walkthrough.sh`, and a light/dark iPhone/iPad screenshot gate through `scripts/ios-release-visual-audit.sh`; Android has passing minified release APK walkthroughs for create/save/export surface/graceful no-key suggestion/force-stop/relaunch persistence through `scripts/android-release-walkthrough.sh`, live Gemini suggestion/rewrite preview through `scripts/android-release-live-gemini.sh`, and tutorial and phone/tablet light/dark/large-font populated-surface screenshot coverage through `scripts/android-release-visual-audit.sh`.
- OpenAI/Claude happy paths: `scripts/provider-live-smoke.sh` is wired for BYO-key suggestion, rewrite, and streaming checks on both platforms; the live run is pending supplied keys. No-key/status/error messages are unit-verified.
