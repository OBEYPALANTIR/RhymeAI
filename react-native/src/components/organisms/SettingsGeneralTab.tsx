import React from 'react';
import { StyleSheet, View } from 'react-native';
import {
  ModelDownloadItem,
  PROVIDER_OPTIONS,
  ProviderId,
  SETTINGS_COPY,
} from '../../data/mockData';
import { spacing } from '../../theme';
import { SectionHeader } from '../atoms/SectionHeader';
import { ModelCard } from '../molecules/ModelCard';
import { ProviderOption } from '../molecules/ProviderOption';

export interface SettingsGeneralTabProps {
  readonly selectedProvider: ProviderId;
  readonly models: readonly ModelDownloadItem[];
  readonly onSelectProvider: (id: ProviderId) => void;
  readonly onSelectOrDownloadModel: (id: string) => void;
  readonly onDeleteModel: (id: string) => void;
  readonly testID?: string;
}

export const SettingsGeneralTab: React.FC<SettingsGeneralTabProps> = ({
  selectedProvider,
  models,
  onSelectProvider,
  onSelectOrDownloadModel,
  onDeleteModel,
  testID,
}) => {
  return (
    <View style={styles.container} testID={testID ?? 'settingsGeneralTab'}>
      <View style={styles.section}>
        <SectionHeader
          title={SETTINGS_COPY.aiSetupHeading}
          caption={SETTINGS_COPY.aiProviderCaption}
        />
        <SectionHeader title={SETTINGS_COPY.aiProviderHeading} />
        <View style={styles.stack}>
          {PROVIDER_OPTIONS.map((option) => (
            <ProviderOption
              key={option.id}
              option={option}
              isSelected={option.id === selectedProvider}
              onSelect={onSelectProvider}
            />
          ))}
        </View>
      </View>

      <View style={styles.section}>
        <SectionHeader title={SETTINGS_COPY.onDeviceHeading} />
        <SectionHeader title={SETTINGS_COPY.recommendedDownloadsHeading} />
        <View style={styles.stack}>
          {models.map((model) => (
            <ModelCard
              key={model.id}
              model={model}
              selectedLabel={SETTINGS_COPY.selectedStatus}
              downloadedLabel={SETTINGS_COPY.downloadedStatus}
              downloadActionLabel={SETTINGS_COPY.downloadAction}
              deleteActionLabel={SETTINGS_COPY.deleteAction}
              onSelectOrDownload={onSelectOrDownloadModel}
              onDelete={onDeleteModel}
            />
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
  stack: {
    gap: spacing.sm,
  },
});

export default SettingsGeneralTab;
