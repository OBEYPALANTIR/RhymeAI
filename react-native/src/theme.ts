import { Platform, StyleSheet } from 'react-native';

export type AppearanceName = 'ink' | 'paper' | 'graphite';

export interface ColorPalette {
  readonly primary: string;
  readonly onPrimary: string;
  readonly background: string;
  readonly surface: string;
  readonly surfaceContainerLow: string;
  readonly surfaceContainer: string;
  readonly surfaceContainerHigh: string;
  readonly surfaceContainerHighest: string;
  readonly onSurface: string;
  readonly onSurfaceMuted: string;
  readonly onSurfaceSubtle: string;
  readonly outline: string;
  readonly outlineStrong: string;
  readonly placeholder: string;
  readonly selection: string;
  readonly error: string;
  readonly onError: string;
  readonly success: string;
  readonly onSuccess: string;
  readonly successContainer: string;
  readonly onSuccessContainer: string;
  readonly warning: string;
  readonly onWarning: string;
  readonly recording: string;
  readonly scrim: string;
}

export const palettes: Readonly<Record<AppearanceName, ColorPalette>> = {
  ink: {
    primary: '#050505',
    onPrimary: '#FCFCF8',
    background: '#FCFCF8',
    surface: '#FCFCF8',
    surfaceContainerLow: '#F7F7F2',
    surfaceContainer: '#EFEFE9',
    surfaceContainerHigh: '#E5E5DE',
    surfaceContainerHighest: '#DADAD2',
    onSurface: '#050505',
    onSurfaceMuted: '#4D4D48',
    onSurfaceSubtle: '#666660',
    outline: '#B5B5AD',
    outlineStrong: '#5E5E58',
    placeholder: '#5E5E58',
    selection: '#DADAD2',
    error: '#B3261E',
    onError: '#FFFFFF',
    success: '#047857',
    onSuccess: '#FFFFFF',
    successContainer: '#D1FAE5',
    onSuccessContainer: '#064E3B',
    warning: '#92400E',
    onWarning: '#FFFFFF',
    recording: '#B3261E',
    scrim: '#050505',
  },
  paper: {
    primary: '#302E2A',
    onPrimary: '#FFF9EB',
    background: '#F3EEDF',
    surface: '#F8F3E6',
    surfaceContainerLow: '#EFE8D7',
    surfaceContainer: '#E8E0CE',
    surfaceContainerHigh: '#DDD4BF',
    surfaceContainerHighest: '#D2C8B0',
    onSurface: '#302E2A',
    onSurfaceMuted: '#5D574E',
    onSurfaceSubtle: '#6E675C',
    outline: '#B7AC94',
    outlineStrong: '#696257',
    placeholder: '#5D574E',
    selection: '#D8CDB4',
    error: '#B3261E',
    onError: '#FFFFFF',
    success: '#047857',
    onSuccess: '#FFFFFF',
    successContainer: '#D1FAE5',
    onSuccessContainer: '#064E3B',
    warning: '#92400E',
    onWarning: '#FFFFFF',
    recording: '#B3261E',
    scrim: '#302E2A',
  },
  graphite: {
    primary: '#F6F2E8',
    onPrimary: '#171716',
    background: '#171716',
    surface: '#1C1C1B',
    surfaceContainerLow: '#20201E',
    surfaceContainer: '#232321',
    surfaceContainerHigh: '#2B2B28',
    surfaceContainerHighest: '#343430',
    onSurface: '#F6F2E8',
    onSurfaceMuted: '#C4BEB3',
    onSurfaceSubtle: '#9B968C',
    outline: '#484843',
    outlineStrong: '#7B766D',
    placeholder: '#AAA49A',
    selection: '#41413D',
    error: '#FFB4AB',
    onError: '#690005',
    success: '#6EE7B7',
    onSuccess: '#003824',
    successContainer: '#005235',
    onSuccessContainer: '#90F7C4',
    warning: '#FFB95B',
    onWarning: '#4A2800',
    recording: '#FF8A80',
    scrim: '#000000',
  },
};

const lightRhymeColors: readonly string[] = [
  '#B91C1C',
  '#92400E',
  '#166534',
  '#0369A1',
  '#6D28D9',
  '#BE185D',
  '#9A3412',
  '#155E75',
  '#047857',
  '#7E22CE',
  '#854D0E',
  '#3F6212',
];

const graphiteRhymeColors: readonly string[] = [
  '#FCA5A5',
  '#FCD34D',
  '#86EFAC',
  '#7DD3FC',
  '#C4B5FD',
  '#F9A8D4',
  '#FDBA74',
  '#67E8F9',
  '#A7F3D0',
  '#E9D5FF',
  '#FEF08A',
  '#BEF264',
];

export const rhymePalettes: Readonly<Record<AppearanceName, readonly string[]>> = {
  ink: lightRhymeColors,
  paper: lightRhymeColors,
  graphite: graphiteRhymeColors,
};

const lightSyllableColors: readonly [string, string, string, string] = [
  '#047857',
  '#0369A1',
  '#7E22CE',
  '#B91C1C',
];

const graphiteSyllableColors: readonly [string, string, string, string] = [
  '#6EE7B7',
  '#93C5FD',
  '#D8B4FE',
  '#FDA4AF',
];

export const syllablePalettes: Readonly<
  Record<AppearanceName, readonly [string, string, string, string]>
> = {
  ink: lightSyllableColors,
  paper: lightSyllableColors,
  graphite: graphiteSyllableColors,
};

