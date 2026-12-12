import React, { useRef, useState } from 'react';
import {
  Modal,
  Platform,
  Pressable,
  ScrollView,
  StyleSheet,
  Text,
  View,
} from 'react-native';
import { BlurTargetView } from 'expo-blur';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { ASSISTANT_COPY, MockSuggestion } from '../../data/mockData';
import { ComplexityId, DensityId } from '../../hooks/useAssistant';
import { opacity, radius, spacing, translucentVeil, typography } from '../../theme';
import { useAppearance } from '../../theme/AppearanceContext';
import { DragHandle } from '../atoms/DragHandle';
import { Hairline } from '../atoms/Hairline';
import { IconButton } from '../atoms/IconButton';
import { PillButton } from '../atoms/PillButton';
import { SectionHeader } from '../atoms/SectionHeader';
import { SegmentedControl } from '../atoms/SegmentedControl';
import { ContextField } from '../molecules/ContextField';
import { SuggestionCard } from '../molecules/SuggestionCard';
import { FrostedHeader } from './FrostedHeader';

export interface AssistantSheetProps {
  readonly visible: boolean;
  readonly themeText: string;
  readonly rhymeScheme: string;
  readonly rhymeDensity: DensityId;
  readonly complexity: ComplexityId;
  readonly targetLine: string;
  readonly suggestions: readonly MockSuggestion[];
  readonly isLoading: boolean;
  readonly highlightSuggestionRhymes: boolean;
  readonly onClose: () => void;
  readonly onChangeThemeText: (value: string) => void;
  readonly onChangeRhymeScheme: (value: string) => void;
  readonly onSelectDensity: (value: DensityId) => void;
  readonly onSelectComplexity: (value: ComplexityId) => void;
  readonly onChangeTargetLine: (value: string) => void;
  readonly onSuggest: () => void;
  readonly onApplySuggestion: (suggestion: MockSuggestion) => void;
  readonly testID?: string;
}

