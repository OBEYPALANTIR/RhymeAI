import React from 'react';
import { NavigationContainer } from '@react-navigation/native';
import { StatusBar } from 'expo-status-bar';
import { SafeAreaProvider } from 'react-native-safe-area-context';
import { SettingsProvider } from './src/hooks/SettingsContext';
import { RootNavigator } from './src/navigation/RootNavigator';
import { AppearanceProvider, useAppearance } from './src/theme/AppearanceContext';

export interface AppProps {
  readonly testID?: string;
}

interface AppShellProps {
  readonly testID?: string;
}

const AppShell: React.FC<AppShellProps> = () => {
  const { name } = useAppearance();

  return (
    <>
      <StatusBar style={name === 'graphite' ? 'light' : 'dark'} />
      <NavigationContainer>
        <RootNavigator />
      </NavigationContainer>
    </>
  );
};

export const App: React.FC<AppProps> = ({ testID }) => {
  return (
    <SafeAreaProvider testID={testID}>
      <AppearanceProvider>
        <SettingsProvider>
          <AppShell />
        </SettingsProvider>
      </AppearanceProvider>
    </SafeAreaProvider>
  );
};

export default App;
