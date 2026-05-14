# RhymeAI Android UI Baseline Audit Findings

Design contract: `/Users/tylermanring/Documents/RhymeAI/DESIGN.md` defines the target as a dark lyric-first Material You Android system with Material 3 Expressive substrate and Liquid Glass-style finish reserved for floating chrome/overlays; Android platform conventions should remain intact.

## 1. Tech stack summary + dependency versions

This is an Android-focused pass, but iOS scope is included because SwiftUI sources and an Xcode project exist: `Writers Block/Writers Block/Views/WelcomeView.swift:1` imports SwiftUI, `Writers Block/Writers Block/Views/WelcomeView.swift:3` defines a SwiftUI `View`, and `Writers Block/Writers Block.xcodeproj` is present. Web scope is present because `src/App.tsx:1` imports React and `package.json:7` runs Vite.

| Area | Finding | Source |
|---|---:|---|
| Android | Kotlin + Jetpack Compose app, Compose enabled | `android/app/build.gradle.kts:5`, `android/app/build.gradle.kts:7`, `android/app/build.gradle.kts:33` |
| AGP | 8.9.1 | `android/build.gradle.kts:2` |
| Kotlin | 2.3.20 | `android/build.gradle.kts:3`, `android/build.gradle.kts:4`, `android/build.gradle.kts:5` |
| Gradle wrapper | 8.14.3 | `android/gradle/wrapper/gradle-wrapper.properties:3` |
| compileSdk | 36 | `android/app/build.gradle.kts:21` |
| minSdk | 26 | `android/app/build.gradle.kts:25` |
| targetSdk | 35 | `android/app/build.gradle.kts:26` |
| Compose BOM | 2024.12.01 | `android/app/build.gradle.kts:57` |
| core-ktx | 1.15.0 | `android/app/build.gradle.kts:60` |
| activity-compose | 1.9.3 | `android/app/build.gradle.kts:61` |
| navigation-compose | 2.8.5 | `android/app/build.gradle.kts:69` |
| lifecycle-runtime-compose | 2.8.7 | `android/app/build.gradle.kts:71` |
| lifecycle-viewmodel-compose | 2.8.7 | `android/app/build.gradle.kts:72` |
| datastore-preferences | 1.1.1 | `android/app/build.gradle.kts:74` |
| generativeai | 0.7.0 | `android/app/build.gradle.kts:76` |
| llamacpp-kotlin | 0.4.0 | `android/app/build.gradle.kts:78`, `android/app/build.gradle.kts:79` |
| kotlinx-serialization-json | 1.7.3 | `android/app/build.gradle.kts:81` |
| kotlinx-coroutines-android | 1.9.0 | `android/app/build.gradle.kts:82` |
| React/Vite web | React 19 + Vite 6 app with TypeScript | `src/App.tsx:1`, `package.json:7`, `package.json:24`, `package.json:27`, `package.json:35` |
| SwiftUI iOS | SwiftUI app sources and Xcode project exist | `Writers Block/Writers Block/Views/WelcomeView.swift:1`, `Writers Block/Writers Block/Views/WelcomeView.swift:3`, `Writers Block/Writers Block.xcodeproj` |
| Version catalog | No `android/gradle/libs.versions.toml` exists | path checked; not present |

Verification environment note: Gradle commands on this workstation require `JAVA_HOME=/Applications/Android Studio.app/Contents/jbr/Contents/Home` and `ANDROID_HOME=/Users/tylermanring/Library/Android/sdk`; the default Temurin 25.0.1 fails Gradle Kotlin script parsing. Baseline observed by orchestrator: `assembleDebug` succeeds under that environment, and lint succeeds with 0 errors / 18 warnings.

## 2. Architecture pattern in use

Android uses ViewModel-driven MVVM with some ad-hoc direct Compose state. `MainViewModel` extends `AndroidViewModel` at `android/app/src/main/kotlin/com/rhymeai/app/MainViewModel.kt:36`, owns repository/services directly at `MainViewModel.kt:41`, `MainViewModel.kt:42`, and `MainViewModel.kt:45`, and exposes mutable Compose state for editor, UI, settings, local model, error, and rewrite state at `MainViewModel.kt:47`, `MainViewModel.kt:55`, `MainViewModel.kt:67`, `MainViewModel.kt:76`, `MainViewModel.kt:84`, `MainViewModel.kt:90`, and `MainViewModel.kt:93`. Screens consume that ViewModel directly: `MainActivity.kt:23` obtains it via `viewModel()`, `RhymeNavGraph.kt:20` passes it through navigation, and `EditorScreen.kt:108` takes `MainViewModel` as a parameter.

