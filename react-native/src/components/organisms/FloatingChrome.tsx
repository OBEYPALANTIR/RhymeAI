import React from 'react';
import { LayoutChangeEvent, StyleSheet, View } from 'react-native';
import { TOOLBAR_COPY } from '../../data/mockData';
import { spacing } from '../../theme';
import { FabMicButton } from '../atoms/FabMicButton';
import { PillButton } from '../atoms/PillButton';

export interface FloatingChromeProps {
  readonly bottomOffset: number;
  readonly onPressUnblock: () => void;
  readonly onPressMic: () => void;
  readonly onMeasureHeight: (height: number) => void;
  readonly testID?: string;
}

export const FloatingChrome: React.FC<FloatingChromeProps> = ({
  bottomOffset,
  onPressUnblock,
  onPressMic,
  onMeasureHeight,
  testID,
}) => {
  const handleLayout = (event: LayoutChangeEvent) => {
    const nextHeight = event.nativeEvent.layout.height;
    if (nextHeight > 0) {
      onMeasureHeight(nextHeight);
    }
  };

  return (
    <View
      pointerEvents="box-none"
      testID={testID ?? 'floatingEditorChrome'}
      onLayout={handleLayout}
      style={[styles.overlay, { bottom: bottomOffset }]}
    >
      <View pointerEvents="box-none" style={styles.row}>
        <PillButton
          label={TOOLBAR_COPY.unblockLabel}
          accessibilityLabel={TOOLBAR_COPY.unblockA11yLabel}
          icon="pen"
          onPress={onPressUnblock}
          testID="unblockButton"
        />
        <FabMicButton
          accessibilityLabel={TOOLBAR_COPY.micA11yLabel}
          onPress={onPressMic}
          testID="micButton"
        />
      </View>
    </View>
  );
};

const styles = StyleSheet.create({
  overlay: {
    position: 'absolute',
    left: 0,
    right: 0,
    alignItems: 'center',
    paddingHorizontal: spacing.md,
  },
  row: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'center',
    gap: spacing.sm,
  },
});

export default FloatingChrome;
