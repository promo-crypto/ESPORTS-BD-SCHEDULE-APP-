import { glass, semanticColors, spacing, radius, shadows, type GlassStyle, type GlassVariant, type SemanticColors, type ThemeMode } from '@esports-bd/design-tokens';
import * as Device from 'expo-device';
import { createContext, useContext, useMemo, useState, type ReactNode } from 'react';
import { Platform, useColorScheme } from 'react-native';

export interface Theme {
  mode: ThemeMode;
  colors: SemanticColors;
  spacing: typeof spacing;
  radius: typeof radius;
  shadows: typeof shadows;
  glass: Record<GlassVariant, GlassStyle>;
  /** true → use translucent solid surfaces instead of real-time blur (low-end Android / user setting). */
  reduceBlur: boolean;
  setReduceBlur: (v: boolean | null) => void;
}

const Ctx = createContext<Theme | null>(null);

/** Android devices with ≤ 3 GB RAM default to the performance-friendly surfaces. */
function defaultReduceBlur(): boolean {
  if (Platform.OS !== 'android') return false;
  const mem = Device.totalMemory;
  return mem != null && mem <= 3 * 1024 ** 3;
}

export function ThemeProvider({ children }: { children: ReactNode }) {
  const scheme = useColorScheme();
  const [override, setOverride] = useState<boolean | null>(null);
  const mode: ThemeMode = scheme === 'light' ? 'light' : 'dark';
  const value = useMemo<Theme>(() => ({
    mode, colors: semanticColors[mode], spacing, radius, shadows, glass: glass[mode],
    reduceBlur: override ?? defaultReduceBlur(), setReduceBlur: setOverride,
  }), [mode, override]);
  return <Ctx.Provider value={value}>{children}</Ctx.Provider>;
}

export function useTheme(): Theme {
  const v = useContext(Ctx);
  if (!v) throw new Error('useTheme must be used inside ThemeProvider');
  return v;
}
