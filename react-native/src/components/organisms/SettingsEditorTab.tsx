import React from 'react';
import { StyleSheet, View } from 'react-native';
import {
  APPEARANCE_CHOICES,
  EDITOR_TOGGLES,
  EditorToggleId,
  SETTINGS_COPY,
} from '../../data/mockData';
import { AppearanceName, radius, spacing } from '../../theme';
import { useAppearance } from '../../theme/AppearanceContext';
import { Hairline } from '../atoms/Hairline';
import { SectionHeader } from '../atoms/SectionHeader';
import { SegmentedControl } from '../atoms/SegmentedControl';
import { ToggleRow } from '../atoms/ToggleRow';

export interface SettingsEditorTabProps {
  readonly toggles: Readonly<Record<EditorToggleId, boolean>>;
  readonly onToggle: (id: EditorToggleId) => void;
  readonly testID?: string;
}

export const SettingsEditorTab: React.FC<SettingsEditorTabProps> = ({
  toggles,
  onToggle,
  testID,
}) => {
  const { name, palette, highContrast, setAppearance } = useAppearance();

  const appearanceOptions = APPEARANCE_CHOICES.map((choice) => ({
    id: choice.id,
    label: choice.label,
  }));

  return (
    <View style={styles.container} testID={testID ?? 'settingsEditorTab'}>
      <View style={styles.section}>
        <SectionHeader title={SETTINGS_COPY.appearanceHeading} />
        <SegmentedControl<AppearanceName>
          options={appearanceOptions}
          selectedId={name}
          onSelect={setAppearance}
          testID="appearanceSelector"
        />
      </View>

      <View style={styles.section}>
        <SectionHeader title={SETTINGS_COPY.editorTogglesHeading} />
        <View
          style={[
            styles.card,
            {
              backgroundColor: palette.surface,
              borderColor: highContrast ? palette.outlineStrong : palette.outline,
            },
          ]}
        >
          {EDITOR_TOGGLES.map((item, idx) => (
            <React.Fragment key={item.id}>
              {idx > 0 ? <Hairline /> : null}
              <ToggleRow
                label={item.label}
                description={item.description}
                value={toggles[item.id]}
                onValueChange={() => onToggle(item.id)}
                testID={`toggle.${item.id}`}
              />
            </React.Fragment>
          ))}
        </View>
      </View>
    </View>
  );
};

const styles = StyleSheet.create({
  container: {
    gap: spacing.xl,
  },
  section: {
    gap: spacing.xs,
  },
  card: {
    borderRadius: radius.xxl,
    borderWidth: 1,
    paddingHorizontal: spacing.md,
    paddingVertical: spacing.xs,
  },
});

export default SettingsEditorTab;
