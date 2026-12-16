import React from 'react';
import { Pressable, StyleSheet, Switch, Text, View } from 'react-native';
import { opacity, spacing, touch, typography } from '../../theme';
import { useAppearance } from '../../theme/AppearanceContext';

export interface ToggleRowProps {
  readonly label: string;
  readonly description?: string;
  readonly value: boolean;
  readonly onValueChange: (next: boolean) => void;
  readonly testID?: string;
}

export const ToggleRow: React.FC<ToggleRowProps> = ({
  label,
  description,
  value,
  onValueChange,
  testID,
}) => {
  const { palette } = useAppearance();

  return (
    <Pressable
      onPress={() => onValueChange(!value)}
      accessibilityRole="switch"
      accessibilityLabel={label}
      accessibilityHint={description}
      accessibilityState={{ checked: value }}
      testID={testID}
      style={({ pressed }) => [styles.row, pressed && styles.pressed]}
    >
      <View style={styles.textBlock}>
        <Text style={[styles.label, { color: palette.onSurface }]}>{label}</Text>
        {description ? (
          <Text style={[styles.description, { color: palette.onSurfaceMuted }]}>
            {description}
          </Text>
        ) : null}
      </View>
      <Switch
        value={value}
        onValueChange={onValueChange}
        trackColor={{
          false: palette.surfaceContainerHighest,
          true: palette.primary,
        }}
        thumbColor={value ? palette.onPrimary : palette.onSurfaceMuted}
        accessible={false}
      />
    </Pressable>
  );
};

const styles = StyleSheet.create({
  row: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    minHeight: touch.minTarget,
    paddingVertical: spacing.sm,
    gap: spacing.sm,
  },
  textBlock: {
    flex: 1,
    gap: spacing.xxs,
  },
  label: {
    ...typography.titleMd,
  },
  description: {
    ...typography.bodyMd,
  },
  pressed: {
    opacity: opacity.pressed,
  },
});

export default ToggleRow;
