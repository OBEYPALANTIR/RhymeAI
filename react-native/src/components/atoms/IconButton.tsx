import React from 'react';
import { Pressable, StyleSheet } from 'react-native';
import { motion, opacity, radius, touch } from '../../theme';
import { useAppearance } from '../../theme/AppearanceContext';
import { AppIcon, AppIconName } from './AppIcon';

export interface IconButtonProps {
  readonly icon: AppIconName;
  readonly accessibilityLabel: string;
  readonly onPress: () => void;
  readonly color?: string;
  readonly size?: number;
  readonly testID?: string;
}

export const IconButton: React.FC<IconButtonProps> = ({
  icon,
  accessibilityLabel,
  onPress,
  color,
  size = 20,
  testID,
}) => {
  const { palette, reduceMotion } = useAppearance();
  const resolvedColor = color ?? palette.onSurface;

  return (
    <Pressable
      onPress={onPress}
      accessibilityRole="button"
      accessibilityLabel={accessibilityLabel}
      testID={testID}
      style={({ pressed }) => [
        styles.button,
        pressed && styles.pressed,
        pressed && !reduceMotion && styles.pressedScale,
      ]}
    >
      <AppIcon name={icon} color={resolvedColor} size={size} />
    </Pressable>
  );
};

const styles = StyleSheet.create({
  button: {
    minWidth: touch.minTarget,
    minHeight: touch.minTarget,
    alignItems: 'center',
    justifyContent: 'center',
    borderRadius: radius.md,
  },
  pressed: {
    opacity: opacity.pressed,
  },
  pressedScale: {
    transform: [{ scale: motion.pressScale }],
  },
});

export default IconButton;
