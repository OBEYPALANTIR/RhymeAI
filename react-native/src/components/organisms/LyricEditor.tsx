import React, { useEffect, useRef } from 'react';
import {
  Pressable,
  ScrollView,
  StyleSheet,
  Text,
  TextInput,
  useWindowDimensions,
  View,
} from 'react-native';
import { TOOLBAR_COPY } from '../../data/mockData';
import { ColoredLyricLine } from '../../hooks/useRhymeGroups';
import { spacing, typography } from '../../theme';
import { useAppearance } from '../../theme/AppearanceContext';
import { editorBottomPadding } from '../../utils/layout';
import { LyricLine } from '../molecules/LyricLine';

export interface LyricEditorProps {
  readonly title: string;
  readonly lyrics: string;
  readonly coloredLines: readonly ColoredLyricLine[];
  readonly wordCount: number;
  readonly lineCount: number;
  readonly isFocused: boolean;
  readonly showSyllableGuide: boolean;
  readonly chromeHeight: number;
  readonly safeBottom: number;
  readonly keyboardHeight: number;
  readonly onChangeTitle: (next: string) => void;
  readonly onChangeLyrics: (next: string) => void;
  readonly onFocusLyrics: () => void;
  readonly onBlurLyrics: () => void;
  readonly testID?: string;
}

export const LyricEditor: React.FC<LyricEditorProps> = ({
  title,
  lyrics,
  coloredLines,
  wordCount,
  lineCount,
  isFocused,
  showSyllableGuide,
  chromeHeight,
  safeBottom,
  keyboardHeight,
  onChangeTitle,
  onChangeLyrics,
  onFocusLyrics,
  onBlurLyrics,
  testID,
}) => {
  const { palette, syllableColors } = useAppearance();
  const { width } = useWindowDimensions();
  const inputRef = useRef<React.ComponentRef<typeof TextInput>>(null);

  useEffect(() => {
    if (isFocused) {
      inputRef.current?.focus();
    }
  }, [isFocused]);

  const bottomPadding = editorBottomPadding(
    chromeHeight,
    safeBottom,
    keyboardHeight,
  );
  const columnWidth = Math.min(width, spacing.editorMaxWidth);

  return (
    <ScrollView
      testID={testID ?? 'lyricScrollView'}
      style={[styles.scroll, { backgroundColor: palette.background }]}
      contentContainerStyle={[
        styles.contentContainer,
        { paddingBottom: bottomPadding },
      ]}
      keyboardDismissMode="interactive"
      keyboardShouldPersistTaps="handled"
    >
      <View style={[styles.column, { width: columnWidth }]}>
        <TextInput
          value={title}
          onChangeText={onChangeTitle}
          placeholder={TOOLBAR_COPY.titlePlaceholder}
          placeholderTextColor={palette.placeholder}
          accessibilityLabel={TOOLBAR_COPY.titlePlaceholder}
          testID="songTitleInput"
          style={[styles.titleInput, { color: palette.onSurface }]}
        />

        <View style={styles.metaRow}>
          <Text style={[styles.metaWordCount, { color: syllableColors[0] }]}>
            {`${wordCount}${TOOLBAR_COPY.wordSuffix}`}
          </Text>
          <Text style={[styles.metaSeparator, { color: palette.onSurfaceSubtle }]}>
            ·
          </Text>
          <Text style={[styles.metaLineCount, { color: palette.onSurfaceMuted }]}>
            {`${lineCount} ${TOOLBAR_COPY.lineSuffix}`}
          </Text>
        </View>

        {isFocused ? (
          <TextInput
            ref={inputRef}
            value={lyrics}
            onChangeText={onChangeLyrics}
            onBlur={onBlurLyrics}
            multiline
            scrollEnabled={false}
            placeholder={TOOLBAR_COPY.lyricsPlaceholder}
            placeholderTextColor={palette.placeholder}
            accessibilityLabel={TOOLBAR_COPY.lyricsPlaceholder}
            testID="lyricsTextInput"
            textAlignVertical="top"
            style={[styles.lyricsInput, { color: palette.onSurface }]}
          />
        ) : (
          <Pressable
            onPress={onFocusLyrics}
            accessibilityRole="button"
            accessibilityLabel={TOOLBAR_COPY.editHint}
            testID="lyricsColoredOverlay"
            style={styles.overlayContainer}
          >
            {coloredLines.map((item) => (
              <LyricLine
                key={item.lineIndex}
                item={item}
                showWordCountHint={showSyllableGuide}
              />
            ))}
          </Pressable>
        )}
      </View>
    </ScrollView>
  );
};

const styles = StyleSheet.create({
  scroll: {
    flex: 1,
  },
  contentContainer: {
    alignItems: 'center',
    paddingTop: spacing.md,
  },
  column: {
    paddingHorizontal: spacing.editorHorizontal,
    gap: spacing.sm,
  },
  titleInput: {
    ...typography.editorTitle,
    paddingVertical: spacing.xxs,
  },
  metaRow: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: spacing.xs,
    marginBottom: spacing.xs,
  },
  metaWordCount: {
    ...typography.caption,
    fontWeight: '600',
  },
  metaSeparator: {
    ...typography.caption,
  },
  metaLineCount: {
    ...typography.caption,
  },
  lyricsInput: {
    ...typography.lyricBody,
    minHeight: 240,
    paddingVertical: spacing.xxs,
  },
  overlayContainer: {
    minHeight: 240,
    gap: spacing.xxs / 2,
  },
});

export default LyricEditor;
