import { useCallback, useState } from 'react';
import { Alert } from 'react-native';
import {
  EDITOR_TOGGLES,
  EditorToggleId,
  INITIAL_GEMMA_MODELS,
  ModelDownloadItem,
  ProviderId,
  SETTINGS_COPY,
} from '../data/mockData';

export type SettingsTabId = 'general' | 'editor';

export interface UseSettingsResult {
  readonly activeTab: SettingsTabId;
  readonly selectedProvider: ProviderId;
  readonly toggles: Readonly<Record<EditorToggleId, boolean>>;
  readonly models: readonly ModelDownloadItem[];
  readonly setActiveTab: (tab: SettingsTabId) => void;
  readonly setSelectedProvider: (provider: ProviderId) => void;
  readonly toggleSetting: (id: EditorToggleId) => void;
  readonly selectOrDownloadModel: (id: string) => void;
  readonly deleteModel: (id: string) => void;
}

function buildInitialToggles(): Record<EditorToggleId, boolean> {
  const result = {} as Record<EditorToggleId, boolean>;
  for (const item of EDITOR_TOGGLES) {
    result[item.id] = item.defaultValue;
  }
  return result;
}

export function useSettings(): UseSettingsResult {
  const [activeTab, setActiveTab] = useState<SettingsTabId>('general');
  const [selectedProvider, setSelectedProvider] = useState<ProviderId>('on_device');
  const [toggles, setToggles] = useState<Record<EditorToggleId, boolean>>(buildInitialToggles);
  const [models, setModels] = useState<readonly ModelDownloadItem[]>(INITIAL_GEMMA_MODELS);

  const toggleSetting = useCallback((id: EditorToggleId) => {
    setToggles((prev) => ({
      ...prev,
      [id]: !prev[id],
    }));
  }, []);

  const selectOrDownloadModel = useCallback((id: string) => {
    setModels((prev) =>
      prev.map((model) => {
        if (model.id === id) {
          return {
            ...model,
            isDownloaded: true,
            isSelected: true,
          };
        }
        return {
          ...model,
          isSelected: false,
        };
      }),
    );
  }, []);

  const deleteModel = useCallback(
    (id: string) => {
      const target = models.find((m) => m.id === id);
      if (!target || !target.isDownloaded) return;

      Alert.alert(
        `${SETTINGS_COPY.deleteConfirmTitlePrefix}${target.title}${SETTINGS_COPY.deleteConfirmTitleSuffix}`,
        `${target.sizeLabel}${SETTINGS_COPY.deleteConfirmMessageSuffix}`,
        [
          { text: SETTINGS_COPY.cancelAction, style: 'cancel' },
          {
            text: SETTINGS_COPY.deleteAction,
            style: 'destructive',
            onPress: () => {
              setModels((prev) =>
                prev.map((model) =>
                  model.id === id
                    ? { ...model, isDownloaded: false, isSelected: false }
                    : model,
                ),
              );
            },
          },
        ],
      );
    },
    [models],
  );

  return {
    activeTab,
    selectedProvider,
    toggles,
    models,
    setActiveTab,
    setSelectedProvider,
    toggleSetting,
    selectOrDownloadModel,
    deleteModel,
  };
}
