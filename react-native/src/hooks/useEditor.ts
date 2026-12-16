import { useCallback, useMemo, useState } from 'react';
import {
  INITIAL_SONG_LYRICS,
  INITIAL_SONG_TITLE,
  TOOLBAR_COPY,
} from '../data/mockData';
import { countLyricLines, countWords } from '../utils/layout';

export interface UseEditorResult {
  readonly title: string;
  readonly lyrics: string;
  readonly isFocused: boolean;
  readonly wordCount: number;
  readonly lineCount: number;
  readonly setTitle: (next: string) => void;
  readonly setLyrics: (next: string) => void;
  readonly setIsFocused: (focused: boolean) => void;
  readonly appendLine: (line: string) => void;
  readonly insertSectionHeader: () => void;
}

export function useEditor(): UseEditorResult {
  const [title, setTitle] = useState<string>(INITIAL_SONG_TITLE);
  const [lyrics, setLyrics] = useState<string>(INITIAL_SONG_LYRICS);
  const [isFocused, setIsFocused] = useState<boolean>(false);

  const wordCount = useMemo(() => countWords(lyrics), [lyrics]);
  const lineCount = useMemo(() => countLyricLines(lyrics), [lyrics]);

  const appendLine = useCallback((line: string) => {
    const trimmed = line.trim();
    if (!trimmed) return;
    setLyrics((prev) => {
      if (!prev.trim()) return trimmed;
      return prev.endsWith('\n') ? `${prev}${trimmed}` : `${prev}\n${trimmed}`;
    });
  }, []);

  const insertSectionHeader = useCallback(() => {
    setLyrics((prev) => {
      const header = TOOLBAR_COPY.defaultInsertedSection;
      if (!prev.trim()) return `${header}\n`;
      return `${prev.trimEnd()}\n\n${header}\n`;
    });
  }, []);

  return {
    title,
    lyrics,
    isFocused,
    wordCount,
    lineCount,
    setTitle,
    setLyrics,
    setIsFocused,
    appendLine,
    insertSectionHeader,
  };
}
