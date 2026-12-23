# Writers Block — Experimental React Native (Expo) UI Port

An experimental, **non-parity** React Native (Expo + TypeScript) UI port of the native Writers Block **Editor**, **Settings**, and **Assistant** screens, built with design tokens from [DESIGN.md](../DESIGN.md).

## Scope & Limitations

This build runs entirely on **mock data** for UI exploration and layout prototyping:

- **No network calls or API keys** (Gemini, OpenAI, Claude, and On-Device providers are simulated locally).
- **No persistence** (songs, settings, and model selections reset on reload).
- **No native prosody engine** (rhyme family coloring uses a lightweight end-word vowel-cluster heuristic in `src/utils/rhyme.ts`, not the shared CMU pronunciation pipeline).
- **No voice recording or audio playback** (tapping the mic button or notebook button displays a mock placeholder notice).
- **Phone-first layouts only** (iPad split-column and macOS desktop layouts are not implemented).

The native Android (`android/`) and Apple (`Writers Block/`) apps remain the active shipped targets.

## Running Locally

```sh
cd react-native
npm install
npx expo start
```

Typechecking and unit tests:

```sh
npx tsc --noEmit
npm test
```

## Layout Parity Highlights

The three recent cross-platform layout fixes are carried into this React Native port:

1. **Floating editor chrome without bottom clipping** (`src/components/organisms/LyricEditor.tsx`, `src/components/organisms/FloatingChrome.tsx`, `src/utils/layout.ts`): `FloatingChrome` (`UnBlock` pill + mic FAB) floats with `position: 'absolute'` and `pointerEvents="box-none"` (no opaque band behind it), while `LyricEditor`'s `ScrollView` reserves `editorBottomPadding(chromeHeight, safeBottom, keyboardHeight)` so the end of the song scrolls completely clear.
2. **Frosted top edges with accessibility fallbacks** (`src/components/organisms/FrostedHeader.tsx`, `src/utils/headerMode.ts`): Settings (`Settings` + `General | Editor` tabs) and the Assistant modal (`DragHandle` + `Assistant` + Close) render `expo-blur` `BlurView` with a palette-matched translucent veil (`translucentVeil` from `src/theme.ts`) over scrolling content, falling back to solid `palette.background` plus a 1px `outlineStrong` hairline when Reduce Transparency or High Contrast is enabled.
3. **In-card model deletion** (`src/components/molecules/ModelCard.tsx`): Downloaded Gemma model cards keep the trailing `Delete` action inside the card border with a `48dp` Android / `44pt` iOS minimum touch target and `"Delete <model>"` accessibility label.

## Folder Map

```text
react-native/
├── App.tsx                       # SafeAreaProvider > AppearanceProvider > SettingsProvider > NavigationContainer
├── src/
│   ├── theme.ts                  # Ink, Paper, and Graphite palettes, rhyme/syllable colors, typography, spacing, shadows
│   ├── theme/
│   │   └── AppearanceContext.tsx # Live appearance switching + AccessibilityInfo subscriptions
│   ├── data/
│   │   └── mockData.ts           # Decoupled copy, seeded lyrics, provider/model lists, toggles, mock suggestions
│   ├── utils/
│   │   ├── rhyme.ts              # Pure naive end-rhyme grouping (skips [Section] headers)
│   │   ├── layout.ts             # Pure editorBottomPadding and word/line counters
│   │   ├── headerMode.ts         # Pure frosted vs. solid header mode resolver
│   │   └── __tests__/            # Jest unit tests for rhyme, layout, and headerMode
│   ├── hooks/                    # useEditor, useRhymeGroups, useSettings, useAssistant, useKeyboardHeight, SettingsContext
│   ├── navigation/               # RootNavigator (native stack: Editor + modal Settings)
│   ├── components/
│   │   ├── atoms/                # AppIcon, IconButton, PillButton, FabMicButton, SegmentedControl, ToggleRow, SectionHeader, DragHandle, Hairline
│   │   ├── molecules/            # ModelCard, ProviderOption, SuggestionCard, ContextField, LyricLine
│   │   └── organisms/            # EditorToolbar, LyricEditor, FloatingChrome, FrostedHeader, SettingsGeneralTab, SettingsEditorTab, AssistantSheet
│   └── screens/                  # EditorScreen, SettingsScreen
└── package.json
```
