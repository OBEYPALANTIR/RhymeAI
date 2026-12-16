import React, { useCallback, useState } from 'react';
import { Alert, Keyboard, StyleSheet, View } from 'react-native';
import type { NativeStackScreenProps } from '@react-navigation/native-stack';
import { SafeAreaView, useSafeAreaInsets } from 'react-native-safe-area-context';
import { AssistantSheet } from '../components/organisms/AssistantSheet';
import { EditorToolbar } from '../components/organisms/EditorToolbar';
import { FloatingChrome } from '../components/organisms/FloatingChrome';
import { LyricEditor } from '../components/organisms/LyricEditor';
import { TOOLBAR_COPY } from '../data/mockData';
import { useAppSettings } from '../hooks/SettingsContext';
import { useAssistant } from '../hooks/useAssistant';
import { useEditor } from '../hooks/useEditor';
import { useKeyboardHeight } from '../hooks/useKeyboardHeight';
import { useRhymeGroups } from '../hooks/useRhymeGroups';
import type { RootStackParamList } from '../navigation/types';
import { spacing, touch } from '../theme';
import { useAppearance } from '../theme/AppearanceContext';

export interface EditorScreenProps
  extends NativeStackScreenProps<RootStackParamList, 'Editor'> {
  readonly testID?: string;
}

export const EditorScreen: React.FC<EditorScreenProps> = ({
  navigation,
  testID,
}) => {
  const { palette, rhymeColors, reduceMotion } = useAppearance();
  const { toggles } = useAppSettings();
  const insets = useSafeAreaInsets();
  const keyboardHeight = useKeyboardHeight();
  const [chromeHeight, setChromeHeight] = useState<number>(touch.fab);

  const editor = useEditor();
  const coloredLines = useRhymeGroups(
    editor.lyrics,
    rhymeColors,
    toggles.rhymeFamilies,
  );
  const assistant = useAssistant({
    onApplyLine: editor.appendLine,
    reduceMotion,
  });

  const handleOpenSettings = useCallback(() => {
    Keyboard.dismiss();
    navigation.navigate('Settings');
  }, [navigation]);

  const handlePressNotebook = useCallback(() => {
    Alert.alert(TOOLBAR_COPY.notebookMockTitle, TOOLBAR_COPY.notebookMockBody);
  }, []);

  const handlePressMic = useCallback(() => {
    Alert.alert(TOOLBAR_COPY.micMockTitle, TOOLBAR_COPY.micMockBody);
  }, []);

  const handleDoneEditing = useCallback(() => {
    Keyboard.dismiss();
    editor.setIsFocused(false);
  }, [editor]);

  const floatingBottomOffset = Math.max(insets.bottom, spacing.md) + spacing.xs;

  return (
    <SafeAreaView
      edges={['top', 'left', 'right']}
      testID={testID ?? 'editorScreen'}
      style={[styles.safeArea, { backgroundColor: palette.background }]}
    >
      <EditorToolbar
        isEditing={editor.isFocused}
        onPressNotebook={handlePressNotebook}
        onPressInsertSection={editor.insertSectionHeader}
        onPressDoneEditing={handleDoneEditing}
        onPressSettings={handleOpenSettings}
      />

      <View style={styles.workspace}>
        <LyricEditor
          title={editor.title}
          lyrics={editor.lyrics}
          coloredLines={coloredLines}
          wordCount={editor.wordCount}
          lineCount={editor.lineCount}
          isFocused={editor.isFocused}
          showSyllableGuide={toggles.syllableGuide}
          chromeHeight={chromeHeight}
          safeBottom={insets.bottom}
          keyboardHeight={keyboardHeight}
          onChangeTitle={editor.setTitle}
          onChangeLyrics={editor.setLyrics}
          onFocusLyrics={() => editor.setIsFocused(true)}
          onBlurLyrics={() => editor.setIsFocused(false)}
        />

        {keyboardHeight === 0 ? (
          <FloatingChrome
            bottomOffset={floatingBottomOffset}
            onPressUnblock={assistant.open}
            onPressMic={handlePressMic}
            onMeasureHeight={setChromeHeight}
          />
        ) : null}
      </View>

      <AssistantSheet
        visible={assistant.isOpen}
        themeText={assistant.themeText}
        rhymeScheme={assistant.rhymeScheme}
        rhymeDensity={assistant.rhymeDensity}
        complexity={assistant.complexity}
        targetLine={assistant.targetLine}
        suggestions={assistant.suggestions}
        isLoading={assistant.isLoading}
        highlightSuggestionRhymes={toggles.highlightSuggestionRhymes}
        onClose={assistant.close}
        onChangeThemeText={assistant.setThemeText}
        onChangeRhymeScheme={assistant.setRhymeScheme}
        onSelectDensity={assistant.setRhymeDensity}
        onSelectComplexity={assistant.setComplexity}
        onChangeTargetLine={assistant.setTargetLine}
        onSuggest={assistant.suggest}
        onApplySuggestion={assistant.applySuggestion}
      />
    </SafeAreaView>
  );
};

const styles = StyleSheet.create({
  safeArea: {
    flex: 1,
  },
  workspace: {
    flex: 1,
  },
});

export default EditorScreen;