const serifFontFamily = Platform.select({
  ios: 'Georgia',
  android: 'serif',
  default: 'serif',
});

const sansFontFamily = Platform.select({
  ios: 'System',
  android: 'sans-serif',
  default: 'sans-serif',
});

export const typography = {
  displayLg: {
    fontFamily: serifFontFamily,
    fontSize: 44,
    fontWeight: '700' as const,
    lineHeight: 52,
    letterSpacing: 0,
  },
  displayMd: {
    fontFamily: serifFontFamily,
    fontSize: 40,
    fontWeight: '700' as const,
    lineHeight: 48,
    letterSpacing: 0,
  },
  headlineLg: {
    fontFamily: serifFontFamily,
    fontSize: 32,
    fontWeight: '700' as const,
    lineHeight: 40,
    letterSpacing: 0,
  },
  headlineMd: {
    fontFamily: serifFontFamily,
    fontSize: 28,
    fontWeight: '700' as const,
    lineHeight: 36,
    letterSpacing: 0,
  },
  editorTitle: {
    fontFamily: serifFontFamily,
    fontSize: 34,
    fontWeight: '700' as const,
    lineHeight: 42,
    letterSpacing: 0,
  },
  titleLg: {
    fontFamily: sansFontFamily,
    fontSize: 20,
    fontWeight: '500' as const,
    lineHeight: 28,
    letterSpacing: 0,
  },
  titleMd: {
    fontFamily: sansFontFamily,
    fontSize: 16,
    fontWeight: '500' as const,
    lineHeight: 24,
    letterSpacing: 0,
  },
  bodyLg: {
    fontFamily: sansFontFamily,
    fontSize: 16,
    fontWeight: '400' as const,
    lineHeight: 24,
    letterSpacing: 0,
  },
  lyricBody: {
    fontFamily: sansFontFamily,
    fontSize: Platform.select({ android: 17, ios: 16, default: 16 }) ?? 16,
    fontWeight: '400' as const,
    lineHeight: Platform.select({ android: 27, ios: 25, default: 25 }) ?? 25,
    letterSpacing: 0,
  },
  bodyMd: {
    fontFamily: sansFontFamily,
    fontSize: 14,
    fontWeight: '400' as const,
    lineHeight: 20,
    letterSpacing: 0,
  },
  caption: {
    fontFamily: sansFontFamily,
    fontSize: 13,
    fontWeight: '400' as const,
    lineHeight: 16,
    letterSpacing: 0,
  },
  bodySm: {
    fontFamily: sansFontFamily,
    fontSize: 12,
    fontWeight: '400' as const,
    lineHeight: 16,
    letterSpacing: 0,
  },
  labelMd: {
    fontFamily: sansFontFamily,
    fontSize: 12,
    fontWeight: '500' as const,
    lineHeight: 16,
    letterSpacing: 0.4,
  },
} as const;

export const spacing = {
  unit: 4,
  xxs: 4,
  xs: 8,
  sm: 12,
  md: 20,
  lg: 24,
  xl: 32,
  xxl: 52,
  rhythmTight: 8,
  rhythmRelated: 13,
  rhythmStandard: 21,
  rhythmSection: 34,
  rhythmPrimary: 55,
  hairline: StyleSheet.hairlineWidth,
  editorHorizontal: Platform.select({ android: 21, ios: 20, default: 20 }) ?? 20,
  editorMaxWidth: 740,
  editorBottomRest: Platform.select({ android: 120, ios: 96, default: 96 }) ?? 96,
  sheetHandleWidth: 52,
  sheetHandleHeight: 4,
} as const;

export const radius = {
  none: 0,
  xs: 6,
  sm: 8,
  md: 10,
  lg: 12,
  xl: 14,
  xxl: 16,
  sheet: 22,
  pill: 999,
} as const;

export const touch = {
  minTarget: Platform.select({ android: 48, ios: 44, default: 44 }) ?? 44,
  comfortable: 56,
  fab: 55,
} as const;

export const motion = {
  fast: 160,
  standard: 260,
  settle: 420,
  pressScale: 0.98,
} as const;

export const opacity = {
  scrim: 0.42,
  graphiteScrim: 0.55,
  pressed: 0.86,
  sheetGrabber: 0.45,
  frostedVeil: 0.6,
  savedStatus: 0.8,
} as const;

export function translucentVeil(hexColor: string, alpha: number): string {
  const cleaned = hexColor.replace('#', '');
  const full =
    cleaned.length === 3
      ? cleaned
          .split('')
          .map((ch) => ch + ch)
          .join('')
      : cleaned;
  const parsed = Number.parseInt(full, 16);
  if (Number.isNaN(parsed)) {
    return hexColor;
  }
  const r = (parsed >> 16) & 255;
  const g = (parsed >> 8) & 255;
  const b = parsed & 255;
  const clamped = Math.max(0, Math.min(1, alpha));
  return `rgba(${r}, ${g}, ${b}, ${clamped})`;
}

export function getFloatingShadow(
  palette: ColorPalette,
  reduceTransparency: boolean,
  highContrast: boolean,
) {
  const contactOnly = reduceTransparency || highContrast;
  return Platform.select({
    ios: {
      shadowColor: palette.primary,
      shadowOffset: { width: 0, height: contactOnly ? 1 : 4 },
      shadowOpacity: contactOnly ? 0.14 : 0.22,
      shadowRadius: contactOnly ? 2 : 12,
    },
    android: {
      elevation: contactOnly ? 2 : 6,
    },
    default: {},
  });
}
