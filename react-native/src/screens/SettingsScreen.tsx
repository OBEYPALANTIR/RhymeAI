import React, { useRef, useState } from 'react';
import { Platform, Pressable, ScrollView, StyleSheet, Text, View } from 'react-native';
import type { NativeStackScreenProps } from '@react-navigation/native-stack';
import { BlurTargetView } from 'expo-blur';
import { SafeAreaView, useSafeAreaInsets } from 'react-native-safe-area-context';
import { SegmentedControl } from '../components/atoms/SegmentedControl';
import { FrostedHeader } from '../components/organisms/FrostedHeader';
import { SettingsEditorTab } from '../components/organisms/SettingsEditorTab';
import { SettingsGeneralTab } from '../components/organisms/SettingsGeneralTab';
import { SETTINGS_COPY } from '../data/mockData';
import { useAppSettings } from '../hooks/SettingsContext';
import type { SettingsTabId } from '../hooks/useSettings';
import type { RootStackParamList } from '../navigation/types';
import { opacity, spacing, touch, typography } from '../theme';
import { useAppearance } from '../theme/AppearanceContext';

export interface SettingsScreenProps
  extends NativeStackScreenProps<RootStackParamList, 'Settings'> {
  readonly testID?: string;
}

export const SettingsScreen: React.FC<SettingsScreenProps> = ({
  navigation,
  testID,
}) => {
  const { palette } = useAppearance();
  const settings = useAppSettings();
  const insets = useSafeAreaInsets();
  const [headerHeight, setHeaderHeight] = useState<number>(124);
  const blurTargetRef = useRef<React.ComponentRef<typeof View>>(null);

  const headerTopInset = Platform.OS === 'ios' ? spacing.sm : insets.top + spacing.xs;

  return (
    <SafeAreaView
      edges={['left', 'right', 'bottom']}
      testID={testID ?? 'settingsScreen'}
      style={[styles.safeArea, { backgroundColor: palette.background }]}
    >
      <View style={styles.container}>
        <BlurTargetView ref={blurTargetRef} style={styles.scroll}>
          <ScrollView
            testID="settingsScrollView"
            style={styles.scroll}
            contentContainerStyle={[
              styles.scrollContent,
              {
                paddingTop: headerHeight + spacing.md,
                paddingBottom: Math.max(insets.bottom, spacing.xl),
              },
            ]}
          >
            {settings.activeTab === 'general' ? (
              <SettingsGeneralTab
                selectedProvider={settings.selectedProvider}
                models={settings.models}
                onSelectProvider={settings.setSelectedProvider}
                onSelectOrDownloadModel={settings.selectOrDownloadModel}
                onDeleteModel={settings.deleteModel}
              />
            ) : (
              <SettingsEditorTab
                toggles={settings.toggles}
                onToggle={settings.toggleSetting}
              />
            )}
          </ScrollView>
        </BlurTargetView>

        <FrostedHeader
          topInset={headerTopInset}
          blurTarget={blurTargetRef}
          onMeasureHeight={setHeaderHeight}
          testID="settingsFrostedHeader"
        >
          <View style={styles.headerTopRow}>
            <Pressable
              onPress={() => navigation.goBack()}
              accessibilityRole="button"
              accessibilityLabel={SETTINGS_COPY.closeLabel}
              testID="settingsDoneButton"
              style={({ pressed }) => [styles.doneButton, pressed && styles.pressed]}
            >
              <Text style={[styles.doneLabel, { color: palette.primary }]}>
                {SETTINGS_COPY.closeLabel}
              </Text>
            </Pressable>
            <Text
              accessibilityRole="header"
              style={[styles.title, { color: palette.onSurface }]}
            >
              {SETTINGS_COPY.screenTitle}
            </Text>
            <View style={styles.spacer} />
          </View>

          <View style={styles.tabsWrapper}>
            <SegmentedControl<SettingsTabId>
              options={SETTINGS_COPY.tabs}
              selectedId={settings.activeTab}
              onSelect={settings.setActiveTab}
              testID="settingsTabPicker"
            />
          </View>
        </FrostedHeader>
      </View>
    </SafeAreaView>
  );
};

const styles = StyleSheet.create({
  safeArea: {
    flex: 1,
  },
  container: {
    flex: 1,
  },
  scroll: {
    flex: 1,
  },
  scrollContent: {
    paddingHorizontal: spacing.md,
  },
  headerTopRow: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    paddingHorizontal: spacing.md,
    minHeight: touch.minTarget,
  },
  doneButton: {
    minWidth: touch.minTarget,
    minHeight: touch.minTarget,
    justifyContent: 'center',
  },
  doneLabel: {
    ...typography.titleMd,
  },
  title: {
    ...typography.titleLg,
    textAlign: 'center',
  },
  spacer: {
    minWidth: touch.minTarget,
  },
  tabsWrapper: {
    paddingHorizontal: spacing.md,
    paddingTop: spacing.xs,
    paddingBottom: spacing.sm,
  },
  pressed: {
    opacity: opacity.pressed,
  },
});

export default SettingsScreen;
