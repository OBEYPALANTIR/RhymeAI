import React, { createContext, useContext } from 'react';
import { useSettings, UseSettingsResult } from './useSettings';

export interface SettingsProviderProps {
  readonly children: React.ReactNode;
}

const SettingsContext = createContext<UseSettingsResult | null>(null);

export const SettingsProvider: React.FC<SettingsProviderProps> = ({ children }) => {
  const value = useSettings();
  return <SettingsContext.Provider value={value}>{children}</SettingsContext.Provider>;
};

export function useAppSettings(): UseSettingsResult {
  const ctx = useContext(SettingsContext);
  if (!ctx) {
    throw new Error('useAppSettings must be used inside SettingsProvider');
  }
  return ctx;
}

export default SettingsProvider;
