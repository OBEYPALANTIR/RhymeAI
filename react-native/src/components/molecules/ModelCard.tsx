import React from 'react';
import { Pressable, StyleSheet, Text, View } from 'react-native';
import { ModelDownloadItem } from '../../data/mockData';
import { opacity, radius, spacing, touch, typography } from '../../theme';
import { useAppearance } from '../../theme/AppearanceContext';
import { AppIcon } from '../atoms/AppIcon';

export interface ModelCardProps {
  readonly model: ModelDownloadItem;
  readonly selectedLabel: string;
  readonly downloadedLabel: string;
  readonly downloadActionLabel: string;
  readonly deleteActionLabel: string;
  readonly onSelectOrDownload: (id: string) => void;
  readonly onDelete: (id: string) => void;
  readonly testID?: string;
}

export const ModelCard: React.FC<ModelCardProps> = ({
  model,
  selectedLabel,
  downloadedLabel,
  downloadActionLabel,
  deleteActionLabel,
  onSelectOrDownload,
  onDelete,
  testID,
}) => {
  const { palette, highContrast } = useAppearance();
  const statusText = model.isSelected
    ? selectedLabel
    : model.isDownloaded
      ? downloadedLabel
      : downloadActionLabel;

  return (
    <View
      testID={testID ?? `gemmaCard.${model.id}`}
      style={[
        styles.card,
        {
          backgroundColor: model.isSelected
            ? palette.surfaceContainerLow
            : palette.surface,
          borderColor:
            model.isSelected || highContrast ? palette.outlineStrong : palette.outline,
        },
      ]}
    >
      <Pressable
        onPress={() => onSelectOrDownload(model.id)}
        accessibilityRole="button"
        accessibilityLabel={`${model.title}, ${statusText}`}
        accessibilityState={{ selected: model.isSelected }}
        style={({ pressed }) => [styles.primaryRow, pressed && styles.pressed]}
      >
        <View
          style={[
            styles.statusIconBadge,
            {
              backgroundColor: model.isDownloaded
                ? palette.successContainer
                : palette.surfaceContainer,
            },
          ]}
        >
          <AppIcon
            name={model.isDownloaded ? 'check' : 'download'}
            color={model.isDownloaded ? palette.onSuccessContainer : palette.onSurface}
            size={16}
          />
        </View>

        <View style={styles.metaColumn}>
          <Text style={[styles.title, { color: palette.onSurface }]}>{model.title}</Text>
          {model.badge ? (
            <Text style={[styles.badgeText, { color: palette.onSurface }]}>
              {model.badge}
            </Text>
          ) : null}
          <Text style={[styles.subtitle, { color: palette.onSurfaceMuted }]}>
            {`${model.subtitle} · ${model.sizeLabel}`}
          </Text>
        </View>

        <View
          style={[
            styles.statusPill,
            {
              backgroundColor: model.isSelected
                ? palette.surface
                : palette.surfaceContainer,
              borderColor: model.isSelected ? palette.success : palette.outline,
            },
          ]}
        >
          <Text
            style={[
              styles.statusLabel,
              { color: model.isSelected ? palette.success : palette.onSurface },
            ]}
          >
            {statusText}
          </Text>
        </View>
      </Pressable>

      {model.isDownloaded ? (
        <View style={styles.footerRow}>
          <Pressable
            onPress={() => onDelete(model.id)}
            testID={`gemmaDelete.${model.id}`}
            accessibilityRole="button"
            accessibilityLabel={`${deleteActionLabel} ${model.title}`}
            style={({ pressed }) => [styles.deleteButton, pressed && styles.pressed]}
          >
            <AppIcon name="trash" color={palette.error} size={18} />
            <Text style={[styles.deleteLabel, { color: palette.error }]}>
              {deleteActionLabel}
            </Text>
          </Pressable>
        </View>
      ) : null}
    </View>
  );
};

const styles = StyleSheet.create({
  card: {
    borderRadius: radius.xxl,
    borderWidth: 1,
    padding: spacing.sm,
    gap: spacing.xs,
  },
  primaryRow: {
    flexDirection: 'row',
    alignItems: 'center',
    flexWrap: 'wrap',
    gap: spacing.sm,
    minHeight: touch.minTarget,
  },
  statusIconBadge: {
    width: 32,
    height: 32,
    borderRadius: radius.pill,
    alignItems: 'center',
    justifyContent: 'center',
  },
  metaColumn: {
    flex: 1,
    minWidth: 140,
    gap: spacing.xxs,
  },
  title: {
    ...typography.titleMd,
  },
  badgeText: {
    ...typography.labelMd,
  },
  subtitle: {
    ...typography.bodySm,
  },
  statusPill: {
    borderRadius: radius.pill,
    borderWidth: 1,
    paddingHorizontal: spacing.sm,
    paddingVertical: spacing.xxs + 2,
    alignItems: 'center',
    justifyContent: 'center',
  },
  statusLabel: {
    ...typography.labelMd,
  },
  footerRow: {
    flexDirection: 'row',
    justifyContent: 'flex-end',
  },
  deleteButton: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'center',
    minWidth: touch.minTarget,
    minHeight: touch.minTarget,
    paddingHorizontal: spacing.sm,
    gap: spacing.xs,
    borderRadius: radius.sm,
  },
  deleteLabel: {
    ...typography.bodyMd,
    fontWeight: '500',
  },
  pressed: {
    opacity: opacity.pressed,
  },
});

export default ModelCard;