There is no DI container visible. Dependencies are constructed inside `MainViewModel` (`ProjectRepository`, `LocalModelService`, `AIService`) at `MainViewModel.kt:41`-`MainViewModel.kt:45`, rather than injected. Compose screens also hold transient UI state directly with `remember`, for example editor sheet state at `EditorScreen.kt:112`-`EditorScreen.kt:128`, projects drawer state at `ProjectsDialog.kt:98`-`ProjectsDialog.kt:101`, and settings dialog state at `SettingsDialog.kt:131`-`SettingsDialog.kt:153`.

## 3. Theme inventory

`ui/theme/Theme.kt` defines two `ColorScheme`s: `DarkColorScheme` via `darkColorScheme` at `android/app/src/main/kotlin/com/rhymeai/app/ui/theme/Theme.kt:13` and `LightColorScheme` via `lightColorScheme` at `Theme.kt:39`. `RhymeAITheme` chooses dynamic dark/light color on Android S+ when enabled, else the static schemes, at `Theme.kt:60`-`Theme.kt:73`, and installs `RhymeTypography` at `Theme.kt:75`-`Theme.kt:78`.

Custom color literals in theme:
- `Color.kt`: dark surfaces `#0A0A0A`, `#111111`, `#1A1A1A` at `Color.kt:5`-`Color.kt:7`; indigo/purple brand colors at `Color.kt:9`-`Color.kt:12`; syllable colors at `Color.kt:14`-`Color.kt:17`; rhyme palette at `Color.kt:19`-`Color.kt:31`; white/muted ramps at `Color.kt:34`-`Color.kt:37`.
- `Theme.kt`: dark tertiary/container and high surface literals at `Theme.kt:21`-`Theme.kt:23` and `Theme.kt:29`; dark outline variant uses `Color.White.copy(alpha = 0.1f)` at `Theme.kt:34`; light scheme literals are at `Theme.kt:46`-`Theme.kt:57`.
- Color literals outside `ui/theme/`: no non-theme hex `Color(0x...)` literals were found. The non-theme `Color.Transparent` usage is only for overlay text masking in `EditorScreen.kt:548`-`EditorScreen.kt:551`.

Typography overrides are centralized in `Type.kt`: serif display/headline styles at `android/app/src/main/kotlin/com/rhymeai/app/ui/theme/Type.kt:9`-`Type.kt:33`, title/body styles at `Type.kt:34`-`Type.kt:55`, and labelMedium at `Type.kt:56`-`Type.kt:60`. Shape/radius/spacing/motion tokens are in `DesignTokens.kt`: spacing at `android/app/src/main/kotlin/com/rhymeai/app/ui/theme/DesignTokens.kt:18`-`DesignTokens.kt:26`, touch at `DesignTokens.kt:28`-`DesignTokens.kt:30`, editor/sheet/drawer sizes at `DesignTokens.kt:32`-`DesignTokens.kt:48`, radii at `DesignTokens.kt:50`-`DesignTokens.kt:62`, and motion durations/easings/springs at `DesignTokens.kt:64`-`DesignTokens.kt:89`.

Material2 component imports: none found. Imports under `androidx.compose.material.icons.*` are only the Material Icons package (for example `EditorScreen.kt:40`-`EditorScreen.kt:45`, `ProjectsDialog.kt:36`-`ProjectsDialog.kt:42`) and are not Material2 components. Components are otherwise `androidx.compose.material3.*`.

M3 vs M2-style elevation/shadow concern: the UI uses M3 `tonalElevation` on floating surfaces/cards (`WelcomeScreen.kt:82`, `ProjectsDialog.kt:208`, `TemplatesDialog.kt:60`) and one explicit `shadowElevation` on the welcome app icon (`WelcomeScreen.kt:83`). This mostly follows M3 tonal surfaces, but the literal raised icon shadow should be treated as a deliberate brand/chrome effect and not generalized into M2-style shadow stacks.

