import React from 'react';
import { StyleSheet, Text, TextInput, View } from 'react-native';
import { radius, spacing, touch, typography } from '../../theme';
import { useAppearance } from '../../theme/AppearanceContext';

export interface ContextFieldProps {
  readonly label: string;
  readonly placeholder: string;
  readonly value: string;
  readonly onChangeText: (next: string) => void;
  readonly multiline?: boolean;
  readonly testID?: string;
}

export const ContextField: React.FC<ContextFieldProps> = ({
  label,
  placeholder,
  value,
  onChangeText,
  multiline = false,
  testID,
}) => {
  const { palette, highContrast } = useAppearance();

  return (
    <View style={styles.wrapper}>
      <Text style={[styles.label, { color: palette.onSurface }]}>{label}</Text>
      <TextInput
        value={value}
        onChangeText={onChangeText}
        placeholder={placeholder}
        placeholderTextColor={palette.placeholder}
        multiline={multiline}
        accessibilityLabel={label}
        testID={testID}
        style={[
          styles.input,
          multiline && styles.multilineInput,
          {
            color: palette.onSurface,
            backgroundColor: palette.surface,
            borderColor: highContrast ? palette.outlineStrong : palette.outline,
          },
        ]}
      />
    </View>
  );
};

const styles = StyleSheet.create({
  wrapper: {
    gap: spacing.xs,
  },
  label: {
    ...typography.titleMd,
  },
  input: {
    ...typography.bodyLg,
    minHeight: touch.minTarget,
    paddingHorizontal: spacing.sm,
    paddingVertical: spacing.sm,
    borderRadius: radius.lg,
    borderWidth: 1,
  },
  multilineInput: {
    minHeight: 84,
    textAlignVertical: 'top',
  },
});

export default ContextField;
