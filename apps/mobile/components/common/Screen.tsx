import { LinearGradient } from 'expo-linear-gradient';
import { StatusBar } from 'expo-status-bar';
import type { ReactNode } from 'react';
import { StyleSheet, View } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { useTheme } from '@/theme';

/** Full-screen gradient background with safe-area padding. Every screen renders inside this. */
export function Screen({ children, padded = true }: { children: ReactNode; padded?: boolean }) {
  const t = useTheme();
  const insets = useSafeAreaInsets();
  return (
    <View style={styles.flex}>
      <LinearGradient colors={[...t.colors.backgroundGradient]} style={StyleSheet.absoluteFill} />
      <StatusBar style={t.mode === 'dark' ? 'light' : 'dark'} />
      <View style={[styles.flex, { paddingTop: insets.top, paddingBottom: insets.bottom, paddingHorizontal: padded ? t.spacing.lg : 0 }]}>{children}</View>
    </View>
  );
}
const styles = StyleSheet.create({ flex: { flex: 1 } });
