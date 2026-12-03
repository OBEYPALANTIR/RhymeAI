import React from 'react';
import { StyleSheet, View } from 'react-native';
import Svg, { Circle, Line, Path, Rect } from 'react-native-svg';

export type AppIconName =
  | 'notebook'
  | 'section'
  | 'settings'
  | 'mic'
  | 'pen'
  | 'trash'
  | 'check'
  | 'download'
  | 'close';

export interface AppIconProps {
  readonly name: AppIconName;
  readonly color: string;
  readonly size?: number;
  readonly testID?: string;
}

export const AppIcon: React.FC<AppIconProps> = ({
  name,
  color,
  size = 20,
  testID,
}) => {
  return (
    <View style={styles.container} testID={testID} accessibilityElementsHidden>
      <Svg width={size} height={size} viewBox="0 0 24 24" fill="none">
        {name === 'notebook' && (
          <>
            <Line x1="4" y1="6" x2="20" y2="6" stroke={color} strokeWidth="2" strokeLinecap="round" />
            <Line x1="4" y1="12" x2="20" y2="12" stroke={color} strokeWidth="2" strokeLinecap="round" />
            <Line x1="4" y1="18" x2="15" y2="18" stroke={color} strokeWidth="2" strokeLinecap="round" />
          </>
        )}
        {name === 'section' && (
          <>
            <Rect x="4" y="4" width="16" height="16" rx="3" stroke={color} strokeWidth="2" />
            <Line x1="8" y1="9" x2="16" y2="9" stroke={color} strokeWidth="2" strokeLinecap="round" />
            <Line x1="8" y1="14" x2="13" y2="14" stroke={color} strokeWidth="2" strokeLinecap="round" />
          </>
        )}
        {name === 'settings' && (
          <>
            <Circle cx="12" cy="12" r="3" stroke={color} strokeWidth="2" />
            <Path
              d="M19.4 15a1.65 1.65 0 0 0 .33 1.82l.06.06a2 2 0 1 1-2.83 2.83l-.06-.06a1.65 1.65 0 0 0-1.82-.33 1.65 1.65 0 0 0-1 1.51V21a2 2 0 1 1-4 0v-.09a1.65 1.65 0 0 0-1-1.51 1.65 1.65 0 0 0-1.82.33l-.06.06a2 2 0 1 1-2.83-2.83l.06-.06a1.65 1.65 0 0 0 .33-1.82 1.65 1.65 0 0 0-1.51-1H3a2 2 0 1 1 0-4h.09a1.65 1.65 0 0 0 1.51-1 1.65 1.65 0 0 0-.33-1.82l-.06-.06a2 2 0 1 1 2.83-2.83l.06.06a1.65 1.65 0 0 0 1.82.33h.08a1.65 1.65 0 0 0 1-1.51V3a2 2 0 1 1 4 0v.09a1.65 1.65 0 0 0 1 1.51 1.65 1.65 0 0 0 1.82-.33l.06-.06a2 2 0 1 1 2.83 2.83l-.06.06a1.65 1.65 0 0 0-.33 1.82v.08a1.65 1.65 0 0 0 1.51 1H21a2 2 0 1 1 0 4h-.09a1.65 1.65 0 0 0-1.51 1z"
              stroke={color}
              strokeWidth="1.8"
              strokeLinecap="round"
              strokeLinejoin="round"
            />
          </>
        )}
        {name === 'mic' && (
          <>
            <Rect x="9" y="3" width="6" height="11" rx="3" stroke={color} strokeWidth="2" />
            <Path d="M5 11a7 7 0 0 0 14 0" stroke={color} strokeWidth="2" strokeLinecap="round" />
            <Line x1="12" y1="18" x2="12" y2="21" stroke={color} strokeWidth="2" strokeLinecap="round" />
          </>
        )}
        {name === 'pen' && (
          <>
            <Path
              d="M12 20h9"
              stroke={color}
              strokeWidth="2"
              strokeLinecap="round"
            />
            <Path
              d="M16.5 3.5a2.12 2.12 0 0 1 3 3L7 19l-4 1 1-4L16.5 3.5z"
              stroke={color}
              strokeWidth="2"
              strokeLinecap="round"
              strokeLinejoin="round"
            />
          </>
        )}
        {name === 'trash' && (
          <>
            <Path d="M3 6h18" stroke={color} strokeWidth="2" strokeLinecap="round" />
            <Path d="M8 6V4h8v2" stroke={color} strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" />
            <Path d="M6 6l1 14h10l1-14" stroke={color} strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" />
          </>
        )}
        {name === 'check' && (
          <Path
            d="M5 13l4 4L19 7"
            stroke={color}
            strokeWidth="2.2"
            strokeLinecap="round"
            strokeLinejoin="round"
          />
        )}
        {name === 'download' && (
          <>
            <Path d="M12 4v11" stroke={color} strokeWidth="2" strokeLinecap="round" />
            <Path d="M7 11l5 5 5-5" stroke={color} strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" />
            <Line x1="5" y1="20" x2="19" y2="20" stroke={color} strokeWidth="2" strokeLinecap="round" />
          </>
        )}
        {name === 'close' && (
          <>
            <Line x1="6" y1="6" x2="18" y2="18" stroke={color} strokeWidth="2" strokeLinecap="round" />
            <Line x1="18" y1="6" x2="6" y2="18" stroke={color} strokeWidth="2" strokeLinecap="round" />
          </>
        )}
      </Svg>
    </View>
  );
};

const styles = StyleSheet.create({
  container: {
    alignItems: 'center',
    justifyContent: 'center',
  },
});

export default AppIcon;
