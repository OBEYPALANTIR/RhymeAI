import React from 'react';
import { Pressable, StyleSheet, Text } from 'react-native';
import {
  getFloatingShadow,
  motion,
  opacity,
  radius,
  spacing,
  touch,
  typography,
} from '../../theme';
import { useAppearance } from '../../theme/AppearanceContext';
import { AppIcon, AppIconName } from './AppIcon';

export interface PillButtonProps {
  readonly label: string;
  readonly accessibilityLabel: string;
  readonly onPress: () => void;
  readonly icon?: AppIconName;
  readonly elevated?: boolean;
  readonly disabled?: boolean;
  readonly fullWidth?: boolean;
  readonly testID?: string;
}

export const PillButton: React.FC<PillButtonProps> = ({
  label,
  accessibilityLabel,
  onPress,
  icon,
  elevated = true,
  disabled = false,
  fullWidth = false,
  testID,
}) => {
  const { palette, reduceMotion, reduceTransparency, highContrast } = useAppearance();
  const shadowStyle = elevated
    ? getFloatingShadow(palette, reduceTransparency, highContrast)
    : undefined;

  return (
    <Pressable
      onPress={onPress}
      disabled={disabled}
      accessibilityRole="button"
      accessibilityLabel={accessibilityLabel}
      accessibilityState={{ disabled }}
      testID={testID}
      style={({ pressed }) => [
        styles.pill,
        fullWidth && styles.fullWidth,
        {
          backgroundColor: disabled ? palette.surfaceContainerHigh : palette.primary,
          borderColor: highContrast ? palette.outlineStrong : palette.primary,
        },
        shadowStyle,
        pressed && !disabled && styles.pressed,
        pressed && !disabled && !reduceMotion && styles.pressedScale,
      ]}
    >
      {icon && (
        <AppIcon
          name={icon}
          color={disabled ? palette.onSurfaceSubtle : palette.onPrimary}
          size={18}
        />
      )}
      <Text
        style={[
          styles.label,
          { color: disabled ? palette.onSurfaceSubtle : palette.onPrimary },
        ]}
      >
        {label}
      </Text>
    </Pressable>
  );
};

const styles = StyleSheet.create({
  pill: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'center',
    gap: spacing.xs,
    minHeight: touch.fab,
    paddingHorizontal: spacing.lg,
    paddingVertical: spacing.sm,
    borderRadius: radius.pill,
    borderWidth: spacing.hairline,
  },
  fullWidth: {
    width: '100%',
  },
  label: {
    ...typography.titleMd,
  },
  pressed: {
    opacity: opacity.pressed,
  },
  pressedScale: {
    transform: [{ scale: motion.pressScale }],
  },
});

export default PillButton;
