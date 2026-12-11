# Third-Party Notices

Writers Block incorporates or ports the following third-party open-source software.

## voice-glow / VoiceGlowKit & VoiceCore (Libraries.dev)

- Source: https://github.com/Jakubantalik/Libraries.dev (revision `9194b0e215390773abbc753da506b35a081ad501`)
- Usage:
  - Apple platforms (`Writers Block`): linked via Swift Package Manager (`VoiceGlowKit`), plus a session-respecting `VoiceCore` stereo analysis target in `Writers Block/VoicePositionBridge/Sources/VoiceCore/` adapted from `Libraries.dev`'s MIT-licensed `VoiceCore` (compiled only when the optional local `VoicePositionKit` sources are present).
  - Android (`android/app/src/main/kotlin/com/rhymeai/app/ui/motion/VoiceBeamEffect.kt`): native Jetpack Compose / AGSL port of `VoiceGlowKit` and `voice-glow`.

```text
MIT License

Copyright (c) 2026 Jakub Antalik

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

## Optional Local Voice Position Kit (`VoicePositionKit` / `VoicePosition.mfxl`)

Not committed to this repository (gitignored under `Writers Block/VoicePositionBridge/LocalVendor/` and `Writers Block/Writers Block/Resources/VoicePosition.mfxl`). If installed locally from https://libraries.dev/voice-position, both the kit and model are governed by the **Libraries.dev Model License** (free for development and non-commercial apps; commercial releases require Libraries.dev Pro, Business, or Enterprise). See `Writers Block/VoicePositionBridge/README.md`.