## 4. Component inventory

Android screens and screen-like components:
- `WelcomeScreen` (`android/app/src/main/kotlin/com/rhymeai/app/ui/screens/WelcomeScreen.kt:44`): M3 `Surface`, `OutlinedCard`, `Icon`, `Text`, `CardDefaults` at `WelcomeScreen.kt:27`-`WelcomeScreen.kt:32`; visible `WelcomeCard` actions at `WelcomeScreen.kt:151`-`WelcomeScreen.kt:198`.
- `EditorScreen` (`android/app/src/main/kotlin/com/rhymeai/app/ui/screens/EditorScreen.kt:106`-`EditorScreen.kt:108`): M3 `TopAppBar`, `IconButton`, `HorizontalDivider`, `ExtendedFloatingActionButton`, `CircularProgressIndicator`, `Icon`, `Text` at `EditorScreen.kt:46`-`EditorScreen.kt:55`; custom lyric editor uses `BasicTextField` at `EditorScreen.kt:488` and `EditorScreen.kt:543`.
- `AssistantPanel` (`android/app/src/main/kotlin/com/rhymeai/app/ui/components/AssistantPanel.kt:75`-`AssistantPanel.kt:82`): M3 `AlertDialog`, `Button`, `OutlinedTextField`, `ExposedDropdownMenuBox`, `SegmentedButton`, `Slider`, `Switch`, `TextButton` at `AssistantPanel.kt:24`-`AssistantPanel.kt:46`.
- `ProjectsDrawer`/`ProjectsDialog` (`android/app/src/main/kotlin/com/rhymeai/app/ui/components/ProjectsDialog.kt:83`-`ProjectsDialog.kt:92`, `ProjectsDialog.kt:347`-`ProjectsDialog.kt:366`): M3 `Surface`, `OutlinedTextField`, `OutlinedButton`, `OutlinedCard`, `IconButton`, `Text` at `ProjectsDialog.kt:43`-`ProjectsDialog.kt:52`.
- `TemplatesDialog` (`android/app/src/main/kotlin/com/rhymeai/app/ui/components/TemplatesDialog.kt:36`-`TemplatesDialog.kt:40`): M3 `Surface`, `OutlinedCard`, `IconButton`, `Icon`, `Text`, `CardDefaults` at `TemplatesDialog.kt:18`-`TemplatesDialog.kt:24`.
- `SettingsDialog` (`android/app/src/main/kotlin/com/rhymeai/app/ui/components/SettingsDialog.kt:111`-`SettingsDialog.kt:127`): M3 `Button`, `OutlinedButton`, `OutlinedTextField`, `ExposedDropdownMenuBox`, `SingleChoiceSegmentedButtonRow`, `SegmentedButton`, `IconButton` at `SettingsDialog.kt:37`-`SettingsDialog.kt:54`.
- `ExportSheet` (`android/app/src/main/kotlin/com/rhymeai/app/ui/components/ExportSheet.kt:36`-`ExportSheet.kt:40`): M3 `OutlinedButton`, `IconButton`, `Icon`, `Text` at `ExportSheet.kt:21`-`ExportSheet.kt:25`.
- `RewriteDialog` (`android/app/src/main/kotlin/com/rhymeai/app/ui/components/RewriteDialog.kt:39`-`RewriteDialog.kt:48`): M3 `Button`, `OutlinedButton`, `IconButton`, `CircularProgressIndicator`, `Icon`, `Text` at `RewriteDialog.kt:22`-`RewriteDialog.kt:29`.
- `RewriteChipBar` (`android/app/src/main/kotlin/com/rhymeai/app/ui/components/RewriteChipBar.kt:34`-`RewriteChipBar.kt:38`): M3 `AssistChip`, `AssistChipDefaults`, `Icon`, `Text` at `RewriteChipBar.kt:20`-`RewriteChipBar.kt:24`.
- `SuggestionCard` (`android/app/src/main/kotlin/com/rhymeai/app/ui/components/SuggestionCard.kt:34`-`SuggestionCard.kt:40`): M3 `OutlinedCard`, `Surface`, `Icon`, `Text` at `SuggestionCard.kt:12`-`SuggestionCard.kt:17`.
- `RhymeSchemeDisplay` (`android/app/src/main/kotlin/com/rhymeai/app/ui/components/RhymeSchemeDisplay.kt:27`-`RhymeSchemeDisplay.kt:32`): M3 `Surface`, `Text` at `RhymeSchemeDisplay.kt:14`-`RhymeSchemeDisplay.kt:16`.
- Text/render helpers: `RhymeHighlightedText` at `RhymeHighlightedText.kt:21`-`RhymeHighlightedText.kt:27` and `SyllableColoredText`/`syllableUnderlines` at `SyllableColoredText.kt:35`-`SyllableColoredText.kt:69`.

