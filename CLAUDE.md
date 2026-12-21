# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Commands

Build, test, lint, eval and asset-generator commands live in the `rhymeai-verify` skill (`.claude/skills/rhymeai-verify/SKILL.md`). Load it before running any of them.

Device-bound scripts (`verify.sh`, the `*-release-*` gates, `provider-live-smoke.sh`, the local-model smokes and the Gemma benchmark) need an explicitly selected, already-booted, disposable target in `IOS_SIMULATOR_ID`, `IOS_IPAD_SIMULATOR_ID` or `ANDROID_SERIAL` (an `emulator-NNNN`; physical phones are refused) with Writers Block (`ShaydeTree.Writers-Block`) not installed. They never boot, wipe, or uninstall a device. The raw `connectedDebugAndroidTest` and `xcodebuild test` commands have no such guard, so point them at a disposable target too.

## Architecture

Most rhyme, prosody, prompt and export logic has a same-named file on each platform (`AIService`, `RhymeConstraint`, `ProsodyAnalyzer`, `NextLinePlacement`, `SectionMap`, `LyricsExporter`, `EditHistory`, …). The next-line suggestion path runs the same way on both:

1. `NextLinePlacement` and rhyme-context parsing find the cursor's stanza, its section, and the active rhyme-scheme letter.
2. `RhymeConstraint` builds the allowed end-word list for the requested relation (Perfect, Near or Slant) from the shared CMU dictionary and word-frequency list, then applies the complexity level: Complex puts multi-syllable words first, and Simple keeps only one-syllable words when at least six exist.
3. `AIService` builds either a cloud prompt (Gemini, OpenAI or Claude; streamed; asks for 12 lines instead of 6 when a rhyme constraint applies) or an on-device prompt (a Rules list asking for six lines, lyrics trimmed by `localLyricWindow`).
4. Returned lines pass `RhymeLineFilter`, which keeps only the requested relation, ranks by syllable distance, cuts back to the suggestion count, and never pads with misses.

On-device models: Android runs GGUFs through `service/LocalModelService.kt` and `:kotlinllamacpp`. iOS `Services/GGUFModelService.swift` uses llama.cpp when the `llama` product from `Writers Block/LlamaFramework` is linked (it is in the checked-in project) and otherwise falls back to Apple Foundation Models. `Writers Block/Frameworks/` is an archived build that is not linked. The shipped Gemma 4 E2B/E4B GGUFs are downloaded at runtime, and model weights stay out of the repo.

Sync: iOS syncs songs through CloudKit, managed by SwiftData. Android `data/sync/DriveSyncService.kt` and iOS `Services/GoogleDriveBackupService.swift` exchange an encrypted SyncBlob: they write v3 under the RAI3 envelope, still read v1 and v2, and use tombstones so permanent deletes win merges. Recording files stay in the RAI1 format. `scripts/generate-sync-envelope-vectors.py` (needs the `cryptography` package) writes the Android test vectors, and iOS tests embed their own copy.

## Parity Contracts

- `PARITY.md` records what must match between Android and iOS and the known differences. Update it when you change prompts, rhyme context, prosody, trash or sync, provider/model lists, or exports.
- `finetune/eval/prompts.py` mirrors the Android on-device prompt builders in `service/AIService.kt` byte for byte, along with the enum strings in `RewriteAction`, `SongSection` and `RhymeScheme` and the iOS Gemma turn envelope in `GGUFModelService.swift`. Change it in the same commit as any on-device prompt change, or eval baselines measure the wrong prompt. Cloud prompts are not ported.
- `shared/fixtures/local-lyric-window-v1.json` pins the on-device lyric window across Android, iOS and the eval. iOS tests read a copy at `Writers Block/Writers BlockTests/local-lyric-window-v1.json`, and an Android test fails if the copy drifts from the shared file.
- `shared/fixtures/complexity-end-words-v1.json` pins Android and the eval word for word. Regenerate it with `cd finetune && python3 -m eval.complexity_end_words_fixture`. iOS checks the same rule against its own bundled dictionary instead.

## Working Rules

- The old React/Vite web variant has been removed. Do not reintroduce root `package.json`, `src/`, Vite, or Capacitor files unless Tyler explicitly asks for a web target again.
- Check `DESIGN.md` before UI changes. `AGENTS.md` has the longer contributor conventions and UI anti-patterns.
- Keep API keys out of source. A debug Android build embeds `geminiTestKey` from gitignored `android/local.properties` as `BuildConfig.GEMINI_TEST_KEY` only with `-PincludeGeminiTestKey=true`. iOS debug builds read the `GEMINI_TEST_KEY` environment variable when the Keychain is blank. Release builds leave the key out, and the release smoke scripts scan the built artifacts for it. iOS Google Drive OAuth IDs go in the gitignored `Writers Block/Secrets.xcconfig` (template: `Secrets.example.xcconfig`).
- Do not commit screenshots, simulator captures, APKs, or files under `artifacts/`. That directory is gitignored, and the visual-audit, walkthrough and benchmark scripts write their evidence there.
