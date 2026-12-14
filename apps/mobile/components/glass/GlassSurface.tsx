import { BlurView } from 'expo-blur';
import { StyleSheet, View, type StyleProp, type ViewProps, type ViewStyle } from 'react-native';
import type { GlassVariant, Radius } from '@esports-bd/design-tokens';
import { useTheme } from '@/theme';

interface Props extends ViewProps {
  variant?: GlassVariant;
  rounded?: Radius;
  style?: StyleProp<ViewStyle>;
}

/** Liquid-glass surface: real blur where affordable, translucent solid fill on low-end devices. */
export function GlassSurface({ variant = 'card', rounded = 'lg', style, children, ...rest }: Props) {
  const t = useTheme();
  const g = t.glass[variant];
  const s = t.shadows[g.shadow];
  const borderRadius = t.radius[rounded];
  const shadow: ViewStyle = { shadowColor: s.color, shadowOpacity: s.opacity, shadowRadius: s.blur / 2, shadowOffset: { width: 0, height: s.offsetY }, elevation: t.reduceBlur ? 0 : s.elevation };
  return (
    <View {...rest} style={[{ borderRadius, borderWidth: StyleSheet.hairlineWidth * 2, borderColor: g.border, overflow: 'hidden' }, shadow, style]}>
      {t.reduceBlur ? (
        <View style={[StyleSheet.absoluteFill, { backgroundColor: g.fallbackFill }]} />
      ) : (
        <>
          <BlurView intensity={g.blur} tint={t.mode === 'dark' ? 'dark' : 'light'} style={StyleSheet.absoluteFill} />
          <View style={[StyleSheet.absoluteFill, { backgroundColor: g.fill }]} />
        </>
      )}
      <View pointerEvents="none" style={{ position: 'absolute', top: 0, left: 0, right: 0, height: 1, backgroundColor: g.highlight }} />
      {children}
    </View>
  );
}