Navigation: `NavHost` is present in `RhymeNavGraph.kt:23`, with `welcome` and `editor` destinations at `RhymeNavGraph.kt:24` and `RhymeNavGraph.kt:40`. `BackHandler` is used for editor back behavior at `RhymeNavGraph.kt:48` and bottom sheet dismissal at `EditorScreen.kt:221`. No `NavigationBar`, `NavigationRail`, or NavigationSuite usage was found; this matches the two-route flow, but there is no adaptive navigation chrome.

Predictive back: `<application>` in `android/app/src/main/AndroidManifest.xml:5`-`AndroidManifest.xml:12` does not include `android:enableOnBackInvokedCallback`, so predictive back is not explicitly opted in at the application level.

## 5. Spacing & alignment audit

The intended grid is mostly tokenized (`DesignTokens.Spacing` in `DesignTokens.kt:18`-`DesignTokens.kt:26`), but several hard-coded dimensions and non-grid values should be normalized or explicitly justified.

Suspect literal dimensions outside `{0, 2, 4, 8, 12, 16, 20, 24, 32, 40, 48, 56, 64}`:
- `100.dp`: fixed assistant theme field height at `AssistantPanel.kt:140`; should use a field min/max token or content-driven height.
- `130.dp`: rhyme scheme dropdown width at `AssistantPanel.kt:243`; likely brittle across font scale/localization.
- `36.dp`: export format icon well at `ExportSheet.kt:121`; below touch target but non-clickable/decorative container.
- `80.dp`: welcome icon size on regular height at `WelcomeScreen.kt:60`; okay as brand art, but it is a literal.
- `160.dp`: rhyme scheme display max height at `RhymeSchemeDisplay.kt:40`; may truncate large stanzas without a screen-level rhythm token.
- `240.dp`: rewrite preview max height at `RewriteDialog.kt:159`; should be sheet/dialog tokenized.
- `640.dp`: settings max dialog height at `SettingsDialog.kt:293`; desktop/tablet-ish cap is literal and not tied to window size classes.
- `18.dp`: repeated small icon/radius values at `ProjectsDialog.kt:231`, `ProjectsDialog.kt:240`, `ProjectsDialog.kt:327`, `SettingsDialog.kt:466`, `SettingsDialog.kt:514`, `SettingsDialog.kt:561`, `SettingsDialog.kt:569`, `EditorScreen.kt:629`, `DesignTokens.kt:57`.
- `14.dp`: welcome app-icon radius factor computes from size at `WelcomeScreen.kt:80`; explicit radius token also exists at `DesignTokens.kt:55`.
- `68.dp`, `5.dp`, `1.6.dp`: custom UnBlock wordmark underline at `EditorScreen.kt:757`-`EditorScreen.kt:760`; should be tokenized as brand mark geometry or moved to vector asset.
- `96.dp`: minimum rewrite chip width at `RewriteChipBar.kt:84`; likely okay for touch/readability but needs a component token.
- `1.dp`: borders/dividers/row padding at `AssistantPanel.kt:148`, `AssistantPanel.kt:196`, `ProjectsDialog.kt:267`, `ProjectsDialog.kt:425`, `RhymeSchemeDisplay.kt:44`, `RhymeSchemeDisplay.kt:59`, `TemplatesDialog.kt:61`, `WelcomeScreen.kt:84`; borders are expected, but `RhymeSchemeDisplay.kt:59` vertical padding of `1.dp` is off-grid.
- Additional off-grid literals: `6.dp` spacing at `EditorScreen.kt:320`; `5.dp` spacing at `EditorScreen.kt:336`; `8.5.dp` char estimate at `EditorScreen.kt:425`; `28.dp` line height estimate at `EditorScreen.kt:441`; `52.dp`, `72.dp`, `300.dp`, `304.dp`, `360.dp`, `584.dp`, `6.dp`, `10.dp`, `14.dp`, `18.dp`, `22.dp`, `28.dp`, `30.dp` are defined in tokens at `DesignTokens.kt:25`, `DesignTokens.kt:34`-`DesignTokens.kt:35`, `DesignTokens.kt:45`-`DesignTokens.kt:47`, and `DesignTokens.kt:51`-`DesignTokens.kt:61` and should be judged as design tokens rather than stray literals.

