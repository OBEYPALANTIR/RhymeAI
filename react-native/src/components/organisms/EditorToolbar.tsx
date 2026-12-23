import React from 'react';
import { Pressable, StyleSheet, Text, View } from 'react-native';
import { TOOLBAR_COPY } from '../../data/mockData';
import { opacity, radius, spacing, touch, typography } from '../../theme';
import { useAppearance } from '../../theme/AppearanceContext';
import { Hairline } from '../atoms/Hairline';
import { IconButton } from '../atoms/IconButton';

export interface EditorToolbarProps {
  readonly isEditing: boolean;
  readonly onPressNotebook: () => void;
  readonly onPressInsertSection: () => void;
  readonly onPressDoneEditing: () => void;
  readonly onPressSettings: () => void;
  readonly testID?: string;
}

export const EditorToolbar: React.FC<EditorToolbarProps> = ({
  isEditing,
  onPressNotebook,
  onPressInsertSection,
  onPressDoneEditing,
  onPressSettings,
  testID,
}) => {
  const { palette } = useAppearance();

  return (
    <View
      testID={testID}
      style={[styles.wrapper, { backgroundColor: palette.background }]}
    >
      <View style={styles.row}>
        <View style={styles.group}>
          <IconButton
            icon="notebook"
            accessibilityLabel={TOOLBAR_COPY.notebookLabel}
            onPress={onPressNotebook}
            testID="notebookButton"
          />
          <IconButton
            icon="section"
            accessibilityLabel={TOOLBAR_COPY.insertSectionLabel}
            onPress={onPressInsertSection}
            testID="insertSectionButton"
          />
        </View>

        <View style={styles.group}>
          <Text
            style={[
              styles.savedText,
              { color: palette.onSurfaceSubtle, opacity: opacity.savedStatus },
            ]}
          >
            {TOOLBAR_COPY.savedBadge}
          </Text>
          {isEditing ? (
            <Pressable
              onPress={onPressDoneEditing}
              accessibilityRole="button"
              accessibilityLabel={TOOLBAR_COPY.doneEditingLabel}
              style={({ pressed }) => [
                styles.doneButton,
                { backgroundColor: palette.surfaceContainer },
                pressed && styles.pressed,
              ]}
            >
              <Text style={[styles.doneText, { color: palette.onSurface }]}>
                {TOOLBAR_COPY.doneEditingLabel}
              </Text>
            </Pressable>
          ) : null}
          <IconButton
            icon="settings"
            accessibilityLabel={TOOLBAR_COPY.settingsLabel}
            onPress={onPressSettings}
            testID="settingsButton"
          />
        </View>
      </View>
      <Hairline />
    </View>
  );
};

const styles = StyleSheet.create({
  wrapper: {
    width: '100%',
  },
  row: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    paddingHorizontal: spacing.xs,
    paddingVertical: spacing.xxs,
  },
  group: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: spacing.xxs,
  },
  savedText: {
    ...typography.caption,
    paddingHorizontal: spacing.xs,
  },
  doneButton: {
    minHeight: touch.minTarget - spacing.xs,
    paddingHorizontal: spacing.sm,
    borderRadius: radius.pill,
    alignItems: 'center',
    justifyContent: 'center',
  },
  doneText: {
    ...typography.bodyMd,
    fontWeight: '500',
  },
  pressed: {
    opacity: opacity.pressed,
  },
});

export default EditorToolbar;
