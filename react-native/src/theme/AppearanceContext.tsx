import React, { createContext, useContext, useEffect, useMemo, useState } from 'react';
import { AccessibilityInfo, Platform } from 'react-native';
import {
  AppearanceName,
  ColorPalette,
  palettes,
  rhymePalettes,
  syllablePalettes,
} from '../theme';

export interface AppearanceProviderProps {
  readonly children: React.ReactNode;
  readonly initialAppearance?: AppearanceName;
}

export interface AppearanceContextValue {
  readonly name: AppearanceName;
  readonly palette: ColorPalette;
  readonly rhymeColors: readonly string[];
  readonly syllableColors: readonly [string, string, string, string];
  readonly setAppearance: (next: AppearanceName) => void;
  readonly reduceTransparency: boolean;
  readonly reduceMotion: boolean;
  readonly highContrast: boolean;
}

const AppearanceContext = createContext<AppearanceContextValue | null>(null);

interface AndroidHighContrastInfo {
  readonly isHighTextContrastEnabled?: () => Promise<boolean>;
}

export const AppearanceProvider: React.FC<AppearanceProviderProps> = ({
  children,
  initialAppearance = 'ink',
}) => {
  const [name, setAppearance] = useState<AppearanceName>(initialAppearance);
  const [reduceTransparency, setReduceTransparency] = useState<boolean>(false);
  const [reduceMotion, setReduceMotion] = useState<boolean>(false);
  const [highContrast, setHighContrast] = useState<boolean>(false);

  useEffect(() => {
    let active = true;

    AccessibilityInfo.isReduceTransparencyEnabled()
      .then((enabled) => {
        if (active) setReduceTransparency(Boolean(enabled));
      })
      .catch(() => undefined);

    AccessibilityInfo.isReduceMotionEnabled()
      .then((enabled) => {
        if (active) setReduceMotion(Boolean(enabled));
      })
      .catch(() => undefined);

    if (Platform.OS === 'android') {
      const androidInfo = AccessibilityInfo as unknown as AndroidHighContrastInfo;
      androidInfo
        .isHighTextContrastEnabled?.()
        .then((enabled) => {
          if (active) setHighContrast(Boolean(enabled));
        })
        .catch(() => undefined);
    }

    const transparencySub = AccessibilityInfo.addEventListener(
      'reduceTransparencyChanged',
      (enabled) => {
        setReduceTransparency(Boolean(enabled));
      },
    );

    const motionSub = AccessibilityInfo.addEventListener(
      'reduceMotionChanged',
      (enabled) => {
        setReduceMotion(Boolean(enabled));
      },
    );

    return () => {
      active = false;
      transparencySub.remove();
      motionSub.remove();
    };
  }, []);

  const value = useMemo<AppearanceContextValue>(
    () => ({
      name,
      palette: palettes[name],
      rhymeColors: rhymePalettes[name],
      syllableColors: syllablePalettes[name],
      setAppearance,
      reduceTransparency,
      reduceMotion,
      highContrast,
    }),
    [name, reduceTransparency, reduceMotion, highContrast],
  );

  return <AppearanceContext.Provider value={value}>{children}</AppearanceContext.Provider>;
};

export function useAppearance(): AppearanceContextValue {
  const ctx = useContext(AppearanceContext);
  if (!ctx) {
    throw new Error('useAppearance must be used inside AppearanceProvider');
  }
  return ctx;
}

export default AppearanceProvider;
