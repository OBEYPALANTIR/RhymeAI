import React from 'react';
import { StyleSheet, Text, View } from 'react-native';
import { spacing, typography } from '../../theme';
import { useAppearance } from '../../theme/AppearanceContext';

export interface SectionHeaderProps {
  readonly title: string;
  readonly caption?: string;
  readonly testID?: string;
}

export const SectionHeader: React.FC<SectionHeaderProps> = ({
  title,
  caption,
  testID,
}) => {
  const { palette } = useAppearance();

  return (
    <View style={styles.container} testID={testID}>
      <Text
        accessibilityRole="header"
        style={[styles.title, { color: palette.onSurfaceMuted }]}
      >
        {title}
      </Text>
      {caption ? (
        <Text style={[styles.caption, { color: palette.onSurfaceSubtle }]}>
          {caption}
        </Text>
      ) : null}
    </View>
  );
};

const styles = StyleSheet.create({
  container: {
    gap: spacing.xxs,
    marginBottom: spacing.xs,
  },
  title: {
    ...typography.labelMd,
    textTransform: 'uppercase',
  },
  caption: {
    ...typography.bodySm,
  },
});

export default SectionHeader;
