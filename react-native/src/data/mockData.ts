import type { AppearanceName } from '../theme';

export type ProviderId = 'gemini' | 'openai' | 'claude' | 'on_device';

export interface ProviderOptionItem {
  readonly id: ProviderId;
  readonly label: string;
  readonly subtitle: string;
}

export interface ModelDownloadItem {
  readonly id: string;
  readonly title: string;
  readonly badge?: string;
  readonly subtitle: string;
  readonly sizeLabel: string;
  readonly isDownloaded: boolean;
  readonly isSelected: boolean;
}

export type EditorToggleId =
  | 'rhymeFamilies'
  | 'syllableGuide'
  | 'stressIpa'
  | 'beatGrid'
  | 'wholeSongContext'
  | 'highlightSuggestionRhymes';

export interface EditorToggleItem {
  readonly id: EditorToggleId;
  readonly label: string;
  readonly description: string;
  readonly defaultValue: boolean;
}

export interface AppearanceChoiceItem {
  readonly id: AppearanceName;
  readonly label: string;
  readonly subtitle: string;
}

export interface MockSuggestion {
  readonly id: string;
  readonly line: string;
  readonly rationale: string;
  readonly rhymeTag: string;
}

export const INITIAL_SONG_TITLE = 'UI Prosody Song';

export const INITIAL_SONG_LYRICS = [
  '[Verse]',
  'yellow music',
  'follow music',
  'mellow music',
  'Streetlights humming down the hollow lane',
  'Shadows leaning through the window pane',
  'Paper folded in a coat pocket night',
  'Tracing rhythms by the kitchen light',
  'Every syllable is catching the glow',
  'Soft percussion in the undertow',
  'Hold the cadence till the chorus breaks',
  'Counting measures while the city wakes',
  '',
  '[Chorus]',
  'Keep the melody alive on the page',
  'Turn the quiet room into a stage',
  'Every echo finds a place to land',
  'Steady tempo in a writer hand',
  'Sing it back until the corners shine',
  'Let the hook settle line by line',
  '',
  '[Verse 2]',
  'Coffee cooling by the notebook spine',
  'Half a stanza on a dotted line',
  'Subway rumble underneath the floor',
  'Two more bars before we hit the door',
  'Words are drifting like a radio wave',
  'Saving every honest phrase we gave',
  '',
  '[Bridge]',
  'Drop the volume to a whispered beat',
  'Hear the meter moving down the street',
  'Final cadence rolling clear and bright',
  'Last line resting in the open light',
].join('\n');

export const TOOLBAR_COPY = {
  notebookLabel: 'Song Notebook',
  insertSectionLabel: 'Insert section',
  settingsLabel: 'Open settings',
  savedBadge: 'Saved',
  wordSuffix: 'w',
  lineSuffix: 'lines',
  titlePlaceholder: 'Song title',
  lyricsPlaceholder: 'Start writing lyrics...',
  editHint: 'Tap lyrics to edit',
  doneEditingLabel: 'Done',
  unblockLabel: 'UnBlock',
  unblockA11yLabel: 'Open AI suggestions',
  micA11yLabel: 'Voice dictation',
  micMockTitle: 'Voice Dictation',
  micMockBody: 'Voice dictation is not wired in this experimental mock-data build.',
  notebookMockTitle: 'Song Notebook',
  notebookMockBody: 'Multi-song library persistence is not wired in this experimental build.',
  defaultInsertedSection: '[Bridge]',
} as const;

export const SETTINGS_COPY = {
  screenTitle: 'Settings',
  closeLabel: 'Done',
  tabs: [
    { id: 'general', label: 'General' },
    { id: 'editor', label: 'Editor' },
  ] as const,
  aiSetupHeading: 'AI setup',
  aiProviderHeading: 'AI Provider',
  aiProviderCaption:
    'Mock preview only — no API keys are stored and no network requests are sent.',
  onDeviceHeading: 'On-Device Model',
  recommendedDownloadsHeading: 'Recommended Downloads',
  appearanceHeading: 'Appearance',
  editorTogglesHeading: 'Writing & Prosody',
  selectedStatus: 'Selected',
  downloadedStatus: 'Downloaded',
  downloadAction: 'Download',
  deleteAction: 'Delete',
  deleteConfirmTitlePrefix: 'Delete ',
  deleteConfirmTitleSuffix: '?',
  deleteConfirmMessageSuffix: ' will be freed on this device. You can download it again later.',
  cancelAction: 'Cancel',
} as const;

