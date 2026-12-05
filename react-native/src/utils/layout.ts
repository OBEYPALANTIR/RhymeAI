export const DEFAULT_CHROME_CLEARANCE_SPACING = 24;

/**
 * Computes bottom content padding for the lyric ScrollView so the floating
 * UnBlock pill and mic button never clip the last lines of a song while
 * keeping the viewport itself unclipped behind those controls.
 */
export function editorBottomPadding(
  chromeHeight: number,
  safeBottom: number,
  keyboardHeight: number,
  extraSpacing: number = DEFAULT_CHROME_CLEARANCE_SPACING,
): number {
  const safeChrome = Math.max(0, chromeHeight);
  const safeInset = Math.max(0, safeBottom);
  const safeKeyboard = Math.max(0, keyboardHeight);
  const safeExtra = Math.max(0, extraSpacing);

  if (safeKeyboard > 0) {
    return safeKeyboard + safeExtra;
  }

  return safeChrome + safeInset + safeExtra;
}

export function countWords(text: string): number {
  const trimmed = text.trim();
  if (!trimmed) return 0;
  return trimmed
    .split('\n')
    .filter((line) => !/^\s*\[[^\]]+\]\s*$/.test(line))
    .join(' ')
    .trim()
    .split(/\s+/)
    .filter(Boolean).length;
}

export function countLyricLines(text: string): number {
  return text
    .split('\n')
    .map((line) => line.trim())
    .filter((line) => line.length > 0 && !/^\[[^\]]+\]$/.test(line)).length;
}
