import React from 'react';
import { StyleSheet, View } from 'react-native';
import { spacing } from '../../theme';
import { useAppearance } from '../../theme/AppearanceContext';

export interface HairlineProps {
  readonly strong?: boolean;
  readonly testID?: string;
}

export const Hairline: React.FC<HairlineProps> = ({ strong = false, testID }) => {
  const { palette, highContrast } = useAppearance();
  const useStrong = strong || highContrast;

  return (
    <View
      testID={testID}
      accessibilityRole="none"
      style={[
        styles.line,
        {
          height: useStrong ? 1 : spacing.hairline,
          backgroundColor: useStrong ? palette.outlineStrong : palette.outline,
        },
      ]}
    />
  );
};

const styles = StyleSheet.create({
  line: {
    width: '100%',
  },
});

export default Hairline;
