import React from 'react';
import { Pressable, StyleSheet } from 'react-native';
import {
  getFloatingShadow,
  motion,
  opacity,
  radius,
  spacing,
  touch,
} from '../../theme';
import { useAppearance } from '../../theme/AppearanceContext';
import { AppIcon } from './AppIcon';

export interface FabMicButtonProps {
  readonly accessibilityLabel: string;
  readonly onPress: () => void;
  readonly testID?: string;
}

export const FabMicButton: React.FC<FabMicButtonProps> = ({
  accessibilityLabel,
  onPress,
  testID,
}) => {
  const { palette, reduceMotion, reduceTransparency, highContrast } = useAppearance();
  const shadowStyle = getFloatingShadow(palette, reduceTransparency, highContrast);

  return (
    <Pressable
      onPress={onPress}
      accessibilityRole="button"
      accessibilityLabel={accessibilityLabel}
      testID={testID}
      style={({ pressed }) => [
        styles.fab,
        {
          backgroundColor: palette.primary,
          borderColor: highContrast ? palette.outlineStrong : palette.primary,
        },
        shadowStyle,
        pressed && styles.pressed,
        pressed && !reduceMotion && styles.pressedScale,
      ]}
    >
      <AppIcon name="mic" color={palette.onPrimary} size={22} />
    </Pressable>
  );
};

const styles = StyleSheet.create({
  fab: {
    width: touch.fab,
    height: touch.fab,
    borderRadius: radius.pill,
    borderWidth: spacing.hairline,
    alignItems: 'center',
    justifyContent: 'center',
  },
  pressed: {
    opacity: opacity.pressed,
  },
  pressedScale: {
    transform: [{ scale: motion.pressScale }],
  },
});

export default FabMicButton;
