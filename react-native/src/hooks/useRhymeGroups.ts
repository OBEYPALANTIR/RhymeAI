import { useMemo } from 'react';
import { computeRhymeGroups, LineRhymeInfo } from '../utils/rhyme';

export interface ColoredLyricLine extends LineRhymeInfo {
  readonly color: string | null;
}

export function useRhymeGroups(
  lyrics: string,
  rhymeColors: readonly string[],
  enabled: boolean,
): readonly ColoredLyricLine[] {
  return useMemo(() => {
    const grouped = computeRhymeGroups(lyrics);
    return grouped.map((item) => {
      const color =
        enabled && item.groupIndex !== null && rhymeColors.length > 0
          ? rhymeColors[item.groupIndex % rhymeColors.length]
          : null;
      return {
        ...item,
        color,
      };
    });
  }, [lyrics, rhymeColors, enabled]);
}
