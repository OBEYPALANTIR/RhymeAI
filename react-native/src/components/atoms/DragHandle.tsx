import React from 'react';
import { StyleSheet, View } from 'react-native';
import { opacity, radius, spacing } from '../../theme';
import { useAppearance } from '../../theme/AppearanceContext';

export interface DragHandleProps {
  readonly accessibilityLabel: string;
  readonly testID?: string;
}

export const DragHandle: React.FC<DragHandleProps> = ({
  accessibilityLabel,
  testID,
}) => {
  const { palette, highContrast } = useAppearance();

  return (
    <View
      style={styles.wrapper}
      testID={testID}
      accessibilityRole="none"
      accessibilityLabel={accessibilityLabel}
    >
      <View
        style={[
          styles.bar,
          {
            backgroundColor: highContrast ? palette.outlineStrong : palette.onSurfaceMuted,
            opacity: highContrast ? 1 : opacity.sheetGrabber,
          },
        ]}
      />
    </View>
  );
};

const styles = StyleSheet.create({
  wrapper: {
    alignItems: 'center',
    justifyContent: 'center',
    paddingVertical: spacing.xs,
  },
  bar: {
    width: spacing.sheetHandleWidth,
    height: spacing.sheetHandleHeight,
    borderRadius: radius.pill,
  },
});

export default DragHandle;