export const PROVIDER_OPTIONS: readonly ProviderOptionItem[] = [
  { id: 'on_device', label: 'On-device', subtitle: 'Runs local Gemma mock suggestions' },
  { id: 'gemini', label: 'Gemini', subtitle: 'Cloud provider (mock mode)' },
  { id: 'openai', label: 'OpenAI', subtitle: 'Cloud provider (mock mode)' },
  { id: 'claude', label: 'Claude', subtitle: 'Cloud provider (mock mode)' },
];

export const INITIAL_GEMMA_MODELS: readonly ModelDownloadItem[] = [
  {
    id: 'gemma-4-e2b',
    title: 'RhymeAI Gemma 4 E2B',
    badge: 'Recommended',
    subtitle: 'Recommended for phone and tablet',
    sizeLabel: '3.43 GB',
    isDownloaded: true,
    isSelected: true,
  },
  {
    id: 'gemma-4-e4b',
    title: 'RhymeAI Gemma 4 E4B',
    subtitle: 'Higher capacity model for devices with more memory',
    sizeLabel: '5.80 GB',
    isDownloaded: false,
    isSelected: false,
  },
];

export const APPEARANCE_CHOICES: readonly AppearanceChoiceItem[] = [
  { id: 'ink', label: 'Ink', subtitle: 'Editorial crisp monochrome' },
  { id: 'paper', label: 'Paper', subtitle: 'Warm notebook sheet' },
  { id: 'graphite', label: 'Graphite', subtitle: 'Dark low-glare studio' },
];

export const EDITOR_TOGGLES: readonly EditorToggleItem[] = [
  {
    id: 'rhymeFamilies',
    label: 'Rhyme Families',
    description: 'Color matching end-rhyme lines in the lyric view',
    defaultValue: true,
  },
  {
    id: 'syllableGuide',
    label: 'Syllable Guide',
    description: 'Show per-line cadence hints beside lyrics',
    defaultValue: true,
  },
  {
    id: 'stressIpa',
    label: 'Stress + IPA',
    description: 'Preview pronunciation meter on selected lines',
    defaultValue: false,
  },
  {
    id: 'beatGrid',
    label: 'Beat Grid',
    description: 'Align bar markers to song tempo',
    defaultValue: false,
  },
  {
    id: 'wholeSongContext',
    label: 'Whole Song Context',
    description: 'Include earlier stanzas when suggesting lines',
    defaultValue: true,
  },
  {
    id: 'highlightSuggestionRhymes',
    label: 'Highlight Suggestion Rhymes',
    description: 'Mark matching rhyme sounds in suggestion cards',
    defaultValue: true,
  },
];

export const ASSISTANT_COPY = {
  title: 'Assistant',
  closeA11yLabel: 'Close assistant',
  dragHandleA11yLabel: 'Assistant sheet handle',
  localBadge: 'Local AI · Mock Ready',
  contextThemeLabel: 'Context & Theme',
  contextThemePlaceholder: 'What is this song about?',
  rhymeSchemeLabel: 'Rhyme Scheme',
  rhymeSchemePlaceholder: 'e.g. AABBCC',
  rhymeDensityLabel: 'Rhyme Density',
  complexityLabel: 'Complexity',
  targetLineLabel: 'Target Line',
  targetLinePlaceholder: 'Optional anchor line to rhyme with',
  densityOptions: [
    { id: 'light', label: 'Light' },
    { id: 'balanced', label: 'Balanced' },
    { id: 'dense', label: 'Dense' },
  ] as const,
  complexityOptions: [
    { id: 'direct', label: 'Direct' },
    { id: 'vivid', label: 'Vivid' },
    { id: 'intricate', label: 'Intricate' },
  ] as const,
  suggestAction: 'Suggest Next Line',
  suggestingAction: 'Drafting lines...',
  suggestionsHeading: 'Suggestions',
  applyAction: 'Apply',
  applyA11yPrefix: 'Apply suggestion: ',
  emptyHint: 'Tap Suggest Next Line to preview mock lyric continuations.',
} as const;

export const MOCK_SUGGESTIONS: readonly MockSuggestion[] = [
  {
    id: 'sug-1',
    line: 'Silver static fading into morning gold',
    rationale: 'Continues the late-night street imagery with a clean open cadence.',
    rhymeTag: 'A-rhyme',
  },
  {
    id: 'sug-2',
    line: 'Footsteps keeping meter in the amber glow',
    rationale: 'Echoes the glow / undertow vowel family from Verse 1.',
    rhymeTag: 'B-rhyme',
  },
  {
    id: 'sug-3',
    line: 'Leave a single candle burning through the night',
    rationale: 'Locks back to the night / light closing pair with a lift into the hook.',
    rhymeTag: 'C-rhyme',
  },
];
