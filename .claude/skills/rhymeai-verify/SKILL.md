---
name: rhymeai-verify
description: Build, test, lint, eval and asset-generator commands for RhymeAI (Android Gradle, iOS xcodebuild, finetune eval, verify.sh gate). Use before running any build, test, lint, eval or asset regeneration in this repo.
---

# RhymeAI build, test and eval commands

Local gate from the repo root: Android `assembleDebug` + `testDebugUnitTest` + `lintDebug`, then iOS build + `Writers BlockTests`.

```sh
IOS_SIMULATOR_ID=<booted-iphone-udid> ./scripts/verify.sh
SKIP_IOS=1 ./scripts/verify.sh   # Android only, needs no device; SKIP_ANDROID=1 for iOS only
```

Android, from `android/` with the wrapper. `verify.sh` points `JAVA_HOME` at Android Studio's bundled JBR when it is unset; do the same when calling Gradle directly. The `:kotlinllamacpp` module needs NDK 27.0.12077973 and CMake 3.22.1.

```sh
./gradlew :app:compileDebugKotlin        # fastest compile check
./gradlew :app:testDebugUnitTest         # JVM unit tests
./gradlew :app:testDebugUnitTest --tests 'com.rhymeai.app.util.RhymeConstraintTest'   # one class; append .methodName for one test
./gradlew :app:lintDebug
./gradlew :app:assembleDebug
./gradlew :app:connectedDebugAndroidTest # installs onto the connected device or emulator
```

iOS, from the repo root. Confirm the destination with `xcrun simctl list devices` first. The first build resolves the local package `Writers Block/LlamaFramework`, which downloads the pinned llama.cpp xcframework from GitHub, so it needs network access. Unit tests are Swift Testing in `Writers BlockTests`; UI tests are XCTest in `Writers BlockUITests`.

```sh
xcodebuild test -project "Writers Block/Writers Block.xcodeproj" -scheme "Writers Block" \
  -destination "platform=iOS Simulator,id=<udid>" -parallel-testing-enabled NO \
  -only-testing:"Writers BlockTests"     # or "Writers BlockTests/RhymeConstraintTests" for one suite
```

`finetune` eval harness, from the repo root (`eval/` is stdlib-only; `train/` needs unsloth, torch and trl):

```sh
python3 -B -m unittest discover -s finetune/eval -p 'test_*.py'
python3 finetune/eval/run_eval.py --help   # real runs need llama-server and a GGUF; see finetune/README.md
```

Asset generators: `node scripts/generate-pronunciation-assets.mjs` downloads the CMU dictionary and writes `shared/pronunciation/cmudict-rhymeai.tsv` (Android packages that directory as assets) plus the iOS copy in `Writers Block/Writers Block/Resources/`. `scripts/generate-word-frequency.py` rebuilds `word-frequency.txt` and needs `wordfreq` in a venv.

Device-bound scripts (`verify.sh`, the `*-release-*` gates, `provider-live-smoke.sh`, the local-model smokes and the Gemma benchmark) need an explicitly selected, already-booted, disposable target in `IOS_SIMULATOR_ID`, `IOS_IPAD_SIMULATOR_ID` or `ANDROID_SERIAL` (an `emulator-NNNN`; physical phones are refused) with Writers Block (`ShaydeTree.Writers-Block`) not installed. They never boot, wipe, or uninstall a device. The raw `connectedDebugAndroidTest` and `xcodebuild test` commands have no such guard, so point them at a disposable target too. `README.md` documents each gate and its environment variables.

GitHub Actions run Android `testDebugUnitTest` and `assembleDebug` and iOS `Writers BlockTests`, filtered by path. Nothing in CI runs lint or the `finetune` tests.
