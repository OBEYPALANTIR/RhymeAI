import React from 'react';
import { Pressable, StyleSheet, Text, View } from 'react-native';
import { MockSuggestion } from '../../data/mockData';
import { opacity, radius, spacing, touch, typography } from '../../theme';
import { useAppearance } from '../../theme/AppearanceContext';

export interface SuggestionCardProps {
  readonly suggestion: MockSuggestion;
  readonly applyLabel: string;
  readonly applyA11yPrefix: string;
  readonly highlightRhymeTag: boolean;
  readonly onApply: (suggestion: MockSuggestion) => void;
  readonly testID?: string;
}

export const SuggestionCard: React.FC<SuggestionCardProps> = ({
  suggestion,
  applyLabel,
  applyA11yPrefix,
  highlightRhymeTag,
  onApply,
  testID,
}) => {
  const { palette, rhymeColors, highContrast } = useAppearance();
  const accentColor = highlightRhymeTag ? rhymeColors[0] : palette.onSurfaceMuted;

  return (
    <View
      testID={testID ?? `suggestion.${suggestion.id}`}
      style={[
        styles.card,
        {
          backgroundColor: palette.surface,
          borderColor: highContrast ? palette.outlineStrong : palette.outline,
        },
      ]}
    >
      <Text style={[styles.line, { color: palette.onSurface }]}>{suggestion.line}</Text>
      <Text style={[styles.rationale, { color: palette.onSurfaceMuted }]}>
        {suggestion.rationale}
      </Text>
      <View style={styles.footer}>
        <View
          style={[
            styles.tagPill,
            {
              backgroundColor: palette.surfaceContainer,
              borderColor: highlightRhymeTag ? accentColor : palette.outline,
            },
          ]}
        >
          <Text style={[styles.tagLabel, { color: accentColor }]}>
            {suggestion.rhymeTag}
          </Text>
        </View>

        <Pressable
          onPress={() => onApply(suggestion)}
          accessibilityRole="button"
          accessibilityLabel={`${applyA11yPrefix}${suggestion.line}`}
          style={({ pressed }) => [
            styles.applyButton,
            { backgroundColor: palette.primary },
            pressed && styles.pressed,
          ]}
        >
          <Text style={[styles.applyText, { color: palette.onPrimary }]}>
            {applyLabel}
          </Text>
        </Pressable>
      </View>
    </View>
  );
};

const styles = StyleSheet.create({
  card: {
    borderRadius: radius.xxl,
    borderWidth: 1,
    padding: spacing.rhythmStandard,
    gap: spacing.rhythmRelated,
  },
  line: {
    ...typography.lyricBody,
    fontWeight: '500',
  },
  rationale: {
    ...typography.bodySm,
  },
  footer: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    flexWrap: 'wrap',
    gap: spacing.xs,
  },
  tagPill: {
    borderRadius: radius.pill,
    borderWidth: 1,
    paddingHorizontal: spacing.sm,
    paddingVertical: spacing.xxs,
  },
  tagLabel: {
    ...typography.labelMd,
  },
  applyButton: {
    minHeight: touch.minTarget,
    paddingHorizontal: spacing.md,
    borderRadius: radius.pill,
    alignItems: 'center',
    justifyContent: 'center',
  },
  applyText: {
    ...typography.bodyMd,
    fontWeight: '500',
  },
  pressed: {
    opacity: opacity.pressed,
  },
});

export default SuggestionCard;
