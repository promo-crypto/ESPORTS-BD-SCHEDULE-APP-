import { Text, type TextProps } from 'react-native';
import type { TextVariant } from '@esports-bd/design-tokens';
import { textStyleFor, useTheme } from '@/theme';

interface Props extends TextProps { variant?: TextVariant; muted?: boolean }

export function AppText({ variant = 'body', muted, style, ...rest }: Props) {
  const t = useTheme();
  return <Text {...rest} style={[textStyleFor(variant), { color: muted ? t.colors.textSecondary : t.colors.textPrimary }, style]} />;
}