## 6. Motion audit

Motion APIs located:
- `AnimatedVisibility`: projects drawer scrim/panel at `ProjectsDialog.kt:166` and `ProjectsDialog.kt:183`; editor FAB at `EditorScreen.kt:592`; rewrite chip bar at `EditorScreen.kt:642`.
- `tween`: projects drawer fade/slide at `ProjectsDialog.kt:168`-`ProjectsDialog.kt:192`; editor sheet present/dismiss at `EditorScreen.kt:149`-`EditorScreen.kt:154`, `EditorScreen.kt:174`-`EditorScreen.kt:179`, `EditorScreen.kt:198`-`EditorScreen.kt:203`; FAB transitions at `EditorScreen.kt:594`-`EditorScreen.kt:615`; rewrite chip transitions at `EditorScreen.kt:644`-`EditorScreen.kt:665`; settings content transitions at `SettingsDialog.kt:310`, `SettingsDialog.kt:367`-`SettingsDialog.kt:370`, and `SettingsDialog.kt:375`.
- `spring`: token helpers at `DesignTokens.kt:78`-`DesignTokens.kt:88`; assistant sheet drag settle uses `DesignTokens.Motion.settleSpring()` at `EditorScreen.kt:167`-`EditorScreen.kt:170`.
- `LaunchedEffect { ... animate... }`: assistant sheet presentation uses `Animatable.animateTo` in a `LaunchedEffect` at `EditorScreen.kt:142`-`EditorScreen.kt:158`; projects drawer uses `LaunchedEffect(Unit)` to flip `drawerVisible` at `ProjectsDialog.kt:114`-`ProjectsDialog.kt:116`.
- `Crossfade`: settings provider content at `SettingsDialog.kt:367`-`SettingsDialog.kt:371`.
- `animate*AsState` and `updateTransition`: none found.

Findings: Motion durations are centralized in `DesignTokens.Motion` at `DesignTokens.kt:64`-`DesignTokens.kt:89`, but there is no Compose Material `MotionScheme` integration and no Reduce Motion integration. Tweens are used for drawer, FAB, sheet, rewrite chip, and provider content transitions; these should be replaced with platform-consistent expressive motion tokens/springs or removed where decorative. No duration over 500ms was found; the highest token is 420ms at `DesignTokens.kt:72`.

## 7. Accessibility audit

Touch targets:
- Most buttons/cards use 48dp+ minimums: `DesignTokens.Touch.minTarget = 48.dp` at `DesignTokens.kt:28`-`DesignTokens.kt:30`; suggestion cards use it at `SuggestionCard.kt:47`; project rows at `ProjectsDialog.kt:410`; primary assistant button at `AssistantPanel.kt:470`; rewrite chips at `RewriteChipBar.kt:83`.
- Obvious sub-48 standalone clickable targets were not found for `IconButton` because Compose `IconButton` supplies a 48dp minimum by default and several explicit icon buttons use `DesignTokens.Touch.minTarget` (`AssistantPanel.kt:618`-`AssistantPanel.kt:623`, `ProjectsDialog.kt:453`-`ProjectsDialog.kt:455`). Small `Icon` sizes such as 14/16/18/20dp are decorative or inside larger click targets (`EditorScreen.kt:323`, `EditorScreen.kt:629`, `SettingsDialog.kt:514`, `ExportSheet.kt:125`).

