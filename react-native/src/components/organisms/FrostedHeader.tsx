import React from 'react';
import { LayoutChangeEvent, Platform, StyleSheet, View } from 'react-native';
import { BlurView } from 'expo-blur';
import { opacity, translucentVeil } from '../../theme';
import { useAppearance } from '../../theme/AppearanceContext';
import { resolveHeaderMode } from '../../utils/headerMode';
import { Hairline } from '../atoms/Hairline';

export interface FrostedHeaderProps {
  readonly children: React.ReactNode;
  readonly topInset?: number;
  readonly blurTarget?: React.RefObject<React.ComponentRef<typeof View> | null>;
  readonly onMeasureHeight: (height: number) => void;
  readonly testID?: string;
}

export const FrostedHeader: React.FC<FrostedHeaderProps> = ({
  children,
  topInset = 0,
  blurTarget,
  onMeasureHeight,
  testID,
}) => {
  const { name, palette, reduceTransparency, highContrast } = useAppearance();
  const mode = resolveHeaderMode({ reduceTransparency, highContrast });
  const veilColor = translucentVeil(palette.background, opacity.frostedVeil);

  const handleLayout = (event: LayoutChangeEvent) => {
    const nextHeight = event.nativeEvent.layout.height;
    if (nextHeight > 0) {
      onMeasureHeight(nextHeight);
    }
  };

  return (
    <View
      testID={testID ?? 'frostedHeader'}
      onLayout={handleLayout}
      style={styles.container}
    >
      {mode === 'frosted' ? (
        <>
          <BlurView
            intensity={55}
            tint={name === 'graphite' ? 'dark' : 'light'}
            blurTarget={blurTarget}
            blurMethod={
              Platform.OS === 'android' ? 'dimezisBlurViewSdk31Plus' : undefined
            }
            style={StyleSheet.absoluteFill}
          />
          <View
            pointerEvents="none"
            style={[StyleSheet.absoluteFill, { backgroundColor: veilColor }]}
          />
        </>
      ) : (
        <View
          pointerEvents="none"
          style={[StyleSheet.absoluteFill, { backgroundColor: palette.background }]}
        />
      )}

      <View style={[styles.content, { paddingTop: topInset }]}>{children}</View>
      <Hairline strong={mode === 'solid'} />
    </View>
  );
};

const styles = StyleSheet.create({
  container: {
    position: 'absolute',
    top: 0,
    left: 0,
    right: 0,
    zIndex: 10,
    overflow: 'hidden',
  },
  content: {
    width: '100%',
  },
});

export default FrostedHeader;
