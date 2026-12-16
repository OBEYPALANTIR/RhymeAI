import React from 'react';
import { createNativeStackNavigator } from '@react-navigation/native-stack';
import { EditorScreen } from '../screens/EditorScreen';
import { SettingsScreen } from '../screens/SettingsScreen';
import { useAppearance } from '../theme/AppearanceContext';
import type { RootStackParamList } from './types';

export interface RootNavigatorProps {
  readonly initialRouteName?: keyof RootStackParamList;
}

const Stack = createNativeStackNavigator<RootStackParamList>();

export const RootNavigator: React.FC<RootNavigatorProps> = ({
  initialRouteName = 'Editor',
}) => {
  const { palette, reduceMotion } = useAppearance();

  return (
    <Stack.Navigator
      initialRouteName={initialRouteName}
      screenOptions={{
        headerShown: false,
        contentStyle: { backgroundColor: palette.background },
        animation: reduceMotion ? 'none' : 'default',
      }}
    >
      <Stack.Screen name="Editor" component={EditorScreen} />
      <Stack.Screen
        name="Settings"
        component={SettingsScreen}
        options={{
          presentation: 'modal',
          animation: reduceMotion ? 'none' : 'slide_from_bottom',
        }}
      />
    </Stack.Navigator>
  );
};

export default RootNavigator;