Content descriptions:
- Good standalone clickable descriptions: menu `Open songs drawer` at `EditorScreen.kt:311`, export `Export` at `EditorScreen.kt:383`, settings `Settings` at `EditorScreen.kt:393`, drawer close `Close drawer` at `ProjectsDialog.kt:254`, clear search `Clear search` at `ProjectsDialog.kt:239`, close buttons in dialogs at `TemplatesDialog.kt:80`, `ExportSheet.kt:74`, `RewriteDialog.kt:84`, and key visibility at `SettingsDialog.kt:567`.
- Decorative null icons inside buttons are correctly null in many places: `WelcomeScreen.kt:179`, `ProjectsDialog.kt:269`, `ExportSheet.kt:125`, `RewriteDialog.kt:70`, `RewriteChipBar.kt:52`, `AssistantPanel.kt:488`.
- Potential issue: `HelpButton` sets a semantics contentDescription on the `IconButton` at `AssistantPanel.kt:620`-`AssistantPanel.kt:622` and the child icon has `contentDescription = null` at `AssistantPanel.kt:624`-`AssistantPanel.kt:627`; this is acceptable and avoids duplicate announcement.
- Potential issue: delete buttons all expose the generic `Delete` at `ProjectsDialog.kt:453`-`ProjectsDialog.kt:460`; better description should include the project title to distinguish repeated controls.
- Redundant descriptions: none obvious; null decorative icons inside labeled buttons should not be announced separately.

Contrast estimates from static dark tokens, using WCAG 2.2 targets of 4.5:1 for body text and 3:1 for large text/non-text UI:
- `primary #4F46E5` / `onPrimary #FFFFFF`: ~6.29:1, passes body (`Color.kt:11`, `Theme.kt:15`).
- `background #0A0A0A` / `onBackground #FFFFFF`: ~19.8:1, passes (`Color.kt:5`, `Theme.kt:30`).
- `surfaceContainer #1A1A1A` / `onSurface #FFFFFF`: ~17.4:1, passes (`Color.kt:7`, `Theme.kt:28`, `Theme.kt:31`).
- `surfaceContainer #1A1A1A` / `onSurfaceVariant #B3B3B3`: ~8.3:1, passes (`Color.kt:7`, `Color.kt:35`, `Theme.kt:32`).
- Muted text with alpha can fail body contrast: `onSurfaceVariant.copy(alpha = 0.6f)` appears in assistant labels at `AssistantPanel.kt:360`-`AssistantPanel.kt:368`, settings helper text at `SettingsDialog.kt:381`-`SettingsDialog.kt:385`, and provider helper text at `SettingsDialog.kt:535`-`SettingsDialog.kt:544`; approximated over `#1A1A1A`, this is around 4.1:1 and below 4.5:1 for 11-12sp body/helper text. `WhiteLow #666666` over `#0A0A0A` is ~3.45:1 (`Color.kt:36`), acceptable for large/non-text but not normal body.
- `primaryContainer #6366F1` / `onPrimaryContainer #FFFFFF` is ~4.47:1 (`Color.kt:10`, `Theme.kt:17`), just under 4.5 for normal text; avoid body-size text on that pair.

## 8. Junk/dead code

Baseline lint report at `/Users/tylermanring/Documents/RhymeAI/android/app/build/reports/lint-results-debug.txt` reports `0 errors, 18 warnings` at `lint-results-debug.txt:156`.

Warning ids and primary refs:
- `InternalInsetResource`: `android/app/src/main/kotlin/com/rhymeai/app/ui/components/SettingsDialog.kt:295` (`lint-results-debug.txt:1`).
- `OldTargetApi`: `android/app/build.gradle.kts:26` (`lint-results-debug.txt:13`).
- `GradleDependency`: `android/app/build.gradle.kts:60` core-ktx (`lint-results-debug.txt:36`), `build.gradle.kts:61` activity-compose (`lint-results-debug.txt:39`), `build.gradle.kts:69` navigation-compose (`lint-results-debug.txt:42`), `build.gradle.kts:71` lifecycle-runtime-compose (`lint-results-debug.txt:45`), `build.gradle.kts:72` lifecycle-viewmodel-compose (`lint-results-debug.txt:48`), `build.gradle.kts:74` datastore-preferences (`lint-results-debug.txt:51`), `build.gradle.kts:76` generativeai (`lint-results-debug.txt:54`).
- `DiscouragedApi`: `android/app/src/main/kotlin/com/rhymeai/app/ui/components/SettingsDialog.kt:295` (`lint-results-debug.txt:65`).
- `ObsoleteSdkInt`: `android/app/src/main/res/mipmap-anydpi-v26` (`lint-results-debug.txt:73`).
- `AutoboxingStateCreation` information: `android/app/src/main/kotlin/com/rhymeai/app/ui/components/SettingsDialog.kt:153` (`lint-results-debug.txt:84`).
- `UsableSpace`: `android/app/src/main/kotlin/com/rhymeai/app/ui/components/SettingsDialog.kt:735` (`lint-results-debug.txt:103`).
- `IconLauncherShape`: `android/app/src/main/res/mipmap-hdpi/ic_launcher.png`, `mipmap-mdpi/ic_launcher.png`, `mipmap-xhdpi/ic_launcher.png`, `mipmap-xxhdpi/ic_launcher.png`, `mipmap-xxxhdpi/ic_launcher.png` (`lint-results-debug.txt:124`-`lint-results-debug.txt:128`).
- `MonochromeLauncherIcon`: `android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml:2` (`lint-results-debug.txt:140`).

