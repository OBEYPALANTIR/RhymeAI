export interface LineRhymeInfo {
  readonly lineIndex: number;
  readonly text: string;
  readonly isSectionHeader: boolean;
  readonly rhymeKey: string | null;
  readonly groupIndex: number | null;
}

const SECTION_HEADER_PATTERN = /^\s*\[[^\]]+\]\s*$/;
const LAST_WORD_PATTERN = /([a-zA-Z]+)[^a-zA-Z]*$/;
const FINAL_VOWEL_CLUSTER_PATTERN = /([aeiouy]+[^aeiouy]*)$/;

export function isSectionHeaderLine(line: string): boolean {
  return SECTION_HEADER_PATTERN.test(line);
}

export function extractEndRhymeKey(line: string): string | null {
  const trimmed = line.trim();
  if (!trimmed || isSectionHeaderLine(trimmed)) {
    return null;
  }

  const wordMatch = LAST_WORD_PATTERN.exec(trimmed);
  if (!wordMatch) {
    return null;
  }

  const word = wordMatch[1].toLowerCase();
  const vowelMatch = FINAL_VOWEL_CLUSTER_PATTERN.exec(word);
  return vowelMatch ? vowelMatch[1] : word;
}

export function computeRhymeGroups(lyrics: string): readonly LineRhymeInfo[] {
  const lines = lyrics.split('\n');
  const keyCounts = new Map<string, number>();
  const rawKeys: (string | null)[] = lines.map((line) => {
    const key = extractEndRhymeKey(line);
    if (key) {
      keyCounts.set(key, (keyCounts.get(key) ?? 0) + 1);
    }
    return key;
  });

  const groupAssignments = new Map<string, number>();
  let nextGroup = 0;

  return lines.map((text, lineIndex) => {
    const isHeader = isSectionHeaderLine(text);
    const rhymeKey = rawKeys[lineIndex];
    let groupIndex: number | null = null;

    if (rhymeKey && (keyCounts.get(rhymeKey) ?? 0) >= 2) {
      const existing = groupAssignments.get(rhymeKey);
      if (existing !== undefined) {
        groupIndex = existing;
      } else {
        groupIndex = nextGroup;
        groupAssignments.set(rhymeKey, nextGroup);
        nextGroup += 1;
      }
    }

    return {
      lineIndex,
      text,
      isSectionHeader: isHeader,
      rhymeKey,
      groupIndex,
    };
  });
}
