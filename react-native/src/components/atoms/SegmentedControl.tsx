import React from 'react';
import { Pressable, StyleSheet, Text, View } from 'react-native';
import { opacity, radius, spacing, touch, typography } from '../../theme';
import { useAppearance } from '../../theme/AppearanceContext';

export interface SegmentOption<T extends string = string> {
  readonly id: T;
  readonly label: string;
}

export interface SegmentedControlProps<T extends string = string> {
  readonly options: readonly SegmentOption<T>[];
  readonly selectedId: T;
  readonly onSelect: (id: T) => void;
  readonly testID?: string;
}

export function SegmentedControl<T extends string = string>({
  options,
  selectedId,
  onSelect,
  testID,
}: SegmentedControlProps<T>): React.ReactElement {
  const { palette, highContrast } = useAppearance();

  return (
    <View
      testID={testID}
      accessibilityRole="tablist"
      style={[
        styles.track,
        {
          backgroundColor: palette.surfaceContainer,
          borderColor: highContrast ? palette.outlineStrong : palette.outline,
        },
      ]}
    >
      {options.map((option) => {
        const isSelected = option.id === selectedId;
        return (
          <Pressable
            key={option.id}
            onPress={() => onSelect(option.id)}
            accessibilityRole="tab"
            accessibilityLabel={option.label}
            accessibilityState={{ selected: isSelected }}
            style={({ pressed }) => [
              styles.segment,
              isSelected && { backgroundColor: palette.primary },
              pressed && styles.pressed,
            ]}
          >
            <Text
              style={[
                styles.label,
                { color: isSelected ? palette.onPrimary : palette.onSurface },
              ]}
            >
              {option.label}
            </Text>
          </Pressable>
        );
      })}
    </View>
  );
}

const styles = StyleSheet.create({
  track: {
    flexDirection: 'row',
    alignItems: 'stretch',
    padding: spacing.xxs,
    borderRadius: radius.lg,
    borderWidth: spacing.hairline,
    gap: spacing.xxs,
  },
  segment: {
    flex: 1,
    minHeight: touch.minTarget - spacing.xs,
    paddingHorizontal: spacing.sm,
    paddingVertical: spacing.xs,
    borderRadius: radius.sm,
    alignItems: 'center',
    justifyContent: 'center',
  },
  label: {
    ...typography.bodyMd,
    fontWeight: '500',
    textAlign: 'center',
  },
  pressed: {
    opacity: opacity.pressed,
  },
});

export default SegmentedControl;