Detekt is not configured: no detekt plugin/config/task references were found under `android/`. TODO/FIXME/HACK marker search under Android source returned none. Lint did not flag `UnusedResources`; no unused drawable/resource findings are present in the baseline report.

## 9. Bad-animation register

Replace/delete candidates for cleanup/enhancement:
- Projects drawer scrim fade: `fadeIn`/`fadeOut` tweens at `ProjectsDialog.kt:166`-`ProjectsDialog.kt:170`; should be tied to system back/predictive back and reduced-motion behavior.
- Projects drawer panel slide/fade: `slideInHorizontally`/`slideOutHorizontally` plus fade tweens at `ProjectsDialog.kt:183`-`ProjectsDialog.kt:192`; replace with expressive origin motion or platform drawer/navigation component behavior.
- Settings dialog container `animateContentSize` tween: `SettingsDialog.kt:303`-`SettingsDialog.kt:312`; can create layout swimming while editing provider/model fields.
- Settings provider content `Crossfade` tween: `SettingsDialog.kt:367`-`SettingsDialog.kt:371`; fades content instead of preserving origin/structure.
- Settings nested `animateContentSize` tween: `SettingsDialog.kt:372`-`SettingsDialog.kt:376`; duplicates the outer content-size animation.
- Assistant sheet presentation/dismiss tweens: `EditorScreen.kt:142`-`EditorScreen.kt:158`, `EditorScreen.kt:174`-`EditorScreen.kt:179`, `EditorScreen.kt:196`-`EditorScreen.kt:208`; use drag-linked sheet behavior with reduced-motion branch.
- UnBlock FAB enter/exit tweens: `EditorScreen.kt:592`-`EditorScreen.kt:617`; consider deleting decorative slide/fade or replacing with FAB container transform tied to sheet origin.
- Rewrite chip bar enter/exit tweens: `EditorScreen.kt:642`-`EditorScreen.kt:667`; replace with selection-toolbar behavior or reduced-motion-safe fade-free state change.

## 10. Per-screen polish gap list

WelcomeScreen: Solid baseline but still closer to flat M3 than Expressive. The brand icon elevation mixes tonal and shadow elevation at `WelcomeScreen.kt:81`-`WelcomeScreen.kt:84`; keep the floating chrome idea but make the icon shell intentional and tokenized. Card actions at `WelcomeScreen.kt:160`-`WelcomeScreen.kt:198` are accessible and simple, but could use stronger hierarchy and a more lyric-first composition while preserving Android card conventions.

EditorScreen: The editor is the core surface and is appropriately text-first (`EditorScreen.kt:488`, `EditorScreen.kt:543`), but layout math has several hard-coded typographic estimates (`EditorScreen.kt:425`, `EditorScreen.kt:441`) and bottom rest space (`DesignTokens.kt:34`) that should be validated against font scale, IME, and large screens. The TopAppBar/actions at `EditorScreen.kt:306`-`EditorScreen.kt:404` are conventional, but the FAB and rewrite chip animations at `EditorScreen.kt:592`-`EditorScreen.kt:667` need cleanup.

