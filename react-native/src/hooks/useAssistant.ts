import { useCallback, useEffect, useRef, useState } from 'react';
import { MOCK_SUGGESTIONS, MockSuggestion } from '../data/mockData';

export type DensityId = 'light' | 'balanced' | 'dense';
export type ComplexityId = 'direct' | 'vivid' | 'intricate';

export interface UseAssistantOptions {
  readonly onApplyLine: (line: string) => void;
  readonly reduceMotion: boolean;
}

export interface UseAssistantResult {
  readonly isOpen: boolean;
  readonly themeText: string;
  readonly rhymeScheme: string;
  readonly rhymeDensity: DensityId;
  readonly complexity: ComplexityId;
  readonly targetLine: string;
  readonly suggestions: readonly MockSuggestion[];
  readonly isLoading: boolean;
  readonly open: () => void;
  readonly close: () => void;
  readonly setThemeText: (value: string) => void;
  readonly setRhymeScheme: (value: string) => void;
  readonly setRhymeDensity: (value: DensityId) => void;
  readonly setComplexity: (value: ComplexityId) => void;
  readonly setTargetLine: (value: string) => void;
  readonly suggest: () => void;
  readonly applySuggestion: (suggestion: MockSuggestion) => void;
}

export function useAssistant({
  onApplyLine,
  reduceMotion,
}: UseAssistantOptions): UseAssistantResult {
  const [isOpen, setIsOpen] = useState<boolean>(false);
  const [themeText, setThemeText] = useState<string>('');
  const [rhymeScheme, setRhymeScheme] = useState<string>('');
  const [rhymeDensity, setRhymeDensity] = useState<DensityId>('balanced');
  const [complexity, setComplexity] = useState<ComplexityId>('vivid');
  const [targetLine, setTargetLine] = useState<string>('');
  const [suggestions, setSuggestions] = useState<readonly MockSuggestion[]>([]);
  const [isLoading, setIsLoading] = useState<boolean>(false);
  const timerRef = useRef<ReturnType<typeof setTimeout> | null>(null);

  const clearPendingTimer = useCallback(() => {
    if (timerRef.current !== null) {
      clearTimeout(timerRef.current);
      timerRef.current = null;
    }
  }, []);

  useEffect(() => clearPendingTimer, [clearPendingTimer]);

  const open = useCallback(() => {
    setIsOpen(true);
  }, []);

  const close = useCallback(() => {
    clearPendingTimer();
    setIsLoading(false);
    setIsOpen(false);
  }, [clearPendingTimer]);

  const suggest = useCallback(() => {
    clearPendingTimer();
    const delayMs = reduceMotion ? 0 : 280;
    if (delayMs === 0) {
      setSuggestions(MOCK_SUGGESTIONS);
      setIsLoading(false);
      return;
    }
    setIsLoading(true);
    timerRef.current = setTimeout(() => {
      setSuggestions(MOCK_SUGGESTIONS);
      setIsLoading(false);
      timerRef.current = null;
    }, delayMs);
  }, [clearPendingTimer, reduceMotion]);

  const applySuggestion = useCallback(
    (suggestion: MockSuggestion) => {
      onApplyLine(suggestion.line);
      close();
    },
    [onApplyLine, close],
  );

  return {
    isOpen,
    themeText,
    rhymeScheme,
    rhymeDensity,
    complexity,
    targetLine,
    suggestions,
    isLoading,
    open,
    close,
    setThemeText,
    setRhymeScheme,
    setRhymeDensity,
    setComplexity,
    setTargetLine,
    suggest,
    applySuggestion,
  };
}