export const AssistantSheet: React.FC<AssistantSheetProps> = ({
  visible,
  themeText,
  rhymeScheme,
  rhymeDensity,
  complexity,
  targetLine,
  suggestions,
  isLoading,
  highlightSuggestionRhymes,
  onClose,
  onChangeThemeText,
  onChangeRhymeScheme,
  onSelectDensity,
  onSelectComplexity,
  onChangeTargetLine,
  onSuggest,
  onApplySuggestion,
  testID,
}) => {
  const { name, palette, reduceMotion, highContrast } = useAppearance();
  const insets = useSafeAreaInsets();
  const [headerHeight, setHeaderHeight] = useState<number>(84);
  const blurTargetRef = useRef<React.ComponentRef<typeof View>>(null);

  const isIos = Platform.OS === 'ios';
  const scrimAlpha = name === 'graphite' ? opacity.graphiteScrim : opacity.scrim;
  const scrimColor = translucentVeil(palette.scrim, scrimAlpha);

  const sheetBody = (
    <View
      testID={testID ?? 'assistantSheet'}
      style={[
        styles.sheet,
        !isIos && styles.androidSheet,
        { backgroundColor: palette.background },
      ]}
    >
      <View style={styles.scrollWrapper}>
        <BlurTargetView ref={blurTargetRef} style={styles.scroll}>
          <ScrollView
            style={styles.scroll}
            contentContainerStyle={[
              styles.scrollContent,
              { paddingTop: headerHeight + spacing.md },
            ]}
            keyboardShouldPersistTaps="handled"
          >
          <View
            style={[
              styles.readinessPill,
              {
                backgroundColor: palette.surfaceContainer,
                borderColor: highContrast ? palette.outlineStrong : palette.outline,
              },
            ]}
          >
            <Text style={[styles.readinessText, { color: palette.onSurfaceMuted }]}>
              {ASSISTANT_COPY.localBadge}
            </Text>
          </View>

          <ContextField
            label={ASSISTANT_COPY.contextThemeLabel}
            placeholder={ASSISTANT_COPY.contextThemePlaceholder}
            value={themeText}
            onChangeText={onChangeThemeText}
            multiline
            testID="assistantThemeInput"
          />

          <ContextField
            label={ASSISTANT_COPY.rhymeSchemeLabel}
            placeholder={ASSISTANT_COPY.rhymeSchemePlaceholder}
            value={rhymeScheme}
            onChangeText={onChangeRhymeScheme}
            testID="assistantRhymeSchemeInput"
          />

          <View style={styles.group}>
            <SectionHeader title={ASSISTANT_COPY.rhymeDensityLabel} />
            <SegmentedControl<DensityId>
              options={ASSISTANT_COPY.densityOptions}
              selectedId={rhymeDensity}
              onSelect={onSelectDensity}
              testID="assistantDensitySelector"
            />
          </View>

          <View style={styles.group}>
            <SectionHeader title={ASSISTANT_COPY.complexityLabel} />
            <SegmentedControl<ComplexityId>
              options={ASSISTANT_COPY.complexityOptions}
              selectedId={complexity}
              onSelect={onSelectComplexity}
              testID="assistantComplexitySelector"
            />
          </View>

          <ContextField
            label={ASSISTANT_COPY.targetLineLabel}
            placeholder={ASSISTANT_COPY.targetLinePlaceholder}
            value={targetLine}
            onChangeText={onChangeTargetLine}
            testID="assistantTargetLineInput"
          />

          <View style={styles.group}>
            <SectionHeader title={ASSISTANT_COPY.suggestionsHeading} />
            {suggestions.length === 0 ? (
              <Text style={[styles.emptyHint, { color: palette.onSurfaceSubtle }]}>
                {ASSISTANT_COPY.emptyHint}
              </Text>
            ) : (
              <View style={styles.suggestionsList}>
                {suggestions.map((suggestion) => (
                  <SuggestionCard
                    key={suggestion.id}
                    suggestion={suggestion}
                    applyLabel={ASSISTANT_COPY.applyAction}
                    applyA11yPrefix={ASSISTANT_COPY.applyA11yPrefix}
                    highlightRhymeTag={highlightSuggestionRhymes}
                    onApply={onApplySuggestion}
                  />
                ))}
              </View>
            )}
          </View>
          </ScrollView>
        </BlurTargetView>

        <FrostedHeader
          blurTarget={blurTargetRef}
          onMeasureHeight={setHeaderHeight}
          testID="assistantFrostedHeader"
        >
          <DragHandle accessibilityLabel={ASSISTANT_COPY.dragHandleA11yLabel} />
          <View style={styles.headerRow}>
            <Text
              accessibilityRole="header"
              style={[styles.headerTitle, { color: palette.onSurface }]}
            >
              {ASSISTANT_COPY.title}
            </Text>
            <IconButton
              icon="close"
              accessibilityLabel={ASSISTANT_COPY.closeA11yLabel}
              onPress={onClose}
              testID="assistantCloseButton"
            />
          </View>
        </FrostedHeader>
      </View>

      <Hairline />
      <View
        style={[
          styles.actionBar,
          {
            backgroundColor: palette.surface,
            paddingBottom: Math.max(insets.bottom, spacing.md),
          },
        ]}
      >
        <PillButton
          label={
            isLoading
              ? ASSISTANT_COPY.suggestingAction
              : ASSISTANT_COPY.suggestAction
          }
          accessibilityLabel={ASSISTANT_COPY.suggestAction}
          onPress={onSuggest}
          disabled={isLoading}
          elevated={false}
          fullWidth
          testID="assistantSuggestButton"
        />
      </View>
    </View>
  );

  return (
    <Modal
      visible={visible}
      animationType={reduceMotion ? 'none' : 'slide'}
      presentationStyle={isIos ? 'pageSheet' : undefined}
      transparent={!isIos}
      onRequestClose={onClose}
    >
      {isIos ? (
        sheetBody
      ) : (
        <View style={[styles.androidBackdrop, { backgroundColor: scrimColor }]}>
          <Pressable
            style={styles.backdropTapArea}
            onPress={onClose}
            accessibilityRole="button"
            accessibilityLabel={ASSISTANT_COPY.closeA11yLabel}
          />
          {sheetBody}
        </View>
      )}
    </Modal>
  );
};

const styles = StyleSheet.create({
  androidBackdrop: {
    flex: 1,
    justifyContent: 'flex-end',
  },
  backdropTapArea: {
    height: 56,
  },
  sheet: {
    flex: 1,
  },
  androidSheet: {
    borderTopLeftRadius: radius.sheet,
    borderTopRightRadius: radius.sheet,
    overflow: 'hidden',
  },
  scrollWrapper: {
    flex: 1,
  },
  scroll: {
    flex: 1,
  },
  scrollContent: {
    paddingHorizontal: spacing.rhythmStandard,
    paddingBottom: spacing.xl,
    gap: spacing.rhythmStandard,
  },
  headerRow: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    paddingLeft: spacing.rhythmStandard,
    paddingRight: spacing.xs,
    paddingBottom: spacing.xs,
  },
  headerTitle: {
    ...typography.titleLg,
  },
  readinessPill: {
    alignSelf: 'flex-start',
    borderRadius: radius.pill,
    borderWidth: 1,
    paddingHorizontal: spacing.sm,
    paddingVertical: spacing.xxs + 2,
  },
  readinessText: {
    ...typography.labelMd,
  },
  group: {
    gap: spacing.xs,
  },
  emptyHint: {
    ...typography.bodyMd,
  },
  suggestionsList: {
    gap: spacing.rhythmRelated,
  },
  actionBar: {
    paddingHorizontal: spacing.rhythmStandard,
    paddingTop: spacing.sm,
  },
});

export default AssistantSheet;