AssistantPanel: Functionality is rich, but the panel is dense and form-like. Controls span text fields, dropdowns, segmented buttons, sliders, switches, and help dialogs (`AssistantPanel.kt:132`, `AssistantPanel.kt:237`, `AssistantPanel.kt:299`, `AssistantPanel.kt:341`, `AssistantPanel.kt:385`, `AssistantPanel.kt:640`) without a strong visual hierarchy. Literal sizing (`AssistantPanel.kt:140`, `AssistantPanel.kt:243`) and muted helper contrast (`AssistantPanel.kt:360`-`AssistantPanel.kt:368`, `AssistantPanel.kt:523`-`AssistantPanel.kt:527`) need polish.

ProjectsDialog/ProjectsDrawer: This is implemented as a custom side drawer (`ProjectsDialog.kt:158`-`ProjectsDialog.kt:209`) rather than platform navigation chrome, which is acceptable for a project picker overlay but needs predictive-back/reduced-motion work. Delete controls repeat a generic description at `ProjectsDialog.kt:453`-`ProjectsDialog.kt:460`; drawer animation tweens at `ProjectsDialog.kt:166`-`ProjectsDialog.kt:192` are the highest-priority motion cleanup.

TemplatesDialog: Simple modal card list (`TemplatesDialog.kt:43`-`TemplatesDialog.kt:124`) with good 48dp card minimums at `TemplatesDialog.kt:92`-`TemplatesDialog.kt:97`. It needs stronger empty/selection affordance and better large-screen treatment; current max width is borrowed from drawer tokens at `TemplatesDialog.kt:56`, which should become a dialog-specific token.

SettingsDialog: Most crowded and highest-risk surface. It mixes provider selection, local model download/copy/load, API keys, model selection, save state, network/disk validation, and animations in one scrollable dialog (`SettingsDialog.kt:338`-`SettingsDialog.kt:665`). The internal status-bar resource lookup at `SettingsDialog.kt:295` is already linted; `Crossfade`/`animateContentSize` at `SettingsDialog.kt:310` and `SettingsDialog.kt:367`-`SettingsDialog.kt:375` should be removed or replaced. Muted 11-12sp text using 0.6 alpha needs contrast review.

RewriteDialog: Clear structure and correct 48dp action buttons at `RewriteDialog.kt:174`-`RewriteDialog.kt:202`, but it is visually plain for an AI preview surface. The preview container uses a primary tint and border at `RewriteDialog.kt:122`-`RewriteDialog.kt:128`; refine as a floating overlay with explicit before/after affordance and ensure max preview height `240.dp` at `RewriteDialog.kt:159` works at font scale.

ExportSheet: Straightforward picker with 64dp format rows at `ExportSheet.kt:107`-`ExportSheet.kt:137`. It uses a generic Dialog as a sheet-like surface (`ExportSheet.kt:43`-`ExportSheet.kt:49`) without modal bottom-sheet semantics or drag affordance. The 36dp icon well at `ExportSheet.kt:121` is decorative but should be tokenized.

RewriteChipBar: Selection toolbar is useful but custom (`RewriteChipBar.kt:40`-`RewriteChipBar.kt:87`). It uses horizontal scroll and 96dp minimum chips at `RewriteChipBar.kt:82`-`RewriteChipBar.kt:84`, which works for touch but may crowd small phones. Replace entrance tweens in `EditorScreen.kt:642`-`EditorScreen.kt:667` with platform selection-toolbar behavior or reduced-motion-safe state.

SuggestionCard: Compact suggestion rows use M3 `OutlinedCard` with 48dp min height (`SuggestionCard.kt:43`-`SuggestionCard.kt:53`) and serif lyric text (`SuggestionCard.kt:96`-`SuggestionCard.kt:101`). The trailing chevron is decorative/null (`SuggestionCard.kt:121`-`SuggestionCard.kt:125`), which is fine because the card itself is clickable; visual polish should emphasize rhyme/syllable metadata without making rows feel like generic settings cells.

RhymeSchemeDisplay: Useful technical visualization, but currently a 160dp capped scrollable mini-panel (`RhymeSchemeDisplay.kt:37`-`RhymeSchemeDisplay.kt:49`) with 12sp monospace rows (`RhymeSchemeDisplay.kt:61`-`RhymeSchemeDisplay.kt:85`). It needs better lyric hierarchy and tokenized height/row rhythm before shipping as a polished Expressive element.
