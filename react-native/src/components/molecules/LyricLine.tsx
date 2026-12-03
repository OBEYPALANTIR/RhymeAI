import React from 'react';
import { StyleSheet, Text, View } from 'react-native';
import { ColoredLyricLine } from '../../hooks/useRhymeGroups';
import { spacing, typography } from '../../theme';
import { useAppearance } from '../../theme/AppearanceContext';

export interface LyricLineProps {
  readonly item: ColoredLyricLine;
  readonly showWordCountHint: boolean;
  readonly testID?: string;
}

export const LyricLine: React.FC<LyricLineProps> = ({
  item,
  showWordCountHint,
  testID,
}) => {
  const { palette } = useAppearance();

  if (!item.text.trim()) {
    return <View style={styles.blankLine} testID={testID} />;
  }

  if (item.isSectionHeader) {
    return (
      <View style={styles.row} testID={testID}>
        <Text style={[styles.sectionText, { color: palette.onSurfaceMuted }]}>
          {item.text}
        </Text>
      </View>
    );
  }

  const wordCount = item.text.trim().split(/\s+/).filter(Boolean).length;

  return (
    <View style={styles.row} testID={testID}>
      <Text
        style={[
          styles.lyricText,
          { color: item.color ?? palette.onSurface },
        ]}
      >
        {item.text}
      </Text>
      {showWordCountHint ? (
        <Text style={[styles.hintText, { color: palette.onSurfaceSubtle }]}>
          {String(wordCount)}
        </Text>
      ) : null}
    </View>
  );
};

const styles = StyleSheet.create({
  row: {
    flexDirection: 'row',
    alignItems: 'baseline',
    justifyContent: 'space-between',
    gap: spacing.xs,
    minHeight: typography.lyricBody.lineHeight,
  },
  blankLine: {
    height: typography.lyricBody.lineHeight * 0.65,
  },
  sectionText: {
    ...typography.lyricBody,
    fontWeight: '500',
  },
  lyricText: {
    ...typography.lyricBody,
    flex: 1,
  },
  hintText: {
    ...typography.bodySm,
  },
});

export default LyricLine;
