import React from 'react';
import { Pressable, StyleSheet, Text, View } from 'react-native';
import { ProviderOptionItem } from '../../data/mockData';
import { opacity, radius, spacing, touch, typography } from '../../theme';
import { useAppearance } from '../../theme/AppearanceContext';
import { AppIcon } from '../atoms/AppIcon';

export interface ProviderOptionProps {
  readonly option: ProviderOptionItem;
  readonly isSelected: boolean;
  readonly onSelect: (id: ProviderOptionItem['id']) => void;
  readonly testID?: string;
}

export const ProviderOption: React.FC<ProviderOptionProps> = ({
  option,
  isSelected,
  onSelect,
  testID,
}) => {
  const { palette, highContrast } = useAppearance();

  return (
    <Pressable
      onPress={() => onSelect(option.id)}
      testID={testID ?? `provider.${option.id}`}
      accessibilityRole="radio"
      accessibilityLabel={option.label}
      accessibilityHint={option.subtitle}
      accessibilityState={{ selected: isSelected, checked: isSelected }}
      style={({ pressed }) => [
        styles.card,
        {
          backgroundColor: isSelected
            ? palette.surfaceContainer
            : palette.surface,
          borderColor:
            isSelected || highContrast ? palette.outlineStrong : palette.outline,
        },
        pressed && styles.pressed,
      ]}
    >
      <View style={styles.textBlock}>
        <Text style={[styles.label, { color: palette.onSurface }]}>{option.label}</Text>
        <Text style={[styles.subtitle, { color: palette.onSurfaceMuted }]}>
          {option.subtitle}
        </Text>
      </View>
      {isSelected ? (
        <AppIcon name="check" color={palette.primary} size={18} />
      ) : null}
    </Pressable>
  );
};

const styles = StyleSheet.create({
  card: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    minHeight: touch.minTarget,
    paddingHorizontal: spacing.sm,
    paddingVertical: spacing.sm,
    borderRadius: radius.lg,
    borderWidth: 1,
    gap: spacing.sm,
  },
  textBlock: {
    flex: 1,
    gap: spacing.xxs,
  },
  label: {
    ...typography.titleMd,
  },
  subtitle: {
    ...typography.bodySm,
  },
  pressed: {
    opacity: opacity.pressed,
  },
});

export default ProviderOption;
